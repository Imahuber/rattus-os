# Antigravity Sprint 10 — Rattus OS 5.0 (Real HTTP/DNS Internet, Built-In Security Shield, Audio & Byte-Golf)

**Goal:** Push Rattus OS to its absolute engineering limit as the world's smallest functional 64-bit graphical workstation OS — adding real TCP/UDP/DNS/HTTP networking, a real zero-bloat built-in Security & Integrity Shield, hardware PC Speaker audio, and aggressive byte-golfing — while keeping 100% clean-room original code, the 0-byte BIOS 8×16 VGA ROM font, the Classic Workstation 3D beveled platinum UI (zero AI-slop neon cyan), and **OS Core ≤ 16,384 B (16.0 KB hard cap; stretch goal ≤ 15,360 B / 15.0 KB)**.

**Hard Rules:**
- Keep `Imahuber/rattus-os` **PRIVATE** (do NOT flip repo visibility).
- Keep pure baseline `x86-64` (zero BMI2/AVX/SSE), 0-byte BIOS 8×16 font, all 12×12 custom pixel-art icons, and zero third-party blobs/GRUB/Limine.
- Keep all 12 existing `tools/judge.py` checks passing (multi-RAM `-m 64M`/`-m 256M`, IDT/scheduler, `run HELLO.BIN`, `lspci`, `ping 10.0.2.2`, ATA PIO persistence, `Settings` theme persistence, live disk installer cold boot, and real UEFI `edk2-ovmf` boot).

---

## Stage 10A — Real Internet Stack (UDP/DNS + TCP + HTTP/1.0 `fetch`)
1. **UDP + DNS Resolver:** Extend the RTL8139 + IPv4 driver with UDP and a compact DNS A-record query client targeting gateway/DNS (`10.0.2.3` in QEMU SLIRP) so hostnames resolve to IPv4 addresses.
2. **Minimal TCP Client + HTTP/1.0 `GET`:** Implement a clean bare-metal TCP state machine (`SYN` → `SYN-ACK` → `ACK` → `PSH/ACK` → `FIN`) with port support (`host[:port]` and `/path`).
3. **Shell `fetch` Command + HTML Tag Stripper:**
   - Syntax: `fetch <host|ip[:port]> [path]` (default port `80`, default path `/`).
   - Resolves DNS when given a domain name, fetches the HTTP/1.0 response, strips `<...>` HTML tags into clean readable plain text, and prints the HTTP status + body cleanly without right-edge clipping in Shell.
4. **Compact GUI `Web` / Net Integration:** Allow viewing the last fetched page or triggering a quick fetch cleanly from the desktop/Shell without cluttering the 4-pane showcase layout.

## Stage 10B — Built-In Security & Integrity Shield (`Rattus Shield`)
Zero-bloat, real OS security primitives in ~200–400 B of Blood code:
1. **Default-Deny Outbound-Only Firewall:** At the RTL8139 RX path, drop all unsolicited inbound TCP/UDP packets that do not match an active outbound connection/query. Track dropped packet count and display `FW:ON (drop=N)` in `net` and `shield`.
2. **Syscall Pointer & Bounds Guard:** Harden `int 0x80` (`SYS_WRITE`, etc.) to validate user buffer address/length bounds so external `.BIN` binaries cannot read/write outside valid user address ranges (return error cleanly, zero kernel panic).
3. **FNV-1a Integrity Scanner (`scan` / `shield`):**
   - Compute 32-bit FNV-1a checksums over the OS Core image and RattusFS binaries (`HELLO.BIN`) and verify before executing external binaries (`run`).
   - Add Shell command `scan` (and `shield`) printing `[SHIELD] FW:ON  SYSCALL:GUARDED  CORE:OK  HELLO.BIN:OK` with the live hex checksum.

## Stage 10C — Hardware Audio (PC Speaker Chime)
- Add a tiny PIT Channel 2 (`0x42`/`0x43`/`0x61`) tone helper for a brief, clean 2-note workstation startup chime (non-annoying, ~80 ms total).
- Add a `Sound: ON / OFF` toggle inside `Settings` persisted to `THEME.CFG` across cold reboots.

## Stage 10D — Relentless Byte-Golf Pass
- Tighten Blood/LLVM IR helpers, deduplicate shared strings and drawing routines, and keep ZX0+BCJ compression razor-sharp.
- **Hard Size Gate:** `OS Core <= 16,384 B (16.0 KB / 32 sectors)` — **stretch goal `<= 15,360 B (15.0 KB / 30 sectors)`** (~90–96× smaller than KolibriOS 1.44 MB).
- Rebuild `build/rattus-os.img`, `build/BOOTX64.EFI`, and `build/rattus-os-hybrid.img`.

## Stage 10E — Independent `tools/judge.py` Expansion, Visual Inspection & Sync
1. Extend `tools/judge.py` to test **every** Stage 10 feature live in QEMU:
   - Spin up a local ephemeral Python `http.server` on `127.0.0.1:<port>` (reachable from QEMU guest as `10.0.2.2:<port>`) serving a test HTML page (`<h1>Rattus HTTP Live OK</h1>`), run `fetch 10.0.2.2:<port> /` inside Rattus OS Shell, and assert the stripped text (`Rattus HTTP Live OK`) renders live!
   - Run `scan` / `shield` and assert `FW:ON`, `SYSCALL:GUARDED`, `CORE:OK`, `HELLO.BIN:OK`.
   - Assert `Settings` `Sound` toggle + theme persistence across cold reboot.
   - Keep all 12 prior checks passing (including `BOOTX64.EFI` UEFI boot under `edk2-ovmf`, standalone disk installer cold boot, `ping 10.0.2.2`, `run HELLO.BIN`, and zero CPU exceptions).
2. Capture and visually inspect `docs/screenshot_v5.png` (confirm zero clipping, zero overlap, zero AI-slop cyan, crisp 12×12 icons, and readable 8×16 BIOS font).
3. Regenerate `SHA256SUMS.txt` and polish `README.md` with honest capabilities (plain HTTP/1.0 text fetch — explicitly noting why TLS/Chrome aren't in a 15–16 KB OS, built-in outbound-only firewall + syscall guard + FNV-1a integrity shield, exact byte budget vs KolibriOS/MikeOS/FreeRTOS).
4. Commit and push to `Imahuber/rattus-os` (keep **private**), update `ROADMAP.md` / `AGENTS.md` / `~/ai-memory/01-Current-Projects.md`, run `jarvis-sync`, and relaunch `rattus-os-live.service`.
