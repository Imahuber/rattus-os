#!/usr/bin/env python3
"""Rattus OS 3.0 Automated Ruthless QA Judge (Stages 6, 7 & 8)."""
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from PIL import Image

REPO = Path(__file__).resolve().parent.parent
IMG = REPO / "build" / "rattus-os.img"
CORE = REPO / "build" / "rattus-os-core.bin"
MBR = REPO / "build" / "mbr.bin"
SCREENSHOT_V3 = REPO / "docs" / "screenshot_v3.png"

KOLIBRI_BYTES = 1_474_560
MAX_CORE_BYTES = 24_576

KEY_MAP = {
    " ": "spc", "\n": "ret", "\b": "backspace", "\t": "tab",
    "-": "minus", "=": "equal", "[": "bracket_left", "]": "bracket_right",
    ";": "semicolon", "'": "apostrophe", "`": "grave_accent", "\\": "backslash",
    ",": "comma", ".": "dot", "/": "slash",
    "!": "shift-1", "@": "shift-2", "#": "shift-3", "$": "shift-4",
    "%": "shift-5", "^": "shift-6", "&": "shift-7", "*": "shift-8",
    "(": "shift-9", ")": "shift-0", "_": "shift-minus", "+": "shift-equal",
    "{": "shift-bracket_left", "}": "shift-bracket_right",
    ":": "shift-semicolon", '"': "shift-apostrophe", "~": "shift-grave_accent",
    "|": "shift-backslash", "<": "shift-comma", ">": "shift-dot", "?": "shift-slash",
}


class QemuSession:
    def __init__(self, img_path: Path, ram_mb: int, tmpdir: Path, tag: str, log_int: bool = False):
        self.img_path = img_path
        self.ram_mb = ram_mb
        self.mon_sock = tmpdir / f"{tag}.mon"
        self.serial_log = tmpdir / f"{tag}.serial"
        self.int_log = tmpdir / f"{tag}.int"
        self.proc = None
        self.sock = None
        self.log_int = log_int
        self.cur_x = 0
        self.cur_y = 0

    def start(self):
        cmd = [
            "qemu-system-x86_64",
            "-m", f"{self.ram_mb}M",
            "-drive", f"format=raw,file={self.img_path},cache=writethrough",
            "-nic", "user,model=rtl8139",
            "-display", "none",
            "-serial", f"file:{self.serial_log}",
            "-monitor", f"unix:{self.mon_sock},server,nowait",
        ]
        if self.log_int:
            cmd += ["-d", "int,cpu_reset", "-D", str(self.int_log)]
        self.proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for _ in range(50):
            if self.mon_sock.exists():
                break
            time.sleep(0.05)
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.settimeout(3.0)
        self.sock.connect(str(self.mon_sock))
        self._drain()
        for _ in range(100):
            txt = self.read_serial()
            if "Type 'help' for commands." in txt:
                time.sleep(0.35)
                return
            time.sleep(0.05)
        raise RuntimeError(f"Boot banner timeout! Serial:\n{self.read_serial()}")

    def _drain(self):
        self.sock.settimeout(0.08)
        buf = b""
        while True:
            try:
                chunk = self.sock.recv(4096)
                if not chunk:
                    break
                buf += chunk
            except (socket.timeout, BlockingIOError):
                break
        self.sock.settimeout(3.0)
        return buf.decode("latin1", errors="replace")

    def mon(self, cmd: str, wait: float = 0.05) -> str:
        self.sock.sendall((cmd + "\n").encode("ascii"))
        time.sleep(wait)
        return self._drain()

    def read_serial(self) -> str:
        if not self.serial_log.exists():
            return ""
        return self.serial_log.read_text(errors="replace")

    def send_text(self, text: str):
        for ch in text:
            if ch in KEY_MAP:
                key = KEY_MAP[ch]
            elif ch.isupper():
                key = f"shift-{ch.lower()}"
            else:
                key = ch
            self.sock.sendall(f"sendkey {key}\n".encode("ascii"))
            time.sleep(0.025)
        time.sleep(0.15)
        self._drain()

    def home_cursor(self):
        for _ in range(16):
            self.sock.sendall(b"mouse_move -60 -60\n")
            time.sleep(0.015)
        self.cur_x = 0
        self.cur_y = 0
        time.sleep(0.08)
        self._drain()

    def move_to(self, x: int, y: int):
        dx = x - self.cur_x
        dy = y - self.cur_y
        while dx != 0 or dy != 0:
            sx = max(-45, min(45, dx))
            sy = max(-45, min(45, dy))
            self.sock.sendall(f"mouse_move {sx} {sy}\n".encode("ascii"))
            dx -= sx
            dy -= sy
            time.sleep(0.015)
        self.cur_x = x
        self.cur_y = y
        time.sleep(0.05)
        self._drain()

    def click(self, x: int, y: int):
        self.move_to(x, y)
        self.sock.sendall(b"mouse_button 1\n")
        time.sleep(0.06)
        self.sock.sendall(b"mouse_button 0\n")
        time.sleep(0.12)
        self._drain()

    def drag(self, x0: int, y0: int, x1: int, y1: int):
        self.move_to(x0, y0)
        self.sock.sendall(b"mouse_button 1\n")
        time.sleep(0.06)
        self.move_to(x1, y1)
        time.sleep(0.06)
        self.sock.sendall(b"mouse_button 0\n")
        time.sleep(0.15)
        self._drain()

    def screendump(self, out_ppm: Path) -> Image.Image:
        self.mon(f"screendump {out_ppm}", wait=0.25)
        for _ in range(20):
            if out_ppm.exists() and out_ppm.stat().st_size > 10000:
                break
            time.sleep(0.05)
        return Image.open(out_ppm).convert("RGB")

    def shutdown(self):
        if self.proc and self.proc.poll() is None:
            try:
                self.send_text("halt\n")
                self.proc.wait(timeout=4)
            except Exception:
                self.proc.kill()
                self.proc.wait(timeout=2)
        if self.sock:
            try:
                self.sock.close()
            except Exception:
                pass


