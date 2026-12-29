-- The second full review of 29 Dec: a raid keeps its first bosses when a late joiner becomes the recorder;
-- bosses down before log-in aren't new kills; the loot master pick reaches late joiners and lives through a
-- /reload; raid weeks are the game's; an old backup can't count twice; lineups offline and per week; recipe
-- sharing off covers every character; a withdrawn challenge stays withdrawn; a new stream is live; a weekly
-- event is edited on this week's date; welcomes past the limit go to the next in line; a part roster read
-- loses nobody.
math.randomseed(30)
YeahNahMateDB = nil
FAKE.myRank = 0
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
local function Msg(t) t.v = 1; return Ser:Serialize(t) end
local function Sent(t, from)
    local list = {}
    for i = (from or 1), #SENT do
        local ok, m = Ser:Deserialize(SENT[i].text)
        if ok and type(m) == "table" and m.t == t then m._target, m._channel = SENT[i].target, SENT[i].channel; list[#list + 1] = m end
    end
    return list
end
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
for _, who in ipairs({ "Bluey Heeler", "Bingo Heeler", "Chilli Heeler" }) do INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION }), "WHISPER", who) end
Tick(70)
local DAY, WEEK = 86400, 7 * 86400
local function Copy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = Copy(v) end
    return c
end

---------------------------------------------------------------------------------------------------
-- 1. A raider who joined at boss 3 becomes the recorder.
local RN = ns.RaidNight
RN.FRESH_AT, RN.MIN_VER = 0, "0"
local now = GetServerTime()
local t0 = now - 7000
local mine = { k = "Ned Jones@1", r = "bd", p = "d:9", at = t0, lt = t0 + 2100, nv = t0 + 2100, mine = true, g = 500, x = {},
    m = { "Ned Jones", "Bluey Heeler", "Bingo Heeler" }, c = { "SHAMAN", "WARRIOR", "MAGE" }, ro = { "h", "t", "d" },
    e = { { i = 1, n = "One", s = t0 + 100, f = t0 + 300, o = 1 }, { i = 2, n = "Two", s = t0 + 900, f = t0 + 1100, o = 1, k = { 1, 2 } },
          { i = 3, n = "Three", s = t0 + 1900, f = t0 + 2100, o = 1 } },
    l = { { i = 101, e = 1, c = "MAGE", q = 4 }, { i = 7, e = 0, c = "MAGE", q = 2 }, { i = 103, e = 3, c = "MAGE", q = 4 } } }
RN.Nights()[mine.k] = mine
RN.cur = mine.k
local function Theirs(nv, more)
    local m = { t = "RN", rf = RN.RF, n = "Chilli Heeler@2", r = "bd", p = "d:9", at = t0 + 1800, nv = nv, g = 200, x = {},
        m = { "Chilli Heeler", "Ned Jones", "Bluey Heeler" }, c = { "ROGUE", "SHAMAN", "WARRIOR" }, ro = { "d", "h", "t" },
        e = { { i = 3, n = "Three", s = t0 + 1903, f = t0 + 2101, o = 1 } }, l = { { i = 103, e = 1, c = "MAGE", q = 4 } } }
    if more then m.e[2] = { i = 4, n = "Four", s = t0 + 3000, f = t0 + 3200, o = 1 } end
    return m
