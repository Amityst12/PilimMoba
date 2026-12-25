"""Builds build/PilimMoba-Setup.exe, the one file a friend needs: it fetches the newest version from GitHub and starts it.

    python tools/build_installer.py

Every Windows brings the compiler for it along. The program does not know any version, but EVERY release needs it as a file
beside the zip: the address .../releases/latest/download/PilimMoba-Setup.exe leads into the newest release only.
Needs Pillow for the pictures.
"""
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "tools/installer"
TARGET = ROOT / "build/PilimMoba-Setup.exe"
COMPILER = Path(os.environ["WINDIR"]) / "Microsoft.NET/Framework64/v4.0.30319/csc.exe"
WIDE, HIGH = 1600, 900  # The window is 960 x 540 and up to 1.67 times as large on a sharp screen.


def art():
    """The picture of the main menu with the logo on it. Where the text stands it gets dark."""
    picture = Image.open(ROOT / "assets/ui/backdrop.jpg").convert("RGB")
    tall = round(picture.height * WIDE / picture.width)
    picture = picture.resize((WIDE, tall), Image.LANCZOS).crop((0, 0, WIDE, HIGH)) if tall >= HIGH else picture.resize((WIDE, HIGH), Image.LANCZOS)
    shade = Image.new("L", (1, HIGH))
    for y in range(HIGH):
        low = max(0.0, min(1.0, (y / HIGH - 0.42) / 0.3))
        shade.putpixel((0, y), round(255 * (0.10 + 0.80 * low * low * (3 - 2 * low))))
    picture.paste(Image.new("RGB", picture.size, (9, 16, 32)), (0, 0), shade.resize(picture.size))
    logo = Image.open(ROOT / "assets/ui/logo.png").convert("RGBA")
    logo = logo.resize((round(logo.width * 400 / logo.height), 400), Image.LANCZOS)
    place = ((WIDE - logo.width) // 2, 70)
    glow = Image.new("L", picture.size)
    glow.paste(logo.getchannel("A"), place)
    glow = glow.filter(ImageFilter.GaussianBlur(26)).point(lambda value: min(255, round(value * 0.9)))
    picture.paste(Image.new("RGB", picture.size, (6, 11, 24)), (0, 0), ImageChops.multiply(glow, Image.new("L", picture.size, 215)))
    picture.paste(logo, place, logo)
    return picture


def build():
    if not COMPILER.exists():
        sys.exit(f"No compiler at {COMPILER}")
    TARGET.parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        art().save(work / "art.jpg", quality=88)
        Image.open(ROOT / "icon.png").convert("RGBA").save(work / "icon.ico", sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)])
        parts = ["System", "System.Core", "System.Drawing", "System.Windows.Forms", "System.IO.Compression", "System.IO.Compression.FileSystem", "System.Web.Extensions"]
        command = [COMPILER, "/nologo", "/target:winexe", "/platform:anycpu", "/optimize+", "/codepage:65001", "/warn:4", f"/out:{TARGET}",
                   f"/win32icon:{work / 'icon.ico'}", f"/win32manifest:{SOURCE / 'setup.manifest'}", f"/resource:{work / 'art.jpg'},art.jpg",
                   *(f"/r:{part}.dll" for part in parts), SOURCE / "Setup.cs"]
        done = subprocess.run(command, capture_output=True, text=True, errors="replace")
    if done.stdout.strip():
        print(done.stdout.strip())
    if done.returncode:
        sys.exit("The installer was not built.")
    print(f"{TARGET.relative_to(ROOT)}: {TARGET.stat().st_size / 1e3:.0f} KB")


if __name__ == "__main__":
    build()
