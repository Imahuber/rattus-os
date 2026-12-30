default abs
[BITS 64]

section .text.entry
global kernel_entry
extern rattus_blood_main

; Entry point at 0x100000 (1 MiB) — runs inside ZX0-compressed payload!
kernel_entry:
    ; Zero kernel state RAM (0x200000..0x260000 = 384 KiB)
    mov edi, 0x200000
    xor eax, eax
    mov ecx, 0xC000
    cld
    rep stosq

    ; Init COM1 serial (0x3F8)
    mov dx, 0x3F9
    xor al, al
    out dx, al
    mov dx, 0x3FB
    mov al, 0x03
    out dx, al

    ; Populate CPUID vendor (0x5060) & brand string (0x5028)
    xor eax, eax
    cpuid
    mov edi, 0x5060
    mov [rdi], ebx
    mov [rdi + 4], edx
    mov [rdi + 8], ecx
    mov byte [rdi + 12], 0

    mov eax, 0x80000000
    cpuid
    cmp eax, 0x80000004
    jb .brand_fallback
    mov edi, 0x5028
    mov esi, 0x80000002
.brand_loop:
    mov eax, esi
    cpuid
    mov [rdi], eax
    mov [rdi + 4], ebx
    mov [rdi + 8], ecx
    mov [rdi + 12], edx
    add edi, 16
    inc esi
    cmp esi, 0x80000005
    jb .brand_loop
    mov byte [rdi], 0
    jmp .go
.brand_fallback:
    mov esi, 0x5060
    mov edi, 0x5028
    mov cl, 13
    rep movsb
.go:
    ; Stage 12A: Hardware CPU Security — CR0.WP + EFER.NXE + W^X/NX Page Tables
    mov eax, 0x80000001
    cpuid
    xor r8, r8
    test edx, 0x00100000          ; CPUID EDX[20] = NX support
    jz .no_nx
    mov ecx, 0xC0000080
    rdmsr
    or eax, 0x00000800            ; EFER.NXE (bit 11)
    wrmsr
    mov r8, 0x8000000000000000    ; NX bit (bit 63)
.no_nx:
    ; Mark 2 MiB PDEs 2..2047 (0x400000..0xFFFFFFFF: BACKBUF, Heap, LFB) as NX
    mov edi, 0x22010
    mov ecx, 2046
.pd_nx:
    or [rdi], r8
    add edi, 8
    loop .pd_nx

    ; Build 4 KiB PT0 @ 0x26000 covering 0x000000..0x1FFFFF
    ; Pages 256..271 (0x100000..0x10FFFF, kernel .text/.rodata) = R/O + Exec (W^X!)
    mov edi, 0x26000
    xor eax, eax
    xor ecx, ecx
.pt0_loop:
    mov rdx, rax
    cmp ecx, 256
    jb .pt0_data
    cmp ecx, 272
    jae .pt0_data
    or edx, 1                     ; Present=1, R/W=0, NX=0
    jmp .pt0_store
.pt0_data:
    or edx, 3                     ; Present=1, R/W=1
    or rdx, r8                    ; + NX if supported
.pt0_store:
    mov [rdi], rdx
    add eax, 0x1000
    add edi, 8
    inc ecx
    cmp ecx, 512
    jb .pt0_loop
    mov qword [0x22000], 0x26003

    ; Build 4 KiB PT1 @ 0x27000 covering 0x200000..0x3FFFFF
    ; Pages 64..79 (0x240000..0x24FFFF, USER_EXEC_BUF) = RW + Exec; rest = RW + NX
    mov edi, 0x27000
    mov eax, 0x200000
    xor ecx, ecx
.pt1_loop:
    mov rdx, rax
    or edx, 3
    cmp ecx, 64
    jb .pt1_nx
    cmp ecx, 80
    jae .pt1_nx
    jmp .pt1_store
.pt1_nx:
    or rdx, r8
.pt1_store:
    mov [rdi], rdx
    add eax, 0x1000
    add edi, 8
    inc ecx
    cmp ecx, 512
    jb .pt1_loop
    mov qword [0x22008], 0x27003

    ; Flush TLB and enable CR0.WP (bit 16)
    mov eax, 0x20000
    mov cr3, rax
    mov rax, cr0
    or eax, 0x00010000
    mov cr0, rax

    ; Verify live CR0.WP & EFER.NXE and store flags in dword [0x5070]
    xor r9d, r9d
    mov rax, cr0
    test eax, 0x00010000
    jz .chk_nx
    or r9d, 1
.chk_nx:
    mov ecx, 0xC0000080
    rdmsr
    test eax, 0x00000800
    jz .sec_store
    or r9d, 2
.sec_store:
    mov [0x5070], r9d

    xor edi, edi
    call hal_set_theme
    call rattus_blood_main
    jmp hal_halt

section .text.hal
global hal_halt
global hal_reboot
global hal_pal
global hal_set_theme
global hal_fill_rect
global hal_blit_rect
global hal_icon_row
global hal_cursor_row
global hal_scancode
global hal_ps2_init
global hal_rtc_read
global hal_str_ptr
global hal_irq_init
global hal_syscall
global hal_exec_user
global hal_hello_ptr
global hal_hello_len
global hal_ata_io
global hal_beep

BACKBUF   equ 0x400000
SCR_W     equ 800
SCR_H     equ 600
BB_STRIDE equ 3200
RAM_PAL   equ 0x200200
TASK_TBL  equ 0x207000
IRQ_STATE equ 0x208000
KBD_RING  equ 0x208100
MOU_RING  equ 0x208200
IDT_ADDR  equ 0x209000
SYS_OUT   equ 0x230000
SYS_META  equ 0x230800

hal_halt:
    mov dx, 0x604
    mov ax, 0x2000
    out dx, ax
    mov dx, 0xB004
    out dx, ax
    mov dx, 0x4004
    mov ax, 0x3400
    out dx, ax
    cli
