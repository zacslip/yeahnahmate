"""Putting YNM Raid Link on a PC, and taking it off again. Windows' own functions only (ctypes, winreg).

Install (the downloaded .exe, run from anywhere else, offers it; no admin needed, this Windows user only):
    the program       %LOCALAPPDATA%\\Programs\\YNM Raid Link\\YNM Raid Link.exe
    Start menu        <Start menu>\\Programs\\YNM Raid Link.lnk (and, if ticked, one on the desktop)
    Installed apps    HKCU\\...\\Uninstall\\YNMRaidLink, so Windows' Settings > Apps can remove it (--uninstall)
A copy already there is swapped out whole: the new file is written beside it and checked byte for byte
first. A running exe can't be overwritten but can be renamed, so the old one becomes .old and is deleted
the next time the app starts.

Remove (Settings > Remove Raid Link, or Windows' Installed apps) takes away exactly what the app made, and
nothing else: the key in Credential Manager, the Start with Windows value, the shortcuts, the Installed
apps entry, our settings and logs (known file names only), the YeahNahMateLink addon folder if the user
ticks it (known file names only), then the program folder once the app has closed.
"""
import hashlib
import os
import re
import shutil
import subprocess
import sys
import uuid

WINDOWS = sys.platform == "win32"
APP_NAME = "YNM Raid Link"
EXE_NAME = APP_NAME + ".exe"
APP_ID = "YeahNahMate.RaidLink"            # same as theme.windows_setup: the taskbar groups by it
PUBLISHER = "Yeah Nah Mate"
UNINSTALL_KEY = r"Software\Microsoft\Windows\CurrentVersion\Uninstall\YNMRaidLink"
UNINSTALL = "--uninstall"
JUST_INSTALLED = "--installed"
FOLDERID = {
    "programs": "{A77F5D77-2E2B-44C3-A6A2-ABA601054A51}",          # Start menu > Programs (this user)
    "desktop": "{B4BFCC3A-DB2C-424C-B029-7FE99A87C641}",           # can be moved to OneDrive: ask Windows
    "user_programs": "{5CD7AEE2-2219-4A67-B85D-6C9CE15660CB}",     # %LOCALAPPDATA%\Programs
}
_LOG_FILE = re.compile(r"raidlink\.log(\.[0-9-]+)?")


def frozen():
    return bool(getattr(sys, "frozen", False))


def known_folder(name):
    """A Windows known folder (Start menu, desktop, user programs), as Windows has it for this user."""
    if not WINDOWS:
        return None
    import ctypes
    from ctypes import wintypes
    shell32, ole32 = ctypes.windll.shell32, ctypes.windll.ole32
    out = ctypes.c_wchar_p()
    shell32.SHGetKnownFolderPath.argtypes = [ctypes.c_char_p, wintypes.DWORD, wintypes.HANDLE,
                                             ctypes.POINTER(ctypes.c_wchar_p)]
    shell32.SHGetKnownFolderPath.restype = ctypes.c_long
    if shell32.SHGetKnownFolderPath(uuid.UUID(FOLDERID[name]).bytes_le, 0, None, ctypes.byref(out)) != 0:
        return None
    try:
        return out.value
    finally:
        ole32.CoTaskMemFree(out)


class Places:
    """Where everything goes. Tests point every one of these at a temp folder and a test registry key."""

    def __init__(self, program_dir=None, start_menu=None, desktop=None, uninstall_key=UNINSTALL_KEY,
                 data_dir=None):
        if program_dir is None:
            base = known_folder("user_programs") or os.path.join(
                os.environ.get("LOCALAPPDATA") or os.path.expanduser("~"), "Programs")
            program_dir = os.path.join(base, APP_NAME)
        self.program_dir = program_dir
        self.start_menu = start_menu if start_menu is not None else known_folder("programs")
        self.desktop = desktop if desktop is not None else known_folder("desktop")
        self.uninstall_key = uninstall_key
        if data_dir is None:
            import settings
            data_dir = settings.folder()
        self.data_dir = data_dir

    @property
    def exe(self):
        return os.path.join(self.program_dir, EXE_NAME)

    def shortcuts(self):
        return [os.path.join(d, APP_NAME + ".lnk") for d in (self.start_menu, self.desktop) if d]


def same_file(a, b):
    try:
        return os.path.normcase(os.path.realpath(a)) == os.path.normcase(os.path.realpath(b))
    except (OSError, ValueError):
        return False


