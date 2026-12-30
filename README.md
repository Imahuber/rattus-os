# Rattus OS 3.0 — 13.5 KB Persistent Multitasking 64-Bit Workstation OS

![Rattus OS 3.0 Desktop](docs/screenshot_v3.png)

> **AI-Built Transparency Disclosure:** Rattus OS was designed, engineered, and verified exclusively by **Gemini + Antigravity** (zero Claude or ChatGPT) in **Blood `0.0.28`** + minimal bare-metal x86-64 `nasm` assembly, with **zero libc** and **zero external runtime dependencies**. Released under the **MIT License** (see [LICENSE](LICENSE)).

**Rattus OS 3.0** is a real, bootable, interrupt-driven, multitasking baseline x86-64 graphical workstation OS with **persistent ATA PIO storage**, **external native binary execution via `int 0x80` syscalls**, **PCI scanning**, and a real **RTL8139 Ethernet + ARP/IPv4/ICMP stack**. Its **OS Core** (`MBR + Stage 2 ZX0+BCJ stub + compressed kernel`) fits in **13,824 bytes (13.5 KB / 27 sectors)** — **106.7× smaller than KolibriOS / MenuetOS (1.44 MB)** — styled in a timeless NeXTSTEP/BeOS-inspired **3D beveled platinum & warm-graphite workstation aesthetic** with the built-in **0-byte-on-disk BIOS 8×16 VGA ROM font**.

---

## Exact Byte Budget vs. KolibriOS

| Component | Size | Notes |
|---|---:|---|
| **MBR Boot Sector** (`boot/mbr.asm`) | **512 B** | Disk load (INT 13h LBA), BIOS 8×16 VGA ROM font copy, BIOS E820 RAM map, VBE 800×600×32bpp LFB, Fast A20, 4 GiB 4-level page tables, 64-bit Long Mode switch |
| **Stage 2 Decompressor** (`boot/stage2.asm`) | **189 B** | 64-bit self-extracting **ZX0** decompressor + bijective x86 `E8` BCJ reverse CALL filter (unpacks kernel straight to `0x100000`) |
| **Embedded `HELLO.BIN`** (`apps/hello.asm`) | **92 B** | Standalone external x86-64 flat binary pre-seeded on RattusFS, invoking real `int 0x80` syscalls |
| **Kernel Payload (ZX0+BCJ)** | **12,876 B** | Compresses the **21,124 B** uncompressed Blood `0.0.28` + NASM HAL kernel to **61.0%** (bit-exact self-verified at build time) |
| **Raw Combined OS Core** | **13,577 B** | `512 + 189 + 12,876` bytes |
| **OS Core (512 B-padded)** | **13,824 B** | **13.5 KB (27 sectors)** — **106.7× smaller than KolibriOS (1,474,560 B)** |
| **Total Disk Image** (`build/rattus-os.img`) | **65,536 B** | **64.0 KB (128 sectors)**: 32 KB OS Core Zone (LBA `0..62`) + **32 KB persistent RattusFS v1 partition** (LBA `63..127`) |

---

## What Boots & Works in 13.5 KB OS Core

### Stage 6 — Real 64-Bit Kernel Core
- **256-Entry 64-Bit IDT (`lidt` @ `0x209000`):** Full CPU exception handlers (`0..31`) rendering a crimson **Kernel Panic Screen** (vector, error code, `RIP`, `CR2` on framebuffer + COM1).
- **8259 PIC + 100 Hz PIT + IRQ Ring Buffers:** Unmasked `IRQ0` (PIT 100 Hz), `IRQ1` (PS/2 keyboard), `IRQ12` (PS/2 mouse), and `sti; hlt` idle sleep.
- **5-Task Scheduler & `int 0x80` Syscall ABI:** `compositor`, `shell`, `sysmon`, `bg_worker`, `idle` tracked via Shell `ps`, with `SYS_WRITE (1)`, `SYS_YIELD (2)`, `SYS_EXIT (3)`, `SYS_GETPID (4)`, `SYS_UPTIME (5)`.

### Stage 7 — Persistent ATA PIO Storage & GUI `Files` Manager
- **Primary ATA PIO LBA28 Driver (`0x1F0..0x1F7`):** `nIEN` polling + `CACHE FLUSH` (`0xE7`) backing **RattusFS v1** (superblock @ LBA `63`, 16 × 2 KB slots @ LBA `64..127`). Every Shell `write`/`rm`/`sync`, Notepad `[Save]`, and Files `[Del]` survives full QEMU restarts.

### Stage 8 — External Binaries, PCI/RTL8139 Networking & Classic Workstation UI
- **Stage 8A (`run <file>`, `hexdump <file>`):** Loads flat x86-64 binaries from RattusFS into `0x240000`, executes them via `int 0x80` syscalls, captures output, and returns cleanly on `SYS_EXIT` (`[EXIT 0]`). Pre-seeded with **`HELLO.BIN`** (`92 B`).
- **Stage 8B (`lspci`, `net`, `ping [ip]`):** Scans PCI bus 0 (`0xCF8`/`0xCFC`), drives **RTL8139 (`10EC:8139`)** with Bus Mastering + DMA RX/TX rings, and implements **Ethernet + ARP + IPv4 + ICMP Echo** (`10.0.2.15/24`, gateway `10.0.2.2`).
- **Stage 8C — Classic Workstation UI:** NeXTSTEP/BeOS-inspired 3D beveled platinum chrome (`#D8DBE0`), woven slate desktop stipple, sunken charcoal Shell terminal with phosphor sage/amber accents, light paper `Files`/`SysInfo`/`Notepad` interiors, tactile 3D beveled `Calc` keys, zero neon cyan, and a clean non-overlapping 4-pane default layout.

---

## Build, Automated QA Judge & Run

```bash
./build.sh              # Build build/rattus-os-core.bin (13.5 KB) & build/rattus-os.img (64 KB)
python3 tools/judge.py  # Run full automated multi-boot QA judge (Stages 6, 7 & 8)
./run.sh                # Launch live in QEMU with RTL8139 networking
```

### Hardware Flashing Safety Warning
> **CAUTION:** Writing a raw disk image with `dd` **permanently destroys all data** on the target device. Always test in QEMU (`./run.sh`) first, verify the exact USB block device with `lsblk`, and use Legacy BIOS boot mode.

```bash
sudo dd if=build/rattus-os.img of=/dev/sdX bs=512 status=progress conv=fsync
```

## License
MIT License — see [LICENSE](LICENSE).