.hlt_loop:
    hlt
    jmp .hlt_loop

hal_reboot:
    cli
    mov ecx, 0x10000
.rb_wait:
    in al, 0x64
    test al, 2
    loopnz .rb_wait
    mov al, 0xFE
    out 0x64, al
    lidt [rel null_idt]
    int3
    jmp hal_halt

hal_pal:
    mov eax, edi
    mov eax, [RAM_PAL + rax * 4]
    ret

hal_set_theme:
    ; edi = theme_id (0=Platinum, 1=Graphite, 2=Amber, 3=Paper)
    push rsi
    push rdi
    mov eax, edi
    lea rsi, [rel palette]
    mov edi, RAM_PAL
    mov ecx, 23
    cld
    rep movsd
    test eax, eax
    jz .st_done
    cmp eax, 3
    ja .st_done
    dec eax
    imul eax, 40
    lea rsi, [rel theme_overrides]
    add rsi, rax
    lea rdx, [rel theme_slots]
    mov ecx, 10
.st_loop:
    movzx r8d, byte [rdx]
    inc rdx
    lodsd
    mov [RAM_PAL + r8 * 4], eax
    loop .st_loop
.st_done:
    pop rdi
    pop rsi
    ret

; Shared rect clipper: clips (edi=x, esi=y, edx=w, ecx=h) -> CF=1 if empty, else clipped (edi,esi,edx,ecx) + r10=BACKBUF ptr
clip_rect:
    add edx, edi
    add ecx, esi
    test edi, edi
    jns .x0_ok
    xor edi, edi
.x0_ok:
    test esi, esi
    jns .y0_ok
    xor esi, esi
.y0_ok:
    cmp edx, SCR_W
    jle .x1_ok
    mov edx, SCR_W
.x1_ok:
    cmp ecx, SCR_H
    jle .y1_ok
    mov ecx, SCR_H
.y1_ok:
    sub edx, edi
    jle .empty
    sub ecx, esi
    jle .empty
    mov eax, esi
    imul eax, BB_STRIDE
    lea r10, [BACKBUF + rax + rdi * 4]
    clc
    ret
.empty:
    stc
    ret

hal_fill_rect:
    call clip_rect
    jc .ret
    mov eax, [RAM_PAL + r8 * 4]
    mov r11d, ecx
    cld
.row:
    mov rdi, r10
    mov ecx, edx
    rep stosd
    add r10, BB_STRIDE
    dec r11d
    jnz .row
.ret:
    ret

hal_blit_rect:
    call clip_rect
    jc .ret
    mov r9d, [0x5010]
    imul esi, r9d
    lea eax, [rsi + rdi * 4]
    mov r11, [0x5000]
    add r11, rax
    mov eax, ecx
    cld
.row:
    mov rsi, r10
    mov rdi, r11
    mov ecx, edx
    rep movsd
    add r10, BB_STRIDE
    add r11, r9
    dec eax
    jnz .row
.ret:
    ret

hal_icon_row:
    ; edi = icon_id (0..6), esi = row (0..11) -> eax = 12-bit row mask
    imul edi, 24
    lea rcx, [rel icon_bitmaps]
    add rcx, rdi
    movzx eax, word [rcx + rsi * 2]
    ret

hal_cursor_row:
    movzx eax, dil
    lea rcx, [rel cursor_bitmap]
    mov eax, [rcx + rax * 4]
    ret

hal_scancode:
    xor eax, eax
    cmp dil, 58
    jae .done
    movzx ecx, dil
    lea rdx, [rel sc_normal]
    test sil, sil
    jz .load
    lea rdx, [rel sc_shifted]
.load:
    movzx eax, byte [rdx + rcx]
.done:
    ret

; ============================================================================
hal_ps2_init:
    mov ecx, 64
.drain0:
    in al, 0x64
    test al, 1
    jz .enable_aux
    in al, 0x60
    loop .drain0
.enable_aux:
    call .wait_in
    mov al, 0xA8
    out 0x64, al

    call .wait_in
    mov al, 0x20
    out 0x64, al
    call .wait_out
    in al, 0x60
    and al, 0xCF
    or al, 0x43
    mov r8b, al

    call .wait_in
    mov al, 0x60
    out 0x64, al
    call .wait_in
    mov al, r8b
    out 0x60, al

    mov r9b, 0xF6
    call .mouse_cmd
    mov r9b, 0xF4
    call .mouse_cmd

    mov ecx, 32
.drain1:
    in al, 0x64
    test al, 1
    jz .init_done
    in al, 0x60
    loop .drain1
.init_done:
    ret

.mouse_cmd:
    call .wait_in
    mov al, 0xD4
    out 0x64, al
    call .wait_in
    mov al, r9b
    out 0x60, al
    call .wait_out
    in al, 0x60
    ret

.wait_in:
    mov ecx, 0x10000
.wi_loop:
    in al, 0x64
    test al, 2
    loopnz .wi_loop
    ret

.wait_out:
    mov ecx, 0x10000
.wo_loop:
    in al, 0x64
    test al, 1
    loopz .wo_loop
    ret

hal_rtc_read:
    mov ecx, 0x10000
.uip_wait:
    mov al, 0x0A
    out 0x70, al
    in al, 0x71
    test al, 0x80
    loopnz .uip_wait

    mov al, 0x0B
    out 0x70, al
    in al, 0x71
    mov r8b, al

    xor r9, r9
    lea rsi, [rel rtc_regs]
    mov r10d, 6
.rtc_loop:
    lodsb
    mov r11b, al
    out 0x70, al
    in al, 0x71
    mov dl, al
    cmp r11b, 4
    jne .no_mask
    and al, 0x7F
.no_mask:
    test r8b, 4
    jnz .is_bin
    mov cl, al
    shr cl, 4
    movzx ecx, cl
    imul ecx, 10
    and eax, 0x0F
    add eax, ecx
    jmp .conv_ok
