-- The Looking For Group window probe (dev only, 15 Dec): reads a pretend LFGParentFrame (side tabs outside its
-- edge, dungeon rows with checkboxes, browse cards with role circles), counts guildies in the results without
-- keeping any name, notes blocked actions, and puts test marks on every row.
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(5)

local function Rect(t, l, top, w, h)
    t.GetLeft = function() return l end
    t.GetTop = function() return top end
    t.GetBottom = function() return top - h end
    t.GetRight = function() return l + w end
    t.GetWidth = function() return w end
    t.GetHeight = function() return h end
    t.GetObjectType = t.GetObjectType or function() return "Frame" end
    t.IsShown = function() return true end
    t.IsVisible = function() return true end
    t.IsProtected = function() return false end
    t.GetFrameLevel = function() return 5 end
    return t
end
local function Node(data) return { GetData = function() return data end } end
local function Box(rows)
    return Rect({ ForEachFrame = function(_, fn) for _, r in ipairs(rows) do fn(r) end end }, 0, 500, 300, 400)
end

-- Listing: a header and two dungeons (one of ours, one not).
local check1 = Rect({}, 40, 450, 20, 20)
local listingRows = {
    Rect({ GetElementData = function() return Node({ buttonType = 1, activityGroupID = 2 }) end }, 10, 470, 280, 20),
    Rect({ GetElementData = function() return Node({ buttonType = 2, activityID = 798, name = "Ragefire Chasm" }) end, CheckButton = check1 }, 10, 450, 280, 20),
    Rect({ GetElementData = function() return Node({ buttonType = 2, activityID = 9999, name = "Nowhere Hold" }) end, CheckButton = Rect({}, 40, 430, 20, 20) }, 10, 430, 280, 20),
}
LFGListingFrame = Rect({ ActivityView = Rect({ ScrollBox = Box(listingRows) }, 0, 500, 300, 400) }, 0, 600, 400, 600)

-- Browse: a group led by a guildie with a stranger in it, and a stranger alone.
local function Icon(atlas) return Rect({ GetAtlas = function() return atlas end }, 250, 400, 24, 24) end
local groupRow = Rect({ GetElementData = function() return Node({ resultID = 11 }) end,
    DataDisplay = Rect({ Enumerate = Rect({ Icons = { Icon("groupfinder-icon-emptyslot"), Icon("groupfinder-icon-role-large-dps"), Icon("groupfinder-icon-role-large-tank") } }, 200, 410, 120, 30),
        Solo = Rect({}, 0, 0, 1, 1) }, 200, 410, 120, 30),
    Name = Rect({ GetTextColor = function() return 1, 0.82, 0 end }, 20, 410, 100, 14) }, 10, 420, 312, 52)
local soloRow = Rect({ GetElementData = function() return Node({ resultID = 12 }) end, DataDisplay = Rect({}, 200, 360, 120, 30) }, 10, 360, 312, 52)
local browseRows = { Rect({ GetElementData = function() return Node({ dividerType = 1 }) end }, 10, 470, 312, 25), groupRow, soloRow }
LFGBrowseFrame = Rect({ ScrollBox = Box(browseRows) }, 0, 600, 400, 600)

C_LFGList = {
    GetFilteredSearchResults = function() return 2, { 11, 12 } end,
    GetSearchResultInfo = function(id)
        if id == 11 then return { numMembers = 2, leaderName = "Bluey-Heeler", isDelisted = false, activityIDs = { 798 } } end
        return { numMembers = 1, leaderName = "Stranger-Someone", isDelisted = true, activityIDs = { 798 } }
    end,
    GetSearchResultPlayerInfo = function(id, i)
        if id == 11 then return ({ { name = "Bluey-Heeler", assignedRole = "TANK", isLeader = true }, { name = "Stranger-Someone", assignedRole = "DAMAGER" } })[i] end
        return { name = "Stranger-Someone", assignedRole = "DAMAGER", isLeader = true }
    end,
    GetSearchResultMemberCounts = function() return { TANK = 1, HEALER = 0, DAMAGER = 1, NOROLE = 0 } end,
    GetActivityInfoTable = function(id) return { fullName = id == 798 and "Ragefire Chasm" or "Nowhere Hold", maxNumPlayers = 5 } end,
}
local tab = Rect({ GetDebugName = function() return "LFGParentFrame.BrowsingTab" end }, 1000, 480, 40, 40)
LFGParentFrame = Rect({ selectedTab = 2, ListingTab = tab, BrowsingTab = tab, GetChildren = function() return tab end }, 200, 600, 400, 600)

SlashCmdList.YEAHNAHMATE("dev lfgprobe")
local s = YeahNahMateDB.ideaprobe.lfgwin
check(s.snap and s.snap.window == "LFGParentFrame" and s.snap.shown and s.snap.selectedTab == 2, "the open window and its page are found")
check(s.snap.children[1]:find("outside, right", 1, true) and s.snap.tabs.BrowsingTab:find("outside, right", 1, true), "side tabs past its right edge are seen")
check(s.snap.tabs.WhoListingTab == "missing", "a missing tab says so")
check(s.snap.listing.dungeonRows == 2 and s.snap.listing.headers == 1 and s.snap.listing.matchedOurs == 1, "dungeon rows read, ours matched")
check(s.snap.listing.unmatched[1] == "Nowhere Hold" and s.snap.listing.sample[1].roomLeftOfCheck == 30, "unmatched names and the room left of the checkbox")
local r = s.snap.browse.results
check(r.total == 2 and r.groups == 1 and r.players == 1 and r.delisted == 1, "results: groups, players, delisted")
check(r.leaderReadable == 2 and r.memberReadable == 3 and r.roleReadable == 3, "names and roles readable")
check(r.leaderGuildie == 1 and r.memberGuildie == 1 and r.groupsWithGuildie == 1, "guildies counted")
check(s.snap.browse.rows.cards == 2 and s.snap.browse.rows.dividers == 1 and #s.snap.browse.rows.sample[1].icons == 3, "cards, dividers, role circles")
local kept = false
local function Scan(t, depth)
    if depth > 8 then return end
    for k, v in pairs(t) do
        if tostring(k):find("Bluey", 1, true) or (type(v) == "string" and (v:find("Bluey", 1, true) or v:find("Stranger", 1, true))) then kept = true end
        if type(v) == "table" then Scan(v, depth + 1) end
    end
end
Scan(s, 0)
check(not kept, "no player name is kept")

-- Watch: a blocked action is noted, events counted.
SlashCmdList.YEAHNAHMATE("dev lfgprobe watch")
FireEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
FireEvent("ADDON_ACTION_BLOCKED", "YeahNahMate", "C_LFGList.ApplyToGroup()")
check(s.watch.events.LFG_LIST_SEARCH_RESULTS_RECEIVED == 1 and #s.watch.blocked == 1, "events counted, a blocked action noted")
check(ns.LFGProbe.WatchSummary():find("1 blocked", 1, true), "the summary says so")

-- Test marks: crest left of each dungeon checkbox, a ring on each filled role circle, the crest on each card.
SlashCmdList.YEAHNAHMATE("dev lfgprobe marks on")
check(s.marks, "marks on")
check(ns.LFGProbe.MarkCount() == 2 + 2 + 2, "2 dungeon crests, 2 rings (not the empty slot), 2 card crests")
SlashCmdList.YEAHNAHMATE("dev lfgprobe marks off")
check(not s.marks and ns.LFGProbe.MarkCount() == 0, "marks off: none shown")

LFGParentFrame, LFGListingFrame, LFGBrowseFrame, C_LFGList = nil, nil, nil, nil
