"""YNM Raid Link: brings a guild's Raid-Helper raids (Discord) into Yeah Nah Mate.

WoW addons can't reach the internet, so this small app on one guildie's PC reads Raid-Helper and
writes the raids into a tiny data-only addon, AddOns/YeahNahMateLink/Data.lua. Yeah Nah Mate reads it
at log-in or /reload and shows the teams on Raids > Teams.

    python tools/raidlink/raidlink.py                 the window: paste a raid's Web View link, Get
    python tools/raidlink/raidlink.py add <link>      the same without the window
    python tools/raidlink/raidlink.py refresh         read every saved raid again
    python tools/raidlink/raidlink.py list            what's saved
    python tools/raidlink/raidlink.py remove <id>     forget one raid

A raid's Web View link is the "Web View" button on its Raid-Helper post in Discord, like
https://raid-helper.xyz/event/1234567890123456789. A pasted link uses Raid-Helper's public reads (no
API key). The first time, WoW needs a full restart to see the new addon; after that
/reload picks up new data.

What it reads (public, no key):
    GET https://raid-helper.xyz/api/v4/events/<id>   the raid: title, time, leader, sign-ups
    GET https://raid-helper.xyz/api/v4/comps/<id>    its comp: who's in which group (may not exist)

Data.lua is written by lua_value() only: every text is an escaped Lua string, so a Discord name can't
put code into the file. It's written to a temp file and swapped in, so WoW never reads half a file.

The API key (optional, from a Discord admin's /apikey) lets the app find every raid by itself:
    GET https://raid-helper.xyz/api/v4/servers/<server>/events   (key in the Authorization header,
        StartTimeFilter header = only raids still to come; answers {postedEvents: [...]})
Documented at https://raid-helper.xyz/documentation/api (the page is drawn by script: read it in a
browser). The server number comes from a raid already saved. Each raid found is then read like a pasted link.
    python tools/raidlink/raidlink.py find            every coming raid (needs the key)
    python tools/raidlink/raidlink.py watch           read again every 30 minutes (find with the key)

The window does the same: while it's open it reads Discord again every 30 minutes. WoW only reads the
data at log-in or /reload, so in game click Reload to share (Raids tab) to send the new list out.
    python tools/raidlink/raidlink.py key             is one saved?
    python tools/raidlink/raidlink.py key set         paste it (typed in hidden, never on the command line)
    python tools/raidlink/raidlink.py key clear       delete it
It's kept in Windows Credential Manager (secret.py), never in a file, the AddOns folder, the repo,
Data.lua, raids.json or the log. A key saved by older versions in %APPDATA%/YNMRaidLink/key.txt is moved
in on start and the file deleted. The key can change raids on the server, so this app only ever READS:
every request goes through request(), which refuses anything but GET, and the key is only ever sent
to raid-helper.xyz.

The log (applog.py): %LOCALAPPDATA%/YNMRaidLink/logs, 7 days kept, key scrubbed, no sign-up names.
When Raid-Helper can't be reached, timed reads try again sooner (RETRY), never more often than once a
minute, then go back to the normal timer once it answers.
"""
import http.client
import json
import os
import re
import socket
import ssl
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "tools"))
sys.path.insert(0, HERE)

import applog  # noqa: E402
import secret  # noqa: E402

log = applog.get()

API = "https://raid-helper.xyz/api/v4"
USER_AGENT = "YeahNahMate-RaidLink/1"
FOLDER = "YeahNahMateLink"
INTERFACE = "16001"          # the same as YeahNahMate.toc
DATA_VERSION = 1
MAX_RAIDS = 12
MAX_TEXT = 80                # longest name or title kept

TOC = f"""## Interface: {INTERFACE}
## Title: Yeah Nah Mate Link
## Notes: Raid-Helper raids for Yeah Nah Mate, written by the YNM Raid Link app on this PC.
## Author: zacslip
## X-License: MIT

Data.lua
"""

###################################################################################################
# Reading a link


