-- The Raids review fixes (9 Dec): a raid record too big for one message goes in parts (RNP) and is
-- put back together; loot keeps who got it by name and the stats show it; amulet and lockouts are
-- sent while I'm listed in a Discord raid and show on the Teams page; "10/10 x2"; each Discord
-- person counted once on the Teams page.
math.randomseed(51)
YeahNahMateDB = nil
FAKE.myRank = 0                           -- Ned Jones, the guild master

local NOW0 = GetServerTime()
local function U(name, uid, cls, spec, st) return { n = name, u = uid, c = cls, s = spec, r = "Melee", st = st or "primary" } end
local function S(name, uid, cls, spec, g, o) return { n = name, u = uid, c = cls, s = spec, g = g, o = o } end
YeahNahMateLinkData = { v = 1, at = NOW0 - 600, raids = {
    { id = "900000000000000001", title = "WED - Barrow Deeps - 10", start = NOW0 + 3600, read = NOW0 - 600, hasComp = true,
      signups = { U("Ned Jones", "6", "Shaman", "Elemental"), U("Bluey", "1", "Tank", "Protection"),
          U("Bluey", "1", "Tank", "Protection"), U("Spare", "7", "Druid", "Restoration"), U("Spare", "7", "Druid", "Restoration"),
          U("Gone", "8", "Absence", "Absence", "absence"), U("Gone", "8", "Absence", "Absence", "absence") },
      slots = { S("Ned Jones", "6", "Shaman", "Elemental", 1, 1), S("Bluey", "1", "Tank", "Protection", 1, 2),
          S("Bluey", "1", "Tank", "Protection", 1, 3) } },
    { id = "900000000000000002", title = "SAT - Onyxia's Lair - 40", start = NOW0 + 2 * 86400, read = NOW0 - 600, hasComp = true,
      signups = { U("Bluey", "1", "Tank", "Protection") }, slots = { S("Bluey", "1", "Tank", "Protection", 1, 1) } },
} }

