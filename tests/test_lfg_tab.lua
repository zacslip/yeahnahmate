-- Our tab on the game's Looking For Group window (15 Dec, step 1): made when their window loads, placed under
-- the lowest tab in their column (another addon's included), a badge counting the guild's open dungeon groups
-- at my level (not mine), the tooltip listing them with who they're still looking for, a click opening our
-- Dungeons tab.
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
local function Msg(t) return Ser:Serialize(t) end
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
local LT = ns.LFGTab
FAKE.level = 25

FireEvent("ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
check(LT.Tab() == nil, "no tab before their window exists")

-- Their window: Listing, Browsing, Who tabs 57 apart past the right edge; another addon's tab under them.
local function At(f, left, top, h)
    f._left, f._top, f._bottom = left, top, top - (h or 54)
    f.GetBottom = function(self) return self._bottom end
    f.GetWidth = function() return 55 end
    return f
end
local win = CreateFrame("Frame", "LFGParentFrame", UIParent)
At(win, 100, 700, 535)
win.ListingTab = At(CreateFrame("Frame", nil, win), 557, 641)
win.BrowsingTab = At(CreateFrame("Frame", nil, win), 557, 583)
win.WhoListingTab = At(CreateFrame("Frame", nil, win), 557, 527)
local other = At(CreateFrame("Frame", nil, win), 557, 471)
win.GetChildren = function() return win.ListingTab, win.BrowsingTab, win.WhoListingTab, other end

FireEvent("ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
local tab = LT.Tab()
check(tab ~= nil and tab:GetParent() == win, "the tab is made on their window")
local p, rel, _, x, y = unpack(tab._pt)
check(rel == win and p == "TOPLEFT" and x == 457 and y == -(700 - 417 + 2), "placed under the other addon's tab, lined up ("
    .. tostring(x) .. "," .. tostring(y) .. ")")
other:Hide()
LT.Place()
p, rel, _, x, y = unpack(tab._pt)
check(y == -(700 - 473 + 2), "with it gone, under their Who tab (" .. tostring(y) .. ")")
-- Another addon's tab hung under ours doesn't count, or both would walk down the window (review, 15 Dec).
local hanger = At(CreateFrame("Frame", nil, win), 557, 415)
hanger.GetNumPoints = function() return 1 end
hanger.GetPoint = function() return "TOPLEFT", tab, "BOTTOMLEFT", 0, -2 end
win.GetChildren = function() return win.ListingTab, win.BrowsingTab, win.WhoListingTab, other, hanger end
LT.Place()
p, rel, _, x, y = unpack(tab._pt)
check(y == -(700 - 473 + 2), "a tab hung under ours doesn't move ours (" .. tostring(y) .. ")")
hanger:Hide()
check(not tab.badge:IsShown(), "no badge with no groups")

-- Groups: one at my level (Shadowfang Keep 20-30), one far off (Scholomance), my own.
local now = GetServerTime()
INJECT("YNM", Msg({ v = 1, t = "GRP", id = 77, d = "sfk", me = "t", nt = 1, nh = 1, nd = 3, ht = 1, hh = 0, hd = 0,
    wt = 0, wh = 1, wd = 2, ps = 2, note = "", u = now + 3600 }), "GUILD", "Chilli Heeler")
INJECT("YNM", Msg({ v = 1, t = "GRP", id = 78, d = "scholo", me = "t", nt = 1, nh = 1, nd = 3, ht = 1, hh = 0, hd = 0,
    wt = 0, wh = 1, wd = 3, ps = 1, note = "", u = now + 3600 }), "GUILD", "Bingo Heeler")
Tick(1)
local c = LT.Counts()
check(c.count == 1 and c.others == 1 and c.groups[1].d == "sfk", "one at my level, one at another")
check(tab.badge:IsShown() and tab.badge.text:GetText() == "1", "the badge says 1")
ns.Dungeons.Post("sfk", "d", { t = 1, h = 0, d = 0 }, "")
Tick(1)
check(LT.Counts().count == 1 and tab.badge.text:GetText() == "1", "my own group isn't counted")

-- The tooltip lists the group with who it still wants; the click opens our Dungeons tab.
local tip = {}
GameTooltip.SetText = function(_, t) tip[#tip + 1] = t end
GameTooltip.AddLine = function(_, t) tip[#tip + 1] = t end
GameTooltip.AddDoubleLine = function(_, a, b) tip[#tip + 1] = a .. " = " .. b end
tab:GetScript("OnEnter")(tab)
local lines = table.concat(tip, " | ")
check(lines:find("Guild dungeon groups", 1, true) and lines:find("1 open at your level", 1, true), "tooltip: title and count (" .. lines .. ")")
check(lines:find("Shadowfang Keep", 1, true) and lines:find("1 healer, 2 dps", 1, true), "tooltip: the dungeon and who it still wants")
check(lines:find("1 more at another level", 1, true), "tooltip: the others")
tab:GetScript("OnClick")(tab)
local panel = LT.Panel()
check(panel and panel:IsShown() and panel:GetParent() == win, "click lays our page over their window")
-- Their round eye is drawn again over our page, where theirs is (31 Dec: the page covered its lower half).
panel:Hide()
check(not panel.top.eye:IsShown(), "no eye of theirs to read: none drawn")
local eye = CreateFrame("Button", "LFGParentFramePortrait", win)
eye.texture = eye:CreateTexture()
eye.texture.GetAtlas = function() return "groupfinder-eye-frame" end
for k, v in pairs({ GetLeft = 95, GetTop = 710, GetWidth = 64, GetHeight = 64 }) do eye.texture[k] = function() return v end end
panel.GetLeft, panel.GetTop = function() return 102 end, function() return 679 end
panel:Show()
local ept = panel.top.eye._pt
check(panel.top.eye:IsShown() and ept[2] == panel and ept[4] == -7 and ept[5] == 31, "the eye, over ours, in its own place")
panel.GetLeft, panel.GetTop = nil, nil
check(tab.selected:IsShown(), "our tab looks picked while it's open")
check(panel.myGroup:IsShown(), "leading a group: it opens on my group")
panel.pickView(1)
check(panel.groupsView:IsShown() and panel.cards[1]:IsShown(), "the open groups list shows")
local seen = {}
for _, cd in ipairs(panel.cards) do if cd:IsShown() then seen[#seen + 1] = cd.title:GetText() end end
check(table.concat(seen, " | "):find("Shadowfang Keep", 1, true), "Chilli's group is on a card (" .. table.concat(seen, " | ") .. ")")
check(panel.viewButtons[1]:GetText():find("(3)", 1, true), "Open groups (3): Chilli's, Bingo's, mine (" .. panel.viewButtons[1]:GetText() .. ")")
panel.pickView(2)
check(panel.availView:IsShown() and not panel.groupsView:IsShown(), "Available guildies list")
panel.groupButton:GetScript("OnClick")(panel.groupButton)
check(panel.myGroup:IsShown(), "leading a group: the left button shows my group")
panel.availButton:GetScript("OnClick")(panel.availButton)
check(panel.availForm:IsShown() and not panel.myGroup:IsShown(), "I'm available opens its form")
panel.availButton:GetScript("OnClick")(panel.availButton)
check(not panel.availForm:IsShown(), "clicking it again goes back to the list")
tab:GetScript("OnClick")(tab)
check(not panel:IsShown() and not tab.selected:IsShown(), "clicking our tab again goes back to their page")

-- Guildies in Blizzard's group finder count too (15 Dec), from his own searches' results.
check(LT.DungeonFor("Dire Maul (North)") == "dmn" and LT.DungeonFor("Stratholme (Main Gate)") == "strat"
    and LT.DungeonFor("The Shaper's Terrace") == "shaper" and LT.DungeonFor("Scarlet Monastery - Graveyard") == "smgy"
    and LT.DungeonFor("Shadowfang Keep") == "sfk", "their activity names match our dungeons")
local ACT = { [1] = { fullName = "Shadowfang Keep", maxNumPlayers = 5 }, [2] = { fullName = "Dire Maul (North)", maxNumPlayers = 5 },
    [3] = { fullName = "Molten Core", maxNumPlayers = 40, minLevelSuggestion = 1, maxLevelSuggestion = 60 } }
local RES = {
    [11] = { leaderName = "Bluey Heeler", numMembers = 1, numGuildMates = 0, activityIDs = { 1 } },        -- guildie, solo
    [12] = { leaderName = "Stranger Danger", numMembers = 3, numGuildMates = 1, activityIDs = { 2 } },     -- a guildie in it, too high
    [13] = { leaderName = "Stranger Danger", numMembers = 2, numGuildMates = 0, activityIDs = { 1 } },     -- no guildies
    [14] = { leaderName = "Bandit Heeler", numMembers = 2, numGuildMates = 0, isDelisted = true, activityIDs = { 1 } },
    [15] = { leaderName = "Ned Jones", numMembers = 2, numGuildMates = 1, hasSelf = true, activityIDs = { 1 } }, -- mine
    [16] = { leaderName = "Chilli Heeler", numMembers = 2, numGuildMates = 0, activityIDs = { 1 } },       -- posted in ours too
    [17] = { leaderName = "Bandit Heeler", numMembers = 8, numGuildMates = 2, activityIDs = { 3 } },       -- a raid, not a dungeon
}
C_LFGList = {
    GetSearchResults = function() local ids = {} for id in pairs(RES) do ids[#ids + 1] = id end return #ids, ids end,
    GetSearchResultInfo = function(id) return RES[id] end,
    GetActivityInfoTable = function(id) return ACT[id] end,
}
FireEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
c = LT.Counts()
check(c.count == 2 and #c.finder == 1 and c.finder[1].leader == "Bluey Heeler" and c.finder[1].solo,
    "the finder's guildie at my level counts; no stranger, delisted, mine or double (" .. c.count .. ")")
check(c.others == 2, "the one too high counts with the others (" .. c.others .. ")")
check(tab.badge.text:GetText() == "2", "the badge says 2")
tab:GetScript("OnClick")(tab)
panel.pickView(1)
seen = {}
for _, cd in ipairs(panel.cards) do if cd:IsShown() then seen[#seen + 1] = cd.line:GetText() end end
check(table.concat(seen, " | "):find("In the group finder", 1, true), "the finder's guildies are on our page too")
check(panel.cards[1].whisper ~= nil, "cards have whisper buttons")
tab:GetScript("OnClick")(tab)
tip = {}
tab:GetScript("OnEnter")(tab)
lines = table.concat(tip, " | ")
check(lines:find("In the group finder", 1, true) and lines:find("Bluey", 1, true) and lines:find("looking for a group", 1, true),
    "tooltip: the finder's guildie (" .. lines .. ")")
RES[11].isDelisted = true
FireEvent("LFG_LIST_SEARCH_RESULT_UPDATED", 11)
FireEvent("LFG_LIST_SEARCH_RESULT_UPDATED", 12)
Tick(1)
check(LT.Counts().count == 1 and tab.badge.text:GetText() == "1", "delisted: gone from the count")
RES[11].isDelisted = nil
FireEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
-- Levelling: the Dire Maul (North) listing comes into range without another search (review, 15 Dec).
FAKE.level = 56
check(LT.Counts().count == 2, "after a level-up the finder's listings are judged at my new level (" .. LT.Counts().count .. ")")
FAKE.level = 25
Tick(601)
check(LT.Counts().count == 1, "old results drop out after 10 minutes")
tab:GetScript("OnUpdate")(tab, 1)
check(tab.badge.text:GetText() == "1", "and the badge follows with the window left open")
C_LFGList = nil

-- Settings switch (step 4): off takes our tab, its badge and our page off their window; on brings it back.
tab:Show()
tab:GetScript("OnClick")(tab)
ns.settings.lfgTab = false
LT.Apply()
check(not tab:IsShown() and not panel:IsShown(), "switched off: our tab and page gone")
check(LT.Make() == false, "and it isn't made again while off")
ns.settings.lfgTab = nil
LT.Apply()
check(tab:IsShown(), "switched on: back")
