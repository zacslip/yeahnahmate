-- Raids list as cards, the post's description, and the raid found by its Discord channel (Zacslip,
-- 13 Dec: "HEROIC TIER THURSDAY" and "40 MAN ONY!!!" name no raid, but their channels do; "pull more
-- data ... like the description at the top. and turn the raid listings into cards.").
math.randomseed(45)
YeahNahMateDB = nil
FAKE.myRank = 4

local NOW = GetServerTime()
local function U(name, uid, cls, spec) return { n = name, u = uid, c = cls, s = spec, r = "Melee", st = "primary" } end
local DESC = "2. HEROIC TIER\nFor those who enjoy a challenge.\n\n- Come along, have a crack.|cffff0000red|r"
YeahNahMateLinkData = { v = 1, at = NOW - 600, raids = {
    { id = "900000000000000031", title = "HEROIC TIER THURSDAY", channel = "OCE 20-Man Hyjal Summit", desc = DESC,
      start = NOW + 3600, leader = "Lead Person", read = NOW - 600, hasComp = true,
      signups = { U("Ned Jones", "9", "Shaman", "Enhancement"), U("Spare", "2", "Mage", "Frost") }, slots = {} },
    { id = "900000000000000032", title = "40 MAN ONY!!!", channel = "40-Man Onyxia\226\128\153s Lair",
      start = NOW + 7200, leader = "Lead Person", read = NOW - 600, hasComp = false, signups = {}, slots = {} },
    { id = "900000000000000033", title = "Friday fun", channel = "general", desc = ("long words "):rep(80),
      start = NOW + 9000, leader = "Lead Person", read = NOW - 600, hasComp = false, signups = {}, slots = {} },
} }

