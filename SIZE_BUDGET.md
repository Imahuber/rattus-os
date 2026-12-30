# Rattus OS — World-Record Size Targets & Benchmarks

## Reference Benchmarks
- **KolibriOS / MenuetOS (Assembly, full GUI + apps):** 1.44 MB (1,474,560 bytes) floppy image.
- **Tiny Core Linux (GUI):** ~23 MB.
- **Embedded RTOS kernels (no desktop GUI):** ~6 KB – 30 KB.

## Rattus OS Progressive Size Targets
| Milestone | What Boots & Works | Target Image Size (Compressed `.img`) |
|---|---|---|
| **M1 — Bare Boot** | Real x86-64 boot sector -> 64-bit Long Mode -> Blood `kmain` -> VESA framebuffer pixel test in QEMU | **<= 4 KB** |
| **M2 — Input & Shell** | IDT interrupts, PIT timer, PS/2 keyboard, inline tiny font, interactive bare-metal kernel shell | **<= 16 KB** |
| **M3 — Real Desktop GUI** | PS/2 mouse cursor, dirty-rect compositor, draggable/closable windows, taskbar, live terminal + notepad + RAM/CPU monitor | **<= 64 KB** (22× smaller than KolibriOS!) |
| **M4 — Stretch Record** | Multitasking + minimal RAMFS/FAT read + audio beep/PC speaker + extreme byte-golfing (ZX0/LZMA stub, custom linker script, section merging, zero padding) | **<= 64 KB – 128 KB** full GUI OS |
