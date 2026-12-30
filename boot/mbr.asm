[BITS 16]
[ORG 0x7C00]

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    mov [boot_drive], dl

    ; Load Stage 2 + Blood Kernel via BIOS INT 13h Extended Read (LBA)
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
    db 0x10         ; size of DAP
    db 0            ; unused
    dw 3            ; exact kernel sectors
    dw 0x7E00       ; offset
    dw 0x0000       ; segment
    dq 1            ; starting LBA sector

times 510 - ($ - $$) db 0
dw 0xAA55
