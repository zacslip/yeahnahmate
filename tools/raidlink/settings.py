"""YNM Raid Link's settings: %LOCALAPPDATA%/YNMRaidLink/settings.json, on this PC only.

Never the API key (that's in Windows Credential Manager, secret.py). Read with care: a file that's
missing, broken or from a newer version gives the defaults for anything it can't use, and is never
trusted beyond the plain values below. Written whole to a temp file and swapped in.

    channels      {channel id: channel name} for every Discord channel raids have been seen in
    channels_off  [channel id] the user unticked: raids from these don't go to WoW. A channel not in
                  this list is on, so a new raid channel comes in by itself (Zacslip 14 Dec: keep the US raids)
    raids_off     [raid id] single raids the user switched off ("Send to WoW" on its card). A raid goes to
                  WoW only if its channel is ticked AND it isn't switched off.
    every         seconds between reads: 1800, 3600 or 7200 (Zacslip 14 Dec: 30 min, 1 hour, 2 hours)
    tray          true = closing or minimising the window keeps the app running in the system tray (off by default)
    wow           WoW Forever's game folder (the _forever_ folder), found by wowfind or picked by the user;
                  only a hint: it's checked again (wowfind.check) every time it's used
    welcomed      true once the first-run setup page has been finished
    updates       seconds between checks for a new Raid Link: 86400 (daily, default), 604800 (weekly), 0 (never)
    update_checked when it last checked (Unix time), so a daily check doesn't run on every start
Start with Windows isn't kept here: Windows' own Run list is the truth (winsys.Startup).
"""
import json
import os
import re
import time

VERSION = 1
SNOWFLAKE = re.compile(r"\d{15,22}")
MAX_CHANNELS = 200
MAX_RAIDS_OFF = 200
MAX_NAME = 100
MAX_PATH = 400
EVERY_CHOICES = (1800, 3600, 7200)
EVERY_DEFAULT = 1800
UPDATES_CHOICES = (86400, 604800, 0)        # appupdate.EVERY_CHOICES
UPDATES_DEFAULT = 86400


def folder():
    base = os.environ.get("LOCALAPPDATA") or os.path.expanduser("~")
    return os.path.join(base, "YNMRaidLink")


class Settings:
    def __init__(self, path=None):
        self.path = path or os.path.join(folder(), "settings.json")
        self.channels = {}
        self.channels_off = set()
        self.raids_off = set()
        self.every = EVERY_DEFAULT
        self.tray = False
        self.wow = ""
        self.welcomed = False
        self.updates = UPDATES_DEFAULT
        self.update_checked = 0
        self.load()

    def load(self):
        try:
            with open(self.path, encoding="utf-8") as f:
                data = json.load(f)
        except (OSError, ValueError):
            data = {}
        if not isinstance(data, dict):
            data = {}
        ch = data.get("channels")
        self.channels = {}
        if isinstance(ch, dict):
            for k, v in list(ch.items())[:MAX_CHANNELS]:
                if isinstance(k, str) and SNOWFLAKE.fullmatch(k):
                    self.channels[k] = str(v)[:MAX_NAME] if isinstance(v, str) else ""
        off = data.get("channels_off")
        self.channels_off = {c for c in off if isinstance(c, str) and SNOWFLAKE.fullmatch(c)} \
            if isinstance(off, list) else set()
        self.every = data.get("every") if data.get("every") in EVERY_CHOICES else EVERY_DEFAULT
        self.tray = data.get("tray") is True
        self.welcomed = data.get("welcomed") is True
        up = data.get("updates")
        self.updates = up if isinstance(up, int) and not isinstance(up, bool) and up in UPDATES_CHOICES \
            else UPDATES_DEFAULT
        at = data.get("update_checked")
        self.update_checked = at if isinstance(at, int) and not isinstance(at, bool) \
            and 0 <= at <= time.time() + 86400 else 0
        wow = data.get("wow")
        self.wow = wow if isinstance(wow, str) and 0 < len(wow) <= MAX_PATH and os.path.isabs(wow) \
            and "\0" not in wow else ""
        roff = data.get("raids_off")
        self.raids_off = {r for r in roff[:MAX_RAIDS_OFF] if isinstance(r, str) and SNOWFLAKE.fullmatch(r)} \
            if isinstance(roff, list) else set()

    def save(self):
        data = {"v": VERSION, "channels": self.channels, "channels_off": sorted(self.channels_off),
                "raids_off": sorted(self.raids_off), "every": self.every, "tray": self.tray, "wow": self.wow,
                "welcomed": self.welcomed, "updates": self.updates, "update_checked": self.update_checked}
        os.makedirs(os.path.dirname(self.path), exist_ok=True)
        tmp = self.path + ".tmp"
        with open(tmp, "w", encoding="utf-8", newline="\n") as f:
            json.dump(data, f, ensure_ascii=False, indent=1)
        os.replace(tmp, self.path)

    # Channels ------------------------------------------------------------------------------------

    def learn(self, raids):
        """Remember the channels these raids are in (new ones come in ticked). True if any were new."""
        new = False
        for r in raids:
            cid, name = r.get("chan") or "", (r.get("channel") or "")[:MAX_NAME]
            if not SNOWFLAKE.fullmatch(cid):
                continue
            if cid not in self.channels:
                if len(self.channels) >= MAX_CHANNELS:
                    continue
                new = True
            if name or cid not in self.channels:
                self.channels[cid] = name
        return new

    def is_on(self, channel_id):
        return channel_id not in self.channels_off

    def set_on(self, channel_id, on):
        if on:
            self.channels_off.discard(channel_id)
        elif SNOWFLAKE.fullmatch(channel_id or ""):
            self.channels_off.add(channel_id)

    def skip(self):
        """The channel ids whose raids are left out."""
        return set(self.channels_off)

    # Single raids ---------------------------------------------------------------------------------

    def raid_on(self, raid_id):
        return raid_id not in self.raids_off

    def set_raid_on(self, raid_id, on):
        if on:
            self.raids_off.discard(raid_id)
        elif SNOWFLAKE.fullmatch(raid_id or "") and len(self.raids_off) < MAX_RAIDS_OFF:
            self.raids_off.add(raid_id)

    def forget_raids(self, kept_ids):
        """Drop switched-off raids the app no longer holds (so the list can't grow forever). True if changed."""
        gone = self.raids_off - set(kept_ids)
        self.raids_off -= gone
        return bool(gone)
