"""YNM Raid Link's look: dark and plain, built on Tk's own ttk (no outside UI library).

The rules it follows (researched 14 Dec 2026):
- Dark greys, never pure black, with lighter greys for things that sit on top (cards, inputs).
- Text never pure white; every text colour has at least 4.5:1 contrast on every background it sits on
  (WCAG AA), and borders of things you click or type in at least 3:1. test_raidlink.py checks this.
- One accent colour: the addon's gold (YeahNahMate ns.GOLD, #E6C35C), for the main button, focus and
  the selected page. Green / amber / red only for the status dot and messages.
- Windows' own font, Segoe UI Variable (Windows 11) or Segoe UI (Windows 10). Body text 14 px, nothing
  under 12 px, semibold (not bold) for emphasis. Spacing on a 4 px grid.
- A dark Windows title bar, sharp text on high-DPI screens, the crest on the window and the taskbar.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, "assets")

# Colours. Backgrounds from darkest (sidebar) to lightest (hover).
C = {
    "sidebar": "#161616",
    "window": "#1C1C1C",
    "input": "#202020",
    "card": "#262626",
    "hover": "#2E2E2E",
    "line": "#333333",          # thin dividers (decoration only)
    "border": "#808080",        # around inputs and buttons you can use: 3:1 or more
    "text": "#F0F0F0",
    "text2": "#BDBDBD",         # secondary text
    "text3": "#9A9A9A",         # hints, captions
    "disabled": "#6E6E6E",      # text on a button you can't use (no contrast rule for disabled things)
    "gold": "#E6C35C",
    "gold_hover": "#F0D27A",
    "gold_down": "#CDAA45",
    "on_gold": "#1A1A1A",       # text on a gold button
    "ok": "#6CCB7E",
    "warn": "#E8A23B",
    "bad": "#F06A61",
}
# Text colour -> the backgrounds it's used on (checked for 4.5:1 by the tests).
TEXT_ON = {
    "text": ("sidebar", "window", "input", "card", "hover"),
    "text2": ("sidebar", "window", "input", "card", "hover"),
    "text3": ("sidebar", "window", "input", "card", "hover"),
    "gold": ("sidebar", "window", "card", "hover"),
    "ok": ("window", "card"),
    "warn": ("window", "card", "hover"),
    "bad": ("window", "card", "input"),
}
SPACE = 4                       # the grid: every gap is a multiple of this


def luminance(hex_colour):
    h = hex_colour.lstrip("#")
    out = []
    for i in (0, 2, 4):
        x = int(h[i:i + 2], 16) / 255
        out.append(x / 12.92 if x <= 0.03928 else ((x + 0.055) / 1.055) ** 2.4)
    return 0.2126 * out[0] + 0.7152 * out[1] + 0.0722 * out[2]


def contrast(a, b):
    la, lb = luminance(a), luminance(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


def display_text(s):
    """Text Tk can draw: Tk 8.6 can't show letters outside the Basic Multilingual Plane (most emoji),
    so those are dropped rather than risk an error or a broken box."""
    return "".join(ch for ch in str(s or "") if ord(ch) <= 0xFFFF)


###################################################################################################
# Windows touches (each one quietly does nothing elsewhere or on older Windows)


def windows_setup():
    """Call before the first Tk window: sharp on high-DPI screens, and our own taskbar icon."""
    if sys.platform != "win32":
        return
    import ctypes
    try:
        ctypes.windll.shcore.SetProcessDpiAwareness(1)          # system DPI aware: Tk scales itself
    except (AttributeError, OSError):
        try:
            ctypes.windll.user32.SetProcessDPIAware()
        except (AttributeError, OSError):
            pass
    try:
        # Without this Windows groups the window under Python's icon on the taskbar.
        ctypes.windll.shell32.SetCurrentProcessExplicitAppUserModelID("YeahNahMate.RaidLink")
    except (AttributeError, OSError):
        pass


def dark_title_bar(root):
    """Windows 11 (and Windows 10 20H1 on): dark title bar, coloured like the window."""
    if sys.platform != "win32":
        return
    import ctypes
    from ctypes import wintypes
    try:
        root.update_idletasks()
        hwnd = ctypes.windll.user32.GetParent(root.winfo_id())
        set_attr = ctypes.windll.dwmapi.DwmSetWindowAttribute
        set_attr.argtypes = [wintypes.HWND, wintypes.DWORD, ctypes.c_void_p, wintypes.DWORD]
        on = ctypes.c_int(1)
        if set_attr(hwnd, 20, ctypes.byref(on), ctypes.sizeof(on)) != 0:       # DWMWA_USE_IMMERSIVE_DARK_MODE
            set_attr(hwnd, 19, ctypes.byref(on), ctypes.sizeof(on))            # Windows 10 before 20H1
        h = C["window"].lstrip("#")
        colour = ctypes.c_int(int(h[4:6] + h[2:4] + h[0:2], 16))               # COLORREF is 0x00BBGGRR
        set_attr(hwnd, 35, ctypes.byref(colour), ctypes.sizeof(colour))        # DWMWA_CAPTION_COLOR (Win 11)
    except (AttributeError, OSError):
        pass


def icon(root):
    """The crest on the window and taskbar. Keeps the images alive on root."""
    import tkinter as tk
    try:
        if sys.platform == "win32":
            root.iconbitmap(default=os.path.join(ASSETS, "crest.ico"))
        root._icons = [tk.PhotoImage(file=os.path.join(ASSETS, f"crest{n}.png")) for n in (16, 32, 48, 64)]
        root.iconphoto(True, *reversed(root._icons))
    except tk.TclError:
        pass


###################################################################################################
# Fonts and styles


def fonts(root):
    """Named fonts: body, small, semi (body semibold), title, subtitle, card (card title)."""
    import tkinter.font as tkfont
    have = set(tkfont.families(root))
    text = "Segoe UI Variable Text" if "Segoe UI Variable Text" in have else "Segoe UI"
    semi = "Segoe UI Semibold" if "Segoe UI Semibold" in have else text
    sizes = {  # pixels (negative = pixels in Tk), from the Windows 11 type ramp
        "body": (text, -14, "normal"), "small": (text, -12, "normal"), "semi": (semi, -14, "normal"),
        "card": (semi, -16, "normal"), "subtitle": (semi, -20, "normal"), "title": (semi, -28, "normal"),
    }
    out = {}
    for name, (family, size, weight) in sizes.items():
        try:
            f = tkfont.nametofont(f"ynm_{name}", root=root)
            f.configure(family=family, size=size, weight=weight)
        except Exception:
            f = tkfont.Font(root=root, name=f"ynm_{name}", family=family, size=size, weight=weight)
        out[name] = f
    return out


def setup(root):
    """Dark styles for every ttk widget the app uses. Returns the fonts."""
    from tkinter import ttk
    f = fonts(root)
    s = ttk.Style(root)
    s.theme_use("clam")             # the one built-in theme that lets every colour be set
    s.configure(".", background=C["window"], foreground=C["text"], font=f["body"], borderwidth=0,
                focuscolor=C["gold"], troughcolor=C["input"], selectbackground=C["gold"],
                selectforeground=C["on_gold"], insertcolor=C["text"])
    for name, bg in (("TFrame", "window"), ("Side.TFrame", "sidebar"), ("Card.TFrame", "card"),
                     ("Hover.TFrame", "hover")):
        s.configure(name, background=C[bg])
    labels = {
        "TLabel": ("window", "text", "body"), "Title.TLabel": ("window", "text", "title"),
        "Subtitle.TLabel": ("window", "text", "subtitle"), "Semi.TLabel": ("window", "text", "semi"),
        "Muted.TLabel": ("window", "text2", "body"), "Hint.TLabel": ("window", "text3", "small"),
        "Good.TLabel": ("window", "ok", "body"), "Warn.TLabel": ("window", "warn", "body"),
        "Bad.TLabel": ("window", "bad", "body"), "Gold.TLabel": ("window", "gold", "semi"),
        "StepNum.TLabel": ("card", "gold", "semi"),
        "Side.TLabel": ("sidebar", "text", "semi"), "SideHint.TLabel": ("sidebar", "text3", "small"),
        "CardTitle.TLabel": ("card", "text", "card"), "Card.TLabel": ("card", "text2", "body"),
        "CardHint.TLabel": ("card", "text3", "small"), "CardGood.TLabel": ("card", "ok", "small"),
        "CardPastTitle.TLabel": ("card", "text2", "card"), "CardBad.TLabel": ("card", "bad", "body"),
        "CardWarn.TLabel": ("card", "warn", "small"), "CardArt.TLabel": ("card", "text", "body"),
    }
    for name, (bg, fg, font) in labels.items():
        s.configure(name, background=C[bg], foreground=C[fg], font=f[font])
    for name, bg in (("CardTitle.TLabel", "hover"), ("Card.TLabel", "hover"), ("CardHint.TLabel", "hover"),
                     ("CardGood.TLabel", "hover"), ("CardPastTitle.TLabel", "hover"), ("CardWarn.TLabel", "hover"),
                     ("CardArt.TLabel", "hover")):
        s.configure("Hover" + name, background=C[bg], foreground=s.lookup(name, "foreground"),
                    font=s.lookup(name, "font"))

    # Buttons: gold for the main action on a page, grey for the rest, plain text in the sidebar.
    pad = (SPACE * 4, SPACE * 2)
    s.configure("TButton", background=C["hover"], foreground=C["text"], bordercolor=C["border"],
                lightcolor=C["hover"], darkcolor=C["hover"], padding=pad, relief="flat", font=f["body"])
    s.map("TButton", background=[("disabled", C["card"]), ("pressed", C["card"]), ("active", "#383838")],
          foreground=[("disabled", C["disabled"])],
          bordercolor=[("focus", C["gold"]), ("disabled", C["line"])],
          lightcolor=[("active", "#383838")], darkcolor=[("active", "#383838")])
    s.configure("Accent.TButton", background=C["gold"], foreground=C["on_gold"], bordercolor=C["gold"],
                lightcolor=C["gold"], darkcolor=C["gold"], padding=pad, font=f["semi"])
    s.map("Accent.TButton", background=[("disabled", C["card"]), ("pressed", C["gold_down"]),
                                        ("active", C["gold_hover"])],
          foreground=[("disabled", C["disabled"])],
          bordercolor=[("focus", C["text"]), ("disabled", C["line"])],
          lightcolor=[("active", C["gold_hover"])], darkcolor=[("active", C["gold_hover"])])
    s.configure("Small.TButton", padding=(SPACE * 3, SPACE), font=f["small"])
    s.configure("Nav.TButton", background=C["sidebar"], foreground=C["text2"], bordercolor=C["sidebar"],
                lightcolor=C["sidebar"], darkcolor=C["sidebar"], anchor="w",
                padding=(SPACE * 4, SPACE * 2 + 2), font=f["semi"])
    s.map("Nav.TButton", background=[("active", C["hover"])], foreground=[("active", C["text"])],
          bordercolor=[("focus", C["gold"])], lightcolor=[("active", C["hover"])],
          darkcolor=[("active", C["hover"])])
    s.configure("NavOn.TButton", background=C["card"], foreground=C["gold"], bordercolor=C["card"],
                lightcolor=C["card"], darkcolor=C["card"], anchor="w",
                padding=(SPACE * 4, SPACE * 2 + 2), font=f["semi"])
    s.map("NavOn.TButton", bordercolor=[("focus", C["gold"])])

    # The moving bar while the app reads Raid-Helper: gold on a dark track, thin.
    s.configure("Gold.Horizontal.TProgressbar", troughcolor=C["card"], background=C["gold"], bordercolor=C["card"],
                lightcolor=C["gold"], darkcolor=C["gold"], thickness=6)

    # Text boxes.
    s.configure("TEntry", fieldbackground=C["input"], foreground=C["text"], bordercolor=C["border"],
                lightcolor=C["input"], darkcolor=C["input"], insertcolor=C["text"], padding=(SPACE * 2, SPACE * 2))
    s.map("TEntry", bordercolor=[("focus", C["gold"])], lightcolor=[("focus", C["input"])],
          foreground=[("disabled", C["disabled"])])
    s.configure("Hint.TEntry", foreground=C["text3"])

    # Tick boxes: our own images with a real tick (Tk's clam draws an X, which reads as "no"), gold when
    # ticked. Made by make_icons.py.
    import tkinter as tk
    try:
        img = {n: tk.PhotoImage(master=root, file=os.path.join(ASSETS, f"{n}.png"))
               for n in ("check_off", "check_off_hover", "check_on", "check_on_hover")}
        root._check_images = img            # Tk forgets images nothing in Python holds
        s.element_create("Ynm.Checkbutton.indicator", "image", img["check_off"],
                         ("selected", "active", img["check_on_hover"]), ("selected", img["check_on"]),
                         ("active", img["check_off_hover"]), sticky="")
        s.layout("TCheckbutton", [("Checkbutton.padding", {"sticky": "nswe", "children": [
            ("Ynm.Checkbutton.indicator", {"side": "left", "sticky": ""}),
            ("Checkbutton.focus", {"side": "left", "sticky": "w", "children": [
                ("Checkbutton.label", {"sticky": "nswe"})]})]})])
        rimg = {n: tk.PhotoImage(master=root, file=os.path.join(ASSETS, f"{n}.png"))
                for n in ("radio_off", "radio_off_hover", "radio_on", "radio_on_hover")}
        root._radio_images = rimg
        s.element_create("Ynm.Radiobutton.indicator", "image", rimg["radio_off"],
                         ("selected", "active", rimg["radio_on_hover"]), ("selected", rimg["radio_on"]),
                         ("active", rimg["radio_off_hover"]), sticky="")
        s.layout("TRadiobutton", [("Radiobutton.padding", {"sticky": "nswe", "children": [
            ("Ynm.Radiobutton.indicator", {"side": "left", "sticky": ""}),
            ("Radiobutton.focus", {"side": "left", "sticky": "w", "children": [
                ("Radiobutton.label", {"sticky": "nswe"})]})]})])
    except tk.TclError:
        pass                                # images missing: Tk's own boxes still work
    s.configure("TRadiobutton", background=C["window"], foreground=C["text"], font=f["body"], padding=(0, SPACE))
    s.map("TRadiobutton", background=[("active", C["window"])], foreground=[("disabled", C["disabled"])])
    s.configure("TCheckbutton", background=C["window"], foreground=C["text"], font=f["body"], padding=(0, SPACE))
    s.map("TCheckbutton", background=[("active", C["window"])], foreground=[("disabled", C["disabled"])])
    for name, bg in (("CardCheck.TCheckbutton", "card"), ("HoverCardCheck.TCheckbutton", "hover")):
        s.configure(name, background=C[bg], foreground=C["text2"], font=f["small"], padding=(0, 0))
        s.map(name, background=[("active", C[bg])], foreground=[("disabled", C["disabled"]), ("active", C["text"])])

    # Scroll bar: thin and quiet.
    s.configure("Vertical.TScrollbar", background=C["hover"], troughcolor=C["window"], bordercolor=C["window"],
                lightcolor=C["hover"], darkcolor=C["hover"], arrowcolor=C["text3"], gripcount=0, arrowsize=12)
    s.map("Vertical.TScrollbar", background=[("active", "#444444")])

    # Plain Tk parts (menus, list pop-ups) to match.
    root.option_add("*Menu.background", C["card"])
    root.option_add("*Menu.foreground", C["text"])
    root.option_add("*Menu.activeBackground", C["hover"])
    root.option_add("*Menu.activeForeground", C["text"])
    root.configure(background=C["window"])
    return f
