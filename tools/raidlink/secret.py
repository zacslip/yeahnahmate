"""The Raid-Helper API key, kept in Windows Credential Manager.

Why there: Windows encrypts it with the signed-in user's login (DPAPI), it isn't a file that gets copied
with a folder, synced, backed up or shared by mistake, and it stays on this PC (it doesn't roam to other
PCs with the Windows account). Programs running as the same Windows user can still ask Windows for it:
that's true of every app's saved passwords, and it's why the app only ever reads Raid-Helper.

It shows in Control Panel > Credential Manager > Windows Credentials as "YNMRaidLink:raid-helper-api-key".

The rules the rest of the app keeps:
- the key is never written to a file, a log, Data.lua, raids.json, an error message or the window;
- it's shown only as its last 4 letters;
- it's only ever sent to raid-helper.xyz (raidlink.request).
"""
import os
import re
import sys

TARGET = "YNMRaidLink:raid-helper-api-key"
KEY_TEXT = re.compile(r"[A-Za-z0-9_.\-]{16,200}")
BAD_KEY = "That doesn't look like a Raid-Helper key (letters and numbers, no spaces)."


def clean(text):
    """The key as typed or pasted, trimmed; ValueError if it can't be a Raid-Helper key."""
    k = (text or "").strip()
    if not KEY_TEXT.fullmatch(k):
        raise ValueError(BAD_KEY)
    return k


def ending(key):
    return f"...{key[-4:]}"


###################################################################################################
# Windows Credential Manager (advapi32 CredWriteW / CredReadW / CredDeleteW)


class WindowsVault:
    """One generic credential per target name, kept on this PC only (CRED_PERSIST_LOCAL_MACHINE)."""

    CRED_TYPE_GENERIC = 1
    CRED_PERSIST_LOCAL_MACHINE = 2
    ERROR_NOT_FOUND = 1168
    MAX_BLOB = 2560                     # CRED_MAX_CREDENTIAL_BLOB_SIZE

    def __init__(self):
        if sys.platform != "win32":
            raise OSError("Windows Credential Manager is only on Windows.")
        import ctypes
        from ctypes import wintypes

        class FILETIME(ctypes.Structure):
            _fields_ = [("dwLowDateTime", wintypes.DWORD), ("dwHighDateTime", wintypes.DWORD)]

        class CREDENTIAL(ctypes.Structure):
            _fields_ = [("Flags", wintypes.DWORD), ("Type", wintypes.DWORD),
                        ("TargetName", wintypes.LPWSTR), ("Comment", wintypes.LPWSTR),
                        ("LastWritten", FILETIME), ("CredentialBlobSize", wintypes.DWORD),
                        ("CredentialBlob", ctypes.POINTER(ctypes.c_ubyte)), ("Persist", wintypes.DWORD),
                        ("AttributeCount", wintypes.DWORD), ("Attributes", ctypes.c_void_p),
                        ("TargetAlias", wintypes.LPWSTR), ("UserName", wintypes.LPWSTR)]

        api = ctypes.WinDLL("advapi32", use_last_error=True)
        api.CredWriteW.argtypes = [ctypes.POINTER(CREDENTIAL), wintypes.DWORD]
        api.CredWriteW.restype = wintypes.BOOL
        api.CredReadW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD,
                                  ctypes.POINTER(ctypes.POINTER(CREDENTIAL))]
        api.CredReadW.restype = wintypes.BOOL
        api.CredDeleteW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD]
        api.CredDeleteW.restype = wintypes.BOOL
        api.CredFree.argtypes = [ctypes.c_void_p]
        api.CredFree.restype = None
        self._c, self._api, self._CRED = ctypes, api, CREDENTIAL

    def _fail(self, what):
        code = self._c.get_last_error()
        return OSError(f"Windows Credential Manager couldn't {what} (error {code}).")

    def read(self, target):
        """The secret as text, or None if there isn't one."""
        c = self._c
        ptr = c.POINTER(self._CRED)()
        if not self._api.CredReadW(target, self.CRED_TYPE_GENERIC, 0, c.byref(ptr)):
            if c.get_last_error() == self.ERROR_NOT_FOUND:
                return None
            raise self._fail("read the key")
        try:
            cred = ptr.contents
            raw = c.string_at(cred.CredentialBlob, cred.CredentialBlobSize) if cred.CredentialBlobSize else b""
        finally:
            self._api.CredFree(ptr)
        try:
            return raw.decode("utf-8")
        except UnicodeDecodeError:
            return None

    def write(self, target, text, label):
        c = self._c
        raw = text.encode("utf-8")
        if len(raw) > self.MAX_BLOB:
            raise ValueError(BAD_KEY)
        blob = (c.c_ubyte * len(raw)).from_buffer_copy(raw)
        cred = self._CRED()
        cred.Type = self.CRED_TYPE_GENERIC
        cred.TargetName = target
        cred.Comment = label
        cred.CredentialBlobSize = len(raw)
        cred.CredentialBlob = c.cast(blob, c.POINTER(c.c_ubyte))
        cred.Persist = self.CRED_PERSIST_LOCAL_MACHINE
        cred.UserName = "YNM Raid Link"
        ok = self._api.CredWriteW(c.byref(cred), 0)
        c.memset(c.addressof(blob), 0, len(raw))    # our buffer wiped; Windows keeps its own copy
        if not ok:
            raise self._fail("save the key")

    def delete(self, target):
        """True if there was one to delete."""
        if self._api.CredDeleteW(target, self.CRED_TYPE_GENERIC, 0):
            return True
        if self._c.get_last_error() == self.ERROR_NOT_FOUND:
            return False
        raise self._fail("delete the key")


