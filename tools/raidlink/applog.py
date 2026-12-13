"""YNM Raid Link's log: what the app did, for when something goes wrong.

Kept in %LOCALAPPDATA%/YNMRaidLink/logs/raidlink.log, a new file each day, the last 7 days kept.
What goes in: when it read Raid-Helper, how many raids, raid ids and titles, problems in plain words.
What never goes in: the API key (every line is scrubbed of it, and of anything after "Authorization"),
and the names of people signed up.
"""
import logging
import logging.handlers
import os
import re

NAME = "raidlink"
DAYS_KEPT = 7
HIDDEN = "[key hidden]"

_secrets = set()
_AUTH = re.compile(r"(?i)(authorization['\"]?\s*[:=]\s*['\"]?)[^\s'\",}]+")


def hide(secret):
    """Never write this text to the log. Keys stay hidden after they're replaced or deleted."""
    if secret and len(secret) >= 8:
        _secrets.add(secret)


def scrub(text):
    text = str(text)
    for s in sorted(_secrets, key=len, reverse=True):
        text = text.replace(s, HIDDEN)
    return _AUTH.sub(lambda m: m.group(1) + HIDDEN, text)


class _ScrubbingFormatter(logging.Formatter):
    """Scrubs the whole finished line, tracebacks included."""

    def format(self, record):
        return scrub(super().format(record))

    def formatException(self, ei):
        return scrub(super().formatException(ei))


def log_folder():
    base = os.environ.get("LOCALAPPDATA") or os.path.expanduser("~")
    return os.path.join(base, "YNMRaidLink", "logs")


def get():
    return logging.getLogger(NAME)


def setup(folder=None):
    """Start writing the log file. Safe to call twice. If the folder can't be made, the app runs on
    without a log file (it never stops the app). Returns the log file's path, or None."""
    log = get()
    log.setLevel(logging.INFO)
    log.propagate = False
    folder = folder or log_folder()
    path = os.path.join(folder, "raidlink.log")
    for h in log.handlers:
        if isinstance(h, logging.FileHandler) and os.path.abspath(h.baseFilename) == os.path.abspath(path):
            return path
    try:
        os.makedirs(folder, exist_ok=True)
        h = logging.handlers.TimedRotatingFileHandler(path, when="midnight", backupCount=DAYS_KEPT,
                                                      encoding="utf-8", delay=True)
    except OSError:
        return None
    h.setFormatter(_ScrubbingFormatter("%(asctime)s %(levelname)s %(message)s", "%Y-%m-%d %H:%M:%S"))
    log.addHandler(h)
    return path


def close():
    log = get()
    for h in list(log.handlers):
        log.removeHandler(h)
        h.close()