.is_bin:
    movzx eax, al
.conv_ok:
    cmp r11b, 9
    jne .not_yr
    add eax, 2000
.not_yr:
    cmp r11b, 4
    jne .pack
    test r8b, 2
    jnz .pack
    test dl, 0x80
    jz .hr_am
    cmp al, 12
    je .pack
    add al, 12
    jmp .pack
.hr_am:
    cmp al, 12
    jne .pack
    xor eax, eax
.pack:
    shl r9, 8
    or r9, rax
    dec r10d
    jnz .rtc_loop
    mov rax, r9
    ret

rtc_regs:
    db 9, 8, 7, 4, 2, 0

hal_str_ptr:
    lea rax, [rel str_pool]
    test edi, edi
    jz .done
.skip:
    cmp byte [rax], 0
    lea rax, [rax + 1]
    jne .skip
    dec edi
    jnz .skip
.done:
    ret

; ============================================================================
; Stage 6: 64-bit IDT, Exception Panic Screen, 8259 PIC, PIT 100 Hz, Syscall
; ============================================================================

set_idt_gate:
    ; rdi = vector (0..255), rax = handler addr, dl = type_attr
    mov rcx, rdi
    shl rcx, 4
    add rcx, IDT_ADDR
    mov [rcx], ax                  ; offset 0..15
    mov word [rcx + 2], 0x0008     ; kernel code selector
    mov byte [rcx + 4], 0          ; IST = 0
    mov [rcx + 5], dl              ; type_attr (0x8E or 0xEE)
    mov r8, rax
    shr r8, 16
    mov [rcx + 6], r8w             ; offset 16..31
    shr r8, 16
    mov [rcx + 8], r8d             ; offset 32..63
    mov dword [rcx + 12], 0        ; reserved
    ret

hal_irq_init:
    cli
    ; 1. Fill all 256 IDT entries with spurious handler
    xor edi, edi
    lea rax, [rel isr_spurious]
    mov dl, 0x8E
.fill_spurious:
    call set_idt_gate
    inc edi
    cmp edi, 256
    jb .fill_spurious

    ; 2. Install CPU exception stubs 0..31 (fixed 10-byte stride, zero pointer table)
    xor edi, edi
    lea rax, [rel exc_stub_0]
.fill_exc:
    push rax
    mov dl, 0x8E
    call set_idt_gate
    pop rax
    add rax, 10
    inc edi
    cmp edi, 32
    jb .fill_exc

    ; 3. Install hardware IRQs (32=PIT, 33=KBD, 44=MOUSE) and syscall (0x80)
    mov edi, 32
    lea rax, [rel isr_irq0]
    mov dl, 0x8E
    call set_idt_gate

    mov edi, 33
    lea rax, [rel isr_irq1]
    mov dl, 0x8E
    call set_idt_gate

    mov edi, 44
    lea rax, [rel isr_irq12]
    mov dl, 0x8E
    call set_idt_gate

    mov edi, 0x80
    lea rax, [rel isr_syscall]
    mov dl, 0xEE
    call set_idt_gate

    ; 4. Load IDTR
    lidt [rel idtr_desc]

    ; 5. Program PIT channel 0 to 100 Hz (1193182 / 100 ~= 11932 = 0x2E9C)
    mov al, 0x36
    out 0x43, al
    mov al, 0x9C
    out 0x40, al
    mov al, 0x2E
    out 0x40, al

    ; 6. Remap 8259 PIC (Master -> 0x20..0x27, Slave -> 0x28..0x2F)
    mov al, 0x11
    out 0x20, al
    out 0x80, al
    out 0xA0, al
    out 0x80, al

    mov al, 0x20
    out 0x21, al
    out 0x80, al
    mov al, 0x28
    out 0xA1, al
    out 0x80, al

    mov al, 0x04
    out 0x21, al
    out 0x80, al
    mov al, 0x02
    out 0xA1, al
    out 0x80, al

    mov al, 0x01
    out 0x21, al
    out 0x80, al
    out 0xA1, al
    out 0x80, al

    ; Unmask IRQ0 (PIT), IRQ1 (KBD), IRQ2 (cascade) on Master; IRQ12 (Mouse) on Slave
    mov al, 0xF8
    out 0x21, al
    mov al, 0xEF
    out 0xA1, al

    sti
    ret

isr_spurious:
    iretq

isr_irq0:
    push rax
    push rcx
    inc qword [IRQ_STATE]              ; pit_ticks++
    mov dword [IRQ_STATE + 0x18], 1    ; sched_need_resched = 1
    mov eax, [IRQ_STATE + 0x1C]        ; active_task_slot
    and eax, 7
    shl eax, 6
    inc qword [TASK_TBL + 8 + rax]     ; active task ticks++
    mov al, 0x20
    out 0x20, al
    pop rcx
    pop rax
    iretq

isr_irq1:
    push rax
    push rcx
    push rdx
    in al, 0x64
    test al, 0x01
    jz .irq1_eoi
    test al, 0x20                      ; never steal an AUX mouse byte
    jnz .irq1_eoi
    in al, 0x60
    mov ecx, [IRQ_STATE + 0x20]        ; kbd_head
    mov edx, ecx
    inc dl
    movzx edx, dl
    cmp edx, [IRQ_STATE + 0x24]        ; ring full?
    je .irq1_eoi
    and ecx, 0xFF
    mov [KBD_RING + rcx], al
    mov [IRQ_STATE + 0x20], edx
    inc qword [IRQ_STATE + 0x08]       ; irq1_count++
.irq1_eoi:
    mov al, 0x20
    out 0x20, al
    pop rdx
    pop rcx
    pop rax
    iretq

isr_irq12:
    push rax
    push rcx
    push rdx
    push r8
    mov r8d, 16                        ; drain up to 16 queued AUX bytes per IRQ