def raid_id(text):
    """The raid's number from a Web View or Comp link, or a bare number; None if there isn't one."""
    if not isinstance(text, str):
        return None
    text = text.strip()
    m = re.search(r"raid-helper\.(?:xyz|dev)/(?:event|raidplan|events|comp|comps)/(\d{15,22})", text)
    if m:
        return m.group(1)
    if re.fullmatch(r"\d{15,22}", text):
        return text
    return None


API_HOST = "raid-helper.xyz"


EXTRA_HEADERS = {"StartTimeFilter", "EndTimeFilter", "Page"}     # Raid-Helper's list filters


def request(url, key=None, extra=None):
    """The only way this app builds a request: GET only, and the key only to Raid-Helper."""
    parts = urllib.parse.urlsplit(url)
    if parts.scheme != "https" or parts.hostname != API_HOST:
        raise ValueError(f"not a Raid-Helper address: {url}")
    headers = {"User-Agent": USER_AGENT, "Accept": "application/json"}
    for k, v in (extra or {}).items():
        if k not in EXTRA_HEADERS:
            raise ValueError(f"not a list filter: {k}")
        headers[k] = str(int(v))
    if key:
        headers["Authorization"] = key
    req = urllib.request.Request(url, headers=headers, method="GET")
    if req.get_method() != "GET":          # belt and braces: this app never changes anything
        raise ValueError("YNM Raid Link only reads")
    return req


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    """Never follow a redirect: Python would send the Authorization header (the key) on to wherever
    the redirect points, any host, even plain http. Raid-Helper's API doesn't redirect, so a redirect
    comes back as an error (its 3xx status) instead."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


# Certificates always checked against Windows' trusted list, host name included (the default context).
_OPENER = urllib.request.build_opener(_NoRedirect, urllib.request.HTTPSHandler(context=ssl.create_default_context()))


class NetError(ValueError):
    """Raid-Helper couldn't be reached, or said it's busy or broken: a plain message, and a sign for
    the timer to try again sooner."""


def plain(err):
    """A network problem in plain words, with what to do about it."""
    reason = getattr(err, "reason", None) if isinstance(err, urllib.error.URLError) else err
    if isinstance(reason, ssl.SSLCertVerificationError):
        return ("Couldn't check Raid-Helper's security certificate. Make sure this PC's date and time are "
                "right; some antivirus programs and work networks also get in the way.")
    if isinstance(reason, ssl.SSLError):
        return "Couldn't make a secure connection to Raid-Helper. Try again later."
    if isinstance(reason, TimeoutError):
        return "Raid-Helper took too long to answer."
    if isinstance(reason, socket.gaierror):
        return "Couldn't reach Raid-Helper. Check the internet connection."
    if isinstance(reason, (ConnectionError, http.client.HTTPException)):
        return "The connection to Raid-Helper dropped."
    return "Couldn't reach Raid-Helper. Check the internet connection."


def get_json(url, opener=None, key=None, extra=None):
    """(status, data): data is the JSON, or None for a 404 / not JSON. NetError if there's no answer."""
    req = request(url, key, extra)
    try:
        with (opener or _OPENER.open)(req, timeout=20) as r:
            body = r.read()
            status = r.status
    except urllib.error.HTTPError as e:
        e.close()
        return e.code, None
    except (OSError, http.client.HTTPException) as e:      # URLError, timeouts, dropped connections
        raise NetError(plain(e)) from None
    try:
        return status, json.loads(body.decode("utf-8"))
    except ValueError:
        return status, None


def fetch(rid, getter=get_json):
    """The raid and its comp from Raid-Helper. Raises ValueError with a plain reason if it can't."""
    status, event = getter(f"{API}/events/{rid}")
    if status == 429:
        raise NetError("Raid-Helper asked us to slow down. The app will try again later.")
    if status >= 500:
        raise NetError("Raid-Helper is having trouble right now. The app will try again later.")
    if status == 404 or not isinstance(event, dict) or event.get("status") == "failed":
        raise ValueError("Raid-Helper doesn't know that raid. Copy the Web View link from the raid's post.")
    if status != 200:
        raise ValueError(f"Raid-Helper answered {status}. Try again in a minute.")
    status, comp = getter(f"{API}/comps/{rid}")
    if status != 200 or not isinstance(comp, dict):
        comp = None
    return event, comp


###################################################################################################
# Raid-Helper's data -> ours (only what the addon uses)


