"""Find WoW Forever's game folder (the _forever_ folder inside World of Warcraft) on this PC.

Only looks, never changes anything outside our own folder. Where it looks, in order:
    1. Battle.net's list of installed games (C:/ProgramData/Battle.net/Agent/product.db): paths only.
    2. Windows' list of installed programs (the Uninstall keys Battle.net writes for each WoW version).
    3. The usual places on each local hard drive (Program Files, Games, Battle.net, ...).
Each place found is a World of Warcraft folder; the game folders are the _name_ folders inside it. A game
folder says which game it is in its .flavor.info file: "wowf" is WoW Forever (checked 14 Dec 2026 on
Zacslip's PC: _forever_ = wowf, _classic_era_ = wow_classic_era, _ptr_ = wowt).

check() is the gate for any folder the user picks: it must be WoW Forever's game folder (or a folder
around / inside it that leads there), never just any folder, so the app can't write into the wrong place.
"""
import os
import re
import sys

FOREVER = "wowf"
GAME_DIR = "_forever_"
ADDON = "YeahNahMate"
FLAVOR_FILE = ".flavor.info"
NAMES = {                       # what to call other WoW versions when someone picks their folder
    "wow": "WoW (the current expansion)",
    "wowt": "WoW's test realm (PTR)",
    "wow_beta": "WoW's beta",
    "wow_classic": "WoW Classic",
    "wow_classic_era": "WoW Classic Era",
    "wow_classic_ptr": "WoW Classic's test realm",
    "wow_classic_era_ptr": "WoW Classic Era's test realm",
    "wow_classic_beta": "WoW Classic's beta",
}
USUAL = (
    r"Program Files (x86)\World of Warcraft",
    r"Program Files\World of Warcraft",
    r"World of Warcraft",
    r"Games\World of Warcraft",
    r"Battle.net\World of Warcraft",
    r"BattleNet\World of Warcraft",
    r"Blizzard\World of Warcraft",
    r"Program Files (x86)\Battle.net\World of Warcraft",
)
PRODUCT_DB = r"C:\ProgramData\Battle.net\Agent\product.db"
_PATH = re.compile(rb"[A-Za-z]:[\\/][\x20-\x7e]{1,240}")
MAX_DB = 4 * 1024 * 1024


def flavor(game):
    """The game's flavour from its .flavor.info ("wowf" for Forever), or None if it has none."""
    try:
        with open(os.path.join(game, FLAVOR_FILE), encoding="utf-8", errors="replace") as f:
            lines = [ln.strip() for ln in f.read(1024).splitlines() if ln.strip()]
    except OSError:
        return None
    # Line 1 is the header ("Product Flavor!STRING:0"), line 2 the value.
    return lines[1].lower() if len(lines) > 1 and "!" in lines[0] else None


def has_game_exe(folder):
    try:
        return any(n.lower().startswith("wow") and n.lower().endswith(".exe") for n in os.listdir(folder))
    except OSError:
        return False


def is_forever(game):
    """Is this WoW Forever's game folder? Its .flavor.info says wowf, or (if it has none) it's named
    _forever_ and has the game in it."""
    if not os.path.isdir(game):
        return False
    f = flavor(game)
    if f is not None:
        return f == FOREVER
    return os.path.basename(os.path.normpath(game)).lower() == GAME_DIR and has_game_exe(game)


def has_addon(game):
    return os.path.isfile(os.path.join(game, "Interface", "AddOns", ADDON, ADDON + ".toc"))


def games_in(root):
    """The _name_ game folders inside a World of Warcraft folder."""
    try:
        names = os.listdir(root)
    except OSError:
        return []
    return [os.path.join(root, n) for n in sorted(names)
            if len(n) > 2 and n.startswith("_") and n.endswith("_") and os.path.isdir(os.path.join(root, n))]


# Where to look ------------------------------------------------------------------------------------


def from_product_db(path=PRODUCT_DB):
    """Folders named in Battle.net's product list. A plain scan for drive paths: each is only a place to
    look, checked on disk before it counts."""
    try:
        if os.path.getsize(path) > MAX_DB:
            return []
        with open(path, "rb") as f:
            data = f.read()
    except OSError:
        return []
    out = []
    for m in _PATH.findall(data):
        p = os.path.normpath(m.decode("ascii", "replace"))
        if p not in out:
            out.append(p)
    return out


