"""Cuts the painted sheets into UI icons.

Usage: python tools/make_ui_art.py <folder with the painted sheets> [contact sheet to write]
Champion sheets (<id>.jpg) hold 3x2 pictures: passive, Q, W, E, R and a spare. items.jpg holds 5x3.
splash_<n>.jpg gives the splash art, the portrait and the loading card of champion n; logo.jpg is keyed
from black and backdrop.jpg is the painting behind the main menu.
Missing pictures are skipped, so the script can run again when more are painted.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "icons")
CHAMPIONS = ["erez", "stephen", "amit", "nissim", "rogo", "yakir", "edgy", "duckduck", "oran", "rotem", "luria"]
ITEMS = ["long_sword", "amp_tome", "ruby_crystal", "sapphire_crystal", "dagger",
         "cloth_armor", "null_mantle", "boots", "blade_of_ruin", "storm_bow",
         "archmage_staff", "titan_plate", "spirit_cloak", "crystal_heart", "gold"]
SIZE = 192
SPARES = {"oran": ["comes_around"], "rotem": ["lemon_tree"], "luria": ["garden_set"]}  # The sixth picture of a champion sheet that became a card.
SMALL = {"oran_more": ["whole_squadron"], "rotem_more": ["moulting_season"], "luria_more": ["and_your_friends"]}  # Sheets of 3x2 pictures for cards.
# Sheets of 4x3 pictures for spells, augments and later items: name -> (folder, ids in reading order). "-" is a spare.
MORE = {
    "a1": [("spells", "flash snowball ghost heal barrier ignite exhaust cleanse"), ("augments", "thick_hide elephant_on_ice sharp_tusks quick_trunk")],
    "a2": [("augments", "cold_blood snowball_professor berry_lover golden_trunk mosquito_bite cruel_winter cold_touch porcupine bottomless_trunk long_trunk second_wind light_sleeper")],
    "a3": [("augments", "giant_tamer ember_tusks static_fur wounded_elephant never_stops_growing dangerous_thoughts last_bell wrecking_ball a_big_friend again_again kick_them_down angry_bees")],
    "a4": [("augments", "brave_heart small_but_mighty honey_pot eagle_eye war_drum colossus glass_tusks phoenix_feather echo perpetual_motion twin_tusks living_blizzard")],
    "a5": [("augments", "snow_army endless_hunger falling_stars unstoppable jackpot duck_parade black_hole revolution blood_moon"), ("ui", "reroll mayhem aram")],
    "s1": [("augments", "two_of_a_pack leader_of_the_pack three_suns long_day family_pack second_helping feedback_loop world_tour double_espresso checkmate full_belly meteor")],
    "s2": [("augments", "mirror_mirror everybody_is_invited rolls_back reply_all long_migration hunting_season shield_of_the_herd the_big_five"), ("ui", "stampede quest guide friends")],
    "i1": [("items", "lucky_claw vampire_fang war_hammer serrated_tooth frost_orb blast_stone giants_belt chain_mail spectral_shawl hunters_quiver ember_cinder mercy_charm")],
    "i2": [("items", "endless_tusk hunters_pike blood_tusk black_axe night_runner golden_egg elephant_cleaver triple_tusk last_stand rusty_saw void_scepter ember_mask")],
    "i3": [("items", "thunder_echo frozen_hourglass plague_book leech_staff thorn_mail mammoth_heart frozen_giant mirror_shell village_drum mercy_lantern tea_censer whirl_shoes")],
    "i4": [("items", "berserk_boots mage_boots iron_boots calm_boots clear_boots guardian_horn guardian_orb guardian_hammer berry_juice spirit_whistle storm_crown anchor")],
}
# Middle of the face and width of the portrait, as fractions of the painting; middle of the loading card.
FACES = {
    "erez": (0.507, 0.225, 0.225, 0.50), "stephen": (0.51, 0.25, 0.235, 0.50), "amit": (0.484, 0.215, 0.235, 0.47),
    "nissim": (0.516, 0.225, 0.225, 0.515), "rogo": (0.511, 0.235, 0.25, 0.49), "yakir": (0.531, 0.215, 0.215, 0.53),
    "edgy": (0.49, 0.205, 0.215, 0.49), "duckduck": (0.516, 0.255, 0.27, 0.515),
    "oran": (0.505, 0.325, 0.29, 0.50), "rotem": (0.515, 0.315, 0.30, 0.52), "luria": (0.503, 0.292, 0.235, 0.50),
}


def spans(profile, count):
    """Splits a brightness profile at the darkest line near each expected border."""
    length = len(profile)
    smooth = np.convolve(profile, np.ones(5) / 5, mode="same")
    cuts = [0]
    for k in range(1, count):
        middle, reach = k * length // count, length // count // 6
        cuts.append(middle - reach + int(np.argmin(smooth[middle - reach:middle + reach])))
    return list(zip(cuts, cuts[1:] + [length]))


def trim(profile, limit):
    lit = np.nonzero(profile > limit)[0]
    return (int(lit[0]), int(lit[-1]) + 1) if len(lit) else (0, len(profile))


def cells(path, columns, rows):
    image = Image.open(path).convert("RGB")
    light = np.asarray(image).max(axis=2).astype(float)
    for y0, y1 in spans(light.mean(axis=1), rows):
        for x0, x1 in spans(light[y0:y1].mean(axis=0), columns):
            part = light[y0:y1, x0:x1]
            left, right = trim(part.mean(axis=0), 22)
            top, bottom = trim(part.mean(axis=1), 22)
            side = int(min(right - left, bottom - top) * 0.95)
            cx, cy = x0 + (left + right) // 2, y0 + (top + bottom) // 2
            box = (cx - side // 2, cy - side // 2, cx - side // 2 + side, cy - side // 2 + side)
            yield image.crop(box).resize((SIZE, SIZE), Image.LANCZOS)


def from_renders(source, champion, folder, made):
    """Stand-in until a champion is painted: renders of the 3D model (VisualShots "portraits") over a blurred scene."""
    head, full = (os.path.join(source, "%s_%s.png" % (champion, part)) for part in ("head", "full"))
    scenes = [os.path.join(source, "splash_%d.jpg" % n) for n in range(1, 8)]
    scenes = [path for path in scenes if os.path.exists(path)]
    if not (os.path.exists(head) and os.path.exists(full) and scenes):
        return
    scene = Image.open(scenes[-1]).convert("RGB").filter(ImageFilter.GaussianBlur(16))
    w, h = scene.size
    face, figure = Image.open(head).convert("RGBA"), Image.open(full).convert("RGBA")
    portrait = scene.crop((0, 0, h // 2, h // 2)).resize((256, 256), Image.LANCZOS)
    face = face.resize((256, 256), Image.LANCZOS)
    portrait.paste(face, (0, 0), face)
    portrait.save(os.path.join(ROOT, "champions", champion + ".png"), optimize=True)
    made.append(portrait)
    figure = figure.crop(figure.getbbox())
    figure = figure.resize((int(figure.width * h * 0.94 / figure.height), int(h * 0.94)), Image.LANCZOS)
    scene.paste(figure, ((w - figure.width) // 2, int(h * 0.05)), figure)
    scene.save(os.path.join(folder, champion + "_splash.jpg"), quality=90)
    half = int(h * 0.29)
    scene.crop((w // 2 - half, 0, w // 2 + half, h)).save(os.path.join(folder, champion + "_card.jpg"), quality=90)


def paintings(source, made):
    folder = os.path.join(ROOT, "..", "SplashArts")
    for number, champion in enumerate(CHAMPIONS, 1):
        path = os.path.join(source, "splash_%d.jpg" % number)
        if not os.path.exists(path):
            print("missing splash", champion, "- using the 3D model")
            from_renders(source, champion, folder, made)
            continue
        image = Image.open(path).convert("RGB")
        w, h = image.size
        x, y, width, card = FACES[champion]
        side = int(w * width)
        left, top = int(x * w) - side // 2, max(0, int(y * h) - side // 2)
        face = image.crop((left, top, left + side, top + side)).resize((256, 256), Image.LANCZOS)
        face.save(os.path.join(ROOT, "champions", champion + ".png"), optimize=True)
        made.append(face)
        image.save(os.path.join(folder, champion + "_splash.jpg"), quality=90)
        half = int(h * 0.29)
        image.crop((int(card * w) - half, 0, int(card * w) + half, h)).save(
            os.path.join(folder, champion + "_card.jpg"), quality=90)


def logo(source):
    """Turns the black around the logo transparent and keeps the dark parts inside it."""
    image = Image.open(source).convert("RGB")
    pixels = np.asarray(image).astype(int)
    light = Image.fromarray(np.asarray(image).max(axis=2))
    # The dim blue halo belongs to the outside, so it becomes a see-through glow.
    halo = (pixels[..., 2] - pixels[..., 0] > 14) & (pixels.max(axis=2) < 130)
    solid = Image.fromarray(np.where(halo, 0, np.asarray(light)).astype(np.uint8))
    outside = solid.filter(ImageFilter.MaxFilter(5)).point(lambda v: 0 if v < 34 else 255)
    ImageDraw.floodfill(outside, (0, 0), 128)
    inside = Image.fromarray(np.where(np.asarray(outside) == 128, 0, 255).astype(np.uint8))
    inside = np.asarray(inside.filter(ImageFilter.MinFilter(7)).filter(ImageFilter.GaussianBlur(1.6))) / 255.0
    alpha = np.maximum(inside, np.clip((np.asarray(light) / 255.0 - 0.04) * 1.6, 0.0, 1.0))
    color = np.clip(np.asarray(image) / np.maximum(alpha, 0.05)[..., None], 0, 255)
    color = np.where(inside[..., None] > 0.98, np.asarray(image), color)
    result = Image.fromarray(np.dstack([color, alpha * 255]).astype(np.uint8), "RGBA")
    return result.crop(result.getchannel("A").point(lambda v: 255 if v > 20 else 0).getbbox())


def main():
    source = sys.argv[1]
    made = []
    screens = os.path.join(ROOT, "..", "ui")
    os.makedirs(screens, exist_ok=True)
    paintings(source, made)
    if os.path.exists(os.path.join(source, "logo.jpg")):
        logo(os.path.join(source, "logo.jpg")).save(os.path.join(screens, "logo.png"), optimize=True)
    if os.path.exists(os.path.join(source, "backdrop.jpg")):
        Image.open(os.path.join(source, "backdrop.jpg")).convert("RGB").save(os.path.join(screens, "backdrop.jpg"), quality=92)
    for sheet, parts in MORE.items():
        path = os.path.join(source, sheet + ".jpg")
        if not os.path.exists(path):
            continue
        names = [(folder, name) for folder, ids in parts for name in ids.split()]
        for (folder, name), icon in zip(names, cells(path, 4, 3)):
            os.makedirs(os.path.join(ROOT, folder), exist_ok=True)
            icon.save(os.path.join(ROOT, folder, name + ".png"), optimize=True)
            made.append(icon)
    for champion in CHAMPIONS:
        path = os.path.join(source, champion + ".jpg")
        if not os.path.exists(path):
            print("missing", champion)
            continue
        icons = list(cells(path, 3, 2))
        for key, icon in zip("pqwer", icons):
            icon.save(os.path.join(ROOT, "abilities", "%s_%s.png" % (champion, key)), optimize=True)
            made.append(icon)
        for name, icon in zip(SPARES.get(champion, []), icons[5:]):
            icon.save(os.path.join(ROOT, "augments", name + ".png"), optimize=True)
            made.append(icon)
    for sheet, names in SMALL.items():
        path = os.path.join(source, sheet + ".jpg")
        for name, icon in zip(names, cells(path, 3, 2) if os.path.exists(path) else []):
            icon.save(os.path.join(ROOT, "augments", name + ".png"), optimize=True)
            made.append(icon)
    path = os.path.join(source, "items.jpg")
    if os.path.exists(path):
        for name, icon in zip(ITEMS, cells(path, 5, 3)):
            icon.save(os.path.join(ROOT, "items", name + ".png"), optimize=True)
            made.append(icon)
    print("pictures:", len(made))
    if len(sys.argv) > 2:
        tile = 120
        sheet = Image.new("RGB", (10 * tile, (len(made) + 9) // 10 * tile))
        for i, icon in enumerate(made):
            sheet.paste(icon.resize((tile - 4, tile - 4), Image.LANCZOS), (i % 10 * tile, i // 10 * tile))
        sheet.save(sys.argv[2], quality=88)


main()
