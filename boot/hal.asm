default abs
[BITS 64]

section .text.entry
global kernel_entry
extern rattus_blood_main

; Entry point at 0x100000 (1 MiB) — runs inside ZX0-compressed payload!
kernel_entry:
    ; Zero kernel state RAM (0x200000..0x240000 = 256 KiB)
    mov edi, 0x200000
    xor eax, eax
    mov ecx, 0x8000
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
    call rattus_blood_main
    jmp hal_halt

section .text.hal
global hal_halt
global hal_reboot
global hal_pal
global hal_fill_rect
global hal_blit_rect
global hal_cursor_row
global hal_scancode
global hal_ps2_init
global hal_rtc_read
global hal_str_ptr

BACKBUF   equ 0x400000
SCR_W     equ 800
SCR_H     equ 600
BB_STRIDE equ 3200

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
    lea rcx, [rel palette]
    mov eax, [rcx + rax * 4]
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
    mov r8d, r8d
    lea r9, [rel palette]
    mov eax, [r9 + r8 * 4]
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
    and al, 0xCC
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

section .rodata.hal
null_idt:
    dw 0
    dq 0

palette:
    dd 0x000B0F17   ; 0  Desktop deep obsidian
    dd 0x00131B2B   ; 1  Desktop subtle grid dot
    dd 0x00161E2E   ; 2  Top taskbar surface
    dd 0x001E293B   ; 3  Inactive button / inactive titlebar / calc num
    dd 0x0026354D   ; 4  Active button / calc op
    dd 0x000F172A   ; 5  Active titlebar
    dd 0x00131C2B   ; 6  Window body
    dd 0x00090E18   ; 7  Recessed input/LCD/clock well
    dd 0x00334155   ; 8  Subtle border / divider
    dd 0x0038BDF8   ; 9  Sky accent
    dd 0x00F1F5F9   ; 10 Primary white text
    dd 0x0094A3B8   ; 11 Muted slate secondary text
    dd 0x004ADE80   ; 12 Emerald green
    dd 0x00FACC15   ; 13 Amber gold
    dd 0x00EF4444   ; 14 Coral red
    dd 0x0005080F   ; 15 Drop shadow & cursor outline
    dd 0x00FFFFFF   ; 16 Pure white cursor fill
    dd 0x001A2538   ; 17 Toolbar strip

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
    db "Rattus OS 1.0 (64-bit Blood Kernel)", 0                 ; 5
    db "Type 'help' for commands.", 0                         ; 6
    db "help ver mem cpu ls cat write rm", 0                  ; 7
    db "uptime date cls reboot halt", 0                       ; 8
    db "Unknown command. Type 'help'.", 0                     ; 9
    db "OS:   Rattus OS 1.0 (x86-64)", 0                      ; 10
    db "Kern: Blood 0.0.28 + NASM HAL", 0                     ; 11
    db "CPU:  ", 0                                            ; 12
    db "Vendor: ", 0                                          ; 13
    db "RAM:  ", 0                                            ; 14
    db "GFX:  800x600x32 VBE LFB", 0                          ; 15
    db "Img:  ", 0                                            ; 16
    db "Up ", 0                                               ; 17
    db "Save", 0                                              ; 18
    db "NOTE.TXT", 0                                          ; 19
    db "Saved!", 0                                            ; 20
    db "README.TXT", 0                                        ; 21
    db "Rattus OS 1.0 - 64-bit Graphical Desktop OS", 10, "Kernel in Blood 0.0.28 + bare-metal x86-64 HAL.", 10, "Built by Gemini + Antigravity.", 0 ; 22
    db "Not found.", 0                                        ; 23
    db "Usage: cat <file> | write <file> <text>", 0           ; 24
    db " MB (E820: ", 0                                       ; 25
    db " regs", 0                                             ; 26
    db " B / ", 0                                             ; 27
    db " B", 0                                                ; 28
    db "FS:   ", 0                                            ; 29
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
