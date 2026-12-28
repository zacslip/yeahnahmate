-- Raid nights (RaidNight.lua): a night starts inside one of our raids in a group, every pull is kept
-- (kill or wipe, fight times, who was there at a kill), loot lines and coin are kept, only the recorder
-- sends (others after a wait), nothing goes during a boss fight, nights from others are checked and the
-- newer one wins, my night takes the recorder's key, log-in catch-up, attendance, and old nights fold
-- into all-time totals.
math.randomseed(21)
YeahNahMateDB = nil
FAKE.myRank = 4
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
-- The fake clock is in 2025 and fake guildies announce this build: no 10 Dec clear, any version records.
ns.RaidNight.FRESH_AT, ns.RaidNight.MIN_VER = 0, "0"
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
-- Raid records here are guild raids (a Discord raid, faked: RaidPlan's own matching is in
-- test_raidnight_discord.lua) in this version's format.
local function Msg(t)
    t.v = 1
    if t.t == "RN" then t.rf = t.rf or 2; t.p = t.p or "d:77" end
    return Ser:Serialize(t)
end
-- Every message we sent (a raid night is long: AceComm splits it, so SENT's pieces don't parse alone).
local OUT = {}
local function Sent(t, from)
    local list = {}
    for i = (from or 1), #OUT do
        if OUT[i].t == t then list[#list + 1] = OUT[i] end
    end
    return list
end
local RN = ns.RaidNight
ns.RaidPlan.FindTeam = function(code, now) return { plan = { raid = { id = "77" }, start = now }, teams = 1, bench = 0 } end
ns.RaidPlan.DiscordRole = function() return "" end
ns.Listen("SENT", function(m) OUT[#OUT + 1] = m end)
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION }), "GUILD", "Bluey Heeler")
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION }), "GUILD", "Chilli Heeler")
Tick(15)

-- The game: where I am, classes, who's online.
local INST = { "Kalimdor", "none" }
function GetInstanceInfo() return INST[1], INST[2], 0, "", 10, 0, false, 1 end
local CLASS = { player = "SHAMAN" }
function UnitClass(u)
    local name = u == "player" and ns.me or (FAKE.party and FAKE.party[tonumber(u:match("(%d+)$") or 0)])
    local c = CLASS[u] or (name == "Bluey Heeler" and "WARRIOR") or (name == "Chilli Heeler" and "PRIEST") or "MAGE"
    return c, c, 1
end
local OFFLINE = {}
function UnitIsConnected(u) return not OFFLINE[u] end
LOOT_ITEM, LOOT_ITEM_SELF = "%s receives loot: %s.", "You receive loot: %s."
LOOT_ITEM_MULTIPLE, LOOT_ITEM_SELF_MULTIPLE = "%s receives loot: %sx%d.", "You receive loot: %sx%d."
LOOT_MONEY_SPLIT, YOU_LOOT_MONEY = "Your share of the loot is %s.", "You loot %s"
GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = "%d Gold", "%d Silver", "%d Copper"
local function Link(id, q)
    local hex = ({ [2] = "1eff00", [3] = "0070dd", [4] = "a335ee" })[q] or "ffffff"
    return "|cff" .. hex .. "|Hitem:" .. id .. "::::::::60:::::|h[Item " .. id .. "]|h|r"
end

-- Not in a raid: no night.
check(RN.Check() == nil, "outside a raid: no night")
INST = { "Barrow Deeps", "raid" }
check(RN.Check() == nil, "inside a raid but alone: no night")
check(RN.CodeFor("The Barrow Deeps") == "bd" and RN.CodeFor("onyxia's lair") == "on" and RN.CodeFor("Molten Core") == nil,
    "raid names match loosely (case, 'The', punctuation)")
check(RN.CodeFor("The Battle for Mount Hyjal") == "hy" and RN.CodeFor("Barrow Deeps: Lower Halls") == "bd",
    "a different name with our raid's word in it still matches (barrow, hyjal, onyxia)")

-- A party inside Barrow Deeps, Bluey leads (has the addon): Bluey records, not me.
FAKE.group, FAKE.party = 3, { "Bluey Heeler", "Chilli Heeler" }
FAKE.groupLeader, FAKE.leader = "Bluey Heeler", false
FireEvent("GROUP_ROSTER_UPDATE")
local n = RN.Current()
check(n and n.r == "bd" and n.mine, "in a group inside Barrow Deeps: my night starts")
check(RN.Recorder() == "Bluey Heeler", "the leader with the addon records")

