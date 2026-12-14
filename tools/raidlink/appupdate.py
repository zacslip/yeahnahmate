"""YNM Raid Link's own updates: from this project's GitHub Releases only, and only when the user says so.

Check (daily by default, weekly, or never; Settings > Updates > Check now any time):
    GET https://api.github.com/repos/zacslip/yeahnahmate/releases   (nothing about the user is sent)
The newest release tagged raidlink-X.Y.Z (not a draft or pre-release) that's newer than this copy, with
its YNM-Raid-Link-X.Y.Z.exe and SHA256SUMS.txt.

Install now (the user's click, never by itself):
1. Download both, over HTTPS, from GitHub's own addresses only (a redirect anywhere else is refused),
   each with a size limit.
2. The exe's SHA-256 must be the one in SHA256SUMS.txt, and it must be a Windows program (MZ).
3. Signing (signer()): if this copy is signed, the new one must be validly signed by the same signer.
   An unsigned copy accepts an unsigned or a validly signed one; a broken signature is always refused.
4. It's saved in %LOCALAPPDATA%/YNMRaidLink/update and started with --update; this copy quits. The new
   one waits for it to close, installs itself in its place (appinstall.install: same folder, same
   shortcuts), starts the installed copy and quits. The installed copy deletes the download.
Anything that doesn't check out is deleted and never run.
"""
import hashlib
import json
import os
import re
import ssl
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

REPO = "zacslip/yeahnahmate"
RELEASES_API = f"https://api.github.com/repos/{REPO}/releases?per_page=30"
RELEASES_PAGE = f"https://github.com/{REPO}/releases"
TAG = re.compile(r"raidlink-(\d{1,4})\.(\d{1,4})\.(\d{1,4})")
EXE_FILE = re.compile(r"YNM-Raid-Link-\d{1,4}\.\d{1,4}\.\d{1,4}\.exe")
HOSTS = {"api.github.com", "github.com"}
HOST_ENDS = (".githubusercontent.com",)          # where GitHub keeps release files (it redirects there)
MAX_LIST = 4 * 1024 * 1024
MAX_SUMS = 64 * 1024
MAX_EXE = 100 * 1024 * 1024
UPDATE = "--update"                              # the downloaded copy: install yourself in the old one's place
UPDATED = "--updated"                            # the installed copy, just updated: say so
EVERY_CHOICES = (86400, 604800, 0)               # every day (default), every week, never
EVERY_DEFAULT = 86400


class UpdateError(ValueError):
    """An update couldn't be checked, downloaded or trusted: a plain message."""


def version(text):
    """(X, Y, Z) from "X.Y.Z" or "raidlink-X.Y.Z"; None if it isn't one."""
    if not isinstance(text, str):
        return None
    m = TAG.fullmatch(text) or TAG.fullmatch("raidlink-" + text)
    return tuple(int(n) for n in m.groups()) if m else None


def allowed(url):
    """Only HTTPS to GitHub's own addresses."""
    try:
        parts = urllib.parse.urlsplit(url)
    except ValueError:
        return False
    host = (parts.hostname or "").lower()
    return parts.scheme == "https" and (host in HOSTS or host.endswith(HOST_ENDS))