def check_exceptions(int_log: Path, serial_txt: str, label: str):
    assert "KERNEL PANIC" not in serial_txt, f"[{label}] KERNEL PANIC found in serial:\n{serial_txt}"
    if not int_log.exists():
        return
    txt = int_log.read_text(errors="replace")
    bad = []
    lines = txt.splitlines()
    for i, line in enumerate(lines):
        if "CS=0008" in line and "check_exception" in line:
            bad.append(line)
        elif re.search(r"v=0[0-9a-f]|v=1[0-9a-f]", line):
            ctx = "\n".join(lines[i:i+4])
            if "CS=0008" in ctx:
                bad.append(line)
    assert not bad, f"[{label}] 64-bit CPU exceptions detected:\n" + "\n".join(bad[:10])
    resets = sum(1 for l in lines if "CPU Reset" in l)
    assert resets <= 2, f"[{label}] Unexpected CPU resets ({resets}): possible triple fault!"


def main():
    print("=== RATTUS OS 3.0 AUTOMATED JUDGE (STAGES 6, 7 & 8) ===")

    # 1. Size Audit
    assert MBR.stat().st_size == 512, f"MBR must be 512 B, got {MBR.stat().st_size}"
    core_sz = CORE.stat().st_size
    img_sz = IMG.stat().st_size
    assert core_sz <= MAX_CORE_BYTES, f"OS Core {core_sz} B exceeds {MAX_CORE_BYTES} B budget!"
    assert img_sz == 65536, f"Expected 65536 B disk image, got {img_sz}"
    ratio = KOLIBRI_BYTES / core_sz
    print(f"[PASS] Size Audit: MBR=512 B | OS Core={core_sz} B ({core_sz//512} sectors, {ratio:.1f}x smaller than KolibriOS) | Disk={img_sz} B")

    with tempfile.TemporaryDirectory(prefix="rattus_judge_") as td:
        tmp = Path(td)

        # 2. Multi-RAM Boot & Zero-Exception Test (64M & 256M)
        for ram in (64, 256):
            work_img = tmp / f"boot_{ram}.img"
            shutil.copy2(IMG, work_img)
            q = QemuSession(work_img, ram, tmp, f"boot_{ram}", log_int=True)
            try:
                q.start()
                regs = q.mon("info registers", wait=0.15)
                assert re.search(r"IDT=\s*0000000000209000\s+00000fff", regs), f"[{ram}M] Real 64-bit IDT not loaded! regs:\n{regs}"
                q.send_text("mem\n")
                time.sleep(0.25)
                ser = q.read_serial()
                assert "MB usable" in ser, f"[{ram}M] 'mem' output missing:\n{ser}"
                q.shutdown()
                check_exceptions(q.int_log, ser, f"{ram}M")
                print(f"[PASS] Boot & IDT & Zero Exceptions ({ram}M RAM)")
            finally:
                q.shutdown()

        # 3. Multitasking, IRQs, Stage 8A (HELLO.BIN), Stage 8B (PCI + RTL8139 + ping), Persistence Boot #1
        pimg = tmp / "persist.img"
        shutil.copy2(IMG, pimg)
        q1 = QemuSession(pimg, 64, tmp, "boot1", log_int=False)
        try:
            q1.start()
            q1.send_text("ver\ndf\nls\nps\n")
            time.sleep(1.1)
            q1.send_text("ps\n")
            time.sleep(0.25)
            # Stage 8A: hexdump + run HELLO.BIN
            q1.send_text("hexdump HELLO.BIN\n")
            time.sleep(0.25)
            q1.send_text("run HELLO.BIN\n")
            time.sleep(0.35)
            # Stage 8B: lspci + net + ping 10.0.2.2
            q1.send_text("lspci\n")
            time.sleep(0.3)
            q1.send_text("net\n")
            time.sleep(0.25)
            q1.send_text("ping 10.0.2.2\n")
            time.sleep(1.2)
            # Stage 7: Persistence write + sync
            q1.send_text("write PERSIST.TXT SURVIVED_REBOOT\n")
            time.sleep(0.25)
            q1.send_text("sync\n")
            time.sleep(0.25)
            ser1 = q1.read_serial()

            assert "Rattus OS 3.0" in ser1, "Missing v3.0 banner"
            assert "RattusFS v1" in ser1 and "ATA PIO" in ser1, f"df missing RattusFS/ATA PIO:\n{ser1}"
            for tname in ("compositor", "shell", "sysmon", "bg_worker", "idle"):
                assert tname in ser1, f"ps missing task {tname}:\n{ser1}"
            irq0_vals = [int(m) for m in re.findall(r"IRQ0=(\d+)", ser1)]
            assert len(irq0_vals) >= 2 and irq0_vals[-1] > irq0_vals[0], f"IRQ0 ticks did not advance: {irq0_vals}"
            sys_vals = [int(m) for m in re.findall(r"SYS=(\d+)", ser1)]
            assert sys_vals and sys_vals[-1] > 0, f"int 0x80 syscalls did not run: {sys_vals}"
            print(f"[PASS] Multitasking & IRQs: IRQ0 {irq0_vals[0]} -> {irq0_vals[-1]}, SYS={sys_vals[-1]}")

            assert "HELLO.BIN" in ser1 and "Hello from HELLO.BIN" in ser1 and "[EXIT 0]" in ser1, (
                f"Stage 8A run HELLO.BIN failed:\n{ser1}"
            )
            print("[PASS] Stage 8A External Binary: run HELLO.BIN -> Hello from HELLO.BIN ... [EXIT 0]")

            assert "10EC:8139" in ser1 and "8086:" in ser1, f"Stage 8B lspci missing 10EC:8139 or 8086:\n{ser1}"
            assert re.search(r"MAC:\s+[0-9A-F]{2}(:[0-9A-F]{2}){5}", ser1), f"Stage 8B net missing MAC:\n{ser1}"
            assert "64 bytes from 10.0.2.2: icmp_seq=1" in ser1, f"Stage 8B ping 10.0.2.2 failed:\n{ser1}"
            print("[PASS] Stage 8B PCI & Networking: lspci (10EC:8139) + MAC + live ping 10.0.2.2 OK")

            assert "Wrote PERSIST.TXT" in ser1 and "Synced" in ser1, f"write/sync failed:\n{ser1}"
        finally:
            q1.shutdown()

        # 4. Persistence Boot #2 + GUI / Mouse / Calc / Notepad / Files / Drag / Screenshot v3
        q2 = QemuSession(pimg, 64, tmp, "boot2", log_int=False)
        try:
            q2.start()
            q2.send_text("cat PERSIST.TXT\n")
            time.sleep(0.3)
            ser2 = q2.read_serial()
            assert "SURVIVED_REBOOT" in ser2, f"REBOOT PERSISTENCE FAILED! Boot #2 serial:\n{ser2}"
            print("[PASS] Two-Boot Reboot Persistence: PERSIST.TXT -> SURVIVED_REBOOT")

            q2.home_cursor()
            # Calc window is at (490, 286, 296, 302). Button (r,c) center = (490+12+c*68+31, 286+90+r*48+20)
            def calc_btn(r, c):
                q2.click(533 + c * 68, 396 + r * 48)

            calc_btn(0, 2)  # 9
            calc_btn(1, 3)  # *
            calc_btn(0, 2)  # 9
            calc_btn(3, 2)  # =
            img_81 = q2.screendump(tmp / "calc_81.ppm")
            lcd = img_81.crop((502, 324, 774, 366))
            sage_px = sum(1 for r, g, b in lcd.get_flattened_data() if g > 160 and r < 140)
            assert sage_px > 20, f"Calc 9*9=81 phosphor-sage LCD pixels too low ({sage_px})"

            calc_btn(0, 3)  # /
            calc_btn(3, 1)  # 0
            calc_btn(3, 2)  # =
            img_div0 = q2.screendump(tmp / "calc_div0.ppm")
            lcd2 = img_div0.crop((502, 324, 774, 366))
            red_px = sum(1 for r, g, b in lcd2.get_flattened_data() if r > 150 and g < 90)
            assert red_px > 20, f"Calc /0=ERR: DIV/0 red LCD pixels too low ({red_px})"

            # Reset Calc to clean 9*9=81
            calc_btn(3, 0)  # C
            calc_btn(0, 2)  # 9
            calc_btn(1, 3)  # *
            calc_btn(0, 2)  # 9
            calc_btn(3, 2)  # =
            print("[PASS] GUI Calc Mouse Test: 9*9=81 & /0=ERR: DIV/0 verified")

            # Notepad GUI test: open, type, [Save], then close [x]
            q2.click(229, 16)  # Notepad taskbar button
            q2.send_text("PERSISTED FROM NOTEPAD")
            q2.click(162, 116)  # [Save] inside Notepad (124+38, 72+44)
            time.sleep(0.25)
            q2.click(589, 86)   # Notepad [x] close (124+480-15, 72+14)
            time.sleep(0.15)

            # Files manager test: verify [DISK] forest-green badges, drag titlebar, drag back
            files_before = q2.screendump(tmp / "files_before.ppm")
            files_crop = files_before.crop((14, 388, 478, 588))
            disk_green = sum(1 for r, g, b in files_crop.get_flattened_data() if g > 100 and r < 70 and b < 100)
            assert disk_green > 40, f"Files [DISK] badge forest-green pixels too low ({disk_green})"

            q2.drag(160, 400, 240, 340)
            files_after = q2.screendump(tmp / "files_after.ppm")
            diff_px = sum(
                1 for p1, p2 in zip(files_before.get_flattened_data(), files_after.get_flattened_data())
                if p1 != p2
            )
            assert diff_px > 5000, f"Files window drag diff too small ({diff_px} px)"
            q2.drag(240, 340, 160, 400)
            print(f"[PASS] GUI Files Manager & Drag Test: [DISK] green={disk_green} px, drag diff={diff_px} px")

            # Clean showcase screenshot (docs/screenshot_v3.png)
            q2.click(154, 16)  # Focus Shell
            q2.send_text("cls\n")
            time.sleep(0.15)
            q2.send_text("lspci\n")
            time.sleep(0.25)
            q2.send_text("run HELLO.BIN\n")
            time.sleep(0.25)
            q2.send_text("ping 10.0.2.2\n")
            time.sleep(0.9)
            shot = q2.screendump(tmp / "final.ppm")
            shot.save(SCREENSHOT_V3)
            # Ensure zero old Tailwind neon cyan (#38BDF8) pixels remain!
            cyan_px = sum(1 for r, g, b in shot.get_flattened_data() if r == 0x38 and g == 0xBD and b == 0xF8)
            assert cyan_px == 0, f"Found {cyan_px} legacy neon-cyan (#38BDF8) pixels in screenshot_v3.png!"
            print(f"[PASS] Captured {SCREENSHOT_V3} ({shot.size[0]}x{shot.size[1]}, 0 neon-cyan pixels)")
        finally:
            q2.shutdown()

        # 5. Persistence Boot #3: verify Notepad [Save] survived full reboot!
        q3 = QemuSession(pimg, 64, tmp, "boot3", log_int=False)
        try:
            q3.start()
            q3.send_text("cat NOTE.TXT\n")
            time.sleep(0.3)
            ser3 = q3.read_serial()
            assert "PERSISTED FROM NOTEPAD" in ser3, f"NOTEPAD PERSISTENCE FAILED:\n{ser3}"
            print("[PASS] Notepad Reboot Persistence: NOTE.TXT -> PERSISTED FROM NOTEPAD")
        finally:
            q3.shutdown()

    print("\n=== ALL RATTUS OS 3.0 JUDGE CHECKS PASSED ===")


if __name__ == "__main__":
    main()
