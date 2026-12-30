[BITS 16]
section .stage2
global stage2_entry
extern rattus_blood_main

FB_INFO_ADDR equ 0x5000
VBE_INFO_BUF equ 0x5200
VBE_MODE_BUF equ 0x5400

stage2_entry:
    ; Copy built-in BIOS 8x16 VGA ROM font (256 glyphs = 4096 bytes) to 0x6000 (0 bytes on disk!)
    push es
    mov ax, 0x1130
    mov bh, 0x06
    int 0x10
    push ds
    push es
    pop ds
    mov si, bp
    xor ax, ax
    mov es, ax
    mov di, 0x6000
    mov cx, 2048
    cld
    rep movsw
    pop ds
    pop es

    ; Query VBE controller info (0x4F00) and find 800x600x32bpp LFB mode
    mov dword [VBE_INFO_BUF], 0x32454256 ; "VBE2"
    mov ax, 0x4F00
    mov di, VBE_INFO_BUF
    int 0x10
    cmp ax, 0x004F
    jne vbe_fallback

    mov si, [VBE_INFO_BUF + 14]     ; mode list offset
    mov fs, [VBE_INFO_BUF + 16]     ; mode list segment

.next_mode:
    mov cx, [fs:si]
    cmp cx, 0xFFFF
    je vbe_fallback
    add si, 2

    push si
    push fs
    mov ax, 0x4F01
    mov di, VBE_MODE_BUF
    int 0x10
    pop fs
    pop si
    cmp ax, 0x004F
    jne .next_mode

    ; Check LFB supported (bit 7 of attributes)
    test word [VBE_MODE_BUF], 0x0080
    jz .next_mode
    ; Check 800x600x32bpp
    cmp word [VBE_MODE_BUF + 18], 800
    jne .next_mode
    cmp word [VBE_MODE_BUF + 20], 600
    jne .next_mode
    cmp byte [VBE_MODE_BUF + 25], 32
    jne .next_mode

    ; Save framebuffer info to 0x5000: [fb_addr:u64, w:u32, h:u32, pitch:u32]
    mov eax, [VBE_MODE_BUF + 40]    ; PhysBasePtr
    mov [FB_INFO_ADDR + 0], eax
    mov dword [FB_INFO_ADDR + 4], 0
    mov dword [FB_INFO_ADDR + 8], 800
    mov dword [FB_INFO_ADDR + 12], 600
    movzx eax, word [VBE_MODE_BUF + 16] ; BytesPerScanLine (pitch)
    mov [FB_INFO_ADDR + 16], eax

    ; Set VBE mode with LFB bit (0x4000)
    mov ax, 0x4F02
    mov bx, cx
    or bx, 0x4000
    int 0x10
    jmp enter_long_mode

vbe_fallback:
    ; Fallback: Bochs/QEMU standard 0x118 or VGA 0x13
    mov dword [FB_INFO_ADDR + 0], 0xFD000000
    mov dword [FB_INFO_ADDR + 4], 0
    mov dword [FB_INFO_ADDR + 8], 800
    mov dword [FB_INFO_ADDR + 12], 600
    mov dword [FB_INFO_ADDR + 16], 3200

enter_long_mode:
    ; Enable Fast A20
    in al, 0x92
    or al, 2
    out 0x92, al

    ; Build 4-level identity page tables at 0x10000..0x16000 mapping first 4 GiB (2 MiB pages)
    ; PML4 @ 0x10000, PDPT @ 0x11000, 4x PD @ 0x12000..0x15000
    mov ax, 0x1000
    mov es, ax
    xor di, di
    xor eax, eax
    mov cx, 0x3000          ; 6 * 4096 / 4 = 6144 dwords (0x1800), zero 0x3000 dwords
    rep stosd

    ; PML4[0] -> PDPT (0x11000) | Present | RW
    mov dword [es:0x0000], 0x11003

    ; PDPT[0..3] -> PD0..PD3 (0x12000..0x15000) | Present | RW
    mov dword [es:0x1000], 0x12003
    mov dword [es:0x1008], 0x13003
    mov dword [es:0x1010], 0x14003
    mov dword [es:0x1018], 0x15003

    ; Fill 2048 2MiB entries (4 GiB total) in PD0..PD3 starting at es:0x2000
    mov di, 0x2000
    mov eax, 0x00000083     ; Present | RW | PS (2 MiB page)
    mov cx, 2048
.fill_pd:
    mov [es:di], eax
    mov dword [es:di + 4], 0
    add eax, 0x00200000
    add di, 8
    dec cx
    jnz .fill_pd

    xor ax, ax
    mov es, ax

    ; Enable PAE (CR4.PAE = bit 5)
    mov eax, cr4
    or eax, (1 << 5)
    mov cr4, eax

    ; Load PML4 into CR3
    mov eax, 0x10000
    mov cr3, eax

    ; Enable Long Mode in EFER MSR (0xC0000080, bit 8)
    mov ecx, 0xC0000080
    rdmsr
    or eax, (1 << 8)
    wrmsr

    ; Load 64-bit GDT and enable Protected Mode + Paging (CR0.PE | CR0.PG)
    lgdt [gdt64_desc]
    mov eax, cr0
    or eax, 0x80000001
    mov cr0, eax

    jmp 0x08:start64

align 8
gdt64:
    dq 0x0000000000000000   ; null
    dq 0x00AF9A000000FFFF   ; 64-bit code (0x08)
    dq 0x00AF92000000FFFF   ; 64-bit data (0x10)
gdt64_desc:
    dw $ - gdt64 - 1
    dd gdt64

[BITS 64]
start64:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov rsp, 0x90000        ; clean 64-bit kernel stack

    ; Init COM1 serial (0x3F8)
    mov dx, 0x3F9
    xor al, al
    out dx, al
    mov dx, 0x3FB
    mov al, 0x03
    out dx, al

    ; Call pure Blood 0.0.28 kernel entry!
    call rattus_blood_main

.hang:
    cli
    hlt
    jmp .hang
