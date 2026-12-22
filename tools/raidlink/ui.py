"""YNM Raid Link's window: Raids, Settings and About pages, dark (theme.py).

Everything that reads Raid-Helper or writes the raids runs on ONE worker thread, one job at a time, so
the window never freezes and two reads can never write Data.lua at once. The window only shows results.
"""
import os
import queue
import sys
import threading
import time
import tkinter as tk
import webbrowser
from tkinter import filedialog, ttk

import appinstall
import appupdate
import raidlink
import settings as settings_mod
import theme
import winsys
import wowfind
from theme import C, SPACE

log = raidlink.log
GITHUB = "https://github.com/zacslip/yeahnahmate"
GUIDE = GITHUB + "/blob/main/tools/raidlink/README.md"          # how to use it, with pictures
GETTING_STARTED = (
    "In Discord, find one of your guild's raid posts made by Raid-Helper.",
    "Click Web View on the post. The raid opens in your web browser.",
    "Copy the address from the top of the browser, paste it in the box above and click Add raid.",
    "Restart WoW once so it finds the raids. After that, typing /reload in WoW picks up any changes.",
)
KEY_STEPS = (
    "Ask someone who runs your Discord server to type /apikey in it. Raid-Helper gives them the key.",
    "They send it to you in a private message.",
    "Paste it in the box below and click Save key. Then delete the message: the key now lives only on this PC.",
)
POLL_MS = 100
NOTICES = os.path.join(theme.HERE, "THIRD-PARTY-NOTICES.txt")      # put in by build.py: the built app only


class Worker:
    """One background thread running jobs in order. Each result comes back through `results`: (name, True,
    what it returned) or (name, False, the error: a ValueError or OSError with a plain message)."""

    def __init__(self):
        self.jobs = queue.Queue()
        self.results = queue.Queue()
        self.busy = 0
        threading.Thread(target=self._run, daemon=True, name="raidlink-worker").start()

    def submit(self, name, fn, *args):
        self.busy += 1
        self.jobs.put((name, fn, args))

    def _run(self):
        while True:
            name, fn, args = self.jobs.get()
            try:
                self.results.put((name, True, fn(*args)))
            except (ValueError, OSError) as e:          # plain messages from raidlink
                self.results.put((name, False, e))
            except Exception:                           # never let the worker die
                log.exception("Job %s failed.", name)
                self.results.put((name, False, RuntimeError(
                    "Something went wrong. It's in the log (About > Open log folder).")))


def when(start):
    if not start:
        return "Time not set"
    t = time.localtime(start)
    return time.strftime("%a %d %b", t) + " · " + raidlink.clock(start)


def split(raids, now=None):
    """(coming, finished): coming soonest first, finished newest first. A raid counts as coming until
    3 hours after its start (raidlink.PAST), like the addon."""
    now = time.time() if now is None else now
    coming = sorted((r for r in raids if r.get("start", 0) + raidlink.PAST >= now), key=lambda r: r.get("start", 0))
    past = sorted((r for r in raids if r.get("start", 0) + raidlink.PAST < now), key=lambda r: -r.get("start", 0))
    return coming, past


BADGES = (("onyxia", "onyxia"), ("ony ", "onyxia"), ("hyjal", "hyjal"), ("barrow", "barrow"))


def badge_kind(r):
    """Which picture a raid card gets, from its title or channel: onyxia / hyjal / barrow, else raid."""
    text = f" {r.get('title') or ''} {r.get('channel') or ''} ".lower()
    for word, kind in BADGES:
        if word in text:
            return kind
    return "raid"


def badge_image(root, kind, past):
    """The badge picture (made by make_icons.py), loaded once per window. None if it's missing."""
    cache = root.__dict__.setdefault("_badges", {})
    name = f"badge_{kind}{'_past' if past else ''}"
    if name not in cache:
        try:
            cache[name] = tk.PhotoImage(master=root, file=os.path.join(theme.ASSETS, f"{name}.png"))
        except tk.TclError:
            cache[name] = None
    return cache[name]


NOT_IN = {"absence", "tentative", "bench"}     # Raid-Helper puts these in the class (or the status)


def kind(s):
    for v in (s.get("c"), s.get("st")):
        if (v or "").lower() in NOT_IN:
            return v.lower()
    return "in"


def summary(r):
    """The card's last line: signed up (the addon's rule: not Tentative, Bench or Absence), maybe, comp."""
    kinds = [kind(s) for s in r.get("signups", [])]
    parts = [f"{kinds.count('in')} signed up"]
    if kinds.count("tentative"):
        parts.append(f"{kinds.count('tentative')} tentative")
    groups = sorted({s["g"] for s in r.get("slots", []) if s.get("g")})
    if groups:
        parts.append(f"comp: groups {groups[0]}–{groups[-1]}" if len(groups) > 1 else f"comp: group {groups[0]}")
    else:
        parts.append("no comp yet")
    return " · ".join(parts)


