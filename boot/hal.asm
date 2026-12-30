default abs
[BITS 64]
section .text.hal
global hal_poke32
global hal_inb
global hal_outb
global hal_halt
global hal_fb_addr
global hal_fb_width
global hal_fb_height
global hal_fb_pitch
global hal_font_row
global hal_scancode
global hal_str_ch
global hal_cmd_get
global hal_cmd_set

hal_poke32:
    mov [rdi], esi
    ret

hal_inb:
    mov dx, di
    xor eax, eax
    in al, dx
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

; hal_font_row(ch: u8, row: u8) -> u8 (reads 8x16 BIOS VGA ROM font copied to 0x6000)
hal_font_row:
    movzx eax, dil
    shl eax, 4
    movzx ecx, sil
    movzx eax, byte [0x6000 + rax + rcx]
    ret

hal_scancode:
    xor eax, eax
    cmp dil, 58
    jae .done
    movzx ecx, dil
    lea rdx, [rel sc_table]
    movzx eax, byte [rdx + rcx]
.done:
    ret

hal_str_ch:
    mov eax, edi
    lea rdx, [rel str_pool]
    movzx eax, byte [rdx + rax]
    ret

hal_cmd_get:
    movzx eax, byte [0x5600 + rdi]
    ret

hal_cmd_set:
    mov [0x5600 + rdi], sil
    ret

section .rodata.font
sc_table:
    db 0, 0, '1','2','3','4','5','6','7','8','9','0','-', 0, 8, 0
    db 'q','w','e','r','t','y','u','i','o','p', 0, 0, 13, 0
    db 'a','s','d','f','g','h','j','k','l', 0, 0, 0, 0, 0
    db 'z','x','c','v','b','n','m', 0, '.', 0, 0, 0, 0, ' '

; Compact NUL-terminated string pool (mixed case, crisp 8x16 BIOS font)
; Offsets:
;   0  : "Rattus OS 0.2" (14 bytes)
;   14 : "Shell" (6 bytes)
;   20 : "Rattus OS 0.2 (x86-64 Blood Kernel)" (36 bytes)
;   56 : "Commands: help, ver, mem, cls, halt" (36 bytes)
;   92 : "Display: 800x600x32bpp | Mode: 64-bit Long Mode" (48 bytes)
;   140: "Unknown command. Type 'help'." (30 bytes)
str_pool:
    db "Rattus OS 0.2", 0
    db "Shell", 0
    db "Rattus OS 0.2 (x86-64 Blood Kernel)", 0
    db "Commands: help, ver, mem, cls, halt", 0
    db "Display: 800x600x32bpp | Mode: 64-bit Long Mode", 0
    db "Unknown command. Type 'help'.", 0