.irq12_drain:
    in al, 0x64
    and al, 0x21
    cmp al, 0x21
    jne .irq12_eoi
    in al, 0x60
    mov ecx, [IRQ_STATE + 0x28]        ; mouse_head
    mov edx, ecx
    inc dl
    movzx edx, dl
    cmp edx, [IRQ_STATE + 0x2C]        ; drop only on full ring (never overwrite tail)
    je .irq12_next
    and ecx, 0xFF
    mov [MOU_RING + rcx], al
    mov [IRQ_STATE + 0x28], edx
    inc qword [IRQ_STATE + 0x10]       ; irq12_count++
.irq12_next:
    dec r8d
    jnz .irq12_drain
.irq12_eoi:
    mov al, 0x20
    out 0xA0, al
    out 0x20, al
    pop r8
    pop rdx
    pop rcx
    pop rax
    iretq

; Extended int 0x80 syscall handler:
; rax = num: 0/1=SYS_WRITE(rdi=buf,rsi=len or 0 for NUL), 2=SYS_YIELD,
;            3=SYS_EXIT(rdi=code), 4=SYS_GETPID, 5=SYS_UPTIME
isr_syscall:
    push rcx
    push rdx
    push rsi
    push rdi
    inc qword [IRQ_STATE + 0x30]       ; syscall_count++
    test rax, rax
    jz .sys_write
    cmp rax, 1
    je .sys_write
    cmp rax, 2
    je .sys_yield
    cmp rax, 3
    je .sys_exit
    cmp rax, 4
    je .sys_getpid
    cmp rax, 5
    je .sys_uptime
    mov rax, -1
    jmp .sys_ret
.sys_write:
    mov rcx, rsi
    mov rsi, rdi
    ; Stage 10B: Syscall pointer & bounds guard when running external binaries
    cmp dword [SYS_META + 0x18], 0
    je .sw_guard_ok
    cmp rsi, 0x240000
    jb .sw_bad_ptr
    cmp rsi, 0x250000
    jae .sw_bad_ptr
    mov eax, 0x250000
    sub eax, esi
    cmp ecx, eax
    ja .sw_bad_ptr
    jmp .sw_guard_ok
.sw_bad_ptr:
    mov rax, -1
    jmp .sys_ret
.sw_guard_ok:
    test rcx, rcx
    jnz .sw_len_ok
    ; Compute NUL-terminated length (capped at 512 B)
    xor ecx, ecx
.sw_strlen:
    cmp ecx, 512
    jae .sw_len_ok
    cmp byte [rsi + rcx], 0
    je .sw_len_ok
    inc ecx
    jmp .sw_strlen
.sw_len_ok:
    mov r8d, ecx
    cmp dword [SYS_META + 0x18], 0     ; user_running?
    je .sw_serial
    mov edx, [SYS_META]                ; sys_out_len
    test ecx, ecx
    jz .sw_done
.sw_buf_loop:
    cmp edx, 2040
    jae .sw_buf_done
    lodsb
    mov [SYS_OUT + rdx], al
    inc edx
    dec ecx
    jnz .sw_buf_loop
.sw_buf_done:
    mov [SYS_META], edx
    mov byte [SYS_OUT + rdx], 0
    jmp .sw_done
.sw_serial:
    mov dx, 0x3F8
    test ecx, ecx
    jz .sw_done
.sw_loop:
    lodsb
    out dx, al
    dec ecx
    jnz .sw_loop
.sw_done:
    mov eax, r8d                       ; return bytes written
    jmp .sys_ret
.sys_yield:
    mov dword [IRQ_STATE + 0x18], 1
    mov rax, [IRQ_STATE]               ; return pit_ticks
    jmp .sys_ret
.sys_exit:
    cmp dword [SYS_META + 0x18], 0     ; user_running?
    je .se_task
    mov [SYS_META + 0x08], rdi         ; user_exit_code
    mov dword [SYS_META + 0x18], 0     ; user_running = 0
    lea rax, [rel hal_exec_user_done]
    mov [rsp + 32], rax                ; patch IRETQ RIP
    mov rax, [SYS_META + 0x10]
    mov [rsp + 56], rax                ; patch IRETQ RSP
    jmp .sys_ret
.se_task:
    cmp rdi, 3
    jb .se_done
    cmp rdi, 8
    jae .se_done
    shl rdi, 6
    mov dword [TASK_TBL + 4 + rdi], 3  ; SLEEP
.se_done:
    xor eax, eax
    jmp .sys_ret
.sys_getpid:
    mov eax, [IRQ_STATE + 0x1C]
    inc eax
    jmp .sys_ret
.sys_uptime:
    mov rax, [IRQ_STATE]
.sys_ret:
    pop rdi
    pop rsi
    pop rdx
    pop rcx
    iretq

hal_exec_user:
    ; rdi = entry point address in USER_EXEC_BUF -> returns exit code in rax
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov dword [SYS_META], 0            ; sys_out_len = 0
    mov qword [SYS_META + 0x08], 0     ; user_exit_code = 0
    mov [SYS_META + 0x10], rsp         ; user_saved_rsp
    mov dword [SYS_META + 0x18], 1     ; user_running = 1
    call rdi
hal_exec_user_done:
    mov dword [SYS_META + 0x18], 0     ; user_running = 0
    mov rax, [SYS_META + 0x08]         ; return user_exit_code
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

hal_hello_ptr:
    lea rax, [rel hello_bin_data]
    ret

hal_hello_len:
    mov eax, hello_bin_end - hello_bin_data
    ret

; Stage 10C: PC Speaker tone via PIT Channel 2 (0x42/0x43/0x61)
hal_beep:
    ; edi = PIT divisor (1193182 / freq_hz), esi = duration in 100 Hz PIT ticks
    test edi, edi
    jz .bp_ret
    mov al, 0xB6
    out 0x43, al
    mov eax, edi
    out 0x42, al
    shr eax, 8
    out 0x42, al
    in al, 0x61
    or al, 0x03
    out 0x61, al
    mov r8, [IRQ_STATE]
    mov ecx, 0x200000
