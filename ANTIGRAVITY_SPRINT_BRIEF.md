# Rattus OS — Antigravity Full Sprint Brief (Stage 3 → Stage 4 → Stage 5)

**Mission:** Turn **Rattus OS** (`/home/coltin/Projects/Rattus-OS`, private repo `Imahuber/rattus-os`) from its current **3,584-byte (3.5 KB)** Stage 2 shell into a **genuinely public-grade, jaw-dropping, world-record-smallest functional 64-bit graphical desktop operating system** — built 100% by **Gemini + Antigravity** (never Claude or ChatGPT) in **Blood `0.0.28`** + minimal bare-metal `nasm` boot/HAL assembly, with **ZERO libc**, **ZERO gimmicks**, and **real visual polish**.

## Current Verified Baseline (Commit `c8efa62`)
- **Size:** **3,584 bytes (3.5 KB / 7 sectors)** total (`512 B` MBR + `2,874 B` Stage 2 + HAL + Blood kernel).
- **Working now:** 16-bit MBR -> Stage 2 copies the built-in **0-byte-on-disk 8×16 BIOS VGA ROM font** (`INT 0x10 AX=0x1130 BH=0x06`) to `0x6000` -> VBE `800×600×32bpp` LFB -> 64-bit Long Mode -> pure Blood `0.0.28` kernel (`--emit ir` + `minsize optsize` baseline `x86-64` + `ld.lld --omagic --gc-sections --icf=all`) -> interactive PS/2 keyboard shell (`help`, `ver`, `mem`, `cls`, `halt`).
- **Build & Run:** `./build.sh` builds `build/rattus-os.img`; `./run.sh` boots it in a native GTK QEMU window.

## Non-Negotiable Quality & Size Laws
1. **Public-Grade Visuals & Readability (NEVER degrade):**
   - ALWAYS keep the crisp **0-byte BIOS 8×16 VGA ROM font** (zero unreadable micro-fonts!).
   - Clean, modern dark-slate desktop aesthetic: crisp window borders, drop-shadow or subtle frame depth, top taskbar with live **RTC hardware clock** (`HH:MM:SS` read from CMOS ports `0x70`/`0x71`) + quick app launcher buttons, smooth **PS/2 mouse cursor** (flicker-free backbuffer or cursor save-under restore!).
   - **Mandatory Visual QA:** After EVERY stage, capture a QEMU `screendump` PNG and visually inspect it yourself to verify zero text corruption, zero overlapping widgets, zero cursor trails, and crisp legibility.
2. **World-Record Smallest Functional GUI OS:**
   - Benchmark to crush: **KolibriOS / MenuetOS = 1.44 MB (1,474,560 bytes)**.
   - **Target for Full Stage 3 + 4 + 5 OS:** **<= 32 KB uncompressed, and <= 16 KB (ideally <= 8–12 KB!) final bootable `build/rattus-os.img`** via a real tiny **self-extracting compression stub** (e.g., ZX0 or LZSA/LZSS ~70–180 byte x86 decompressor in Stage 2 decompressing the Blood kernel into RAM before jumping to 64-bit Long Mode!). That makes it **100×–180× smaller than KolibriOS** while being a real, usable 64-bit graphical desktop OS!
   - Always keep baseline `x86-64` only (`-march=x86-64 -mno-mmx -mno-sse -mno-sse2 -mno-avx -mno-bmi -mno-bmi2`) so it boots on **any** 64-bit x86-64 CPU / QEMU / real USB stick.
3. **Zero Gimmicks / Zero Bloat:** No PSX themes, no branding spam—only put `Rattus OS` where an OS genuinely puts its name (top bar / `ver` / About).

## Stage-by-Stage Execution Plan (Execute Sequentially, Verify Every Stage Live in QEMU)

