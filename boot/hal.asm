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
global hal_glyph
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

; hal_glyph(ascii: u8) -> u16 (15-bit 3x5 packed glyph)
hal_glyph:
    xor eax, eax
    cmp dil, 'A'
    jb .chk_num
    cmp dil, 'Z'
    ja .chk_sym
    sub dil, 'A'
    movzx ecx, dil
    lea rdx, [rel font_az]
    movzx eax, word [rdx + rcx*2]
    ret
.chk_num:
    cmp dil, '0'
    jb .chk_sym
    cmp dil, '9'
    ja .chk_sym
    sub dil, '0'
    movzx ecx, dil
    lea rdx, [rel font_09]
    movzx eax, word [rdx + rcx*2]
    ret
.chk_sym:
    cmp dil, '>'
    je .gt
    cmp dil, '.'
    je .dot
    cmp dil, '-'
    je .dash
    ret
.gt:
    mov eax, 0x4114
    ret
.dot:
    mov eax, 0x0002
    ret
.dash:
    mov eax, 0x01C0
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

; hal_str_ch(offset: u32) -> u8 (reads NUL-terminated string pool)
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
font_az:
    dw 0x2BFA, 0x6BEA, 0x3A4B, 0x6B6E, 0x79C7, 0x79C4, 0x3A5B, 0x5BFA
    dw 0x724F, 0x124E, 0x5B5A, 0x4927, 0x5FFA, 0x5FDA, 0x2B6A, 0x6BE4
    dw 0x2B7B, 0x6BFA, 0x389E, 0x7249, 0x5B6F, 0x5B6A, 0x5BFA, 0x5A9A
    dw 0x5A49, 0x729F
font_09:
    dw 0x2B6A, 0x264F, 0x62AF, 0x629E, 0x5BE1, 0x789E, 0x39EF, 0x7292
    dw 0x2BEA, 0x2BE9

sc_table:
    db 0, 0, '1','2','3','4','5','6','7','8','9','0','-', 0, 8, 0
    db 'Q','W','E','R','T','Y','U','I','O','P', 0, 0, 13, 0
    db 'A','S','D','F','G','H','J','K','L', 0, 0, 0, 0, 0
    db 'Z','X','C','V','B','N','M', 0, '.', 0, 0, 0, 0, ' '

; Compact NUL-terminated string pool (exact offsets: 0=RATTUS OS 0.2, 14=SHELL, 20=RATTUS OS 0.2 BLOOD X86-64, 47=HELP VER MEM CLS HALT, 69=800X600 32BPP 64-BIT)
str_pool:
    db "RATTUS OS 0.2", 0              ; offset 0
    db "SHELL", 0                      ; offset 14
    db "RATTUS OS 0.2 BLOOD X86-64", 0 ; offset 20
    db "HELP VER MEM CLS HALT", 0      ; offset 47
    db "800X600 32BPP 64-BIT", 0       ; offset 69
