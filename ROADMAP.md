# Rattus OS — Step-by-Step Build Roadmap

- **Phase 0 (DONE):** Toolchain installed (`blood 0.0.28`, `clang`, `llvm-link`, `ld.lld`, `nasm`, `objcopy`, `qemu-system-x86_64`), bare-metal Blood LLVM IR pipeline verified, repo + Brain synced.
- **Stage 1 — Minimal Bootable Blood Kernel (M1) [DONE — 2,048 B]:** 512B MBR + Stage 2 Long Mode + HAL + pure Blood `0.0.28` kernel rendering `800×600×32bpp` VESA LFB + COM1 serial.
- **Stage 2 — BIOS 8×16 Font, PS/2 Keyboard & Shell (M2) [DONE — 3,584 B]:** 0-byte BIOS 8×16 VGA ROM font (`INT 10h AX=1130h BH=06h`), PS/2 keyboard input, interactive shell.
- **Stage 3 — Real Windowed Desktop, PS/2 Mouse & CMOS RTC (M3) [DONE — 11,264 B uncompressed]:** 8042 PS/2 mouse driver, zero-flicker double-buffered compositor + union-rect cursor, 4 draggable/focusable/closable windows, taskbar launchers, live CMOS RTC clock.
- **Stage 4 — Full Micro-Apps, RAMFS & Hardware Telemetry (M4) [DONE — 15,872 B uncompressed]:** 16-file RAMFS (`README.TXT` + `NOTE.TXT`), 13-command Shell (`help`, `ver`, `mem` E820, `cpu` CPUID, `ls`, `cat`, `write`, `rm`, `uptime`, `date`, `cls`, `reboot`, `halt`), multi-line Notepad (`[Save]`/`[Load]`/`[Clr]`), 4-function Calculator (`ERR: DIV/0`), live SysInfo monitor.
- **Stage 5 — World-Record ZX0+BCJ Compression & Byte-Golf (M5) [DONE — 8,192 B (8.0 KB / 16 sectors) LIVE & QEMU-VERIFIED]:** All-in-MBR 512B Long Mode loader + 189B 64-bit ZX0 + bijective x86 `E8` BCJ self-extractor + inline LLVM IR HAL IPO unpacking 11,312B uncompressed kernel to 1 MiB — **180.0× smaller than KolibriOS (1.44 MB)**!
