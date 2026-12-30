[BITS 16]
[ORG 0x7C00]

%ifndef KERNEL_SECTORS
%define KERNEL_SECTORS 30
%endif

FB_INFO_ADDR equ 0x5000
VBE_INFO_BUF equ 0x5200
VBE_MODE_BUF equ 0x5400
E820_BUF     equ 0x5800

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00

    ; 1. Load Stage 2 + ZX0-compressed kernel from LBA 1 -> 0x07E0:0x0000 (0x7E00)
    mov si, dap
    mov ah, 0x42
    int 0x13
    jc disk_err

    ; 2. Copy built-in 0-byte BIOS 8x16 VGA ROM font (4096 B) -> 0x6000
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

    ; 3. Zero boot info block @ 0x5000 (10 dwords) and set fallback LFB/pitch
    mov di, FB_INFO_ADDR
    xor eax, eax
    mov cx, 10
    rep stosd
    mov dword [FB_INFO_ADDR], 0xFD000000
    mov word [FB_INFO_ADDR + 16], 3200

    ; 4. Read real BIOS E820 memory map -> 0x5800
    xor ebx, ebx
    mov di, E820_BUF
    mov si, FB_INFO_ADDR
.e820_next:
    mov eax, 0xE820
    mov ecx, 24
    mov edx, 0x534D4150
    mov byte [di + 20], 1
    int 0x15
    jc .e820_done
    cmp eax, 0x534D4150
    jne .e820_done
    cmp byte [di + 16], 1
    jne .e820_skip
    mov eax, [di + 8]
    add [si + 24], eax
    mov eax, [di + 12]
    adc [si + 28], eax
.e820_skip:
    inc byte [si + 20]
    add di, 24
    cmp byte [si + 20], 64
    jae .e820_done
    test ebx, ebx
    jnz .e820_next
.e820_done:

    ; 5. Query VBE & switch to 800x600x32bpp LFB
    mov di, VBE_INFO_BUF
    mov dword [di], 0x32454256
    mov ax, 0x4F00
    int 0x10
    cmp ax, 0x004F
    jne enter_lm

    mov si, [di + 14]
    mov fs, [di + 16]
    mov di, VBE_MODE_BUF
.next_mode:
    mov cx, [fs:si]
    cmp cx, 0xFFFF
    je enter_lm
    add si, 2
    push si
    push fs
    mov ax, 0x4F01
    int 0x10
    pop fs
    pop si
    cmp ax, 0x004F
    jne .next_mode
    test byte [di], 0x80
    jz .next_mode
    cmp dword [di + 18], (600 << 16) | 800
    jne .next_mode
    cmp byte [di + 25], 32
    jne .next_mode

    mov eax, [di + 40]
    mov [FB_INFO_ADDR], eax
    mov ax, [di + 16]
    mov [FB_INFO_ADDR + 16], ax
    mov ax, 0x4F02
    mov bx, cx
    or bh, 0x40
    int 0x10

enter_lm:
    ; 6. Fast A20 + 4 GiB 2MiB identity page tables @ 0x20000..0x25FFF
    in al, 0x92
    or al, 2
    out 0x92, al

    mov ax, 0x2000
    mov es, ax
    xor di, di
    xor eax, eax
    mov cx, 0x1800
    rep stosd

    mov dword [es:0], 0x21003
    mov eax, 0x22003
    mov di, 0x1000
    mov cl, 4
.pdpt:
    mov [es:di], eax
    add eax, 0x1000
    add di, 8
    dec cl
    jnz .pdpt

    mov di, 0x2000
    mov eax, 0x00000083
    mov cx, 2048
.pd:
    mov [es:di], eax
    add eax, 0x00200000
    add di, 8
    dec cx
    jnz .pd

    mov eax, cr4
    or al, 0x20
    mov cr4, eax
    mov eax, 0x20000
    mov cr3, eax
    mov ecx, 0xC0000080
    rdmsr
    or ah, 1
    wrmsr

    lgdt [gdt64]
    mov eax, cr0
    or eax, 0x80000001
    mov cr0, eax
    jmp 0x08:0x7E00

disk_err:
    hlt
    jmp disk_err

dap:
    db 0x10, 0
    dw KERNEL_SECTORS
    dw 0x0000, 0x07E0
    dq 1

gdt64:
    dw 23
    dd gdt64
    dw 0
    dq 0x00AF9A000000FFFF
    dq 0x00AF92000000FFFF

; Enforce <= 446 bytes so 64-byte MBR partition table (0x1BE..0x1FD) is 100% clean
times 446 - ($ - $$) db 0

%ifdef HYBRID_PART_SECTORS
    ; Partition 1: EFI System Partition (0xEF), starting at LBA 128
    db 0x00, 0xFE, 0xFF, 0xFF, 0xEF, 0xFE, 0xFF, 0xFF
    dd 128
    dd HYBRID_PART_SECTORS
    times 48 db 0
%else
    times 64 db 0
%endif

dw 0xAA55