RAID_TEAMS = true
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
-- The fake clock is in 2025 and fake guildies announce this build: no 10 Dec clear, any version records.
ns.RaidNight.FRESH_AT, ns.RaidNight.MIN_VER = 0, "0"
RAID_TEAMS = nil
local Ser = LibStub("AceSerializer-3.0")
local sent = {}
ns.Listen("SENT", function(msg) sent[#sent + 1] = msg end)
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
local T, RN, RP, RS, L, UI = ns.RaidTeams, ns.RaidNight, ns.RaidPlan, ns.RaidStats, ns.L, ns.UI
local function Of(t)
    local out = {}
    for _, m in ipairs(sent) do if m.t == t then out[#out + 1] = m end end
    return out
end
local function Wire(m)
    local c = {}
    for k, v in pairs(m) do c[k] = v end
    c.v = ns.PROTOCOL
    return Ser:Serialize(c)
end

---------------------------------------------------------------------------------------------------
-- 1. A big raid record goes in parts.
local function Night(k, pulls, loot)
    local m, c, ro = {}, {}, {}
    local names = { "Ned Jones", "Bluey Heeler", "Bingo Heeler", "Chilli Heeler", "Bandit Heeler" }
    for i = 1, 20 do m[i] = names[i] or string.format("Raider Number%02d", i); c[i] = "WARRIOR"; ro[i] = "d" end
    local e = {}
    for i = 1, pulls do
        local kill = i % 2 == 0
        local present = {}
        for j = 1, 18 do present[j] = j end
        local cm = {}
        for _, cls in ipairs({ "WARRIOR", "MAGE", "PRIEST", "ROGUE", "HUNTER", "WARLOCK", "DRUID", "SHAMAN" }) do
            cm[#cm + 1] = { cls, 3, 123456789, 23456789 }
        end
        e[i] = { i = 1000 + i, n = "A Boss Called " .. i, s = NOW0 - 7200 + i * 200, f = NOW0 - 7200 + i * 200 + 150,
            o = kill and 1 or 0, k = kill and present or nil, dd = 123456789, hd = 23456789, td = 3456789, dn = 3, md = 150,
            cm = kill and cm or nil }
    end
    local l = {}
    for i = 1, loot do l[i] = { i = 19000 + i, e = (i % pulls) + 1, c = "MAGE", q = 4, w = "Bingo Heeler" } end
    return { k = k, r = "hy", p = "d:1", at = NOW0 - 7200, lt = NOW0, by = ns.me, m = m, c = c, ro = ro, x = { "MAGE" }, e = e, l = l,
        g = 5000, nv = NOW0 }
end
local big = Night("Ned Jones@1", 24, 40)
check(#Wire({ t = "RN", n = big.k, r = big.r, at = big.at, m = big.m, c = big.c, ro = big.ro, x = big.x, e = big.e,
    l = big.l, g = big.g, nv = big.nv }) > 8000, "(the test record is over 8 KB)")
RN.Nights()[big.k] = big
local n0 = #Of("RNP")
check(RN.Send(big), "a big record sends")
Tick(30)
local parts = {}
for i = n0 + 1, #Of("RNP") do parts[#parts + 1] = Of("RNP")[i] end
local biggest = 0
for _, m in ipairs(parts) do biggest = math.max(biggest, #Wire(m)) end
check(#parts >= 2 and parts[1].of == #parts and biggest < 8000, "in parts, each under 8 KB (" .. #parts .. " parts, " .. biggest .. " bytes)")
check(#Of("RN") == 0, "not as one RN (it would be refused)")

-- A guildie gets the parts (out of order, one twice) and has the whole record.
RN.Nights()[big.k] = nil
for i = #parts, 1, -1 do INJECT("YNM", Wire(parts[i]), "GUILD", "Bluey Heeler") end
INJECT("YNM", Wire(parts[1]), "GUILD", "Bluey Heeler")
Tick(2)
local got = RN.Nights()[big.k]
check(got and #got.e == 24 and #got.l == 40 and got.e[2].cm ~= nil and got.l[1].w == "Bingo Heeler",
    "the parts are put back together: every pull, loot with names, the class numbers")

-- A part missing: nothing (and nothing kept for long). (The extra copy of part 1 above started a new
-- set; it's the same record, so harmless, and it's gone after PART_WAIT.)
Tick(RN.PART_WAIT + 1)
RN.Nights()[big.k] = nil
for i = 2, #parts do INJECT("YNM", Wire(parts[i]), "GUILD", "Bluey Heeler") end
Tick(2)
check(RN.Nights()[big.k] == nil, "a part missing: no record")
-- Parts from someone who wasn't in it are dropped, as a whole RN would be.
for i = 1, #parts do INJECT("YNM", Wire(parts[i]), "GUILD", "Chilli Heeler") end
Tick(2)
check(RN.Nights()[big.k] ~= nil, "(Chilli is in it: taken)")
RN.Nights()[big.k] = nil
local outsider = Night("Ned Jones@2", 24, 40)
outsider.m[4] = "Raider Number04"
RN.Nights()[outsider.k] = outsider
local n1 = #Of("RNP")
RN.Send(outsider)
Tick(30)
RN.Nights()[outsider.k] = nil
for i = n1 + 1, #Of("RNP") do INJECT("YNM", Wire(Of("RNP")[i]), "GUILD", "Chilli Heeler") end
Tick(2)
check(RN.Nights()[outsider.k] == nil, "parts from someone not in the record are dropped")
-- Junk parts change nothing.
INJECT("YNM", Wire({ t = "RNP", n = "x", nv = 1, i = 1, of = 2, s = string.rep("a", 6000) }), "GUILD", "Bluey Heeler")
INJECT("YNM", Wire({ t = "RNP", n = "x", nv = 1, i = 3, of = 2, s = "a" }), "GUILD", "Bluey Heeler")
INJECT("YNM", Wire({ t = "RNP", n = "y", nv = 1, i = 1, of = 2, s = "^1^T^Sjunk" }), "GUILD", "Bluey Heeler")
INJECT("YNM", Wire({ t = "RNP", n = "y", nv = 1, i = 2, of = 2, s = "^^" }), "GUILD", "Bluey Heeler")
Tick(2)
check(RN.Nights()["x"] == nil and RN.Nights()["y"] == nil, "junk parts: nothing")

-- A small record still goes whole (older versions read it).
local small = Night("Ned Jones@3", 4, 3)
RN.Nights()[small.k] = small
local r0 = #Of("RN")
RN.Send(small)
Tick(2)
check(#Of("RN") == r0 + 1, "a small record goes as one RN")

---------------------------------------------------------------------------------------------------
-- Loot: who got it, by name, on the stats.
local rows = RS.Loot({ got or RN.Nights()[small.k] })
check(rows[1] and rows[1].w == "Bingo Heeler", "the stats' loot rows have the name")
local cleaned = RN.Clean({ n = "Z@1", r = "hy", at = NOW0 - 60, nv = NOW0, m = { "Bluey Heeler" }, e = {},
    l = { { i = 19001, e = 0, c = "MAGE", q = 4, w = "Bad|cffff0000Name" }, { i = 19002, e = 0, c = "MAGE", q = 4 } } })
check(cleaned and cleaned.l[1].w == "Badcffff0000Name" and cleaned.l[2].w == nil, "names cleaned; an older record has none")

---------------------------------------------------------------------------------------------------
-- 2. Amulet and lockouts: sent while I'm listed in a Discord raid, shown on the Teams page.
check(ns.Raids.SignedUpAny(), "listed in a Discord raid to come: counts as signed up")
local st0 = #Of("RST")
ns.Raids.SendStatus(true)
Tick(1)
check(#Of("RST") > st0, "my status goes out")
INJECT("YNM", Wire({ t = "RST", am = 0, lk = { bd = { k = 3, n = 8, r = NOW0 + 86400 } } }), "GUILD", "Bluey Heeler")
Tick(2)
UI.Open("raids"); Tick(1)
local p = UI.raidsPage
p.viewBtns[1]:Click(); Tick(1)
p.sel = "d:900000000000000001"; UI.Dirty(); Tick(1)
local v = p.teams
local bluey
for _, row in ipairs(v.rows) do if row:IsShown() and row.key == "Bluey Heeler" then bluey = row end end
check(bluey and bluey.cells[3]:GetText():find("3/8", 1, true), "Bluey's row: saved 3/8")
local tipText = bluey and table.concat(bluey.tip, "\n") or ""
check(tipText:find(string.format(L.RAIDS_SAVED_TIP, 3, 8, 24), 1, true) or tipText:find("3 of 8", 1, true), "and the tooltip says so")
p.sel = "d:900000000000000002"; UI.Dirty(); Tick(1)
bluey = nil
for _, row in ipairs(v.rows) do if row:IsShown() and row.key == "Bluey Heeler" then bluey = row end end
check(bluey and bluey.cells[3]:GetText():find("|cffff6060!|r", 1, true) and not bluey.cells[3]:GetText():find("3/8", 1, true),
    "Onyxia: no amulet shows a red !, the Barrow Deeps lockout doesn't")
INJECT("YNM", Wire({ t = "RST", am = 1, lk = {} }), "GUILD", "Bluey Heeler")
Tick(2); UI.Dirty(); Tick(1)
check(not bluey.cells[3]:GetText():find("!", 1, true), "with the amulet: no !")

---------------------------------------------------------------------------------------------------
-- 3. Each person once on the Teams page (a duplicate in the comp or the sign-ups).
local r1
for _, r in ipairs(T.Raids()) do if r.id == "900000000000000001" then r1 = r end end
local teams = T.Teams(r1)
check(#teams == 2 and #teams[1].people == 2 and #teams[2].people == 1 and teams[2].rest, "two placed, one Not placed (no doubles)")
check(T.Away(r1) == 1, "away counted once")
local plan = RP.FromDiscord(r1)
check(#RP.Teams(plan).teams[1].people == 2 and #RP.Teams(plan).bench == 1, "the same as the Raids list")

---------------------------------------------------------------------------------------------------
-- Off-spec: Raid-Helper's "class" is often a role or a state, so the spec gives class and role; a
-- person placed in the comp as another spec counts as what they're placed as.
local function CR(c, s, r) local a, b = RP.ClassRole(c, s, r); return a .. "/" .. b end
check(CR("Melee", "Retribution", "Dps") == "PALADIN/d", "Melee Retribution: a dps paladin")
check(CR("Healer", "Restoration1", "Healers") == "SHAMAN/h", "Restoration1: a healing shaman")
check(CR("Tentative", "Protection", "") == "WARRIOR/t", "a tentative Protection: still a warrior tank")
check(CR("Absence", "", "") == "/d", "away: no class")
local off = { id = "x1", title = "Hyjal Summit: 20", start = GetServerTime() + 3600, hasComp = true,
    signups = { { uid = "1", name = "Ret", class = "Melee", spec = "Retribution", role = "Dps", status = "primary" },
                { uid = "2", name = "Rogue", class = "Melee", spec = "Combat", role = "Dps", status = "primary" } },
    slots = { { uid = "1", name = "Ret", class = "Healer", spec = "Holy1", group = 1, slot = 1 } } }
local op = RP.FromDiscord(off)
local ret, rogue
for _, p in ipairs(op.people) do if p.uid == "1" then ret = p elseif p.uid == "2" then rogue = p end end
check(ret.role == "h" and ret.class == "PALADIN" and ret.spec == "Holy1" and ret.status == "in",
    "signed up Retribution, placed as Holy: counts as a healer")
check(rogue.role == "d" and rogue.class == "ROGUE" and rogue.status ~= "in", "not placed: as signed up")

---------------------------------------------------------------------------------------------------
-- 5. Placed per team.
local function Plan(size, counts)
    local people = {}
    for t, c in ipairs(counts) do
        for i = 1, c do people[#people + 1] = { key = nil, name = "P" .. t .. i, uid = t .. "-" .. i, group = (t - 1) * 3 + 1, slot = i, status = "in" } end
    end
    return { source = "discord", hasGroups = true, size = size, people = people }
end
check(RP.PlacedText(Plan(10, { 10, 10 })) == "10/10 x2", "two full 10s: 10/10 x2")
check(RP.PlacedText(Plan(10, { 10, 8 })) == "10/10, 8/10", "uneven: each team")
check(RP.PlacedText(Plan(20, { 18 })) == "18/20", "one team: 18/20")
check(RP.PlacedText(Plan(nil, { 4, 2 })) == "4 + 2", "no size known: 4 + 2")
check(RP.PlacedText({ source = "discord", hasGroups = false, people = {} }) == nil, "no comp: nothing")

check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")

-- A Discord name that fits several characters: the class they signed up as picks one.
ns.Guild.members["Wombat Rain"] = { name = "Wombat Rain", class = "SHAMAN" }
ns.Guild.members["Wombat Stomp"] = { name = "Wombat Stomp", class = "WARRIOR" }
ns.Guild.members["Dingo Oaf"] = { name = "Dingo Oaf", class = "WARRIOR" }
ns.Guild.members["Dingo Ash"] = { name = "Dingo Ash", class = "WARRIOR" }
Tick(6)
check(T.Match({ uid = "", name = "Wombat", class = "Tank", spec = "Protection", role = "Tanks" }) == "Wombat Stomp",
    "Wombat signed up Protection: Wombat the warrior")
check(T.Match({ uid = "", name = "Wombat", class = "Melee", spec = "Enhancement", role = "Dps" }) == "Wombat Rain",
    "Wombat signed up Enhancement: Wombat the shaman")
check(T.Match({ uid = "", name = "Wombat", class = "Absence", spec = "", role = "" }) == nil, "no spec: no guess")
check(T.Match({ uid = "", name = "Dingo", class = "Melee", spec = "Fury", role = "Dps" }) == nil,
    "two warriors called Dingo: no guess")
check(#ERRORS == 0, "no errors after the name checks (" .. (ERRORS[1] or "none") .. ")")
