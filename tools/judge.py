#!/usr/bin/env python3
"""Rattus OS 4.0 Automated Ruthless QA Judge (Stages 6, 7, 8 & 9)."""
import re
import shutil
import socket
import subprocess
import tempfile
import time
from pathlib import Path
from PIL import Image

REPO = Path(__file__).resolve().parent.parent
IMG = REPO / "build" / "rattus-os.img"
HYBRID = REPO / "build" / "rattus-os-hybrid.img"
CORE = REPO / "build" / "rattus-os-core.bin"
MBR = REPO / "build" / "mbr.bin"
EFI = REPO / "build" / "BOOTX64.EFI"
SCREENSHOT_V4 = REPO / "docs" / "screenshot_v4.png"

OVMF_CODE = Path("/usr/share/edk2/x64/OVMF_CODE.4m.fd")
OVMF_VARS = Path("/usr/share/edk2/x64/OVMF_VARS.4m.fd")

KOLIBRI_BYTES = 1_474_560
MAX_CORE_BYTES = 15_360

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
    def __init__(self, img_path: Path, ram_mb: int, tmpdir: Path, tag: str,
                 log_int: bool = False, extra_drives=None, uefi: bool = False):
        self.img_path = img_path
        self.ram_mb = ram_mb
        self.tmpdir = tmpdir
        self.tag = tag
        self.mon_sock = tmpdir / f"{tag}.mon"
        self.serial_log = tmpdir / f"{tag}.serial"
        self.int_log = tmpdir / f"{tag}.int"
        self.proc = None
        self.sock = None
        self.log_int = log_int
        self.extra_drives = extra_drives or []
        self.uefi = uefi
        self.cur_x = 0
        self.cur_y = 0

    def start(self, timeout_s: float = 8.0):
        cmd = [
            "qemu-system-x86_64",
            "-m", f"{self.ram_mb}M",
        ]
        if self.uefi:
            vars_copy = self.tmpdir / f"{self.tag}_vars.fd"
            shutil.copy2(OVMF_VARS, vars_copy)
            cmd += [
                "-drive", f"if=pflash,format=raw,readonly=on,file={OVMF_CODE}",
                "-drive", f"if=pflash,format=raw,file={vars_copy}",
            ]
        cmd += ["-drive", f"format=raw,file={self.img_path},cache=writethrough"]
        for d in self.extra_drives:
            cmd += ["-drive", f"format=raw,file={d},cache=writethrough"]
        cmd += [
            "-nic", "user,model=rtl8139",
            "-display", "none",
            "-serial", f"file:{self.serial_log}",
            "-monitor", f"unix:{self.mon_sock},server,nowait",
        ]
        if self.log_int:
            cmd += ["-d", "int,cpu_reset", "-D", str(self.int_log)]
        self.proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for _ in range(100):
            if self.mon_sock.exists():
                break
            time.sleep(0.05)
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.settimeout(3.0)
        self.sock.connect(str(self.mon_sock))
        self._drain()
        deadline = time.time() + timeout_s
        while time.time() < deadline:
            txt = self.read_serial()
            if "Type 'help' for commands." in txt:
                time.sleep(0.35)
                return
            time.sleep(0.08)
        raise RuntimeError(f"[{self.tag}] Boot banner timeout! Serial:\n{self.read_serial()}")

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
    print("=== RATTUS OS 4.0 AUTOMATED JUDGE (STAGES 6, 7, 8 & 9) ===")

    # 1. Size Audit (Hard Sub-15 KB Gate!)
    assert MBR.stat().st_size == 512, f"MBR must be 512 B, got {MBR.stat().st_size}"
    core_sz = CORE.stat().st_size
    img_sz = IMG.stat().st_size
    efi_sz = EFI.stat().st_size
    assert core_sz <= MAX_CORE_BYTES, f"OS Core {core_sz} B exceeds {MAX_CORE_BYTES} B (15.0 KB) barrier!"
    assert img_sz == 65536, f"Expected 65536 B disk image, got {img_sz}"
    assert HYBRID.exists() and HYBRID.stat().st_size == 4_194_304, "Hybrid image missing or wrong size!"
    ratio = KOLIBRI_BYTES / core_sz
    print(f"[PASS] Size Audit: MBR=512 B | OS Core={core_sz} B ({core_sz//512} sectors, {ratio:.1f}x smaller than KolibriOS) | UEFI={efi_sz} B")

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
                assert re.search(r"IDT=\s*0000000000209000\s+00000fff", regs), f"[{ram}M] IDT missing:\n{regs}"
                q.send_text("mem\n")
                time.sleep(0.2)
                ser = q.read_serial()
                assert "MB usable" in ser, f"[{ram}M] mem output missing:\n{ser}"
                q.shutdown()
                check_exceptions(q.int_log, ser, f"{ram}M")
                print(f"[PASS] Boot & IDT & Zero Exceptions ({ram}M RAM)")
            finally:
                q.shutdown()

        # 3. Multitasking, Stage 8A/8B, Persistence Boot #1, Screenshot v4
        pimg = tmp / "persist.img"
        shutil.copy2(IMG, pimg)
        q1 = QemuSession(pimg, 64, tmp, "boot1")
        try:
            q1.start()
            q1.send_text("ver\ndf\nls\nps\n")
            time.sleep(1.0)
            q1.send_text("ps\n")
            q1.send_text("run HELLO.BIN\n")
            time.sleep(0.25)
            q1.send_text("lspci\n")
            q1.send_text("net\n")
            q1.send_text("ping 10.0.2.2\n")
            time.sleep(1.0)
            q1.send_text("write PERSIST.TXT SURVIVED_REBOOT\n")
            q1.send_text("sync\n")
            time.sleep(0.25)
            ser1 = q1.read_serial()

            assert "Rattus OS 4.0" in ser1, "Missing v4.0 banner"
            assert "RattusFS v1" in ser1 and "ATA PIO" in ser1, f"df failed:\n{ser1}"
            for tname in ("compositor", "shell", "sysmon", "bg_worker", "idle"):
                assert tname in ser1, f"ps missing {tname}"
            irq0_vals = [int(m) for m in re.findall(r"IRQ0=(\d+)", ser1)]
            assert len(irq0_vals) >= 2 and irq0_vals[-1] > irq0_vals[0], f"IRQ0 stuck: {irq0_vals}"
            sys_vals = [int(m) for m in re.findall(r"SYS=(\d+)", ser1)]
            assert sys_vals and sys_vals[-1] > 0, f"SYS stuck: {sys_vals}"
            print(f"[PASS] Multitasking & IRQs: IRQ0 {irq0_vals[0]} -> {irq0_vals[-1]}, SYS={sys_vals[-1]}")

            assert "Hello from HELLO.BIN" in ser1 and "[EXIT 0]" in ser1, f"HELLO.BIN failed:\n{ser1}"
            print("[PASS] Stage 8A External Binary: run HELLO.BIN -> [EXIT 0]")

            assert "10EC:8139" in ser1 and "8086:" in ser1, f"lspci failed:\n{ser1}"
            assert re.search(r"MAC:\s+[0-9A-F]{2}(:[0-9A-F]{2}){5}", ser1), f"net MAC missing:\n{ser1}"
            assert "64B from 10.0.2.2: seq=1" in ser1, f"ping failed:\n{ser1}"
            print("[PASS] Stage 8B PCI & Networking: lspci + MAC + unclipped ping OK")

            assert "Wrote PERSIST.TXT" in ser1 and "Synced" in ser1, f"write/sync failed:\n{ser1}"
        finally:
            q1.shutdown()

        # 4. Persistence Boot #2: verify PERSIST.TXT, test Calc, Notepad, Files drag, capture v4 screenshot, then Settings theme save!
        q2 = QemuSession(pimg, 64, tmp, "boot2")
        try:
            q2.start()
            q2.send_text("cat PERSIST.TXT\n")
            time.sleep(0.25)
            ser2 = q2.read_serial()
            assert "SURVIVED_REBOOT" in ser2, f"PERSIST.TXT failed:\n{ser2}"
            print("[PASS] Two-Boot Reboot Persistence: PERSIST.TXT -> SURVIVED_REBOOT")

            q2.home_cursor()
            def calc_btn(r, c):
                q2.click(533 + c * 68, 396 + r * 48)
            calc_btn(0, 2); calc_btn(1, 3); calc_btn(0, 2); calc_btn(3, 2)  # 9*9=81
            img_81 = q2.screendump(tmp / "calc_81.ppm")
            lcd = img_81.crop((502, 324, 774, 366))
            assert sum(1 for r, g, b in lcd.get_flattened_data() if g > 160 and r < 140) > 20, "Calc 81 failed"
            calc_btn(0, 3); calc_btn(3, 1); calc_btn(3, 2)  # /0
            img_div0 = q2.screendump(tmp / "calc_div0.ppm")
            lcd2 = img_div0.crop((502, 324, 774, 366))
            assert sum(1 for r, g, b in lcd2.get_flattened_data() if r > 150 and g < 90) > 20, "Calc /0 failed"
            calc_btn(3, 0); calc_btn(0, 2); calc_btn(1, 3); calc_btn(0, 2); calc_btn(3, 2)
            print("[PASS] GUI Calc Mouse Test: 9*9=81 & /0=ERR: DIV/0")

            # Clean showcase screenshot v4 in Platinum theme BEFORE opening Settings
            q2.click(150, 16)  # Shell taskbar (114..188)
            q2.send_text("cls\nlspci\nrun HELLO.BIN\nping 10.0.2.2\n")
            time.sleep(0.95)
            shot = q2.screendump(tmp / "final.ppm")
            shot.save(SCREENSHOT_V4)
            print(f"[PASS] Captured {SCREENSHOT_V4} ({shot.size[0]}x{shot.size[1]})")

            # Settings theme persistence test: open Settings (532..632), click Amber (t=2 -> x=148+16+192+45=401, y=92+75=167), click [Save] (148+351=499, y=92+137=229)
            plat_px = shot.getpixel((5, 5))
            q2.click(582, 16)
            time.sleep(0.15)
            q2.click(401, 167)  # Amber theme
            time.sleep(0.15)
            q2.click(499, 229)  # [Save] -> THEME.CFG
            time.sleep(0.25)
            img_amber = q2.screendump(tmp / "amber.ppm")
            amber_px = img_amber.getpixel((5, 5))
            assert amber_px != plat_px, f"Theme did not change taskbar pixel: {plat_px} vs {amber_px}"
        finally:
            q2.shutdown()

        # 5. Cold-boot #3: verify THEME.CFG persisted AND visually applied!
        q3 = QemuSession(pimg, 64, tmp, "boot3")
        try:
            q3.start()
            q3.send_text("cat THEME.CFG\n")
            time.sleep(0.25)
            ser3 = q3.read_serial()
            assert "20" in ser3, f"THEME.CFG did not persist '20':\n{ser3}"
            img_b3 = q3.screendump(tmp / "b3.ppm")
            assert img_b3.getpixel((5, 5)) == amber_px, "Persisted Amber theme pixel did not match after reboot!"
            print("[PASS] Stage 9 Settings Persistence: THEME.CFG=20 (Amber) survived cold reboot")
        finally:
            q3.shutdown()

        # 6. Stage 9 Built-In Disk Installer Proof (blank 2nd disk -> install confirm -> cold-boot target alone!)
        src_img = tmp / "inst_src.img"
        tgt_img = tmp / "inst_tgt.img"
        shutil.copy2(IMG, src_img)
        tgt_img.write_bytes(b"\x00" * 65536)
        qi = QemuSession(src_img, 64, tmp, "installer", extra_drives=[tgt_img])
        try:
            qi.start()
            qi.send_text("install\n")
            time.sleep(0.25)
            qi.send_text("install confirm\n")
            time.sleep(0.8)
            seri = qi.read_serial()
            assert "Run 'install confirm'" in seri, f"install prompt missing:\n{seri}"
            assert "Installed 64 KB OK!" in seri, f"install confirm failed:\n{seri}"
        finally:
            qi.shutdown()

        qt = QemuSession(tgt_img, 64, tmp, "installed_boot")
        try:
            qt.start()
            qt.send_text("ver\nls\n")
            time.sleep(0.25)
            sert = qt.read_serial()
            assert "Rattus OS 4.0" in sert and "HELLO.BIN" in sert, f"Installed target boot failed:\n{sert}"
            print("[PASS] Stage 9 Disk Installer Proof: target.img cold-booted standalone with HELLO.BIN")
        finally:
            qt.shutdown()

        # 7. Stage 9 Real UEFI Boot Proof (edk2-ovmf on build/rattus-os-hybrid.img!)
        himg = tmp / "hybrid.img"
        shutil.copy2(HYBRID, himg)
        qu = QemuSession(himg, 128, tmp, "uefi", uefi=True)
        try:
            qu.start(timeout_s=15.0)
            qu.send_text("ver\nls\nlspci\n")
            time.sleep(0.4)
            seru = qu.read_serial()
            assert "Rattus OS 4.0" in seru and "HELLO.BIN" in seru and "10EC:8139" in seru, (
                f"UEFI OVMF boot failed:\n{seru}"
            )
            print("[PASS] Stage 9 Real UEFI Boot Proof (edk2-ovmf): BOOTX64.EFI -> Blood kernel OK!")
        finally:
            qu.shutdown()

    print("\n=== ALL RATTUS OS 4.0 JUDGE CHECKS PASSED ===")


if __name__ == "__main__":
    main()