class MemoryVault:
    """Stands in for Credential Manager in tests (and on a PC that isn't Windows, where nothing is kept)."""

    def __init__(self):
        self.items = {}

    def read(self, target):
        return self.items.get(target)

    def write(self, target, text, label):
        self.items[target] = text

    def delete(self, target):
        return self.items.pop(target, None) is not None


###################################################################################################
# The key, as the app uses it


class Keys:
    """load / save / clear / describe, the same as the old KeyFile, plus moving an old key.txt in."""

    def __init__(self, vault=None, target=TARGET, on_change=None):
        self.vault = vault if vault is not None else WindowsVault()
        self.target = target
        self.on_change = on_change          # told the key (or None) whenever it changes, for the log's filter

    def load(self):
        try:
            k = self.vault.read(self.target)
        except OSError:
            return None
        k = (k or "").strip()
        return k if KEY_TEXT.fullmatch(k) else None

    def save(self, text):
        k = clean(text)
        self.vault.write(self.target, k, "Raid-Helper API key for YNM Raid Link (read only use)")
        if self.load() != k:
            raise OSError("The key didn't save. Try again, or restart the PC if it keeps happening.")
        if self.on_change:
            self.on_change(k)
        return k

    def clear(self):
        gone = self.vault.delete(self.target)
        if self.on_change:
            self.on_change(None)
        return gone

    def describe(self):
        k = self.load()
        return f"Key saved ({ending(k)})." if k else "No key saved."

    def move_from_file(self, path):
        """The app used to keep the key in a text file (%APPDATA%/YNMRaidLink/key.txt). Move it in here:
        copy, read back, and only then delete the file. Returns what happened, in plain words (never any
        of the key, so it can go in the log), or None if there was no file. A file that isn't a key is
        left alone (nothing to move, nothing lost)."""
        if not os.path.isfile(path):
            return None
        try:
            with open(path, encoding="utf-8") as f:
                old = f.read().strip()
        except (OSError, UnicodeDecodeError):
            return "An old key file is there but couldn't be read; it was left alone."
        if not KEY_TEXT.fullmatch(old):
            return "An old key file is there but doesn't hold a key; it was left alone."
        have = self.load()
        if have and have != old:
            # Credential Manager already has a different (newer) key: keep that one, drop the old file.
            os.remove(path)
            return "An old key file was deleted (a newer key is already saved)."
        if have != old:
            self.save(old)                  # raises if it didn't read back the same
        os.remove(path)
        try:
            os.rmdir(os.path.dirname(path))     # only if the folder is now empty
        except OSError:
            pass
        return "Your saved key moved into Windows Credential Manager; the old key file is deleted."
