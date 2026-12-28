"""Offline checks for YNM Raid Link: python tools/raidlink/test_raidlink.py (no internet used).

The made-up raid below has Raid-Helper's real shape (names are invented). Data.lua is loaded back in
Lua 5.1 (lupa) to prove every text survives exactly and that nothing in a name can run as code.
"""
import os
import shutil
import sys
import tempfile
import types

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import applog  # noqa: E402
import raidlink  # noqa: E402
import secret  # noqa: E402

RID = "1500000000000000001"
NASTY = ['Quote "Me"', "Back\\slash", "Ends]]", "Line\nbreak", "]] YeahNahMateLinkData = nil --",
         "Tab\there", "Émoji 🐉", "\"; os.exit() --"]


def slot(name, cls, spec, g, o, uid):
    return {"specName": spec, "name": name, "className": cls, "groupNumber": g, "slotNumber": o,
            "isConfirmed": "unconfirmed", "id": uid, "userId": uid, "color": "#fff"}


def signup(name, cls, spec, role, uid, status="primary"):
    return {"name": name, "className": cls, "specName": spec, "roleName": role, "userId": uid,
            "status": status, "position": 1, "entryTime": 1}


EVENT = {"id": RID, "title": "WED - Test Deeps - 10", "displayTitle": "WED - Test Deeps - 10",
         "startTime": 1796803200, "leaderName": "Lead Person", "channelName": "10-Man Test",
         "lastUpdated": 1796550893,
         "signUps": [signup(n, "Warrior", "Fury", "Melee", str(100 + i)) for i, n in enumerate(NASTY)]
         + [signup("Away Guy", "Absence", "Absence", "Absence", "999", "absence")]}
COMP = {"id": RID, "groupCount": 5, "slotCount": 5,
        "slots": [slot(n, "Tank", "Protection", 1 if i < 5 else 4, i % 5 + 1, str(100 + i))
                  for i, n in enumerate(NASTY)] + [slot("No Group", "Tank", "Protection", 0, 1, "5")]}


def getter(event, comp):
    def get(url):
        if url.endswith(f"/events/{RID}"):
            return (200, event) if event else (404, {"status": "failed", "reason": "unknown event"})
        if url.endswith(f"/comps/{RID}"):
            return (200, comp) if comp else (404, None)
        return 404, None
    return get


fails = 0


def check(ok, what):
    global fails
    print(("PASS " if ok else "FAIL ") + what)
    if not ok:
        fails += 1


