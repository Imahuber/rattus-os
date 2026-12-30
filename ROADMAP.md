# Rattus OS — Step-by-Step Build Roadmap

- **Phase 0 (DONE):** Toolchain installed (`blood 0.0.28`, `clang`, `opt`, `llc`, `ld.lld`, `nasm`, `objcopy`, `mtools`, `qemu-system-x86_64`, `xorriso`), bare-metal Blood LLVM IR pipeline verified, repo + Drive + Brain synced.
- **Phase 1 — Minimal Bootable Blood Kernel (M1) [DONE — 2,048 bytes (2 KB) verified live in QEMU 800x600x32bpp VESA LFB + COM1 serial]: 512B MBR + Stage 2 Long Mode + HAL + pure Blood 0.0.28 kernel.
- **Phase 2 — Interrupts, Allocator & Kernel Shell (M2):** IDT/PIC/PIT, PS/2 keyboard, physical/heap allocator, 4×6/5×7 inline bitmap font, live shell (`<= 16 KB`).
- **Phase 3 — Full Desktop GUI Compositor (M3):** PS/2 mouse, hardware-smooth dirty-rect window manager, taskbar, movable windows, built-in terminal + text pad + system inspector (`<= 64 KB`).
- **Phase 4 — Compression & Byte-Golfing Pass (M4):** ZX0/LZMA boot decompressor, LLVM `-Oz` + LTO + `--icf=all` + `--gc-sections`, Ghidra disassembly audit for wasted bytes, real USB `.img` hardware boot test.
