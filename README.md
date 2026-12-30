# Rattus OS 1.0 — 8.0 KB 64-Bit Graphical Desktop OS

![Rattus OS 1.0 Desktop](docs/screenshot.png)

> **AI-Built Transparency Disclosure:** Rattus OS was designed, engineered, and verified exclusively by **Gemini + Antigravity** (zero Claude or ChatGPT) in **Blood `0.0.28`** + minimal bare-metal x86-64 `nasm` assembly, with **zero libc** and **zero external runtime dependencies**.

**Rattus OS 1.0** is a real, bootable, baseline x86-64 graphical desktop operating system packed into an **8,192-byte (8.0 KB / 16-sector)** raw disk image — **180.0× smaller than KolibriOS / MenuetOS (1.44 MB)** — while keeping a crisp, full-resolution **800×600×32bpp** desktop with the built-in **0-byte-on-disk BIOS 8×16 VGA ROM font**.

---

## World-Record Byte Breakdown

| Component | Size | Notes |
|---|---:|---|
| **MBR Boot Sector** (`boot/mbr.asm`) | **512 B** | Disk load (INT 13h LBA), BIOS 8×16 VGA ROM font copy, BIOS E820 RAM map, VBE 800×600×32bpp LFB, Fast A20, 4 GiB 4-level page tables, 64-bit Long Mode switch |
| **Stage 2 Decompressor** (`boot/stage2.asm`) | **189 B** | 64-bit self-extracting **ZX0** decompressor + bijective x86 `E8` BCJ reverse CALL filter (unpacks kernel straight to `0x100000`) |
| **Kernel Payload (ZX0+BCJ)** | **7,474 B** | Compresses the **11,312 B** uncompressed Blood `0.0.28` + NASM HAL kernel to **66.1%** (bit-exact self-verified at build time) |
| **Raw Combined Image** | **8,175 B** | `512 + 189 + 7,474` bytes |
| **Final Bootable `.img`** | **8,192 B** | **8.0 KB exact (16 sectors)** — **180.0× smaller than KolibriOS (1,474,560 B)** |

---

## What Boots & Works in 8.0 KB

- **Real Bare-Metal x86-64 Boot:** Boots directly in `qemu-system-x86_64` or real x86-64 PC hardware (baseline `x86-64` ISA only — no SSE/AVX/BMI2 required).
- **Zero-Flicker Double-Buffered Compositor:** Software backbuffer (`800×600×32bpp`) + union-rect PS/2 cursor blits with clean save-under restore (zero ghost trails, zero tearing).
- **Multi-Window Desktop & Taskbar:**
  - 4 concurrent windows (**Shell**, **Notepad**, **Calc**, **SysInfo**) with drop shadows, Z-order focus, smooth titlebar dragging, `[X]` close buttons, and top taskbar launchers.
  - Live **CMOS RTC Hardware Clock** (`HH:MM:SS`) in the top-right taskbar.
- **Full PS/2 Mouse & Keyboard Drivers:** 3-byte 8042 auxiliary mouse packet state machine with auto-resync; full US QWERTY normal + Shift + Caps Lock + Backspace keyboard driver.
- **In-Memory Filesystem (RAMFS):** 16 file slots (2 KB each), pre-seeded with `README.TXT`, shared live across **Shell** and **Notepad**.
- **Built-In Apps (all in Blood `0.0.28`):**
  - **Shell:** 13 live commands — `help`, `ver`, `mem` (real BIOS E820 usable RAM & regions), `cpu` (real `CPUID` vendor & brand), `ls`, `cat <file>`, `write <file> <text>`, `rm <file>`, `uptime`, `date` (live CMOS RTC), `cls`, `reboot` (8042 + triple-fault reset), and `halt` (ACPI shutdown + `hlt`).
  - **Notepad:** Multi-line editor with wrapping/scrolling, vertical caret, `[Save]` -> `NOTE.TXT`, `[Load]`, and `[Clr]`.
  - **Calc:** Clickable 4×4 GUI + keyboard 64-bit signed 4-function integer calculator (`+ - * / C =`) with `ERR: DIV/0` protection.
  - **SysInfo:** Real-time hardware monitor showing OS version, Blood/HAL stack, `CPUID` vendor & model, E820 RAM MB & regions, VBE framebuffer mode, exact `.img` / uncompressed kernel bytes, RAMFS file count, and live uptime.

---

## Build & Run

### Prerequisites
- `blood` (`0.0.28`), `clang`, `llvm-link`, `ld.lld`, `objcopy`, `nasm`, `qemu-system-x86_64`

### Build the 8.0 KB Disk Image
```bash
./build.sh
```
Produces `build/rattus-os.img` (8,192 bytes) and runs bit-exact ZX0+BCJ decompression verification on every build.

### Run in QEMU
```bash
./run.sh
```

### Flash to Real x86-64 Hardware (Legacy BIOS USB Boot)
```bash
# Replace /dev/sdX carefully with your target USB block device
sudo dd if=build/rattus-os.img of=/dev/sdX bs=512 status=progress conv=fsync
```

---

## Project Layout
- `boot/mbr.asm` — 512-byte MBR (INT 13h LBA load, BIOS 8×16 font, E820, VBE, Long Mode)
- `boot/stage2.asm` — 189-byte 64-bit ZX0 + bijective x86 `E8` BCJ decompressor stub
- `boot/hal.asm` — Minimal bare-metal x86-64 HAL (CPUID, clipped blits, PS/2 init, CMOS RTC, palette, cursor, scancodes, string pool)
- `kernel/main.blood` — Pure freestanding Blood `0.0.28` kernel (window manager, compositor, RAMFS, Shell, Notepad, Calc, SysInfo)
- `kernel/hal_inline.ll` — Inlineable LLVM IR RAM/port/math primitives for `-Oz` IPO
- `kernel/linker.ld` — Flat 1 MiB (`0x100000`) kernel linker script
- `tools/zx0_pack.c` — Optimal dynamic-programming ZX0 + bijective `E8` BCJ compressor with built-in bit-exact verifier
