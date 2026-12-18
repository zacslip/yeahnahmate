"""YNM Raid Link's Windows parts, through Windows' own functions (ctypes, winreg), no outside library:

- Start with Windows: one value under HKEY_CURRENT_USER\\...\\Run (this user only, no admin needed).
- One copy at a time: a named mutex; a second copy signals a named event so the first comes to the front.
- The system tray icon: Shell_NotifyIconW on a hidden message window with its own thread.

Everything does nothing (and says so) off Windows, so the tests run anywhere.
"""
import itertools
import ntpath
import os
import queue
import re
import sys
import threading

WINDOWS = sys.platform == "win32"
RUN_KEY = r"Software\Microsoft\Windows\CurrentVersion\Run"
RUN_NAME = "YNM Raid Link"
BACKGROUND = "--background"         # how Windows starts us at sign-in: quietly


###################################################################################################
# Start with Windows


def start_command(executable=None, script=None, frozen=None):
    """The command Windows runs at sign-in. The built app (frozen): itself. From source: pythonw (no black
    console window) with this app's script. Every part quoted, so spaces in paths are safe."""
    frozen = getattr(sys, "frozen", False) if frozen is None else frozen
    exe = executable or sys.executable
    if frozen:
        return f'"{exe}" {BACKGROUND}'
    folder, name = ntpath.split(exe)          # a Windows command: Windows path rules, wherever this runs
    if name.lower() == "python.exe":
        exe = ntpath.join(folder, "pythonw.exe")
    script = script or os.path.join(os.path.dirname(os.path.abspath(__file__)), "raidlink.py")
    return f'"{exe}" "{script}" {BACKGROUND}'


class Startup:
    """Reads and writes our one Run value. key_path can point elsewhere for tests."""

    def __init__(self, key_path=RUN_KEY, name=RUN_NAME):
        self.key_path, self.name = key_path, name

    def get(self):
        """The command saved, or None."""
        if not WINDOWS:
            return None
        import winreg
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, self.key_path) as k:
                value, kind = winreg.QueryValueEx(k, self.name)
            return value if kind in (winreg.REG_SZ, winreg.REG_EXPAND_SZ) else None
        except OSError:
            return None

    def is_on(self):
        return self.get() is not None

    def set(self, on, command=None):
        if not WINDOWS:
            raise OSError("Starting with Windows only works on Windows.")
        import winreg
        with winreg.CreateKeyEx(winreg.HKEY_CURRENT_USER, self.key_path, 0, winreg.KEY_SET_VALUE) as k:
            if on:
                winreg.SetValueEx(k, self.name, 0, winreg.REG_SZ, command or start_command())
            else:
                try:
                    winreg.DeleteValue(k, self.name)
                except FileNotFoundError:
                    pass

    def fix_path(self, command=None, owner=False):
        """If it's on but points at another place, point it here: always for the owner (the installed app),
        else only when what it points at is gone (the app moved). So a copy run from Downloads, or a
        developer's copy, never takes it over from the installed one. True if changed."""
        want = command or start_command()
        have = self.get()
        if have is None or have == want:
            return False
        if not owner and all(os.path.isfile(p) for p in command_files(have)):
            return False
        self.set(True, want)
        return True


def command_files(command):
    """The files a Run command starts: its quoted paths (start_command quotes every one). None quoted: the
    whole command up to the first space."""
    quoted = re.findall(r'"([^"]+)"', command)
    return quoted or [command.split(" ", 1)[0]]


###################################################################################################
# One copy at a time


class SingleInstance:
    """first is True for the first copy. A later copy calls signal() so the first one shows itself;
    the first copy checks wanted() now and then. Names are per Windows sign-in (Local\\)."""

    ERROR_ALREADY_EXISTS = 183

    def __init__(self, name="YNMRaidLink"):
        self.first = True
        self._mutex = self._event = None
        if not WINDOWS:
            return
        import ctypes
        from ctypes import wintypes
        k32 = ctypes.WinDLL("kernel32", use_last_error=True)
        k32.CreateMutexW.argtypes = [ctypes.c_void_p, wintypes.BOOL, wintypes.LPCWSTR]
        k32.CreateMutexW.restype = wintypes.HANDLE
        k32.CreateEventW.argtypes = [ctypes.c_void_p, wintypes.BOOL, wintypes.BOOL, wintypes.LPCWSTR]
        k32.CreateEventW.restype = wintypes.HANDLE
        k32.SetEvent.argtypes = [wintypes.HANDLE]
        k32.WaitForSingleObject.argtypes = [wintypes.HANDLE, wintypes.DWORD]
        k32.CloseHandle.argtypes = [wintypes.HANDLE]
        self._k32 = k32
        self._mutex = k32.CreateMutexW(None, False, f"Local\\{name}.Running")
        self.first = ctypes.get_last_error() != self.ERROR_ALREADY_EXISTS
        # Auto-reset event: one wanted() sees each signal once.
        self._event = k32.CreateEventW(None, False, False, f"Local\\{name}.Show")

    def signal(self):
        if self._event:
            try:            # the user just started this copy: let the first one come to the front for them
                import ctypes
                ctypes.windll.user32.AllowSetForegroundWindow(-1)      # ASFW_ANY
            except (AttributeError, OSError):
                pass
            self._k32.SetEvent(self._event)

    def wanted(self):
        return bool(self._event) and self._k32.WaitForSingleObject(self._event, 0) == 0     # WAIT_OBJECT_0

    def close(self):
        for h in (self._event, self._mutex):
            if h:
                self._k32.CloseHandle(h)
        self._event = self._mutex = None


