# Antigravity Sprint 12 — Rattus OS 6.0 (Real OS Fundamentals: Heap Allocator, Hardware CR0.WP/NX Protection, Shell History, Exhaustive Every-Function Torture Test & Aggressive Sub-15 KB Byte-Golf)

**Goal:** Make Rattus OS 100% unassailable to hardcore OSDev veterans and public reviewers: add the last missing classic OS kernel pillars (**real `kmalloc`/`kfree` coalescing heap allocator**, **hardware `CR0.WP` + `EFER.NXE` W^X/NX protection**, **Shell Up/Down command history**), run an **exhaustive every-single-function + edge-case torture test** in `tools/judge.py`, and execute an **aggressive toolchain + Blood/ASM byte-golf pass** to shrink **OS Core as small as physically possible (target ≤ 15,360 B / 15.0 KB — ≥ 96× smaller than KolibriOS, stretch ≤ 14,336 B / 14.0 KB)** while keeping 100% clean-room original code.

**Hard Rules:**
- Keep `Imahuber/rattus-os` **PRIVATE** (do NOT flip repo visibility).
- Keep pure baseline `x86-64` (zero BMI2/AVX/SSE), 0-byte BIOS 8×16 VGA ROM font, all 12×12 custom pixel-art icons, Classic Workstation 3D beveled platinum UI (zero AI-slop neon cyan), and 100% clean-room original code.

---

## Stage 12A — Real OS Kernel Pillars (Zero-Bloat)
1. **Real Dynamic Kernel Heap Allocator (`kmalloc` / `kfree`):**
   - Implement a clean, compact first-fit free-list heap allocator with adjacent-block coalescing over a dedicated 4 MiB RAM region (`0x400000..0x800000`).
   - Add Shell command `heap` that runs a quick live alloc/write/verify/free/coalesce self-test and prints live stats (`Heap: 4096 KB free, blocks=1, test=OK`).
2. **Hardware CPU Security (`CR0.WP` + `EFER.NXE` / `NX`):**
   - Enable `CR0.WP` (bit 16 — Write Protect) and check CPUID `0x80000001 EDX[20]` to enable `EFER.NXE` (bit 11 — No-Execute) in `hal.asm` / boot setup, marking heap/stack/data pages non-executable where safe (without breaking `0x100000` kernel code or `0x240000` `HELLO.BIN` execution!).
   - Report hardware security status live inside `scan` / `shield`: `[SHIELD] FW:ON WP:ON NX:ON SYSCALL:GUARDED` + `CORE:OK` + `HELLO.BIN:OK`.
3. **Shell Power-User UX & Foolproof Input Handling:**
   - Add **Up/Down arrow command history** (last 8 commands) in Shell.
   - Audit EVERY Shell command (`help`, `ver`, `mem`, `cpu`, `heap`, `ps`, `df`, `ls`, `cat`, `write`, `rm`, `hexdump`, `uptime`, `date`, `cls`, `lspci`, `net`, `ping`, `fetch`, `scan`, `shield`, `run`, `install`, `reboot`, `halt`) so missing arguments, unknown filenames, bad IPs, or long inputs ALWAYS print a clean error message and NEVER hang or fault.

## Stage 12B — Relentless Size Reduction (Toolchain + Code Byte-Golf)
Look at `nm --size-sort build/kernel.elf`: `sh_exec_cmd` (4,686 B), `draw_window` (3,606 B), `str_pool` (1,985 B), `main` (1,837 B), `handle_mouse_byte` (1,803 B), and `rtl_poll_rx` (1,330 B) make up >55% of the kernel!
1. **Toolchain Pass (`build.sh`):**
   - Test running `opt -passes="default<Oz>,mergefunc,constmerge,globaldce"` on `build/kernel_clean.ll` before `clang -Oz` (and test `-mllvm -enable-machine-outliner` if supported on x86-64) — keep whichever flags shrink `kernel.zx0` cleanly with zero regressions.
   - Keep `ld.lld --omagic --gc-sections --icf=all`.
2. **Code & Table Compaction (`kernel/main.blood`, `boot/hal.asm`):**
   - Compact `sh_exec_cmd` (shared arg-parsing / error helpers instead of repeated inline blocks).
   - Compact `draw_window` & `handle_mouse_byte` (shared rect/button/hit-test helpers).
   - Deduplicate `str_pool` substrings and keep `kernel/main.blood` super tight for ZX0+BCJ.
3. **Target Size:** Drive `OS Core` down from `17,920 B` (17.5 KB) to **≤ 15,360 B (15.0 KB / 30 sectors — ≥ 96.0× smaller than KolibriOS)** — stretch goal **≤ 14,336 B (14.0 KB / 28 sectors — > 102× smaller than KolibriOS!)** without cutting a single feature.

## Stage 12C — Exhaustive Every-Function Torture Test (`tools/judge.py`)
Expand `tools/judge.py` to test **EVERY SINGLE FUNCTION & EDGE CASE** live in QEMU (zero skipped commands, zero CPU exceptions):
1. Every Shell command + edge cases: `help`, `ver`, `mem`, `cpu`, `heap` (`test=OK`), `ps`, `df`, `ls`, `write`, `cat`, `hexdump`, `rm`, `uptime`, `date`, `cls`, `lspci`, `net`, `ping 10.0.2.2`, `fetch` (live local HTTP server, cleanly separated lines), `scan`/`shield` (`FW:ON WP:ON NX:ON SYSCALL:GUARDED CORE:OK HELLO.BIN:OK`), `run HELLO.BIN`, Up-arrow command history recall, PLUS negative edge cases (`cat NOFILE.TXT`, `rm NOFILE.TXT`, `run NOFILE.BIN`, unknown command `foobar`).
2. Every GUI app: `Notepad` (type, Save, Clear, Load, survive reboot), `Calc` (`+`, `-`, `*`, `/`, `/0` error, `C` clear), `Files` (`Sync`, `Open`, `Del`), `Settings` (all 4 themes, all 4 wallpapers incl. `Horizon`, `Sound` toggle persisted in `THEME.CFG`), window drag/focus/close/reopen.
3. Multi-RAM (`-m 64M`, `-m 256M`), standalone live disk installer (`install confirm` -> cold boot `target.img`), and real UEFI boot (`edk2-ovmf` -> `BOOTX64.EFI` -> Blood kernel).
4. Visually inspect `docs/screenshot_v6.png` (crisp 12×12 icons, zero clipping, zero overlap, zero AI-slop cyan), regenerate `SHA256SUMS.txt`, update `README.md` / `ROADMAP.md` / `AGENTS.md`, push to private `Imahuber/rattus-os`, run `jarvis-sync`, and relaunch `rattus-os-live.service`.
