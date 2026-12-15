-- Guild raids only (Zacslip, 10 Dec): a record counts for the guild when it's linked to one of the
-- guild's Discord raids; others stay on this PC (never sent or synced, ignored when heard). Also: the
-- one-time clear of the first test raids, the recorder needs this version, records from older versions
-- are ignored, a record that links later is sent, the group is read outside fights, short wipes aren't
-- kept, everything but greys is kept (whites make room first), and a boss's loot window ends at the
-- next fight.
math.randomseed(31)
YeahNahMateDB = nil
FAKE.myRank = 4
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
local function Msg(t) t.v = 1; return Ser:Serialize(t) end
local OUT = {}
ns.Listen("SENT", function(m) OUT[#OUT + 1] = m end)
local function Sent(t, from)
    local list = {}
    for i = (from or 1), #OUT do if OUT[i].t == t then list[#list + 1] = OUT[i] end end
    return list
end
local RN = ns.RaidNight
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
-- The fake clock is in 2025: the clear's cutoff is moved to just before now for this test.
local NOW0 = GetServerTime()
RN.FRESH_AT = NOW0 - 3600
-- Discord matching, faked (RaidPlan's own is in test_raidnight_discord.lua): LINK = the raid's id, or nil.
local LINK = nil
ns.RaidPlan.FindTeam = function(code, now, keys)
    if not LINK then return nil end
    return { plan = { raid = { id = LINK }, start = now }, teams = 1, bench = 0 }
end
ns.RaidPlan.DiscordRole = function() return "" end
Tick(15)

local INST = { "Kalimdor", "none" }
function GetInstanceInfo() return INST[1], INST[2], 0, "", 10, 0, false, 1 end
function UnitClass(u) return "MAGE", "MAGE", 8 end
LOOT_ITEM, LOOT_ITEM_SELF = "%s receives loot: %s.", "You receive loot: %s."
LOOT_ITEM_MULTIPLE, LOOT_ITEM_SELF_MULTIPLE = "%s receives loot: %sx%d.", "You receive loot: %sx%d."
local function Link(id, q)
    local hex = ({ [0] = "9d9d9d", [1] = "ffffff", [2] = "1eff00", [3] = "0070dd", [4] = "a335ee" })[q] or "ffffff"
    return "|cff" .. hex .. "|Hitem:" .. id .. "::::::::60:::::|h[Item " .. id .. "]|h|r"
end
local q0 = ns.ItemQuality
ns.ItemQuality = function(link)
    local hex = link:match("|cff(%x%x%x%x%x%x)")
    return ({ ["9d9d9d"] = 0, ["ffffff"] = 1, ["1eff00"] = 2, ["0070dd"] = 3, ["a335ee"] = 4 })[hex] or q0(link)
end

---------------------------------------------------------------------------------------------------
-- 1. The one-time clear: records (and my numbers) from before the cutoff go, once.
local g = ns.GuildData()
RN.Nights()["Old Test@1"] = { k = "Old Test@1", r = "on", at = NOW0 - 7200, nv = 1, p = "d:5", m = { "Bluey Heeler" }, c = { "MAGE" },
    ro = { "" }, x = {}, e = { { i = 1084, n = "Onyxia", s = NOW0 - 7000, f = NOW0 - 6800, o = 0 } }, l = {}, g = 0 }
RN.Nights()["New One@1"] = { k = "New One@1", r = "on", at = NOW0 - 60, nv = 1, p = "d:6", m = { "Bluey Heeler" }, c = { "MAGE" },
    ro = { "" }, x = {}, e = { { i = 1084, n = "Onyxia", s = NOW0 - 50, f = NOW0 - 40, o = 0 } }, l = {}, g = 0 }
RN.Mine()["Old Test@1"] = { r = "on", at = NOW0 - 7200, p = {}, l = { { i = 1, q = 4 } } }
RN.Mine()["New One@1"] = { r = "on", at = NOW0 - 60, p = {}, l = {} }
RN.MineHist()["on:1084"] = { { at = NOW0 - 7000, secs = 200 }, { at = NOW0 - 50, secs = 10 } }
g.rnFresh = nil                  -- (reading the records above already ran it once, with nothing old)
check(RN.Fresh() == 1, "the clear takes the record from before the cutoff")
check(RN.Nights()["Old Test@1"] == nil and RN.Nights()["New One@1"] ~= nil, "the old record is gone, the new one stays")
check(RN.Mine()["Old Test@1"] == nil and RN.Mine()["New One@1"] ~= nil and #RN.MineHist()["on:1084"] == 1,
    "my own numbers from before go too (records and boss history)")
RN.Nights()["Old Again@1"] = { k = "Old Again@1", r = "on", at = NOW0 - 7200, nv = 1, p = "d:7", m = {}, c = {}, ro = {}, x = {}, e = {}, l = {}, g = 0 }
check(RN.Fresh() == 0 and RN.Nights()["Old Again@1"] ~= nil, "it runs once only")
RN.Nights()["Old Again@1"], RN.Nights()["New One@1"] = nil, nil
check(g.rnFresh == RN.FRESH_AT, "the clear is marked done")

---------------------------------------------------------------------------------------------------
-- 2. Records heard: only guild raids in this version's format, from after the cutoff.
local function Rec(k, extra)
    local t = { t = "RN", n = k, r = "bd", at = GetServerTime() - 600, m = { "Bluey Heeler" }, c = { "WARRIOR" }, ro = { "" }, x = {},
        e = { { i = 3001, n = "Gravelord", s = GetServerTime() - 500, f = GetServerTime() - 400, o = 1 } }, l = {}, g = 0,
        nv = GetServerTime(), rf = 2, p = "d:11" }
    for key, v in pairs(extra or {}) do t[key] = v end
    return t
end
INJECT("YNM", Msg(Rec("Bluey Heeler@1")), "GUILD", "Bluey Heeler"); Tick(1)
check(RN.Nights()["Bluey Heeler@1"] ~= nil, "a guild raid record in this version's format is taken")
INJECT("YNM", Msg(Rec("Bluey Heeler@2", { rf = false })), "GUILD", "Bluey Heeler"); Tick(1)
check(RN.Nights()["Bluey Heeler@2"] == nil, "one from an older version (no format mark) is ignored")
INJECT("YNM", Msg(Rec("Bluey Heeler@3", { p = false })), "GUILD", "Bluey Heeler"); Tick(1)
check(RN.Nights()["Bluey Heeler@3"] == nil, "one that isn't a guild raid (no Discord link) is ignored")
INJECT("YNM", Msg(Rec("Bluey Heeler@4", { at = NOW0 - 7200 })), "GUILD", "Bluey Heeler"); Tick(1)
check(RN.Nights()["Bluey Heeler@4"] == nil, "one from before the cutoff (the test raids) is ignored")

-- Two copies of the same Discord raid and team: listed once, the fuller one.
local twin = Rec("Chilli Heeler@1", { m = { "Chilli Heeler" } })
twin.e[2] = { i = 3002, n = "Boss two", s = GetServerTime() - 300, f = GetServerTime() - 200, o = 1 }
INJECT("YNM", Msg(twin), "GUILD", "Chilli Heeler"); Tick(1)
local shown = {}
for _, n in ipairs(RN.List()) do shown[n.k] = true end
check(shown["Chilli Heeler@1"] and not shown["Bluey Heeler@1"], "two copies of one Discord raid: listed once, the fuller one")
local all = 0
for _, n in ipairs(RN.List(nil, nil, nil, true)) do if n.p == "d:11" then all = all + 1 end end
check(all == 2, "both are still kept")

-- Copies that tie on pulls and loot: the one with player rows, then meter numbers, beats a newer bare one.
do
    local fake = {}
    local function Copy(k, nv, pm, dd)
        local n = { k = k, p = "d:77/1", r = "on", at = GetServerTime() - 600, nv = nv, l = {}, m = {}, x = {},
            e = { { i = 1084, n = "Onyxia", s = GetServerTime() - 500, f = GetServerTime() - 400, o = 1, pm = pm, dd = dd } } }
        fake[k] = n
        return n
    end
    Copy("rows@1", 100, "1:5:5:0:0", 5000)
    Copy("bare@1", 300, nil, 5000)
    Copy("empty@1", 400, nil, nil)
    local pick
    for _, n in ipairs(RN.List(nil, nil, fake)) do if n.p == "d:77/1" then pick = n.k end end
    check(#RN.List(nil, nil, fake) == 3, "given nights are all listed (no picking)")
    local real = RN.Nights
    RN.Nights = function() return fake end
    pick = nil
    for _, n in ipairs(RN.List()) do if n.p == "d:77/1" then pick = n.k end end
    check(pick == "rows@1", "the copy with player rows wins over newer bare ones (" .. tostring(pick) .. ")")
    fake["rows@1"] = nil
    pick = nil
    for _, n in ipairs(RN.List()) do if n.p == "d:77/1" then pick = n.k end end
    check(pick == "bare@1", "then the one with meter numbers (" .. tostring(pick) .. ")")
    RN.Nights = real
end

---------------------------------------------------------------------------------------------------
-- 3. A pug (no Discord raid): recorded for me, never sent, not synced, not in the guild list.
INST = { "Onyxia's Lair", "raid" }
FAKE.group, FAKE.party = 3, { "Bluey Heeler", "Stranger Danger" }
FAKE.groupLeader, FAKE.leader = nil, true
FireEvent("GROUP_ROSTER_UPDATE"); Tick(4)
local pug = RN.Current()
check(pug and pug.mine and not RN.IsGuild(pug), "a pug: my record starts, not a guild raid")
check(pug.gs == 3, "the group's size is kept (" .. tostring(pug.gs) .. ")")
local before = #OUT
FireEvent("ENCOUNTER_START", 1084, "Onyxia", 1, 40)
Tick(120)
FireEvent("ENCOUNTER_END", 1084, "Onyxia", 1, 40, 0)
Tick(RN.FALLBACK + 30)
check(#pug.e == 1 and #Sent("RN", before + 1) == 0 and #Sent("RNP", before + 1) == 0, "its wipe is kept, nothing is sent")
local inList = false
for _, n in ipairs(RN.List()) do if n.k == pug.k then inList = true end end
check(not inList, "not in the guild's list")
local others = RN.Others()
check(#others == 1 and others[1].k == pug.k, "it's one of my other raids")
check(RN.Send(pug) == false, "sending it is refused")

-- A short wipe is a reset: not kept.
FireEvent("ENCOUNTER_START", 1084, "Onyxia", 1, 40)
Tick(19)
FireEvent("ENCOUNTER_END", 1084, "Onyxia", 1, 40, 0)
check(#pug.e == 1, "a 19 s wipe (a reset) isn't kept")

-- The group is read outside fights: someone joins mid-raid.
FAKE.group, FAKE.party = 4, { "Bluey Heeler", "Stranger Danger", "Chilli Heeler" }
FAKE.combat = true
FireEvent("GROUP_ROSTER_UPDATE"); Tick(4)
local had = #pug.m + #pug.x
check(had == 3, "in a fight the group isn't read (" .. had .. ")")
FAKE.combat = false
FireEvent("PLAYER_REGEN_ENABLED"); Tick(4)
check(#pug.m + #pug.x == 4 and pug.gs == 4, "out of the fight: read again, the newcomer is in (" .. (#pug.m + #pug.x) .. ")")

-- A newer Discord list arrives and it matches: my record links and goes out.
before = #OUT
LINK = "12"
ns.Fire("RAID_TEAMS"); Tick(6)
check(RN.IsGuild(pug) and pug.p == "d:12", "a newer Discord list: my record links after all")
Tick(RN.FALLBACK + 30)
check(#Sent("RN", before + 1) + #Sent("RNP", before + 1) >= 1, "and it's sent")
LINK = nil

---------------------------------------------------------------------------------------------------
-- 4. Loot: everything but greys; a boss's window ends at the next fight; whites make room first.
FireEvent("ENCOUNTER_START", 1084, "Onyxia", 1, 40)
Tick(200)
FireEvent("ENCOUNTER_END", 1084, "Onyxia", 1, 40, 1)
Tick(5)
local kill = #pug.e
FireEvent("CHAT_MSG_LOOT", "Bluey Heeler receives loot: " .. Link(7001, 4) .. ".")
FireEvent("CHAT_MSG_LOOT", "Bluey Heeler receives loot: " .. Link(7002, 0) .. ".")
FireEvent("CHAT_MSG_LOOT", "Bluey Heeler receives loot: " .. Link(7003, 1) .. ".")
local function Find(id) for _, l in ipairs(pug.l) do if l.i == id then return l end end end
check(Find(7001) and Find(7001).e == kill, "the boss epic is the boss's")
check(Find(7002) == nil and Find(7003) ~= nil, "a grey isn't kept, a white is")
Tick(10)
FireEvent("PLAYER_REGEN_DISABLED")
Tick(30)
FireEvent("PLAYER_REGEN_ENABLED")
FireEvent("CHAT_MSG_LOOT", "Bluey Heeler receives loot: " .. Link(7004, 3) .. ".")
check(Find(7004) and Find(7004).e == 0, "after the next fight starts, loot is trash's, not the boss's")
-- Full: the oldest white makes room; a blue is never pushed out.
local n0 = #pug.l
for i = 1, RN.MAX_L - n0 do pug.l[#pug.l + 1] = { i = 8000 + i, e = 0, c = "MAGE", q = 2 } end
FireEvent("CHAT_MSG_LOOT", "Bluey Heeler receives loot: " .. Link(7005, 4) .. ".")
check(#pug.l == RN.MAX_L and Find(7005) and Find(7003) == nil and Find(7001) and Find(7004), "full: the white goes for a new epic")
FireEvent("CHAT_MSG_LOOT", "Bluey Heeler receives loot: " .. Link(7006, 1) .. ".")
check(Find(7006) == nil and #pug.l == RN.MAX_L, "full and no white left: a new white isn't kept")

---------------------------------------------------------------------------------------------------
-- 5. The recorder needs this version: a leader on an older one is passed over.
INJECT("YNM", Msg({ t = "HI", ver = "0.32.4" }), "GUILD", "Bluey Heeler")
INJECT("YNM", Msg({ t = "HI", ver = RN.MIN_VER }), "GUILD", "Chilli Heeler")
Tick(2)
FAKE.groupLeader, FAKE.leader = "Bluey Heeler", false
check(RN.Recorder() == "Chilli Heeler", "the leader on 0.32.4 doesn't record; Chilli (up to date) does")
INJECT("YNM", Msg({ t = "HI", ver = RN.MIN_VER }), "GUILD", "Bluey Heeler")
Tick(2)
check(RN.Recorder() == "Bluey Heeler", "once the leader updates, the leader records")

check(#ERRORS == 0, "no errors (" .. tostring(ERRORS[1]) .. ")")
