# Rattus OS — Master Engineering & Size-Optimization Rules

**Project:** Rattus OS — an ultra-tiny, real, bootable x86-64 operating system with a full graphical desktop (GUI), written from scratch in Blood + minimal bare-metal boot assembly.
**Current Phase:** Stage 9 / v4.0 Complete & Judge-Verified (**15,360 bytes / 15.0 KB OS Core / 30 sectors** — 96.0× smaller than KolibriOS; Hybrid BIOS+UEFI `BOOTX64.EFI`, 12×12 icons, persisted 4-theme `Settings`, built-in disk installer, 12/12 `tools/judge.py` passing).
**Transparency Rule:** If ever published publicly on GitHub, explicitly disclose that Rattus OS is AI-built / vibe-coded.

## Hard Rules (Every Commit & Every PR)
1. **Zero Bloat / Zero Gimmicks:** No PSX gimmicks, no decorative branding spam, no unused assets, no dead code. Only put "Rattus OS" where the OS itself genuinely needs its name.
2. **Every Byte Counts (Mandatory Size Gate):** Every step, commit, and PR MUST measure and log exact byte sizes (boot sector, kernel `.text`/`.rodata`/`.bss`, uncompressed payload, compressed image, and final `.img` size) and actively strip/compress/optimize anything that can be made smaller before moving to the next phase.
3. **100% Real Bare Metal (Zero Fakes):** Never simulate an OS inside a Linux terminal or host window. Every build MUST produce a real bootable x86-64 `.img` verified live in `qemu-system-x86_64` (and flashable to a real USB drive).
4. **Blood-First Kernel Pipeline:** Write kernel subsystems (memory, interrupts/scheduler, framebuffer compositor, vector font, window manager, PS/2 keyboard & mouse, shell, RAMFS/FAT) in Blood `0.0.28`, compiled via `blood build --emit ir` -> LLVM `opt -Oz` -> `llc -mtriple=x86_64-unknown-none-elf -code-model=kernel` -> `ld.lld --gc-sections`, linked with minimal `nasm` boot + IDT/GDT/CPU-port assembly stubs.
5. **Step-by-Step Discipline:** Never attempt to build the entire OS in one shot. Finish, boot-verify in QEMU, and byte-golf each milestone before starting the next.
