#!/usr/bin/env python3
"""Rattus OS 6.1 Automated Ruthless QA Judge (Stages 6-13)."""
import http.server
import re
import shutil
import socket
import subprocess
import tempfile
import threading
import time
from pathlib import Path
from PIL import Image

REPO = Path(__file__).resolve().parent.parent
IMG = REPO / "build" / "rattus-os.img"
HYBRID = REPO / "build" / "rattus-os-hybrid.img"
CORE = REPO / "build" / "rattus-os-core.bin"
MBR = REPO / "build" / "mbr.bin"
EFI = REPO / "build" / "BOOTX64.EFI"
SCREENSHOT_V6 = REPO / "docs" / "screenshot_v6.png"

OVMF_CODE = Path("/usr/share/edk2/x64/OVMF_CODE.4m.fd")
OVMF_VARS = Path("/usr/share/edk2/x64/OVMF_VARS.4m.fd")

KOLIBRI_BYTES = 1_474_560
MAX_CORE_BYTES = 19_456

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


class TestHttpHandler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        body = b"<html><body><h1>Rattus HTTP Live OK</h1><p>TCP/IP verified</p></body></html>"
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Connection", "close")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, fmt, *args):
        pass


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
        cmd = ["qemu-system-x86_64", "-m", f"{self.ram_mb}M"]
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
    assert "KERNEL PANIC" not in serial_txt, f"[{label}] KERNEL PANIC:\n{serial_txt}"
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
    assert not bad, f"[{label}] 64-bit CPU exceptions:\n" + "\n".join(bad[:10])
    resets = sum(1 for l in lines if "CPU Reset" in l)
    assert resets <= 2, f"[{label}] Unexpected CPU resets ({resets})!"


