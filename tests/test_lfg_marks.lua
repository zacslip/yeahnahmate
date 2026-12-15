-- Guild marks in the game's Looking For Group lists (15 Dec, step 3): the crest left of a dungeon's tick box
-- when a guild group is open for it (hover: who and what they want); on the browse page the crest on a card
-- with a guildie in it, gold rings on guildies' role circles we know, the crest on a guildie listed alone;
-- never on my own listing or a delisted one; none with the switch off or while our page covers theirs.
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
FAKE.level = 25
local LM = ns.LFGMarks

local function Rect(t, l, top, w, h)
    t.GetLeft = function() return l end
    t.GetTop = function() return top end
    t.GetBottom = function() return top - h end
    t.GetWidth = function() return w end
    t.GetHeight = function() return h end
    t.IsShown = t.IsShown or function() return true end
    t.IsVisible = function() return true end
    t.GetFrameLevel = function() return 5 end
    return t
end
local function Node(data) return { GetData = function() return data end } end
local function Box(rows) return Rect({ ForEachFrame = function(_, fn) for _, r in ipairs(rows) do fn(r) end end }, 0, 500, 300, 400) end

-- Their window (a real frame: our holder is its child).
local win = CreateFrame("Frame", "LFGParentFrame", UIParent)
win.IsVisible = function() return true end

-- Listing: Ragefire Chasm and Shadowfang Keep; a guildie's group is open for Shadowfang Keep.
local listingRows = {
    Rect({ GetElementData = function() return Node({ buttonType = 2, activityID = 798, name = "Ragefire Chasm" }) end,
        CheckButton = Rect({}, 40, 450, 20, 20) }, 10, 450, 280, 20),
    Rect({ GetElementData = function() return Node({ buttonType = 2, activityID = 799, name = "Shadowfang Keep" }) end,
        CheckButton = Rect({}, 40, 430, 20, 20) }, 10, 430, 280, 20),
}
LFGListingFrame = Rect({ ActivityView = Rect({ ScrollBox = Box(listingRows) }, 0, 500, 300, 400) }, 0, 600, 400, 600)

-- Browse: role circles run tanks, healers, damage, then empty places, left to right (Icons[1] rightmost).
local function Icon(atlas) return Rect({ GetAtlas = function() return atlas end }, 250, 400, 24, 24) end
local function Card(id, icons)
    return Rect({ GetElementData = function() return Node({ resultID = id }) end,
        DataDisplay = Rect({ Enumerate = icons and Rect({ Icons = icons }, 200, 410, 120, 30) }, 200, 410, 120, 30) }, 10, 420, 312, 52)
end
local tankIcon = Icon("groupfinder-icon-role-large-tank")
local browseRows = {
    Card(11, { Icon("groupfinder-icon-emptyslot"), Icon("groupfinder-icon-role-large-dps"), tankIcon }),  -- Bluey (tank) + a stranger
    Card(12),                                                                                         -- a stranger alone
    Card(13),                                                                                         -- Bandit alone
    Card(14, { Icon("groupfinder-icon-role-large-dps"), Icon("groupfinder-icon-role-large-heal") }),  -- a stranger's, a guildie unnamed
    Card(15, { Icon("groupfinder-icon-role-large-dps") }),                                            -- mine
    Card(16, { Icon("groupfinder-icon-role-large-dps") }),                                            -- delisted
}
LFGBrowseFrame = Rect({ ScrollBox = Box(browseRows) }, 0, 600, 400, 600)
local RES = {
    [11] = { numMembers = 2, leaderName = "Bluey Heeler", numGuildMates = 0 },
    [12] = { numMembers = 1, leaderName = "Stranger Danger", numGuildMates = 0 },
    [13] = { numMembers = 1, leaderName = "Bandit Heeler", numGuildMates = 0 },
    [14] = { numMembers = 2, leaderName = "Stranger Danger", numGuildMates = 1 },
    [15] = { numMembers = 2, leaderName = "Ned Jones", numGuildMates = 1, hasSelf = true },
    [16] = { numMembers = 2, leaderName = "Bluey Heeler", numGuildMates = 0, isDelisted = true },
}
local PLAYERS = {
    [11] = { { name = "Bluey Heeler", assignedRole = "TANK", isLeader = true }, { name = "Stranger Danger", assignedRole = "DAMAGER" } },
    [14] = { { name = "Stranger Danger", assignedRole = "HEALER", isLeader = true }, {} },   -- the guildie's name not given
}
C_LFGList = {
    GetSearchResultInfo = function(id) return RES[id] end,
    GetSearchResultPlayerInfo = function(id, i) return PLAYERS[id] and PLAYERS[id][i] end,
    GetSearchResultLeaderInfo = function(id) return { name = RES[id].leaderName, assignedRole = "DAMAGER" } end,
    GetActivityInfoTable = function(id) return { fullName = id == 798 and "Ragefire Chasm" or "Shadowfang Keep" } end,
}

