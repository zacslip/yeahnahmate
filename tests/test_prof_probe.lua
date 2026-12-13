-- The profession window probe (dev only, 13 Dec): reads a pretend ProfessionsFrame (side tab outside its
-- edge, recipe list rows, selected recipe), jumps to another recipe through the list when OpenRecipe
-- isn't there, and counts public channel lines and puts the test owl on guildies' lines only.
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(5)

local function Rect(t, l, top, w, h)
    t.GetLeft = function() return l end
    t.GetTop = function() return top end
    t.GetRight = function() return l + w end
    t.GetWidth = function() return w end
    t.GetHeight = function() return h end
    t.GetObjectType = function() return "Frame" end
    t.IsShown = function() return true end
    return t
end
local function Node(data) return { GetData = function() return data end } end

FAKE.trade = { line = 197, rank = 100, max = 150, recipes = { [3755] = true, [3757] = true, [2387] = false } }
local selected = 3755
local rows = {
    Rect({ GetElementData = function() return Node({ categoryInfo = { name = "Bags" } }) end }, 0, 0, 200, 20),
    Rect({ GetElementData = function() return Node({ recipeInfo = { recipeID = 3755 } }) end, Label = Rect({}, 0, 0, 1, 1) }, 0, 0, 200, 20),
    Rect({ GetElementData = function() return Node({ recipeInfo = { recipeID = 3757 } }) end }, 0, 0, 200, 20),
}
local list = {
    ScrollBox = { ForEachFrame = function(_, fn) for _, r in ipairs(rows) do fn(r) end end, RegisterCallback = function() end,
        Event = { OnAcquiredFrame = 1, OnDataRangeChanged = 2 } },
    selectionBehavior = { GetFirstSelectedElementData = function() return Node({ recipeInfo = { recipeID = selected } }) end },
    SelectRecipe = function(_, info) selected = info.recipeID end,
}
local sideTab = Rect({ GetDebugName = function() return "ProfessionsFrame.YNMTest" end }, 1000, 480, 40, 40)
ProfessionsFrame = Rect({
    CraftingPage = { RecipeList = list, SchematicForm = { GetRecipeInfo = function() return { recipeID = selected } end },
        GetObjectType = function() return "Frame" end, IsShown = function() return true end },
    GetChildren = function() return sideTab end,
}, 200, 500, 800, 600)

SlashCmdList.YEAHNAHMATE("dev profprobe")
local s = YeahNahMateDB.ideaprobe.profwin
check(s.snap and s.snap.window == "ProfessionsFrame" and s.snap.shown, "the open window is found")
check(s.snap.children[1]:find("outside, right", 1, true), "a tab past its right edge is seen as outside")
check(s.snap.list.recipes == 2 and s.snap.list.categories == 1 and s.snap.list.sample[2].id == 3755, "recipe rows and their recipes are read")
check(s.snap.selected.schematic == 3755 and s.snap.selected.list == 3755, "the selected recipe is read")
check(s.snap.list.events:find("OnAcquiredFrame", 1, true), "the list's callbacks are listed")

-- Jump: no OpenRecipe in the stub, so the list's SelectRecipe does it. A blocked action is noted.
SlashCmdList.YEAHNAHMATE("dev profprobe jump")
Tick(1)
check(selected == 3757 and s.jump.to == 3757 and s.jump.result:find("SelectRecipe worked", 1, true), "jump selects another learned recipe")
FireEvent("ADDON_ACTION_BLOCKED", "YeahNahMate", "CraftRecipe()")
check(s.jump.blocked and #s.jump.blocked == 1, "a blocked action after the jump is noted")

-- Public chat: counts, guildie or not; no names or text kept.
SlashCmdList.YEAHNAHMATE("dev profprobe chat on")
FireEvent("CHAT_MSG_CHANNEL", "wts bags", "Bluey-Heeler", "", "", "", "", 0, 2, "Trade", 0, 1, "Player-6797-00000001")
FireEvent("CHAT_MSG_CHANNEL", "lfg", "Stranger-Someone", "", "", "", "", 0, 1, "General", 0, 2, "Player-6797-99999999")
check(s.chat.lines == 2 and s.chat.guildie == 1 and s.chat.notGuildie == 1 and s.chat.textReadable == 2, "public lines counted, guildie told apart")
local kept = false
for k in pairs(s.chat) do if tostring(k):find("Bluey", 1, true) or tostring(k):find("wts", 1, true) then kept = true end end
check(not kept, "no name or text is kept")

-- The test owl through a chat filter: guildies' text only.
local filter
ChatFrame_AddMessageEventFilter = function(ev, fn) if ev == "CHAT_MSG_CHANNEL" then filter = fn end end
SlashCmdList.YEAHNAHMATE("dev profprobe icon on")
check(filter and s.iconResult == "filter added", "the filter is added")
local stop, text, sender = filter(nil, "CHAT_MSG_CHANNEL", "wts bags", "Bluey-Heeler", "", "", "", "", 0, 2, "Trade", 0, 1, "Player-6797-00000001")
check(stop == false and text:find("crestmini", 1, true) and text:find("wts bags$") and sender == "Bluey-Heeler", "a guildie's line gets the owl, name untouched")
check(filter(nil, "CHAT_MSG_CHANNEL", "lfg", "Stranger-Someone", "", "", "", "", 0, 1, "General", 0, 2, "Player-6797-99999999") == false
    and select(2, filter(nil, "CHAT_MSG_CHANNEL", "lfg", "Stranger-Someone")) == nil, "others' lines pass through untouched")
SlashCmdList.YEAHNAHMATE("dev profprobe icon off")
check(select(2, filter(nil, "CHAT_MSG_CHANNEL", "hi", "Bluey-Heeler")) == nil, "with the owl off, nothing changes")
SlashCmdList.YEAHNAHMATE("dev profprobe chat off")
ProfessionsFrame, ChatFrame_AddMessageEventFilter = nil, nil
