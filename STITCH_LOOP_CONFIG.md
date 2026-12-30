# Stitch Loop Configuration — Rattus OS

Built exclusively by **Gemini + Antigravity** (never Claude or ChatGPT) in **Blood `0.0.28`** + minimal freestanding x86-64 `nasm` assembly.

## 1. Connect the Repo in Stitch Loop
1. In Stitch Loop, click **Create project / Connect repo** and select **`Imahuber/rattus-os`** (keep private until Coltin explicitly decides to publish with AI-built disclosure).
2. Stitch Loop automatically reads `AGENTS.md`, `ARCHITECTURE.md`, `SIZE_BUDGET.md`, and `ROADMAP.md`.

## 2. Primary Loop — Relentless Byte-Golf & Size Shrinking
Create a dedicated Loop tab with these exact settings:

- **Loop Name:** `Rattus OS — Byte-Golf & Size Shrinking`
- **Autonomy:** `CREATE_ASSETS` (opens PRs for review; never auto-merges)
- **Objective (paste directly into Loop):**
```
Continuously shrink build/rattus-os.img byte-by-byte without breaking any feature, aiming for the smallest real 64-bit graphical x86-64 OS possible (built by Gemini + Antigravity in Blood 0.0.28 + minimal nasm).

Every single PR MUST:
1. Run ./build.sh and report exact before/after byte sizes for:
   - MBR (512 B)
   - Stage2 + HAL + Blood kernel (build/kernel.bin)
   - Final padded disk image (build/rattus-os.img)
2. Strictly reduce build/kernel.bin raw bytes (and total sectors whenever crossing a 512-byte boundary) OR add a real compression/packing layer (ZX0/LZSA/LZMA2 + tiny x86 decompressor stub) that produces a smaller bootable build/rattus-os.img.
3. Scour the entire codebase and disassembly (nm --size-sort, objdump -d, Ghidra) for size wins:
   - Keep the 0-byte BIOS 8x16 VGA ROM font (INT 10h AX=1130h BH=06h) for 100% public-grade readability — NEVER downgrade to unreadable micro-fonts
   - Shorter x86-64 encodings in boot/stage2.asm & boot/hal.asm (32-bit ops, xor/test/lea tricks, compact register allocation)
   - Blood kernel IR / LLVM -Oz size wins (eliminating redundant stack spills, merging draw loops, compact string/command dispatch)
   - Framebuffer drawing & UI tricks (palette indices instead of 32-bit RGB literals, shared rect/border loops)
   - Self-extracting ZX0/LZSA stub once kernel grows past Stage 2
4. PROVE live boot + functionality in QEMU before opening the PR:
   - Boot build/rattus-os.img in qemu-system-x86_64 (-display none -serial file:... -monitor stdio)
   - Send PS/2 keystrokes (help, ver, mem) and verify expected serial output
   - Capture screendump and verify 800x600 RGB framebuffer renders desktop, window, and text pixels
5. Hard constraints: Zero libc, zero bloat/gimmicks, baseline x86-64 only (no BMI2/AVX/SSE), clean diffs only.
```

## 3. Secondary Loop (Optional) — Stage 3 Graphical Desktop & Apps
- **Loop Name:** `Rattus OS — Stage 3 Tiny GUI & Drivers`
- **Objective:**
```
Advance ROADMAP.md Stage 3 (PS/2 mouse cursor + draggable window + clickable close/launch buttons + tiny built-in calculator/clock/text pad) in Blood 0.0.28 while strictly obeying SIZE_BUDGET.md (<= 16 KB uncompressed / <= 8 KB compressed) and verifying every PR live in QEMU.
```