.bp_wait:
    mov rax, [IRQ_STATE]
    sub rax, r8
    cmp eax, esi
    jae .bp_off
    pause
    dec ecx
    jnz .bp_wait
.bp_off:
    in al, 0x61
    and al, 0xFC
    out 0x61, al
.bp_ret:
    ret

hal_syscall:
    ; rdi=num, rsi=a1, rdx=a2, rcx=a3 -> rax=num, rdi=a1, rsi=a2, rdx=a3
    mov rax, rdi
    mov rdi, rsi
    mov rsi, rdx
    mov rdx, rcx
    int 0x80
    ret

; Self-contained 64-bit CPU Exception Panic Screen (zero Blood dependency!)
%macro EXC_NOERR 1
exc_stub_%1:
    push qword 0
    push qword %1
    jmp near exc_common
    times 10 - ($ - exc_stub_%1) nop
%endmacro

%macro EXC_ERR 1
exc_stub_%1:
    push qword %1
    jmp near exc_common
    times 10 - ($ - exc_stub_%1) nop
%endmacro

EXC_NOERR 0
EXC_NOERR 1
EXC_NOERR 2
EXC_NOERR 3
EXC_NOERR 4
EXC_NOERR 5
EXC_NOERR 6
EXC_NOERR 7
EXC_ERR   8
EXC_NOERR 9
EXC_ERR   10
EXC_ERR   11
EXC_ERR   12
EXC_ERR   13
EXC_ERR   14
EXC_NOERR 15
EXC_NOERR 16
EXC_ERR   17
EXC_NOERR 18
EXC_NOERR 19
EXC_NOERR 20
EXC_ERR   21
EXC_NOERR 22
EXC_NOERR 23
EXC_NOERR 24
EXC_NOERR 25
EXC_NOERR 26
EXC_NOERR 27
EXC_NOERR 28
EXC_NOERR 29
EXC_NOERR 30
EXC_NOERR 31

exc_common:
    cli
    mov r12, [rsp]          ; vector
    mov r13, [rsp + 8]      ; error code
    mov r14, [rsp + 16]     ; faulting RIP
    mov r15, cr2            ; faulting CR2
    mov [IRQ_STATE + 0x38], r12
    and rsp, -16

    ; Deep crimson background + dark bordered panic box
    xor edi, edi
    xor esi, esi
    mov edx, SCR_W
    mov ecx, SCR_H
    mov r8d, 18
    call hal_fill_rect

    mov edi, 80
    mov esi, 140
    mov edx, 640
    mov ecx, 240
    mov r8d, 5
    call hal_fill_rect

    ; Title + 4 diagnostic register rows (looped for size)
    mov r8d, 110
    mov r9d, 165
    lea rsi, [rel panic_hdr]
    call .panic_str

    push r15
    push r14
    push r13
    push r12
    mov r12, rsp
    lea rsi, [rel panic_labels]
    mov r13d, 4
    mov r14d, 205
.p_rows:
    mov r8d, 110
    mov r9d, r14d
    call .panic_str
    mov rax, [r12]
    add r12, 8
    call .panic_hex
    add r14d, 25
    dec r13d
    jnz .p_rows

    mov r8d, 110
    mov r9d, 320
    lea rsi, [rel panic_hlt]
    call .panic_str

    xor edi, edi
    xor esi, esi
    mov edx, SCR_W
    mov ecx, SCR_H
    call hal_blit_rect
.panic_hang:
    cli
    hlt
    jmp .panic_hang

.panic_ch:
    ; al=char, r8d=x, r9d=y (clobbers rax,rcx,rdx,rdi,r10,r11)
    push rsi
    mov dx, 0x3F8
    out dx, al
    movzx esi, al
    shl esi, 4
    add esi, 0x6000
    xor ecx, ecx
.pc_row:
    movzx edx, byte [rsi + rcx]
    lea r10d, [r9d + ecx]
    imul r10d, BB_STRIDE
    lea r10, [BACKBUF + r10 + r8 * 4]
    mov edi, 8
.pc_col:
    test dl, 0x80
    jz .pc_skip
    mov dword [r10], 0x00FFFFFF
.pc_skip:
    shl dl, 1
    add r10, 4
    dec edi
    jnz .pc_col
    inc ecx
    cmp ecx, 16
    jb .pc_row
    add r8d, 9
    pop rsi
    ret

.panic_str:
    lodsb
    test al, al
    jz .ps_done
    call .panic_ch
    jmp .panic_str
.ps_done:
    mov dx, 0x3F8
    mov al, 10
    out dx, al
    ret

.panic_hex:
    mov rbx, rax
    mov ebp, 16
.ph_loop:
    rol rbx, 4
    mov al, bl
    and al, 0x0F
    add al, '0'
    cmp al, '9'
    jbe .ph_emit
    add al, 7
.ph_emit:
    call .panic_ch
    dec ebp
    jnz .ph_loop
    mov dx, 0x3F8
    mov al, 10
    out dx, al
    ret

; ============================================================================
; Stage 7/9: Unified Multi-Disk ATA PIO LBA28 Driver (Primary/Slave/Secondary)
; hal_ata_io(edi=lba, rsi=buf, edx=flags) -> eax=1 ok, 0 fail
;   flags: bit0=write, bit1=slave(0xF0), bit2=secondary(0x170/0x376), bit3=fast_probe
; ============================================================================

ata_wait_not_bsy:
    lea edx, [r11d + 7]
    mov ecx, r10d
.awb_loop:
    in al, dx
    test al, 0x80
    jz .awb_ok
    pause
    dec ecx
    jnz .awb_loop
    stc
    ret
.awb_ok:
    clc
    ret

ata_wait_drq:
    lea edx, [r11d + 7]
    mov ecx, r10d
