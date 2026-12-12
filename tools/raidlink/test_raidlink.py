"""Offline checks for YNM Raid Link: python tools/raidlink/test_raidlink.py (no internet used).

The made-up raid below has Raid-Helper's real shape (names are invented). Data.lua is loaded back in
Lua 5.1 (lupa) to prove every text survives exactly and that nothing in a name can run as code.
"""
import os
import shutil
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import raidlink  # noqa: E402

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

        # The API key: only on this PC, never in the addon's files, only ever sent to Raid-Helper.
        KEY = "TestKeyAbc123TestKeyAbc123wxyz"
        keys = raidlink.KeyFile(os.path.join(tmp, "keyhome"))
        check(keys.load() is None and keys.describe() == "No key saved.", "no key at first")
        try:
            keys.save("not a key; rm -rf")
            check(False, "a bad key is refused")
        except ValueError:
            check(True, "a bad key is refused")
        keys.save("  " + KEY + "\n")
        check(keys.load() == KEY and keys.describe().endswith("...wxyz)."), "a key is saved, shown by its end only")
        check(KEY not in keys.describe(), "the whole key is never shown")
        raidlink.add(store, RID, getter(EVENT, COMP))
        for name in os.listdir(store.folder):
            text = open(os.path.join(store.folder, name), encoding="utf-8").read()
            check(KEY not in text, f"the key isn't in {name}")
        default = os.path.abspath(raidlink.key_folder())
        check(not default.startswith(os.path.abspath(raidlink.ROOT)), "the key's folder isn't in the repo")
        check(keys.clear() and keys.load() is None and not keys.clear(), "Delete key")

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

        src = open(raidlink.__file__, encoding="utf-8").read()
        writes = [w for w in ("POST", "PUT", "PATCH", "DELETE", "data=") if w in src.replace('"GET"', "")]
        check(writes == [], "the app has no way to change anything (" + ", ".join(writes) + ")")
    finally:
        shutil.rmtree(tmp)
    print("ALL PASS" if fails == 0 else f"{fails} FAILED")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