class App:
    def __init__(self, store, keys, moved=None, autostart=True, getter=None, every=None, settings=None,
                 startup=None, instance=None, background=False, places=None, just_installed=False,
                 updated=False, update_get=None):
        self.store, self.keys = store, keys
        self.settings = settings or settings_mod.Settings()
        if self.settings.learn(store.load()):
            self._save_settings()
        self._apply_filters()
        self.getter = getter or raidlink.get_json
        self.every = every or self.settings.every
        self.retry = raidlink.Retry()
        self.worker = Worker()
        self.timer = None
        self.last = None            # time of the last answered read
        self.next_at = None         # when the next timed read is due
        self.closed = False
        self.startup = startup or winsys.Startup()
        self.instance = instance    # winsys.SingleInstance: a second copy asks this one to show itself
        self.tray = None
        self.told_tray = False      # the "still running in the tray" note: once per run
        self.wow_views = []         # (path label, message label, button) on the Set up and Settings pages
        self.places = places or appinstall.Places()
        self.update_get = update_get or appupdate.fetch
        self.update = None          # a newer Raid Link found on GitHub (appupdate.Update)
        self.update_later = False   # Later was clicked: no bar until the next start
        self.update_manual = False  # the check under way was Check now (say the answer on the status line)
        try:
            owner = appinstall.frozen() and appinstall.is_installed_copy(self.places)
            if self.startup.fix_path(owner=owner):
                log.info("Start with Windows pointed at this copy of the app.")
        except OSError:
            pass

        theme.windows_setup()
        self.root = root = tk.Tk()
        root.withdraw()
        root.title("YNM Raid Link")
        self.f = theme.setup(root)
        theme.icon(root)
        w, h = 940, 640
        root.minsize(780, 520)
        x = max(0, (root.winfo_screenwidth() - w) // 2)
        y = max(0, (root.winfo_screenheight() - h) // 3)
        root.geometry(f"{w}x{h}+{x}+{y}")
        root.protocol("WM_DELETE_WINDOW", self.close)
        root.bind("<Unmap>", self._unmapped, add="+")

        self._build()
        self.show_page("raids" if self.settings.welcomed else "setup")
        self.refresh_cards()
        self.refresh_channels()
        if updated:
            self.set_status(f"Raid Link is updated to {raidlink.VERSION}.", "ok")
        elif just_installed:
            self.set_status("Raid Link is installed. You can delete the file you downloaded.", "ok")
        elif moved:
            self.set_status(moved, "ok")
        elif not self.store.folder:
            self.set_status("Couldn't find WoW Forever. Pick its folder on the Set up or Settings page.", "warn")
        else:
            self.set_status("Ready.", "idle")
        root.after(POLL_MS, self._poll)
        if autostart and self.store.folder:
            root.after(800, self.read_now)
        if autostart:
            root.after(15000, self._update_tick)
        theme.dark_title_bar(root)
        if self.settings.tray:
            self.start_tray()
        if not background:
            root.deiconify()
        elif not (self.tray and self.tray.ok):
            root.iconify()          # started by Windows with no tray: wait on the taskbar, not in the way

    # ------------------------------------------------------------------------------------------
    # Layout

    def _build(self):
        root = self.root
        side = ttk.Frame(root, style="Side.TFrame", width=208)
        side.pack(side="left", fill="y")
        side.pack_propagate(False)
        brand = ttk.Frame(side, style="Side.TFrame")
        brand.pack(fill="x", padx=SPACE * 4, pady=(SPACE * 5, SPACE * 6))
        try:
            self._logo = tk.PhotoImage(file=os.path.join(theme.ASSETS, "crest48.png"))
            ttk.Label(brand, image=self._logo, style="Side.TLabel").pack(side="left")
        except tk.TclError:
            pass
        names = ttk.Frame(brand, style="Side.TFrame")
        names.pack(side="left", padx=(SPACE * 3, 0))
        ttk.Label(names, text="Raid Link", style="Side.TLabel").pack(anchor="w")
        ttk.Label(names, text="Yeah Nah Mate", style="SideHint.TLabel").pack(anchor="w")

        self.nav = {}
        pages = (("raids", "Raids"), ("settings", "Settings"), ("about", "About"))
        if not self.settings.welcomed:
            pages = (("setup", "Set up"),) + pages
        for key, text in pages:
            b = ttk.Button(side, text=text, style="Nav.TButton", command=lambda k=key: self.show_page(k),
                           takefocus=True)
            b.pack(fill="x", padx=SPACE * 2, pady=1)
            self.nav[key] = b
        ttk.Label(side, text=f"Version {raidlink.VERSION}", style="SideHint.TLabel").pack(
            side="bottom", anchor="w", padx=SPACE * 4, pady=SPACE * 4)

        main = ttk.Frame(root)
        main.pack(side="left", fill="both", expand=True)
        # Status line along the bottom.
        bar = ttk.Frame(main)
        bar.pack(side="bottom", fill="x", padx=SPACE * 6, pady=(0, SPACE * 4))
        tk.Frame(main, height=1, bg=C["line"]).pack(side="bottom", fill="x", padx=SPACE * 6, pady=(0, SPACE * 3))
        self.dot = tk.Canvas(bar, width=10, height=10, highlightthickness=0, bg=C["window"])
        self.dot.pack(side="left", anchor="n", padx=(0, SPACE * 2), pady=(6, 0))
        self.dot_id = self.dot.create_oval(1, 1, 9, 9, fill=C["text3"], outline="")
        self.when_label = ttk.Label(bar, text="", style="Hint.TLabel")
        self.when_label.pack(side="right", anchor="n", padx=(SPACE * 4, 0), pady=(2, 0))
        self.status = ttk.Label(bar, text="", style="Muted.TLabel", justify="left")
        self.status.pack(side="left", fill="x", expand=True)
        # Wrap the status to the room it has, so it never runs into "Last read".
        self.status.bind("<Configure>", lambda e: self.status.configure(wraplength=max(200, e.width - 4)))

        self.pages = {}
        holder = ttk.Frame(main)
        holder.pack(fill="both", expand=True, padx=SPACE * 6, pady=(SPACE * 5, SPACE * 3))
        builds = {"setup": self._setup_page, "raids": self._raids_page, "settings": self._settings_page,
                  "about": self._about_page}
        for key in self.nav:
            build = builds[key]
            page = ttk.Frame(holder)
            build(page)
            self.pages[key] = page

    def show_page(self, key):
        for k, page in self.pages.items():
            page.pack_forget()
            self.nav[k].configure(style="NavOn.TButton" if k == key else "Nav.TButton")
        self.pages[key].pack(fill="both", expand=True)
        self.page = key

    def _heading(self, page, title, sub):
        ttk.Label(page, text=title, style="Title.TLabel").pack(anchor="w")
        ttk.Label(page, text=sub, style="Muted.TLabel", wraplength=640, justify="left").pack(
            anchor="w", pady=(SPACE, SPACE * 5))

    def _section(self, page, title, text=None):
        ttk.Label(page, text=title, style="Subtitle.TLabel").pack(anchor="w", pady=(SPACE * 2, SPACE))
        if text:
            ttk.Label(page, text=text, style="Muted.TLabel", wraplength=640, justify="left").pack(
                anchor="w", pady=(0, SPACE * 3))

    # ------------------------------------------------------------------------------------------
    # Raids page

    def _raids_page(self, page):
        top = ttk.Frame(page)
        top.pack(fill="x")
        self.raids_top = top
        head = ttk.Frame(top)
        head.pack(side="left", fill="x", expand=True)
        ttk.Label(head, text="Raids", style="Title.TLabel").pack(anchor="w")
        ttk.Label(head, text="Your guild's raids from Raid-Helper in Discord, ready for Yeah Nah Mate in WoW.",
                  style="Muted.TLabel").pack(anchor="w", pady=(SPACE, 0))
        self.read_btn = ttk.Button(top, text="Read now", command=self.read_now)
        self.read_btn.pack(side="right", anchor="n", pady=(SPACE * 2, 0))

        ttk.Label(page, text="Add a raid: paste its Web View link from the raid's post in Discord",
                  style="Semi.TLabel").pack(anchor="w", pady=(SPACE * 6, SPACE * 2))
        row = ttk.Frame(page)
        row.pack(fill="x")
        self.link = HintEntry(row, "https://raid-helper.xyz/event/...")
        self.link.pack(side="left", fill="x", expand=True)
        self.link.bind("<Return>", lambda e: self.add_raid())
        self.add_btn = ttk.Button(row, text="Add raid", style="Accent.TButton", command=self.add_raid)
        self.add_btn.pack(side="left", padx=(SPACE * 2, 0))
        self.link_msg = ttk.Label(page, text="", style="Bad.TLabel")
        self.link_msg.pack(anchor="w", pady=(SPACE, SPACE * 3))

        # A newer Raid Link on GitHub: a gold bar under the heading, with Install now / What's new / Later.
        self.update_bar = tk.Frame(page, bg=C["card"])
        tk.Frame(self.update_bar, width=4, bg=C["gold"]).pack(side="left", fill="y")
        ubody = ttk.Frame(self.update_bar, style="Card.TFrame")
        ubody.pack(side="left", fill="x", expand=True, padx=SPACE * 4, pady=SPACE * 3)
        self.update_text = ttk.Label(ubody, text="", style="CardTitle.TLabel", justify="left")
        self.update_text.pack(side="left", fill="x", expand=True)
        self.update_btn = ttk.Button(ubody, text="Install now", style="Accent.TButton", command=self.install_update)
        ttk.Button(ubody, text="Later", style="Small.TButton", command=self.update_not_now).pack(side="right")
        ttk.Button(ubody, text="What's new", style="Small.TButton",
                   command=lambda: self.update and webbrowser.open(self.update.page)).pack(
            side="right", padx=(SPACE * 2, SPACE * 2))
        self.update_btn.pack(side="right")

        # While a read or an add is under way (Zacslip 14 Dec: the status line alone wasn't obvious): words
        # in gold and a moving bar, above the list. Shown by busy().
        self.loading = ttk.Frame(page)
        self.loading_text = ttk.Label(self.loading, text="", style="Gold.TLabel")
        self.loading_text.pack(anchor="w", pady=(0, SPACE * 2))
        self.loading_bar = ttk.Progressbar(self.loading, mode="indeterminate", style="Gold.Horizontal.TProgressbar")
        self.loading_bar.pack(fill="x")

        # A banner for a problem that lasts (Raid-Helper not answering), above the list.
        self.banner = tk.Frame(page, bg=C["card"])
        tk.Frame(self.banner, width=4, bg=C["bad"]).pack(side="left", fill="y")
        self.banner_text = ttk.Label(self.banner, text="", style="CardBad.TLabel", justify="left")
        self.banner_text.pack(side="left", fill="x", expand=True, padx=SPACE * 4, pady=SPACE * 3)
        self.banner_text.bind("<Configure>", lambda e: self.banner_text.configure(wraplength=max(200, e.width - 4)))

        self.list = Scroller(page)
        self.list.pack(fill="both", expand=True)

    def show_banner(self, text):
        if text:
            self.banner_text.configure(text=text)
            if not self.banner.winfo_ismapped():
                self.banner.pack(fill="x", pady=(0, SPACE * 3), before=self.list)
        else:
            self.banner.pack_forget()

    def refresh_cards(self):
        inner = self.list.inner
        for w in inner.winfo_children():
            if isinstance(w, Card):
                w.release()
            w.destroy()
        raids = sorted(self.store.load(), key=lambda r: r.get("start", 0))
        if not raids:
            self._getting_started(inner)
            return
        coming, past = split(raids)
        y = self.list.canvas.yview()[0]

        def card(r, past=False):
            Card(inner, r, self.remove_raid, self.set_raid, past=past,
                 channel_off=r.get("chan") in self.store.skip,
                 send=self.settings.raid_on(r.get("id"))).pack(fill="x", pady=(0, SPACE * 2))
        if coming:
            ttk.Label(inner, text="Coming up", style="Semi.TLabel").pack(anchor="w", pady=(0, SPACE * 2))
        for r in coming:
            card(r)
        if past:
            ttk.Label(inner, text="Finished", style="Semi.TLabel").pack(anchor="w", pady=(SPACE * 4, 0))
            ttk.Label(inner, text="Kept for 2 days, so raid records in WoW can still link to them.",
                      style="Hint.TLabel").pack(anchor="w", pady=(0, SPACE * 2))
        for r in past:
            card(r, past=True)
        self.root.update_idletasks()
        self.list.canvas.yview_moveto(y)        # keep the place: a tick shouldn't jump the list

    def _getting_started(self, inner):
        box = ttk.Frame(inner, style="Card.TFrame", padding=SPACE * 5)
        box.pack(fill="x")
        has_key = bool(self.keys.load())
        ttk.Label(box, text="Getting started", style="CardTitle.TLabel").pack(anchor="w", pady=(0, SPACE * 2))
        if has_key:
            ttk.Label(box, style="Card.TLabel", wraplength=600, justify="left",
                      text="Your API key is saved. Add one raid by its link (steps 1 to 3) so the app knows your "
                           "Discord server. After that it finds every raid by itself.").pack(
                anchor="w", pady=(0, SPACE * 3))
        for n, text in enumerate(GETTING_STARTED, 1):
            row = ttk.Frame(box, style="Card.TFrame")
            row.pack(fill="x", pady=(0, SPACE * 2))
            ttk.Label(row, text=f"{n}.", style="CardTitle.TLabel", width=3).pack(side="left", anchor="n")
            ttk.Label(row, text=text, style="Card.TLabel", wraplength=560, justify="left").pack(
                side="left", anchor="w")
        if not has_key:
            ttk.Label(box, style="CardHint.TLabel", wraplength=600, justify="left",
                      text="Want every raid found by itself, with no links to paste? Ask a Discord admin for the "
                           "Raid-Helper API key and put it in Settings.").pack(anchor="w", pady=(SPACE * 2, 0))

    # ------------------------------------------------------------------------------------------
    # Set up page (first run)

    def _setup_page(self, outer):
        scroller = Scroller(outer)
        scroller.pack(fill="both", expand=True)
        page = scroller.inner
        self._heading(page, "Set up Raid Link", "Three quick steps. You only do this once.")

        self._step(page, 1, "Find WoW Forever")
        self._wow_rows(page, indent=True)

        self._step(page, 2, "Bring in your raids")
        body = ttk.Frame(page)
        body.pack(fill="x", padx=(STEP_INDENT, 0))
        ttk.Label(body, style="Muted.TLabel", wraplength=600, justify="left",
                  text="Did someone who runs your Discord server give you a Raid-Helper API key? Paste it here. "
                       "Then add one raid by its link on the Raids page, so the app knows your Discord server. "
                       "After that it finds every raid on it by itself.").pack(
            anchor="w", pady=(0, SPACE * 2))
        ttk.Label(body, style="Hint.TLabel", wraplength=600, justify="left",
                  text="Is it safe? The key is kept locked in Windows Credential Manager on this PC, never in a "
                       "file, and only ever sent to Raid-Helper. The app uses it to read raids, never to change "
                       "them. Don't share it with anyone.").pack(anchor="w", pady=(0, SPACE * 2))
        ttk.Label(body, style="Hint.TLabel", wraplength=600, justify="left",
                  text="No key? That's fine: skip this, and paste raid links on the Raids page instead.").pack(
            anchor="w", pady=(0, SPACE * 3))
        row = ttk.Frame(body)
        row.pack(fill="x")
        self.setup_key = ttk.Entry(row, show="•", width=48)
        self.setup_key.pack(side="left")
        self.setup_key.bind("<Return>", lambda e: self.save_key(self.setup_key, self.setup_key_msg))
        ttk.Button(row, text="Save key", command=lambda: self.save_key(self.setup_key, self.setup_key_msg)).pack(
            side="left", padx=(SPACE * 2, 0))
        self.setup_key_msg = ttk.Label(body, text="", style="Muted.TLabel", wraplength=600, justify="left")
        self.setup_key_msg.pack(anchor="w", pady=(SPACE * 2, 0))

        self._step(page, 3, "Restart WoW once")
        ttk.Label(page, style="Muted.TLabel", wraplength=600, justify="left",
                  text="WoW only notices a new addon when it starts. Once the first raids are in, quit WoW fully "
                       "and start it again. After that, new raids show up whenever you log in or type /reload.").pack(
            anchor="w", padx=(STEP_INDENT, 0))

        end = ttk.Frame(page)
        end.pack(fill="x", pady=(SPACE * 8, SPACE * 4))
        self.finish_btn = ttk.Button(end, text="Finish", style="Accent.TButton", command=self.finish_setup)
        self.finish_btn.pack(side="left")
        self.finish_msg = ttk.Label(end, text="", style="Hint.TLabel")
        self.finish_msg.pack(side="left", padx=(SPACE * 3, 0))
        self._show_setup_key()

    def _step(self, page, n, title):
        row = ttk.Frame(page)
        row.pack(fill="x", pady=(SPACE * 4, SPACE * 2))
        ttk.Label(row, text=f"{n}", style="StepNum.TLabel", width=2, anchor="center").pack(side="left")
        ttk.Label(row, text=title, style="Subtitle.TLabel").pack(side="left", padx=(SPACE * 3, 0))

    def _show_setup_key(self):
        if not hasattr(self, "setup_key_msg"):
            return
        k = self.keys.load()
        self.setup_key_msg.configure(text=self.keys.describe() if k else "",
                                     style="Good.TLabel" if k else "Muted.TLabel")

    def finish_setup(self):
        if not self.store.folder:
            self.finish_msg.configure(text="Find WoW Forever first (step 1).", style="Warn.TLabel")
            return
        self.settings.welcomed = True
        self._save_settings()
        log.info("Set up finished.")
        self.nav.pop("setup").destroy()
        self.pages.pop("setup").destroy()
        self.show_page("raids")
        self.read_now()

    # WoW Forever's folder (on the Set up and Settings pages) -----------------------------------------

    def _wow_rows(self, page, indent=False):
        box = ttk.Frame(page)
        box.pack(fill="x", padx=(STEP_INDENT if indent else 0, 0), pady=(0, SPACE * 6 if not indent else 0))
        path = ttk.Label(box, text="", style="Muted.TLabel", wraplength=600, justify="left")
        path.pack(anchor="w")
        msg = ttk.Label(box, text="", style="Hint.TLabel", wraplength=600, justify="left")
        msg.pack(anchor="w", pady=(SPACE, SPACE * 2))
        btn = ttk.Button(box, text="Change folder...", command=self.choose_wow)
        btn.pack(anchor="w")
        self.wow_views.append((path, msg, btn))
        self._show_wow()

    def game(self):
        """WoW Forever's game folder now in use, or None."""
        f = self.store.folder
        return os.path.dirname(os.path.dirname(os.path.dirname(f))) if f else None

    def _show_wow(self, problem=None):
        game = self.game()
        for path, msg, btn in self.wow_views:
            if game:
                path.configure(text="✓  " + game, style="Good.TLabel")
                if wowfind.has_addon(game):
                    note, style = "", "Hint.TLabel"
                else:
                    note, style = ("Yeah Nah Mate isn't installed in this WoW yet. Install it (CurseForge app or "
                                   "curseforge.com), then come back."), "Warn.TLabel"
                btn.configure(text="Change folder...")
            else:
                path.configure(text="Couldn't find WoW Forever on this PC.", style="Warn.TLabel")
                note, style = ("Click Choose folder and pick the _forever_ folder inside your World of Warcraft "
                               "folder (often C:\\Program Files (x86)\\World of Warcraft)."), "Hint.TLabel"
                btn.configure(text="Choose folder...")
            if problem:
                note, style = problem, "Bad.TLabel"
            msg.configure(text=note, style=style)
            msg.pack_configure(pady=(SPACE, SPACE * 2) if note else (0, SPACE * 2))

    def choose_wow(self):
        start = self.game() or next((p for p in wowfind.from_registry() if os.path.isdir(p)), None)
        picked = filedialog.askdirectory(parent=self.root, mustexist=True, initialdir=start or None,
                                         title="Pick the _forever_ folder inside World of Warcraft")
        if not picked:
            return
        game, problem = wowfind.check(picked)
        if not game:
            self._show_wow(problem)
            return
        if self.game() and os.path.normcase(game) == os.path.normcase(self.game()):
            self._show_wow()
            return
        self.worker.submit("wow", self._wow_job, game)

    def _wow_job(self, game):
        """Point the store at the new game folder; bring the saved raids along if it has none yet."""
        new = raidlink.Store(raidlink.link_folder(game), self.store.skip, self.store.skip_raids)
        raids = self.store.load()
        if raids and not new.load():
            new.save(raids)             # a failure here leaves the app on the old folder, as it was
        self.store.move(new.folder)
        return game


    def _settings_page(self, outer):
        scroller = Scroller(outer)
        scroller.pack(fill="both", expand=True)
        page = scroller.inner
        self._heading(page, "Settings", "Saved on this PC only.")
        self._section(page, "Raid-Helper API key",
                      "Optional. With the key, and one raid added by its link (so the app knows your Discord "
                      "server), the app finds every coming raid on the server by itself. No more links to paste.")
        for n, text in enumerate(KEY_STEPS, 1):
            ttk.Label(page, text=f"{n}.  {text}", style="Muted.TLabel", wraplength=620, justify="left").pack(
                anchor="w", pady=(0, SPACE))
        ttk.Label(page, style="Hint.TLabel", wraplength=640, justify="left",
                  text="The key is kept in Windows Credential Manager on this PC, never in a file. The app only "
                       "ever uses it to read.").pack(anchor="w", pady=(SPACE * 2, SPACE * 4))
        ttk.Label(page, text="Paste the key here", style="Semi.TLabel").pack(anchor="w", pady=(0, SPACE * 2))
        row = ttk.Frame(page)
        row.pack(fill="x")
        self.key_entry = ttk.Entry(row, show="•", width=48)
        self.key_entry.pack(side="left")
        self.key_entry.bind("<Return>", lambda e: self.save_key())
        ttk.Button(row, text="Save key", style="Accent.TButton", command=self.save_key).pack(
            side="left", padx=(SPACE * 2, 0))
        self.key_remove = ttk.Button(row, text="Remove key", command=self.remove_key)
        self.key_remove.pack(side="left", padx=(SPACE * 2, 0))
        self.key_msg = ttk.Label(page, text="", style="Muted.TLabel", wraplength=640, justify="left")
        self.key_msg.pack(anchor="w", pady=(SPACE * 2, SPACE * 6))
        self._show_key()

        self._section(page, "Raid channels",
                      "Raids from ticked channels go to WoW. Untick a channel to leave its raids out. They stay "
                      "listed on the Raids page, so you can tick it back any time. New raid channels come in ticked.")
        self.chan_box = ttk.Frame(page)
        self.chan_box.pack(fill="x", pady=(0, SPACE * 6))

        self._section(page, "Reading Discord", "How often the app reads Raid-Helper again while it's running. "
                      "Read now on the Raids page reads straight away.")
        self.every_var = tk.IntVar(value=self.every)
        for secs, text in ((1800, "Every 30 minutes"), (3600, "Every hour"), (7200, "Every 2 hours")):
            ttk.Radiobutton(page, text=text, value=secs, variable=self.every_var,
                            command=lambda: self.set_every(self.every_var.get())).pack(anchor="w")
        ttk.Frame(page, height=SPACE * 6).pack()

        self._section(page, "Running")
        self.tray_var = tk.BooleanVar(value=self.settings.tray)
        ttk.Checkbutton(page, text="Keep running in the system tray when I close or minimise the window",
                        variable=self.tray_var, command=lambda: self.set_tray(self.tray_var.get())).pack(anchor="w")
        ttk.Label(page, style="Hint.TLabel", wraplength=600, justify="left",
                  text="The app keeps reading Discord with its window closed and never pops up by itself. Click the "
                       "crest in the tray (by the clock) to open it; right-click it to quit.").pack(anchor="w", padx=(28, 0),
                                                                             pady=(0, SPACE * 3))
        self.start_var = tk.BooleanVar(value=self.startup.is_on())
        self.start_box = ttk.Checkbutton(page, text="Start when I sign in to Windows", variable=self.start_var,
                                         command=lambda: self.set_startup(self.start_var.get()))
        self.start_box.pack(anchor="w")
        self.start_hint = ttk.Label(page, style="Hint.TLabel", wraplength=600, justify="left")
        self.start_hint.pack(anchor="w", padx=(28, 0), pady=(0, SPACE * 6))
        self._show_start_hint()

        self._section(page, "WoW Forever folder",
                      "The app puts the raids in a small addon (YeahNahMateLink) in this game folder. Yeah Nah Mate "
                      "reads them when you log in or type /reload.")
        self._wow_rows(page)

        self._section(page, "Updates",
                      "Raid Link looks on GitHub for a new version and tells you on the Raids page. It never "
                      "installs one without your click.")
        self.updates_var = tk.IntVar(value=self.settings.updates)
        for secs, text in ((86400, "Check every day"), (604800, "Check every week"), (0, "Don't check")):
            ttk.Radiobutton(page, text=text, value=secs, variable=self.updates_var,
                            command=lambda: self.set_updates(self.updates_var.get())).pack(anchor="w")
        row = ttk.Frame(page)
        row.pack(fill="x", pady=(SPACE * 3, 0))
        self.check_btn = ttk.Button(row, text="Check now", command=lambda: self.check_updates(manual=True))
        self.check_btn.pack(side="left")
        self.update_msg = ttk.Label(row, text=f"This is version {raidlink.VERSION}.", style="Hint.TLabel",
                                    wraplength=480, justify="left")
        self.update_msg.pack(side="left", padx=(SPACE * 3, 0))
        ttk.Frame(page, height=SPACE * 6).pack()

        self._section(page, "Remove Raid Link",
                      "Takes Raid Link off this PC: the app, its shortcuts, the API key, its settings and logs. "
                      "Nothing in Discord or Raid-Helper changes.")
        ttk.Button(page, text="Remove Raid Link...", command=self.remove_app).pack(anchor="w", pady=(0, SPACE * 6))

    # Settings: timing, tray, start with Windows ----------------------------------------------------

    def set_every(self, secs):
        if secs not in settings_mod.EVERY_CHOICES:
            return
        self.settings.every = self.every = secs
        self._save_settings()
        # Move the next read to fit the new choice (unless Raid-Helper is failing: retries keep their pace).
        if self.timer and not self.retry.fails:
            self.root.after_cancel(self.timer)
            due = (self.last or time.time()) + secs
            self._schedule(max(5, due - time.time()))
        text = {1800: "every 30 minutes", 3600: "every hour", 7200: "every 2 hours"}[secs]
        self.set_status(f"The app reads Discord {text}.", "ok")

    def _schedule(self, wait):
        if self.timer:
            self.root.after_cancel(self.timer)      # one timer only, however many reads were asked for
        self.next_at = time.time() + wait
        self.timer = self.root.after(int(wait * 1000), self.read_now)
        self.when_label.configure(text=(f"Last read {raidlink.clock(self.last)} \u00b7 " if self.last else "")
                                  + f"next {raidlink.clock(self.next_at)}")
        self._tray_tip()

    def set_tray(self, on):
        self.settings.tray = on
        self._save_settings()
        if on:
            self.start_tray()
            if not (self.tray and self.tray.ok):
                self.set_status("The tray icon couldn't be made on this PC.", "bad")
                return
        elif self.tray:
            self.tray.close()
            self.tray = None
        self._show_start_hint()
        self.set_status("Closing or minimising the window keeps the app running in the tray." if on else
                        "Closing the window stops the app.", "ok")

    def start_tray(self):
        if self.tray and self.tray.ok:
            return
        self.tray = winsys.Tray(os.path.join(theme.ASSETS, "crest.ico"))
        self._tray_tip()

    def _tray_tip(self):
        if self.tray and self.tray.ok:
            raids = sum(1 for r in self.store.load() if self.store.sends(r))
            nxt = f" \u00b7 next read {raidlink.clock(self.next_at)}" if self.next_at else ""
            note = (" \u00b7 Raid-Helper isn't answering" if self.retry.error() else
                    f" \u00b7 {self.update.text} is out" if self.update and not self.update_later else "")
            self.tray.set_tip(f"YNM Raid Link \u00b7 {raids} raids for WoW{nxt}{note}")

    def set_startup(self, on):
        try:
            self.startup.set(on)
        except OSError as e:
            self.start_var.set(self.startup.is_on())
            self.set_status(f"Couldn't change Start with Windows: {e}", "bad")
            return
        log.info("Start with Windows %s.", "on" if on else "off")
        self._show_start_hint()
        self.set_status("The app starts when you sign in to Windows." if on else
                        "The app no longer starts with Windows.", "ok")

    def _show_start_hint(self):
        self.start_hint.configure(text=(
            "It starts quietly in the system tray and reads Discord in the background."
            if self.settings.tray else
            "It opens on the taskbar, ready. Tick the tray option above to keep it out of the way."))

    def refresh_channels(self):
        for w in self.chan_box.winfo_children():
            w.destroy()
        chans = self.settings.channels
        if not chans:
            ttk.Label(self.chan_box, text="Channels show here once the first raid is read.",
                      style="Hint.TLabel").pack(anchor="w")
            return
        coming, _ = split(self.store.load())
        count = {}
        for r in coming:
            count[r.get("chan")] = count.get(r.get("chan"), 0) + 1
        self._chan_vars = {}
        for cid, name in sorted(chans.items(), key=lambda kv: (kv[1] or "~").lower()):
            row = ttk.Frame(self.chan_box)
            row.pack(fill="x", pady=(0, SPACE))
            var = tk.BooleanVar(value=self.settings.is_on(cid))
            self._chan_vars[cid] = var
            ttk.Checkbutton(row, text=theme.display_text(name) or f"Channel {cid}", variable=var,
                            command=lambda c=cid, v=var: self.set_channel(c, v.get())).pack(side="left")
            n = count.get(cid, 0)
            ttk.Label(row, text=f"{n} coming raid{'' if n == 1 else 's'}", style="Hint.TLabel").pack(
                side="left", padx=(SPACE * 3, 0))

    def _apply_filters(self):
        self.store.skip = self.settings.skip()
        self.store.skip_raids = set(self.settings.raids_off)

    def set_raid(self, raid, on):
        """The card's "Send to WoW" switch."""
        self.settings.set_raid_on(raid["id"], on)
        self._save_settings()
        self._apply_filters()
        self.worker.submit("rewrite", self._rewrite_job)
        title = theme.display_text(raid.get("title") or raid["id"])
        self.set_status(f"{title}: {'sent to' if on else 'not sent to'} WoW. In WoW, type /reload.", "ok")

    def set_channel(self, cid, on):
        self.settings.set_on(cid, on)
        self._save_settings()
        self._apply_filters()
        self.worker.submit("rewrite", self._rewrite_job)
        name = theme.display_text(self.settings.channels.get(cid)) or "That channel"
        self.set_status(f"{name}: raids {'go to' if on else 'left out of'} WoW. In WoW, type /reload.", "ok")

    def _rewrite_job(self):
        """Write WoW's raid file again from the saved raids (after a tick changed)."""
        self.store.save(self.store.load())
        return True

    def _save_settings(self):
        try:
            self.settings.save()
        except OSError as e:
            log.warning("Settings not saved: %s", e)

    def _learn(self):
        """After a read: remember new channels and show them."""
        raids = self.store.load()
        changed = self.settings.learn(raids)
        changed = self.settings.forget_raids(r.get("id") for r in raids) or changed
        if changed:
            self._save_settings()
            self._apply_filters()
        self.refresh_channels()

    def _show_key(self):
        k = self.keys.load()
        self.key_msg.configure(text=self.keys.describe(), style="Good.TLabel" if k else "Muted.TLabel")
        self.key_remove.state(["!disabled"] if k else ["disabled"])

    def save_key(self, entry=None, msg=None):
        entry, msg = entry or self.key_entry, msg or self.key_msg
        try:
            self.keys.save(entry.get())
        except (ValueError, OSError) as e:
            msg.configure(text=str(e), style="Bad.TLabel")
            return
        entry.delete(0, "end")
        log.info("API key saved.")
        self._show_key()
        self._show_setup_key()
        msg.configure(text=self.keys.describe() + " You can delete the message it came in now.", style="Good.TLabel")
        if self.store.folder:
            self.read_now()

    def remove_key(self):
        if not confirm(self.root, "Remove the API key?",
                       "The app will only read the raids you've added by link. You can add the key again any time."):
            return
        try:
            self.keys.clear()
        except OSError as e:
            self.key_msg.configure(text=str(e), style="Bad.TLabel")
            return
        log.info("API key deleted.")
        self._show_key()
        self._show_setup_key()
        self.key_msg.configure(text="Key removed from this PC.")

    def remove_app(self):
        has_link = bool(self.store.folder and os.path.isdir(self.store.folder))
        ok, addon = remove_dialog(self.root, has_link)
        if not ok:
            return
        self.set_status("Removing Raid Link...", "work")
        link = self.store.folder if addon else None
        self.store.move(None)           # first: from here on no read can write into WoW again
        end = time.time() + 30
        while self.worker.busy and time.time() < end:      # let a read in progress finish writing first
            self.root.update()
            self._drain()
            time.sleep(0.05)
        if self.timer:
            self.root.after_cancel(self.timer)
            self.timer = None
        if self.tray:
            self.tray.close()
            self.tray = None
        left = finish_remove(self.places, self.keys, self.startup, link)
        notice(self.root, "Raid Link is removed", left)
        self.quit()
        appinstall.remove_program_later(self.places)       # last: after the box, once the window is gone

    # ------------------------------------------------------------------------------------------
    # Updates (appupdate.py): checked on the worker, installed only on the user's click

    def set_updates(self, secs):
        if secs not in settings_mod.UPDATES_CHOICES:
            return
        self.settings.updates = secs
        self._save_settings()
        self.set_status({86400: "Raid Link checks for a new version every day.",
                         604800: "Raid Link checks for a new version every week.",
                         0: "Raid Link won't check for new versions. Check now still works."}[secs], "ok")

    def _update_tick(self):
        """Every hour: is a check due (daily or weekly, from the last one)?"""
        if self.closed:
            return
        every = self.settings.updates
        if every and time.time() - self.settings.update_checked >= every:
            self.check_updates()
        self.root.after(3600 * 1000, self._update_tick)

    def check_updates(self, manual=False):
        self.update_manual = manual
        if manual:
            self.check_btn.state(["disabled"])
            self.update_msg.configure(text="Checking GitHub...", style="Hint.TLabel")
        self.worker.submit("update-check", appupdate.check, raidlink.VERSION, self.update_get)

    def show_update(self):
        u = self.update
        if not u or self.update_later:
            self.update_bar.pack_forget()
            return
        here = appinstall.frozen() and appinstall.is_installed_copy(self.places)
        self.update_text.configure(text=f"Raid Link {u.text} is out. You have {raidlink.VERSION}.")
        self.update_btn.configure(text="Install now" if here else "Download")
        if not self.update_bar.winfo_manager():
            self.update_bar.pack(fill="x", pady=(SPACE * 4, 0), after=self.raids_top)

    def update_not_now(self):
        self.update_later = True
        self.show_update()

    def install_update(self):
        u = self.update
        if not u:
            return
        if not (appinstall.frozen() and appinstall.is_installed_copy(self.places)):
            webbrowser.open(u.page)         # a copy that isn't installed (or running from source): the page
            return
        self.busy(True, f"Downloading Raid Link {u.text} from GitHub...")
        self.update_btn.state(["disabled"])
        self.set_status(f"Downloading Raid Link {u.text}...", "work")
        self.worker.submit("update-get", appupdate.download, u, appupdate.update_folder(self.places),
                           self.update_get)

    def _update_done(self, name, ok, value):
        if name == "update-check":
            self.check_btn.state(["!disabled"])
            self.settings.update_checked = int(time.time())
            self._save_settings()
            if not ok:
                log.info("Update check: %s", value)
                if self.update_manual:
                    self.update_msg.configure(text=value, style="Warn.TLabel")
                return
            self.update = value
            now = raidlink.clock(time.time())
            if value:
                log.info("Raid Link %s is out.", value.text)
                self.update_msg.configure(text=f"Raid Link {value.text} is out: see the Raids page.",
                                          style="Good.TLabel")
                if self.update_manual:
                    self.update_later = False
                self._tray_tip()        # no notification: it would pop up over a game
            else:
                self.update_msg.configure(text=f"You have the newest version ({raidlink.VERSION}). Checked {now}.",
                                          style="Hint.TLabel")
            self.show_update()
        elif name == "update-get":
            self.update_btn.state(["!disabled"])
            if not ok:
                log.warning("Update not installed: %s", value)
                self.set_status(value, "bad")
                return
            log.info("Update downloaded and checked: %s", value)
            try:
                appupdate.start_update(value)
            except OSError as e:
                self.set_status(f"The update couldn't start ({e}). Download it from GitHub instead.", "bad")
                return
            self.quit()

    # ------------------------------------------------------------------------------------------
    # About page

    def _about_page(self, page):
        self._heading(page, "About", f"YNM Raid Link {raidlink.VERSION}")
        for text in ("Brings your guild's Raid-Helper raids from Discord into the Yeah Nah Mate addon, "
                     "so raiders see the teams in WoW.",
                     "It only ever reads. It never changes anything in Discord or Raid-Helper.",
                     "Free and open source (MIT licence). Made with Python."):
            ttk.Label(page, text=text, style="Muted.TLabel", wraplength=640, justify="left").pack(
                anchor="w", pady=(0, SPACE * 2))
        row = ttk.Frame(page)
        row.pack(anchor="w", pady=(SPACE * 4, 0))
        ttk.Button(row, text="How to use it", style="Accent.TButton", command=lambda: webbrowser.open(GUIDE)).pack(
            side="left", padx=(0, SPACE * 2))
        ttk.Button(row, text="Open log folder", command=self.open_logs).pack(side="left")
        ttk.Button(row, text="Source code on GitHub", command=lambda: webbrowser.open(GITHUB)).pack(
            side="left", padx=(SPACE * 2, 0))
        if os.path.isfile(NOTICES):
            ttk.Button(row, text="Licences", command=lambda: show_text(self.root, "Licences", NOTICES)).pack(
                side="left", padx=(SPACE * 2, 0))

    def open_logs(self):
        folder = raidlink.applog.log_folder()
        os.makedirs(folder, exist_ok=True)
        if sys.platform == "win32":
            os.startfile(folder)        # noqa: S606  (opens Explorer on our own folder)

    # ------------------------------------------------------------------------------------------
    # Actions (all reads and writes go through the worker)

    def busy(self, on, doing="Reading your raids from Raid-Helper..."):
        """Buttons off and the loading bar shown while the worker reads; all back when it's done."""
        for b in (self.read_btn, self.add_btn):
            b.state(["disabled"] if on else ["!disabled"])
        self.read_btn.configure(text="Reading..." if on else "Read now")
        if on:
            self.loading_text.configure(text=doing)
            if not self.loading.winfo_manager():
                first = self.banner if self.banner.winfo_manager() else self.list
                self.loading.pack(fill="x", pady=(0, SPACE * 4), before=first)
            self.loading_bar.start(15)
        else:
            self.loading_bar.stop()
            self.loading.pack_forget()

    def no_wow(self):
        """Nothing can be read or written until WoW Forever's folder is known."""
        if self.store.folder:
            return False
        self.set_status("Find WoW Forever's folder first: Settings, WoW Forever folder.", "warn")
        return True

    def add_raid(self):
        text = self.link.value()
        self.link_msg.configure(text="")
        if self.no_wow():
            self.link_msg.configure(text="Find WoW Forever's folder first (Settings).")
            return
        if not raidlink.raid_id(text):
            self.link_msg.configure(text="That isn't a Raid-Helper link. Use the Web View link from the raid's post."
                                    if text else "Paste a raid's Web View link first.")
            self.link.focus_set()
            return
        first = not self.store.is_installed()
        self.busy(True, "Reading the raid from Raid-Helper...")
        self.set_status("Reading the raid from Raid-Helper...", "work")
        self.worker.submit("add", self._add_job, text, first)

    def _add_job(self, text, first):
        return raidlink.add(self.store, text, self.getter), first

    def remove_raid(self, raid):
        title = theme.display_text(raid.get("title") or raid["id"])
        if not confirm(self.root, "Remove this raid?",
                       f"{title} will be taken off this list and out of WoW after your next /reload. "
                       "If it's still on Discord, the next read with the API key brings it back."):
            return
        self.worker.submit("remove", raidlink.remove, self.store, raid["id"])

    def read_now(self):
        if self.closed:
            return
        if self.timer:
            self.root.after_cancel(self.timer)
            self.timer = None
        if self.no_wow():
            return
        self.busy(True)
        self.set_status("Reading Raid-Helper...", "work")
        self.worker.submit("read", raidlink.timed_read, self.store, self.keys.load(), self.getter)

    def _poll(self):
        if self.closed:
            return
        if self.instance and self.instance.wanted():        # someone started a second copy: show this one
            self.show("Raid Link was started again")
        if self.tray:
            try:
                while True:
                    what = self.tray.events.get_nowait()
                    if what == "open":
                        self.show("the tray icon")
                    elif what == "read":
                        self.read_now()
                    elif what == "quit":
                        self.quit()
                        return
            except queue.Empty:
                pass
        self._drain()
        self.root.after(POLL_MS, self._poll)

    def _drain(self):
        """Hand every finished worker job to _done."""
        try:
            while True:
                name, ok, value = self.worker.results.get_nowait()
                self.worker.busy -= 1
                self._done(name, ok, value)
        except queue.Empty:
            pass

    def _done(self, name, ok, value):
        err = None
        if not ok:
            err, value = value, str(value)
        if self.worker.busy == 0:
            self.busy(False)
        if name.startswith("update-"):
            self._update_done(name, ok, value)
        elif name == "add":
            if ok:
                raid, first = value
                self.link.clear()
                then = "Restart WoW fully once so it finds the new addon." if first else "In WoW, type /reload."
                extra = ""
                if raid.get("chan") in self.store.skip or not self.settings.raid_on(raid["id"]):
                    if raid.get("chan") in self.store.skip:
                        self.settings.set_on(raid["chan"], True)
                        extra = " Its channel was unticked in Settings, so it's ticked again."
                    else:
                        extra = " It was switched off, so it's sent to WoW again."
                    self.settings.set_raid_on(raid["id"], True)
                    self._save_settings()
                    self._apply_filters()
                    self.worker.submit("rewrite", self._rewrite_job)
                self.set_status(f"Added {theme.display_text(raid['title'])}.{extra} {then}", "ok")
                self._learn()
            else:
                self.link_msg.configure(text=value)
                self.set_status("Couldn't add that raid.", "bad")
            self.refresh_cards()
        elif name == "wow":
            if ok:
                self.settings.wow = value
                self._save_settings()
                log.info("WoW Forever folder set to %s.", value)
                self._show_wow()
                self.refresh_cards()
                self._learn()
                self.set_status("WoW Forever folder saved.", "ok")
                if self.settings.welcomed:
                    self.read_now()
            else:
                self._show_wow(value)
        elif name == "rewrite":
            if ok:
                self.refresh_cards()
            else:
                self.set_status(value, "bad")
        elif name == "remove":
            self.refresh_cards()
            self.set_status("Raid removed. In WoW, type /reload." if ok and value else
                            (value if not ok else "That raid was already gone."), "ok" if ok else "bad")
        elif name == "read":
            if isinstance(err, raidlink.WriteError):
                self._write_failed(value)
                return
            if ok:
                raids, problems, reached = value
            else:
                raids, problems, reached = [], [value], False
            self.retry.done(reached)
            now = time.time()
            wait = self.retry.wait(self.every)
            if reached:
                self.last = now
                if problems:
                    self.set_status("Read, with problems: " + "; ".join(dict.fromkeys(problems)), "warn")
                else:
                    self.set_status(f"{len(raids)} raids read. In WoW, type /reload to see changes.", "ok")
            elif self.retry.error():
                self.set_status(f"Raid-Helper isn't answering. Next try {raidlink.clock(now + wait)}.", "bad")
            else:
                self.set_status(f"Raid-Helper didn't answer. Trying again at {raidlink.clock(now + wait)}.", "warn")
            self.show_banner(self.retry.error())
            self.refresh_cards()
            self._learn()
            self._schedule(wait)        # the tray's tip says if it isn't answering; nothing pops up

    def _write_failed(self, text):
        """Raid-Helper answered but WoW's folder couldn't be written to (permissions, antivirus, a full disk).
        Not a network problem: say so, keep the banner up, and try again at the normal time, not sooner."""
        self.set_status("Couldn't save the raids into WoW. See the message above the raids.", "bad")
        self.show_banner(text)
        self._schedule(self.every)

    def set_status(self, text, kind="idle"):
        colour = {"ok": C["ok"], "warn": C["warn"], "bad": C["bad"], "work": C["gold"]}.get(kind, C["text3"])
        self.dot.itemconfigure(self.dot_id, fill=colour)
        self.status.configure(text=theme.display_text(text),
                              style={"bad": "Bad.TLabel", "warn": "Warn.TLabel"}.get(kind, "Muted.TLabel"))

    def show(self, why):
        """Bring the window up. ONLY for something the user just did (the tray icon, starting the app again),
        never from a timer, a read or an update check: people are in a game. Never "always on top" either.
        The log says why each time."""
        log.info("Window opened: %s.", why)
        self.root.deiconify()
        self.root.lift()
        self.root.focus_force()

    def _unmapped(self, event):
        """Minimised: off the taskbar too and into the tray, if that's on."""
        if event.widget is self.root and not self.closed and self.settings.tray and self.tray and self.tray.ok \
                and self.root.state() == "iconic":
            self.root.withdraw()

    def close(self):
        """The window's X: hide to the tray if that's on, else quit."""
        if self.settings.tray and self.tray and self.tray.ok:
            self.root.withdraw()
            if not self.told_tray:
                self.told_tray = True
                self.tray.notify("Raid Link is still running", "It keeps reading Discord. Click the crest "
                                 "by the clock to open it, or right-click it to quit.")
            return
        self.quit()

    def quit(self):
        if self.closed:
            return
        self.closed = True
        if self.tray:
            self.tray.close()
        if self.instance:
            self.instance.close()
        for job in self.root.tk.splitlist(self.root.tk.call("after", "info")):
            self.root.after_cancel(job)         # no timer may fire into a closed window
        self.root.destroy()

    def run(self):
        self.root.mainloop()


###################################################################################################
# Pieces


class HintEntry(ttk.Entry):
    """A text box showing a grey hint while it's empty and not being typed in."""

    def __init__(self, parent, hint, **kw):
        super().__init__(parent, **kw)
        self.hint, self.showing = hint, False
        self.bind("<FocusIn>", self._in)
        self.bind("<FocusOut>", self._out)
        self._out()

    def _in(self, _=None):
        if self.showing:
            self.delete(0, "end")
            self.configure(style="TEntry")
            self.showing = False

    def _out(self, _=None):
        if not self.get():
            self.insert(0, self.hint)
            self.configure(style="Hint.TEntry")
            self.showing = True

    def value(self):
        return "" if self.showing else self.get().strip()

    def clear(self):
        self.delete(0, "end")
        if self.focus_get() is not self:
            self._out()


class Scroller(ttk.Frame):
    """A scrolling column (Tk has no scrolling frame of its own): a Canvas holding a frame."""

    def __init__(self, parent):
        super().__init__(parent)
        self.canvas = tk.Canvas(self, bg=C["window"], highlightthickness=0, bd=0)
        self.bar = ttk.Scrollbar(self, orient="vertical", command=self.canvas.yview)
        self.inner = ttk.Frame(self.canvas)
        self.win = self.canvas.create_window(0, 0, window=self.inner, anchor="nw")
        self.canvas.configure(yscrollcommand=self.bar.set)
        self.canvas.pack(side="left", fill="both", expand=True)
        self.bar.pack(side="right", fill="y", padx=(SPACE * 2, 0))
        self.inner.bind("<Configure>", lambda e: self.canvas.configure(scrollregion=self.canvas.bbox("all")))
        self.canvas.bind("<Configure>", lambda e: self.canvas.itemconfigure(self.win, width=e.width))
        self.bind_all("<MouseWheel>", self._wheel, add="+")

    def _wheel(self, e):
        w = self.winfo_containing(e.x_root, e.y_root)
        while w is not None and w is not self:
            w = w.master
        if w is self and self.canvas.yview() != (0.0, 1.0):
            self.canvas.yview_scroll(int(-e.delta / 120) * 3, "units")

    def to_top(self):
        self.canvas.yview_moveto(0)


class Card(ttk.Frame):
    """One raid: title, when and who leads, sign-ups and comp, and a Remove button. Lights up on hover."""

    def __init__(self, parent, raid, on_remove, on_send, past=False, channel_off=False, send=True):
        super().__init__(parent, style="Card.TFrame", padding=(SPACE * 4, SPACE * 4))
        self.labels = []
        img = badge_image(self.winfo_toplevel(), badge_kind(raid), past)
        art = None
        if img is not None:
            art = ttk.Label(self, image=img, style="CardArt.TLabel")
            art.pack(side="left", anchor="n", padx=(0, SPACE * 4))
        body = ttk.Frame(self, style="Card.TFrame")
        body.pack(side="left", fill="both", expand=True)
        top = ttk.Frame(body, style="Card.TFrame")
        top.pack(fill="x")
        self.frames = [self, body, top]
        rm = ttk.Button(top, text="Remove", style="Small.TButton", command=lambda: on_remove(raid))
        rm.pack(side="right")
        # The switch: does this raid go to WoW? Greyed out while its whole channel is unticked.
        self.send = tk.BooleanVar(value=send and not channel_off)
        sw = ttk.Checkbutton(top, text="Send to WoW", variable=self.send, style="CardCheck.TCheckbutton",
                             command=lambda: on_send(raid, self.send.get()))
        sw.pack(side="right", padx=(0, SPACE * 4))
        if channel_off:
            sw.state(["disabled"])
        self.checks = [sw]
        # The title last, so the buttons keep their room; a long one wraps instead of pushing them off.
        title = self._label(top, theme.display_text(raid.get("title") or raid["id"]),
                            "CardPastTitle.TLabel" if past else "CardTitle.TLabel")
        title.configure(justify="left")
        title.pack(side="left", anchor="w", fill="x", expand=True)
        title.bind("<Configure>", lambda e: title.configure(wraplength=max(120, e.width - 4)))
        leader = theme.display_text(raid.get("leader"))
        line = when(raid.get("start")) + (f" · led by {leader}" if leader else "")
        self._label(body, line, "Card.TLabel").pack(anchor="w", pady=(SPACE, 0))
        self._label(body, summary(raid), "CardHint.TLabel").pack(anchor="w", pady=(SPACE, 0))
        if channel_off:
            channel = theme.display_text(raid.get("channel")) or "its channel"
            self._label(body, f"Not sent to WoW: {channel} is unticked in Settings.", "CardWarn.TLabel").pack(
                anchor="w", pady=(SPACE, 0))
        elif not send:
            self._label(body, "Not sent to WoW: switched off on this card.", "CardWarn.TLabel").pack(
                anchor="w", pady=(SPACE, 0))
        if art is not None:
            self.labels.append(art)
        for w in [self, body, top] + self.labels + self.checks:
            w.bind("<Enter>", lambda e: self._hover(True), add="+")
            w.bind("<Leave>", lambda e: self._hover(False), add="+")

    def release(self):
        """Let go of the card's Tk variable here, on the window's thread. Left to Python's clean-up it
        could be freed on the worker thread, which Tk doesn't allow."""
        self.send = None
        self.frames = self.labels = self.checks = []

    def _label(self, parent, text, style):
        lb = ttk.Label(parent, text=text, style=style)
        self.labels.append(lb)
        return lb

    def _hover(self, on):
        x, y = self.winfo_pointerxy()
        inside = self.winfo_rootx() <= x < self.winfo_rootx() + self.winfo_width() and \
            self.winfo_rooty() <= y < self.winfo_rooty() + self.winfo_height()
        on = on or inside
        for fr in self.frames:
            fr.configure(style="Hover.TFrame" if on else "Card.TFrame")
        for lb in self.labels + self.checks:
            base = lb.cget("style").replace("Hover", "")
            lb.configure(style=("Hover" + base) if on else base)


def confirm(root, title, text, yes="Remove", no="Cancel", extra=None):
    """A dark yes/no box. Cancel is the safe default (Enter and Esc both cancel unless Remove has focus)."""
    win = tk.Toplevel(root)
    win.withdraw()
    win.title(title)
    if root.winfo_viewable():
        win.transient(root)
    win.resizable(False, False)
    win.configure(background=C["card"])
    answer = [False]
    box = ttk.Frame(win, style="Card.TFrame", padding=SPACE * 6)
    box.pack(fill="both", expand=True)
    ttk.Label(box, text=title, style="CardTitle.TLabel").pack(anchor="w")
    ttk.Label(box, text=text, style="Card.TLabel", wraplength=380, justify="left").pack(
        anchor="w", pady=(SPACE * 2, SPACE * 6))
    row = ttk.Frame(box, style="Card.TFrame")
    row.pack(anchor="e")

    def done(v):
        answer[0] = v
        win.grab_release()
        win.destroy()
    if no is None:                      # a notice: one button
        ok = cancel = ttk.Button(row, text=yes, style="Accent.TButton", command=lambda: done(True))
    else:
        ok = ttk.Button(row, text=yes, command=lambda: done(True))
        cancel = ttk.Button(row, text=no, style="Accent.TButton", command=lambda: done(False))
    if extra:
        extra(box, row)
    ok.pack(side="left")
    if cancel is not ok:
        cancel.pack(side="left", padx=(SPACE * 2, 0))
    win.bind("<Escape>", lambda e: done(False))
    win.bind("<Return>", lambda e: done(win.focus_get() is ok))
    win.protocol("WM_DELETE_WINDOW", lambda: done(False))
    win.update_idletasks()
    if root.winfo_viewable():
        x = root.winfo_rootx() + (root.winfo_width() - win.winfo_reqwidth()) // 2
        y = root.winfo_rooty() + (root.winfo_height() - win.winfo_reqheight()) // 3
    else:                               # no main window (removing from Windows' Installed apps)
        x = (root.winfo_screenwidth() - win.winfo_reqwidth()) // 2
        y = (root.winfo_screenheight() - win.winfo_reqheight()) // 3
    win.geometry(f"+{x}+{y}")
    theme.dark_title_bar(win)
    win.deiconify()
    win.grab_set()
    cancel.focus_set()
    root.wait_window(win)
    return answer[0]


STEP_INDENT = 40


def remove_dialog(root, has_link):
    """Are you sure? (Cancel is the default.) With a tick box for the raids in WoW. Returns (yes, addon too)."""
    var = tk.BooleanVar(value=True)

    def tick(box, row):
        if has_link:
            ttk.Checkbutton(box, text="Also take the raids out of WoW (the YeahNahMateLink addon folder)",
                            variable=var, style="CardCheck.TCheckbutton").pack(anchor="w", before=row,
                                                                                 pady=(0, SPACE * 6))
    yes = confirm(root, "Remove Raid Link?",
                  "This takes the app off this PC, with its shortcuts, the API key, its settings and logs. "
                  "Yeah Nah Mate itself stays. You can install Raid Link again any time.",
                  yes="Remove", extra=tick)
    addon = bool(var.get()) and has_link
    return yes, addon


def finish_remove(places, keys, startup, link_folder):
    """Remove everything, then the program after the app closes. Returns the words for the last box."""
    log.info("Removing Raid Link%s.", " and the raids in WoW" if link_folder else "")
    left = appinstall.remove(places, keys, startup, link_folder)       # closes the log, then deletes it
    later = appinstall.can_remove_program_later(places)
    text = "Thanks for using it."
    if left:
        text = "These couldn't be removed; you can delete them yourself:\n" + "\n".join(left)
    elif appinstall.frozen() and not later:
        text = f"You can delete the program file yourself: {sys.executable}"
    return text


def notice(root, title, text):
    """A dark box with one OK button."""
    confirm(root, title, text, yes="OK", no=None)


def show_text(root, title, path):
    """A text file in a dark scrolling window (the licences)."""
    win = tk.Toplevel(root)
    win.title(title)
    win.configure(background=C["window"])
    win.geometry("760x560")
    t = tk.Text(win, wrap="word", bg=C["input"], fg=C["text2"], insertbackground=C["text"], relief="flat",
                padx=SPACE * 4, pady=SPACE * 4, font=("Consolas", 10))
    bar = ttk.Scrollbar(win, command=t.yview)
    t.configure(yscrollcommand=bar.set)
    bar.pack(side="right", fill="y")
    t.pack(fill="both", expand=True)
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            t.insert("1.0", f.read())
    except OSError as e:
        t.insert("1.0", str(e))
    t.configure(state="disabled")
    theme.dark_title_bar(win)


def run(store, keys, moved=None, background=False, just_installed=False, updated=False):
    """Open the window, unless it's already open: then bring that one to the front and stop.
    The built app run from anywhere but its installed place offers to install itself first."""
    places = appinstall.Places()
    if appinstall.frozen():
        if appinstall.is_installed_copy(places):
            appinstall.tidy_old(places)
            appupdate.tidy(places)
        elif not background and installer_window(places) != "run":
            return
    instance = winsys.SingleInstance()
    if not instance.first:
        if not background:          # Windows' own quiet start must not open the window
            instance.signal()
        instance.close()
        return
    App(store, keys, moved, instance=instance, background=background, places=places,
        just_installed=just_installed, updated=updated).run()


def _small_root(title):
    theme.windows_setup()
    root = tk.Tk()
    root.withdraw()
    root.title(title)
    root._fonts = theme.setup(root)       # keep the fonts alive: Tk drops them with the last reference
    theme.icon(root)
    return root


def app_running():
    """Is Raid Link open already? (Asks without taking the one-copy lock for long.)"""
    probe = winsys.SingleInstance()
    first = probe.first
    probe.close()
    return not first


def installer_window(places, test=None):
    """The downloaded app's first screen: install it, or run this copy as it is.
    Returns "run" to carry on here; anything else means stop (installed and started, or closed).
    test(root, install_button), if given, runs once the window is up (the tests drive it)."""
    have = appinstall.installed_version(places)
    root = _small_root("Install YNM Raid Link")
    result = [None]
    box = ttk.Frame(root, padding=SPACE * 8)
    box.pack(fill="both", expand=True)
    head = ttk.Frame(box)
    head.pack(fill="x", pady=(0, SPACE * 5))
    try:
        root._logo = tk.PhotoImage(file=os.path.join(theme.ASSETS, "crest48.png"))
        ttk.Label(head, image=root._logo).pack(side="left", padx=(0, SPACE * 4))
    except tk.TclError:
        pass
    names = ttk.Frame(head)
    names.pack(side="left")
    ttk.Label(names, text="YNM Raid Link", style="Title.TLabel").pack(anchor="w")
    ttk.Label(names, text=f"Version {raidlink.VERSION}", style="Hint.TLabel").pack(anchor="w")
    if have == raidlink.VERSION:
        text = (f"Raid Link {have} is already installed on this PC. Open it from the Start menu, or install this "
                "copy again over it.")
    elif have:
        text = (f"Raid Link {have} is installed on this PC. Install {raidlink.VERSION} in its place? Your "
                "settings, API key and raids stay as they are.")
    else:
        text = ("Install Raid Link on this PC? It goes in your own programs folder, with a Start menu shortcut. "
                "No admin needed. You can remove it any time: Settings > Remove Raid Link in the app, or "
                "Windows' Installed apps.")
    ttk.Label(box, text=text, style="Muted.TLabel", wraplength=460, justify="left").pack(
        anchor="w", pady=(0, SPACE * 4))
    lnk = os.path.join(places.desktop, appinstall.APP_NAME + ".lnk") if places.desktop else None
    desk = tk.BooleanVar(value=os.path.exists(lnk) if have and lnk else True)
    if places.desktop:
        ttk.Checkbutton(box, text="Put a shortcut on my desktop", variable=desk).pack(anchor="w")
    # 23 Dec (Zacslip): a message shown after the window opened pushed the buttons out of sight, so the
    # install was stuck. The buttons are packed first, at the bottom, so they always keep their room, and
    # the window grows to fit every message (fit, through say).
    row = ttk.Frame(box)
    row.pack(side="bottom", fill="x")
    msg = ttk.Label(box, text="", style="Bad.TLabel", wraplength=460, justify="left")
    msg.pack(anchor="w", pady=(SPACE * 3, SPACE * 3))

    def fit():
        root.update_idletasks()
        root.geometry(f"{max(560, root.winfo_reqwidth())}x{root.winfo_reqheight()}")

    def say(text, style="Bad.TLabel"):
        msg.configure(text=text, style=style)
        fit()

    def install():
        if app_running():
            say("Raid Link is open. Quit it first (right-click the crest by the clock and pick "
                "Quit, or close its window), then click Install again.")
            return
        say("Installing...", "Muted.TLabel")
        root.update()
        try:
            exe = appinstall.install(places, raidlink.VERSION, desktop=desk.get())
        except (OSError, ValueError) as e:
            log.exception("Install failed.")
            say(f"Couldn't install: {e}")
            return
        log.info("Installed %s at %s.", raidlink.VERSION, exe)
        try:
            import subprocess
            subprocess.Popen([exe, appinstall.JUST_INSTALLED], cwd=os.path.dirname(exe), close_fds=True)
        except OSError as e:
            say(f"Installed, but it didn't start ({e}). Open it from the Start menu.", "Warn.TLabel")
            return
        result[0] = "installed"
        root.destroy()

    def run_here():
        result[0] = "run"
        root.destroy()
    inst = ttk.Button(row, text="Install again" if have == raidlink.VERSION else "Install", style="Accent.TButton",
                      command=install)
    inst.pack(side="left")
    ttk.Button(row, text="Run without installing", command=run_here).pack(side="left", padx=(SPACE * 2, 0))
    root.bind("<Return>", lambda e: install())
    root.protocol("WM_DELETE_WINDOW", root.destroy)
    root.update_idletasks()
    w, h = max(560, root.winfo_reqwidth()), root.winfo_reqheight()
    root.geometry(f"{w}x{h}+{(root.winfo_screenwidth() - w) // 2}+{(root.winfo_screenheight() - h) // 3}")
    root.resizable(False, False)
    theme.dark_title_bar(root)
    root.deiconify()
    inst.focus_set()
    if test:
        root.after(50, lambda: test(root, inst))
    root.mainloop()
    return result[0]


def uninstall(store, keys):
    """Remove Raid Link from Windows' Installed apps (it runs the app with --uninstall)."""
    places = appinstall.Places()
    root = _small_root("Remove YNM Raid Link")
    instance = winsys.SingleInstance()
    try:
        if not instance.first:
            instance.signal()
            notice(root, "Raid Link is open", "Quit it first: right-click the crest by the clock and pick Quit, "
                   "or close its window. Then remove it again.")
            return
        ok, addon = remove_dialog(root, bool(store.folder and os.path.isdir(store.folder)))
        if ok:
            notice(root, "Raid Link is removed",
                   finish_remove(places, keys, winsys.Startup(), store.folder if addon else None))
            appinstall.remove_program_later(places)        # after the box: the app closes straight after
    finally:
        instance.close()
        root.destroy()


def finish_update():
    """The downloaded update (started with --update by the old copy): install over the old one once it has
    closed, then start the installed copy. Says what went wrong if it can't."""
    places = appinstall.Places()
    try:
        exe = appupdate.apply(places, raidlink.VERSION)
        log.info("Updated to %s.", raidlink.VERSION)
        import subprocess
        subprocess.Popen([exe, appupdate.UPDATED], cwd=os.path.dirname(exe), close_fds=True)
    except (OSError, ValueError) as e:
        log.warning("Update failed: %s", e)
        root = _small_root("YNM Raid Link")
        notice(root, "Raid Link couldn't update", f"{e}\n\nYou can download the new version from "
               f"{appupdate.RELEASES_PAGE} and install it from there.")
        root.destroy()


def selftest(out):
    """For the build: open the real window on throwaway folders, add a made-up raid through the worker,
    check WoW's file was written, close. Writes "ok" or what went wrong to `out`; True if ok."""
    import shutil
    import tempfile
    import traceback
    tmp = tempfile.mkdtemp(prefix="ynm-selftest-")
    rid = "1500000000000000001"
    event = {"id": rid, "title": "Self test", "startTime": int(time.time()) + 86400, "channelId":
             "700000000000000005", "channelName": "Test", "signUps": []}

    def get(url, **kw):
        return (200, event) if url.endswith(f"/events/{rid}") else (404, None)
    ok, text = False, ""
    try:
        import secret
        folder = os.path.join(tmp, "wow", raidlink.FOLDER)
        places = appinstall.Places(os.path.join(tmp, "prog"), os.path.join(tmp, "menu"), os.path.join(tmp, "desk"),
                                   r"Software\YNMRaidLinkSelfTest", os.path.join(tmp, "data"))
        app = App(raidlink.Store(folder), secret.Keys(secret.MemoryVault()), autostart=False, getter=get,
                  settings=settings_mod.Settings(os.path.join(tmp, "settings.json")),
                  startup=winsys.Startup(r"Software\YNMRaidLinkSelfTest\Run"), places=places)
        app.root.withdraw()
        assert os.path.isfile(os.path.join(theme.ASSETS, "crest.ico")), "assets missing"
        app.link._in()
        app.link.insert(0, f"https://raid-helper.xyz/event/{rid}")
        app.add_raid()
        end = time.time() + 20
        while time.time() < end and (app.worker.busy or "Added" not in app.status.cget("text")):
            app.root.update()
            time.sleep(0.02)
        data = os.path.join(folder, "Data.lua")
        assert os.path.isfile(data) and rid in open(data, encoding="utf-8").read(), "Data.lua not written"
        for page in list(app.pages):
            app.show_page(page)
            app.root.update()
        app.quit()
        ok, text = True, "ok"
    except Exception:
        text = traceback.format_exc()
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    with open(out, "w", encoding="utf-8") as f:
        f.write(text + "\n")
    return ok
