# Rattus OS — Sprint A: Stage 6 (Real Kernel Core) + Stage 7 (Persistent Disk & File Manager) + Automated Judge

**Goal:** Elevate **Rattus OS** from an 8.0 KB single-loop RAMFS desktop into an **undeniably real, persistent, interrupt-driven, multitasking 64-bit OS** while keeping the final compressed bootable `build/rattus-os.img` **<= 16–24 KB** (still **60×–90× smaller than KolibriOS's 1.44 MB!**) and passing a ruthless automated multi-boot QA judge (`tools/judge.py`).

## Non-Negotiable Invariants
- **Keep the 0-byte BIOS 8×16 VGA ROM font** — razor-sharp public-grade typography on `800×600×32bpp`.
- **Keep pure baseline x86-64** (`-march=x86-64 -mno-mmx -mno-sse -mno-sse2 -mno-avx -mno-bmi -mno-bmi2`) — zero libc, zero bloat, zero gimmicks.
- **Keep ZX0+BCJ self-extraction** (update MBR/Stage2 sector count dynamically so any kernel size packs cleanly and self-verifies bit-exact).
- **100% clean-room original code** (MIT licensed; keep `LICENSE` intact).

## Stage 6 — Real 64-Bit Kernel Core (IDT + PIC/PIT Timer + Preemptive/Tick Scheduler + Fault Guard)
1. **Real 64-Bit IDT (`boot/hal.asm` + `kernel/main.blood`):**
   - Load a proper 256-entry 64-bit Interrupt Descriptor Table (`lidt`).
   - Install **CPU exception handlers** (vectors `0..31`: `#DE`, `#UD`, `#DF`, `#GP`, `#PF`, etc.) that print a crisp red panic screen with vector number + faulting `RIP` + error code (never silent triple-faults!).
   - Remap legacy 8259 PIC (`0x20`/`0xA0` → vectors `32..47`), unmask **IRQ0 (PIT timer at 100 Hz)**, **IRQ1 (PS/2 keyboard)**, and **IRQ12 (PS/2 mouse)**, and drive input + uptime from real hardware IRQs with ring buffers!
2. **Real Multitasking / Kernel Task Scheduler:**
   - Implement a real lightweight **multi-task context table** (at least 4 concurrent tasks: `compositor`, `shell`, `sysmon/clock`, `idle` + user-spawnable background counter/demo task) with a real `ps` command in Shell showing PID, task name, state (`RUN`/`READY`/`SLEEP`), and live CPU tick count!
   - Add a clean `int 0x80` / `syscall` dispatch stub so future Stage 8 external programs can call kernel services (`write`, `read`, `yield`, `exit`).

## Stage 7 — Persistent Disk Storage (ATA PIO Driver + Real Disk-Backed Filesystem) + GUI File Manager
1. **Real ATA PIO Disk Driver (`boot/hal.asm` + `kernel/main.blood`):**
   - Read/write 512-byte sectors via primary ATA bus (`0x1F0..0x1F7`, LBA28) directly to a dedicated **persistent data partition** appended to `build/rattus-os.img` (e.g., sectors `64..127` or a clean minimal FAT16/RattusFS superblock right after the OS image, while reporting BOTH **OS Core Size** = `MBR + Stage2 + ZX0 Kernel` AND total disk image size!).
   - **CRITICAL:** When a user saves `NOTE.TXT` in Notepad or runs `write TEST.TXT hello` in Shell, **flush it to disk via ATA PIO**, and on boot **load persisted files from disk** so files **100% survive a full `reboot` or QEMU restart**!
2. **GUI File Manager Window (`Files`):**
   - Add a 5th taskbar app **`Files`** showing all files on disk (name, byte size, persisted `[DISK]` badge), with clickable rows to open a file directly in **Notepad** or delete `[Del]`.
   - Upgrade `Shell` with `ps` (live tasks/ticks), `sync` (force disk flush), `df` (disk/FS usage), plus existing `help`, `ver`, `mem`, `cpu`, `ls`, `cat`, `write`, `rm`, `uptime`, `date`, `cls`, `reboot`, `halt`.

## Automated Ruthless QA Judge (`tools/judge.py`)
Build `tools/judge.py` to test `build/rattus-os.img` end-to-end in QEMU without human intervention and exit non-zero on ANY failure:
1. **Multi-RAM boot test:** Boot with `-m 64M` AND `-m 256M`, verify zero CPU exceptions/triple-faults (`-d int,cpu_reset`).
2. **Reboot Persistence Test (THE REAL-OS PROOF):**
   - Boot #1: Run `write PERSIST.TXT SURVIVED_REBOOT` in Shell → `sync` → `halt`.
   - Boot #2 (fresh QEMU launch on the SAME disk image!): Run `cat PERSIST.TXT` → **ASSERT** serial output contains `SURVIVED_REBOOT`!
3. **Multitasking & Exception Test:** Run `ps`, `df`, `mem`, `cpu`, `ls`, `ver`, verify real IRQ tick counts advance (`uptime` increments without busy-polling RTC).
4. **GUI & Mouse Test:** Click `Files`, `Calc` (`9*9=81`, `/0=ERR: DIV/0`), `Notepad` (type + `[Save]` + verify on disk), drag a window, capture `docs/screenshot_v2.png` and **visually inspect it**!
5. **Size Audit:** Print exact **OS Core Size** (`MBR + Stage2 + ZX0+BCJ Kernel`, target **<= 16–24 KB**) vs. KolibriOS (1.44 MB).

## Final Handoff
- Update `README.md` with clear **AI-built by Gemini + Antigravity** disclosure, standard **real-hardware disk-flashing warning**, exact OS Core byte budget vs. KolibriOS, `tools/judge.py` test proof, and updated screenshot.
- Commit & push to private `Imahuber/rattus-os`, update `/home/coltin/ai-memory/Projects/Active/Rattus-OS.md`, run `jarvis-sync`, and relaunch `rattus-os-live.service` live on Wayland!
