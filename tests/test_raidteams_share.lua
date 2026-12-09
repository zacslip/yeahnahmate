-- Raids > Teams shared with the guild (RaidTeams.lua "Sharing"): the app holder (a manager) sends the
-- Discord raids, one message per raid (8 KB each at most), and the Who is links; a member's copies
-- are dropped, a manager's taken; a newer read replaces the set (a raid gone from Discord goes), an
-- older one is ignored. Who is: only the guild master and managers change it, everyone else sees it.
-- Invite: only for someone listed in the raid (a team or Not placed).
math.randomseed(41)
YeahNahMateDB = nil
FAKE.myRank = 0                           -- I'm Ned Jones, the guild master

local NOW0 = GetServerTime()
local function U(name, uid, cls, spec) return { n = name, u = uid, c = cls, s = spec, r = "Melee", st = "primary" } end
local function S(name, uid, cls, spec, g, o) return { n = name, u = uid, c = cls, s = spec, g = g, o = o } end
local function BigRaid(id, start)
    local signups, slots = {}, {}
    for i = 1, 40 do
        local uid = string.format("3000000000000%05d", i)
        local name = string.format("Somebody With A Long Name %02d", i)
        signups[#signups + 1] = U(name, uid, "Warrior", "Fury")
        slots[#slots + 1] = S(name, uid, "Warrior", "Fury", math.floor((i - 1) / 5) + 1, (i - 1) % 5 + 1)
    end
    return { id = id, title = "SAT - Onyxia's Lair - 40", start = start, leader = "Lead Person", channel = "40-Man",
        read = NOW0 - 600, hasComp = true, signups = signups, slots = slots }
end
YeahNahMateLinkData = { v = 1, at = NOW0 - 600, raids = {
    { id = "900000000000000001", title = "WED - Barrow Deeps - 10", start = NOW0 + 86400, leader = "Lead Person",
      channel = "10-Man", server = "123456789012345678", chan = "223456789012345678", updated = NOW0 - 700,
      read = NOW0 - 600, hasComp = true,
      signups = { U("Ned Jones", "6", "Shaman", "Elemental"), U("Bluey", "1", "Tank", "Protection"),
          U("Spare Guy", "7", "Druid", "Restoration"), U("Away \"Guy\"", "8", "Absence", "Absence") },
      slots = { S("Ned Jones", "6", "Shaman", "Elemental", 1, 1), S("Bluey", "1", "Tank", "Protection", 1, 2),
          S("Comp Only", "9", "Mage", "Fire", 2, 1) } },
    BigRaid("900000000000000002", NOW0 + 2 * 86400),
    { id = "900000000000000003", title = "Long gone", start = NOW0 - 5 * 86400, read = NOW0 - 600,
      signups = { U("Bluey", "1", "Tank", "Protection") }, slots = {} },
} }
YeahNahMateLinkData.raids[1].signups[4].st = "absence"

RAID_TEAMS = true
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
RAID_TEAMS = nil
local Ser = LibStub("AceSerializer-3.0")
local sent = {}
ns.Listen("SENT", function(msg) if msg.t == "BRD" and (msg.k == "rdc" or msg.k == "rdl") then sent[#sent + 1] = msg end end)
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
local T, L, UI, B = ns.RaidTeams, ns.L, ns.UI, ns.Board

-- The app holder shares: one message per raid still to come (or under 2 days gone), under 8 KB each.
local function Of(k)
    local out = {}
    for _, m in ipairs(sent) do if m.k == k then out[#out + 1] = m end end
    return out
end
local rdc = Of("rdc")
check(#rdc == 2 and rdc[1].d.id == "900000000000000001" and rdc[2].d.id == "900000000000000002",
    "the two raids still to come are sent, one message each; the long-gone one isn't")
local biggest = 0
for _, m in ipairs(rdc) do biggest = math.max(biggest, #Ser:Serialize(m)) end
check(biggest < 8000, "a 40-player raid fits in one message (" .. biggest .. " bytes)")
check(rdc[1].ev == YeahNahMateLinkData.at, "its version is when the app read Raid-Helper")
Tick(30)
check(#Of("rdc") == 2, "not sent again while nothing new is read")

-- What I'd see from the shared copy alone (no app on a guildie's PC): the same raids and teams.
local function Snapshot()
    local out = {}
    for _, r in ipairs(T.Raids()) do
      if r.start >= GetServerTime() - 2 * 86400 then        -- the long-gone one isn't shared
        local teams = {}
        for _, t in ipairs(T.Teams(r)) do
            local names = {}
            for _, p in ipairs(t.people) do names[#names + 1] = p.uid .. ":" .. p.name .. ":" .. (p.group or 0) end
            teams[#teams + 1] = t.label .. "=" .. table.concat(names, ",")
        end
        out[#out + 1] = table.concat({ r.id, r.title, r.start, r.leader, r.channel, r.server, r.chan,
            tostring(r.hasComp), #r.signups, T.Away(r), table.concat(teams, ";") }, "|")
      end
    end
    return table.concat(out, "\n")
end
local fromApp = Snapshot()
local app = YeahNahMateLinkData
YeahNahMateLinkData = nil
local b = B.Store()
b.rdc = nil
T.Load()
check(#T.Raids() == 0, "(no app, nothing shared yet: no raids)")

local function Send(m, from)
    m = { t = m.t, k = m.k, d = m.d, l = m.l, ev = m.ev, v = ns.PROTOCOL }
    INJECT("YNM", Ser:Serialize(m), "GUILD", from)
end
for _, m in ipairs(rdc) do Send(m, "Bluey Heeler") end
Tick(2)
check(#T.Raids() == 0, "a member's (Bluey isn't a manager) raids are dropped")
B.SetManager("Bluey Heeler", true)
Tick(1)
for _, m in ipairs(rdc) do Send(m, "Bluey Heeler") end
Tick(2)
local shared = Snapshot()
check(#T.Raids() == 2 and shared == fromApp, "a manager's raids: the same raids, teams, Away and Discord link as the app's")
check(T.sharedBy == "Bluey Heeler", "shared by Bluey")
check(ns.RaidPlan.DiscordMode(), "and Discord raids show for a guildie without the app")

-- An older read is ignored; a newer one replaces the set (the raid gone from Discord goes).
local old = { t = "BRD", k = "rdc", d = rdc[2].d, ev = rdc[1].ev - 100 }
Send(old, "Bluey Heeler")
Tick(2)
check(#T.Raids() == 2, "an older read is ignored")
local newer = { t = "BRD", k = "rdc", d = rdc[2].d, ev = rdc[1].ev + 60 }
Send(newer, "Bluey Heeler")
Tick(2)
check(#T.Raids() == 1 and T.Raids()[1].id == "900000000000000002", "a newer read starts a new set: the Wednesday raid is gone")
Send({ t = "BRD", k = "rdc", d = rdc[1].d, ev = rdc[1].ev + 60 }, "Bluey Heeler")
Tick(2)
check(#T.Raids() == 2, "the rest of that read adds to it")
Send({ t = "BRD", k = "rdc", d = rdc[1].d, ev = rdc[1].ev + 60 }, "Chilli Heeler")
Tick(2)
check(T.sharedBy == "Bluey Heeler", "the same read from a member changes nothing")
Send({ t = "BRD", k = "rdc", d = "junk", ev = rdc[1].ev + 120 }, "Bluey Heeler")
Send({ t = "BRD", k = "rdc", d = { id = 5, p = "junk" }, ev = rdc[1].ev + 120 }, "Bluey Heeler")
Tick(2)
check(#T.Raids() == 2, "bad raids are ignored")

-- The app's newer read on my PC wins over the shared copy again, and goes out.
app.at = rdc[1].ev + 300
YeahNahMateLinkData = app
FireEvent("GUILD_ROSTER_UPDATE")
Tick(15)
check(#Of("rdc") >= 4 and Of("rdc")[#Of("rdc")].ev == app.at, "a newer app read is shared")
T.Load()
check(T.sharedBy == nil and #T.Raids() == 3, "and my page reads the app (the long-gone raid too)")
local function Raid(id)
    for _, r in ipairs(T.Raids()) do if r.id == id then return r end end
end

-- Who is links: I'm the guild master, my links go out (a few seconds after, once for several).
local nLinks = #Of("rdl")
check(T.CanLink(), "the guild master can change Who is")
check(T.Link("1", "Bluey Heeler") and T.Link("7", false), "two links")
Tick(1)
check(#Of("rdl") == nLinks, "not sent at once")
Tick(T.LINK_SEND_GAP + 1)
local rdl = Of("rdl")
check(#rdl == nLinks + 1 and rdl[#rdl].l["1"] == "Bluey Heeler" and rdl[#rdl].l["7"] == false, "then once, with both")

-- A member's links are dropped; a manager's newer links are taken (all of them, replacing mine).
local r1 = Raid("900000000000000001")
local spare = r1.signups[3]
Send({ t = "BRD", k = "rdl", l = { ["7"] = "Chilli Heeler" }, ev = GetServerTime() + 5 }, "Chilli Heeler")
Tick(2)
local key, how = T.Match(spare)
check(key == nil and how == "none", "a member's links are dropped")
Send({ t = "BRD", k = "rdl", l = { ["7"] = "Bingo Heeler", ["1"] = "Bluey Heeler", ["x"] = "Bad", ["8"] = 5 },
    ev = GetServerTime() + 5 }, "Bluey Heeler")
Tick(2)
key, how = T.Match(spare)
check(key == "Bingo Heeler" and how == "link", "a manager's links are taken")
check(B.Store().rdl.l["x"] == nil and B.Store().rdl.l["8"] == nil, "bad entries left out")
Send({ t = "BRD", k = "rdl", l = {}, ev = GetServerTime() - 3600 }, "Bluey Heeler")
Tick(2)
check(T.Match(spare) == "Bingo Heeler", "older links are ignored")

-- A member sees Who is but can't change it.
B.simRank = 4
check(not T.CanLink() and T.Link("7", "Chilli Heeler") == false and T.Match(spare) == "Bingo Heeler",
    "a member can't change a link")
UI.Open("raids"); Tick(1)
local p = UI.raidsPage
p.viewBtns[1]:Click(); Tick(1)
p.sel = "d:" .. r1.id; UI.Dirty(); Tick(1)
local v = p.teams
check(v:IsShown(), "the Wednesday raid's teams page")
local spareRow
for _, row in ipairs(v.rows) do if row:IsShown() and row.person and row.person.uid == "7" then spareRow = row end end
if not spareRow then
    for i, btn in ipairs(v.teamBtns) do
        if btn:IsShown() then
            btn:Click(); Tick(1)
            for _, row in ipairs(v.rows) do if row:IsShown() and row.person and row.person.uid == "7" then spareRow = row end end
            if spareRow then break end
        end
        if i > 4 then break end
    end
end
check(spareRow ~= nil, "Spare Guy is on the page (Not placed)")
if spareRow then
    spareRow:Click(); Tick(1)
    v.menu.rows[3]:Click(); Tick(1)
    local lb = v.linkBox
    check(lb:IsShown() and lb.readOnly:IsShown() and not lb.edit:IsShown() and not lb.notGuildie:IsShown()
        and not lb.forget:IsShown(), "a member's Who is: read only")
    check(lb.readOnly:GetText():find("Bingo Heeler", 1, true) and lb.readOnly:GetText():find(L.RTEAMS_LINK_READONLY, 1, true),
        "it says who and that only the guild master or a manager can change it")
    lb.close:Click(); Tick(1)
end
B.simRank = nil
if spareRow then
    spareRow:Click(); Tick(1)
    v.menu.rows[3]:Click(); Tick(1)
    check(v.linkBox.edit:IsShown() and not v.linkBox.readOnly:IsShown(), "the guild master's Who is: the edit box")
    v.linkBox.close:Click(); Tick(1)
end

-- Invite: only for someone listed in the raid. I'm Ned Jones, in Team A of the Wednesday raid.
check(T.Listed(r1), "I'm listed in the Wednesday raid")
local r2 = Raid("900000000000000002")
check(not T.Listed(r2), "not in the 40")
v.teamBtns[1]:Click(); Tick(1)
check(v.invite:IsShown(), "listed: Invite next shows")
local function MenuFor(row)
    row:Click(); Tick(1)
    local text = v.menu.rows[1].text:GetText()
    v.menu:Hide()
    return text
end
local blueyRow
for _, row in ipairs(v.rows) do if row:IsShown() and row.key == "Bluey Heeler" then blueyRow = row end end
check(blueyRow ~= nil and blueyRow.state == "online", "Bluey is on Team A, online")
if blueyRow then check(MenuFor(blueyRow) == L.INVITE, "listed: Invite works") end
p.sel = "d:" .. r2.id; UI.Dirty(); Tick(1)
check(not v.invite:IsShown(), "not listed: no Invite next")
T.Link("300000000000000001", "Bluey Heeler")
Tick(1)
local row40
for _, row in ipairs(v.rows) do if row:IsShown() and row.key == "Bluey Heeler" then row40 = row end end
check(row40 ~= nil, "(Bluey linked into the 40)")
if row40 then
    local text = MenuFor(row40)
    check(text ~= L.INVITE and text:find(L.INVITE, 1, true), "not listed: Invite greyed")
    local before = #INVITES
    row40:Click(); Tick(1)
    v.menu.rows[1]:Click(); Tick(1)
    check(#INVITES == before, "and does nothing")
    check(MenuFor(row40):find(L.INVITE, 1, true) and v.menu.rows[2] ~= nil, "(Whisper and Who is stay)")
end

-- Links made before sharing (this PC only) move into the guild's.
local g = ns.GuildData()
B.Store().rdl = nil
g.raidLinks = { ["6"] = { k = "Ned Jones", at = GetServerTime() } }
check(T.Match(r1.signups[1]) == "Ned Jones" and g.raidLinks == nil and B.Store().rdl.l["6"].k == "Ned Jones",
    "old links move in")

-- A raid too big for one message (80 sign-ups, long names): names shortened, then the last sign-ups
-- left off; the comp's 40 are always kept.
local huge = BigRaid("900000000000000004", GetServerTime() + 86400)
for i = 41, 80 do
    huge.signups[#huge.signups + 1] = U(string.rep("Benchwarmer", 6) .. i, string.format("4000000000000%05d", i), "Mage", "Frost Frost Frost Frost")
end
for _, x in ipairs(huge.signups) do x.n = x.n .. string.rep("!", 30) end
for i, x in ipairs(huge.slots) do x.n = huge.signups[i].n end
app.raids, app.at = { huge }, GetServerTime() - 5
YeahNahMateLinkData = app
FireEvent("GUILD_ROSTER_UPDATE")
Tick(15)
local last = Of("rdc")[#Of("rdc")]
check(last.ev == app.at and last.d.id == "900000000000000004", "the huge raid is sent")
check(#Ser:Serialize(last) < 8000, "under 8 KB (" .. #Ser:Serialize(last) .. " bytes)")
YeahNahMateLinkData = nil
B.Store().rdc = nil
Send(last, "Bluey Heeler")
Tick(2)
local hr = T.Raids()[1]
local placed = 0
for _, t in ipairs(T.Teams(hr)) do if not t.rest then placed = placed + #t.people end end
check(hr and placed == 40 and #hr.signups >= 40 and #hr.signups < 80, "a guildie gets all 40 in the comp, some of the bench left off ("
    .. (hr and #hr.signups or 0) .. " sign-ups)")

-- One team rule: the Teams page splits the same as the Raids list and the stats link.
local function Comp(title, groups)
    local slots = {}
    for _, gr in ipairs(groups) do
        for o = 1, 5 do slots[#slots + 1] = { uid = gr .. "0" .. o, name = "P" .. gr .. o, class = "Mage", spec = "Fire",
            role = "", status = "primary", group = gr, slot = o } end
    end
    return { id = "1", title = title, start = GetServerTime(), signups = {}, slots = slots }
end
local function Both(r)
    local page = {}
    for _, t in ipairs(T.Teams(r)) do page[#page + 1] = #t.people end
    local plan = ns.RaidPlan.FromDiscord(r)
    local list = {}
    for _, t in ipairs(ns.RaidPlan.Teams(plan).teams) do list[#list + 1] = #t.people end
    return table.concat(page, "+"), table.concat(list, "+")
end
local a, c = Both(Comp("WED - Barrow Deeps - 10", { 1, 2, 4, 5 }))
check(a == "10+10" and c == a, "Barrow Deeps 10, groups 1-2 and 4-5: two teams of 10 on both (" .. a .. ", " .. c .. ")")
a, c = Both(Comp("WED - Barrow Deeps - 10", { 1, 2, 3, 4 }))
check(a == "10+10" and c == a, "Barrow Deeps 10, groups 1-4 with no gap: still two teams of 10 on both (" .. a .. ", " .. c .. ")")
a, c = Both(Comp("THU - Hyjal Summit: 20", { 1, 2, 4, 5 }))
check(a == "20" and c == a, "Hyjal 20 with group 3 left empty: one team of 20 on both (" .. a .. ", " .. c .. ")")
a, c = Both(Comp("THU - Hyjal Summit: 20", { 1, 2, 3, 4 }))
check(a == "20" and c == a, "Hyjal 20, groups 1-4: one team (" .. a .. ", " .. c .. ")")
a, c = Both(Comp("Some raid we don't know", { 1, 2, 4, 5 }))
check(a == "10+10" and c == a, "a raid we can't place: split where a group is skipped, on both (" .. a .. ", " .. c .. ")")

check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
