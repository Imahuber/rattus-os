# Rattus OS 2.0 — 11.0 KB Persistent Multitasking 64-Bit Desktop OS

![Rattus OS 2.0 Desktop](docs/screenshot_v2.png)

> **AI-Built Transparency Disclosure:** Rattus OS was designed, engineered, and verified exclusively by **Gemini + Antigravity** (zero Claude or ChatGPT) in **Blood `0.0.28`** + minimal bare-metal x86-64 `nasm` assembly, with **zero libc** and **zero external runtime dependencies**. Released under the **MIT License** (see [LICENSE](LICENSE)).

**Rattus OS 2.0** is a real, bootable, interrupt-driven, multitasking baseline x86-64 graphical desktop operating system with **persistent ATA PIO disk storage** and a **GUI File Manager**. Its **OS Core** (`MBR + Stage 2 ZX0+BCJ stub + compressed kernel`) fits in **11,264 bytes (11.0 KB / 22 sectors)** — **130.9× smaller than KolibriOS / MenuetOS (1.44 MB)** — while keeping a crisp, full-resolution **800×600×32bpp** desktop with the built-in **0-byte-on-disk BIOS 8×16 VGA ROM font**.

---

## Exact Byte Budget vs. KolibriOS

| Component | Size | Notes |
|---|---:|---|
| **MBR Boot Sector** (`boot/mbr.asm`) | **512 B** | Disk load (INT 13h LBA), BIOS 8×16 VGA ROM font copy, BIOS E820 RAM map, VBE 800×600×32bpp LFB, Fast A20, 4 GiB 4-level page tables, 64-bit Long Mode switch |
| **Stage 2 Decompressor** (`boot/stage2.asm`) | **189 B** | 64-bit self-extracting **ZX0** decompressor + bijective x86 `E8` BCJ reverse CALL filter (unpacks kernel straight to `0x100000`) |
| **Kernel Payload (ZX0+BCJ)** | **10,172 B** | Compresses the **16,532 B** uncompressed Blood `0.0.28` + NASM HAL kernel to **61.5%** (bit-exact self-verified at build time) |
| **Raw Combined OS Core** | **10,873 B** | `512 + 189 + 10,172` bytes |
| **OS Core (512 B-padded)** | **11,264 B** | **11.0 KB (22 sectors)** — **130.9× smaller than KolibriOS (1,474,560 B)** |
| **Total Disk Image** (`build/rattus-os.img`) | **65,536 B** | **64.0 KB (128 sectors)**: 32 KB OS Core Zone (LBA `0..62`) + **32 KB persistent RattusFS v1 partition** (LBA `63..127`) |

---

## What Boots & Works in 11.0 KB OS Core

### Stage 6 — Real 64-Bit Kernel Core
- **256-Entry 64-Bit IDT (`lidt` @ `0x209000`):** Full CPU exception handlers (vectors `0..31`) rendering a crimson **Kernel Panic Screen** (vector, error code, faulting `RIP`, `CR2`) to both the framebuffer and COM1 serial — zero silent triple-faults.
- **8259 PIC Remap + 100 Hz PIT Timer:** Vectors `32..47`, unmasking **IRQ0 (PIT 100 Hz)**, **IRQ1 (PS/2 keyboard ring buffer)**, and **IRQ12 (PS/2 mouse ring buffer)**. The kernel sleeps with `sti; hlt` when idle.
- **Multitasking Task Table & `int 0x80` Syscall Stub:** 5 concurrent kernel tasks (`compositor`, `shell`, `sysmon`, `bg_worker`, `idle`) tracked with live `RUN`/`READY`/`SLEEP` states, context switches, and hardware tick counts via Shell `ps`, plus real `int 0x80` dispatch (`SYS_WRITE`, `SYS_READ`, `SYS_YIELD`, `SYS_EXIT`, `SYS_GETPID`).