###################################################################################################
# The system tray icon


class Tray:
    """An icon in the notification area. Clicks come back as words in `events` (a thread-safe queue),
    for the window to act on in its own thread: "open", "read", "quit". Menu: Open, Read now, Quit."""

    WM_USER = 0x0400
    CALLBACK = WM_USER + 20
    NIM_ADD, NIM_MODIFY, NIM_DELETE = 0, 1, 2
    NIF_MESSAGE, NIF_ICON, NIF_TIP, NIF_INFO = 1, 2, 4, 0x10
    WM_LBUTTONUP, WM_RBUTTONUP, WM_LBUTTONDBLCLK = 0x0202, 0x0205, 0x0203
    WM_COMMAND, WM_CLOSE, WM_DESTROY = 0x0111, 0x0010, 0x0002
    MENU = ((1, "Open Raid Link", "open"), (2, "Read now", "read"), (None, None, None), (3, "Quit", "quit"))

    _count = itertools.count(1)         # each icon gets its own window class: off then on again works

    def __init__(self, icon_path, tip="YNM Raid Link"):
        self.events = queue.Queue()
        self.icon_path, self.tip = icon_path, tip
        self.ok = False
        self._ready = threading.Event()
        self._lock = threading.Lock()       # the icon's data is shared by the tray and window threads
        if not WINDOWS:
            return
        self._thread = threading.Thread(target=self._run, daemon=True, name="raidlink-tray")
        self._thread.start()
        self._ready.wait(5)

    # Everything Windows below runs on the tray's own thread (its window, its messages).
    def _run(self):
        import ctypes
        from ctypes import wintypes
        c = ctypes
        u32 = c.WinDLL("user32", use_last_error=True)
        s32 = c.WinDLL("shell32", use_last_error=True)
        k32 = c.WinDLL("kernel32", use_last_error=True)
        LRESULT = c.c_ssize_t
        WNDPROC = c.WINFUNCTYPE(LRESULT, wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM)

        class WNDCLASSW(c.Structure):
            _fields_ = [("style", wintypes.UINT), ("lpfnWndProc", WNDPROC), ("cbClsExtra", c.c_int),
                        ("cbWndExtra", c.c_int), ("hInstance", wintypes.HINSTANCE), ("hIcon", wintypes.HICON),
                        ("hCursor", wintypes.HANDLE), ("hbrBackground", wintypes.HBRUSH),
                        ("lpszMenuName", wintypes.LPCWSTR), ("lpszClassName", wintypes.LPCWSTR)]

        class GUID(c.Structure):
            _fields_ = [("a", wintypes.DWORD), ("b", wintypes.WORD), ("c", wintypes.WORD), ("d", c.c_ubyte * 8)]

        class NOTIFYICONDATAW(c.Structure):
            _fields_ = [("cbSize", wintypes.DWORD), ("hWnd", wintypes.HWND), ("uID", wintypes.UINT),
                        ("uFlags", wintypes.UINT), ("uCallbackMessage", wintypes.UINT), ("hIcon", wintypes.HICON),
                        ("szTip", wintypes.WCHAR * 128), ("dwState", wintypes.DWORD),
                        ("dwStateMask", wintypes.DWORD), ("szInfo", wintypes.WCHAR * 256),
                        ("uVersion", wintypes.UINT), ("szInfoTitle", wintypes.WCHAR * 64),
                        ("dwInfoFlags", wintypes.DWORD), ("guidItem", GUID), ("hBalloonIcon", wintypes.HICON)]

        class POINT(c.Structure):
            _fields_ = [("x", wintypes.LONG), ("y", wintypes.LONG)]

        class MSG(c.Structure):
            _fields_ = [("hwnd", wintypes.HWND), ("message", wintypes.UINT), ("wParam", wintypes.WPARAM),
                        ("lParam", wintypes.LPARAM), ("time", wintypes.DWORD), ("pt", POINT)]

        u32.DefWindowProcW.argtypes = [wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM]
        u32.DefWindowProcW.restype = LRESULT
        u32.RegisterClassW.argtypes = [c.POINTER(WNDCLASSW)]
        u32.RegisterClassW.restype = wintypes.ATOM
        u32.UnregisterClassW.argtypes = [wintypes.LPCWSTR, wintypes.HINSTANCE]
        u32.CreateWindowExW.argtypes = [wintypes.DWORD, wintypes.LPCWSTR, wintypes.LPCWSTR, wintypes.DWORD,
                                        c.c_int, c.c_int, c.c_int, c.c_int, wintypes.HWND, wintypes.HMENU,
                                        wintypes.HINSTANCE, c.c_void_p]
        u32.CreateWindowExW.restype = wintypes.HWND
        u32.LoadImageW.argtypes = [wintypes.HINSTANCE, wintypes.LPCWSTR, wintypes.UINT, c.c_int, c.c_int,
                                   wintypes.UINT]
        u32.LoadImageW.restype = wintypes.HANDLE
        u32.GetSystemMetrics.argtypes = [c.c_int]
        u32.CreatePopupMenu.restype = wintypes.HMENU
        u32.AppendMenuW.argtypes = [wintypes.HMENU, wintypes.UINT, c.c_size_t, wintypes.LPCWSTR]
        u32.TrackPopupMenu.argtypes = [wintypes.HMENU, wintypes.UINT, c.c_int, c.c_int, c.c_int, wintypes.HWND,
                                       c.c_void_p]
        u32.TrackPopupMenu.restype = wintypes.BOOL
        u32.DestroyMenu.argtypes = [wintypes.HMENU]
        u32.GetCursorPos.argtypes = [c.POINTER(POINT)]
        u32.SetForegroundWindow.argtypes = [wintypes.HWND]
        u32.PostMessageW.argtypes = [wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM]
        u32.GetMessageW.argtypes = [c.POINTER(MSG), wintypes.HWND, wintypes.UINT, wintypes.UINT]
        u32.GetMessageW.restype = wintypes.BOOL
        u32.TranslateMessage.argtypes = [c.POINTER(MSG)]
        u32.DispatchMessageW.argtypes = [c.POINTER(MSG)]
        u32.DispatchMessageW.restype = LRESULT
        u32.DestroyWindow.argtypes = [wintypes.HWND]
        u32.DestroyIcon.argtypes = [wintypes.HICON]
        u32.PostQuitMessage.argtypes = [c.c_int]
        u32.RegisterWindowMessageW.argtypes = [wintypes.LPCWSTR]
        u32.RegisterWindowMessageW.restype = wintypes.UINT
        s32.Shell_NotifyIconW.argtypes = [wintypes.DWORD, c.POINTER(NOTIFYICONDATAW)]
        s32.Shell_NotifyIconW.restype = wintypes.BOOL
        k32.GetModuleHandleW.argtypes = [wintypes.LPCWSTR]
        k32.GetModuleHandleW.restype = wintypes.HMODULE

        taskbar_created = u32.RegisterWindowMessageW("TaskbarCreated")    # Explorer restarted: add again
        actions = {i: a for i, _, a in self.MENU if i}

        def menu(hwnd):
            m = u32.CreatePopupMenu()
            for i, text, _ in self.MENU:
                u32.AppendMenuW(m, 0x800 if i is None else 0, i or 0, text)        # MF_SEPARATOR / MF_STRING
            pt = POINT()
            u32.GetCursorPos(c.byref(pt))
            u32.SetForegroundWindow(hwnd)            # so the menu closes when you click elsewhere
            u32.TrackPopupMenu(m, 0x0022, pt.x, pt.y, 0, hwnd, None)   # TPM_RIGHTBUTTON | TPM_BOTTOMALIGN
            u32.PostMessageW(hwnd, 0, 0, 0)
            u32.DestroyMenu(m)

        def proc(hwnd, msg, wp, lp):
            try:
                if msg == self.CALLBACK:
                    if lp in (self.WM_LBUTTONUP, self.WM_LBUTTONDBLCLK):
                        self.events.put("open")
                    elif lp == self.WM_RBUTTONUP:
                        menu(hwnd)
                    return 0
                if msg == self.WM_COMMAND and (wp & 0xFFFF) in actions:
                    self.events.put(actions[wp & 0xFFFF])
                    return 0
                if msg == taskbar_created and taskbar_created:
                    with self._lock:
                        s32.Shell_NotifyIconW(self.NIM_ADD, c.byref(self._nid))
                    return 0
                if msg == self.WM_CLOSE:
                    s32.Shell_NotifyIconW(self.NIM_DELETE, c.byref(self._nid))
                    u32.DestroyWindow(hwnd)
                    return 0
                if msg == self.WM_DESTROY:
                    u32.PostQuitMessage(0)
                    return 0
            except Exception:           # a Python error must never cross back into Windows
                pass
            return u32.DefWindowProcW(hwnd, msg, wp, lp)

        self._proc = WNDPROC(proc)      # kept alive: Windows calls it for as long as the window lives
        hinst = k32.GetModuleHandleW(None)
        wc = WNDCLASSW()
        wc.lpfnWndProc = self._proc
        wc.hInstance = hinst
        wc.lpszClassName = f"YNMRaidLinkTray{os.getpid()}.{next(self._count)}"
        if not u32.RegisterClassW(c.byref(wc)):
            self._ready.set()
            return
        try:
            self._loop(c, wintypes, u32, s32, hinst, wc.lpszClassName, NOTIFYICONDATAW, MSG)
        finally:
            u32.UnregisterClassW(wc.lpszClassName, hinst)

    def _loop(self, c, wintypes, u32, s32, hinst, cls, NOTIFYICONDATAW, MSG):
        hwnd = u32.CreateWindowExW(0, cls, "YNM Raid Link tray", 0, 0, 0, 0, 0,
                                   wintypes.HWND(-3), None, hinst, None)     # HWND_MESSAGE: never shown
        if not hwnd:
            self._ready.set()
            return
        size = u32.GetSystemMetrics(49)                                       # SM_CXSMICON
        hicon = u32.LoadImageW(None, self.icon_path, 1, size, size, 0x10)     # IMAGE_ICON, LR_LOADFROMFILE
        nid = NOTIFYICONDATAW()
        nid.cbSize = c.sizeof(NOTIFYICONDATAW)
        nid.hWnd, nid.uID = hwnd, 1
        nid.uFlags = self.NIF_MESSAGE | self.NIF_ICON | self.NIF_TIP
        nid.uCallbackMessage = self.CALLBACK
        nid.hIcon = hicon
        nid.szTip = self.tip[:127]
        self._nid, self._hwnd, self._s32, self._u32, self._c = nid, hwnd, s32, u32, c
        self.ok = bool(s32.Shell_NotifyIconW(self.NIM_ADD, c.byref(nid)))
        if not self.ok:
            u32.DestroyWindow(hwnd)     # no icon: end this thread too (its window posts the quit)
        self._ready.set()
        m = MSG()
        while u32.GetMessageW(c.byref(m), None, 0, 0) > 0:
            u32.TranslateMessage(c.byref(m))
            u32.DispatchMessageW(c.byref(m))
        if hicon:
            u32.DestroyIcon(hicon)
        self.ok = False

    def set_tip(self, text):
        """The words shown when the mouse rests on the icon (Windows keeps 127 letters)."""
        if self.ok:
            with self._lock:
                self._nid.uFlags = self.NIF_MESSAGE | self.NIF_ICON | self.NIF_TIP
                self._nid.szTip = text[:127]
                self._s32.Shell_NotifyIconW(self.NIM_MODIFY, self._c.byref(self._nid))

    def notify(self, title, text):
        """A short Windows notification from the tray icon. Only as the answer to something the user just did:
        the app never interrupts by itself. Silent, and Windows holds it back during a game (quiet time)."""
        if self.ok:
            with self._lock:
                self._nid.uFlags = self.NIF_MESSAGE | self.NIF_ICON | self.NIF_TIP | self.NIF_INFO
                self._nid.szInfoTitle = title[:63]
                self._nid.szInfo = text[:255]
                self._nid.dwInfoFlags = 0x10 | 0x80         # NIIF_NOSOUND | NIIF_RESPECT_QUIET_TIME
                self._s32.Shell_NotifyIconW(self.NIM_MODIFY, self._c.byref(self._nid))
                self._nid.szInfo = ""

    def close(self, wait=2):
        """Take the icon away and end the tray's thread. Waits (a moment at most) for the icon to be gone, so
        quitting never leaves a dead icon by the clock."""
        if self.ok:
            self.ok = False
            self._u32.PostMessageW(self._hwnd, self.WM_CLOSE, 0, 0)
            if threading.current_thread() is not self._thread:
                self._thread.join(wait)