-- A wipe, then a kill. Fight times kept; nothing sent by me during or right after (not the recorder).
local before = #OUT
FireEvent("ENCOUNTER_START", 3001, "Gravelord", 1, 10)
FAKE.chatLocked = true
Tick(40)
FireEvent("ENCOUNTER_END", 3001, "Gravelord", 1, 10, 0)
FAKE.chatLocked = false
check(#n.e == 1 and n.e[1].o == 0 and n.e[1].f - n.e[1].s == 40, "a wipe is kept with its fight time (40 s)")
check(#Sent("RN", before + 1) == 0, "not the recorder: nothing sent straight away")
Tick(RN.FALLBACK + 25)
local fb = Sent("RN", before + 1)
check(#fb == 1 and #fb[1].e == 1, "the recorder stayed quiet: my copy goes after the wait")
before = #OUT
FireEvent("ENCOUNTER_START", 3001, "Gravelord", 1, 10)
Tick(90)
OFFLINE.party2 = true
FireEvent("ENCOUNTER_END", 3001, "Gravelord", 1, 10, 1)
check(#n.e == 2 and n.e[2].o == 1 and n.e[2].f - n.e[2].s == 90, "the kill is kept (90 s)")
check(#n.m == 3 and n.c[1] ~= nil, "members kept with their classes (" .. #n.m .. ")")
local chilli
for i, k in ipairs(n.m) do if k == "Chilli Heeler" then chilli = i end end
local k = n.e[2].k
local present = {}
for _, i in ipairs(k or {}) do present[i] = true end
check(k and #k == 2 and not present[chilli], "offline Chilli wasn't there at the kill")

-- The recorder's copy arrives: no copy of mine; my night takes Bluey's key.
local theirs = { t = "RN", n = "Bluey Heeler@" .. n.at, r = "bd", at = n.at, m = n.m, c = n.c, ro = n.ro, x = {},
    e = n.e, l = {}, g = 0, nv = GetServerTime() }
Tick(5)
INJECT("YNM", Msg(theirs), "GUILD", "Bluey Heeler")
Tick(RN.FALLBACK + 25)
check(#Sent("RN", before + 1) == 0, "the recorder's copy came: I send nothing")
check(RN.cur == theirs.n and RN.Current().mine, "my night now has the recorder's key")
n = RN.Current()

-- Loot: a boss drop (just after the kill), a trash rare, a trash uncommon (kept too, Zacslip 10 Dec), coin.
FireEvent("CHAT_MSG_LOOT", "Bluey Heeler receives loot: " .. Link(5001, 4) .. ".")
FireEvent("CHAT_MSG_LOOT", "You receive loot: " .. Link(5002, 2) .. "x2.")
check(#n.l == 2 and n.l[1].e == 2 and n.l[1].c == "WARRIOR" and n.l[1].q == 4, "a boss epic: from the kill, Bluey's class")
check(n.l[2].c == "SHAMAN" and n.l[2].e == 2, "my own uncommon right after the kill counts (boss)")
Tick(RN.LOOT_WIN + 10)
FireEvent("CHAT_MSG_LOOT", "Chilli Heeler receives loot: " .. Link(5003, 2) .. ".")
FireEvent("CHAT_MSG_LOOT", "Chilli Heeler receives loot: " .. Link(5004, 3) .. ".")
check(#n.l == 4 and n.l[3].e == 0 and n.l[3].q == 2 and n.l[4].e == 0 and n.l[4].q == 3 and n.l[3].c == "PRIEST",
    "later: trash uncommon and rare both kept")
FireEvent("CHAT_MSG_MONEY", "Your share of the loot is 1 Gold, 20 Silver.")
check(n.g == 12000 * 3, "coin: my share times the group (" .. tostring(n.g) .. ")")

-- Now I lead: I record and send at once; held during a boss fight, sent after.
FAKE.groupLeader, FAKE.leader = nil, true
OFFLINE.party2 = nil                -- Chilli is back
check(RN.Recorder() == ns.me, "leading: I record")
before = #OUT
FireEvent("ENCOUNTER_START", 3002, "Lady Vesh", 1, 10)
FAKE.chatLocked = true
Tick(60)
FireEvent("ENCOUNTER_END", 3002, "Lady Vesh", 1, 10, 1)
Tick(1)
check(#Sent("RN", before + 1) == 0, "the boss lock is on: held")
FAKE.chatLocked = false
Tick(5)
local out = Sent("RN", before + 1)
check(#out == 1 and #out[1].e == 3 and #out[1].l == 4 and out[1].n == theirs.n, "sent once the lock lifts: the whole night")
check(type(out[1].dg) == "string" and out[1].dg:find("roster", 1, true), "it says how the group's names matched (" .. tostring(out[1].dg) .. ")")
-- Loot between pulls goes out too, once, LOOT_SEND later (a trash run's loot reached nobody, 10 Dec).
Tick(RN.LOOT_SEND + 1)                   -- (the earlier loot's send goes first)
before = #OUT
FireEvent("CHAT_MSG_LOOT", "Chilli Heeler receives loot: " .. Link(5005, 2) .. ".")
FireEvent("CHAT_MSG_LOOT", "Chilli Heeler receives loot: " .. Link(5006, 2) .. ".")
Tick(RN.LOOT_SEND - 5)
check(#Sent("RN", before + 1) == 0, "trash loot: not sent at once")
Tick(10)
out = Sent("RN", before + 1)
check(#out == 1 and #out[1].l == 6, "trash loot: one send a couple of minutes later, with both drops")
check(out[1].nv > theirs.nv, "with a newer version")

-- Someone else's night: must be in it; newer wins; junk dropped.
local other = { t = "RN", n = "Bingo Heeler@100", p = "d:78", r = "on", at = GetServerTime() - 86400, m = { "Bingo Heeler" },
    c = { "DRUID" }, ro = { "h" }, x = { "MAGE" }, e = { { i = 1084, n = "Onyxia", s = GetServerTime() - 86000, f = GetServerTime() - 85700, o = 1 } },
    l = { { i = 17078, e = 1, c = "DRUID", q = 4 } }, g = 500, nv = GetServerTime() - 85000 }
INJECT("YNM", Msg(other), "GUILD", "Chilli Heeler"); Tick(1)
check(RN.Nights()[other.n] == nil, "a night from someone who wasn't in it is dropped")
INJECT("YNM", Msg(other), "GUILD", "Bingo Heeler"); Tick(1)
local got = RN.Nights()[other.n]
check(got and got.e[1].n == "Onyxia" and got.l[1].i == 17078 and not got.mine, "Bingo's Onyxia night is kept")
local older = {}
for kk, v in pairs(other) do older[kk] = v end
older.nv, older.g = other.nv - 10, 1
INJECT("YNM", Msg(older), "GUILD", "Bingo Heeler"); Tick(1)
check(RN.Nights()[other.n].g == 500, "an older copy doesn't replace it")
local bad = { t = "RN", n = "x@1", r = "zz", at = GetServerTime(), nv = GetServerTime() }
INJECT("YNM", Msg(bad), "GUILD", "Bingo Heeler"); Tick(1)
check(RN.Nights()["x@1"] == nil, "an unknown raid is dropped")
local dup = { t = "RN", n = "y@1", r = "bd", at = GetServerTime(), nv = GetServerTime(), m = { "Bingo Heeler", "Bingo Heeler" } }
INJECT("YNM", Msg(dup), "GUILD", "Bingo Heeler"); Tick(1)
check(RN.Nights()["y@1"] == nil, "a night with a name twice is dropped (indexes wouldn't line up)")

-- Attendance: credit only at kills, offline not counted, no bench credit.
local att = RN.Attendance(GetServerTime() - 28 * 86400)
check(att[ns.me] and att[ns.me].nights == 1 and att[ns.me].kills == 2, "me: 1 night, 2 kills")
check(att["Chilli Heeler"] and att["Chilli Heeler"].kills == 1, "Chilli: offline at the first kill, 1 kill")
check(att["Bingo Heeler"] and att["Bingo Heeler"].kills == 1 and att["Bingo Heeler"].weeks == 1, "Bingo: Onyxia, 1 week")

-- Log-in catch-up: Bluey holds other nights and gets asked; answers carry only what I lack.
before = #OUT
ns.Fire("LOGIN")
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION, ask = true, rnh = 12345 }), "GUILD", "Bluey Heeler")
Tick(10)
local ask = Sent("RNQ", before + 1)
check(#ask == 1 and ask[1].h[theirs.n] ~= nil, "after log-in I ask Bluey, saying what I hold")
before = #OUT
INJECT("YNM", Msg({ t = "RNQ", h = { [theirs.n] = RN.Nights()[theirs.n].nv } }), "WHISPER", "Chilli Heeler"); Tick(30)
local ans = Sent("RN", before + 1)
check(#ans == 1 and ans[1].n == other.n, "Chilli asks: only the night they lack goes (" .. #ans .. ")")

-- Fold: a night older than the keep time is folded into all-time totals, then gone.
local old = RN.Nights()[other.n]
old.at = GetServerTime() - (RN.KEEP_DAYS + 1) * 86400
check(RN.Prune() == 1 and RN.Nights()[other.n] == nil, "an old night is pruned")
local T = RN.Totals()
check(T.nights.on == 1 and T.kills["on:1084"] == 1 and T.items[17078] == 1 and T.fightBest["on:1084"] == 300,
    "and folded into all-time: night, kill, item, best fight")
check(T.class.DRUID == 1 and T.class.MAGE == 1 and T.gold.on == 500, "classes (guild and not) and coin too")

-- Dev nights never leave this screen.
local devN = { k = "dev@1", r = "hy", at = GetServerTime(), dev = true, m = {}, c = {}, ro = {}, x = {}, e = {}, l = {}, nv = 1 }
before = #OUT
check(RN.Send(devN) == false and #Sent("RN", before + 1) == 0, "a dev night is never sent")
-- The game's damage meter (C_DamageMeter): group totals go on a pull once the fight is over.
local SESS = { { sessionID = 7, name = "Gravelord", durationSeconds = 88 } }
local function Src(t) local out = {} for i, v in ipairs(t) do out[i] = { name = "x" .. i, totalAmount = v } end return out end
local READ = { [0] = { totalAmount = 50000, combatSources = Src({ 30000, 20000 }) }, [2] = { totalAmount = 9000 },
    [7] = { totalAmount = 12000 }, [9] = { totalAmount = 0, combatSources = Src({ 0, 0 }) } }
C_DamageMeter = { GetAvailableCombatSessions = function() return SESS end,
    GetCombatSessionFromID = function(id, kind) return id == 7 and READ[kind] or nil end }
local m = RN.ReadMeter()
check(m and m.dd == 50000 and m.hd == 9000 and m.td == 12000 and m.dn == 2 and m.md == 88,
    "the meter's newest fight: damage, healing, taken, deaths (rows), length")
local e1 = { s = 100, f = 190 }
check(RN.MeterOnPull(e1, m) and e1.dd == 50000 and e1.dn == 2, "a pull about as long as the meter's fight takes its numbers")
local e2 = { s = 100, f = 400 }
check(not RN.MeterOnPull(e2, m) and e2.dd == nil, "a 300 s pull doesn't take an 88 s meter fight")
READ[0] = {}; READ[2], READ[9] = nil, nil
check(RN.ReadMeter() == nil, "nothing readable: no numbers")
READ[0] = { totalAmount = 50000 }; READ[2] = { totalAmount = 9000 }; READ[9] = { combatSources = Src({ 0 }) }

-- A real pull: the numbers are read after combat ends, then the night goes (from the recorder).
INST[1], INST[2] = "Onyxia's Lair", "raid"
local cur = RN.Check()
FAKE.combat = true
FireEvent("ENCOUNTER_START", 1084, "Onyxia", 1, 40)
Tick(88)
FireEvent("ENCOUNTER_END", 1084, "Onyxia", 1, 40, 1)
local pe = cur and cur.e[#cur.e]
Tick(5)
check(pe and pe.dd == nil, "still in combat: not read yet")
FAKE.combat = false
Tick(5)
check(pe and pe.dd == 50000 and pe.hd == 9000 and pe.dn == 1, "out of combat: the pull has the meter's numbers")
local packed = { t = "RN", n = cur.k, r = cur.r, at = cur.at, nv = cur.nv, m = cur.m, c = cur.c, ro = cur.ro, x = {}, e = cur.e, l = {} }
local back = RN.Clean(packed)
local be = back and back.e[#back.e]
check(be and be.dd == 50000 and be.hd == 9000 and be.td == 12000 and be.dn == 1 and be.md == 88, "the numbers survive the trip")
packed.e[#packed.e].dd = "lots"
be = RN.Clean(packed).e[#packed.e]
check(be.dd == nil and be.hd == 9000, "a bad number is dropped, the rest kept")
packed.e[#packed.e].dd = 50000
local T2 = {}
RN.Fold(back, T2)
check(T2.damage["on:1084"] == 50000 and T2.deaths["on:1084"] == 1 and T2.meterN["on:1084"] == 1,
    "all-time totals add up the meter's numbers")

-- Every player's row by name (the stats pages, 12 Dec) and my own row (the You page: kept here, never sent).
READ[0] = { totalAmount = 50000, combatSources = {
    { name = "A", classFilename = "MAGE", totalAmount = 30000, isLocalPlayer = true },
    { name = "B", classFilename = "MAGE", totalAmount = 15000 }, { name = "C", classFilename = "PRIEST", totalAmount = 5000 },
    { name = "Wolf", totalAmount = 999 } } }                  -- a pet: no player class
READ[2] = { totalAmount = 9000, combatSources = { { name = "C", classFilename = "PRIEST", totalAmount = 8000 },
    { name = "A", classFilename = "MAGE", totalAmount = 1000, isLocalPlayer = true } } }
READ[7] = { totalAmount = 12000, combatSources = { { name = "A", classFilename = "MAGE", totalAmount = 4000, isLocalPlayer = true } } }
READ[9] = { combatSources = { { name = "A", isLocalPlayer = true, deathTimeSeconds = 61.6 } } }
-- The extra lists (6 Dec): absorbs and interrupts given (I'm not on the interrupt list = 0), dispels
-- and avoidable damage not given (left out, not 0).
READ[4] = { totalAmount = 2500, combatSources = { { name = "A", classFilename = "MAGE", totalAmount = 2500, isLocalPlayer = true } } }
READ[5] = { totalAmount = 3, combatSources = { { name = "B", classFilename = "MAGE", totalAmount = 3 } } }
FireEvent("ENCOUNTER_START", 1084, "Onyxia", 1, 40)
Tick(88)
FireEvent("ENCOUNTER_END", 1084, "Onyxia", 1, 40, 1)
Tick(10)
local pc = cur.e[#cur.e]
local rowBy = {}
for _, r in ipairs(RN.DecodeRows(cur, pc)) do rowBy[r.name] = r end
check(rowBy.A and rowBy.A.class == "MAGE" and rowBy.A.dd == 30000 and rowBy.A.hd == 1000 and rowBy.A.td == 4000 and rowBy.A.dn == 1
    and rowBy.B and rowBy.B.dd == 15000 and rowBy.B.dn == 0 and rowBy.C and rowBy.C.class == "PRIEST" and rowBy.C.dd == 5000
    and rowBy.C.hd == 8000, "every player's row by name: damage, healing, taken, deaths")
check(rowBy.Wolf == nil and not (cur.w and table.concat(cur.w, ";"):find("Wolf", 1, true)), "a pet isn't a player: left out")
check(pc.cm == nil, "no class sums any more")
local mineRec = RN.Mine()[cur.k]
local mp = mineRec and mineRec.p[#mineRec.p]
check(mp and mp.dd == 30000 and mp.hd == 1000 and mp.td == 4000 and mp.dead == 1 and mp.n == "Onyxia" and mp.o == 1,
    "my own row goes into my own record")
check(mp and mp.ab == 2500 and mp.ic == 0 and mp.dp == nil and mp.av == nil, "absorbs 2500, interrupts 0, dispels and avoidable not given")
check(mp and mp.gd == 50000 and mp.gh == 9000 and mp.dt == 62, "the group's totals (for my share) and when I died (62 s in)")
READ[4], READ[5] = nil, nil
local back2 = RN.Clean({ t = "RN", n = cur.k, r = cur.r, at = cur.at, nv = cur.nv, m = cur.m, c = cur.c, ro = cur.ro, x = {}, e = cur.e, l = {},
    w = cur.w, wc = cur.wc })
local rb = back2 and RN.DecodeRows(back2, back2.e[#back2.e]) or {}
check(#rb == 3 and rb[1].name == "A" and rb[1].dd == 30000 and back2.wc[rb[1].i] == "MAGE", "the players' rows survive the trip")
check(RN.D36(RN.B36(2 ^ 40)) == 2 ^ 40 and RN.D36(RN.B36(4294967296 + 5)) == 4294967301 and RN.D36("zzzzzzzzz") == nil
    and RN.D36("a!") == nil, "base 36 there and back, past 4294967295 too; too long or junk: nothing")
check(RN.Clean({ t = "RN", n = cur.k, r = cur.r, at = cur.at, nv = cur.nv, m = cur.m, c = cur.c, ro = cur.ro, x = {}, e = cur.e, l = {} })
    .e[#cur.e].pm == nil, "rows without the names are dropped")
local bad = RN.Clean({ t = "RN", n = cur.k, r = cur.r, at = cur.at, nv = cur.nv, m = cur.m, c = cur.c, ro = cur.ro, x = {},
    w = { "A|cffff0000", { "junk" }, "B-SERVER1Realm1PvE" }, wc = { "MAGE", "NOTACLASS", "PRIEST" },
    e = { { i = 1, s = 1, f = 2, o = 1, pm = "9:1:1:1:1,1:x!:1:1:1,1:5:5:5:0,1:6:6:6:0,2:zzzzzzzzzzz:1:1:1,2:7:7:7:0,3:a:b:c:0" } }, l = {} })
local br = bad and RN.DecodeRows(bad, bad.e[1]) or {}
check(bad and bad.w[1] == "Acffff0000" and bad.w[2] == "?" and bad.w[3] == "B" and bad.wc[2] == "?",
    "names: no colour codes, a junk one kept as ? (places line up), realm cut")
check(#br == 2 and br[1].name == "Acffff0000" and br[1].dd == 5 and br[2].name == "B" and br[2].dd == 10 and br[2].td == 12,
    "junk rows dropped: unknown place, bad number, a second row for one name, too big a number, a broken name")
-- An older recorder's copy (no rows) keeps the rows my copy has for the same pulls.
local older = RN.Clean({ t = "RN", n = cur.k, r = cur.r, at = cur.at, nv = cur.nv + 5, m = cur.m, c = cur.c, ro = cur.ro, x = {},
    e = cur.e, l = {} })
for _, e in ipairs(older.e) do e.pm = nil end
older.w, older.wc = nil, nil
RN.Take(older, "Bluey Heeler")
local kept = RN.Nights()[cur.k]
check(kept == older and kept.e[#kept.e].pm and #RN.DecodeRows(kept, kept.e[#kept.e]) == 3, "a copy without rows keeps mine")
cur = kept
-- Too big for 16 parts: players' rows of the oldest wipes are left out of the message, not the record.
do
    local big = { k = "big@1", r = "bd", at = cur.at, nv = cur.nv, m = cur.m, c = cur.c, ro = cur.ro, x = {}, e = {}, l = {}, p = cur.p, pa = cur.pa }
    local rows = {}
    for j = 1, 40 do rows[j] = { name = "Player " .. j, class = "MAGE", dd = 1e9 + j * 7919, hd = 5e8 + j, td = 3e8 + j, dn = 1 } end
    for j = 1, 60 do big.e[j] = { i = 100 + j, n = "Boss", s = cur.at + j * 100, f = cur.at + j * 100 + 60, o = (j % 5 == 0) and 1 or 0,
        pm = RN.EncodeRows(big, rows) } end
    local was = RN.IsGuild
    RN.IsGuild = function() return true end
    local before = #OUT
    local ok = RN.Send(big)
    RN.IsGuild = was
    local parts, gone = 0, 0
    for j = before + 1, #OUT do if OUT[j].t == "RNP" then parts = parts + 1 end end
    for _, e in ipairs(big.e) do if not e.pm then gone = gone + 1 end end
    check(ok and parts > 0 and parts <= RN.MAX_PARTS and gone == 0, "a huge record still goes (" .. parts .. " parts), the record keeps every row")
end
-- My numbers are never in a message: send the night and look through everything ever sent.
RN.Send(cur)
Tick(30)
local function Has(t, depth)
    if depth > 8 or type(t) ~= "table" then return false end
    for k, v in pairs(t) do
        if k == "dead" or k == "dt" or k == "gd" or k == "ab" or k == "raidMe" or k == "raidMeHist" or k == "raidMeTotals" or v == 30000 or Has(v, depth + 1) then return true end
    end
    return false
end
-- The kept kill history and a backup code never leave either (5 Dec).
RN.MineHist()["bd:1"] = { { at = 1, secs = 10, dd = 30000, dead = 0 } }
local code = RN.MeBackup()
local leaked = false
-- (The Ladder's own count of all deaths is shared on purpose: tests/test_ladder.lua lists all it may send.)
for _, msg in ipairs(OUT) do if msg.t ~= "LAD" and Has(msg, 0) then leaked = true end end
for _, m in ipairs(SENT) do if type(m.text) == "string" and m.text:find("YNMYOU1:", 1, true) then leaked = true end end
check(type(code) == "string" and code:find("^YNMYOU1:"), "a backup code is made")
check(not leaked and #OUT > 0, "my own numbers never appear in a sent message")
-- Loot I got and the night's new key: my record followed Bluey's key (the earlier night).
local bm = RN.Mine()[theirs.n]
check(bm and #bm.p >= 2 and bm.p[1].o == 0 and bm.p[2].o == 1, "my record moved to the recorder's key with my pulls")
check(bm and #bm.l == 1 and bm.l[1].i == 5002 and bm.l[1].b == "Gravelord", "my own loot is in it (only mine, with its boss)")
check(RN.Mine()[ns.me .. "@" .. theirs.at] == nil, "nothing left under my old key")
-- The fight probe (13 Dec): each pull notes how the meter cut it, and it goes with the record.
local OVERALL = 1000
C_DamageMeter.GetCombatSessionFromType = function(kind) return kind == 0 and { totalAmount = OVERALL } or nil end
C_DamageMeter.GetCombatSessionFromID = function(_, kind) return READ[kind] end
FAKE.combat = false
FireEvent("PLAYER_REGEN_ENABLED")
Tick(3)                                          -- Overall read between bosses: 1000
SESS = { { sessionID = 7, name = "Gravelord", durationSeconds = 88 } }
FireEvent("ENCOUNTER_START", 1084, "Onyxia", 1, 40)
FAKE.combat = true
Tick(300)
-- The meter cut the pull in two: Onyxia 200 s, then a whelp 40 s; Overall went up by 5000.
SESS = { SESS[1], { sessionID = 8, name = "Onyxia", durationSeconds = 200 }, { sessionID = 9, name = "Onyxian Whelp", durationSeconds = 40 } }
OVERALL = 6000
FireEvent("ENCOUNTER_END", 1084, "Onyxia", 1, 40, 0)
FAKE.combat = false
Tick(3)
local pp = cur.e[#cur.e]
-- 23 Dec (step 2): the two pieces (240 s) are about the pull's 300 s, so they're added up.
local piece = RN.ReadMeter(8)
check(pp.o == 0 and pp.rv == "p" and pp.dd == piece.dd * 2 and pp.md == 240,
    "a 300 s wipe cut into 200 + 40 s: the pieces are added up (" .. tostring(pp.dd) .. ", " .. tostring(pp.md) .. " s)")
check(pp.mr and pp.mr:find("^b7 ") and pp.mr:find(" rpc", 1, true) and pp.mr:find(" n40", 1, true)
    and pp.mr:find(" o5000 a", 1, true) and pp.mr:find("s8:Onyxia:200,9:Onyxian_Whelp:40", 1, true), "the note: " .. tostring(pp.mr))
SESS[4] = { sessionID = 10, name = "Onyxia", durationSeconds = 12 }
Tick(6)
check(pp.mr:find(" +8:Onyxia:200,9:Onyxian_Whelp:40,10:Onyxia:12", 1, true), "a fight that turns up later is added")
local fl = YeahNahMateDB.ideaprobe.fights
check(fl and fl[#fl].mr == pp.mr and fl[#fl].b == "Onyxia", "kept on this PC too")
packed = { t = "RN", n = cur.k, r = cur.r, at = cur.at, nv = cur.nv, m = cur.m, c = cur.c, ro = cur.ro, x = {}, e = cur.e, l = {} }
check(RN.Clean(packed).e[#cur.e].mr == pp.mr and RN.Clean(packed).e[#cur.e].rv == "p", "the note and how it was read survive the trip")
packed.e[#packed.e].rv = "junk"
check(RN.Clean(packed).e[#cur.e].rv == nil, "a junk 'how' is dropped")
packed.e[#packed.e].rv = "p"

-- 23 Dec (step 2), from the second week of fight notes (private PLAN_fight_readings.md).
-- A meter with real fights: each session has its own players; Overall is its own reading.
local FIGHTS, OV = {}, {}
local function Fight(id, name, secs, a, b, healA, deadA)
    FIGHTS[id] = { [0] = { totalAmount = a + b, combatSources = {
            { name = "A", classFilename = "MAGE", totalAmount = a, isLocalPlayer = true },
            { name = "B", classFilename = "PRIEST", totalAmount = b } } },
        [2] = { totalAmount = healA, combatSources = { { name = "A", classFilename = "MAGE", totalAmount = healA, isLocalPlayer = true } } },
        [9] = { combatSources = deadA and { { name = "A", isLocalPlayer = true, deathTimeSeconds = deadA } } or {} } }
    return { sessionID = id, name = name, durationSeconds = secs }
end
local function Overall(a, b, heal)
    OV = { [0] = { totalAmount = a + b, combatSources = { { name = "A", classFilename = "MAGE", totalAmount = a, isLocalPlayer = true },
            { name = "B", classFilename = "PRIEST", totalAmount = b } } },
        [2] = { totalAmount = heal, combatSources = { { name = "A", classFilename = "MAGE", totalAmount = heal, isLocalPlayer = true } } },
        [9] = { combatSources = {} } }
end
C_DamageMeter = { GetAvailableCombatSessions = function() return SESS end,
    GetCombatSessionFromID = function(id, kind) return FIGHTS[id] and FIGHTS[id][kind] or nil end,
    GetCombatSessionFromType = function(t, kind) return t == 0 and OV[kind] or nil end }
-- AddMeter: pieces in order, players by name, my first death counted from the pull's start.
local sum = RN.AddMeter(RN.AddMeter(nil, { dd = 10, md = 60, pr = { { name = "A", class = "MAGE", dd = 10, hd = 0, td = 0, dn = 0 } },
        me = { dd = 10 } }),
    { dd = 5, md = 30, dn = 1, pr = { { name = "A", class = "MAGE", dd = 3, hd = 0, td = 0, dn = 1 }, { name = "B", class = "PRIEST", dd = 2, hd = 0, td = 0, dn = 0 } },
        me = { dd = 3, dead = 1, dt = 12 } })
check(sum.dd == 15 and sum.md == 90 and sum.dn == 1 and #sum.pr == 2 and sum.pr[1].name == "A" and sum.pr[1].dd == 13
    and sum.me.dd == 13 and sum.me.dead == 1 and sum.me.dt == 72, "pieces add up: totals, length, each player, my death 72 s in")
local diff = RN.SubMeter({ dd = 900, hd = 50, dn = 3, pr = { { name = "A", class = "MAGE", dd = 600, hd = 50, td = 0, dn = 2 },
        { name = "B", class = "PRIEST", dd = 300, hd = 0, td = 0, dn = 1 } }, me = { dd = 600, hd = 50, dead = 2 } },
    { dd = 400, hd = 50, dn = 1, pr = { { name = "A", class = "MAGE", dd = 400, hd = 50, td = 0, dn = 1 } }, me = { dd = 400, hd = 50, dead = 1 } })
check(diff.dd == 500 and diff.hd == 0 and diff.dn == 2 and #diff.pr == 2 and diff.pr[1].name == "B" and diff.pr[1].dd == 300
    and diff.pr[2].dd == 200 and diff.me.dd == 200 and diff.me.dead == 1, "a difference: totals, each player (new ones too), mine")

-- Sonya Darkhallow, Fri 18 Dec: a 236 s wipe the meter cut into 67 + 139 + 21 s (lost every time before).
Overall(1000, 500, 100)
FireEvent("PLAYER_REGEN_ENABLED"); Tick(3)
check(RN.probe.ov and RN.probe.ov.dd == 1500, "Overall read between bosses (the 'before')")
SESS = { Fight(39, "Trash", 30, 100, 100, 0) }
FireEvent("ENCOUNTER_START", 2001, "Sonya Darkhallow", 1, 20)
FAKE.combat = true
Tick(236)
SESS = { SESS[1], Fight(40, "(!) Sonya Darkhallow", 67, 3000, 1000, 500), Fight(41, "Sonya Darkhallow", 139, 6000, 2000, 900, 50.4),
    Fight(42, "Sonya Darkhallow", 21, 900, 100, 50) }
Overall(10900, 3600, 1550)
FireEvent("ENCOUNTER_END", 2001, "Sonya Darkhallow", 1, 20, 0)
FAKE.combat = false
Tick(3)
local sw = cur.e[#cur.e]
local swRows = {}
for _, r in ipairs(RN.DecodeRows(cur, sw)) do swRows[r.name] = r end
check(sw.n == "Sonya Darkhallow" and sw.rv == "p" and sw.dd == 13000 and sw.hd == 1450 and sw.dn == 1 and sw.md == 227,
    "Sonya: the three pieces added up (" .. tostring(sw.dd) .. ", " .. tostring(sw.md) .. " s)")
check(swRows.A and swRows.A.dd == 9900 and swRows.B and swRows.B.dd == 3100, "and each player's row over all three")
local smp = RN.Mine()[cur.k].p
smp = smp[#smp]
check(smp.dd == 9900 and smp.dead == 1 and smp.dt == 117, "my own row too, first died 117 s in (67 + 50)")
check(sw.mr:find(" rpc", 1, true), "the note says pieces")
-- The 'before' is taken again right after the read (Well of Sorrow, 18 Dec: the kill held the wipe too).
check(RN.probe.ov and RN.probe.ov.dd == 14500, "the next pull's 'before' is taken right after this one's read")

-- Well of Sorrow kill: the meter's pieces don't cover it (one 60 s piece of 222 s), but the running total
-- before and after does.
FireEvent("ENCOUNTER_START", 2002, "Well of Sorrow", 1, 20)
FAKE.combat = true
Tick(222)
SESS = { SESS[1], SESS[2], SESS[3], SESS[4], Fight(43, "Add", 60, 100, 100, 0) }
Overall(15900, 4100, 1600)
FireEvent("ENCOUNTER_END", 2002, "Well of Sorrow", 1, 20, 1)
FAKE.combat = false
Tick(3)
local wk = cur.e[#cur.e]
check(wk.o == 1 and wk.rv == "o" and wk.dd == 5500 and wk.hd == 50 and wk.md == 222,
    "Well of Sorrow: read by difference, only this pull (" .. tostring(wk.dd) .. ")")
check(wk.mr:find(" rov", 1, true), "the note says difference")

-- Ala'ro, Thu 17 Dec: one 215 s fight named after an add in a 343 s wipe, and no 'before': not read.
RN.probe.ov = nil
FireEvent("ENCOUNTER_START", 2003, "The Restoration of Ala'ro", 1, 20)
FAKE.combat = true
Tick(343)
SESS = { SESS[5], Fight(44, "Elder Minderel", 215, 100, 100, 0) }
FireEvent("ENCOUNTER_END", 2003, "The Restoration of Ala'ro", 1, 20, 0)
FAKE.combat = false
Tick(3)
local al = cur.e[#cur.e]
check(al.dd == nil and al.rv == nil and al.mr:find(" rlen", 1, true), "Ala'ro: too little of the fight read: left out")
-- A pull whose start wasn't seen (a /reload mid-fight) never adds up pieces or a difference.
RN.probe.at = 1
local m2, how2 = RN.ReadPull({ s = GetServerTime() - 236, f = GetServerTime() })
check(how2 == nil, "start not seen: only the newest fight, as before")
-- Nor after the meter was reset during the pull.
RN.probe.at, RN.probe.reset = GetServerTime() - 236, true
m2, how2 = RN.ReadPull({ s = GetServerTime() - 236, f = GetServerTime() })
check(how2 == nil and m2 ~= nil, "meter reset in the pull: only the newest fight")
RN.probe.reset = false
C_DamageMeter = nil

-- A raid that isn't ours (or a name we didn't guess) is still recorded, as another raid with its name.
INST[1], INST[2] = "Molten Core", "raid"
local xr = RN.Check()
check(xr and xr.r == "xx" and xr.zn == "Molten Core", "an unknown raid is recorded as another raid, with the game's name")
check(RN.RaidName(xr) == "Molten Core", "and shown by that name")
FireEvent("ENCOUNTER_START", 663, "Lucifron", 1, 40); Tick(60)
FireEvent("ENCOUNTER_END", 663, "Lucifron", 1, 40, 1); Tick(70)
check(#xr.e == 1 and xr.e[1].o == 1, "its boss kill is kept")
local xm = RN.Clean({ n = xr.k, r = "xx", zn = "Molten Core", at = xr.at, nv = xr.nv, m = xr.m, c = xr.c, ro = xr.ro, x = {}, e = xr.e, l = {} })
check(xm and xm.zn == "Molten Core" and #xm.e == 1, "another raid survives the trip with its name")
check(RN.Clean({ n = "a@1", r = "xx", at = xr.at, nv = 1 }) == nil, "another raid without a name is dropped")
check(RN.Clean({ n = "a@1", r = "zz", zn = "Hi", at = xr.at, nv = 1 }) == nil, "an unknown code is still dropped")

-- Backups: BOSS_KILL catches a kill ENCOUNTER_END missed; a kill already kept isn't doubled.
INST[1] = "The Battle for Mount Hyjal"
local SAVED = {}
function GetNumSavedInstances() return #SAVED end
function GetSavedInstanceInfo(i) local x = SAVED[i] return x.name, 1, 3600, 0, true, false, 0, true, 20, "", #x.b, 0 end
function GetSavedInstanceEncounterInfo(i, j) local b = SAVED[i].b[j] if b then return b[1], nil, b[2] end end
local hr = RN.Check()
check(hr and hr.r == "hy", "The Battle for Mount Hyjal records as Hyjal Summit")
FireEvent("BOSS_KILL", 618, "Rage Winterchill"); Tick(10)
check(#hr.e == 1 and hr.e[1].b == 1 and hr.e[1].o == 1 and hr.e[1].i == 618, "no ENCOUNTER_END: BOSS_KILL keeps the kill (marked backup)")
FireEvent("ENCOUNTER_START", 619, "Anetheron", 1, 20); Tick(30)
FireEvent("ENCOUNTER_END", 619, "Anetheron", 1, 20, 1)
FireEvent("BOSS_KILL", 619, "Anetheron"); Tick(70)
check(#hr.e == 2 and not hr.e[2].b, "ENCOUNTER_END and BOSS_KILL for the same boss: one kill")
-- The saved list: bosses down when the record started don't count; one that turns killed later does.
SAVED = { { name = "Hyjal Summit", b = { { "Rage Winterchill", true }, { "Anetheron", true }, { "Kaz'rogal", false }, { "Azgalor", false } } } }
FireEvent("UPDATE_INSTANCE_INFO")
check(#hr.e == 2, "first look at the saved list only notes what's down")
SAVED[1].b[3][2] = true
Tick(130)
FireEvent("UPDATE_INSTANCE_INFO")
check(#hr.e == 3 and hr.e[3].n == "Kaz'rogal" and hr.e[3].b == 1 and hr.e[3].s == hr.e[3].f, "a boss that turns killed on the saved list is kept (no fight length)")
FireEvent("UPDATE_INSTANCE_INFO")
check(#hr.e == 3, "and only once")
-- 17 Dec: mid-fight the saved list showed a boss "killed" during a wipe; no backup kill mid-fight.
FireEvent("ENCOUNTER_START", 621, "Azgalor", 1, 20); Tick(20)
SAVED[1].b[4][2] = true
FireEvent("UPDATE_INSTANCE_INFO")
check(#hr.e == 3, "the saved list says killed in the middle of a fight: no backup kill")
Tick(40)
FireEvent("ENCOUNTER_END", 621, "Azgalor", 1, 20, 0); Tick(70)
check(#hr.e == 4 and hr.e[4].o == 0 and not hr.e[4].b, "the fight's own end decides: a wipe")
local T3 = {}
RN.Fold(hr, T3)
check(T3.kills["hy:618"] == 1 and T3.fightBest["hy:618"] == nil and T3.fightBest["hy:619"] == 30,
    "all-time: a backup kill counts as a kill, but not as a fight time")
check(#ERRORS == 0, "no errors (" .. tostring(ERRORS[1]) .. ")")
