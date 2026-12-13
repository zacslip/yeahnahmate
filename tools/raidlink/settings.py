"""YNM Raid Link's settings: %LOCALAPPDATA%/YNMRaidLink/settings.json, on this PC only.

Never the API key (that's in Windows Credential Manager, secret.py). Read with care: a file that's
missing, broken or from a newer version gives the defaults for anything it can't use, and is never
trusted beyond the plain values below. Written whole to a temp file and swapped in.

    channels      {channel id: channel name} for every Discord channel raids have been seen in
    channels_off  [channel id] the user unticked: raids from these don't go to WoW. A channel not in
                  this list is on, so a new raid channel comes in by itself (Zacslip 14 Dec: keep the US raids)
"""
import json
import os
import re

VERSION = 1
SNOWFLAKE = re.compile(r"\d{15,22}")
MAX_CHANNELS = 200
MAX_NAME = 100


def folder():
    base = os.environ.get("LOCALAPPDATA") or os.path.expanduser("~")
    return os.path.join(base, "YNMRaidLink")


class Settings:
    def __init__(self, path=None):
        self.path = path or os.path.join(folder(), "settings.json")
        self.channels = {}
        self.channels_off = set()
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

    def save(self):
        data = {"v": VERSION, "channels": self.channels, "channels_off": sorted(self.channels_off)}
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