.awd_loop:
    in al, dx
    test al, 0x21            ; ERR or DF
    jnz .awd_fail
    test al, 0x80            ; BSY
    jnz .awd_next
    test al, 0x08            ; DRQ
    jnz .awd_ok
.awd_next:
    pause
    dec ecx
    jnz .awd_loop
.awd_fail:
    stc
    ret
.awd_ok:
    clc
    ret

hal_ata_io:
    push rbx
    push r12
    mov r12d, edx            ; flags
    mov r11d, 0x1F0
    mov r9d, 0x3F6
    test r12d, 4
    jz .ai_ports_ok
    mov r11d, 0x170
    mov r9d, 0x376
.ai_ports_ok:
    mov r10d, 0x100000
    test r12d, 8
    jz .ai_tmo_ok
    mov r10d, 0x4000
.ai_tmo_ok:
    ; Disable ATA IRQ (nIEN=1)
    mov dx, r9w
    mov al, 0x02
    out dx, al

    ; Select drive (0xE0 master / 0xF0 slave) + LBA bits 24..27
    mov eax, edi
    shr eax, 24
    and al, 0x0F
    or al, 0xE0
    test r12d, 2
    jz .ai_master
    or al, 0x10
.ai_master:
    lea edx, [r11d + 6]
    out dx, al

    ; 400ns settle delay
    mov dx, r9w
    in al, dx
    in al, dx
    in al, dx
    in al, dx

    ; Floating-bus / missing-drive check
    lea edx, [r11d + 7]
    in al, dx
    test al, al
    jz .ai_fail
    cmp al, 0xFF
    je .ai_fail

    call ata_wait_not_bsy
    jc .ai_fail

    lea edx, [r11d + 2]
    mov al, 1
    out dx, al
    lea edx, [r11d + 3]
    mov eax, edi
    out dx, al
    lea edx, [r11d + 4]
    shr eax, 8
    out dx, al
    lea edx, [r11d + 5]
    shr eax, 8
    out dx, al
    lea edx, [r11d + 7]
    mov al, 0x20
    test r12d, 1
    jz .ai_cmd
    mov al, 0x30
.ai_cmd:
    out dx, al

    call ata_wait_drq
    jc .ai_fail

    mov dx, r11w
    mov ecx, 256
    cld
    test r12d, 1
    jnz .ai_write
    mov rdi, rsi
    rep insw
    jmp .ai_ok
.ai_write:
.aw_pio:
    lodsw
    out dx, ax
    loop .aw_pio
    lea edx, [r11d + 7]
    mov al, 0xE7             ; CACHE FLUSH
    out dx, al
    call ata_wait_not_bsy
.ai_ok:
    mov eax, 1
    jmp .ai_ret
.ai_fail:
    xor eax, eax
.ai_ret:
    pop r12
    pop rbx
    ret

section .rodata.hal
idtr_desc:
    dw 4095
    dq IDT_ADDR

panic_hdr:    db "*** RATTUS OS KERNEL PANIC ***", 0
panic_labels: db "VEC: 0x", 0, "ERR: 0x", 0, "RIP: 0x", 0, "CR2: 0x", 0
panic_hlt:    db "SYSTEM HALTED.", 0

null_idt:
    dw 0
    dq 0

hello_bin_data:
    incbin "build/hello.bin"
hello_bin_end:

palette:
    dd 0x003A4452   ; 0  Desktop matte steel-slate (NeXTSTEP/BeOS inspired)
    dd 0x00323B48   ; 1  Desktop subtle 2x2 stipple
    dd 0x00D8DBE0   ; 2  Platinum chrome taskbar / frame / toolbar
    dd 0x00E4E6EA   ; 3  Raised platinum button face
    dd 0x00C2C6CE   ; 4  Pressed / active platinum button & calc op
    dd 0x0023272E   ; 5  Active window charcoal titlebar
    dd 0x00F6F7F8   ; 6  Light paper interior (Notepad / Files / SysInfo)
    dd 0x00181B20   ; 7  Dark graphite terminal & Calc LCD well
    dd 0x006C727D   ; 8  3D dark bevel shadow / divider
    dd 0x003B5E8C   ; 9  Classic Prussian steel-blue accent
    dd 0x00EFEFED   ; 10 Warm white text on dark titlebar / Shell
    dd 0x005C6370   ; 11 Muted slate ink on light surfaces
    dd 0x002E7D4F   ; 12 Forest green ([DISK] / light-surface OK)
    dd 0x00B87D28   ; 13 Warm brass / ochre highlight
    dd 0x00B83B3B   ; 14 Muted terracotta red (Calc C / error / [Del])
    dd 0x0014171C   ; 15 Outer crisp frame, drop shadow & cursor outline
    dd 0x00FFFFFF   ; 16 Pure white 3D top/left bevel highlight & cursor fill
    dd 0x00E9ECEF   ; 17 Alternating light row tint in Files
    dd 0x007F1D1D   ; 18 Panic crimson
    dd 0x0016181D   ; 19 Deep charcoal primary ink on platinum / paper
    dd 0x0078C690   ; 20 Soft phosphor sage text inside dark Shell & Calc LCD
    dd 0x00E0B060   ; 21 Soft phosphor amber headers inside dark Shell
    dd 0x008A909B   ; 22 Inactive window warm-grey titlebar

theme_slots:
    db 0, 1, 2, 3, 4, 5, 6, 9, 17, 19

theme_overrides:
    ; 1 = Graphite
    dd 0x00252930, 0x001E2228, 0x003A404A, 0x00484F5B, 0x002E333B
    dd 0x00181B20, 0x002B3038, 0x005C7FA3, 0x00333942, 0x00EAECEF
    ; 2 = Amber
    dd 0x003D362E, 0x00342E27, 0x00DDD5C7, 0x00E8E1D5, 0x00C7BCAE
    dd 0x0033291E, 0x00F7F3EB, 0x009A6324, 0x00ECE5D8, 0x00231C14
    ; 3 = Paper
    dd 0x00B8BEC6, 0x00A9B0B9, 0x00E6E8EC, 0x00F2F4F6, 0x00CDD2D9
    dd 0x002F3540, 0x00FFFFFF, 0x002F4F75, 0x00F0F2F5, 0x00111317

