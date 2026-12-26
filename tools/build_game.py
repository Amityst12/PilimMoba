"""Builds the game for the friends: a zip with PilimMoba.exe, which simply opens. They install nothing.

    python tools/build_game.py [--with-voices]

Godot plays a .pck file that lies beside it under the same name, so the engine itself can serve as the program. Once the
export templates are installed (Godot > Editor > Manage Export Templates) the smaller and faster player is used instead.
With --with-voices the recordings on this computer are packed too: keep such a zip among friends.
"""
import os
import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "build" / "PilimMoba"
PRESETS = ROOT / "export_presets.cfg"
VERSION = re.search(r'GAME_VERSION: String = "(.+?)"', (ROOT / "core/GameConst.gd").read_text("utf-8")).group(1)
README = f"""\ufeffפילים MOBA, גרסה {VERSION}

1. מחלצים את כל התיקייה מתוך ה-ZIP. לא מפעילים מתוך ה-ZIP.
2. לחיצה כפולה על PilimMoba.exe. אם Windows מזהיר: "מידע נוסף", ואז "הפעל בכל זאת".
3. משחקים ביחד: אחד לוחץ HOST A GAME ומאשר בחומת האש. השאר כותבים את כתובת ה-IP שלו ולוחצים JOIN.
   לא באותו בית? מתקינים כולם Radmin VPN, נכנסים לאותה רשת ומשתמשים בכתובת שהוא נותן.
   לכולם צריכה להיות אותה גרסה.
4. שרת עצמאי: בתפריט לוחצים SERVER ואז START THE SERVER. השרת ממשיך לרוץ גם אחרי שסוגרים את המשחק.
   החברים לוחצים JOIN עם אחת הכתובות שכתובות שם. מי שנכנס ראשון בוחר מצב, מוסיף בוטים ומתחיל את המשחק.
   לכיבוי: SERVER ואז STOP THE SERVER. משחקים באותה רשת מופיעים לבד בתפריט הראשי.
5. הקול שלכם במשחק: VOICES בתפריט, בוחרים דמות, RECORD, אומרים משפט, STOP.
   SEND שולח את המשפט לאישור. אחרי שהוא מאושר, כולם מקבלים אותו לבד בפעם הבאה שנפגשים בלובי.
"""


def engine():
    found = sorted(ROOT.glob("Godot_v4*win64.exe"))
    path = os.environ.get("GODOT") or (found[-1] if found else shutil.which("godot"))
    return Path(path) if path else sys.exit("No Godot found. Put it into the project folder or set GODOT.")


def export(godot):
    version = subprocess.run([godot, "--version"], capture_output=True, text=True).stdout.strip()
    number = ".".join(version.split(".official")[0].split("."))
    template = Path(os.environ["APPDATA"]) / "Godot/export_templates" / number / "windows_release_x86_64.exe"
    before = PRESETS.read_bytes()
    try:
        text = before.decode("utf-8")
        text = re.sub(r'(_version=")[\d.]+"', rf'\g<1>{VERSION}.0"', text)
        if not template.exists():
            text = text.replace('custom_template/release=""', f'custom_template/release="{godot.as_posix()}"')
        PRESETS.write_bytes(text.encode("utf-8"))
        print("Player:", "export template" if template.exists() else "the engine itself")
        log = subprocess.run([godot, "--headless", "--path", ROOT, "--export-release", "Windows", OUT / "PilimMoba.exe"],
                             capture_output=True, text=True, encoding="utf-8", errors="replace")
    finally:
        PRESETS.write_bytes(before)
    if not (OUT / "PilimMoba.pck").exists() or not (OUT / "PilimMoba.exe").exists():
        sys.exit(log.stdout[-3000:] + log.stderr[-3000:])
    return log.stdout + log.stderr


def drop_signature(path):
    """The new icon breaks the engine's signature, and a broken one looks worse to Windows than none."""
    data = bytearray(path.read_bytes())
    header = int.from_bytes(data[0x3C:0x40], "little") + 24
    entry = header + 112 + 4 * 8  # The certificate table of a 64 bit program.
    at, size = (int.from_bytes(data[entry + i:entry + i + 4], "little") for i in (0, 4))
    if size and at + size <= len(data):
        data[entry:entry + 8] = bytes(8)
        path.write_bytes(data[:at] + data[at + size:])


def add_voices():
    places = [ROOT / "voices", Path(os.environ["APPDATA"]) / "Godot/app_userdata/Pilim MOBA/voices"]
    count = 0
    if "--with-voices" not in sys.argv:
        return count
    for place in places:
        for path in sorted(place.glob("*/*.*")) + sorted(place.glob("approved/*/*.*")):
            if path.stat().st_size and path.parent.name != "waiting":
                target = OUT / "voices" / path.relative_to(place)
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(path, target)
                count += 1
    return count


shutil.rmtree(OUT, ignore_errors=True)
OUT.mkdir(parents=True)
messages = export(engine())
drop_signature(OUT / "PilimMoba.exe")
(OUT / "קרא אותי.txt").write_text(README, "utf-8")
voices = add_voices()
package = OUT.parent / f"PilimMoba-{VERSION}.zip"
with zipfile.ZipFile(package, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as box:
    for path in sorted(OUT.rglob("*")):
        if path.is_file():
            box.write(path, Path("PilimMoba") / path.relative_to(OUT))
for line in messages.splitlines():
    if "ERROR" in line:
        print(line)
print(f"{package.relative_to(ROOT)}: {package.stat().st_size / 1e6:.0f} MB, {voices} recordings")
# Every release needs both files: friends download the small one, and it fetches the zip.
subprocess.run([sys.executable, ROOT / "tools/build_installer.py"], check=True)