def _text(v):
    if v is None:
        return ""
    s = str(v).strip()
    return s[:MAX_TEXT]


def _int(v):
    try:
        n = int(v)
    except (TypeError, ValueError):
        return 0
    return n if 0 <= n < 2 ** 40 else 0


MAX_DESC = 400              # the description: first this many letters

# Discord's own tokens (mentions, channels, custom emoji, timestamps) and markdown, for plain text.
_TOKENS = re.compile(r"<(?:@[!&]?\d+|#\d+|a?:\w+:\d+|t:\d+(?::\w)?)>")
_LINK = re.compile(r"\[([^\]]*)\]\((?:[^)]*)\)")
_MARKS = re.compile(r"\*\*|__|~~|`|\|\|")
_HEAD = re.compile(r"^\s*(?:#{1,3}|-#|>{1,3})\s+")
_SAME = {"\u2018": "'", "\u2019": "'", "\u201c": '"', "\u201d": '"', "\u2013": "-", "\u2014": "-",
         "\u2026": "...", "\u2022": "-", "\u00a0": " "}


def plain_text(v, limit=MAX_DESC):
    """A Discord post's description as plain text WoW can show: Discord's tokens and markdown taken out,
    emoji and other letters the game's font lacks dropped (only Latin-1 is kept), | (WoW's escape)
    made /, one blank line at most, cut at a word with ... past `limit`."""
    if not isinstance(v, str):
        return ""
    v = _LINK.sub(r"\1", _TOKENS.sub("", v))
    lines, blank = [], False
    for line in v.replace("\r", "").split("\n"):
        line = _MARKS.sub("", _HEAD.sub("", line))
        line = "".join(_SAME.get(ch, ch) for ch in line)
        line = "".join(ch for ch in line if 32 <= ord(ch) < 127 or 160 < ord(ch) <= 255).replace("|", "/")
        line = re.sub(r"^\s*\*\s+", "- ", line).replace("*", "")      # a * bullet, then *italics*
        line = re.sub(r"\s+", " ", line).strip()
        if not line:
            blank = bool(lines)
            continue
        if blank:
            lines.append("")
        lines.append(line)
        blank = False
    text = "\n".join(lines)
    if len(text) > limit:
        cut = text[:limit].rsplit(" ", 1)[0].rstrip(" ,.;:-\n")
        text = cut + "..."
    return text


def raid_from(event, comp, now=None):
    """One raid as the addon reads it. Discord ids stay text: they're too big for Lua numbers."""
    signups = []
    for s in event.get("signUps") or []:
        if not isinstance(s, dict):
            continue
        signups.append({
            "u": _text(s.get("userId")), "n": _text(s.get("name")),
            "c": _text(s.get("className")), "s": _text(s.get("specName")),
            "r": _text(s.get("roleName")), "st": _text(s.get("status")),
            "p": _int(s.get("position")),
        })
    slots = []
    for s in (comp or {}).get("slots") or []:
        if not isinstance(s, dict) or not _int(s.get("groupNumber")):
            continue
        slots.append({
            "u": _text(s.get("userId")), "n": _text(s.get("name")),
            "c": _text(s.get("className")), "s": _text(s.get("specName")),
            "g": _int(s.get("groupNumber")), "o": _int(s.get("slotNumber")),
        })
    slots.sort(key=lambda s: (s["g"], s["o"]))
    return {
        "id": _text(event.get("id")),
        "server": _text(event.get("serverId")),
        "title": _text(event.get("displayTitle") or event.get("title")),
        "start": _int(event.get("startTime")),
        "leader": _text(event.get("leaderName")),
        "channel": _text(event.get("channelName")),
        "desc": plain_text(event.get("description")),
        "chan": _text(event.get("channelId")),       # with server and id: a link to the Discord post
        "updated": _int(event.get("lastUpdated")),
        "read": int(now if now is not None else time.time()),
        "hasComp": comp is not None,
        "signups": signups,
        "slots": slots,
    }


###################################################################################################
# Writing Lua safely


