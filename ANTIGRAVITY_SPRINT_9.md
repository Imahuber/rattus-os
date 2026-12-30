# Rattus OS — Sprint C: Stage 9 (Sub-15 KB Graphical OS Barrier + Custom Pixel Icons + Settings + Built-In Disk Installer + Custom From-Scratch Hybrid BIOS/UEFI Boot)

**Mission:** Push **Rattus OS 4.0** across the ultimate engineering barrier—**a complete, public-grade 64-bit graphical desktop OS sitting right inside the ~10–15 KB non-desktop embedded kernel size barrier (<= 15,360 B / 15.0 KB OS Core, ~96×–100× smaller than KolibriOS!)**—100% built from scratch by **Gemini + Antigravity** (zero GRUB, zero Limine, zero libc, zero third-party blobs).

## 1. Custom 12×12 Original Pixel-Art Icons (Built in Code, < 180 B Total)
- Draw crisp, clean, recognizable **12×12 1-bit pixel icons** in `boot/hal.asm` (~18–24 bytes each, all 7 icons < 170 bytes uncompressed) for:
  - **Rattus OS badge** (top-left taskbar), **Shell** (`>_`), **Notepad** (page), **Calc** (keypad), **SysInfo** (chip), **Files** (folder), **Settings** (sliders).
- Render crisply in the taskbar and/or window titlebars with zero clutter.

## 2. Built-In `Settings` / Personalization App (Persisted on Disk!)
- 6th taskbar app **`Settings`**:
  - **4 Workstation Themes** (instant live redraw): `Platinum` (default), `Graphite`, `Amber`, `Paper`.
  - **3 Desktop Patterns:** `Stipple`, `Solid`, `Grid`.
  - **`[Save]` button:** Writes `THEME.CFG` to RattusFS via ATA PIO so user personalization survives full reboots!

## 3. Built-In Safe Disk Installer (`install` in Shell + `[Install to Disk]` in Settings)
- Add a real **`install`** command (and button in `Settings`) that detects a secondary ATA disk (ATA primary slave `0xB0` or secondary master `0x170`) and, after explicit confirmation (`install confirm`), writes the live MBR + Stage 2 + ZX0+BCJ OS Core + clean RattusFS superblock directly from RAM/boot media onto the target disk so the target machine boots Rattus OS standalone without the USB stick!
- Test this live in `tools/judge.py` by attaching a blank second disk (`-drive file=target.img`), running `install confirm`, then **cold-booting QEMU directly from `target.img` alone** and verifying Rattus OS boots cleanly off the newly installed disk!

## 4. Custom From-Scratch Hybrid BIOS + UEFI Boot (`BOOTX64.EFI`, Zero GRUB/Limine!)
- Write our own ultra-tiny clean-room **UEFI x86-64 bootloader (`boot/uefi_boot.c`)** compiled with `clang -target x86_64-unknown-windows` + `lld-link /subsystem:efi_application /entry:efi_main`:
  - Uses the GPU's built-in **UEFI GOP** linear framebuffer (boots natively on **Nvidia, AMD, and Intel** PCs with zero megabytes of proprietary GPU drivers!).
  - Captures UEFI Memory Map into `0x5000`, calls `ExitBootServices`, decompresses the exact same `kernel.zx0`, and jumps into `rattus_blood_main`.
  - Package **`build/rattus-os-hybrid.img`** (bootable on BOTH Legacy BIOS and modern UEFI USB sticks) alongside the ultra-tiny **`build/rattus-os.img`** (BIOS Core).
  - Install `edk2-ovmf` (`sudo -n pacman -S --noconfirm --needed edk2-ovmf`) if not present and **verify real UEFI boot live in QEMU** inside `tools/judge.py`!

## 5. Ruthless Byte-Golf & Judge Verification (Target: OS Core <= 15,360 B / 15.0 KB!)
- Fix the slight right-edge clipping on `ping 10.0.2.2` in Shell (`64B from 10.0.2.2: seq=1 ttl=255 t=0ms`).
- Byte-golf aggressively (`nm --size-sort`, `objdump -d`, shared UI helpers, optimal ZX0+BCJ) to keep **OS Core <= 15,360 B (15.0 KB)** — literally matching non-desktop embedded kernel size while delivering a full graphical desktop OS!
- Extend `tools/judge.py` to assert:
  1. All Stage 6/7/8 checks (`64M`/`256M` zero-exception boot, IDT, IRQ0, `HELLO.BIN`, `lspci`, `net`, `ping 10.0.2.2`, two-boot ATA PIO persistence).
  2. **Settings Persistence:** Switch theme → `[Save]` → cold reboot → assert `THEME.CFG` persisted and theme pixels changed.
  3. **Live Disk Installer Proof:** `install confirm` to a blank second disk → cold-boot QEMU from that newly installed disk alone → assert full boot!
  4. **Real UEFI Boot Proof (`edk2-ovmf`):** Boot `build/rattus-os-hybrid.img` under OVMF UEFI firmware and assert clean boot!
  5. Capture & visually inspect `docs/screenshot_v4.png`, generate `SHA256SUMS.txt`, polish `README.md` for public release (honest comparison vs. KolibriOS 1.44 MB / MikeOS 64 KB / FreeRTOS 6–15 KB, MIT license, Gemini + Antigravity attribution, USB flashing + safety warning).
- Commit & push to private `Imahuber/rattus-os`, update `/home/coltin/ai-memory/Projects/Active/Rattus-OS.md`, run `jarvis-sync`, and relaunch `rattus-os-live.service` live on Wayland!