; 7 custom original 12x12 1-bit pixel icons (168 B total)
icon_bitmaps:
    ; 0: Rattus OS crest (mouse/rat silhouette)
    dw 0x606, 0xF0F, 0x9F9, 0x696, 0x204, 0x5AA, 0x204, 0x4F2, 0x462, 0x204, 0x1F8, 0x000
    ; 1: Shell (>_)
    dw 0xFFE, 0x802, 0x902, 0x882, 0x842, 0x882, 0x902, 0x802, 0x87A, 0x802, 0xFFE, 0x000
    ; 2: Notepad (folded page + lines)
    dw 0x7E0, 0x430, 0x428, 0x43C, 0x404, 0x5F4, 0x404, 0x5F4, 0x404, 0x5B4, 0x404, 0x7FC
    ; 3: Calc (screen + keypad)
    dw 0x7FE, 0x402, 0x5FE, 0x402, 0x552, 0x402, 0x552, 0x402, 0x552, 0x402, 0x7FE, 0x000
    ; 4: SysInfo (CPU chip)
    dw 0x248, 0x7FE, 0xC03, 0x5FA, 0xD0B, 0x50A, 0xD0B, 0x5FA, 0xC03, 0x7FE, 0x248, 0x000
    ; 5: Files (folder)
    dw 0x7C0, 0x820, 0xFFE, 0x802, 0x802, 0x802, 0x802, 0x802, 0x802, 0x802, 0xFFE, 0x000
    ; 6: Settings (sliders)
    dw 0x000, 0x080, 0xFFE, 0x080, 0x000, 0x010, 0xFFE, 0x010, 0x000, 0x200, 0xFFE, 0x200

cursor_bitmap:
    dd (0x8000 << 16) | 0x0000
    dd (0xC000 << 16) | 0x0000
    dd (0xE000 << 16) | 0x4000
    dd (0xF000 << 16) | 0x6000
    dd (0xF800 << 16) | 0x7000
    dd (0xFC00 << 16) | 0x7800
    dd (0xFE00 << 16) | 0x7C00
    dd (0xFF00 << 16) | 0x7E00
    dd (0xFF80 << 16) | 0x7F00
    dd (0xFFC0 << 16) | 0x7F80
    dd (0xFFE0 << 16) | 0x7C00
    dd (0xF600 << 16) | 0x6C00
    dd (0xE780 << 16) | 0x4300
    dd (0xC780 << 16) | 0x0300
    dd (0x83C0 << 16) | 0x0180
    dd (0x0380 << 16) | 0x0000

sc_normal:
    db 0, 27, '1','2','3','4','5','6','7','8','9','0','-','=', 8, 9
    db 'q','w','e','r','t','y','u','i','o','p','[',']', 13, 0
    db 'a','s','d','f','g','h','j','k','l',';', 39,'`', 0, '\'
    db 'z','x','c','v','b','n','m',',','.','/', 0, '*', 0, ' '

sc_shifted:
    db 0, 27, '!','@','#','$','%','^','&','*','(',')','_','+', 8, 9
    db 'Q','W','E','R','T','Y','U','I','O','P','{','}', 13, 0
    db 'A','S','D','F','G','H','J','K','L',':','"','~', 0, '|'
    db 'Z','X','C','V','B','N','M','<','>','?', 0, '*', 0, ' '

