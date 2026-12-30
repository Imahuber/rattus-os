[BITS 16]
[ORG 0x7C00]
%ifndef KERNEL_SECTORS
%define KERNEL_SECTORS 8
%endif

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    mov [boot_drive], dl

    mov si, dap
    mov ah, 0x42
    mov dl, [boot_drive]
    int 0x13
    jc disk_err
    jmp 0x0000:0x7E00

disk_err:
    hlt
    jmp disk_err

boot_drive: db 0
align 4
dap:
    db 0x10
    db 0
    dw KERNEL_SECTORS
    dw 0x7E00
    dw 0x0000
    dq 1

times 510 - ($ - $$) db 0
dw 0xAA55