def lua_string(s):
    """A Lua 5.1 string literal for any text: quotes, backslashes and control characters escaped."""
    out = ['"']
    for ch in s:
        o = ord(ch)
        if ch == "\\":
            out.append("\\\\")
        elif ch == '"':
            out.append('\\"')
        elif o < 32 or o == 127:
            out.append("\\%03d" % o)
        else:
            out.append(ch)
    out.append('"')
    return "".join(out)


_KEY = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
_LUA_WORDS = {"and", "break", "do", "else", "elseif", "end", "false", "for", "function", "if", "in",
              "local", "nil", "not", "or", "repeat", "return", "then", "true", "until", "while"}


def lua_value(v, indent=""):
    """Lua source for a value made of dicts, lists, text, whole numbers and booleans. Anything else
    is refused, so nothing but data can ever be written."""
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, str):
        return lua_string(v)
    inner = indent + "  "
    if isinstance(v, list):
        if not v:
            return "{}"
        return "{\n" + "".join(f"{inner}{lua_value(x, inner)},\n" for x in v) + indent + "}"
    if isinstance(v, dict):
        if not v:
            return "{}"
        parts = []
        for k, x in v.items():
            if not (isinstance(k, str) and _KEY.fullmatch(k) and k not in _LUA_WORDS):
                raise ValueError(f"not a plain key: {k!r}")
            parts.append(f"{inner}{k} = {lua_value(x, inner)},\n")
        return "{\n" + "".join(parts) + indent + "}"
    raise ValueError(f"can't write {type(v).__name__} to Lua")


def data_lua(raids, now=None):
    data = {"v": DATA_VERSION, "at": int(now if now is not None else time.time()), "raids": raids}
    return ("-- Written by YNM Raid Link (tools/raidlink in the Yeah Nah Mate repo). Don't edit: it's\n"
            "-- replaced each time the app reads Raid-Helper.\n"
            "YeahNahMateLinkData = " + lua_value(data) + "\n")


###################################################################################################
# The addon folder


def addons_folder():
    from install import wow_folder
    return os.path.join(wow_folder(), "Interface", "AddOns")


class Store:
    """The saved raids (raids.json beside Data.lua) and writing them out for the addon."""

    def __init__(self, folder):
        self.folder = folder
        self.path = os.path.join(folder, "raids.json")

    def load(self):
        try:
            with open(self.path, encoding="utf-8") as f:
                raids = json.load(f)
            return [r for r in raids if isinstance(r, dict) and r.get("id")]
        except (OSError, ValueError):
            return []

    def install(self):
        """Make the folder and its .toc (first run). True if it was new: WoW needs a full restart."""
        new = not os.path.isfile(os.path.join(self.folder, f"{FOLDER}.toc"))
        os.makedirs(self.folder, exist_ok=True)
        _write(os.path.join(self.folder, f"{FOLDER}.toc"), TOC)
        return new

    def save(self, raids, now=None):
        raids = sorted(raids, key=lambda r: r.get("start", 0))[-MAX_RAIDS:]
        self.install()
        _write(self.path, json.dumps(raids, ensure_ascii=False, indent=1))
        _write(os.path.join(self.folder, "Data.lua"), data_lua(raids, now))
        return raids


def _write(path, text):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    os.replace(tmp, path)


###################################################################################################
# The API key: Windows Credential Manager (secret.py)


def old_key_file():
    """Where versions before 14 Dec 2026 kept the key in plain text; moved in by make_keys()."""
    base = os.environ.get("APPDATA") or os.path.expanduser("~")
    return os.path.join(base, "YNMRaidLink", "key.txt")


def make_keys(vault=None, old_file=None):
    """The key store, with the log told to hide the key, and any old key file moved in.
    Returns (keys, what happened to an old key file, or None)."""
    if vault is None:
        try:
            vault = secret.WindowsVault()
        except OSError:
            vault = secret.MemoryVault()        # not Windows: nothing is kept
            log.warning("Not on Windows: a key can't be kept between runs.")
    keys = secret.Keys(vault, on_change=applog.hide)
    applog.hide(keys.load())
    try:
        moved = keys.move_from_file(old_file or old_key_file())
    except (OSError, ValueError) as e:
        moved = f"The old key file couldn't be moved ({e}); it was left alone."
    if moved:
        log.info(moved)
    return keys, moved


