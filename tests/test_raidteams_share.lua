-- Raids > Teams shared with the guild (RaidTeams.lua "Sharing"): anyone with the app sends the
-- Discord raids, one message per raid (8 KB each at most); a newer read replaces the set (a raid gone
-- from Discord goes), an older one is ignored. Who is: anyone changes it, merged person by person
-- (the newest change wins). Invite: only for someone listed in the raid (a team or Not placed).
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
local shared = Snapshot()
check(#T.Raids() == 2 and shared == fromApp, "a member's raids (Bluey isn't a manager): the same raids, teams, Away and Discord link as the app's")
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
check(T.sharedBy == "Bluey Heeler", "the same read from someone else changes nothing")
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

-- Who is links: my links go out (a few seconds after, once for several).
local function E(key, at, by) return key .. "\31" .. at .. "\31" .. by end
local nLinks = #Of("rdl")
check(T.CanLink(), "I can change Who is")
check(T.Link("1", "Bluey Heeler") and T.Link("7", false), "two links")
Tick(1)
check(#Of("rdl") == nLinks, "not sent at once")
Tick(T.LINK_SEND_GAP + 1)
local rdl = Of("rdl")
local mine = rdl[#rdl]
check(#rdl == nLinks + 1 and mine.l["1"]:find("^Bluey Heeler\31%d+\31Ned Jones$") and mine.l["7"]:find("^%-\31"), "then once, with both")

-- Anyone's links are taken, person by person: a newer change wins, an older one doesn't, and the
-- people they didn't touch keep mine.
local r1 = Raid("900000000000000001")
local spare = r1.signups[3]
local now = GetServerTime()
Send({ t = "BRD", k = "rdl", l = { ["7"] = E("Chilli Heeler", now + 1, "Chilli Heeler") }, ev = now + 1 }, "Chilli Heeler")
Tick(2)
local key, how = T.Match(spare)
check(key == "Chilli Heeler" and how == "link", "a member's newer link is taken")
check(T.Match(r1.signups[2]) == "Bluey Heeler", "and my link for Bluey stays")
Send({ t = "BRD", k = "rdl", l = { ["7"] = E("Bingo Heeler", now - 100, "Bingo Heeler"), ["x"] = E("Bad", now, "X"),
    ["8"] = 5, ["9"] = "junk" }, ev = now + 2 }, "Bingo Heeler")
Tick(2)
check(T.Match(spare) == "Chilli Heeler", "an older change is ignored")
check(B.Store().rdl.l["x"] == nil and B.Store().rdl.l["8"] == nil and B.Store().rdl.l["9"] == nil, "bad entries left out")
Send({ t = "BRD", k = "rdl", l = { ["7"] = E("", now + 3, "Bingo Heeler") }, ev = now + 3 }, "Bingo Heeler")
Tick(2)
key, how = T.Match(spare)
check(how ~= "link", "a newer forget is taken (back to guessing)")
Send({ t = "BRD", k = "rdl", l = { ["7"] = E("Bingo Heeler", now + 4, "Bingo Heeler") }, ev = now + 4 }, "Bingo Heeler")
Tick(2)
check(T.Match(spare) == "Bingo Heeler", "(Bingo sets Spare Guy)")

-- A member can change Who is too, and sees the edit box.
B.simRank = 4
check(T.CanLink(), "a member can change Who is")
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
    check(v.linkBox.edit:IsShown() and not v.linkBox.readOnly:IsShown(), "a member's Who is: the edit box")
    v.linkBox.close:Click(); Tick(1)
end
B.simRank = nil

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

-- Links made before sharing (this PC only): they move into the guild's and go out (not over a link
-- the guild has).
local g = ns.GuildData()
Tick(T.LINK_SEND_GAP + 1)                 -- (the link above goes out first)
local before = #Of("rdl")
B.Store().rdl.l["7"] = { k = "Bingo Heeler", at = GetServerTime(), by = "Bingo Heeler" }
g.raidLinks = { ["6"] = { k = "Ned Jones", at = GetServerTime() }, ["7"] = { k = "Chilli Heeler" }, ["5"] = { none = true } }
FireEvent("GUILD_ROSTER_UPDATE")
Tick(T.LINK_SEND_GAP + 2)
check(g.raidLinks == nil and B.Store().rdl.l["6"].k == "Ned Jones" and B.Store().rdl.l["5"].none
    and B.Store().rdl.l["7"].k == "Bingo Heeler", "old links move in, not over the guild's")
check(#Of("rdl") == before + 1 and Of("rdl")[#Of("rdl")].l["6"]:find("^Ned Jones\31"), "and go out (" .. before .. " -> " .. #Of("rdl") .. ")")

-- Lots of links go in parts (a message is 8 KB at most), each merged on its own.
for i = 1, 150 do B.Store().rdl.l[string.format("5000000000000%05d", i)] = { k = "Somebody Longname", at = GetServerTime(), by = "Somebody Longname" } end
local parts = T.LinksMessages(B.Store().rdl)
local big = 0
for _, m in ipairs(parts) do big = math.max(big, #Ser:Serialize(m)) end
check(#parts >= 3 and big < 7400, "150+ links: " .. #parts .. " parts, the biggest " .. big .. " bytes")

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

-- Refresh (Zacslip, 10 Dec: guildies had an old list and no way to update it).
do
    local reqs = {}
    ns.Listen("SENT", function(msg, channel) if msg.t == "REQ" and msg.w == "RDQ" then reqs[#reqs + 1] = { m = msg, ch = channel } end end)
    local function Ask(from, ev)
        INJECT("YNM", Ser:Serialize({ t = "REQ", w = "RDQ", ev = ev, v = ns.PROTOCOL }), "GUILD", from)
    end
    -- Start as the app holder with a fresh read, shared.
    Tick(3600, 600)
    app.at = GetServerTime() - 1800
    YeahNahMateLinkData = app
    T.Load()
    FireEvent("GUILD_ROSTER_UPDATE"); Tick(15)
    local mine = B.Store().rdc
    check(mine and mine.by == ns.me and #mine.r > 0, "(I hold a set I shared from the app)")
    -- Asked by someone with an older list: one guild copy a moment later, the app holder's name kept.
    local n0 = #Of("rdc")
    Ask("Bluey Heeler", mine.ev - 500)
    Tick(1)
    check(#Of("rdc") == n0, "not at once: a short wait first")
    Tick(4)
    local got = #Of("rdc") - n0
    check(got == #mine.r and Of("rdc")[#Of("rdc")].sh == ns.me, "a newer list: my raids go to the guild once, sh = who shared them")
    -- The same asker within a minute: no second copy.
    n0 = #Of("rdc")
    Ask("Bluey Heeler", mine.ev - 500)
    Tick(5)
    check(#Of("rdc") == n0, "the same asker again within a minute: nothing")
    -- Someone with a list as new as mine: nothing.
    Ask("Chilli Heeler", mine.ev)
    Tick(5)
    check(#Of("rdc") == n0, "asker already has it: nothing")
    -- Someone else answers first: I stay quiet.
    Ask("Bingo Heeler", mine.ev - 500)
    INJECT("YNM", Ser:Serialize({ t = "BRD", k = "rdc", d = mine.r[1], ev = mine.ev, v = ns.PROTOCOL }), "GUILD", "Bandit Heeler")
    Tick(5)
    check(#Of("rdc") == n0, "another guildie answered as new: I don't send it again")

    -- The page: the read line and the button.
    UI.Open("raids"); Tick(1)
    local pg = UI.raidsPage
    pg.sel = nil; pg.viewBtns[1]:Click(); Tick(1)
    local lb = pg.list
    check(lb.read:IsShown() and lb.read:GetText():find("Discord: read", 1, true), "the list shows when Discord was read")
    check(lb.refresh:IsShown() and lb.refresh:GetText() == L.RAIDS_SHARE_RELOAD, "the app holder's button: Reload to share")

    -- A guildie without the app: Refresh asks the guild.
    YeahNahMateLinkData = nil
    T.Load(); UI.Dirty(); Tick(1)
    check(lb.refresh:GetText() == L.RAIDS_REFRESH and lb.refresh:IsEnabled(), "without the app: Refresh")
    local held = T.ReadInfo()
    lb.refresh:Click(); Tick(1)
    check(#reqs == 1 and reqs[1].ch == "GUILD" and reqs[1].m.ev == held, "Refresh asks the guild, with my list's read time")
    check(not lb.refresh:IsEnabled() and not T.Refresh(), "once a minute")
    check(lb.read:GetText():find(L.RAIDS_REFRESH_ASKING, 1, true), "the line says it's asking")
    Tick(T.RESULT_WAIT + 1)
    check(T.refreshResult == "none" and lb.read:GetText():find(L.RAIDS_REFRESH_NONE, 1, true), "nobody newer: says so")
    Tick(60)
    check(lb.refresh:IsEnabled() and lb.read:GetText():find("Discord: read", 1, true), "a minute on: Refresh again, the read time back")
    lb.refresh:Click(); Tick(2)
    INJECT("YNM", Ser:Serialize({ t = "BRD", k = "rdc", d = mine.r[1], ev = held + 900, sh = "Chilli Heeler", v = ns.PROTOCOL }), "GUILD", "Bluey Heeler")
    Tick(T.RESULT_WAIT)
    local at, by = T.ReadInfo()
    check(T.refreshResult == "newer" and at == held + 900 and by == "Chilli Heeler",
        "a newer list came: shown, the app holder named (" .. tostring(T.refreshResult) .. ", " .. tostring(at and at - held) .. ", " .. tostring(by) .. ")")
    -- Old: orange after 6 hours.
    Tick(7 * 3600, 600); UI.Dirty(); Tick(1)
    check(lb.read:GetText():find("|cffff9040", 1, true), "over 6 hours old: orange")
end

check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