FireEvent("ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
local now = GetServerTime()
INJECT("YNM", Ser:Serialize({ v = 1, t = "GRP", id = 77, d = "sfk", me = "t", nt = 1, nh = 1, nd = 3, ht = 1, hh = 0, hd = 0,
    wt = 0, wh = 1, wd = 2, ps = 2, note = "", u = now + 3600 }), "GUILD", "Chilli Heeler")
Tick(1)

-- The results one by one.
check(LM.Result(11) and LM.Result(11).roles.TANK == 1 and not LM.Result(11).roles.DAMAGER, "Bluey's group: a guildie tank, the stranger not counted")
check(LM.Result(12) == nil, "a stranger alone: no mark")
check(LM.Result(13) and LM.Result(13).solo, "Bandit alone: marked")
check(LM.Result(14) and next(LM.Result(14).roles) == nil, "a guildie the game counts but doesn't name: crest, no ring")
check(LM.Result(15) == nil, "my own listing: never marked")
check(LM.Result(16) == nil, "delisted: no mark")

local n = LM.Draw()
check(n == 1 + 2 + 1 + 1, "1 dungeon crest, Bluey's crest + ring, Bandit's crest, the unnamed guildie's crest (" .. n .. ")")
check(#LM.GroupsFor("sfk") == 1 and #LM.GroupsFor("rfc") == 0, "only Shadowfang Keep has a guild group")

-- Hovering the dungeon crest: who leads it and who they still want.
local tip = {}
GameTooltip.SetText = function(_, t) tip[#tip + 1] = t end
GameTooltip.AddLine = function(_, t) tip[#tip + 1] = t end
GameTooltip.AddDoubleLine = function(_, a, b) tip[#tip + 1] = a .. " = " .. b end
local mark
for _, m in ipairs(LM.Pool()) do if m:IsShown() and m.key == "sfk" then mark = m end end
check(mark ~= nil, "the dungeon crest is found")
if mark then
    mark:GetScript("OnEnter")(mark)
    local lines = table.concat(tip, " | ")
    check(lines:find("Shadowfang Keep", 1, true) and lines:find("Chilli = 1 healer, 2 dps", 1, true), "hover: the group and who they want (" .. lines .. ")")
    check(lines:find("crest tab", 1, true), "hover points to our tab")
    ns.settings.lfgTab = false
    tip = {}
    mark:GetScript("OnEnter")(mark)
    check(not table.concat(tip, " | "):find("crest tab", 1, true), "with our tab switched off, it doesn't point to it")
    ns.settings.lfgTab = nil
end

-- Off with the switch; off while our page covers theirs.
ns.settings.lfgMarks = false
check(LM.Draw() == 0, "switch off: no marks")
ns.settings.lfgMarks = nil
local LT = ns.LFGTab
if LT.Panel() then
    LT.Toggle()
    check(LM.Draw() == 0, "our page open: no marks under it")
    LT.Toggle()
end
check(LM.Draw() == 5, "back again")

LFGParentFrame, LFGListingFrame, LFGBrowseFrame, C_LFGList = nil, nil, nil, nil