def add(store, link, getter=get_json, now=None):
    """Read one raid and save it (replacing an older copy). Returns the raid."""
    rid = raid_id(link)
    if not rid:
        raise ValueError("That isn't a Raid-Helper link. Use the raid's Web View link.")
    event, comp = fetch(rid, getter)
    raid = raid_from(event, comp, now)
    raids = [r for r in store.load() if r["id"] != raid["id"]] + [raid]
    store.save(raids, now)
    log.info("Got raid %s (%s).", raid["id"], raid["title"])
    return raid


def refresh(store, getter=get_json, now=None):
    """Read every saved raid again. Returns (raids, problems)."""
    raids, problems = [], []
    for old in store.load():
        try:
            event, comp = fetch(old["id"], getter)
            raids.append(raid_from(event, comp, now))
        except (ValueError, OSError) as e:
            raids.append(old)
            problems.append(f"{old.get('title') or old['id']}: {e}")
    store.save(raids, now)
    log.info("Read %d saved raids again, %d problems.", len(raids), len(problems))
    return raids, problems


PAST = 3 * 3600                 # a raid is still found this long after its start time
# A raid found is kept this long after its start (13 Dec): the guild's addons link raid records to it
# (a record can link days later), the same as the addon keeps a shared copy (RaidTeams KEEP).
KEEP_PAST = 2 * 86400


def _listed(data):
    """The raids in Raid-Helper's server list: {pages, currentPage, eventsOverall, eventsTransmitted,
    postedEvents: [{id, channelId, title, startTime, ...}]} (raid-helper.xyz/documentation/api)."""
    events = data.get("postedEvents") if isinstance(data, dict) else None
    if not isinstance(events, list):
        return None
    return [e for e in events if isinstance(e, dict) and raid_id(str(e.get("id", "")))]


def find_raids(store, key, getter=get_json, now=None):
    """With the API key: every coming raid on the Discord server, read and saved like a pasted link.
    The server comes from a raid already saved. Returns (raids, problems)."""
    now = int(now if now is not None else time.time())
    if not key:
        raise ValueError("No API key saved yet.")
    saved = store.load()
    server = next((r.get("server") for r in saved if re.fullmatch(r"\d{15,22}", r.get("server") or "")), None)
    if not server:
        raise ValueError("Get one raid by its Web View link first, so the app knows your Discord server.")
    url = f"{API}/servers/{server}/events"
    # Only raids still to come (or under way): Raid-Helper filters by start time itself.
    status, data = getter(url, key=key, extra={"StartTimeFilter": now - PAST})
    if status in (401, 403):
        raise ValueError("Raid-Helper didn't accept the key. Ask the admin for a new one.")
    listed = _listed(data) if status == 200 else None
    if listed is None:
        raise ValueError(f"Raid-Helper's raid list didn't come back right ({status}). Try again later.")
    keep = {r["id"]: r for r in saved if r.get("start", 0) + KEEP_PAST >= now}
    problems = []
    for e in listed:
        rid = str(e["id"])
        start = _int(e.get("startTime"))
        if start and start + PAST < now:
            continue
        try:
            ev, comp = fetch(rid, getter)
            keep[rid] = raid_from(ev, comp, now)
        except (ValueError, OSError) as err:
            problems.append(f"{_text(e.get('title')) or rid}: {err}")
    raids = sorted(keep.values(), key=lambda r: r.get("start", 0))[:MAX_RAIDS]
    store.save(raids, now)
    log.info("Found %d coming raids on the server, %d problems.", len(raids), len(problems))
    return raids, problems


EVERY = 30 * 60                 # the window and `watch` read Discord again this often (Zacslip, 10 Dec)
# When Raid-Helper couldn't be reached: try again after 1, 2, 5, then every 10 minutes (never longer than
# the normal timer), and back to the normal timer once it answers. Never more often than once a minute.
RETRY = (60, 120, 300, 600)


def next_wait(every, fails):
    """Seconds until the next timed read. None = no timer (only when the user asks)."""
    if not every:
        return None
    if fails <= 0:
        return every
    return min(RETRY[min(fails, len(RETRY)) - 1], every)


