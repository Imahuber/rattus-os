# Antigravity Sprint 13 — Rattus OS 6.1 (Zero-Glitch Smooth Mouse & Backbuffer Compositor, Smart `.BIN` Launch in Files, Multi-File Notepad & Deep Byte-Golf)

**Goal:** Fix EVERY real-world UX issue caught during Coltin's live hands-on testing, upgrade desktop usability so real developers respect it as a genuinely usable micro-OS, and execute a **real structural byte-golf refactor** of the biggest symbols (`sh_exec_cmd`, `draw_window`, `handle_mouse_byte`, `str_pool`) to **shrink OS Core back down toward ≤ 16.0–16.5 KB (≥ 90× smaller than KolibriOS)** while keeping ALL 16/16 `tools/judge.py` checks passing and 100% clean-room original code.

**Hard Rules:**
- Keep `Imahuber/rattus-os` **PRIVATE** (do NOT flip repo visibility).
- Keep pure baseline `x86-64` (zero BMI2/AVX/SSE), 0-byte BIOS 8×16 VGA ROM font, all 12×12 custom pixel-art icons, Classic Workstation 3D beveled platinum UI (zero AI-slop neon cyan), and 100% clean-room original code.

---

## Stage 13A — Fix Fast-Mouse Glitch (Zero-Flicker Backbuffer Compositor + PS/2 FIFO Drain)
Coltin tested Rattus OS 6.0 live and noticed the mouse glitches/skips when moved rapidly. Fix BOTH root causes cleanly:
1. **PS/2 8042 FIFO Drain & Packet Coalescing:**
   - In the main event loop, drain ALL queued PS/2 mouse/keyboard bytes in a tight bounded loop (e.g., up to 64 bytes per frame) before doing any screen redraw.
   - Properly check PS/2 packet sync bit (`byte0 & 0x08`) and discard/clamp overflow packets (`byte0 & 0xC0`) so rapid mouse flicks NEVER desync the 3-byte packet stream or jump wildly!
   - Coalesce multiple mouse-move deltas into a single `(dx, dy)` update per frame before moving the cursor or dragging a window.
2. **RAM Backbuffer Double-Buffering (`800×600×4 = 1.92 MiB` at e.g. `0x900000`, marked NX):**
   - Render desktop, windows, and software cursor into the fast RAM backbuffer, then copy to the VBE/UEFI LFB with a single fast `rep movsd` (`hal_lfb_blit`)—zero cursor trails, zero tearing, zero flicker even when dragging windows fast! (Ensure UEFI GOP `Pitch` / stride is respected during blit.)

## Stage 13B — Fix `HELLO.BIN` Raw-Bytes UX in `Files` (`[Run]` vs `[Open]`) & Upgrade `Notepad`
Coltin clicked `[Open]` on `HELLO.BIN` in `Files` and saw raw x86-64 machine-code bytes in `Notepad`. Fix this like a real OS:
1. **Smart File Manager (`Files`):**
   - Detect `.BIN` executables (filename ends with `.BIN`): render a crisp **`[Run]`** button instead of `[Open]`! Clicking `[Run]` focuses `Shell` and executes the binary live (`run HELLO.BIN`) via `int 0x80` syscalls!
   - Text files keep **`[Open]`** (opens cleanly in `Notepad` with its filename tracked so `[Save]` saves right back to that file!).
2. **Multi-File `Notepad` & `edit <file>` Command:**
   - Add `edit <file>` in Shell to open/create any named file directly in `Notepad` (defaulting to `NOTE.TXT` when launched from taskbar).
   - Add a `cp <src> <dst>` Shell command for real file management on `RattusFS`.

## Stage 13C — Deep Structural Byte-Golf Refactor (Target: OS Core ≤ 16,384 B / 16.0 KB, Stretch ≤ 15,360 B / 15.0 KB)
Don't just tweak flags—refactor the actual top 4 bloated functions in `kernel/main.blood`:
- `sh_exec_cmd` (~4.7 KB) -> factor repeated arg parsing, error printing, and file lookup boilerplate into tiny shared helpers.
- `draw_window` (~3.6 KB) -> factor repeated beveled button/panel/row drawing into a single compact `draw_btn(x,y,w,h,label,bg,fg)` helper.
- `handle_mouse_byte` (~1.8 KB) -> factor repeated button hit-testing into a tiny `hit(mx,my,x,y,w,h)` helper.
- Deduplicate `str_pool` substrings.
- Keep `opt -passes="function(sroa,instcombine,simplifycfg),mergefunc,constmerge,globaldce"` + `clang -Oz` + `ld.lld --omagic --gc-sections --icf=all` + ZX0+BCJ.
- **Goal:** Pull OS Core down from `18,944 B` (18.5 KB) to **≤ 16,896 B (16.5 KB)** — stretch **≤ 15,872 B (15.5 KB)** (~90–95× smaller than KolibriOS!) WITHOUT cutting any feature.

## Stage 13D — Expanded Exhaustive Judge (`tools/judge.py`) + Visual Verification + Live Relaunch
1. Add live tests in `tools/judge.py` for:
   - **Fast-Mouse Stress Test:** Rapidly send 30+ fast mouse-move bursts + window drag via QEMU monitor and assert zero cursor corruption, zero exceptions, and clean rendering.
   - **Smart `Files` `[Run]` Test:** Click `[Run]` on `HELLO.BIN` in `Files` and assert `Hello from HELLO.BIN` executes in `Shell` (not gibberish in `Notepad`!).
   - **`cp` + `edit` + Multi-File Persistence:** Test `cp PERSIST.TXT COPY.TXT` and `cat COPY.TXT` across reboot.
   - Keep ALL 16 prior checks passing (heap, `CR0.WP`/`NX`, `fetch`, `scan`, `ping`, `Calc`, `Settings`/`Horizon`/`Sound`, `install confirm` cold boot, `edk2-ovmf` UEFI boot, negative edge cases, Shell history).
2. Capture and visually inspect `docs/screenshot_v6.png` (zero clipping, zero overlap, `[Run]` badge visible on `HELLO.BIN` in `Files`).
3. Regenerate `SHA256SUMS.txt`, update `README.md` / `ROADMAP.md` / `AGENTS.md`, commit & push to private `Imahuber/rattus-os`, run `jarvis-sync`, and relaunch `rattus-os-live.service`.
