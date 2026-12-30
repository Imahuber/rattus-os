# Rattus OS 4.0 — 15.0 KB Hybrid BIOS/UEFI 64-Bit Workstation OS

![Rattus OS 4.0 Desktop](docs/screenshot_v4.png)

> **AI-Built Transparency Disclosure:** Rattus OS was designed, engineered, and verified exclusively by **Gemini + Antigravity** (zero Claude or ChatGPT) in **Blood `0.0.28`** + minimal freestanding x86-64 `nasm` / clean-room C, with **zero GRUB**, **zero Limine**, **zero libc**, and **zero third-party runtime blobs**. Released under the **MIT License** (see [LICENSE](LICENSE)).

**Rattus OS 4.0** is a real, bootable, interrupt-driven, multitasking baseline x86-64 graphical workstation OS — with **persistent ATA PIO storage**, **external flat-binary execution via `int 0x80` syscalls**, **PCI scanning**, **RTL8139 Ethernet + ARP/IPv4/ICMP networking**, **7 custom 12×12 pixel-art icons**, a **persisted 4-theme `Settings` app**, a **safe built-in disk installer**, and a **custom from-scratch Hybrid BIOS + UEFI bootloader (`BOOTX64.EFI`)** — all packed into an **OS Core of exactly 15,360 bytes (15.0 KB / 30 sectors)**, **96.0× smaller than KolibriOS (1.44 MB)**!

---

## Honest Size & Capability Comparison

| Operating System | Size | Architecture / GUI | Persistence & Net |
|---|---:|---|---|
| **Rattus OS 4.0 (OS Core)** | **15.0 KB (15,360 B)** | 64-bit x86-64, 800×600×32bpp GUI, 6 apps, 12×12 icons, BIOS+UEFI | ATA PIO FS + RTL8139 ICMP `ping` + `int 0x80` bins |
| **FreeRTOS (kernel only)** | ~6 KB – 15 KB | MCU RTOS, **no desktop GUI** | Add-on libraries required |
| **MikeOS** | 64 KB (floppy subset) | 16-bit Real Mode, text-only CLI | Basic FAT12 |
| **KolibriOS / MenuetOS** | 1,440 KB (1.44 MB) | 32-bit x86 ASM, full desktop GUI + apps | Full FAT/ext + TCP/IP stack |

---

## Exact Byte Budget

| Artifact | Size | Notes |
|---|---:|---|
| **MBR Boot Sector** (`boot/mbr.asm`) | **512 B** | `<= 446 B` code (INT 13h LBA, 0-byte BIOS 8×16 font, E820, VBE, Long Mode) + spec-compliant 64 B PT + `0xAA55` |
| **Stage 2 Decompressor** (`boot/stage2.asm`) | **233 B** | 64-bit self-extracting **ZX0** + bijective x86 `E8` BCJ reverse filter |
| **Embedded `HELLO.BIN`** (`apps/hello.asm`) | **92 B** | Standalone external x86-64 binary pre-seeded on RattusFS (`int 0x80`) |
| **Kernel Payload (ZX0+BCJ)** | **14,355 B** | Compresses **23,521 B** Blood `0.0.28` + HAL kernel to **61.0%** (bit-exact verified) |
| **OS Core (512 B-padded)** | **15,360 B** | **15.0 KB exact (30 sectors)** — **96.0× smaller than KolibriOS** |
| **BIOS Disk Image** (`build/rattus-os.img`) | **65,536 B** | 64.0 KB = 32 KB Core Zone + 32 KB persistent RattusFS v1 |
| **UEFI Bootloader** (`build/BOOTX64.EFI`) | **19,968 B** | Clean-room C + UEFI GOP + ZX0+BCJ (zero GRUB/Limine) |
| **Hybrid BIOS+UEFI Image** (`build/rattus-os-hybrid.img`) | **4,194,304 B** | 4.0 MB bootable on both Legacy BIOS and modern UEFI (`edk2-ovmf` verified) |

---

## Automated Judge Verification (`tools/judge.py`)
12 / 12 automated QEMU checks passing:
- Hard size gate (`MBR == 512 B`, `OS Core <= 15,360 B`, `BOOTX64.EFI`, `rattus-os-hybrid.img`)
- Multi-RAM zero-exception boot (`-m 64M` & `-m 256M`, real `IDT=0000000000209000 00000fff`)
- 5-task scheduler (`ps`), live `IRQ0` ticks, and `int 0x80` syscalls
- `run HELLO.BIN` → `Hello from HELLO.BIN (PID=2) via int 0x80! [EXIT 0]`
- `lspci` (`10EC:8139`), `net` MAC readout, and unclipped `ping 10.0.2.2` (`64B from 10.0.2.2: seq=1 ttl=255 t=0ms`)
- Two-boot ATA PIO reboot persistence (`PERSIST.TXT`)
- GUI `Calc` (`9*9=81`, `/0=ERR: DIV/0`) & `docs/screenshot_v4.png`
- **`Settings` persistence:** switch to `Amber` → `[Save]` → cold reboot → `THEME.CFG=20` & matching pixel verified
- **Live Disk Installer proof:** `install confirm` to blank 2nd disk → cold-boot `target.img` standalone with `HELLO.BIN`
- **Real UEFI boot proof (`edk2-ovmf`):** `build/rattus-os-hybrid.img` → `BOOTX64.EFI` → Blood kernel + `HELLO.BIN` + `10EC:8139`

Checksums are stored in [SHA256SUMS.txt](SHA256SUMS.txt).

---

## Build & Run

```bash
./build.sh              # Build BIOS (64 KB), UEFI BOOTX64.EFI, and Hybrid (4 MB) images
python3 tools/judge.py  # Run all 12 automated BIOS, Installer & OVMF UEFI proofs
./run.sh                # Launch live in QEMU with RTL8139 networking
```

### Hardware Flashing Safety Warning
> **CAUTION:** Writing a raw disk image with `dd` **permanently destroys all data** on the target drive. Always test in QEMU (`./run.sh`) first and verify the exact USB block device with `lsblk`.

```bash
# Legacy BIOS + UEFI Hybrid USB stick (replace /dev/sdX carefully)
sudo dd if=build/rattus-os-hybrid.img of=/dev/sdX bs=1M status=progress conv=fsync
```

## License
MIT License — see [LICENSE](LICENSE).
