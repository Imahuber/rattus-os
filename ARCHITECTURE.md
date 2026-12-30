# Rattus OS — Technical Architecture

## Target Hardware & Boot Path
- **Architecture:** x86-64 (boots in `qemu-system-x86_64` and real PC/laptop hardware via USB `.img`).
- **Stage 1 Bootloader (`nasm`, <= 512 bytes):** Hardware-mandated 512-byte MBR sector (`0x55AA` signature) — loads Stage 2 / compressed kernel via BIOS INT 13h LBA extensions, switches to VESA/VBE linear framebuffer (or UEFI GOP in dual-boot variant), enters 64-bit Long Mode (GDT + minimal identity page tables), and jumps to Blood `kmain`.
- **Optional Self-Decompressing Stub:** Tiny LZMA/ZX0/aPLib decompressor (~150–400 bytes of x86 assembly) decompressing the Blood kernel + GUI into RAM at boot to crush on-disk image size.
- **Core Kernel (Blood `0.0.28` -> Freestanding LLVM IR -> `ld.lld`):**
  - Zero `libc`, zero Linux syscalls (`--emit ir` + `opt -Oz` + `llc -mtriple=x86_64-unknown-none-elf`).
  - Tiny `nasm` HAL (Hardware Abstraction Layer) for privileged CPU instructions (`inb`/`outb`, `lidt`, `cli`/`sti`, `hlt`, `rdtsc`, ISR stubs).
  - Framebuffer compositor + dirty-rect renderer + compact 1-bit bitmap/stroke font (zero external font files).
  - PS/2 keyboard + PS/2 mouse drivers, PIT/APIC timer, cooperative/preemptive scheduler, bump+free-list physical/heap allocator.
  - Window manager (movable/closable windows, taskbar, cursor, minimal terminal + system monitor + text pad + hex/memory inspector).
