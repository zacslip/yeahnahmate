-- Discord raids around the addon (Zacslip, 9 Dec): each raid's own icon beside its name (the game's
-- icons, Data/Raids.lua), Discord raids on the Calendar (grid and day cards, with Open on the Raids
-- tab and a link to the raid's Discord post to copy), and Post a raid greyed out with a tooltip while
-- raids are organised on Discord (RaidPlan.PostOff). Teams off: no Discord raids, Post still off.
math.randomseed(41)
YeahNahMateDB = nil
FAKE.myRank = 4

local NOW = GetServerTime()
local t = date("*t", NOW + 86400)
local START = time({ year = t.year, month = t.month, day = t.day, hour = 18 })
local function U(name, uid, cls, spec) return { n = name, u = uid, c = cls, s = spec, r = "Melee", st = "primary" } end
local function S(name, uid, cls, spec, g, o) return { n = name, u = uid, c = cls, s = spec, g = g, o = o } end
YeahNahMateLinkData = { v = 1, at = NOW - 600, raids = {
    { id = "900000000000000001", server = "800000000000000001", chan = "700000000000000001",
      title = "WEDNESDAY NIGHT - Barrow Deeps - 10", start = START, leader = "Lead Person", read = NOW - 600,
      hasComp = true, signups = { U("Bluey", "1", "Warrior", "Fury"), U("Spare", "2", "Mage", "Frost") },
      slots = { S("Bluey", "1", "Warrior", "Fury", 1, 1) } },
    -- No channel saved (an older app): the link falls back to Raid-Helper's Web View.
    { id = "900000000000000002", title = "SAT - Mystery raid", start = START + 3 * 86400, leader = "Lead Person",
      read = NOW - 600, hasComp = false, signups = {}, slots = {} },
    -- Junk ids never make a link.
    { id = "900000000000000003", server = "1/../x", chan = "abc", title = "Hyjal Summit 20",
      start = START + 4 * 86400, leader = "", read = NOW - 600, hasComp = false, signups = {}, slots = {} },
} }

RAID_TEAMS = true
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
RAID_TEAMS = nil
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
local RP, RD, L, UI = ns.RaidPlan, ns.RaidData, ns.L, ns.UI

-- Icons: every raid has one of the game's icons; a raid we don't know gets the other one.
for _, r in ipairs(RD.LIST) do
    check(type(r.icon) == "string" and r.icon:find("^Interface\\Icons\\"), r.name .. " has a game icon")
end
check(RD.Icon(nil) == RD.ICON_OTHER and RD.IconText(nil):find(RD.ICON_OTHER, 1, true), "an unknown raid: the other icon")
check(RD.IconText(RD.BY_CODE.on, 20):find("INV_Misc_Head_Dragon_Black:20:20", 1, true), "Onyxia: the dragon head, at the size asked")

-- Links back to Discord.
local plans = {}
for _, r in ipairs(ns.RaidTeams.Raids()) do plans[r.id] = RP.FromDiscord(r) end
check(RP.Link(plans["900000000000000001"]) == "https://discord.com/channels/800000000000000001/700000000000000001/900000000000000001",
    "a raid with its channel: the link to its Discord post")
check(RP.Link(plans["900000000000000002"]) == "https://raid-helper.xyz/event/900000000000000002",
    "no channel saved: Raid-Helper's Web View")
check(RP.Link(plans["900000000000000003"]) == "https://raid-helper.xyz/event/900000000000000003",
    "junk server/channel ids are dropped, never put in a link")

-- Discord mode.
check(RP.DiscordMode(), "Discord raids showing: Discord mode")
local day = RP.OnDay(t.year, t.month, t.day)
check(#day == 1 and day[1].key == "d:900000000000000001" and day[1].plan.title:find("Barrow", 1, true),
    "the Calendar's day: Wednesday's Discord raid")

-- Raids tab: icons in the list, Post a raid greyed out with the reason.
UI.Open("raids"); Tick(1)
local p = UI.raidsPage
p.viewBtns[1]:Click(); Tick(1)
local row = p.list.rows[1]
check(row:IsShown() and row.cells[3]:GetText():find("Spell_Nature_Sleep", 1, true), "Barrow Deeps row: its icon")
check(p.list.rows[2].cells[3]:GetText():find(RD.ICON_OTHER, 1, true), "a raid we don't know: the other icon")
check(p.post:IsShown() and not p.post:IsEnabled(), "Post a raid greyed out")
local tip = {}
local add = GameTooltip.AddLine
GameTooltip.AddLine = function(_, text) tip[#tip + 1] = text end
p.post._scripts.OnEnter(p.post); Tick(1)
check(tip[2] == L.RAIDS_POST_DISCORD_TIP, "its tooltip: raids are organised on Discord")
UI.PostRaid(); Tick(1)
check(not p.formBox:IsShown(), "the Calendar's Raid button can't open the form either")

-- Calendar: the raid on its day, a card with Open and the link.
UI.Open("calendar")
local cal
for _, o in ipairs(CREATED) do if o.dayScroll then cal = o end end
cal.offset, cal.sel, cal.mode = 0, t.day, nil
if t.month ~= date("*t").month then cal.offset = 1 end
UI.Select("calendar"); Tick(1)
local cell
for _, c in ipairs(cal.cells) do if c.day == t.day and c:IsShown() then cell = c end end
check(cell and cell.e1:GetText():find("Barrow Deeps", 1, true) and cell.e1:GetText():find("Spell_Nature_Sleep", 1, true),
    "the month: Barrow Deeps with its icon on its day")
tip = {}
cell._scripts.OnEnter(cell)
check(tip[1] and tip[1]:find("Barrow Deeps", 1, true), "hovering the day names it")
local card = cal.details[1]
check(card:IsShown() and card.title:GetText():find("Barrow Deeps", 1, true), "its card on the day")
check(card.roles:GetText():find("1/10", 1, true) and card.going:GetText():find(L.RAIDS_ME_NONE, 1, true),
    "the card: In 1/10, and I'm not on it")
check(card.link:IsShown() and card.link:GetText() == RP.Link(plans["900000000000000001"]), "the link to its Discord post")
check(card.openRaid:IsShown() and not card.yes:IsShown() and not card.remove:IsShown() and not card.pin:IsShown(),
    "Open on the Raids tab; no answers, remove or pin")
tip = {}
card._scripts.OnEnter(card)
check(tip[2] == L.CAL_DISCORD_TIP, "the card's tooltip says sign-ups are on Discord")
card.openRaid:Click(); Tick(1)
check(UI.Showing("raids") and p.teams:IsShown() and p.sel == "d:900000000000000001", "Open: the raid's teams page")

-- The Calendar's new event form: Raid greyed out.
UI.Open("calendar")
cal.mode, cal.formLoaded = "new", false
UI.Select("calendar"); Tick(1)
check(cal.form.raidKind and not cal.form.raidKind:IsEnabled(), "new event: Raid greyed out")
cal.mode = nil

-- An addon raid on the same day keeps its own card next to Discord's.
local key = ns.Raids.Post({ rd = "on", at = START + 3600 })
UI.Open("calendar")
cal.sel = t.day
UI.Select("calendar"); Tick(1)
check(cal.details[1].plan ~= nil and cal.details[2]:IsShown() and cal.details[2].key == key
    and not cal.details[2].link:IsShown(), "our raid's card: after Discord's, no link box")

-- Teams off: no Discord on the Calendar, Post a raid works.
ns.RaidTeams.ON = false
check(not RP.DiscordMode() and #RP.OnDay(t.year, t.month, t.day) == 0, "Teams off: not Discord mode, nothing on the day")
UI.Open("raids"); p.viewBtns[1]:Click(); Tick(1)
check(p.post:IsShown() and not p.post:IsEnabled(), "Teams off: Post a raid still greyed out")
tip = {}
p.post._scripts.OnEnter(p.post); Tick(1)
check(tip[2] == L.RAIDS_POST_DISCORD_TIP, "with the Discord tooltip")
UI.PostRaid(); Tick(1)
check(not p.formBox:IsShown(), "and the Calendar's Raid button opens no form")
p.OpenForm(nil); Tick(1)
check(not p.formBox:IsShown() and p.form == nil, "nor does anything else")
UI.Open("calendar")
cal.mode, cal.formLoaded = "new", false
UI.Select("calendar"); Tick(1)
check(not cal.form.raidKind:IsEnabled(), "Teams off: the Calendar's Raid greyed out too")
cal.mode = nil
ns.RaidTeams.ON = true
GameTooltip.AddLine = add

check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