### Stage 7 — Persistent Disk Storage & GUI File Manager
- **Primary ATA PIO LBA28 Driver (`0x1F0..0x1F7`):** Reads/writes 512-byte sectors with `nIEN` polling and `CACHE FLUSH` (`0xE7`) directly to the **RattusFS v1** partition (superblock @ LBA `63`, 16 × 2 KB file slots @ LBA `64..127`).
- **Full Reboot Persistence:** Every Shell `write`, `rm`, `sync`, Notepad `[Save]`, and Files `[Del]` flushes immediately to disk and survives full QEMU restarts.
- **5 Built-In Desktop Apps (all in Blood `0.0.28`):**
  - **Shell:** `help`, `ver`, `mem` (E820), `cpu` (`CPUID`), `ps` (live tasks/IRQs/syscalls), `df` (RattusFS/ATA usage), `sync`, `ls`, `cat`, `write`, `rm`, `uptime`, `date` (CMOS RTC), `cls`, `reboot`, `halt`.
  - **Files:** GUI file manager showing all disk files, byte sizes, emerald **`[DISK]`** persistence badges, `[Sync]` button, `[Open]` directly into **Notepad**, and `[Del]`.
  - **Notepad:** Multi-line editor opening/saving any file on disk (`NOTE.TXT` by default), with `[Save]`, `[Load]`, and `[Clr]`.
  - **Calc:** Clickable 4×4 GUI + keyboard 64-bit integer calculator (`+ - * / C =`) with `ERR: DIV/0`.
  - **SysInfo:** Live hardware monitor (version, Blood/IDT/ATA stack, `CPUID`, E820 RAM, VBE mode, Core bytes, disk count, uptime).

---

## Build, Automated QA Judge & Run

### Prerequisites
- `blood` (`0.0.28`), `clang`, `llvm-link`, `ld.lld`, `objcopy`, `nasm`, `qemu-system-x86_64`, `python3` + `Pillow`

### Build
```bash
./build.sh
```
Produces `build/rattus-os-core.bin` (11,264 B) and `build/rattus-os.img` (65,536 B) with bit-exact ZX0+BCJ self-verification.

### Run Automated Ruthless QA Judge (`tools/judge.py`)
```bash
python3 tools/judge.py
```
Verifies:
1. Size audit (`MBR == 512 B`, `OS Core <= 24 KB`, `Disk == 64 KB`)
2. Multi-RAM boot (`-m 64M` & `-m 256M`), real `IDT=0000000000209000 00000fff`, zero 64-bit CPU exceptions
3. Multitasking & IRQs (`ps` lists all 5 tasks, `IRQ0` advances, `SYS > 0`, `df` shows `RattusFS v1` / `ATA PIO`)
4. **Two-boot reboot persistence** (`PERSIST.TXT` -> `SURVIVED_REBOOT` across full QEMU restarts)
5. GUI mouse tests (**Calc** `9*9=81` & `/0=ERR: DIV/0`, **Files** `[DISK]` badges & drag test, **Notepad** `[Save]` -> reboot persistence on `NOTE.TXT`) and captures `docs/screenshot_v2.png`

### Run Interactively in QEMU
```bash
./run.sh
```

---

## Hardware Flashing Safety Warning

> **CAUTION:** Writing a raw disk image with `dd` **permanently destroys all data** on the target device. Always test in QEMU (`./run.sh`) first, double-check the exact target USB block device with `lsblk`, and use Legacy BIOS boot mode. Never run `dd` against your internal OS drive.

```bash
# Replace /dev/sdX carefully with your target USB block device
sudo dd if=build/rattus-os.img of=/dev/sdX bs=512 status=progress conv=fsync
```

---

## Project Layout
- `boot/mbr.asm` — 512-byte MBR (INT 13h LBA load, BIOS 8×16 font, E820, VBE, Long Mode)
- `boot/stage2.asm` — 189-byte 64-bit ZX0 + bijective x86 `E8` BCJ decompressor stub
- `boot/hal.asm` — Minimal bare-metal x86-64 HAL (IDT, exception panic screen, 8259 PIC, PIT 100 Hz, IRQ1/IRQ12 rings, `int 0x80` syscall stub, ATA PIO LBA28 driver, CPUID, blits, PS/2, CMOS RTC, palette, cursor, scancodes, string pool)
- `kernel/main.blood` — Pure freestanding Blood `0.0.28` kernel (multitasking task table, RattusFS v1, compositor, 5 apps)
- `kernel/hal_inline.ll` — Inlineable LLVM IR RAM/volatile/port/math primitives for `-Oz` IPO
- `kernel/linker.ld` — Flat 1 MiB (`0x100000`) kernel linker script
- `tools/zx0_pack.c` — Optimal dynamic-programming ZX0 + bijective `E8` BCJ compressor with bit-exact verifier
- `tools/judge.py` — Automated multi-boot QEMU QA judge

## License
MIT License — see [LICENSE](LICENSE).