RAID_TEAMS = true
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
RAID_TEAMS = nil
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
local RP, RT, RD, L, UI = ns.RaidPlan, ns.RaidTeams, ns.RaidData, ns.L, ns.UI
local OUT = {}
ns.Listen("SENT", function(m) OUT[#OUT + 1] = m end)

-- The raid by its title, else its channel.
local raids = RT.Raids()
check(RP.RaidOf(raids[1]) == RD.BY_CODE.hy and RP.FromDiscord(raids[1]).rd == "hy", "HEROIC TIER THURSDAY: Hyjal, from its channel")
check(RP.RaidOf(raids[2]) == RD.BY_CODE.on and RP.FromDiscord(raids[2]).size == 40, "40 MAN ONY!!!: Onyxia (40), from its channel")
check(RP.RaidOf(raids[3]) == nil, "a channel that names no raid: none")
check(RP.RaidOf({ title = "Hyjal Summit 20", channel = "40-Man Onyxia's Lair" }) == RD.BY_CODE.hy, "the title wins over the channel")

-- The description: lines kept, | made / (no colour codes from a post), long ones cut.
check(raids[1].desc == "2. HEROIC TIER\nFor those who enjoy a challenge.\n\n- Come along, have a crack./cffff0000red/r",
    "the description is kept, its | made / [" .. raids[1].desc .. "]")
check(raids[2].desc == "", "no description: empty")
check(#raids[3].desc <= RT.DESC_BYTES + 3, "a long description is cut")

-- Shared with the guild (the board's rdc): a guildie without the app gets the description too.
RT.Share()                                   -- (already shared at log-in)
local sent
for _, d in ipairs(ns.Board.Store().rdc.r) do if d.id == "900000000000000031" then sent = d end end
check(sent and sent.desc == raids[1].desc, "the shared raid carries its description")
local app = YeahNahMateLinkData
YeahNahMateLinkData = nil
RT.Load()
local back
for _, r in ipairs(RT.Raids()) do if r.id == "900000000000000031" then back = r end end
check(back and back.desc == raids[1].desc and back.channel == "OCE 20-Man Hyjal Summit", "read back from the guild's copy: description and channel")
YeahNahMateLinkData = app
RT.Load()

-- The Raids list: cards.
UI.Open("raids"); Tick(1)
local p = UI.raidsPage
p.viewBtns[1]:Click(); Tick(1)
local c1, c2, c3 = p.list.rows[1], p.list.rows[2], p.list.rows[3]
check(#p.list.rows == 3 and c1:IsShown() and c3:IsShown(), "three raid cards")
check(c1.name:GetText():find("Hyjal Summit", 1, true) and c1.name:GetText():find(L.RAIDS_DISCORD_TAG, 1, true)
    and c1.icon:GetTexture() == RD.BY_CODE.hy.icon, "card 1: Hyjal Summit (Discord), its icon")
check(c1.when:GetText():find("Lead Person", 1, true), "the leader")
check(c1.desc:GetText():find("HEROIC TIER  For those", 1, true) and not c1.desc:GetText():find("\n", 1, true),
    "the description on the card, lines run together")
check(c1.placed:GetText():find(L.RAIDS_DISCORD_NO_COMP, 1, true) and c1.counts:GetText() == string.format(L.RAIDS_CARD_COUNTS, 2, 0),
    "no comp yet; 2 signed up, 0 on the bench")
check(c1.mine and c1.edge:IsShown() and c1.me:GetText():find(L.RAIDS_ME_SIGNED, 1, true), "I'm signed up: my card, gold edge")
check(c2.name:GetText():find("Onyxia", 1, true) and c2.desc:GetText() == "40 MAN ONY!!!", "no description: the post's title instead")
check(not c2.mine and not c2.edge:IsShown() and c2.me:GetText() == "", "not mine")
check(c3.icon:GetTexture() == RD.ICON_OTHER and c3.name:GetText():find("Friday fun", 1, true), "a raid we can't tell: the other icon, its title")
-- Hover: the title and the whole description, line by line.
c1:GetScript("OnEnter")(c1)
check(c1.tipTitle == "HEROIC TIER THURSDAY" and c1.tipDesc == raids[1].desc, "hover: the post's title and its whole description")
c1:GetScript("OnLeave")(c1)
check(p.list.child._h == 3 * 78 - 4 and p.list.scroll:IsShown(), "three cards: the scrolling list is three cards tall")
c1:Click(); Tick(1)
check(p.sel == "d:900000000000000031", "a click opens the raid")

-- The raid's page: a Description button after the teams shows the whole description.
local v = p.teams
check(v.aboutBtn:IsShown() and not v.about:IsShown(), "the raid's page: a Description button, the people list first")
v.aboutBtn:Click(); Tick(1)
check(v.about:IsShown() and v.about.text:GetText() == raids[1].desc, "Description: the whole text, lines kept")
local anyRow = false
for _, r in ipairs(v.rows) do if r:IsShown() then anyRow = true end end
check(not anyRow and not v.heads[1]:IsShown() and not v.invite:IsShown(), "the people list makes room for it")
v.teamBtns[1]:Click(); Tick(1)
check(not v.about:IsShown() and v.heads[1]:IsShown(), "a team button brings the people back")
v.back:Click(); Tick(1)
p.sel = "d:900000000000000032"; UI.Dirty(); Tick(1)
check(not v.aboutBtn:IsShown(), "a raid with no description: no Description button")
v.back:Click(); Tick(1)

-- More raids than fit: more cards in the scrolling list (Zacslip, 13 Dec: a scroll bar on the side, not a pager).
for i = 4, 7 do
    app.raids[i] = { id = "90000000000000004" .. i, title = "Barrow Deeps " .. i, start = NOW + 10000 + i * 60, leader = "L",
        read = NOW - 600, hasComp = false, signups = {}, slots = {} }
end
RT.Load(); UI.Dirty(); Tick(1)
check(#p.list.rows == 7 and p.list.rows[7]:IsShown() and p.list.rows[7].name:GetText():find("Barrow Deeps", 1, true),
    "seven raids: seven cards in the scrolling list")
check(p.list.child._h == 7 * 78 - 4, "the list is seven cards tall (the scroll bar shows past four)")
app.raids[7], app.raids[6], app.raids[5], app.raids[4] = nil, nil, nil, nil
RT.Load(); UI.Dirty(); Tick(1)
check(not p.list.rows[4]:IsShown() and p.list.rows[3]:IsShown() and p.list.child._h == 3 * 78 - 4, "back to three: the spare cards hide")
check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
