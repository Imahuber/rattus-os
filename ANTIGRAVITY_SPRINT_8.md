# Rattus OS — Sprint B: Stage 8 (External Executable Binaries + Real PCI/Networking + Timeless Workstation UI Redesign)

**Goal:** Close the final two technical gaps against KolibriOS (**external executable programs via syscalls** + **real PCI & network stack with live `ping`**) AND strip away the generic "dark Tailwind cyan AI dashboard" palette so Rattus OS looks like an **authentic, timeless, handcrafted operating system**—while keeping **OS Core <= 20–24 KB** (still **60×–75× smaller than KolibriOS's 1.44 MB!**).

## 1. Stage 8A — Real External Executable Binaries (`run <file>` via `int 0x80` Syscalls)
- Extend `int 0x80` syscall ABI in `boot/hal.asm` + `kernel/main.blood`:
  - `SYS_WRITE (1)`: print NUL-terminated string / char to active Shell + COM1 serial
  - `SYS_YIELD (2)`: yield CPU
  - `SYS_EXIT (3)`: return cleanly to kernel Shell (never crash/hang!)
  - `SYS_GETPID (4)`: return current task PID
  - `SYS_UPTIME (5)`: return live PIT IRQ0 ticks
- Pre-seed a real tiny native x86-64 flat binary **`HELLO.BIN`** (~40–80 bytes assembled by `nasm` at build time and stored inside RattusFS on disk!) that invokes `int 0x80` syscalls (`SYS_WRITE`, `SYS_GETPID`, `SYS_EXIT`).
- Add Shell command **`run <file>`**: loads the binary from RattusFS into a dedicated user execution buffer (e.g., `0x240000`), invokes it cleanly, catches `SYS_EXIT` / `ret`, and prints `[EXIT 0]`.
- Also allow `hexdump <file>` in Shell so users can inspect `HELLO.BIN` bytes live!

## 2. Stage 8B — Real PCI Bus Scan (`lspci`) + Real RTL8139 Networking (`net`, `ping 10.0.2.2`)
- **PCI Config Space Scanner (`0xCF8`/`0xCFC`):** Scan bus 0 devices/functions; add **`lspci`** command in Shell printing real `Bus:Dev.Fn Vendor:Device` entries (e.g., Intel host bridge, PIIX3 IDE, VGA, RTL8139 NIC).
- **RTL8139 NIC Driver (`-nic user,model=rtl8139` in QEMU):**
  - Locate RTL8139 (`10EC:8139`) via PCI, enable Bus Mastering, read real hardware MAC address, init RX/TX ring buffers.
  - Implement minimal **Ethernet + ARP + IPv4 + ICMP Echo** stack (static QEMU SLIRP IP `10.0.2.15`, gateway `10.0.2.2`).
  - Add Shell commands:
    - **`net`**: prints detected NIC, real MAC address, IP `10.0.2.15`, RX/TX packet counts.
    - **`ping`** (default `10.0.2.2`): resolves gateway via real ARP, sends real ICMP Echo Requests, receives real ICMP Echo Replies, and prints round-trip ticks (`64 bytes from 10.0.2.2: icmp_seq=1 ttl=255`).
- Update `run.sh` to include `-nic user,model=rtl8139` so networking works out of the box when Coltin boots Rattus OS!

## 3. Stage 8C — Anti-AI-Slop Visual Redesign (Timeless Workstation OS Look, 0 Extra Bloat)
Coltin specifically wants Rattus OS to **NOT look like a generic Tailwind dark-mode + neon cyan AI dashboard**.
- Keep the razor-sharp **0-byte BIOS 8×16 VGA ROM font** (`800×600×32bpp`).
- Redesign the palette & window chrome into a **crisp, timeless Classic Workstation OS aesthetic** (inspired by **NeXTSTEP / Haiku / BeOS / Plan 9**):
  - **Desktop:** Deep warm slate/graphite (`#2B303A` or `#262A30`) with a subtle, clean 2×2 classic workstation stipple/dither pattern (zero flat black void).
  - **Top Menu/Taskbar:** Crisp platinum/silver-grey bar (`#D4D7DC`) with dark charcoal text (`#181A1F`), classic 3D 1px beveled buttons (white top/left highlight, `#7A808A` bottom/right shadow), active pressed state, and crisp digital clock on the right.
  - **Windows:** Classic crisp 3D beveled frame (`#ECEEF1` / `#D4D7DC` chrome, `#1E2229` crisp active titlebar with white title text vs. `#7B828E` inactive titlebar, clean beveled `[X]` close button instead of neon red squares), with clean high-contrast interiors (classic crisp dark-graphite terminal `#14171D` with soft warm-white `#EAECEF` & muted amber/sage accents for Shell; crisp light paper `#F8F9FA` with dark ink `#16181D` for Notepad & Files; tactile beveled 3D keys for Calc!).
  - **Showcase Layout:** Arrange windows cleanly in `docs/screenshot_v3.png` with minimal/clean overlap so every window (`Shell`, `Files`, `Calc`, `SysInfo`) looks like an authentic, museum-grade operating system screenshot!

## 4. Upgrade `tools/judge.py` & Verify Everything Live
- Keep all existing Stage 6/7 judge checks (64M/256M RAM zero-exception boot, IDT, IRQ0/multitasking, two-boot ATA PIO reboot persistence for `PERSIST.TXT` and Notepad `NOTE.TXT`, Calc & Files drag tests).
- Add new mandatory Stage 8 checks:
  1. `lspci` detects real PCI devices including `10EC:8139`.
  2. `run HELLO.BIN` executes external disk binary via `int 0x80` syscalls and returns cleanly.
  3. `net` reports real RTL8139 MAC address and `ping` receives real ICMP Echo Reply from `10.0.2.2`!
  4. Size budget check: **OS Core <= 20–24 KB** (still 60×–75× smaller than KolibriOS!).
  5. Capture `docs/screenshot_v3.png`, visually inspect it to verify zero AI-slop neon cyan, crisp 3D workstation chrome, and zero text overlap/corruption.
- Update `README.md`, commit & push to `Imahuber/rattus-os`, run `jarvis-sync`, and relaunch `rattus-os-live.service` live on Wayland!