# Zacslip 14 Dec: "sooner. but after a few goes it should come up with some error text."
WARN_AFTER = 3                  # tries in a row with no answer (about 8 minutes) before the error text


class Retry:
    """Counts timed reads in a row that Raid-Helper didn't answer, for the timer and the error text."""

    def __init__(self):
        self.fails = 0
        self.since = None           # when the first unanswered read in this run was

    def done(self, reached, now=None):
        now = time.time() if now is None else now
        if reached:
            if self.fails >= WARN_AFTER:
                log.info("Raid-Helper answers again.")
            self.fails, self.since = 0, None
            return
        self.fails += 1
        self.since = self.since or now
        if self.fails == WARN_AFTER:
            log.warning("Raid-Helper hasn't answered %d times in a row.", self.fails)

    def wait(self, every):
        return next_wait(every, self.fails)

    def error(self):
        """The error text once it's been a few tries, else None."""
        if self.fails < WARN_AFTER:
            return None
        return (f"Raid-Helper hasn't answered since {clock(self.since)} ({self.fails} tries). The raids in WoW "
                "may be out of date. Check this PC's internet connection; if that's fine, Raid-Helper may be "
                "down for a while. The app keeps trying every 10 minutes by itself.")


class _Counted:
    """Wraps a getter to tell whether Raid-Helper really answered at least once."""

    def __init__(self, getter):
        self.getter, self.calls, self.answered = getter, 0, 0

    def __call__(self, url, **kw):
        self.calls += 1
        status, data = self.getter(url, **kw)       # NetError passes through: no answer
        if status != 429 and status < 500:
            self.answered += 1
        return status, data


def read_all(store, key, getter=get_json, now=None):
    """One timed read: every coming raid with the key (new raids come, old ones go), else every saved
    raid again. A key that fails falls back to reading the saved raids. Returns (raids, problems)."""
    if key:
        try:
            return find_raids(store, key, getter, now)
        except (ValueError, OSError) as e:
            raids, problems = refresh(store, getter, now)
            return raids, [f"Find all raids: {e}"] + problems
    return refresh(store, getter, now)


def timed_read(store, key, getter=get_json, now=None):
    """read_all for the timer: (raids, problems, reached). reached is False when Raid-Helper didn't answer
    at all (no internet, down, busy), so the timer tries again sooner."""
    counted = _Counted(getter)
    raids, problems = read_all(store, key, counted, now)
    reached = counted.calls == 0 or counted.answered > 0
    for p in problems:
        log.warning("Problem: %s", p)
    if not reached:
        log.warning("Raid-Helper didn't answer this time.")
    return raids, problems, reached


def clock(t):
    return time.strftime("%I:%M %p", time.localtime(t)).lstrip("0")


def watch(store, keys, every=EVERY, sleep=time.sleep, rounds=None, getter=get_json, out=print):
    """Read Discord now and then every `every` seconds, without the window (Ctrl+C stops it)."""
    done = 0
    retry = Retry()
    while rounds is None or done < rounds:
        raids, problems, reached = timed_read(store, keys.load(), getter)
        retry.done(reached)
        wait = retry.wait(every)
        now = time.time()
        if reached:
            out(f"{clock(now)}: {len(raids)} raids read. Next read {clock(now + wait)}. In game: Reload to share.")
        else:
            out(retry.error() or f"{clock(now)}: Raid-Helper didn't answer. Trying again at {clock(now + wait)}.")
        for p in problems:
            out("Problem: " + p)
        done += 1
        if rounds is None or done < rounds:
            sleep(wait)


def remove(store, rid):
    raids = store.load()
    left = [r for r in raids if r["id"] != rid]
    store.save(left)
    return len(left) < len(raids)


def describe(r):
    when = time.strftime("%a %d %b %I:%M %p", time.localtime(r["start"])) if r.get("start") else "?"
    groups = sorted({s["g"] for s in r.get("slots", [])})
    comp = f"{len(r.get('slots', []))} in groups {', '.join(map(str, groups))}" if groups else "no comp yet"
    return f"{when}  {r.get('title') or r['id']}  ({len(r.get('signups', []))} signed up, {comp})"


###################################################################################################
# The window