end
local before
local whole                      -- (a big message goes in pieces: caught before it is cut up)
ns.Listen("SENT", function(m) if m.t == "RN" then whole = Copy(m) end end)
INJECT("YNM", Msg(Theirs(t0 + 2200)), "GUILD", "Chilli Heeler"); Tick(1)
local n = RN.Nights()["Chilli Heeler@2"]
check(n and #n.e == 3 and n.e[1].i == 1 and n.e[2].i == 2 and n.e[3].i == 3, "the first two bosses stay, boss 3 once")
local function At(e) local s = {} for _, i in ipairs(e.k or {}) do s[#s + 1] = n.m[i] end table.sort(s) return table.concat(s, ",") end
check(n and #n.m == 4 and At(n.e[1]) == "Bingo Heeler,Bluey Heeler,Ned Jones" and At(n.e[2]) == "Bluey Heeler,Ned Jones",
    "with who was there for each")
check(n and #n.e == 3 and At(n.e[3]) == "Bluey Heeler,Chilli Heeler,Ned Jones", "boss 3's own people unchanged")
local loot = {}
for _, l in ipairs(n and n.l or {}) do loot[#loot + 1] = l.i .. "@" .. l.e end
table.sort(loot)
check(table.concat(loot, " ") == "101@1 103@3 7@0", "the loot with its boss, none twice (" .. table.concat(loot, " ") .. ")")
check(n and n.at == t0 and n.g == 500, "from when the raid began, the bigger gold")
Tick(60)
check(whole and whole.n == "Chilli Heeler@2" and #whole.e == 3 and whole.nv > t0 + 2200, "the whole record goes out, as a newer version")
INJECT("YNM", Msg(Theirs(now, true)), "GUILD", "Chilli Heeler"); Tick(1)
n = RN.Nights()["Chilli Heeler@2"]
check(n and #n.e == 4 and n.e[1].i == 1 and n.e[4].i == 4, "their next version (still without them): they stay, boss 4 added")
RN.cur = nil

---------------------------------------------------------------------------------------------------
-- 2. Back in the raid after a disconnect: the saved list is empty until the game answers.
for k in pairs(RN.Nights()) do RN.Nights()[k] = nil end
local SAVED, answers = {}, 0
function GetNumSavedInstances() return #SAVED end
function GetSavedInstanceInfo(i) return SAVED[i].name, 1, 3600, 0, true, false, 0, true, 10, "", #SAVED[i].b, 0 end
function GetSavedInstanceEncounterInfo(i, j) local b = SAVED[i].b[j] if b then return b[1], nil, b[2] end end
function RequestRaidInfo() answers = answers + 1 end
local realHere = RN.Here
RN.Here = function() return "hy" end
FAKE.group = 2; FAKE.party = { "Bluey Heeler" }
local r = RN.Check()
check(r ~= nil and answers == 1, "(a record starts and asks for the saved list)")
SAVED = { { name = "Hyjal Summit", b = { { "Rage Winterchill", true }, { "Anetheron", false } } } }
FireEvent("UPDATE_INSTANCE_INFO"); Tick(1)
check(r and #r.e == 0, "a boss from an earlier day isn't a kill now")
SAVED[1].b[2][2] = true
FireEvent("UPDATE_INSTANCE_INFO"); Tick(1)
check(r and #r.e == 1 and r.e[1].n == "Anetheron", "one that falls afterwards is")
RN.Here, RN.cur, RequestRaidInfo = realHere, nil, nil
for k in pairs(RN.Nights()) do RN.Nights()[k] = nil end

---------------------------------------------------------------------------------------------------
-- 3. The loot master I picked, for a late joiner and one who reloaded.
local Raids = ns.Raids
FAKE.leader = true
FireEvent("GROUP_ROSTER_UPDATE"); Tick(1)
check(Raids.PickLootMaster("Bluey Heeler"), "(I pick Bluey)")
before = #SENT
FAKE.group = 3; FAKE.party = { "Bluey Heeler", "Bingo Heeler" }
FireEvent("GROUP_ROSTER_UPDATE"); Tick(8)
local rlm = Sent("RLM", before + 1)
check(#rlm == 1 and rlm[1]._target == "Bingo Heeler" and rlm[1].w == "Bluey Heeler", "Bingo joins: hears it, only them")
before = #SENT
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION, ask = true }), "GUILD", "Bluey Heeler")
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION, ask = true }), "GUILD", "Chilli Heeler"); Tick(10)
rlm = Sent("RLM", before + 1)
check(#rlm == 1 and rlm[1]._target == "Bluey Heeler", "Bluey logs back in: hears it; Chilli, not in the group, doesn't")
FAKE.leader = false; FAKE.groupLeader = "Bingo Heeler"
FireEvent("GROUP_ROSTER_UPDATE"); Tick(1)
INJECT("YNM", Msg({ t = "RLM", w = "Bluey Heeler" }), "WHISPER", "Chilli Heeler"); Tick(1)
check(Raids.PickedLootMaster() == nil, "a whispered pick from someone who doesn't lead: ignored")
INJECT("YNM", Msg({ t = "RLM", w = "Bluey Heeler" }), "WHISPER", "Bingo Heeler"); Tick(1)
check(Raids.PickedLootMaster() == "Bluey Heeler", "from the leader: taken")

---------------------------------------------------------------------------------------------------
-- 5. Thursday and the Monday after are one raid week.
local RS = ns.RaidStats
local wk = RS.WeekStart(RS.Week(now) - 2)
local function Raid(k, at) return { k = k, r = "bd", p = "d:" .. k, at = at, nv = 1, m = { "Ned Jones" }, c = { "SHAMAN" }, ro = { "h" }, x = {}, g = 0, l = {},
    e = { { i = 1, n = "One", s = at + 10, f = at + 100, o = 1 } } } end
local spread = 0
for d = 0, 5 do     -- (whichever day the reset is, one of these pairs crosses a Monday)
    local a = RN.Attendance(nil, { a = Raid("a", wk + d * DAY + 3600), b = Raid("b", wk + (d + 1) * DAY + 3600) })
    spread = math.max(spread, a["Ned Jones"].weeks)
end
check(spread == 1, "two raids inside one reset: one week")

---------------------------------------------------------------------------------------------------
-- 6. A backup from before my old records were folded.
local M = RN.Mine()
local oldAt = now - (RN.KEEP_DAYS - 1) * DAY
M["x@1"] = { r = "bd", at = oldAt, p = { { i = 1, n = "One", o = 1, s = oldAt + 10, f = oldAt + 110, dd = 5000, dead = 0 } }, l = { { i = 9, q = 4 } } }
M["x@2"] = { r = "bd", at = oldAt, p = { { i = 2, n = "Two", o = 0, s = oldAt + 10, f = oldAt + 110, dd = 5000, dead = 1 } }, l = {} }
local code = RN.MeBackup()
M["x@1"].at, M["x@2"].at = oldAt - 2 * DAY, oldAt - 2 * DAY
RN.Prune()
local T = RN.MineTotals()
local kills, wipes, items = T.kills["bd:1"], T.wipes["bd:2"], T.items
check(kills == 1 and wipes == 1 and items == 1, "(folded once)")
check(RN.MeRestore(code) == true, "(the old code pastes in)")
for _, me in pairs(RN.Mine()) do me.at = math.min(me.at, oldAt - 2 * DAY) end
RN.Prune()
check(T.kills["bd:1"] == 1 and T.wipes["bd:2"] == 1 and T.items == 1 and #RN.MineHist()["bd:1"] == 1, "pasted and folded again: still counted once")

---------------------------------------------------------------------------------------------------
-- 7 and 8. Lineups of raids posted in the addon.
local C = ns.Calendar
local at = now + DAY
INJECT("YNM", Msg({ t = "EVT", id = 3, ev = now, ti = "Hyjal", at = at, k = "r", rd = "hy", ld = "", ln = {}, lv = now - 50 }), "GUILD", "Bluey Heeler"); Tick(1)
local e = C.Store()["Bluey Heeler:3"]
INJECT("YNM", Msg({ t = "EVT", id = 3, ev = now, ti = "Hyjal", at = at, k = "r", rd = "hy", ld = "", ln = { "Ned Jones" }, lv = now - 10 }), "WHISPER", "Bluey Heeler"); Tick(1)
check(e and e.ln[1] == "Ned Jones" and e.lv == now - 10, "the same raid with a newer lineup: taken")
INJECT("YNM", Msg({ t = "EVT", id = 4, ev = now, ti = "Hyjal", at = at, k = "r", rd = "hy", ld = "Ned Jones" }), "GUILD", "Bluey Heeler"); Tick(1)
check(Raids.SetIn("Bluey Heeler:4", "Bingo Heeler", true), "(I lead Bluey's raid and put Bingo in)")
before = #SENT
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION, ask = true }), "GUILD", "Bluey Heeler"); Tick(20)
local rlu = Sent("RLU", before + 1)
check(#rlu == 1 and rlu[1]._target == "Bluey Heeler" and rlu[1].ln[1] == "Bingo Heeler", "the poster logs in: hears my lineup")
local wkly = { title = "Hyjal", note = "", im = 0, nt = 0, nh = 0, nd = 0, k = "r", rd = "hy", owner = "Ned Jones", id = 8, w = true, at = now - WEEK + DAY, rs = {}, ln = {}, lv = now - WEEK, v = 1 }
for i = 1, 40 do wkly.ln[i] = "Mate" .. i .. " Heeler" end
wkly.rs["Mate1 Heeler"] = { a = "y", at = now + DAY, v = 1 }
C.Store()["Ned Jones:8"] = wkly
check(Raids.StatusOf(wkly, "Mate1 Heeler") == "signed", "In last week, signed up this week: not In yet")
check(Raids.SetIn("Ned Jones:8", "Mate1 Heeler", true) and #wkly.ln == 1 and Raids.StatusOf(wkly, "Mate1 Heeler") == "in", "and there's room for them")

---------------------------------------------------------------------------------------------------
-- 11. Editing a weekly event four weeks on.
local first = now - 4 * WEEK + 2 * 3600
C.Store()["Ned Jones:20"] = { owner = "Ned Jones", id = 20, title = "Dance", at = first, k = "s", w = true, v = first, im = 0, nt = 0, nh = 0, nd = 0,
    note = "", rs = { ["Bluey Heeler"] = { a = "y", at = now + 2 * 3600, v = 1 } }, direct = true }
local ev = C.Store()["Ned Jones:20"]
INJECT("YNM", Msg({ t = "EVT", id = 21, ev = now - 60, ti = "Weekly", at = first, k = "s", w = true }), "GUILD", "Bluey Heeler"); Tick(1)
local theirs = C.Store()["Bluey Heeler:21"]
theirs.rs = { ["Bingo Heeler"] = { a = "y", at = now + 2 * 3600, v = 1 } }
C.Save("Ned Jones:20", { title = "Dance", at = now + 3 * 3600, k = "s", w = true })
check(ev.at == first + 3600 and C.NextAt(ev) == now + 3 * 3600 and #C.Answers(ev, now + 3 * 3600).y == 1, "an hour later, still weekly: this week moves, the answers with it")
C.Save("Ned Jones:20", { title = "Dance", at = now + 3 * 3600, k = "s", w = false })
check(ev.at == now + 3 * 3600 and not ev.w and #C.Answers(ev, ev.at).y == 1, "no longer weekly: this week's stays, with its answers")
INJECT("YNM", Msg({ t = "EVT", id = 21, ev = now, ti = "Weekly", at = now + 2 * 3600, k = "s" }), "GUILD", "Bluey Heeler"); Tick(1)
check(#C.Answers(theirs, now + 2 * 3600).y == 1, "heard from the owner: the same")
C.Store()["Ned Jones:22"] = { owner = "Ned Jones", id = 22, title = "Old weekly", at = first, k = "s", w = true, v = first, im = 0, nt = 0, nh = 0, nd = 0, note = "", rs = {}, direct = true }
local UI = ns.UI
UI.Open("calendar"); Tick(1)
local page
for _, o in ipairs(CREATED) do if o.newBtn and o.form then page = o end end
if page then
    page.mode, page.editKey, page.formLoaded = "edit", "Ned Jones:22", false
    UI.Dirty(); Tick(1)
    check(page.formDay and date("%Y-%m-%d", page.formDay) == date("%Y-%m-%d", now + 2 * 3600), "the form opens on this week's date")
else check(false, "(the calendar page)") end

---------------------------------------------------------------------------------------------------
-- 9. A withdrawn challenge, two days later.
local X = ns.ClanChallenge
X.Store()["Ned Jones:30"] = { owner = "Ned Jones", id = 30, r = "Orc", st = "w", at = now - 3 * DAY, ev = now - 2 * DAY, direct = true }
ns.Fire("ROSTER"); Tick(1)
check(X.Store()["Ned Jones:30"] ~= nil, "still remembered as withdrawn")
X.Take("Bluey Heeler", { o = "Ned Jones", id = 30, r = "Orc", st = "o", at = now - 3 * DAY, ev = now - 3 * DAY }, false)
check((X.Store()["Ned Jones:30"] or {}).st == "w", "so an old copy doesn't open it again")
X.Store()["Ned Jones:30"].at = now - 15 * DAY
ns.Fire("ROSTER"); Tick(1)
check(X.Store()["Ned Jones:30"] == nil, "gone once nobody can hold it open")

---------------------------------------------------------------------------------------------------
-- 10. A streamer I last saw live yesterday is live again.
local B = ns.Board
B.Store().streamers["Bluey Heeler"] = { tw = "bluey", when = "", about = "", live = true, liveAt = now - DAY, ev = now - DAY, direct = true }
INJECT("YNM", Msg({ t = "BRD", k = "strm", ev = now, tw = "bluey", when = "", about = "", live = true }), "GUILD", "Bluey Heeler"); Tick(1)
local s = B.Store().streamers["Bluey Heeler"]
check(s.live and GetServerTime() - s.liveAt < 60, "live now, from now")
local was = s.liveAt
Tick(30)
INJECT("YNM", Msg({ t = "BRD", k = "strm", ev = now + 5, tw = "bluey", when = "Fridays", about = "", live = true }), "GUILD", "Bluey Heeler"); Tick(1)
check(B.Store().streamers["Bluey Heeler"].liveAt == was, "the same stream, card changed: keeps its start")

---------------------------------------------------------------------------------------------------
-- 12. Ten welcomes this hour.
local W = ns.GuildWelcome
local realGet, realPosters = W.Get, W.Posters
W.Get = function() return { on = true, gc = true, wr = 1, m = "Welcome %n" } end
local posts = {}
for i = 1, 10 do posts[i] = GetServerTime() - i end
ns.db.chars[ns.me].welPosts = posts
W.Posters = function() return { ns.me, "Bluey Heeler" } end
before = #SENT
W.OnJoin("Newbie One"); Tick(6)
check(#Sent("MSW", before + 1) == 0, "at the limit: I don't say it's done, so the next in line welcomes them")
ns.db.chars[ns.me].welPosts = {}
W.OnJoin("Newbie Two"); Tick(6)
check(#Sent("MSW", before + 1) == 1, "under it: posted and told")
W.Get, W.Posters = realGet, realPosters

---------------------------------------------------------------------------------------------------
-- 13. Part of the roster.
local G = ns.Guild
G.Scan()
local all, realNum = #G.list, GetNumGuildMembers
GetNumGuildMembers = function() return 1 end
local realInfo = GetGuildRosterInfo
GetGuildRosterInfo = function(i) if i == 1 then return nil end return realInfo(i) end
G.Scan()
check(#G.list == all and G.IsMember("Bluey Heeler"), "a part read loses nobody")
Tick(400); G.Scan()
check(not G.IsMember("Bluey Heeler"), "not for ever")
GetNumGuildMembers, GetGuildRosterInfo = realNum, realInfo
G.Scan()
local gone = table.remove(FAKE.roster)
G.Scan()
check(#G.list == all - 1, "a full read without them: they've left")
FAKE.roster[#FAKE.roster + 1] = gone
G.Scan()

---------------------------------------------------------------------------------------------------
-- 4 (recipe sharing on every character) and the pick through a /reload.
local chars = ns.db.chars
chars["Alt Jones"] = { profs = { [164] = { i = { 1 } } }, pv = 1000, told = true }
FireEvent("PLAYER_LOGOUT")
LOGGED_IN = false
YeahNahMateDB = Copy(YeahNahMateDB)
ns.Comm.Send = function() return false end
local two = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
local realGUID = UnitGUID
UnitGUID = function() end           -- (or the fake roster says at once that I'm Ned)
two.me = "Alt Jones"
two.Fire("LOGIN"); Tick(1)
local alt = two.db.chars["Alt Jones"]
check(alt.pv > 1000 and not two.Prof.Sharing(), "sharing went off on my main: my alt's hello says so with a newer version")
local pv = alt.pv
Tick(5)
two.me = "Alt Jones"
two.Fire("LOGIN"); Tick(1)
check(alt.pv == pv, "once")
UnitGUID = realGUID
two.me = ns.me
two.Fire("LOGIN"); Tick(8)
check(two.Raids.PickedLootMaster() == "Bluey Heeler", "the loot master pick is still there after a /reload")

check(#ns.db.errors == 0 and #two.db.errors == 0, "no errors " .. tostring((ns.db.errors[1] or two.db.errors[1] or {}).msg))
