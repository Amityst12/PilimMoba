"""Tries build/PilimMoba-Setup.exe in every situation it has to survive, against a stand-in for GitHub on this computer.

    python tools/try_installer.py [real] [case ...]

Everything happens in build/installer_test, below a folder whose name has Hebrew letters and a space. "real" also downloads the
newest version from GitHub. The windows open on the second screen, take pictures of themselves and never get the focus.
"""
import hashlib
import http.server
import io
import json
import os
import shutil
import subprocess
import sys
import threading
import time
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SETUP = ROOT / "build/PilimMoba-Setup.exe"
PLACE = ROOT / "build/installer_test"
NEW = "9.9.9"
failed = []


def package(names):
    data = io.BytesIO()
    with zipfile.ZipFile(data, "w", zipfile.ZIP_DEFLATED) as box:
        for name in names:
            box.writestr(name, os.urandom(3_000_000))
    return data.getvalue()


GOOD = package(["PilimMoba/PilimMoba.exe", "PilimMoba/PilimMoba.pck", "PilimMoba/קרא אותי.txt"])
EVIL = package(["PilimMoba/PilimMoba.exe", "PilimMoba/PilimMoba.pck", "PilimMoba/../../evil.txt"])


class GitHub(http.server.BaseHTTPRequestHandler):
    """The first part of the address says what goes wrong."""
    cut_off = 0

    def do_GET(self):
        case, rest = self.path.strip("/").split("/", 1)
        body = EVIL if case == "evil" else GOOD
        if case == "hang":
            return time.sleep(12)
        if rest == "releases/latest":
            self.send_response(302)
            self.send_header("Location", f"http://127.0.0.1/{case}/releases/tag/v{NEW}")
            self.end_headers()
        elif rest.startswith("api/"):
            if case == "tired":
                return self.send_error(403)
            digest = "0" * 64 if case == "wrong" else hashlib.sha256(body).hexdigest()
            self.answer(json.dumps({"assets": [{"name": "other.zip", "digest": None}, {"name": f"PilimMoba-{NEW}.zip", "digest": "sha256:" + digest}]}).encode())
        else:
            half = case == "cut" and GitHub.cut_off < 1
            GitHub.cut_off += half
            self.answer(body, 0.25 if case == "slow" else 0, half)

    def answer(self, body, pause=0.0, only_half=False):
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        step = max(len(body) // 16, 1)
        try:
            for at in range(0, len(body) // (2 if only_half else 1), step):
                self.wfile.write(body[at:at + step])
                time.sleep(pause)
        except OSError:
            pass

    def log_message(self, *_):
        pass


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), GitHub)
threading.Thread(target=server.serve_forever, daemon=True).start()


class Case:
    def __init__(self, name):
        self.name, self.folder = name, PLACE / f"בדיקה {name}"
        shutil.rmtree(self.folder, ignore_errors=True)
        self.home = self.folder / "local/Programs/Pilim MOBA"
        self.launcher = self.home / "Pilim MOBA.exe"

    def play(self, page="", program=None, wait=90, **options):
        said = [f"--{key}={value}" for key, value in options.items()]
        if page:
            said.append("--page=" + (page if "://" in page else f"http://127.0.0.1:{server.server_port}/{page}"))
        began = time.time()
        self.run = subprocess.Popen([program or SETUP, f"--test={self.folder}", *said])
        if wait:
            try:
                self.code = self.run.wait(wait)
            except subprocess.TimeoutExpired:
                self.run.kill()
                self.code = "still running"
        self.seconds = time.time() - began
        return self

    def install(self, version="1.0.0"):
        """As if this version had been there before."""
        game = self.home / "game"
        game.mkdir(parents=True)
        for name in ("PilimMoba.exe", "PilimMoba.pck"):
            (game / name).write_text("old")
        (game / "version.txt").write_text(version)
        shutil.copy(SETUP, self.launcher)
        return self

    @property
    def version(self):
        note = self.home / "game/version.txt"
        return note.read_text() if note.exists() else ""

    @property
    def log(self):
        path = self.home / "log.txt"
        return path.read_text("utf-8") if path.exists() else ""

    def check(self, what, holds):
        print(f"  {'ok    ' if holds else 'FAILED'} {self.name}: {what}")
        if not holds:
            failed.append(f"{self.name}: {what}")
            print("    " + self.log[-1500:].replace("\n", "\n    "))

    def is_clean(self):
        left = sorted(path.name for path in self.home.iterdir())
        self.check(f"nothing is left lying about: {left}", left == ["Pilim MOBA.exe", "game", "log.txt"])