def window(store, keys, moved=None):
    import queue
    import threading
    import tkinter as tk
    from tkinter import ttk

    root = tk.Tk()
    root.title("YNM Raid Link")
    root.geometry("720x460")
    frm = ttk.Frame(root, padding=10)
    frm.pack(fill="both", expand=True)

    ttk.Label(frm, text="Paste a raid's Web View link from its Raid-Helper post in Discord:").pack(anchor="w")
    row = ttk.Frame(frm)
    row.pack(fill="x", pady=(4, 8))
    link = ttk.Entry(row)
    link.pack(side="left", fill="x", expand=True)
    listbox = tk.Listbox(frm, height=10)
    status = ttk.Label(frm, text="", wraplength=680, justify="left")
    shown = []

    def show(msg=""):
        shown.clear()
        listbox.delete(0, "end")
        for r in store.load():
            shown.append(r["id"])
            listbox.insert("end", describe(r))
        status.config(text=msg)

    def busy(msg):
        status.config(text=msg)
        root.update_idletasks()

    def on_get(_=None):
        busy("Reading Raid-Helper...")
        new = not os.path.isfile(os.path.join(store.folder, f"{FOLDER}.toc"))
        try:
            r = add(store, link.get())
        except (ValueError, OSError) as e:
            show(f"Couldn't read it: {e}")
            return
        link.delete(0, "end")
        after = "Restart WoW fully (first time only)" if new else "In game type /reload"
        show(f"Got {r['title']}. {after}, then open Raids > Teams.")

    def on_refresh():
        busy("Reading every raid again...")
        _, problems = refresh(store)
        show(("Problems: " + "; ".join(problems)) if problems else "All raids read again. In game type /reload.")

    def on_find():
        busy("Asking Raid-Helper for every coming raid...")
        try:
            raids, problems = find_raids(store, keys.load())
        except (ValueError, OSError) as e:
            show(f"Couldn't find raids: {e}")
            return
        msg = f"{len(raids)} raids. In game type /reload."
        show(msg + ((" Problems: " + "; ".join(problems)) if problems else ""))

    def on_remove():
        sel = listbox.curselection()
        if sel:
            remove(store, shown[sel[0]])
            show("Removed. In game type /reload.")

    ttk.Button(row, text="Get", command=on_get).pack(side="left", padx=(6, 0))
    link.bind("<Return>", on_get)
    listbox.pack(fill="both", expand=True)
    btns = ttk.Frame(frm)
    btns.pack(fill="x", pady=6)
    ttk.Button(btns, text="Read all again", command=on_refresh).pack(side="left")
    ttk.Button(btns, text="Remove", command=on_remove).pack(side="left", padx=6)
    ttk.Button(btns, text="Find all raids (needs the key)", command=on_find).pack(side="left")
    status.pack(anchor="w")

    # The API key box: hidden while typed, kept only on this PC.
    keyBox = ttk.LabelFrame(frm, text="Raid-Helper API key (optional, from a Discord admin's /apikey)",
                            padding=6)
    keyBox.pack(fill="x", pady=(10, 0))
    krow = ttk.Frame(keyBox)
    krow.pack(fill="x")
    keyEntry = ttk.Entry(krow, show="*")
    keyEntry.pack(side="left", fill="x", expand=True)
    keyStatus = ttk.Label(keyBox, text=keys.describe(), wraplength=680, justify="left")

    def on_key_save(_=None):
        try:
            keys.save(keyEntry.get())
        except (ValueError, OSError) as e:
            keyStatus.config(text=str(e))
            return
        keyEntry.delete(0, "end")
        log.info("API key saved.")
        keyStatus.config(text=keys.describe() + " Kept in Windows Credential Manager on this PC. "
                                                "You can delete the message it came in now.")

    def on_key_clear():
        keyEntry.delete(0, "end")
        try:
            gone = keys.clear()
        except OSError as e:
            keyStatus.config(text=str(e))
            return
        if gone:
            log.info("API key deleted.")
        keyStatus.config(text="Key deleted from this PC." if gone else keys.describe())

    ttk.Button(krow, text="Save key", command=on_key_save).pack(side="left", padx=(6, 0))
    ttk.Button(krow, text="Delete key", command=on_key_clear).pack(side="left", padx=(6, 0))
    keyEntry.bind("<Return>", on_key_save)
    keyStatus.pack(anchor="w", pady=(4, 0))

    # Every 30 minutes while the window is open: read Discord again on a worker thread (the window
    # stays usable), then show it here. WoW still needs Reload to share to pick it up. When Raid-Helper
    # doesn't answer, the next read comes sooner (next_wait).
    timed = ttk.Label(frm, text="", wraplength=680, justify="left")
    timed.pack(anchor="w", pady=(8, 0))
    results = queue.Queue()
    retry = Retry()

    def start_read():
        def work():
            try:
                results.put(timed_read(store, keys.load()))
            except Exception:               # never let the timer die
                log.exception("The timed read failed.")
                results.put(([], ["Something went wrong reading Raid-Helper. It's in the log."], False))
        threading.Thread(target=work, daemon=True).start()
        timed.config(text="Reading Discord again...")

    def poll():
        try:
            raids, problems, reached = results.get_nowait()
        except queue.Empty:
            pass
        else:
            retry.done(reached)
            wait = retry.wait(EVERY)
            now = time.time()
            show(("Problems: " + "; ".join(dict.fromkeys(problems))) if problems else "")
            if reached:
                timed.config(text=f"Read Discord at {clock(now)} ({len(raids)} raids). Next read "
                                  f"{clock(now + wait)}. In game: click Reload to share on the Raids tab.")
            else:
                timed.config(text=retry.error() or
                             f"Raid-Helper didn't answer at {clock(now)}. Trying again at {clock(now + wait)}.")
            root.after(wait * 1000, start_read)
        root.after(500, poll)

    show(moved or f"Saving to {store.folder}")
    link.focus()
    # Started from another program, Windows opens it behind what's in front: lift it on top for a moment.
    root.lift()
    root.attributes("-topmost", True)
    root.after(800, lambda: root.attributes("-topmost", False))
    root.focus_force()
    root.after(1000, start_read)
    root.after(500, poll)
    root.mainloop()