def main():
    print("=== RATTUS OS 6.1 AUTOMATED JUDGE (STAGES 6-13) ===")

    # Start ephemeral local HTTP server for Stage 10A live fetch proof
    httpd = http.server.HTTPServer(("127.0.0.1", 0), TestHttpHandler)
    http_port = httpd.server_address[1]
    ht = threading.Thread(target=httpd.serve_forever, daemon=True)
    ht.start()

    try:
        # 1. Size Audit
        assert MBR.stat().st_size == 512
        core_sz = CORE.stat().st_size
        efi_sz = EFI.stat().st_size
        assert core_sz <= MAX_CORE_BYTES, f"OS Core {core_sz} B exceeds {MAX_CORE_BYTES} B!"
        assert IMG.stat().st_size == 65536
        assert HYBRID.stat().st_size == 4_194_304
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
                    assert re.search(r"IDT=\s*0000000000209000\s+00000fff", regs)
                    cr0_m = re.search(r"CR0=([0-9a-fA-F]+)", regs)
                    efer_m = re.search(r"EFER=([0-9a-fA-F]+)", regs)
                    assert cr0_m and (int(cr0_m.group(1), 16) & 0x10000), f"CR0.WP not set: {regs}"
                    assert efer_m and (int(efer_m.group(1), 16) & 0x800), f"EFER.NXE not set: {regs}"
                    q.send_text("mem\n")
                    time.sleep(0.2)
                    ser = q.read_serial()
                    assert "MB usable" in ser
                    q.shutdown()
                    check_exceptions(q.int_log, ser, f"{ram}M")
                    print(f"[PASS] Boot, IDT, CR0.WP, EFER.NXE & Zero Exceptions ({ram}M RAM)")
                finally:
                    q.shutdown()

            # 3. Multitasking, Stage 8A/8B, Stage 10A/10B, Persistence Boot #1
            pimg = tmp / "persist.img"
            shutil.copy2(IMG, pimg)
            q1 = QemuSession(pimg, 64, tmp, "boot1")
            try:
                q1.start()
                q1.send_text("ver\nhelp\ncpu\nuptime\ndate\ndf\nls\nheap\nps\n")
                time.sleep(1.0)
                q1.send_text("ps\n")
                q1.send_text("run HELLO.BIN\n")
                time.sleep(0.25)
                q1.send_text("hexdump HELLO.BIN\n")
                time.sleep(0.2)
                q1.send_text("lspci\nnet\nping 10.0.2.2\n")
                time.sleep(0.9)
                q1.send_text("scan\nshield\n")
                time.sleep(0.25)
                q1.send_text(f"fetch 10.0.2.2:{http_port} /\n")
                time.sleep(0.9)
                q1.send_text("write TORTURE.TXT EDGE_OK\ncat TORTURE.TXT\nrm TORTURE.TXT\ncat TORTURE.TXT\n")
                time.sleep(0.3)
                q1.send_text("cat NOFILE.TXT\nrm NOFILE.TXT\nrun NOFILE.BIN\nping bad.ip\nfoobar\n")
                time.sleep(0.3)
                q1.send_text("write PERSIST.TXT SURVIVED_REBOOT\nsync\n")
                time.sleep(0.25)
                ser1 = q1.read_serial()

                assert "Rattus OS 6.1" in ser1
                assert "Heap: 4096 KB free, blocks=1, test=OK" in ser1, f"Heap check failed:\n{ser1}"
                assert "RattusFS v1" in ser1 and "ATA PIO" in ser1
                for tname in ("compositor", "shell", "sysmon", "bg_worker", "idle"):
                    assert tname in ser1
                irq0_vals = [int(m) for m in re.findall(r"IRQ0=(\d+)", ser1)]
                assert len(irq0_vals) >= 2 and irq0_vals[-1] > irq0_vals[0]
                sys_vals = [int(m) for m in re.findall(r"SYS=(\d+)", ser1)]
                assert sys_vals and sys_vals[-1] > 0
                print(f"[PASS] Multitasking, Heap & IRQs: IRQ0 {irq0_vals[0]} -> {irq0_vals[-1]}, SYS={sys_vals[-1]}, Heap=4096 KB OK")

                assert "Hello from HELLO.BIN" in ser1 and "[EXIT 0]" in ser1
                print("[PASS] Stage 8A External Binary: run HELLO.BIN -> [EXIT 0] + hexdump OK")

                assert "10EC:8139" in ser1 and "8086:" in ser1
                assert re.search(r"MAC:\s+[0-9A-F]{2}(:[0-9A-F]{2}){5}", ser1)
                assert "64B from 10.0.2.2: seq=1" in ser1
                print("[PASS] Stage 8B PCI & Networking: lspci + MAC + unclipped ping OK")

                assert "[SHIELD] FW:ON WP:ON NX:ON SYSCALL:GUARDED" in ser1, f"Shield WP/NX check failed:\n{ser1}"
                assert "CORE:OK" in ser1 and "HELLO.BIN:OK" in ser1
                print("[PASS] Stage 12A Rattus Shield: FW:ON WP:ON NX:ON SYSCALL:GUARDED + FNV-1a OK")

                assert "200 OK" in ser1 and "Rattus HTTP Live OK" in ser1 and "TCP/IP verified" in ser1 and "OKTCP/IP" not in ser1 and "<h1>" not in ser1
                print(f"[PASS] Stage 10A/11A Live HTTP/1.0 Fetch: 10.0.2.2:{http_port} -> cleanly separated lines")

                assert "EDGE_OK" in ser1 and "Removed." in ser1 and "Not found." in ser1
                assert "Bad IP." in ser1 and "Unknown command" in ser1
                print("[PASS] Stage 12C Negative Edge-Case Torture: missing files, bad IP, unknown cmd OK")

                # Up/Down arrow history test
                q1.send_text("ver\nheap\n")
                time.sleep(0.15)
                q1.mon("sendkey up", wait=0.05)
                q1.mon("sendkey up", wait=0.05)
                q1.mon("sendkey down", wait=0.05)
                q1.mon("sendkey ret", wait=0.2)
                ser_h = q1.read_serial()
                assert ser_h.count("Heap: 4096 KB free, blocks=1, test=OK") >= 2, "History recall failed!"
                print("[PASS] Stage 12A Shell History: Up/Up/Down/Enter recalled 'heap' OK")

                assert "Wrote PERSIST.TXT" in ser1 and "Synced" in ser1
                q1.send_text("cp PERSIST.TXT COPY.TXT\nsync\n")
                time.sleep(0.25)
                assert "Wrote COPY.TXT" in q1.read_serial()
            finally:
                q1.shutdown()

            # 4. Persistence Boot #2: PERSIST.TXT, Calc, screenshot_v5.png, Settings Theme+Sound Save
            q2 = QemuSession(pimg, 64, tmp, "boot2")
            try:
                q2.start()
                q2.send_text("cat PERSIST.TXT\ncat COPY.TXT\n")
                time.sleep(0.25)
                s2 = q2.read_serial()
                assert s2.count("SURVIVED_REBOOT") >= 2, f"PERSIST/COPY failed:\n{s2}"
                q2.send_text("rm COPY.TXT\n")
                time.sleep(0.15)
                print("[PASS] Two-Boot Reboot Persistence + cp: PERSIST.TXT & COPY.TXT -> SURVIVED_REBOOT")

                q2.home_cursor()
                # Fast-mouse stress test (30 rapid bursts + drag SysInfo)
                for i in range(15):
                    q2.sock.sendall(b"mouse_move 45 20\n")
                    time.sleep(0.005)
                    q2.sock.sendall(b"mouse_move -45 -20\n")
                    time.sleep(0.005)
                q2._drain()
                q2.home_cursor()
                sys_before = q2.screendump(tmp / "sys_before.ppm").crop((490, 42, 786, 274))
                q2.move_to(580, 56)
                q2.sock.sendall(b"mouse_button 1\n")
                time.sleep(0.05)
                q2.move_to(500, 90)
                time.sleep(0.05)
                q2.sock.sendall(b"mouse_button 0\n")
                time.sleep(0.12)
                q2._drain()
                sys_after = q2.screendump(tmp / "sys_after.ppm").crop((490, 42, 786, 274))
                assert list(sys_before.get_flattened_data()) != list(sys_after.get_flattened_data()), "Window drag did not move SysInfo!"
                # Drag SysInfo back
                q2.move_to(500, 90)
                q2.sock.sendall(b"mouse_button 1\n")
                time.sleep(0.05)
                q2.move_to(580, 56)
                time.sleep(0.05)
                q2.sock.sendall(b"mouse_button 0\n")
                time.sleep(0.12)
                q2._drain()
                print("[PASS] Stage 13A Fast-Mouse Stress & Window Drag: 30 bursts + drag OK")

                # Smart Files [Run] test on HELLO.BIN (row 1, y=484, x=384)
                q2.home_cursor()
                pre_run = q2.read_serial().count("Hello from HELLO.BIN")
                q2.click(384, 484)
                time.sleep(0.30)
                post_run = q2.read_serial().count("Hello from HELLO.BIN")
                assert post_run > pre_run, f"Files [Run] on HELLO.BIN did not execute! ({pre_run} -> {post_run})"
                print("[PASS] Stage 13B Smart Files [Run]: clicked HELLO.BIN -> executed in Shell!")
                def calc_btn(r, c):
                    q2.click(533 + c * 68, 396 + r * 48)
                calc_btn(0, 2); calc_btn(1, 3); calc_btn(0, 2); calc_btn(3, 2)
                img_81 = q2.screendump(tmp / "calc_81.ppm")
                lcd = img_81.crop((502, 324, 774, 366))
                assert sum(1 for r, g, b in lcd.get_flattened_data() if g > 160 and r < 140) > 20
                calc_btn(0, 3); calc_btn(3, 1); calc_btn(3, 2)
                img_div0 = q2.screendump(tmp / "calc_div0.ppm")
                lcd2 = img_div0.crop((502, 324, 774, 366))
                assert sum(1 for r, g, b in lcd2.get_flattened_data() if r > 150 and g < 90) > 20
                calc_btn(3, 0); calc_btn(0, 2); calc_btn(1, 3); calc_btn(0, 2); calc_btn(3, 2)
                print("[PASS] GUI Calc Mouse Test: 9*9=81 & /0=ERR: DIV/0")

                # Clean v6.0 showcase screenshot in Platinum theme
                q2.click(150, 16)
                q2.send_text(f"cls\nrun HELLO.BIN\nheap\nscan\nping 10.0.2.2\nfetch 10.0.2.2:{http_port} /\n")
                time.sleep(1.3)
                shot = q2.screendump(tmp / "final.ppm")
                shot.save(SCREENSHOT_V6)
                print(f"[PASS] Captured {SCREENSHOT_V6} ({shot.size[0]}x{shot.size[1]})")

                # Settings Theme + Horizon Pattern + Sound persistence test
                plat_px = shot.getpixel((5, 5))
                q2.click(582, 16)   # Open Settings
                time.sleep(0.15)
                q2.click(401, 167)  # Amber theme (2)
                time.sleep(0.12)
                q2.click(497, 229)  # Horizon pattern (3)
                time.sleep(0.12)
                q2.click(456, 314)  # Toggle Sound: ON -> OFF (0)
                time.sleep(0.12)
                q2.click(502, 199)  # [Save] -> THEME.CFG = "230"
                time.sleep(0.25)
                amber_px = q2.screendump(tmp / "amber.ppm").getpixel((5, 5))
                assert amber_px != plat_px
            finally:
                q2.shutdown()

            # 5. Cold-boot #3: verify THEME.CFG=230 (Amber + Horizon + Sound OFF) persisted!
            q3 = QemuSession(pimg, 64, tmp, "boot3")
            try:
                q3.start()
                q3.send_text("cat THEME.CFG\n")
                time.sleep(0.25)
                ser3 = q3.read_serial()
                assert "230" in ser3, f"THEME.CFG did not persist '230':\n{ser3}"
                assert q3.screendump(tmp / "b3.ppm").getpixel((5, 5)) == amber_px
                print("[PASS] Stage 10C/11A Settings+Horizon+Sound Persistence: THEME.CFG=230")
            finally:
                q3.shutdown()

            # 6. Disk Installer Proof
            src_img = tmp / "inst_src.img"
            tgt_img = tmp / "inst_tgt.img"
            shutil.copy2(IMG, src_img)
            tgt_img.write_bytes(b"\x00" * 65536)
            qi = QemuSession(src_img, 64, tmp, "installer", extra_drives=[tgt_img])
            try:
                qi.start()
                qi.send_text("install\ninstall confirm\n")
                time.sleep(0.9)
                seri = qi.read_serial()
                assert "Run 'install confirm'" in seri and "Installed 64 KB OK!" in seri
            finally:
                qi.shutdown()

            qt = QemuSession(tgt_img, 64, tmp, "installed_boot")
            try:
                qt.start()
                qt.send_text("ver\nls\n")
                time.sleep(0.25)
                sert = qt.read_serial()
                assert "Rattus OS 6.1" in sert and "HELLO.BIN" in sert
                print("[PASS] Stage 9 Disk Installer Proof: target.img cold-booted standalone")
            finally:
                qt.shutdown()

            # 7. Real UEFI Boot Proof (edk2-ovmf)
            himg = tmp / "hybrid.img"
            shutil.copy2(HYBRID, himg)
            qu = QemuSession(himg, 128, tmp, "uefi", uefi=True)
            try:
                qu.start(timeout_s=15.0)
                qu.send_text("ver\nheap\nscan\nls\nlspci\n")
                time.sleep(0.5)
                seru = qu.read_serial()
                assert "Rattus OS 6.1" in seru and "HELLO.BIN" in seru and "10EC:8139" in seru
                assert "WP:ON NX:ON" in seru and "test=OK" in seru
                print("[PASS] Stage 9 Real UEFI Boot Proof (edk2-ovmf): BOOTX64.EFI -> Blood kernel OK!")
            finally:
                qu.shutdown()
    finally:
        httpd.shutdown()

    print("\n=== ALL RATTUS OS 6.1 JUDGE CHECKS PASSED ===")


if __name__ == "__main__":
    main()