### Stage 3 — Real Windowed Graphical Desktop + PS/2 Mouse + Hardware RTC Clock
1. **PS/2 Mouse Driver (`boot/hal.asm` + `kernel/main.blood`):**
   - Initialize the PS/2 auxiliary mouse port (`0x64` / `0x60`: enable aux device `0xA8`, enable data reporting `0xF4`, read 3-byte packets with bit 5 of status port `0x64` distinguishing mouse vs. keyboard bytes!).
   - Render a crisp 10×14 arrow cursor with **clean save-under / dirty-rect restore** (zero ghost trails, zero full-screen flicker!).
2. **Real Multi-Window Manager (Blood `0.0.28`):**
   - Support at least 3 concurrent windows (e.g., **Shell**, **Notepad**, **Calc**, **SysInfo/Monitor**):
     - Click titlebar & drag to move any window smoothly.
     - Click window body to focus / bring to front (Z-order).
     - Click red close button `[X]` to close; click taskbar launcher buttons to open/reopen or focus any app.
3. **Live Hardware Clock:** Read real CMOS RTC (`0x70`/`0x71`, BCD-to-binary) and display `HH:MM:SS` live in the top-right taskbar.

### Stage 4 — Real Usable Built-In Micro-Apps + RAM Filesystem + Real System Inspection
1. **Interactive Shell (Upgraded):**
   - Real commands: `help`, `ver`, `mem` (reads real BIOS E820 memory map saved in Stage 2!), `cpu` (reads real `CPUID` brand/vendor string!), `ls`, `cat <file>`, `write <file> <text>`, `rm <file>`, `uptime`, `date`, `cls`, `reboot` (keyboard controller / triple-fault reset), `halt` (ACPI/QEMU shutdown + `hlt`).
   - Support **Shift** key (uppercase + symbols like `!@#$%^&*()_+-=/:;'".,?`) and **Backspace** cleanly.
2. **Tiny In-Memory Filesystem (RAMFS):**
   - Pre-seeded with `README.TXT` (clean 3-line intro: Rattus OS, 64-bit Blood kernel, built by Gemini + Antigravity) and writable from both **Shell** and **Notepad**!
3. **Built-In GUI Micro-Apps (all in Blood `0.0.28`):**
   - **Notepad:** Real multi-line text editor with cursor, Enter, Backspace, and `[Save]` button that writes directly into RAMFS (`NOTE.TXT`) readable via `cat NOTE.TXT` in Shell!
   - **Calculator:** Clickable + keyboard-driven 4-function integer calculator (`+ - * / C =`) with crisp display.
   - **System Monitor / About:** Live window showing real CPUID vendor, E820 detected RAM MB, framebuffer mode, exact OS kernel byte size, and live uptime counter.

### Stage 5 — World-Record Compression + Hardening + Live Boot Proof
1. **Self-Extracting Compression Layer (ZX0 or Ultra-Tiny LZSS/LZSA in Stage 2):**
   - Compress `kernel.bin` at build time in `build.sh` and embed a tiny (~70–150 byte) x86 decompressor in Stage 2 that unpacks the kernel straight to its execution address before jumping into 64-bit Long Mode.
   - Verify exact uncompressed vs. compressed byte sizes and sectors in `build.sh` output!
2. **Relentless Byte-Golf Pass:**
   - Profile with `nm --size-sort -r build/kernel.elf` and `objdump -d`, eliminate dead code, merge shared UI/rect helpers, use compact palette tables instead of repeated 32-bit RGB immediates where it saves bytes.
3. **Full End-to-End Verification & GitHub Push:**
   - Boot `build/rattus-os.img` headless in QEMU, test keyboard + mouse + apps + `mem` + `cpu` + `ls` + `cat` + `write`, capture final `screendump` PNG, **visually inspect it** to confirm public-grade quality.
   - Update `README.md` (with clear AI-built by Gemini + Antigravity disclosure, exact byte breakdown vs. KolibriOS, build/run instructions, and screenshot).
   - Commit & push to private `Imahuber/rattus-os`, update `/home/coltin/ai-memory/Projects/Active/Rattus-OS.md`, run `jarvis-sync`, and relaunch `rattus-os-live.service` (`systemd-run --user --unit=rattus-os-live ... /home/coltin/Projects/Rattus-OS/run.sh`) so the finished OS is live on Coltin's screen!
