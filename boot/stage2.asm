default abs
[BITS 64]
[ORG 0x7E00]

%ifndef IMG_BYTES
%define IMG_BYTES 0
%endif
%ifndef RAW_BYTES
%define RAW_BYTES 0
%endif

KERNEL_ADDR equ 0x100000

; Entered directly in 64-bit Long Mode from the 512-byte MBR!
start64:
    push 0x10
    pop rax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov esp, 0x90000

    ; 1. Decompress ZX0 kernel payload -> 0x100000 (1 MiB)
    lea rsi, [rel zx0_payload]
    mov edi, KERNEL_ADDR
    mov al, 0x80
    mov ebp, 1
    cld
.literals:
    call .elias
    rep movsb
    call .get_bit
    jc .new_offset
.copy_last:
    call .elias
.do_copy:
    push rsi
    mov rsi, rdi
    sub rsi, rbp
    rep movsb
    pop rsi
    call .get_bit
    jc .new_offset
    jmp .literals
.new_offset:
    call .elias
    dec ecx
    cmp cl, 255
    je .bcj_start
    movzx edx, byte [rsi]
    inc rsi
    shl ecx, 7
    shr edx, 1
    lea ebp, [rcx + rdx + 1]
    push 1
    pop rcx
    jc .got_len
.len_loop:
    call .get_bit
    adc rcx, rcx
    call .get_bit
    jnc .len_loop
.got_len:
    inc rcx
    jmp .do_copy

.elias:
    push 1
    pop rcx
.elias_loop:
    call .get_bit
    jc .ret
    call .get_bit
    adc rcx, rcx
    jmp .elias_loop
.get_bit:
    add al, al
    jnz .ret
    lodsb
    adc al, al
.ret:
    ret

    ; 2. Bijective x86 E8 BCJ reverse pass on [0x100000 .. rdi) and jump to kernel!
.bcj_start:
    mov esi, KERNEL_ADDR
    sub edi, esi
    xor ebx, ebx
.bcj_loop:
    lea eax, [ebx + 5]
    cmp eax, edi
    ja .bcj_done
    cmp byte [rsi + rbx], 0xE8
    jne .bcj_next
    sub [rsi + rbx + 1], eax
    mov ebx, eax
    jmp .bcj_loop
.bcj_next:
    inc ebx
    jmp .bcj_loop
.bcj_done:
    mov edi, 0x5008
    mov dword [rdi], 800
    mov dword [rdi + 4], 600
    mov dword [rdi + 24], IMG_BYTES
    mov dword [rdi + 28], RAW_BYTES
    jmp rsi

zx0_payload:
    incbin "build/kernel.zx0"