def from_registry():
    """InstallLocation of every WoW version in Windows' installed programs list."""
    if sys.platform != "win32":
        return []
    import winreg
    out = []
    places = [(winreg.HKEY_LOCAL_MACHINE, winreg.KEY_WOW64_32KEY), (winreg.HKEY_LOCAL_MACHINE, winreg.KEY_WOW64_64KEY),
              (winreg.HKEY_CURRENT_USER, 0)]
    for hive, view in places:
        try:
            top = winreg.OpenKey(hive, r"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall", 0,
                                 winreg.KEY_READ | view)
        except OSError:
            continue
        with top:
            i = 0
            while True:
                try:
                    name = winreg.EnumKey(top, i)
                except OSError:
                    break
                i += 1
                try:
                    with winreg.OpenKey(top, name) as k:
                        def value(v):
                            try:
                                x = winreg.QueryValueEx(k, v)[0]
                                return x if isinstance(x, str) else ""
                            except OSError:
                                return ""
                        uninstall, where = value("UninstallString"), value("InstallLocation")
                except OSError:
                    continue
                if where and "Blizzard" in uninstall and "--uid=wow" in uninstall:
                    p = os.path.normpath(where)
                    if p not in out:
                        out.append(p)
    return out


def local_drives():
    """Letters of this PC's own hard drives (no network, DVD or USB-stick drives: they can be slow)."""
    if sys.platform != "win32":
        return []
    import ctypes
    k32 = ctypes.WinDLL("kernel32", use_last_error=True)
    k32.GetDriveTypeW.argtypes = [ctypes.c_wchar_p]
    mask = k32.GetLogicalDrives()
    return [chr(65 + i) for i in range(26) if mask >> i & 1 and k32.GetDriveTypeW(f"{chr(65 + i)}:\\") == 3]


def usual_places(drives=None):
    return [f"{d}:\\{p}" for d in (local_drives() if drives is None else drives) for p in USUAL]


def find(places=None):
    """Every WoW Forever game folder found, the ones with Yeah Nah Mate installed first."""
    if places is None:
        places = from_product_db() + from_registry() + usual_places()
    seen, found = set(), []
    for place in places:
        for game in [place] + games_in(place):
            key = os.path.normcase(os.path.normpath(game))
            if key in seen:
                continue
            seen.add(key)
            if is_forever(game):
                found.append(os.path.normpath(game))
    return sorted(found, key=lambda g: not has_addon(g))


def best(places=None):
    """The one folder to use without asking, or None if there's none (or more than one to pick from)."""
    found = find(places)
    if len(found) == 1:
        return found[0]
    with_addon = [g for g in found if has_addon(g)]
    return with_addon[0] if len(with_addon) == 1 else None


# A folder the user picked ---------------------------------------------------------------------------


def check(folder):
    """(WoW Forever's game folder, None) for a picked folder, or (None, what's wrong in plain words).
    Picking the World of Warcraft folder, or Interface / AddOns inside the game folder, also works."""
    if not folder or not os.path.isdir(folder):
        return None, "That folder doesn't exist."
    folder = os.path.normpath(os.path.abspath(folder))
    tries = [folder]
    parts = folder.lower().split(os.sep)
    if parts[-1] == "addons" and len(parts) > 2 and parts[-2] == "interface":
        tries.append(os.path.dirname(os.path.dirname(folder)))
    elif parts[-1] == "interface":
        tries.append(os.path.dirname(folder))
    for t in tries:
        if is_forever(t):
            return t, None
    inside = [g for g in games_in(folder) if is_forever(g)]
    if inside:
        return inside[0], None
    for t in tries:
        f = flavor(t)
        if f:
            what = NAMES.get(f, "a different version of WoW")
            return None, (f"That folder is for {what}, not WoW Forever. Pick the {GAME_DIR} folder inside "
                          "your World of Warcraft folder.")
    return None, (f"That isn't WoW Forever's folder. Pick the {GAME_DIR} folder inside your World of "
                  "Warcraft folder.")
