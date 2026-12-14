-- Raids > Teams (RaidTeams.lua, UI/RaidTeams.lua): raids from Discord's Raid-Helper through the YNM
-- Raid Link app's Data.lua (the YeahNahMateLinkData global). Teams split at a skipped group, Not
-- placed, Discord names matched to guildies (whole name, first word, a "(note)" or " - note" left
-- off, a link that's kept), Not a guildie / Forget, invites one click at a time, Make raid, two raids
-- in the Raids list (click in, < Back), bad data ignored, and the page with no app / no raids.
math.randomseed(31)
YeahNahMateDB = nil
FAKE.myRank = 0                           -- the guild master: Who is links are theirs to change

local NOW = os.time()
local function S(name, uid, cls, spec, g, o) return { n = name, u = uid, c = cls, s = spec, g = g, o = o } end
local function U(name, uid, cls, spec, st) return { n = name, u = uid, c = cls, s = spec, r = "Melee", st = st or "primary" } end
YeahNahMateLinkData = { v = 1, at = NOW - 600, raids = {
    { id = "900000000000000002", title = "SAT - Test Lair - 20", start = NOW + 3 * 86400, leader = "Lead Person",
      channel = "20-Man", read = NOW - 600, hasComp = false, signups = { U("Bluey", "1", "Warrior", "Fury") }, slots = {} },
    { id = "900000000000000001", title = "WED - Test Deeps - 10", start = NOW + 86400, leader = "Lead Person",
      channel = "10-Man Test", updated = NOW - 700, read = NOW - 600, hasComp = true,
      signups = { U("Bluey", "1", "Tank", "Protection"), U("bingo heeler", "2", "Priest", "Holy"),
          U("Chilli (mage)", "3", "Mage", "Frost"), U("Bandit - Tank", "4", "Rogue", "Combat"),
          U("Stranger", "5", "Hunter", "Marksmanship"), U("Ned Jones", "6", "Shaman", "Elemental"),
          U("Spare Guy", "7", "Druid", "Restoration"), U("Away Guy", "8", "Absence", "Absence", "absence") },
      slots = { S("Ned Jones", "6", "Shaman", "Elemental", 1, 1), S("Bluey", "1", "Tank", "Protection", 1, 2),
          S("bingo heeler", "2", "Priest", "Holy", 2, 1), S("Chilli (mage)", "3", "Mage", "Frost", 2, 2),
          S("Bandit - Tank", "4", "Rogue", "Combat", 4, 1), S("Stranger", "5", "Hunter", "Marksmanship", 4, 2),
          S("No group", "9", "Mage", "Fire", 0, 1), "junk" } },
    "junk", { title = "no id" },
} }

RAID_TEAMS = true                         -- Teams is off in released builds; switched on for this test
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
RAID_TEAMS = nil
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
local T, L, UI = ns.RaidTeams, ns.L, ns.UI

-- Reading.
local raids = T.Raids()
check(#raids == 2 and raids[1].title == "WED - Test Deeps - 10" and raids[2].title == "SAT - Test Lair - 20",
    "two good raids read, soonest first; junk ignored")
check(T.NextIndex() == 1, "the next raid shows first")
local r = raids[1]
check(#r.slots == 6, "slots with no group and junk dropped")

-- Teams.
local teams = T.Teams(r)
check(#teams == 3, "Team A, Team B, Not placed")
check(teams[1].label == string.format(L.RTEAMS_TEAM, "A") and #teams[1].people == 4
    and teams[1].groups[1] == 1 and teams[1].groups[2] == 2, "Team A = groups 1-2")
check(teams[2].label == string.format(L.RTEAMS_TEAM, "B") and #teams[2].people == 2 and teams[2].groups[1] == 4,
    "Team B = group 4 (group 3 skipped)")
check(teams[3].rest and #teams[3].people == 1 and teams[3].people[1].name == "Spare Guy",
    "Not placed: signed up, in no group, not away")
check(T.Away(r) == 1, "one away")
check(#T.Teams(raids[2]) == 1 and T.Teams(raids[2])[1].rest, "no comp: everyone Not placed")

-- Names.
local function M(name) for _, p in ipairs(r.signups) do if p.name == name then return T.Match(p) end end end
check(M("Bluey") == "Bluey Heeler", "first word matches when one guildie has it")
check(M("bingo heeler") == "Bingo Heeler", "whole name, any case")
check(M("Chilli (mage)") == "Chilli Heeler", "a (note) left off")
check(M("Bandit - Tank") == "Bandit Heeler", "a - note left off")
check(M("Stranger") == nil, "no guildie: unmatched")
local _, how = M("Bluey")
check(how == "name", "a name match is a guess")

T.Link("5", "Bluey Heeler")
local k, how2 = M("Stranger")
check(k == "Bluey Heeler" and how2 == "link", "a link wins")
check(ns.Board.Store().rdl.l["5"].k == "Bluey Heeler", "the link is saved (the guild board, shared)")
T.Link("1", false)
local k1, how1 = M("Bluey")
check(k1 == nil and how1 == "none", "Not a guildie: no guessing")
T.Link("1", nil)
T.Link("5", nil)
check(M("Bluey") == "Bluey Heeler" and M("Stranger") == nil, "Forget: back to guessing")
local found = T.Find("heel")
check(#found == 4 and found[#found].name == "Bandit Heeler", "find: online first, offline last")

-- Invites.
INVITES = {}
local a = teams[1]
local c = T.Counts(a)
check(c.total == 4 and c.matched == 4 and c.ready == 3 and c.group == 1, "Team A: 4 matched, 3 to invite, me in")
check(T.Next(a) == "Bluey Heeler", "next to invite: Bluey (I'm skipped)")
T.InviteNext(a)
check(INVITES[1] == "Bluey Heeler", "Invite next sends one invite")
check(T.Next(a) == "Bingo Heeler", "just invited: skipped for a minute")
FAKE.party = { "Bluey Heeler" }; FAKE.group = 2
check(T.State("Bluey Heeler") == "group", "Bluey joined: in the group")
check(not T.Invite("Bandit Heeler") and #INVITES == 1, "offline: no invite")
-- Nobody left (the raid leader saw Invite next grey after 6, 10 Dec): why, and back after a minute.
local fired = 0
ns.Listen("RAID_TEAMS", function() fired = fired + 1 end)
T.Invite("Bingo Heeler"); T.Invite("Chilli Heeler")
check(T.Next(a) == nil, "everyone online invited: nobody next")
local why = T.Why(a)
check(why.invited == 2 and why.unlinked == 0 and why.offline == 0, "why: 2 invited under a minute ago")
check(T.Why(teams[2]).offline == 1 and T.Why(teams[2]).unlinked == 1, "Team B: 1 offline, 1 not linked")
fired = 0
Tick(61)
check(fired > 0 and T.Next(a) == "Bingo Heeler", "a minute on: a redraw, and they can be invited again")
for i = #INVITES, 2, -1 do INVITES[i] = nil end

-- The page.
UI.Open("raids"); Tick(1)
local p = UI.raidsPage
-- One Raids list on top (Zacslip, 8 Dec): no Teams button; Discord raids are rows, a click drills in.
check(#p.viewBtns == 5, "no Teams button")
p.viewBtns[1]:Click(); Tick(1)
local rows = p.list.rows
check(rows[1]:IsShown() and rows[2]:IsShown() and #rows == 2
    and rows[1].name:GetText():find(L.RAIDS_DISCORD_TAG, 1, true), "both Discord raids in the Raids list, tagged Discord")
check(rows[1].placed:GetText():find("4 + 2", 1, true), "the first: placed, per team (a raid of no known size)")
check(rows[2].placed:GetText():find(L.RAIDS_DISCORD_NO_COMP, 1, true), "the second: no comp yet")
rows[1]:Click(); Tick(1)
local v = p.teams
check(v:IsShown() and not p.list:IsShown() and not p.detail:IsShown(), "a click opens its teams page")
check(v.title:GetText():find("WED - Test Deeps - 10", 1, true) and v.title:GetText():find("|T", 1, true) and v.info:GetText():find("Leader Lead Person", 1, true), "the raid's title and leader")
check(v.back:IsShown() and not v.prev:IsShown() and not v.next:IsShown(), "< Back, no < > arrows")
check(v.teamBtns[1]:IsShown() and v.teamBtns[3]:IsShown() and not v.teamBtns[4]:IsShown(), "three team buttons")
check(v.teamBtns[1]:GetText():find("2/4", 1, true), "Team A: 2 of 4 in my group")
check(v.rows[1]:IsShown() and v.rows[4]:IsShown() and not v.rows[5]:IsShown(), "Team A's four people")
check(v.rows[2].cells[3]:GetText():find("Bluey Heeler", 1, true) and v.rows[2].cells[3]:GetText():find("?", 1, true),
    "a guessed match has a ?")
check(v.rows[2].cells[5]:GetText():find(L.RTEAMS_STATE_GROUP, 1, true), "in my group")

-- Click an online person: invite. Click an unmatched one: the link box.
local before = #INVITES
v.invite:Click(); Tick(1)
check(#INVITES == before + 1 and INVITES[#INVITES] == "Bingo Heeler", "Invite next from the page")
-- Clicking a name never invites (Zacslip, 9 Dec: it invited people by mistake): left or right, it
-- opens the menu; Who is opens only when picked (it popping up on every click was annoying).
before = #INVITES
local onlineRow
for _, r in ipairs(v.rows) do if r:IsShown() and r.key and r.state == "online" then onlineRow = onlineRow or r end end
check(onlineRow ~= nil, "a guildie online and not in my group is on the team")
if onlineRow then onlineRow:Click(); Tick(1) end
local menu = v.menu
check(#INVITES == before, "clicking an online guildie's name invites nobody")
check(menu:IsShown() and not v.linkBox:IsShown(), "a left-click opens the menu, not Who is")
if onlineRow then onlineRow:Click(); Tick(1) end
check(not menu:IsShown(), "clicking the same name again closes it")
-- Right-click: the same menu (Invite, Whisper, Who is). Opening it invites nobody; picking Invite does.
if onlineRow then onlineRow:Click("RightButton"); Tick(1) end
check(menu:IsShown() and not v.linkBox:IsShown() and #INVITES == before, "right-click: the menu, no invite yet")
check(menu.rows[1].text:GetText() == L.INVITE and menu.rows[2].text:GetText() == L.WHISPER
    and menu.rows[3].text:GetText() == L.RTEAMS_MENU_WHO and not menu.rows[4]:IsShown(), "Invite, Whisper, Who is this?")
local whispered
local open = ns.Whisper.Open
ns.Whisper.Open = function(m) whispered = m and m.name end
menu.rows[2]:Click(); Tick(1)
check(whispered == onlineRow.key and not menu:IsShown(), "Whisper opens a whisper to them")
ns.Whisper.Open = open
onlineRow:Click("RightButton"); Tick(1)
menu.rows[1]:Click(); Tick(1)
check(#INVITES == before + 1 and INVITES[#INVITES] == onlineRow.key, "picking Invite invites them")
onlineRow:Click("RightButton"); Tick(1)
check(menu.rows[1].text:GetText():find(L.INVITE, 1, true) and menu.rows[1].text:GetText() ~= L.INVITE,
    "just invited: Invite greyed")
menu.rows[1]:Click(); Tick(1)
check(#INVITES == before + 1, "a greyed Invite does nothing")
onlineRow:Click("RightButton"); Tick(1)
menu.rows[3]:Click(); Tick(1)
check(v.linkBox:IsShown() and v.linkBox.title:GetText():find(onlineRow.person.name, 1, true), "Who is this? opens Who is")
v.linkBox.close:Click(); Tick(1)
check(not v.linkBox:IsShown(), "Who is has an x to close it")
check(not v.hint:GetText():find("to invite them", 1, true), "the hint doesn't say a click invites")
v.teamBtns[2]:Click(); Tick(1)
check(v.rows[2].person.name == "Stranger" and v.rows[2].cells[3]:GetText():find(L.RTEAMS_UNMATCHED, 1, true), "Stranger: Click to link")
v.rows[2]:Click(); Tick(1)
menu.rows[3]:Click(); Tick(1)
check(v.linkBox:IsShown() and v.linkBox.title:GetText():find("Stranger", 1, true), "the link box opens")
v.linkBox.edit:SetText("chil"); v.RefreshLink(); Tick(1)   -- the game calls OnTextChanged
check(v.linkBox.rows[1]:IsShown() and not v.linkBox.rows[2]:IsShown() and v.linkBox.rows[1].key == "Chilli Heeler", "typing finds Chilli")
v.linkBox.rows[1]:Click(); Tick(1)
check(not v.linkBox:IsShown() and M("Stranger") == "Chilli Heeler", "a click links them")
check(v.rows[2].cells[3]:GetText():find("Chilli Heeler", 1, true) and not v.rows[2].cells[3]:GetText():find("?", 1, true),
    "shown linked, no ?")
v.rows[1]:Click(); Tick(1)
menu.rows[3]:Click(); Tick(1)
check(v.linkBox:IsShown() and v.linkBox.edit:GetText() == "Bandit Heeler", "Who is opens the box with the match")
v.linkBox.notGuildie:Click(); Tick(1)
check(M("Bandit - Tank") == nil and v.rows[1].cells[3]:GetText():find(L.RTEAMS_GONE_CHAR, 1, true), "Not in the guild")
-- Not in the guild (Zacslip, 10 Dec): the row stays, tinted red, says so on hover, isn't counted or invited.
check(v.rows[1]:IsShown() and v.rows[1].gone:IsShown(), "a not-in-guild row stays, tinted red")
check(v.rows[1].tip[2]:find(L.RTEAMS_GONE_TIP, 1, true), "hover: No longer in the guild")
check(not v.rows[2].gone:IsShown(), "others aren't tinted")
check(T.Gone(v.rows[1].person) == "none" and T.Counts(v.shownTeam).matched == 1, "not counted as matched")
-- Linked to someone who has since left: the full roster no longer has them.
T.Link("5", "Gone Fella")
ns.Guild.complete = true; UI.Dirty(); Tick(1)
local g, gk = T.Gone(v.rows[2].person)
check(g == "left" and gk == "Gone Fella", "linked to a leaver: left")
check(v.rows[2].gone:IsShown() and v.rows[2].cells[3]:GetText():find(L.RTEAMS_GONE_CHAR, 1, true)
    and v.rows[2].tip[3] == string.format(L.RTEAMS_GONE_LEFT, "Gone Fella"), "a leaver: red, Not in the guild, who they were")
check(T.Next(v.shownTeam) == nil and T.Counts(v.shownTeam).matched == 0, "a leaver isn't invited or counted")
T.Link("5", nil)
check(T.Gone(v.rows[2].person) == nil, "Forget: back to normal")
UI.Dirty(); Tick(1)

-- Make raid shows when I lead a party.
FAKE.leader = true; UI.Dirty(); Tick(1)
check(v.makeRaid:IsShown(), "Make raid when leading a party")
v.makeRaid:Click(); Tick(1)
check(FAKE.raid == true, "Make raid converts")

-- Back, then the other raid.
v.back:Click(); Tick(1)
check(p.list:IsShown() and not v:IsShown() and p.sel == nil, "< Back: the Raids list again")
p.list.rows[2]:Click(); Tick(1)
check(v.title:GetText():find("SAT - Test Lair - 20", 1, true) and v.info:GetText():find(L.RTEAMS_NO_COMP, 1, true), "the second raid: no comp yet")
check(v.teamBtns[1]:GetText():find(L.RTEAMS_NOT_PLACED, 1, true), "only Not placed")

-- The open raid went from the data: says so, Back still there.
YeahNahMateLinkData = { v = 1, at = NOW, raids = { { id = "77", title = "Other", start = NOW + 86400, signups = {}, slots = {} } } }
T.Load(); UI.Dirty(); Tick(1)
check(v:IsShown() and v.empty:GetText() == L.RTEAMS_GONE and v.back:IsShown(), "a raid gone from the data: says so, Back shows")
-- No raids, then no app.
YeahNahMateLinkData = { v = 1, at = NOW, raids = {} }
T.Load(); UI.Dirty(); Tick(1)
check(v.empty:IsShown() and v.empty:GetText() == L.RTEAMS_EMPTY_NO_RAIDS and not v.rows[1]:IsShown(), "the app with no raids")
YeahNahMateLinkData = nil
T.Load(); UI.Dirty(); Tick(1)
check(v.empty:GetText() == L.RTEAMS_EMPTY_NO_APP, "no app: says how teams get here")
YeahNahMateLinkData = "nonsense"
T.Load(); UI.Dirty(); Tick(1)
check(v.empty:GetText() == L.RTEAMS_EMPTY_NO_APP, "bad data: same as no app")
-- The app's data version (Data.lua v): newer than this addon reads -> update Yeah Nah Mate; older -> update the app.
local good = { id = "77", title = "Other", start = NOW + 86400, signups = {}, slots = {} }
YeahNahMateLinkData = { v = 2, at = NOW, raids = { good } }
T.Load(); UI.Dirty(); Tick(1)
check(#T.Raids() == 0 and v.empty:GetText() == L.RTEAMS_LINK_ADDON_OLD and T.Share() == false,
    "newer app data: not read, not shared, says update Yeah Nah Mate")
YeahNahMateLinkData = { at = NOW, raids = { good } }
T.Load(); UI.Dirty(); Tick(1)
check(#T.Raids() == 0 and v.empty:GetText() == L.RTEAMS_LINK_APP_OLD, "no version: says update the app")
YeahNahMateLinkData = { v = 1, at = NOW, raids = { good } }
T.Load(); UI.Dirty(); Tick(1)
check(#T.Raids() == 1 and T.LinkProblem() == nil, "version 1: read as before")
check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