def first_time():
    case = Case("first").play("ok")
    case.check(f"installed after one click ({case.seconds:.0f} s)", case.version == NEW and case.code == 0)
    case.check("the files are the ones from the zip", (case.home / "game/PilimMoba.exe").read_bytes() == zipfile.ZipFile(io.BytesIO(GOOD)).read("PilimMoba/PilimMoba.exe"))
    case.check("the file with the Hebrew name is there", (case.home / "game/קרא אותי.txt").exists())
    target = str(case.launcher).encode("utf-16-le")
    for place in ("desktop", "menu"):
        path = case.folder / place / "Pilim MOBA.lnk"
        case.check(f"the shortcut in {place} leads to it", path.exists() and target in path.read_bytes())
    case.is_clean()
    case.play("ok", case.launcher)
    case.check(f"the second start goes straight into the game ({case.seconds:.1f} s)", case.code == 0 and case.log.count("downloaded") == 1 and case.log.count("starting") == 2)
    mine = case.home / "mine.txt"
    mine.write_text("not yours")
    case.play("ok", case.launcher, uninstall="")
    left = [path.name for path in case.home.iterdir()]
    case.check(f"removing it leaves only what is not ours: {left}", case.code == 0 and left == ["mine.txt"] and not list(case.folder.glob("*/*.lnk")))


def update():
    case = Case("update").install().play("ok")
    case.check("an old version is replaced", case.version == NEW and case.code == 0)
    case.is_clean()


def offline():
    case = Case("offline").install().play("http://127.0.0.1:9")
    case.check(f"without a line the installed version starts ({case.seconds:.1f} s)", case.code == 0 and "starting 1.0.0" in case.log)
    case = Case("offline first").play("http://127.0.0.1:9")
    case.check("without a line and without a game it says so", case.code == 2 and "newest: no answer" in case.log and case.version == "")


def hang():
    case = Case("hang").install().play("hang")
    case.check(f"nobody waits for a line that does not answer ({case.seconds:.1f} s)", case.code == 0 and "starting 1.0.0" in case.log and case.seconds < 9)


def damaged():
    case = Case("wrong").install().play("wrong")
    case.check("a file with another fingerprint is refused, the old version stays", case.code == 2 and case.version == "1.0.0")
    case = Case("evil").play("evil")
    case.check("a file cannot be put outside of the folder", case.code == 2 and not list(case.folder.rglob("evil.txt")) and case.version == "")
    case = Case("cut").play("cut")
    case.check("a download that breaks off is started again", case.version == NEW and case.code == 0 and "download 1" in case.log)
    case = Case("tired").play("tired")
    case.check("it works without the fingerprint too", case.version == NEW and case.code == 0 and "expected: unknown" in case.log)


def killed():
    case = Case("killed").install()
    case.play("slow", wait=0)
    time.sleep(3.5)
    case.run.kill()
    case.run.wait()
    case.check("switched off in the middle of the download: the old version is still there", case.version == "1.0.0" and (case.home / "download.part").exists())
    case.play("ok")
    case.check("and the next start gets the new one", case.version == NEW and case.code == 0)
    case.is_clean()
    case = Case("between").install()
    (case.home / "game").rename(case.home / "old")
    case.play("http://127.0.0.1:9")
    case.check("switched off between the two moves: the old version comes back", case.version == "1.0.0" and "starting 1.0.0" in case.log)


def rather_play():
    case = Case("rather").install()
    case.play("slow", then="old")
    case.check("a slow download can be watched to its end", case.version == NEW)


def in_use():
    case = Case("in use").install()
    with open(case.home / "game/PilimMoba.exe", "rb"):
        case.play("ok", then="old")
        case.check("while the game is open it is not touched, and the old version can be played", case.version == "1.0.0" and "starting 1.0.0" in case.log and case.code == 0)
    case.play("ok")
    case.check("once it is closed the update works", case.version == NEW)


def real():
    case = Case("real").play(wait=600)
    newest = sorted(ROOT.glob("build/PilimMoba-*.zip"), key=lambda path: path.stat().st_mtime)[-1]
    box = zipfile.ZipFile(newest)
    same = all((case.home / "game" / Path(name).name).read_bytes() == box.read(name) for name in box.namelist())
    case.check(f"GitHub gave version {case.version} in {case.seconds:.0f} s, the same files as {newest.name}", case.code == 0 and same and "expected: unknown" not in case.log)
    case.is_clean()


if __name__ == "__main__":
    wanted = sys.argv[1:] or ["first_time", "update", "offline", "hang", "damaged", "killed", "rather_play", "in_use"]
    for name in wanted:
        globals()[name]()
    print(f"INSTALLER {'all fine' if not failed else str(len(failed)) + ' FAILED'}")
    sys.exit(bool(failed))
