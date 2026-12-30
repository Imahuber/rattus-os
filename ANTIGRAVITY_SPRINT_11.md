# Antigravity Sprint 11 — Rattus OS 5.1 Final Public-Grade Polish & Sub-15 KB Byte-Golf

**Goal:** Fix the tiny HTML-stripper spacing nit caught in independent visual inspection of `screenshot_v5.png`, add crisp workstation desktop polish (subtle UI click audio when Sound is ON, 4th wallpaper pattern `Horizon`, clean `fetch` newline/space formatting), verify 100% clean-room originality across every single file (including `boot/uefi_font.h`), and run an **aggressive byte-golf pass** to pull **OS Core back down from 17,920 B (17.5 KB) to ≤ 15,360 B (15.0 KB / 30 sectors — ≥ 96.0× smaller than KolibriOS)** WITHOUT cutting a single Stage 1–10 feature!

**Hard Rules:**
- Keep `Imahuber/rattus-os` **PRIVATE** (do NOT flip visibility yet; Gemini Jarvis will do the final independent release audit).
- Keep pure baseline `x86-64` (zero BMI2/AVX/SSE), 0-byte BIOS 8×16 VGA ROM font, all 12×12 custom pixel-art icons, Classic Workstation 3D beveled platinum UI (zero neon-cyan AI slop), and 100% clean-room original code.
- Keep ALL 15/15 `tools/judge.py` checks passing (including `fetch`, `scan`/`shield`, `ping 10.0.2.2`, `run HELLO.BIN`, `Settings` + `Sound` reboot persistence, standalone `install confirm` disk installer cold boot, and real UEFI `edk2-ovmf` boot).

---

## Stage 11A — Independent-Audit Visual & UX Polish
1. **Fix HTML Block-Tag Spacing in `fetch`:** In `screenshot_v5.png`, `<h1>Rattus HTTP Live OK</h1><p>TCP/IP verified</p>` rendered as `Rattus HTTP Live OKTCP/IP verified` with no space/newline between tags. When closing a tag (`>`), emit a single space (or newline on `</p>`, `</h1>`..`</h6>`, `<br>`) if the previous emitted char wasn't already whitespace, so stripped HTML reads cleanly like a real text browser (`Rattus HTTP Live OK` / `TCP/IP verified`).
2. **Tactile Workstation Audio & 4th Wallpaper:**
   - When `Sound: ON` in `Settings`, play a crisp ultra-short (~12 ms) subtle PIT click chirp on Calc/Settings button presses in addition to the 2-note startup chime.
   - Add a 4th classic workstation desktop pattern in `Settings` (`Horizon` — subtle smooth vertical dithered workstation gradient) persisted in `THEME.CFG`.
3. **Zero-Stale-Artifact Cleanup:** Remove unused legacy build leftovers if any, verify `boot/uefi_font.h` is 100% clean-room original, and ensure zero compiler/Python warnings (`tools/judge.py` Pillow `get_flattened_data()` or clean non-deprecated pixel read).

## Stage 11B — Relentless Byte-Golf Pass (Target: OS Core ≤ 15,360 B / 15.0 KB)
Inspect `nm --size-sort build/kernel.elf` and `objdump` to locate the biggest functions/tables in `kernel/main.blood`, `boot/hal.asm`, and `kernel/hal_inline.ll`, and compact them cleanly without losing ANY feature:
- Deduplicate repetitive UI/rect/string-drawing sequences into shared compact helpers.
- Merge repeated string literals & command-dispatch boilerplate; tighten Blood/LLVM `-Oz` + LTO flags and verify ZX0+BCJ (`tools/zx0_pack.c`) gets maximum compression.
- **Target Gate:** `OS Core <= 15,360 B (15.0 KB / 30 sectors)` — **≥ 96.0× smaller than KolibriOS (1.44 MB)** (hard max `15,872 B / 15.5 KB` if 15.0 KB is physically impossible without cutting features, but push hard for `<= 15,360 B`!).
- Rebuild `build/rattus-os.img`, `build/BOOTX64.EFI`, and `build/rattus-os-hybrid.img`.

## Stage 11C — Full 15/15 Judge Verification, Visual Inspection & Sync
1. Run `python3 tools/judge.py` with the tightened size gate and assert `Rattus HTTP Live OK` and `TCP/IP verified` appear cleanly separated (no run-together words!).
2. Visually inspect updated `docs/screenshot_v5.png` (clean spacing, crisp 12×12 icons, zero clipping, zero overlap, zero AI-slop cyan).
3. Regenerate `SHA256SUMS.txt`, update `README.md` with final verified 5.1 byte budget and honest feature matrix, commit & push to private `Imahuber/rattus-os`, update `ROADMAP.md` / `AGENTS.md` / `~/ai-memory/01-Current-Projects.md`, run `jarvis-sync`, and relaunch `rattus-os-live.service`.