str_pool:
    db "Rattus OS", 0                                         ; 0
    db "Shell", 0                                             ; 1
    db "Notepad", 0                                           ; 2
    db "Calc", 0                                              ; 3
    db "SysInfo", 0                                           ; 4
    db "Rattus OS 6.1 (64-bit Blood Kernel)", 0                 ; 5
    db "Type 'help' for commands.", 0                         ; 6
    db "help ver mem cpu heap ps df sync ls cp edit", 0       ; 7
    db "cat write rm run hexdump net ping fetch scan", 0      ; 8
    db "Unknown command. Type 'help'.", 0                     ; 9
    db "OS:   Rattus OS 6.1 (x86-64)", 0                      ; 10
    db "Kern: Blood 0.0.28 Heap/WP/NX", 0                     ; 11
    db "CPU:  ", 0                                            ; 12
    db "Vendor: ", 0                                          ; 13
    db "RAM:  ", 0                                            ; 14
    db "GFX:  800x600x32 VBE LFB", 0                          ; 15
    db "Core: ", 0                                            ; 16
    db "Up ", 0                                               ; 17
    db "Save", 0                                              ; 18
    db "NOTE.TXT", 0                                          ; 19
    db "Saved!", 0                                            ; 20
    db "README.TXT", 0                                        ; 21
    db "Rattus OS 6.1 - 64-bit Graphical Desktop OS", 10, "Blood 0.0.28 + Heap/WP/NX + ATA PIO.", 10, "Built by Gemini + Antigravity.", 0 ; 22
    db "Not found.", 0                                        ; 23
    db "Usage: cat/rm/run/hexdump <file> | write <f> <txt>", 0 ; 24
    db " MB (E820: ", 0                                       ; 25
    db " regs", 0                                             ; 26
    db " B / ", 0                                             ; 27
    db " B", 0                                                ; 28
    db "Disk: ", 0                                            ; 29
    db "Wrote ", 0                                            ; 30
    db "Removed.", 0                                          ; 31
    db "RAMFS full.", 0                                       ; 32
    db "ERR: DIV/0", 0                                        ; 33
    db "789/456*123-C0=+", 0                                  ; 34
    db "Built by Gemini + Antigravity", 0                     ; 35
    db "(empty)", 0                                           ; 36
    db "Load", 0                                              ; 37
    db "Clr", 0                                               ; 38
    db "Model:  ", 0                                          ; 39
    db "Uptime: ", 0                                          ; 40
    db " UTC", 0                                              ; 41
    db "/16  ", 0                                             ; 42
    db "RAM: ", 0                                             ; 43
    db " MB usable | E820: ", 0                              ; 44
    db " KB)", 0                                              ; 45
    db "  0x", 0                                              ; 46
    db " (", 0                                                ; 47
    db "Type here. Click Save -> NOTE.TXT", 0                 ; 48
    db "Files", 0                                             ; 49
    db "Sync", 0                                              ; 50
    db "Synced!", 0                                           ; 51
    db "Open", 0                                              ; 52
    db "Del", 0                                               ; 53
    db "[DISK]", 0                                            ; 54
    db "[RAM]", 0                                             ; 55
    db "compositor", 0                                        ; 56
    db "shell", 0                                             ; 57
    db "sysmon", 0                                            ; 58
    db "bg_worker", 0                                         ; 59
    db "idle", 0                                              ; 60
    db "RUN", 0                                               ; 61
    db "READY", 0                                             ; 62
    db "SLEEP", 0                                             ; 63
    db "PID NAME       STATE TICKS", 0                        ; 64
    db "FS: RattusFS v1 (ATA PIO LBA 63..127)", 0             ; 65
    db "FS: RAMFS only (no ATA)", 0                           ; 66
    db "ATA PIO", 0                                           ; 67
    db "No ATA disk.", 0                                      ; 68
    db "IRQ0=", 0                                             ; 69
    db " IRQ1=", 0                                            ; 70
    db " IRQ12=", 0                                           ; 71
    db " SYS=", 0                                             ; 72
    db " ticks @100Hz)", 0                                    ; 73
    db "Synced ", 0                                           ; 74
    db " files (sync #", 0                                    ; 75
    db "Files: ", 0                                           ; 76
    db " Used: ", 0                                           ; 77
    db " B / 32000 B", 0                                      ; 78
    db "Run", 0                                               ; 79
    db " B  Disk: 65536 B  Syncs: ", 0                        ; 80
    db "FREE", 0                                              ; 81
    db "HELLO.BIN", 0                                         ; 82
    db "[EXIT ", 0                                            ; 83
    db "]", 0                                                 ; 84
    db "No RTL8139 NIC found.", 0                             ; 85
    db "NIC: RTL8139 (PCI 00:", 0                             ; 86
    db " IO 0x", 0                                            ; 87
    db "MAC: ", 0                                             ; 88
    db "IP:  10.0.2.15/24  GW: 10.0.2.2", 0                   ; 89
    db "RX:  ", 0                                             ; 90
    db " pkts  TX: ", 0                                       ; 91
    db " pkts", 0                                             ; 92
    db "PING ", 0                                             ; 93
    db ": 56 data bytes", 0                                   ; 94
    db "64B from ", 0                                         ; 95
    db ": seq=", 0                                            ; 96
    db " ttl=", 0                                             ; 97
    db " t=", 0                                               ; 98
    db "ms", 0                                                ; 99
    db "Request timeout.", 0                                  ; 100
    db "ARP timeout.", 0                                      ; 101
    db " RTL8139", 0                                          ; 102
    db "Net:  RTL8139 10.0.2.15", 0                           ; 103
    db "Net:  none", 0                                        ; 104
    db "00:", 0                                               ; 105
    db "Settings", 0                                          ; 106
    db "THEME.CFG", 0                                         ; 107
    db "Theme:", 0                                            ; 108
    db "Pattern:", 0                                          ; 109
    db "Platinum", 0                                          ; 110
    db "Graphite", 0                                          ; 111
    db "Amber", 0                                             ; 112
    db "Paper", 0                                             ; 113
    db "Stipple", 0                                           ; 114
    db "Solid", 0                                             ; 115
    db "Grid", 0                                              ; 116
    db "Install to Disk", 0                                   ; 117
    db "Click again: CONFIRM", 0                              ; 118
    db "Target: ATA ", 0                                      ; 119
    db "No target ATA disk.", 0                               ; 120
    db "Run 'install confirm'", 0                             ; 121
    db "Installed 64 KB OK!", 0                               ; 122
    db "Slave", 0                                             ; 123
    db "Sec", 0                                               ; 124
    db "Sound: ON", 0                                         ; 125
    db "Sound: OFF", 0                                        ; 126
    db "FW:  ON (drop=", 0                                    ; 127
    db ")", 0                                                 ; 128
    db "[SHIELD] FW:ON WP:", 0                                ; 129
    db " SYSCALL:GUARDED", 0                                  ; 130
    db "CORE:OK (0x", 0                                       ; 131
    db "CORE:MOD (0x", 0                                      ; 132
    db ") HELLO.BIN:OK", 0                                    ; 133
    db ") HELLO.BIN:MOD", 0                                   ; 134
    db "DNS fail.", 0                                         ; 135
    db "TCP fail.", 0                                         ; 136
    db "No response.", 0                                      ; 137
    db "GET ", 0                                              ; 138
    db " HTTP/1.0", 13, 10, "Host: ", 0                       ; 139
    db 13, 10, "Connection: close", 13, 10, 13, 10, 0         ; 140
    db "Horizon", 0                                           ; 141
    db "Usage: fetch <host[:port]> [path]", 0                 ; 142
    db " NX:", 0                                              ; 143
    db "ON", 0                                                ; 144
    db "OFF", 0                                               ; 145
    db "Heap: ", 0                                            ; 146
    db " KB free, blocks=", 0                                 ; 147
    db ", test=OK", 0                                         ; 148
    db ", test=FAIL", 0                                       ; 149
    db "Bad IP.", 0                                           ; 150