class _GitHubOnly(urllib.request.HTTPRedirectHandler):
    """Follow GitHub's redirect to its file store, never anywhere else."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        if not allowed(newurl):
            raise UpdateError("The download pointed somewhere other than GitHub, so it was stopped.")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


_OPENER = urllib.request.build_opener(_GitHubOnly, urllib.request.HTTPSHandler(context=ssl.create_default_context()))


def fetch(url, limit, opener=None):
    """The bytes at a GitHub address, at most `limit` of them. UpdateError with a plain reason."""
    if not allowed(url):
        raise UpdateError("Not a GitHub address: " + url)
    import raidlink
    req = urllib.request.Request(url, method="GET", headers={
        "User-Agent": f"YeahNahMate-RaidLink/{raidlink.VERSION}", "Accept": "application/vnd.github+json, */*"})
    try:
        with (opener or _OPENER.open)(req, timeout=60) as r:
            body = r.read(limit + 1)
    except urllib.error.HTTPError as e:
        e.close()
        if e.code in (403, 429):
            raise UpdateError("GitHub asked us to wait a while. Try again later.") from None
        raise UpdateError(f"GitHub answered {e.code}. Try again later.") from None
    except UpdateError:
        raise
    except OSError:
        raise UpdateError("Couldn't reach GitHub. Check the internet connection.") from None
    if len(body) > limit:
        raise UpdateError("GitHub's answer was far bigger than it should be, so it was stopped.")
    return body


class Update:
    def __init__(self, ver, tag, exe_url, sums_url, page):
        self.version, self.tag, self.exe_url, self.sums_url, self.page = ver, tag, exe_url, sums_url, page

    @property
    def text(self):
        return ".".join(map(str, self.version))

    @property
    def exe_name(self):
        return f"YNM-Raid-Link-{self.text}.exe"


def check(current, get=fetch):
    """The newest release newer than `current` ("X.Y.Z"), or None if this copy is the newest."""
    mine = version(current) or (0, 0, 0)
    try:
        releases = json.loads(get(RELEASES_API, MAX_LIST).decode("utf-8"))
    except ValueError as e:
        if isinstance(e, UpdateError):
            raise
        raise UpdateError("GitHub's list of releases didn't come back right. Try again later.") from None
    if not isinstance(releases, list):
        raise UpdateError("GitHub's list of releases didn't come back right. Try again later.")
    best = None
    for rel in releases:
        if not isinstance(rel, dict) or rel.get("draft") or rel.get("prerelease"):
            continue
        tag = rel.get("tag_name")
        ver = version(tag) if isinstance(tag, str) and TAG.fullmatch(tag) else None
        if not ver or ver <= mine or (best and ver <= best.version):
            continue
        text = ".".join(map(str, ver))
        base = f"https://github.com/{REPO}/releases/download/{tag}/"
        urls = {}
        for a in rel.get("assets") or []:
            if isinstance(a, dict) and isinstance(a.get("browser_download_url"), str):
                urls[a.get("name")] = a["browser_download_url"]
        exe, sums = urls.get(f"YNM-Raid-Link-{text}.exe"), urls.get("SHA256SUMS.txt")
        if exe != base + f"YNM-Raid-Link-{text}.exe" or sums != base + "SHA256SUMS.txt":
            continue                    # not a complete release of ours: skip it
        page = rel.get("html_url") if isinstance(rel.get("html_url"), str) and allowed(rel.get("html_url")) \
            else RELEASES_PAGE
        best = Update(ver, tag, exe, sums, page)
    return best


def expected_sha(sums, name):
    """The SHA-256 SHA256SUMS.txt gives for `name` (sha256sum's "<hex>  <name>" lines), or None."""
    for line in sums.splitlines():
        m = re.fullmatch(r"([0-9a-fA-F]{64}) [ *]?(\S.*)", line.strip())
        if m and m.group(2).strip() == name:
            return m.group(1).lower()
    return None


def download(update, folder, get=fetch, signer_of=None, mine=None):
    """Download the update's exe into `folder`, checked (SHA-256, a Windows program, signing). Returns its
    path. UpdateError if anything doesn't check out; nothing is left behind then."""
    sums = get(update.sums_url, MAX_SUMS).decode("utf-8", "replace")
    want = expected_sha(sums, update.exe_name)
    if not want:
        raise UpdateError("The release doesn't list the app's fingerprint (SHA-256), so it wasn't downloaded.")
    data = get(update.exe_url, MAX_EXE)
    if hashlib.sha256(data).hexdigest() != want:
        raise UpdateError("The download didn't match the release's fingerprint (SHA-256), so it was thrown "
                          "away. Try again later.")
    if data[:2] != b"MZ":
        raise UpdateError("The download isn't a Windows program, so it was thrown away.")
    os.makedirs(folder, exist_ok=True)
    path = os.path.join(folder, update.exe_name)
    tmp = path + ".part"
    with open(tmp, "wb") as f:
        f.write(data)
    try:
        if _sha(tmp) != want:
            raise UpdateError("The download changed on its way to the disk, so it was thrown away.")
        signer_of = signer_of or signer
        problem = signing_problem(signer_of(sys.executable) if mine is None else mine, signer_of(tmp))
        if problem:
            raise UpdateError(problem)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.remove(tmp)
        except OSError:
            pass
        raise
    return path


def _sha(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def signing_problem(mine, new):
    """Why the new exe mustn't replace this one, or None. Each is (state, signer): state "valid", "none"
    (not signed) or "bad" (a signature that doesn't check out)."""
    if new[0] == "bad":
        return "The download's digital signature doesn't check out, so it was thrown away."
    if mine[0] == "valid":
        if new[0] != "valid":
            return "This Raid Link is signed but the download isn't, so it was thrown away."
        if (new[1] or "").casefold() != (mine[1] or "").casefold():
            return f"The download is signed by someone else ({new[1]}), so it was thrown away."
    return None


def signer(path):
    """(state, signer's name) for a file's own Authenticode signature, checked by Windows (WinVerifyTrust,
    no network): ("valid", "SignPath Foundation"), ("none", None) or ("bad", None)."""
    if sys.platform != "win32":
        return ("none", None)
    import ctypes
    from ctypes import wintypes
    wt = ctypes.WinDLL("wintrust")
    c32 = ctypes.WinDLL("crypt32")

    class GUID(ctypes.Structure):
        _fields_ = [("a", wintypes.DWORD), ("b", wintypes.WORD), ("c", wintypes.WORD), ("d", ctypes.c_ubyte * 8)]

    class FILE_INFO(ctypes.Structure):
        _fields_ = [("cbStruct", wintypes.DWORD), ("pcwszFilePath", wintypes.LPCWSTR), ("hFile", wintypes.HANDLE),
                    ("pgKnownSubject", ctypes.c_void_p)]

    class DATA(ctypes.Structure):
        _fields_ = [("cbStruct", wintypes.DWORD), ("pPolicyCallbackData", ctypes.c_void_p),
                    ("pSIPClientData", ctypes.c_void_p), ("dwUIChoice", wintypes.DWORD),
                    ("fdwRevocationChecks", wintypes.DWORD), ("dwUnionChoice", wintypes.DWORD),
                    ("pFile", ctypes.POINTER(FILE_INFO)), ("dwStateAction", wintypes.DWORD),
                    ("hWVTStateData", wintypes.HANDLE), ("pwszURLReference", wintypes.LPCWSTR),
                    ("dwProvFlags", wintypes.DWORD), ("dwUIContext", wintypes.DWORD),
                    ("pSignatureSettings", ctypes.c_void_p)]

    class PROVIDER_CERT(ctypes.Structure):
        _fields_ = [("cbStruct", wintypes.DWORD), ("pCert", ctypes.c_void_p)]

    action = GUID(0x00AAC56B, 0xCD44, 0x11D0, (ctypes.c_ubyte * 8)(0x8C, 0xC2, 0x00, 0xC0, 0x4F, 0xC2, 0x95, 0xEE))
    wt.WinVerifyTrust.argtypes = [wintypes.HWND, ctypes.POINTER(GUID), ctypes.POINTER(DATA)]
    wt.WinVerifyTrust.restype = ctypes.c_long
    wt.WTHelperProvDataFromStateData.argtypes = [wintypes.HANDLE]
    wt.WTHelperProvDataFromStateData.restype = ctypes.c_void_p
    wt.WTHelperGetProvSignerFromChain.argtypes = [ctypes.c_void_p, wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    wt.WTHelperGetProvSignerFromChain.restype = ctypes.c_void_p
    wt.WTHelperGetProvCertFromChain.argtypes = [ctypes.c_void_p, wintypes.DWORD]
    wt.WTHelperGetProvCertFromChain.restype = ctypes.POINTER(PROVIDER_CERT)
    c32.CertGetNameStringW.argtypes = [ctypes.c_void_p, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p,
                                       wintypes.LPWSTR, wintypes.DWORD]
    c32.CertGetNameStringW.restype = wintypes.DWORD

    info = FILE_INFO(ctypes.sizeof(FILE_INFO), os.path.abspath(path), None, None)
    data = DATA()
    data.cbStruct = ctypes.sizeof(DATA)
    data.dwUIChoice = 2                         # WTD_UI_NONE
    data.fdwRevocationChecks = 0                # WTD_REVOKE_NONE
    data.dwUnionChoice = 1                      # WTD_CHOICE_FILE
    data.pFile = ctypes.pointer(info)
    data.dwStateAction = 1                      # WTD_STATEACTION_VERIFY
    data.dwProvFlags = 0x1000                   # WTD_CACHE_ONLY_URL_RETRIEVAL: never goes online
    result = wt.WinVerifyTrust(None, ctypes.byref(action), ctypes.byref(data)) & 0xFFFFFFFF
    try:
        if result == 0x800B0100:                # TRUST_E_NOSIGNATURE
            return ("none", None)
        if result != 0:
            return ("bad", None)
        name = None
        prov = wt.WTHelperProvDataFromStateData(data.hWVTStateData)
        sgnr = wt.WTHelperGetProvSignerFromChain(prov, 0, False, 0) if prov else None
        cert = wt.WTHelperGetProvCertFromChain(sgnr, 0) if sgnr else None
        if cert and cert.contents.pCert:
            buf = ctypes.create_unicode_buffer(256)
            if c32.CertGetNameStringW(cert.contents.pCert, 4, 0, None, buf, 256) > 1:   # SIMPLE_DISPLAY
                name = buf.value
        return ("valid", name) if name else ("bad", None)
    finally:
        data.dwStateAction = 2                  # WTD_STATEACTION_CLOSE
        wt.WinVerifyTrust(None, ctypes.byref(action), ctypes.byref(data))


###################################################################################################
# Swapping in the new version


def update_folder(places):
    return os.path.join(places.data_dir, "update")


def start_update(path):
    """Start the checked download to install itself (this copy must quit straight after)."""
    subprocess.Popen([path, UPDATE], cwd=os.path.dirname(path), close_fds=True)


def apply(places, version_text, running=None, wait=60, sleep=time.sleep, source=None):
    """In the downloaded copy (--update): wait for the old app to close, install over it, keep the desktop
    shortcut as it was. Returns the installed exe. OSError / ValueError if it can't."""
    import appinstall
    running = running or _app_running
    end = time.time() + wait
    while running() and time.time() < end:
        sleep(0.5)
    if running():
        raise UpdateError("The old Raid Link didn't close. Quit it (right-click the crest by the clock, Quit) "
                          "and open the update again.")
    desktop = bool(places.desktop) and os.path.exists(os.path.join(places.desktop, appinstall.APP_NAME + ".lnk"))
    return appinstall.install(places, version_text, source=source, desktop=desktop)


def _app_running():
    import winsys
    probe = winsys.SingleInstance()
    first = probe.first
    probe.close()
    return not first


def tidy(places):
    """Delete downloads already used (the installed copy does this on start). Our own file names only."""
    folder = update_folder(places)
    try:
        names = os.listdir(folder)
    except OSError:
        return
    for n in names:
        if EXE_FILE.fullmatch(n) or (n.endswith(".part") and EXE_FILE.fullmatch(n[:-5])):
            try:
                os.remove(os.path.join(folder, n))
            except OSError:
                pass
    try:
        os.rmdir(folder)
    except OSError:
        pass