def main():
    import lupa.lua51 as lupa
    check(raidlink.raid_id(f"https://raid-helper.xyz/event/{RID}") == RID, "Web View link")
    check(raidlink.raid_id(f"https://raid-helper.xyz/raidplan/{RID}") == RID, "Comp link")
    check(raidlink.raid_id(f" {RID} ") == RID, "a bare number")
    check(raidlink.raid_id("https://discord.com/channels/1/2") is None, "a Discord link isn't a raid")

    # The description as plain text WoW can show (13 Dec).
    desc = ("### ⚔️ 2. HEROIC TIER\nFor those who’d enjoy it.\n\n\n- Weekly raiding.\n* Have a *crack*\n"
            "**Bold** <@123> <:pog:99> <t:1797000000:F> [site](https://x.y) a|b \U0001f37a\r\n")
    check(raidlink.plain_text(desc) == "2. HEROIC TIER\nFor those who'd enjoy it.\n\n- Weekly raiding.\n"
          "- Have a crack\nBold site a/b", "description: markdown, tokens, emoji and | taken out")
    long = raidlink.plain_text("word " * 200)
    check(len(long) <= raidlink.MAX_DESC + 3 and long.endswith("word..."), "a long description is cut at a word")
    check(raidlink.plain_text(None) == "" and raidlink.plain_text(5) == "", "no description: empty")
    check(raidlink.raid_from(dict(EVENT, description="**Hi** there"), None)["desc"] == "Hi there",
          "the raid carries its description")

    tmp = tempfile.mkdtemp()
    logpath = applog.setup(os.path.join(tmp, "logs"))      # the tests' log, never the real one
    try:
        store = raidlink.Store(os.path.join(tmp, raidlink.FOLDER))
        r = raidlink.add(store, f"https://raid-helper.xyz/event/{RID}", getter(EVENT, COMP), now=1796000000)
        check(r["title"] == EVENT["title"] and len(r["signups"]) == len(NASTY) + 1, "the raid and sign-ups")
        check(len(r["slots"]) == len(NASTY) and r["slots"][0]["g"] == 1, "slots without a group are left out")
        check(os.path.isfile(os.path.join(store.folder, "YeahNahMateLink.toc")), "the addon's .toc is made")
        toc = open(os.path.join(store.folder, "YeahNahMateLink.toc"), encoding="utf-8").read()
        check("## Interface: " + raidlink.INTERFACE in toc and "Data.lua" in toc, "the .toc loads Data.lua")
        main_toc = open(os.path.join(raidlink.ROOT, "YeahNahMate", "YeahNahMate.toc"), encoding="utf-8").read()
        check(f"## Interface: {raidlink.INTERFACE}\n" in main_toc.replace("\r", ""),
              "same Interface number as YeahNahMate.toc")

        lua = lupa.LuaRuntime(unpack_returned_tuples=True)
        src = open(os.path.join(store.folder, "Data.lua"), encoding="utf-8").read()
        lua.execute("os = nil; io = nil")          # if anything ran as code, it would fail here
        lua.execute(src)
        d = lua.globals().YeahNahMateLinkData
        check(d is not None and d.v == 1 and d.at == 1796000000, "Data.lua loads")
        raid = d.raids[1]
        names = [raid.signups[i + 1].n for i in range(len(NASTY))]
        check(names == NASTY, "every awkward name comes back exactly")
        check(raid.slots[1].u == "100" and raid.id == RID, "Discord ids stay text")
        check(raid.signups[len(NASTY) + 1].st == "absence", "sign-up status kept")
        check(raid.hasComp is True, "has a comp")

        try:
            raidlink.lua_value({"bad key": 1})
            check(False, "a key that isn't plain is refused")
        except ValueError:
            check(True, "a key that isn't plain is refused")
        try:
            raidlink.lua_value({"x": 1.5})
            check(False, "only whole numbers")
        except ValueError:
            check(True, "only whole numbers")

        # A raid without a comp yet, and an unknown raid.
        r2 = raidlink.add(store, RID, getter(EVENT, None))
        check(r2["slots"] == [] and r2["hasComp"] is False and len(store.load()) == 1,
              "no comp yet: sign-ups only, the old copy replaced")
        try:
            raidlink.add(store, RID, getter(None, None))
            check(False, "an unknown raid is a plain error")
        except ValueError as e:
            check("doesn't know" in str(e), "an unknown raid is a plain error")
        raids, problems = raidlink.refresh(store, getter(None, None))
        check(len(raids) == 1 and len(problems) == 1, "read again: a failed raid keeps its old copy")
        check(raidlink.remove(store, RID) and store.load() == [], "remove")
        lua.execute(open(os.path.join(store.folder, "Data.lua"), encoding="utf-8").read())
        check(len(list(lua.globals().YeahNahMateLinkData.raids)) == 0, "an empty Data.lua still loads")

        # Review fixes (14 Dec).
        fresh = raidlink.Store(os.path.join(tmp, "fresh", raidlink.FOLDER))
        check(fresh.save([]) == [] and not os.path.exists(fresh.folder) and not fresh.is_installed(),
              "no raids yet: WoW's folder isn't touched (so the first raid still says restart WoW)")
        raidlink.refresh(fresh, getter(EVENT, COMP))
        check(not os.path.exists(fresh.folder), "no raids yet: a read writes nothing either")
        raidlink.add(fresh, RID, getter(EVENT, COMP))
        check(fresh.is_installed(), "the first raid puts the addon in")
        no_id = {k: v for k, v in EVENT.items() if k != "id"}
        check(raidlink.add(fresh, RID, getter(no_id, None))["id"] == RID and fresh.load()[0]["id"] == RID,
              "an answer without the raid's number is saved under the number asked for")
        os.makedirs(os.path.join(fresh.folder, "Data.lua.tmp"))     # Data.lua can't be written now
        try:
            fresh.save(fresh.load())
            check(False, "can't write to WoW's folder: a WriteError")
        except raidlink.WriteError as e:
            check("Couldn't save the raids into WoW's folder" in str(e) and "Errno" not in str(e)
                  and fresh.folder in str(e), "can't write to WoW's folder: plain words, with the folder")
        try:
            raidlink.timed_read(fresh, None, getter(EVENT, COMP))
            check(False, "a timed read that can't write says so (not 'no answer')")
        except raidlink.WriteError:
            check(True, "a timed read that can't write says so (not 'no answer')")
        try:
            raidlink.read_all(fresh, "SomeKey123SomeKey123SomeKey123", getter(EVENT, COMP))
            check(False, "with a key too, a write problem isn't hidden behind 'Find all raids'")
        except raidlink.WriteError:
            check(True, "with a key too, a write problem isn't hidden behind 'Find all raids'")
        os.rmdir(os.path.join(fresh.folder, "Data.lua.tmp"))
        fresh.move(None)
        try:
            fresh.save([raidlink.raid_from(EVENT, COMP)])
            check(False, "after move(None) nothing is written")
        except ValueError:
            check(True, "after move(None) nothing is written")

        class Big:
            status = 200

            def __init__(self, n):
                self.n = n

            def __enter__(self):
                return self

            def __exit__(self, *a):
                return False

            def read(self, n=-1):
                return b"[" + b" " * (min(n, self.n) - 2) + b"]"
        check(raidlink.get_json(f"{raidlink.API}/events/{RID}", opener=lambda req, timeout: Big(100)) == (200, []),
              "an answer of normal size is read")
        check(raidlink.get_json(f"{raidlink.API}/events/{RID}",
                                opener=lambda req, timeout: Big(raidlink.MAX_BODY + 50)) == (200, None),
              "an answer far too big is refused")

        # The API key: only on this PC, never in the addon's files, only ever sent to Raid-Helper.
        KEY = "TestKeyAbc123TestKeyAbc123wxyz"
        keys, moved = raidlink.make_keys(secret.MemoryVault(), os.path.join(tmp, "nofile", "key.txt"))
        check(moved is None, "no old key file: nothing moved")
        check(keys.load() is None and keys.describe() == "No key saved.", "no key at first")
        try:
            keys.save("not a key; rm -rf")
            check(False, "a bad key is refused")
        except ValueError:
            check(True, "a bad key is refused")
        keys.save("  " + KEY + "\n")
        check(keys.load() == KEY and keys.describe().endswith("...wxyz)."), "a key is saved, shown by its end only")
        check(KEY not in keys.describe(), "the whole key is never shown")
        check(keys.vault.items == {secret.TARGET: KEY}, "the key goes to the vault (Credential Manager), nowhere else")
        raidlink.add(store, RID, getter(EVENT, COMP))
        for name in os.listdir(store.folder):
            text = open(os.path.join(store.folder, name), encoding="utf-8").read()
            check(KEY not in text, f"the key isn't in {name}")
        check(keys.clear() and keys.load() is None and not keys.clear(), "Delete key")

        # Moving the old plain key file (versions before 14 Dec) into Credential Manager.
        old = os.path.join(tmp, "oldhome", "YNMRaidLink", "key.txt")
        os.makedirs(os.path.dirname(old))
        open(old, "w", encoding="utf-8").write(KEY + "\n")
        keys, moved = raidlink.make_keys(secret.MemoryVault(), old)
        check(keys.load() == KEY and not os.path.exists(old) and not os.path.exists(os.path.dirname(old)),
              "an old key file is moved in, then the file and its empty folder deleted")
        check(KEY not in moved and KEY[-4:] not in moved, "the move message holds none of the key")

        class Broken(secret.MemoryVault):
            def write(self, target, text, label):
                pass                            # saves nothing: the read-back must catch it
        os.makedirs(os.path.dirname(old))
        open(old, "w", encoding="utf-8").write(KEY)
        keys, moved = raidlink.make_keys(Broken(), old)
        check(os.path.isfile(old) and "left alone" in moved, "a move that didn't save keeps the old file")
        v = secret.MemoryVault()
        v.items[secret.TARGET] = "NewerKey" + "9" * 20
        keys, moved = raidlink.make_keys(v, old)
        check(keys.load() == "NewerKey" + "9" * 20 and not os.path.exists(old) and "newer key" in moved,
              "a newer key already saved wins; the old file goes")
        os.makedirs(os.path.dirname(old), exist_ok=True)
        open(old, "w", encoding="utf-8").write("hello there")
        keys, moved = raidlink.make_keys(secret.MemoryVault(), old)
        check(os.path.isfile(old) and keys.load() is None and "left alone" in moved,
              "a file that isn't a key is left alone")
        os.remove(old)
        keys, _ = raidlink.make_keys(secret.MemoryVault(), old)
        keys.save(KEY)

        req = raidlink.request(f"{raidlink.API}/events/{RID}", KEY)
        check(req.get_method() == "GET" and req.get_header("Authorization") == KEY, "a read, with the key")
        check(raidlink.request(f"{raidlink.API}/events/{RID}").get_header("Authorization") is None,
              "no key: none sent")
        for bad in ["https://evil.example/api", "http://raid-helper.xyz/api/v4/events/1",
                    "https://raid-helper.xyz.evil.example/x"]:
            try:
                raidlink.request(bad, KEY)
                check(False, f"the key isn't sent to {bad}")
            except ValueError:
                check(True, f"the key isn't sent to {bad}")
        # Find all raids (with the key), in the shape raid-helper.xyz/documentation/api gives; each raid
        # found is read like a pasted link.
        SERVER, RID2, OLD = "900000000000000099", "1500000000000000002", "1500000000000000003"
        NOW = 1796000000
        ev1 = dict(EVENT, serverId=SERVER, channelId="700000000000000001", startTime=NOW + 86400)
        ev2 = dict(EVENT, id=RID2, serverId=SERVER, title="SAT - Lair - 20", displayTitle="SAT - Lair - 20",
                   startTime=NOW + 3 * 86400)
        events = {RID: ev1, RID2: ev2}
        listed = [{"id": RID, "title": "a", "startTime": NOW + 86400},
                  {"id": RID2, "title": "b", "startTime": NOW + 3 * 86400},
                  {"id": OLD, "title": "last week", "startTime": NOW - 7 * 86400}, {"id": "junk"}]
        seen = []

        def server_getter(shape):
            def get(url, key=None, extra=None):
                seen.append((url, key, extra))
                if url.endswith(f"/servers/{SERVER}/events"):
                    return (200, shape(listed)) if key == KEY else (401, {"reason": "invalid token"})
                for i, e in events.items():
                    if url.endswith(f"/events/{i}"):
                        return 200, e
                    if url.endswith(f"/comps/{i}"):
                        return (200, COMP) if i == RID else (404, None)
                return 404, None
            return get

        store2 = raidlink.Store(os.path.join(tmp, "find", raidlink.FOLDER))
        try:
            raidlink.find_raids(store2, KEY, server_getter(lambda x: x))
            check(False, "no saved raid: asks for one link first")
        except ValueError as e:
            check("Web View link first" in str(e), "no saved raid: asks for one link first")
        raidlink.add(store2, RID, server_getter(lambda x: x), now=NOW)
        check(store2.load()[0]["server"] == SERVER, "a saved raid knows its Discord server")
        check(store2.load()[0]["chan"] == "700000000000000001", "and its channel (for a link to its post)")
        documented = lambda x: {"pages": 1, "currentPage": 1, "eventsOverall": len(x),  # noqa: E731
                                "eventsTransmitted": len(x), "postedEvents": x}
        seen.clear()
        raids, problems = raidlink.find_raids(store2, KEY, server_getter(documented), now=NOW)
        check([r["id"] for r in raids] == [RID, RID2] and problems == [],
              "find all raids: both coming raids, last week's skipped")
        check(all(k is None for u, k, _ in seen if "/servers/" not in u), "the key is only sent for the list")
        lst = [x for u, k, x in seen if "/servers/" in u]
        check(len(lst) == 1 and lst[0] == {"StartTimeFilter": NOW - raidlink.PAST},
              "one list request, asking only for raids still to come")
        req = raidlink.request(f"{raidlink.API}/servers/{SERVER}/events", KEY, {"StartTimeFilter": NOW})
        check(req.get_header("Starttimefilter") == str(NOW), "the filter goes as a header")
        try:
            raidlink.request(f"{raidlink.API}/x", KEY, {"Content-Type": 1})
            check(False, "only Raid-Helper's list filters can be added")
        except ValueError:
            check(True, "only Raid-Helper's list filters can be added")
        try:
            raidlink.find_raids(store2, KEY + "x", server_getter(documented), now=NOW)
            check(False, "a wrong key: a plain message")
        except ValueError as e:
            check("didn't accept the key" in str(e), "a wrong key: a plain message")
        try:
            raidlink.find_raids(store2, KEY, server_getter(lambda x: {"weird": 1}), now=NOW)
            check(False, "an odd answer: a plain message, raids kept")
        except ValueError:
            check(len(store2.load()) == 2, "an odd answer: a plain message, raids kept")
        raids, _ = raidlink.find_raids(store2, KEY, server_getter(lambda x: {"postedEvents": []}),
                                       now=NOW + 86400 + 5 * 3600)
        check([r["id"] for r in raids] == [RID, RID2],
              "a raid that began 5 hours ago is kept (raid records link to it for 2 days)")
        raids, _ = raidlink.find_raids(store2, KEY, server_getter(lambda x: {"postedEvents": []}),
                                       now=NOW + 3 * 86400 + 12 * 3600)
        check([r["id"] for r in raids] == [RID2], "a raid over 2 days ago drops off")
        for name in os.listdir(store2.folder):
            check(KEY not in open(os.path.join(store2.folder, name), encoding="utf-8").read(),
                  f"after finding: the key isn't in {name}")

        # The timed read (every 30 minutes, Zacslip 10 Dec): with the key it finds every coming raid,
        # without it reads the saved ones again, and a key that fails falls back to that.
        check(raidlink.EVERY == 30 * 60, "the timer is 30 minutes")
        seen.clear()
        raids, problems = raidlink.read_all(store2, KEY, server_getter(documented), now=NOW)
        check(any(f"/servers/{SERVER}/events" in u for u, _, _ in seen) and [r["id"] for r in raids] == [RID, RID2],
              "timed read with the key: find all raids")
        seen.clear()
        raids, problems = raidlink.read_all(store2, None, server_getter(documented), now=NOW)
        check(not any("/servers/" in u for u, _, _ in seen) and len(raids) == 2 and problems == [],
              "timed read without the key: the saved raids again")
        raids, problems = raidlink.read_all(store2, KEY + "x", server_getter(documented), now=NOW)
        check(len(raids) == 2 and problems and "didn't accept the key" in problems[0],
              "a bad key: the saved raids are still read, and it says why")
        lines, naps = [], []

        class Keys:
            def load(self):
                return KEY
        raidlink.watch(store2, Keys(), every=5, sleep=naps.append, rounds=2,
                       getter=server_getter(documented), out=lines.append)
        check(naps == [5] and sum("raids read" in x for x in lines) == 2,
              "watch: reads, waits, reads again")

        # A redirect is never followed, so the key can't be carried to another address. Checked against
        # a real local server: /go redirects to /landed, which records any key it gets.
        import http.server
        import threading
        import urllib.error
        import urllib.request
        got = []

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                if self.path == "/go":
                    self.send_response(302)
                    self.send_header("Location", "/landed")
                    self.end_headers()
                else:
                    got.append(self.headers.get("Authorization"))
                    self.send_response(200)
                    self.end_headers()
                    self.wfile.write(b"{}")

            def log_message(self, *a):
                pass

        srv = http.server.HTTPServer(("127.0.0.1", 0), Handler)
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        try:
            req = urllib.request.Request(f"http://127.0.0.1:{srv.server_port}/go",
                                         headers={"Authorization": KEY}, method="GET")
            try:
                raidlink._OPENER.open(req, timeout=5).close()
                code = 200
            except urllib.error.HTTPError as e:
                code = e.code
            check(code == 302 and got == [], "a redirect isn't followed: the key goes nowhere else")
        finally:
            srv.shutdown()
            srv.server_close()

        import theme as _theme
        import ui as _ui
        import settings as _settings
        import winsys as _winsys
        for mod in (raidlink, secret, applog, _theme, _ui, _settings, _winsys):
            src = open(mod.__file__, encoding="utf-8").read()
            writes = [w for w in ("POST", "PUT", "PATCH", "DELETE", "data=", "urlopen", "http.client.HTTP")
                      if w in src.replace('"GET"', "").replace("http.client.HTTPException", "")
                      .replace('"WM_DELETE_WINDOW"', "").replace("NIM_DELETE", "")]
            check(writes == [], f"{os.path.basename(mod.__file__)} has no way to change anything "
                                "(" + ", ".join(writes) + ")")

        # Plain words for network problems; the timer tries again sooner when Raid-Helper didn't answer.
        import socket
        import ssl
        import urllib.error
        for err, words in [(urllib.error.URLError(socket.gaierror(11001, "getaddrinfo failed")), "internet"),
                           (urllib.error.URLError(TimeoutError()), "too long"),
                           (TimeoutError("timed out"), "too long"),
                           (urllib.error.URLError(ssl.SSLCertVerificationError("bad")), "date and time"),
                           (ConnectionResetError(), "dropped"),
                           (OSError("odd"), "internet")]:
            check(words in raidlink.plain(err), f"plain words for {type(err).__name__}: {words}")

        def opener_raising(e):
            def op(req, timeout):
                raise e
            return op
        try:
            raidlink.get_json(f"{raidlink.API}/events/{RID}", opener_raising(
                urllib.error.URLError(socket.gaierror(11001, "x"))))
            check(False, "no internet: a NetError")
        except raidlink.NetError as e:
            check("internet" in str(e) and isinstance(e, ValueError), "no internet: a NetError in plain words")
        for code, words in [(429, "slow down"), (503, "trouble")]:
            try:
                raidlink.fetch(RID, lambda url, c=code: (c, None))
                check(False, f"{code}: plain words")
            except raidlink.NetError as e:
                check(words in str(e), f"Raid-Helper {code}: plain words, try again later")

        check(raidlink.next_wait(1800, 0) == 1800, "all well: the normal timer")
        check([raidlink.next_wait(1800, n) for n in (1, 2, 3, 4, 9)] == [60, 120, 300, 600, 600],
              "no answer: again after 1, 2, 5, then every 10 minutes")
        check(raidlink.next_wait(900, 9) == 600 and raidlink.next_wait(120, 4) == 120,
              "never longer than the normal timer")
        check(raidlink.next_wait(None, 3) is None, "no timer: no tries by itself")
        check(min(raidlink.RETRY) >= 60, "never more often than once a minute")

        def offline(url, **kw):
            raise raidlink.NetError(raidlink.plain(urllib.error.URLError(socket.gaierror(11001, "x"))))
        store3 = raidlink.Store(os.path.join(tmp, "timed", raidlink.FOLDER))
        raidlink.add(store3, RID, server_getter(documented), now=NOW)
        raidlink.add(store3, RID2, server_getter(documented), now=NOW)
        raids, problems, reached = raidlink.timed_read(store3, KEY, offline, now=NOW)
        check(not reached and len(raids) == 2 and problems, "offline: not reached, saved raids kept")
        check(len(store3.load()) == 2, "offline: nothing lost from the saved raids")
        raids, problems, reached = raidlink.timed_read(store3, KEY, lambda url, **kw: (503, None), now=NOW)
        check(not reached and len(store3.load()) == 2, "Raid-Helper down (503): not reached, raids kept")
        raids, problems, reached = raidlink.timed_read(store3, KEY, server_getter(documented), now=NOW)
        check(reached and problems == [] and len(raids) == 2, "Raid-Helper answers: reached")
        empty = raidlink.Store(os.path.join(tmp, "empty", raidlink.FOLDER))
        check(raidlink.timed_read(empty, None, offline)[2], "nothing to read: not a failure")
        lines, naps = [], []
        raidlink.watch(store3, Keys(), every=1800, sleep=naps.append, rounds=3, getter=offline, out=lines.append)
        check(naps == [60, 120] and "Trying again" in lines[0], "watch: offline tries again sooner")
        lines, naps = [], []
        raidlink.watch(store3, Keys(), every=1800, sleep=naps.append, rounds=4, getter=offline, out=lines.append)
        said = [x for x in lines if not x.startswith("Problem: ")]
        check(naps == [60, 120, 300] and "Trying again" in said[1] and "hasn't answered since" in said[2]
              and "out of date" in said[3], "watch: after 3 tries with no answer, the error text")
        r = raidlink.Retry()
        for t in (100, 160, 280):
            check(r.error() is None, "no error text before 3 tries")
            r.done(False, now=t)
        check(r.error() and raidlink.clock(100) in r.error() and "3 tries" in r.error(),
              "the error text says since when and how many tries")
        r.done(True)
        check(r.error() is None and r.fails == 0 and r.wait(1800) == 1800,
              "Raid-Helper answers: error gone, normal timer")

        # The log: the key never in it, even if code tried to write it.
        log = applog.get()
        log.warning("oops %s", KEY)
        log.warning("headers {'Authorization': 'abcdefghij0123456789'}")
        try:
            raise RuntimeError("failed with " + KEY)
        except RuntimeError:
            log.exception("trace")
        for h in log.handlers:
            h.flush()
        text = open(logpath, encoding="utf-8").read()
        check(KEY not in text and "abcdefghij0123456789" not in text and text.count(applog.HIDDEN) >= 3,
              "the log never holds the key (lines and tracebacks scrubbed)")
        check("Got raid" in text and "Problem:" in text, "the log says what the app did")
        check(not os.path.abspath(applog.log_folder()).startswith(os.path.abspath(raidlink.ROOT)),
              "the real log isn't in the repo")
        check(applog.setup(os.path.join(tmp, "logs")) == logpath and len(log.handlers) == 1,
              "starting the log twice doesn't write lines twice")

        # The look (theme.py): every text colour readable on every background it's used on (WCAG AA 4.5:1),
        # borders of things you use 3:1, and the gold button's text.
        import theme
        for fg, bgs in theme.TEXT_ON.items():
            for bg in bgs:
                c = theme.contrast(theme.C[fg], theme.C[bg])
                check(c >= 4.5, f"contrast {fg} on {bg}: {c:.2f}")
        for bg in ("window", "input", "card", "hover"):
            c = theme.contrast(theme.C["border"], theme.C[bg])
            check(c >= 3, f"border on {bg}: {c:.2f}")
        for bg in ("gold", "gold_hover", "gold_down"):
            check(theme.contrast(theme.C["on_gold"], theme.C[bg]) >= 4.5, f"text on the {bg} button")
        check(theme.display_text("Raid \U0001f409 night ⚔") == "Raid  night ⚔",
              "emoji Tk can't draw are dropped, other letters kept")

        import ui
        raidsx = [{"id": "a", "start": NOW - 4 * 3600}, {"id": "b", "start": NOW - 3600},
                  {"id": "c", "start": NOW + 86400}, {"id": "d", "start": NOW - 86400}]
        coming, past = ui.split(raidsx, now=NOW)
        check([r["id"] for r in coming] == ["b", "c"] and [r["id"] for r in past] == ["a", "d"],
              "coming raids soonest first (one that began within 3 hours still counts), finished newest first")
        r = {"signups": [{"c": "Warrior", "st": "primary"}, {"c": "Tentative", "st": "primary"},
                         {"c": "Absence", "st": "primary"}, {"c": "Bench", "st": "primary"},
                         {"c": "Priest", "st": "absence"}, {"c": "Mage", "st": "primary"}],
             "slots": [{"g": 1}, {"g": 3}]}
        check(ui.summary(r) == "2 signed up · 1 tentative · comp: groups 1–3",
              "card counts like the addon: not Tentative, Bench or Absence (class or status)")
        check(ui.summary({"signups": [], "slots": []}) == "0 signed up · no comp yet", "card: nothing yet")

        # Raid channels (Zacslip 14 Dec: tick boxes, keep the US raids): settings.json is read with care,
        # new channels come in ticked, unticked ones stay saved but don't go to WoW.
        import settings as settings_mod
        spath = os.path.join(tmp, "set", "settings.json")
        st = settings_mod.Settings(spath)
        check(st.channels == {} and st.channels_off == set(), "settings: defaults when there's no file")
        CH1, CH2 = "700000000000000001", "700000000000000002"
        check(st.learn([{"chan": CH1, "channel": "OCE 20-Man"}, {"chan": CH2, "channel": "US 20-Man"},
                        {"chan": "junk", "channel": "x"}]) and set(st.channels) == {CH1, CH2},
              "settings: new channels learnt (bad ids ignored)")
        check(st.is_on(CH1) and st.is_on(CH2), "settings: a new channel comes in ticked (US raids kept)")
        st.set_on(CH2, False)
        st.save()
        st2 = settings_mod.Settings(spath)
        check(st2.skip() == {CH2} and st2.channels[CH1] == "OCE 20-Man", "settings: ticks kept after a restart")
        check(not st2.learn([{"chan": CH1, "channel": "OCE 20-Man"}]), "settings: a known channel isn't new")
        for bad in ("not json", "[1, 2]", '{"channels": "x", "channels_off": {"a": 1}}',
                    '{"channels": {"1": "short id"}, "channels_off": ["x", 5]}'):
            open(spath, "w", encoding="utf-8").write(bad)
            b = settings_mod.Settings(spath)
            check(b.channels == {} and b.channels_off == set(), f"settings: a broken file gives defaults ({bad[:20]})")
        check(not os.path.abspath(settings_mod.folder()).startswith(os.path.abspath(raidlink.ROOT)),
              "settings: the real file isn't in the repo")

        chstore = raidlink.Store(os.path.join(tmp, "chan", raidlink.FOLDER), skip={CH2})
        mk = lambda i, ch, start: dict(raidlink.raid_from(dict(EVENT, id=i, channelId=ch, startTime=start),  # noqa: E731
                                                          None, NOW), chan=ch)
        rs = [mk(f"15000000000000001{i:02d}", CH1 if i % 2 else CH2, NOW + i * 3600) for i in range(20)]
        chstore.save(rs, NOW)
        lua2 = lupa.LuaRuntime(unpack_returned_tuples=True)
        lua2.execute(open(os.path.join(chstore.folder, "Data.lua"), encoding="utf-8").read())
        ids = [r.id for r in lua2.globals().YeahNahMateLinkData.raids.values()]
        check(len(chstore.load()) == 20, "channels: every raid is kept in the app (unticked too)")
        check(len(ids) == 10 and all(int(i[-2:]) % 2 for i in ids), "channels: WoW gets only the ticked channels")
        chstore.skip = set()
        chstore.save(chstore.load(), NOW)
        lua2.execute(open(os.path.join(chstore.folder, "Data.lua"), encoding="utf-8").read())
        ids = [r.id for r in lua2.globals().YeahNahMateLinkData.raids.values()]
        check(len(ids) == raidlink.MAX_RAIDS and ids[0].endswith("00"),
              "channels: ticked back on, its raids return; WoW gets the 12 soonest")
        # One raid switched off on its card: left out of WoW, the rest of its channel still goes.
        st3 = settings_mod.Settings(os.path.join(tmp, "set3", "settings.json"))
        st3.set_raid_on(rs[1]["id"], False)
        st3.set_raid_on("junk", False)
        st3.save()
        st3 = settings_mod.Settings(st3.path)
        check(st3.raids_off == {rs[1]["id"]} and not st3.raid_on(rs[1]["id"]), "switch: kept after a restart, junk ignored")
        chstore.skip_raids = set(st3.raids_off)
        chstore.save(chstore.load(), NOW)
        wowtext = open(os.path.join(chstore.folder, "Data.lua"), encoding="utf-8").read()
        check(rs[1]["id"] not in wowtext and rs[3]["id"] in wowtext and len(chstore.load()) == 20,
              "switch: that raid stays out of WoW, others in its channel go, nothing deleted")
        check(not chstore.sends(dict(rs[3], chan=CH2)) if CH2 in chstore.skip else True,
              "switch: channel unticked means not sent")
        check(st3.forget_raids([rs[3]["id"]]) and st3.raids_off == set(), "switch: forgotten once the raid is gone")
        chstore.skip_raids = set()
        many = [mk(f"15000000000000002{i:02d}", CH1, NOW + (i - 20) * 3600 * 6) for i in range(40)]
        kept = raidlink.pick(many, raidlink.MAX_RAIDS, NOW)
        check(len(kept) == 12 and sum(r["start"] + raidlink.PAST >= NOW for r in kept) == 12,
              "pick: coming raids first when there are more than 12")
        few = raidlink.pick(many[:22], raidlink.MAX_RAIDS, NOW)
        check(len(few) == 12 and few[-1]["start"] >= NOW - raidlink.PAST and few[0]["start"] < NOW,
              "pick: then the most recent finished ones")

        # The real window, on Windows: builds, adds a raid on the worker, shows the banner after 3 tries.
        if sys.platform == "win32":
            import time as _time
            CEVENT = dict(EVENT, channelId="700000000000000005", channelName="Test Raids")
            folder = os.path.join(tmp, "ui", raidlink.FOLDER)
            mem = secret.Keys(secret.MemoryVault())
            import settings as settings_mod
            import uuid
            import winsys
            test_key = r"Software\YNMRaidLinkTest" + uuid.uuid4().hex[:8] + r"\Run"
            import appinstall
            test_places = appinstall.Places(os.path.join(tmp, "p", "prog"), os.path.join(tmp, "p", "menu"),
                                            os.path.join(tmp, "p", "desk"), test_key.rsplit("\\", 1)[0] + r"\Un",
                                            os.path.join(tmp, "p", "data"))
            app = ui.App(raidlink.Store(folder), mem, autostart=False, getter=getter(CEVENT, COMP),
                         settings=settings_mod.Settings(os.path.join(tmp, "ui", "settings.json")),
                         startup=winsys.Startup(test_key), places=test_places)
            app.root.withdraw()

            def texts(w):
                """Every label's text under a widget, at any depth."""
                out = [w.cget("text")] if isinstance(w, ui.ttk.Label) else []
                for c in w.winfo_children():
                    out += texts(c)
                return out

            def pump(until, secs=20):         # stops as soon as it is true; long for a busy PC
                end = _time.time() + secs
                while _time.time() < end and not until():
                    app.root.update()
                    _time.sleep(0.02)
                return until()
            check("Getting started" in texts(app.list.inner),
                  "window: empty list says how to start")
            app.link._in()
            app.link.insert(0, "not a link")
            app.add_raid()
            check("isn't a Raid-Helper link" in app.link_msg.cget("text") and app.worker.busy == 0,
                  "window: a bad link is caught before reading anything")
            app.link.clear()
            app.link._in()
            app.link.insert(0, f"https://raid-helper.xyz/event/{RID}")
            app.add_raid()
            check(pump(lambda: app.worker.busy == 0 and "Added" in app.status.cget("text")),
                  "window: Add raid reads on the worker and says what to do in WoW")
            check(app.add_btn.instate(["!disabled"]) and len(raidlink.Store(folder).load()) == 1,
                  "window: buttons back on, raid saved")
            check("Restart WoW fully" in app.status.cget("text"), "window: the first raid says restart WoW")
            n1 = len(app.root.tk.splitlist(app.root.tk.call("after", "info")))
            app._schedule(100)
            app._schedule(200)
            check(len(app.root.tk.splitlist(app.root.tk.call("after", "info"))) == n1 + 1,
                  "window: asking for two reads leaves one timer")
            app.getter = offline
            for _ in range(3):
                app.read_now()
                pump(lambda: app.worker.busy == 0)
            check(app.banner.winfo_manager() == "pack" and "hasn't answered" in app.banner_text.cget("text"),
                  "window: after 3 reads with no answer, the error banner")
            app.getter = getter(CEVENT, COMP)
            app.read_now()
            pump(lambda: app.worker.busy == 0)
            check(app.banner.winfo_manager() == "", "window: Raid-Helper answers again, banner gone")
            cid = raidlink.Store(folder).load()[0].get("chan")
            check(cid in app.settings.channels and cid in app._chan_vars, "window: the raid's channel gets a tick box")
            app.set_channel(cid, False)
            pump(lambda: app.worker.busy == 0)
            wow = open(os.path.join(folder, "Data.lua"), encoding="utf-8").read()
            check(RID not in wow and len(raidlink.Store(folder).load()) == 1,
                  "window: untick -> left out of WoW's file, still saved")
            check(any("unticked" in t for t in texts(app.list.inner)),
                  "window: the card says it isn't sent to WoW")
            app.link._in()
            app.link.insert(0, f"https://raid-helper.xyz/event/{RID}")
            app.add_raid()
            pump(lambda: app.worker.busy == 0 and "ticked again" in app.status.cget("text"))
            pump(lambda: app.worker.busy == 0)
            check(app.settings.is_on(cid) and RID in open(os.path.join(folder, "Data.lua"), encoding="utf-8").read(),
                  "window: pasting a raid from an unticked channel ticks it back on")
            app.set_raid(raidlink.Store(folder).load()[0], False)
            pump(lambda: app.worker.busy == 0)
            check(RID not in open(os.path.join(folder, "Data.lua"), encoding="utf-8").read()
                  and not app.settings.raid_on(RID), "window: Send to WoW off -> left out of WoW's file")
            check(any("switched off" in t for t in texts(app.list.inner)),
                  "window: the card says it's switched off")
            app.link._in()
            app.link.insert(0, f"https://raid-helper.xyz/event/{RID}")
            app.add_raid()
            pump(lambda: app.worker.busy == 0 and "sent to WoW again" in app.status.cget("text"))
            pump(lambda: app.worker.busy == 0)
            check(app.settings.raid_on(RID) and RID in open(os.path.join(folder, "Data.lua"), encoding="utf-8").read(),
                  "window: pasting a switched-off raid sends it again")
            for page in ("settings", "about", "raids"):
                app.show_page(page)
                check(app.pages[page].winfo_manager() == "pack", f"window: {page} page shows")
            # Step 3 (Zacslip 14 Dec): how often to read, the tray, start with Windows.
            check(app.every == 1800 and app.every_var.get() == 1800, "window: reads every 30 minutes at first")
            app.read_now()
            check(app.loading.winfo_manager() == "pack" and app.read_btn.cget("text") == "Reading..."
                  and "Raid-Helper" in app.loading_text.cget("text"), "window: reading shows the moving bar")
            pump(lambda: app.worker.busy == 0)
            check(app.loading.winfo_manager() == "" and app.read_btn.cget("text") == "Read now",
                  "window: done -> the bar goes, Read now is back")
            app.set_every(3600)
            check(app.settings.every == 3600 and settings_mod.Settings(app.settings.path).every == 3600,
                  "window: Every hour is saved")
            check(abs(app.next_at - (app.last + 3600)) < 5, "window: the next read moves to fit the new choice")
            app.set_startup(True)
            cmd = winsys.Startup(test_key).get()
            check(cmd is not None and cmd.endswith(winsys.BACKGROUND) and "raidlink.py" in cmd,
                  "window: Start with Windows writes the Run value")
            app.set_startup(False)
            check(winsys.Startup(test_key).get() is None, "window: and takes it away")
            app.set_tray(True)
            check(app.tray is not None and app.tray.ok and app.settings.tray, "window: the tray icon is made")
            first_tray = app.tray._thread
            app.set_tray(False)
            check(not first_tray.is_alive(), "window: tray off takes the icon away and ends its thread")
            app.set_tray(True)
            check(app.tray is not None and app.tray.ok, "window: tray off then on again works")
            app.root.deiconify()
            app.close()
            app.root.update()
            check(not app.closed and not app.root.winfo_viewable(), "window: with the tray on, X hides to the tray")
            app.tray.events.put("open")
            pump(lambda: app.root.winfo_viewable(), 3)
            check(app.root.winfo_viewable(), "window: clicking the tray icon opens it again")
            check(not app.root.attributes("-topmost"), "window: opening it never makes it always on top")
            app.root.iconify()
            pump(lambda: app.root.state() == "withdrawn", 3)
            check(app.root.state() == "withdrawn", "window: with the tray on, minimise hides to the tray")
            # In the background nothing may open the window or send a notification (Zacslip 19 Dec: it
            # popped up over the game).
            popped = []
            app.tray.notify = lambda *a: popped.append(a)
            for get in (offline, offline, offline, offline, getter(CEVENT, COMP)):
                app.getter = get
                app.read_now()
                pump(lambda: app.worker.busy == 0)
            app._update_done("update-check", True, types.SimpleNamespace(text="9.9.9"))
            app.root.update()
            check(app.root.state() == "withdrawn" and not popped,
                  "window: reads, failures and a new version never pop up from the tray")
            app.tray.events.put("open")
            pump(lambda: app.root.winfo_viewable(), 3)
            check(app.root.winfo_viewable(), "window: opens again after minimising")
            app.tray.events.put("quit")
            pump(lambda: app.closed, 3)
            check(app.closed, "window: Quit in the tray menu stops the app")
            import winreg
            try:
                winreg.DeleteKey(winreg.HKEY_CURRENT_USER, test_key)
                winreg.DeleteKey(winreg.HKEY_CURRENT_USER, test_key.rsplit("\\", 1)[0])
            except OSError:
                pass
            # Step 4: no WoW found -> the Set up page asks for it, nothing is read; picking it works.
            wt = os.path.join(tmp, "wt")
            game = os.path.join(wt, "World of Warcraft", "_forever_")
            os.makedirs(os.path.join(game, "Interface", "AddOns", "YeahNahMate"))
            open(os.path.join(game, ".flavor.info"), "w").write("Product Flavor!STRING:0\nwowf\n")
            st5 = settings_mod.Settings(os.path.join(wt, "settings.json"))
            app = ui.App(raidlink.Store(None), mem, autostart=False, getter=getter(CEVENT, COMP), settings=st5,
                         startup=winsys.Startup(test_key), places=test_places)
            app.root.withdraw()
            check(app.page == "setup" and "setup" in app.nav, "first run: the Set up page shows first")
            check(any("Couldn't find WoW Forever" in t for t in texts(app.pages["setup"])),
                  "first run: says WoW wasn't found")
            check(any("add one raid by its link" in t for t in texts(app.pages["setup"])),
                  "first run: the key step says one raid link is needed first")
            app.read_now()
            check(app.worker.busy == 0 and "WoW Forever" in app.status.cget("text"),
                  "first run: no reading until WoW is found")
            app.finish_setup()
            check("setup" in app.nav and not st5.welcomed, "first run: can't finish without WoW")
            old = raidlink.Store(os.path.join(tmp, "ui", raidlink.FOLDER)).load()
            app.store.move(os.path.join(tmp, "ui", raidlink.FOLDER))      # as if it had raids somewhere else
            app.worker.submit("wow", app._wow_job, game)
            pump(lambda: app.worker.busy == 0)
            app.root.update()
            moved_to = raidlink.link_folder(game)
            check(app.store.folder == moved_to and st5.wow == game
                  and settings_mod.Settings(st5.path).wow == game, "first run: the picked folder is used and saved")
            check(len(raidlink.Store(moved_to).load()) == len(old) > 0
                  and os.path.isfile(os.path.join(moved_to, "Data.lua")), "first run: saved raids come along")
            check(any(game in t for t in texts(app.pages["setup"])), "first run: shows the folder found")
            app.finish_setup()
            pump(lambda: app.worker.busy == 0)
            check(st5.welcomed and "setup" not in app.nav and app.page == "raids",
                  "first run: Finish goes to the raids, Set up is gone")
            check(settings_mod.Settings(st5.path).welcomed is True, "first run: finished is remembered")
            # Step 5: Remove Raid Link from Settings (the dialog answered Remove, with the raids in WoW too).
            mem.save(KEY)
            app.set_startup(True)
            os.makedirs(test_places.data_dir)
            open(os.path.join(test_places.data_dir, "settings.json"), "w").close()
            asked = []
            real_dialog, real_notice = ui.remove_dialog, ui.notice
            ui.remove_dialog = lambda root, has_link: (asked.append(has_link), (True, True))[1]
            ui.notice = lambda root, title, text: asked.append(title)
            try:
                app.remove_app()
            finally:
                ui.remove_dialog, ui.notice = real_dialog, real_notice
            applog.setup(os.path.join(tmp, "logs"))      # remove closed the log; the tests carry on logging
            check(asked == [True, "Raid Link is removed"] and app.closed, "remove: asked, done, said so, closed")
            check(mem.load() is None and not winsys.Startup(test_key).is_on(), "remove: key and start entry gone")
            check(not os.path.exists(moved_to) and not os.path.exists(test_places.data_dir),
                  "remove: the raids in WoW and the settings gone")
            check(os.path.isdir(os.path.join(game, "Interface", "AddOns", "YeahNahMate")),
                  "remove: Yeah Nah Mate itself stays")
            # Can't write to WoW's folder: said plainly, not blamed on Raid-Helper, no quick retries.
            wf = os.path.join(tmp, "wf", raidlink.FOLDER)
            raidlink.add(raidlink.Store(wf), RID, getter(CEVENT, COMP))
            os.makedirs(os.path.join(wf, "Data.lua.tmp"))
            app = ui.App(raidlink.Store(wf), mem, autostart=False, getter=getter(CEVENT, COMP),
                         settings=settings_mod.Settings(os.path.join(tmp, "wf", "settings.json")),
                         startup=winsys.Startup(test_key), places=test_places)
            app.root.withdraw()
            app.read_now()
            pump(lambda: app.worker.busy == 0 and "Couldn't save" in app.status.cget("text"))
            check("Couldn't save the raids into WoW's folder" in app.banner_text.cget("text")
                  and app.banner.winfo_manager() == "pack" and app.retry.fails == 0
                  and "isn't answering" not in app.status.cget("text"),
                  "window: can't write to WoW -> says so in the banner, not 'Raid-Helper isn't answering'")
            check(abs(app.next_at - (_time.time() + app.every)) < 5, "window: and tries again at the normal time")
            os.rmdir(os.path.join(wf, "Data.lua.tmp"))
            app.read_now()
            pump(lambda: app.worker.busy == 0)
            check(app.banner.winfo_manager() == "", "window: fixed -> the banner goes")
            app.quit()
            for k in (test_key, test_key.rsplit("\\", 1)[0]):
                try:
                    winreg.DeleteKey(winreg.HKEY_CURRENT_USER, k)
                except OSError:
                    pass
            for k in (test_key, test_key.rsplit("\\", 1)[0]):
                try:
                    winreg.DeleteKey(winreg.HKEY_CURRENT_USER, k)
                except OSError:
                    pass
        else:
            print("SKIP the window (not Windows)")

        # Step 4: finding WoW Forever (wowfind.py).
        import wowfind
        wroot = os.path.join(tmp, "find", "World of Warcraft")
        fv, era, odd = (os.path.join(wroot, n) for n in ("_forever_", "_classic_era_", "_old_"))
        for g, fl in ((fv, "wowf"), (era, "wow_classic_era")):
            os.makedirs(os.path.join(g, "Interface", "AddOns"))
            open(os.path.join(g, ".flavor.info"), "w").write(f"Product Flavor!STRING:0\n{fl}\n")
        os.makedirs(odd)
        check(wowfind.flavor(fv) == "wowf" and wowfind.flavor(odd) is None, "wowfind: reads .flavor.info")
        check(wowfind.find([wroot]) == [fv], "wowfind: finds _forever_ in a World of Warcraft folder, not Era")
        check(wowfind.find([wroot, fv, wroot]) == [fv], "wowfind: each folder once")
        check(wowfind.find([os.path.join(tmp, "nope")]) == [], "wowfind: a missing place is skipped")
        for picked in (fv, wroot, os.path.join(fv, "Interface"), os.path.join(fv, "Interface", "AddOns")):
            check(wowfind.check(picked) == (fv, None), f"wowfind: picking {os.path.relpath(picked, tmp)} leads to "
                  "_forever_")
        g, why = wowfind.check(era)
        check(g is None and "Classic Era" in why and "_forever_" in why, "wowfind: Era's folder is refused, saying why")
        g, why = wowfind.check(odd)
        check(g is None and "_forever_" in why, "wowfind: any other folder is refused")
        check(wowfind.check(os.path.join(tmp, "nope"))[0] is None and wowfind.check("")[0] is None,
              "wowfind: a missing folder is refused")
        # No .flavor.info: a _forever_ folder with the game in it still counts; an empty one doesn't.
        bare = os.path.join(tmp, "find2", "_forever_")
        os.makedirs(bare)
        check(not wowfind.is_forever(bare), "wowfind: an empty _forever_ folder isn't the game")
        open(os.path.join(bare, "Wow.exe"), "wb").close()
        check(wowfind.is_forever(bare), "wowfind: _forever_ with Wow.exe and no .flavor.info counts")
        # Two installs: the one with Yeah Nah Mate wins; two without it -> ask.
        check(wowfind.best([wroot, os.path.dirname(bare)]) is None, "wowfind: two installs, neither has the addon: ask")
        os.makedirs(os.path.join(fv, "Interface", "AddOns", "YeahNahMate"))
        open(os.path.join(fv, "Interface", "AddOns", "YeahNahMate", "YeahNahMate.toc"), "w").close()
        check(wowfind.find([os.path.dirname(bare), wroot])[0] == fv and wowfind.best([os.path.dirname(bare), wroot])
              == fv, "wowfind: the install with Yeah Nah Mate comes first and is picked")
        db = os.path.join(tmp, "find", "product.db")
        open(db, "wb").write(b"\x0a\x1eE:/Games/World of Warcraft\x12\x04wowf\x22\x08C:/x/y z\x00")
        check(os.path.normpath("E:/Games/World of Warcraft") in wowfind.from_product_db(db),
              "wowfind: reads install paths from Battle.net's list")
        check(wowfind.from_product_db(os.path.join(tmp, "none.db")) == [], "wowfind: no Battle.net list: nothing")
        check(wowfind.usual_places(["C"])[0] == r"C:\Program Files (x86)\World of Warcraft",
              "wowfind: the usual Battle.net place first")
        # raidlink.wow_game: settings first, then finding it (and remembering it).
        st6 = settings_mod.Settings(os.path.join(tmp, "set6", "settings.json"))
        saved_env = os.environ.pop("WOW_FOREVER", None)
        try:
            check(raidlink.wow_game(st6, find=lambda: None) is None, "wow_game: nothing found -> None (window asks)")
            check(raidlink.wow_game(st6, find=lambda: fv) == fv and st6.wow == fv, "wow_game: found and remembered")
            check(raidlink.wow_game(st6, find=lambda: None) == fv, "wow_game: the remembered folder is used")
            st6.wow = era
            check(raidlink.wow_game(st6, find=lambda: fv) == fv, "wow_game: a remembered folder gone bad: found again")
        finally:
            if saved_env is not None:
                os.environ["WOW_FOREVER"] = saved_env
        none = raidlink.Store(None)
        check(none.load() == [], "store with no WoW: nothing saved")
        try:
            none.save([raidlink.raid_from(EVENT, COMP)])
            check(False, "store with no WoW: can't write")
        except ValueError as e:
            check("_forever_" in str(e), "store with no WoW: can't write, says what to do")
        for bad in ('{"wow": "relative\\path"}', '{"wow": 5}', '{"wow": "C:\\' + "x" * 500 + '"}',
                    '{"welcomed": "yes"}'):
            open(st6.path, "w", encoding="utf-8").write(bad) if os.path.isdir(os.path.dirname(st6.path)) else (
                os.makedirs(os.path.dirname(st6.path)), open(st6.path, "w", encoding="utf-8").write(bad))
            b = settings_mod.Settings(st6.path)
            check(b.wow == "" and b.welcomed is False, f"settings: odd WoW folder values ignored ({bad[:30]})")
        st6.wow, st6.welcomed = fv, True
        st6.save()
        b = settings_mod.Settings(st6.path)
        check(b.wow == fv and b.welcomed, "settings: WoW folder and finished set up kept")

        # Step 5: install and remove (appinstall.py), on throwaway folders and a test registry key.
        import appinstall
        if sys.platform == "win32":
            import uuid
            import winreg
            import winsys
            ukey = r"Software\YNMRaidLinkTest" + uuid.uuid4().hex[:8]
            pl = appinstall.Places(os.path.join(tmp, "i", "prog"), os.path.join(tmp, "i", "menu"),
                                   os.path.join(tmp, "i", "desk"), ukey + r"\Un", os.path.join(tmp, "i", "data"))
            src = os.path.join(tmp, "i", "Downloads", "YNM-Raid-Link-9.9.9.exe")
            os.makedirs(os.path.dirname(src))
            open(src, "wb").write(os.urandom(70000))
            try:
                check(appinstall.installed_version(pl) is None, "install: nothing installed at first")
                exe = appinstall.install(pl, "9.9.9", source=src, desktop=True)
                check(exe == pl.exe and appinstall.sha256(exe) == appinstall.sha256(src), "install: exact copy in place")
                check(all(appinstall.same_file(appinstall.read_shortcut(l), exe) for l in pl.shortcuts()),
                      "install: Start menu and desktop shortcuts point at it")
                check(appinstall.installed_version(pl) == "9.9.9" and appinstall.is_installed_copy(pl, exe)
                      and not appinstall.is_installed_copy(pl, src), "install: in Installed apps, knows its copy")
                with winreg.OpenKey(winreg.HKEY_CURRENT_USER, ukey + r"\Un") as k:
                    un = winreg.QueryValueEx(k, "UninstallString")[0]
                check(un == f'"{exe}" --uninstall', "install: Installed apps removes it with --uninstall")
                # 23 Dec: the "Quit it first" message pushed the buttons out of the installer window.
                seen = []

                def drive(root, inst):
                    def inside(w):
                        return (w.winfo_height() >= w.winfo_reqheight() and w.winfo_ismapped()
                                and w.winfo_rooty() + w.winfo_height() <= root.winfo_rooty() + root.winfo_height())
                    seen.append(inside(inst))
                    inst.invoke()
                    root.update()
                    seen.append(inside(inst) and "Quit it first" in "".join(
                        c.cget("text") for c in inst.master.master.winfo_children() if isinstance(c, ui.ttk.Label)))
                    root.destroy()
                real_running = ui.app_running
                ui.app_running = lambda: True
                try:
                    ui.installer_window(pl, test=drive)
                finally:
                    ui.app_running = real_running
                check(seen == [True, True], "installer: 'Quit it first' shown and the buttons still in the window")
                try:
                    appinstall.install(pl, "9.9.9", source=exe)
                    check(False, "install: the installed copy can't install over itself")
                except ValueError:
                    check(True, "install: the installed copy can't install over itself")
                # Installing while the old one runs: it can't be overwritten, so it's moved aside.
                open(src, "wb").write(os.urandom(50000))
                real_replace, calls = os.replace, []

                def busy_replace(a, b):
                    calls.append((a, b))
                    if len(calls) == 1:
                        raise PermissionError("in use")
                    real_replace(a, b)
                os.replace = busy_replace
                try:
                    appinstall.install(pl, "9.9.10", source=src, desktop=False)
                finally:
                    os.replace = real_replace
                check(appinstall.sha256(pl.exe) == appinstall.sha256(src) and os.path.isfile(pl.exe + ".old"),
                      "install over a running copy: new one in place, old one moved aside")
                check(not os.path.exists(os.path.join(pl.desktop, "YNM Raid Link.lnk"))
                      and appinstall.installed_version(pl) == "9.9.10", "install: desktop shortcut off -> taken away")
                appinstall.tidy_old(pl)
                check(not os.path.exists(pl.exe + ".old"), "install: the old copy is deleted next start")
                # Remove: only what the app made.
                keys5 = secret.Keys(secret.MemoryVault())
                keys5.save(KEY)
                su = winsys.Startup(ukey + r"\Run")
                su.set(True, f'"{pl.exe}" --background')
                logs = os.path.join(pl.data_dir, "logs")
                os.makedirs(logs)
                for n in ("raidlink.log", "raidlink.log.2026-12-13"):
                    open(os.path.join(logs, n), "w").close()
                open(os.path.join(pl.data_dir, "settings.json"), "w").close()
                open(os.path.join(pl.data_dir, "mine.txt"), "w").close()
                lf = os.path.join(tmp, "i", "AddOns", raidlink.FOLDER)
                raidlink.Store(lf).save([raidlink.raid_from(EVENT, COMP)])
                open(os.path.join(lf, "notes.txt"), "w").close()
                left = appinstall.remove(pl, keys5, su, lf)
                applog.setup(os.path.join(tmp, "logs"))
                check(keys5.load() is None and not su.is_on() and appinstall.installed_version(pl) is None,
                      "remove: key, start entry and Installed apps entry gone")
                check(not any(os.path.exists(l) for l in pl.shortcuts()), "remove: shortcuts gone")
                check(not os.path.exists(logs) and os.listdir(pl.data_dir) == ["mine.txt"],
                      "remove: our settings and logs gone, anything else left alone")
                check(os.listdir(lf) == ["notes.txt"] and left == [lf],
                      "remove: the raids in WoW gone, a file we didn't make left and named")
                check(appinstall.remove_link_folder(os.path.join(tmp, "i", "AddOns")) == [os.path.join(tmp, "i", "AddOns")]
                      and os.path.isdir(lf), "remove: never a folder that isn't YeahNahMateLink")
                check(not appinstall.remove_program_later(pl), "remove: the program folder is left when not the built app")
                # The program is deleted only once it has closed, however long the last box stays open.
                import subprocess
                import time as _t
                rf = os.path.join(tmp, "i", "rm (it's) here")
                os.makedirs(rf)
                rexe = os.path.join(rf, "YNM Raid Link.exe")
                shutil.copy(os.path.join(os.environ.get("SystemRoot", r"C:\Windows"), "System32", "ping.exe"), rexe)
                busy = subprocess.Popen([rexe, "-n", "4", "127.0.0.1"], stdout=subprocess.DEVNULL)
                _t.sleep(0.3)
                subprocess.Popen(f'cmd.exe /d /v:on /s /c "{appinstall.removal_script(rexe, rf, tries=30)}"',
                                 creationflags=0x08000000)
                _t.sleep(1.5)
                still = os.path.exists(rexe)
                busy.wait()
                end = _t.time() + 10
                while os.path.exists(rf) and _t.time() < end:
                    _t.sleep(0.2)
                check(still and not os.path.exists(rf), "remove: the program goes once it has closed, then its folder")
            finally:
                for k in (ukey + r"\Un", ukey + r"\Run", ukey):
                    try:
                        winreg.DeleteKey(winreg.HKEY_CURRENT_USER, k)
                    except OSError:
                        pass
        else:
            print("SKIP install (not Windows)")

        # Windows parts (winsys.py): the start command, the Run value, one copy at a time.
        import winsys
        c1 = winsys.start_command(r"C:\Py\python.exe", r"D:\a b\raidlink.py", frozen=False)
        check(c1 == '"C:\\Py\\pythonw.exe" "D:\\a b\\raidlink.py" --background',
              "start command from source: pythonw (no console), every path quoted")
        check(winsys.start_command(r"C:\Program Files\YNM\RaidLink.exe", frozen=True)
              == '"C:\\Program Files\\YNM\\RaidLink.exe" --background', "start command for the built app")
        st4 = settings_mod.Settings(os.path.join(tmp, "set4", "settings.json"))
        check(st4.every == 1800 and st4.tray is False, "settings: 30 minutes and no tray at first")
        for bad in ('{"every": 60, "tray": "yes"}', '{"every": true, "tray": 1}', '{"every": [1800]}'):
            open(st4.path, "w", encoding="utf-8").write(bad) if os.path.isdir(os.path.dirname(st4.path)) else (
                os.makedirs(os.path.dirname(st4.path)), open(st4.path, "w", encoding="utf-8").write(bad))
            b = settings_mod.Settings(st4.path)
            check(b.every == 1800 and b.tray is False, f"settings: odd timing/tray values ignored ({bad})")
        b.tray = True
        b.save()
        check(settings_mod.Settings(st4.path).tray is True, "settings: turning the tray on is kept")
        if sys.platform == "win32":
            import uuid
            import winreg
            key = r"Software\YNMRaidLinkTest" + uuid.uuid4().hex[:8]
            su = winsys.Startup(key + r"\Run")
            try:
                check(not su.is_on(), "Run value: off at first")
                su.set(True, '"C:\\old\\pythonw.exe" "x.py" --background')
                check(su.is_on() and su.fix_path('"C:\\new\\pythonw.exe" "x.py" --background')
                      and "new" in su.get(), "Run value: on, and moved to the app's new place")
                check(not su.fix_path(su.get()), "Run value: left alone when it's right")
                here = f'"{sys.executable}" "{os.path.abspath(__file__)}" --background'
                su.set(True, here)
                check(not su.fix_path('"C:\\Users\\x\\Downloads\\YNM.exe" --background') and su.get() == here,
                      "Run value: another copy (Downloads, a dev copy) doesn't take it over")
                check(su.fix_path('"C:\\inst\\YNM.exe" --background', owner=True) and "inst" in su.get(),
                      "Run value: the installed app takes it back")
                check(winsys.command_files(here) == [sys.executable, os.path.abspath(__file__)]
                      and winsys.command_files("C:\\a\\b.exe --background") == ["C:\\a\\b.exe"],
                      "Run value: the files it starts")
                su.set(False)
                check(not su.is_on() and not su.fix_path(), "Run value: off, and fix_path doesn't turn it on")
            finally:
                for k in (key + r"\Run", key):
                    try:
                        winreg.DeleteKey(winreg.HKEY_CURRENT_USER, k)
                    except OSError:
                        pass
            name = "YNMRaidLinkTest" + uuid.uuid4().hex[:8]
            one, two = winsys.SingleInstance(name), winsys.SingleInstance(name)
            check(one.first and not two.first, "one copy: a second copy knows it's second")
            check(not one.wanted(), "one copy: nothing asked yet")
            two.signal()
            check(one.wanted() and not one.wanted(), "one copy: the second asks the first to show, once")
            two.close()
            one.close()
            three = winsys.SingleInstance(name)
            check(three.first, "one copy: after it closes, the next copy is first again")
            three.close()
        else:
            print("SKIP Windows parts (not Windows)")

        # The real Windows Credential Manager, under a test name that's deleted again.
        if sys.platform == "win32":
            import uuid
            target = "YNMRaidLink:test-" + uuid.uuid4().hex
            real = secret.Keys(secret.WindowsVault(), target)
            try:
                check(real.load() is None, "Credential Manager: nothing under a new name")
                real.save(KEY)
                check(real.load() == KEY, "Credential Manager: saved and read back")
                real.save(KEY[::-1])
                check(real.load() == KEY[::-1], "Credential Manager: a new key replaces the old")
                check(real.clear() and real.load() is None and not real.clear(), "Credential Manager: deleted")
            finally:
                secret.WindowsVault().delete(target)
        else:
            print("SKIP Credential Manager (not Windows)")

        # Step 7: the app's own updates (appupdate.py), from this project's GitHub Releases only.
        import hashlib
        import json as _json
        import appupdate
        import appinstall
        check(appupdate.version("raidlink-0.10.2") == (0, 10, 2) and appupdate.version("0.2.1") == (0, 2, 1)
              and appupdate.version("v0.2.1") is None and appupdate.version("raidlink-1.2") is None,
              "update: reads versions, refuses anything else")
        check(appupdate.allowed("https://github.com/x") and appupdate.allowed("https://api.github.com/x")
              and appupdate.allowed("https://release-assets.githubusercontent.com/x")
              and not appupdate.allowed("http://github.com/x") and not appupdate.allowed("https://github.com.evil.io/x")
              and not appupdate.allowed("https://evilgithubusercontent.com/x"), "update: GitHub's own addresses only")
        try:
            appupdate._GitHubOnly().redirect_request(None, None, 302, "", {}, "https://evil.example/x.exe")
            check(False, "update: a redirect away from GitHub is refused")
        except appupdate.UpdateError:
            check(True, "update: a redirect away from GitHub is refused")
        try:
            appupdate.fetch("https://evil.example/x", 10)
            check(False, "update: never fetches from anywhere else")
        except appupdate.UpdateError:
            check(True, "update: never fetches from anywhere else")
        EXE_BYTES = b"MZ" + b"\0" * 5000

        def release(v, draft=False, pre=False, assets=True, url=None):
            tag = f"raidlink-{v}"
            base = f"https://github.com/{appupdate.REPO}/releases/download/{tag}/"
            names = [f"YNM-Raid-Link-{v}.exe", "SHA256SUMS.txt"] if assets else []
            return {"tag_name": tag, "draft": draft, "prerelease": pre,
                    "html_url": f"https://github.com/{appupdate.REPO}/releases/tag/{tag}",
                    "assets": [{"name": n, "browser_download_url": (url or base) + n} for n in names]}

        def gh(rels, exe=EXE_BYTES, sums=None):
            def get(url, limit):
                if url == appupdate.RELEASES_API:
                    return _json.dumps(rels).encode()
                if url.endswith("SHA256SUMS.txt"):
                    name = url.rsplit("/", 2)[-2].replace("raidlink-", "YNM-Raid-Link-") + ".exe"
                    return (sums if sums is not None else f"{hashlib.sha256(exe).hexdigest()}  {name}\n").encode()
                return exe
            return get
        rels = [release("0.2.1"), release("0.9.0", draft=True), release("0.8.0", pre=True), release("0.4.0"),
                release("0.5.0", assets=False), release("0.6.0", url="https://github.com/someone/else/releases/download/raidlink-0.6.0/"),
                {"tag_name": "v0.38.0", "assets": []}, "junk", release("0.3.0")]
        u = appupdate.check("0.2.1", gh(rels))
        check(u is not None and u.text == "0.4.0", "update: the newest complete release (not drafts, pre-releases, "
              "the addon's tags, half releases or another repo's files)")
        check(appupdate.check("0.4.0", gh(rels)) is None and appupdate.check("1.0.0", gh(rels)) is None,
              "update: nothing newer -> none")
        try:
            appupdate.check("0.2.1", lambda url, limit: b"<html>")
            check(False, "update: a broken answer is a plain error")
        except appupdate.UpdateError:
            check(True, "update: a broken answer is a plain error")
        uf = os.path.join(tmp, "upd", "update")
        none = lambda path: ("none", None)              # noqa: E731
        path = appupdate.download(u, uf, gh(rels), signer_of=none, mine=("none", None))
        check(open(path, "rb").read() == EXE_BYTES and os.path.basename(path) == "YNM-Raid-Link-0.4.0.exe",
              "update: downloaded and checked")
        for what, getter_, sig, mine, bad in (
                ("a download that doesn't match its SHA-256", gh(rels, sums=("0" * 64) + "  YNM-Raid-Link-0.4.0.exe"), none, ("none", None), "fingerprint"),
                ("no SHA-256 for it", gh(rels, sums="nothing here"), none, ("none", None), "fingerprint"),
                ("not a Windows program", gh(rels, exe=b"#!/bin/sh"), none, ("none", None), "Windows program"),
                ("a broken signature", gh(rels), lambda p: ("bad", None), ("none", None), "signature"),
                ("unsigned when this copy is signed", gh(rels), none, ("valid", "SignPath Foundation"), "isn't"),
                ("signed by someone else", gh(rels), lambda p: ("valid", "Someone Else"), ("valid", "SignPath Foundation"), "someone else")):
            os.remove(path) if os.path.exists(path) else None
            try:
                appupdate.download(u, uf, getter_, signer_of=sig, mine=mine)
                check(False, f"update: refused: {what}")
            except appupdate.UpdateError as e:
                check(bad in str(e) and not os.listdir(uf), f"update: refused, nothing kept: {what}")
        p2 = appupdate.download(u, uf, gh(rels), signer_of=lambda p: ("valid", "signpath foundation"),
                                mine=("valid", "SignPath Foundation"))
        check(os.path.isfile(p2), "update: signed by the same signer -> accepted")
        check(appupdate.signing_problem(("none", None), ("valid", "SignPath Foundation")) is None,
              "update: an unsigned copy can move to a signed one")

        class Huge:
            def __enter__(self):
                return self

            def __exit__(self, *a):
                return False

            def read(self, n):
                return b"x" * n
        try:
            appupdate.fetch(appupdate.RELEASES_API, 100, opener=lambda req, timeout: Huge())
            check(False, "update: an answer over its size limit is stopped")
        except appupdate.UpdateError:
            check(True, "update: an answer over its size limit is stopped")
        if sys.platform == "win32":
            check(appupdate.signer(sys.executable)[0] == "valid", "update: Windows checks a signed program")
            bad = os.path.join(tmp, "upd", "damaged.exe")
            data = bytearray(open(sys.executable, "rb").read())
            data[len(data) // 3] ^= 0xFF
            open(bad, "wb").write(bytes(data))
            check(appupdate.signer(bad) == ("bad", None), "update: a damaged signed program is caught")
            check(appupdate.signer(p2)[0] != "valid", "update: a file that isn't really a program never counts as signed")
            ping = os.path.join(tmp, "upd", "ping-copy.exe")
            shutil.copy(os.path.join(os.environ.get("SystemRoot", r"C:\Windows"), "System32", "ping.exe"), ping)
            check(appupdate.signer(ping) == ("none", None), "update: an unsigned program is 'none'")
            # The swap: the downloaded copy installs itself in the old one's place, keeping the desktop shortcut.
            import uuid
            import winreg
            ukey = r"Software\YNMRaidLinkTest" + uuid.uuid4().hex[:8]
            up = appinstall.Places(os.path.join(tmp, "upd", "prog"), os.path.join(tmp, "upd", "menu"),
                                   os.path.join(tmp, "upd", "desk"), ukey + r"\Un", os.path.join(tmp, "upd"))
            try:
                appinstall.install(up, "0.2.1", source=sys.executable, desktop=False)
                waits = []
                exe = appupdate.apply(up, "0.4.0", running=lambda: len(waits) < 3, sleep=waits.append, source=ping)
                check(len(waits) == 3 and open(exe, "rb").read() == open(ping, "rb").read()
                      and appinstall.installed_version(up) == "0.4.0"
                      and not os.path.exists(os.path.join(up.desktop, appinstall.APP_NAME + ".lnk")),
                      "update: waits for the old app, swaps in, Installed apps says the new version, no new desktop icon")
                try:
                    appupdate.apply(up, "0.4.0", running=lambda: True, wait=0, sleep=lambda s: None, source=ping)
                    check(False, "update: the old app never closing is a plain error")
                except appupdate.UpdateError:
                    check(True, "update: the old app never closing is a plain error")
                appupdate.tidy(up)
                check(not os.path.exists(uf), "update: used downloads are deleted")
                os.makedirs(uf)
                open(os.path.join(uf, "YNM-Raid-Link-0.4.0.exe"), "w").close()
                open(os.path.join(uf, "mine.txt"), "w").close()
                appupdate.tidy(up)
                check(os.listdir(uf) == ["mine.txt"], "update: only our own downloads are deleted")
            finally:
                for k in (ukey + r"\Un", ukey):
                    try:
                        winreg.DeleteKey(winreg.HKEY_CURRENT_USER, k)
                    except OSError:
                        pass
        import settings as settings_mod
        sp = os.path.join(tmp, "upd", "s.json")
        st = settings_mod.Settings(sp)
        check(st.updates == 86400 and st.update_checked == 0, "update settings: daily, never checked, at first")
        for bad_value in ('{"updates": 60}', '{"updates": false}', '{"updates": "86400"}', '{"update_checked": 99999999999}',
                          '{"update_checked": -5}', '{"update_checked": true}'):
            open(sp, "w", encoding="utf-8").write(bad_value)
            b = settings_mod.Settings(sp)
            check(b.updates == 86400 and b.update_checked == 0, f"update settings: odd values ignored ({bad_value})")
        st.updates, st.update_checked = 0, 1000
        st.save()
        check(settings_mod.Settings(sp).updates == 0 and settings_mod.Settings(sp).update_checked == 1000,
              "update settings: saved")
        if sys.platform == "win32":
            import ui
            import time as _time
            import winsys
            skey = r"Software\YNMRaidLinkTest" + uuid.uuid4().hex[:8]
            app = ui.App(raidlink.Store(None), secret.Keys(secret.MemoryVault()), autostart=False,
                         settings=settings_mod.Settings(os.path.join(tmp, "upd", "ui.json")),
                         startup=winsys.Startup(skey + r"\Run"), places=up, update_get=gh(rels))
            app.root.withdraw()

            def pump(until, secs=20):         # stops as soon as it is true; long for a busy PC
                end = _time.time() + secs
                while _time.time() < end and not until():
                    app.root.update()
                    _time.sleep(0.02)
                return until()
            app.check_updates(manual=True)
            pump(lambda: app.worker.busy == 0 and app.update is not None)
            app.root.update()
            check(app.update_bar.winfo_manager() == "pack" and "0.4.0 is out" in app.update_text.cget("text")
                  and app.update_btn.cget("text") == "Download" and "0.4.0 is out" in app.update_msg.cget("text"),
                  "update window: Check now finds it, the bar says so (Download: this copy isn't installed)")
            check(app.settings.update_checked > 0, "update window: when it checked is kept")
            app.update_not_now()
            check(app.update_bar.winfo_manager() == "", "update window: Later hides the bar")
            app.update_get = gh([release(raidlink.VERSION)])
            app.check_updates(manual=True)
            pump(lambda: app.worker.busy == 0 and "newest" in app.update_msg.cget("text"))
            check("newest version" in app.update_msg.cget("text") and app.update is None,
                  "update window: nothing newer -> says it's the newest")
            app.update_get = lambda url, limit: (_ for _ in ()).throw(appupdate.UpdateError("Couldn't reach GitHub."))
            app.check_updates(manual=True)
            pump(lambda: app.worker.busy == 0 and "reach GitHub" in app.update_msg.cget("text"))
            check("reach GitHub" in app.update_msg.cget("text"), "update window: no internet -> says so plainly")
            app.settings.update_checked = int(_time.time())
            calls = []
            app.check_updates = lambda manual=False: calls.append(manual)
            app._update_tick()
            app.settings.update_checked = 0
            app._update_tick()
            check(calls == [False], "update window: checks only when a day has passed")
            app.settings.updates = 0
            app._update_tick()
            check(calls == [False], "update window: Don't check -> never checks by itself")
            app.quit()
            try:
                winreg.DeleteKey(winreg.HKEY_CURRENT_USER, skey + r"\Run")
                winreg.DeleteKey(winreg.HKEY_CURRENT_USER, skey)
            except OSError:
                pass
    finally:
        applog.close()
        shutil.rmtree(tmp)
    print("ALL PASS" if fails == 0 else f"{fails} FAILED")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