def is_installed_copy(places, exe=None):
    return same_file(exe or sys.executable, places.exe)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


###################################################################################################
# Shortcuts (.lnk) through the Windows Shell's own ShellLink object


def make_shortcut(lnk, target, description="", icon=None, app_id=APP_ID, args=""):
    """Write a .lnk to `target`. With app_id, Windows ties the shortcut to the app's taskbar button, so a
    pinned shortcut and the running app are one icon."""
    import ctypes
    from ctypes import wintypes
    ole32 = ctypes.windll.ole32
    ole32.CoInitializeEx.restype = ctypes.c_long
    ole32.CoInitializeEx(None, 2)                       # apartment threaded; fine if it was already
    ole32.CoCreateInstance.restype = ctypes.HRESULT     # an error code raises OSError
    ole32.CoCreateInstance.argtypes = [ctypes.c_char_p, ctypes.c_void_p, wintypes.DWORD, ctypes.c_char_p,
                                       ctypes.POINTER(ctypes.c_void_p)]

    def method(obj, index, *argtypes):
        vtable = ctypes.cast(obj, ctypes.POINTER(ctypes.POINTER(ctypes.c_void_p))).contents
        fn = ctypes.WINFUNCTYPE(ctypes.HRESULT, ctypes.c_void_p, *argtypes)(vtable[index])
        return lambda *a: fn(obj, *a)

    def iid(text):
        return uuid.UUID(text).bytes_le

    link = ctypes.c_void_p()
    ole32.CoCreateInstance(iid("00021401-0000-0000-C000-000000000046"), None, 1,          # CLSID_ShellLink
                           iid("000214F9-0000-0000-C000-000000000046"), ctypes.byref(link))  # IShellLinkW
    objs = [link]
    try:
        method(link, 20, ctypes.c_wchar_p)(target)                                      # SetPath
        method(link, 11, ctypes.c_wchar_p)(args)                                        # SetArguments
        method(link, 9, ctypes.c_wchar_p)(os.path.dirname(target))                      # SetWorkingDirectory
        method(link, 7, ctypes.c_wchar_p)(description)                                  # SetDescription
        method(link, 17, ctypes.c_wchar_p, ctypes.c_int)(icon or target, 0)             # SetIconLocation
        if app_id:
            store = ctypes.c_void_p()
            method(link, 0, ctypes.c_char_p, ctypes.POINTER(ctypes.c_void_p))(
                iid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), ctypes.byref(store))       # IPropertyStore
            objs.append(store)

            class PROPERTYKEY(ctypes.Structure):
                _fields_ = [("fmtid", ctypes.c_byte * 16), ("pid", wintypes.DWORD)]

            class PROPVARIANT(ctypes.Structure):
                _fields_ = [("vt", ctypes.c_ushort), ("r1", ctypes.c_ushort), ("r2", ctypes.c_ushort),
                            ("r3", ctypes.c_ushort), ("value", ctypes.c_wchar_p), ("pad", ctypes.c_void_p)]
            key = PROPERTYKEY((ctypes.c_byte * 16).from_buffer_copy(
                iid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3")), 5)                       # System.AppUserModel.ID
            value = PROPVARIANT(31, 0, 0, 0, app_id, None)                              # VT_LPWSTR
            method(store, 6, ctypes.POINTER(PROPERTYKEY), ctypes.POINTER(PROPVARIANT))(
                ctypes.byref(key), ctypes.byref(value))                                 # SetValue
            method(store, 7)()                                                          # Commit
        persist = ctypes.c_void_p()
        method(link, 0, ctypes.c_char_p, ctypes.POINTER(ctypes.c_void_p))(
            iid("0000010B-0000-0000-C000-000000000046"), ctypes.byref(persist))         # IPersistFile
        objs.append(persist)
        os.makedirs(os.path.dirname(lnk), exist_ok=True)
        method(persist, 6, ctypes.c_wchar_p, wintypes.BOOL)(lnk, True)                  # Save
    finally:
        for o in reversed(objs):
            if o:
                method(o, 2)()  # Release (returns a count; nothing to check)


def read_shortcut(lnk):
    """The target a .lnk points at (for checks)."""
    import ctypes
    from ctypes import wintypes
    ole32 = ctypes.windll.ole32
    ole32.CoInitializeEx.restype = ctypes.c_long
    ole32.CoInitializeEx(None, 2)
    ole32.CoCreateInstance.restype = ctypes.HRESULT
    ole32.CoCreateInstance.argtypes = [ctypes.c_char_p, ctypes.c_void_p, wintypes.DWORD, ctypes.c_char_p,
                                       ctypes.POINTER(ctypes.c_void_p)]

    def method(obj, index, *argtypes):
        vtable = ctypes.cast(obj, ctypes.POINTER(ctypes.POINTER(ctypes.c_void_p))).contents
        fn = ctypes.WINFUNCTYPE(ctypes.HRESULT, ctypes.c_void_p, *argtypes)(vtable[index])
        return lambda *a: fn(obj, *a)
    link, persist = ctypes.c_void_p(), ctypes.c_void_p()
    ole32.CoCreateInstance(uuid.UUID("00021401-0000-0000-C000-000000000046").bytes_le, None, 1,
                           uuid.UUID("000214F9-0000-0000-C000-000000000046").bytes_le, ctypes.byref(link))
    try:
        method(link, 0, ctypes.c_char_p, ctypes.POINTER(ctypes.c_void_p))(
            uuid.UUID("0000010B-0000-0000-C000-000000000046").bytes_le, ctypes.byref(persist))
        method(persist, 5, ctypes.c_wchar_p, wintypes.DWORD)(lnk, 0)                    # Load
        buf = ctypes.create_unicode_buffer(1024)
        method(link, 3, ctypes.c_wchar_p, ctypes.c_int, ctypes.c_void_p, wintypes.DWORD)(buf, 1024, None, 0)
        return buf.value
    finally:
        if persist:
            method(persist, 2)()
        method(link, 2)()


###################################################################################################
# Windows' Installed apps list


def register(places, version):
    import winreg
    exe = places.exe
    size = 0
    try:
        size = os.path.getsize(exe) // 1024
    except OSError:
        pass
    with winreg.CreateKey(winreg.HKEY_CURRENT_USER, places.uninstall_key) as k:
        for name, value in (("DisplayName", APP_NAME), ("DisplayVersion", version), ("Publisher", PUBLISHER),
                            ("DisplayIcon", f'"{exe}",0'), ("InstallLocation", places.program_dir),
                            ("UninstallString", f'"{exe}" {UNINSTALL}'),
                            ("URLInfoAbout", "https://github.com/zacslip/yeahnahmate")):
            winreg.SetValueEx(k, name, 0, winreg.REG_SZ, value)
        for name, value in (("NoModify", 1), ("NoRepair", 1), ("EstimatedSize", size)):
            winreg.SetValueEx(k, name, 0, winreg.REG_DWORD, value)


def installed_version(places):
    """The version Windows' Installed apps list has for us, or None if we're not installed."""
    if not WINDOWS:
        return None
    import winreg
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, places.uninstall_key) as k:
            v = winreg.QueryValueEx(k, "DisplayVersion")[0]
    except OSError:
        return None
    return v if isinstance(v, str) and os.path.isfile(places.exe) else None


def unregister(places):
    import winreg
    try:
        winreg.DeleteKey(winreg.HKEY_CURRENT_USER, places.uninstall_key)
        return True
    except OSError:
        return False


###################################################################################################
# Install


def install(places, version, source=None, desktop=True):
    """Copy this exe into place, make the shortcuts and the Installed apps entry. Returns the new exe.
    Raises OSError / ValueError with a plain message."""
    source = source or sys.executable
    if same_file(source, places.exe):
        raise ValueError("This copy is the installed one already.")
    os.makedirs(places.program_dir, exist_ok=True)
    new, old = places.exe + ".new", places.exe + ".old"
    shutil.copyfile(source, new)
    if sha256(new) != sha256(source):
        os.remove(new)
        raise OSError("The copy came out different from the download. Try again; if it keeps happening, "
                      "download Raid Link again.")
    try:
        os.replace(new, places.exe)
    except PermissionError:                     # the old one is running: move it aside, it goes next start
        if os.path.exists(old):
            os.remove(old)
        os.replace(places.exe, old)
        os.replace(new, places.exe)
    made = [places.start_menu] + ([places.desktop] if desktop else [])
    for folder in made:
        if folder:
            make_shortcut(os.path.join(folder, APP_NAME + ".lnk"), places.exe,
                          "Brings your guild's Raid-Helper raids into Yeah Nah Mate")
    if not desktop and places.desktop:
        _remove_file(os.path.join(places.desktop, APP_NAME + ".lnk"))
    register(places, version)
    return places.exe


def tidy_old(places):
    """Delete the .old exe a previous install moved aside (it can go once it's no longer running)."""
    for p in (places.exe + ".old", places.exe + ".new"):
        _remove_file(p)


def _remove_file(path):
    try:
        os.remove(path)
        return True
    except FileNotFoundError:
        return False
    except OSError:
        return False


###################################################################################################
# Remove


def remove(places, keys=None, startup=None, link_folder=None):
    """Take away everything the app made, except its own program folder (that goes after it closes:
    remove_program_later). link_folder = the YeahNahMateLink addon folder, only if the user ticked it.
    Returns what couldn't be removed (plain words); empty if all went."""
    left = []
    if keys is not None:
        try:
            keys.clear()
        except OSError:
            left.append("the API key in Windows Credential Manager (YNMRaidLink:raid-helper-api-key)")
    if startup is not None:
        try:
            startup.set(False)
        except OSError:
            left.append("the Start with Windows entry")
    for lnk in places.shortcuts():
        _remove_file(lnk)
        if os.path.exists(lnk):
            left.append(lnk)
    if WINDOWS:
        unregister(places)
    # Settings and logs: our own file names only; the folder goes if nothing else is in it.
    data = places.data_dir
    logs = os.path.join(data, "logs")
    try:
        import applog
        applog.close()                          # the log file is open: close it to delete it
    except ImportError:
        pass
    for folder, match in ((logs, _LOG_FILE.fullmatch),
                          (data, lambda n: n in ("settings.json", "settings.json.tmp"))):
        try:
            names = os.listdir(folder)
        except OSError:
            continue
        for n in names:
            if match(n) and not _remove_file(os.path.join(folder, n)):
                left.append(os.path.join(folder, n))
    try:
        import appupdate
        appupdate.tidy(places)                  # a downloaded update, if one is waiting
    except ImportError:
        pass
    for folder in (logs, data):
        try:
            os.rmdir(folder)
        except OSError:
            pass
    if link_folder:
        left += remove_link_folder(link_folder)
    return left


def remove_link_folder(folder):
    """The YeahNahMateLink addon folder: our three files, then the folder if it's empty."""
    import raidlink
    if os.path.basename(os.path.normpath(folder)) != raidlink.FOLDER:
        return [folder]
    left = []
    for n in (f"{raidlink.FOLDER}.toc", "Data.lua", "raids.json", "Data.lua.tmp", "raids.json.tmp"):
        p = os.path.join(folder, n)
        if os.path.exists(p) and not _remove_file(p):
            left.append(p)
    try:
        os.rmdir(folder)
    except FileNotFoundError:
        pass
    except OSError:
        left.append(folder)
    return left


def can_remove_program_later(places):
    """Can the program be deleted for the user once it closes? Only the built app in its installed place,
    and only a folder cmd can name safely."""
    return (WINDOWS and frozen() and is_installed_copy(places)
            and not any(c in places.program_dir for c in '%!^"'))    # cmd would read these as its own


def removal_script(exe, folder, tries=600):
    """The hidden Command Prompt's job: about once a second, try to delete our exe until it's gone (it
    can't be deleted while the app, or anything else, still has it open), giving up after `tries`; then the
    left-over .old and the folder if it's empty. It stops trying the moment the exe is gone, so a new
    install made straight after is never touched."""
    return (f'set g=0& for /l %i in (1,1,{tries}) do @if !g!==0 (if exist "{exe}" '
            f'(ping -n 2 127.0.0.1 >nul & del /f /q "{exe}" >nul 2>&1) else (set g=1))'
            f' & del /f /q "{exe}.old" >nul 2>&1 & rmdir "{folder}" >nul 2>&1')


def remove_program_later(places):
    """The program can't delete itself while it runs: a hidden Command Prompt deletes it once the app has
    closed (removal_script). Call it last, just before the app quits. True if it was started."""
    if not can_remove_program_later(places):
        return False
    folder, exe = places.program_dir, places.exe
    script = removal_script(exe, folder)
    subprocess.Popen(f'cmd.exe /d /v:on /s /c "{script}"', cwd=os.environ.get("TEMP") or os.path.dirname(folder),
                     creationflags=0x08000000 | 0x00000008,   # CREATE_NO_WINDOW | DETACHED_PROCESS
                     close_fds=True)
    return True
