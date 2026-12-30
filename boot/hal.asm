default abs
[BITS 64]
section .text.hal
global hal_poke32
global hal_outb
global hal_halt
global hal_fb_addr
global hal_fb_width
global hal_fb_height
global hal_fb_pitch

hal_poke32:
    mov [rdi], esi
    ret

hal_outb:
    mov dx, di
    mov al, sil
    out dx, al
    ret

hal_halt:
    cli
.loop:
    hlt
    jmp .loop

hal_fb_addr:
    mov rax, [0x5000]
    ret

hal_fb_width:
    mov eax, [0x5008]
    ret

hal_fb_height:
    mov eax, [0x500C]
    ret

hal_fb_pitch:
    mov eax, [0x5010]
    ret