def key_command(argv, keys):
    sub = argv[1] if len(argv) > 1 else ""
    if sub == "set":
        import getpass
        keys.save(getpass.getpass("Paste the key (it won't show): "))
        log.info("API key saved.")
        print(keys.describe() + " Kept in Windows Credential Manager on this PC.")
    elif sub == "clear":
        gone = keys.clear()
        if gone:
            log.info("API key deleted.")
        print("Key deleted from this PC." if gone else "No key saved.")
    else:
        print(keys.describe())


def main(argv):
    applog.setup()
    keys, moved = make_keys()
    if moved:
        print(moved)
    if argv and argv[0] == "key":
        try:
            key_command(argv, keys)
        except (ValueError, OSError) as e:
            sys.exit(str(e))
        return
    store = Store(os.path.join(addons_folder(), FOLDER))
    if not os.path.isdir(os.path.dirname(store.folder)):
        sys.exit(f"WoW Forever's AddOns folder isn't at {os.path.dirname(store.folder)}.\n"
                 "Set WOW_FOREVER or tools/wow_path.txt (see tools/install.py).")
    cmd = argv[0] if argv else ""
    try:
        if cmd == "add" and len(argv) > 1:
            print("Got: " + describe(add(store, argv[1])))
        elif cmd == "refresh":
            raids, problems = refresh(store)
            for r in raids:
                print(describe(r))
            for p in problems:
                print("Problem: " + p)
        elif cmd == "find":
            raids, problems = find_raids(store, keys.load())
            for r in raids:
                print(describe(r))
            for p in problems:
                print("Problem: " + p)
        elif cmd == "watch":
            watch(store, keys)
        elif cmd == "list":
            for r in store.load():
                print(r["id"], describe(r))
        elif cmd == "remove" and len(argv) > 1:
            print("Removed." if remove(store, argv[1]) else "Not saved.")
        elif cmd == "":
            window(store, keys, moved)
        else:
            print(__doc__)
    except ValueError as e:
        sys.exit(str(e))


if __name__ == "__main__":
    main(sys.argv[1:])
