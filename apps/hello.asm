default rel
[BITS 64]

; External native x86-64 flat binary stored on RattusFS as HELLO.BIN
; Uses real int 0x80 kernel syscalls:
;   4 = SYS_GETPID -> rax = PID
;   5 = SYS_UPTIME -> rax = PIT ticks
;   1 = SYS_WRITE(rdi = buf, rsi = len or 0 for NUL-terminated)
;   3 = SYS_EXIT(rdi = exit code)
start:
    mov eax, 4                  ; SYS_GETPID
    int 0x80
    add al, '0'
    mov [pid_ch], al

    mov eax, 5                  ; SYS_UPTIME
    int 0x80

    mov eax, 1                  ; SYS_WRITE
    lea rdi, [msg]
    xor esi, esi                ; NUL-terminated
    int 0x80

    mov eax, 3                  ; SYS_EXIT
    xor edi, edi                ; exit code 0
    int 0x80

    ret

msg:
    db "Hello from HELLO.BIN (PID="
pid_ch:
    db "0) via int 0x80!", 10, 0
