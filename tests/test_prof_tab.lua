-- Our tab on the game's profession window (13 Dec): made when their window loads, placed under the
-- lowest tab in their column (another addon's included), a badge counting requests I can make (green
-- with materials, yellow short), and the panel: requests grouped by profession, the one on show first,
-- the picked one on the right, I'll make it, closing when one of their tabs is pressed.
math.randomseed(13)
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
local function Msg(t) return Ser:Serialize(t) end
ns.settings.sharePosition, ns.settings.shareProfessions = false, true
Tick(15)
local PT = ns.ProfTab

-- I know Tailoring: Linen Bag (3755) and Woolen Bag (3757).
FAKE.trade = { line = 197, rank = 75, max = 150, recipes = { [3755] = true, [3757] = true } }
FireEvent("TRADE_SKILL_SHOW")
Tick(2)
check(PT.Tab() == nil, "no tab before their window exists")

-- Their window: Overview + 3 profession tabs 57 apart, the Recipe Book addon's tab one slot further down.
local function At(f, left, top, h)
    f._left, f._top, f._bottom = left, top, top - (h or 55)
    f.GetBottom = function(self) return self._bottom end
    f.GetWidth = function() return 55 end
    return f
end
local win = CreateFrame("Frame", "ProfessionsFrame", UIParent)
At(win, 100, 700, 594)
win.ProfessionsOverviewTab = At(CreateFrame("Frame", nil, win), 772, 640)
for i = 1, 3 do win["Professions" .. i .. "Tab"] = At(CreateFrame("Frame", nil, win), 772, 640 - i * 57) end
for i = 4, 7 do win["Professions" .. i .. "Tab"] = At(CreateFrame("Frame", nil, win), 772, 640 - i * 57); win["Professions" .. i .. "Tab"]:Hide() end
local book = At(CreateFrame("Frame", nil, win), 772, 640 - 5 * 57)
-- The overview's skill bars sit a strata above the window (seen 13 Dec).
local bars = CreateFrame("Frame", nil, win)
bars:SetFrameStrata("HIGH")
win.GetChildren = function() return win.ProfessionsOverviewTab, win.Professions1Tab, book, bars end
-- Their recipe list: rows for Linen Bag (3755) and Woolen Bag (3757), both inside the list; SelectRecipe notes the pick.
local function Node(data) return { GetData = function() return data end } end
local function ListRow(id, top)
    local r = CreateFrame("Frame", nil, win)
    r._top, r.GetBottom = top, function() return top - 20 end
    r.GetElementData = function() return Node({ recipeInfo = { recipeID = id } }) end
    return r
end
local listRows = { ListRow(3755, 600), ListRow(3757, 580) }
local picked
win.CraftingPage = { RecipeList = {
    ScrollBox = { ForEachFrame = function(_, fn) for _, r in ipairs(listRows) do fn(r) end end,
        IsVisible = function() return true end, GetTop = function() return 610 end, GetBottom = function() return 300 end },
    SelectRecipe = function(_, info) picked = info.recipeID end } }
-- Their Tailoring tab says which profession it is.
win.Professions1Tab.professionID = 197
-- Their round corner: the portrait (masked) and the ring art, which our panel draws again on top.
win.PortraitContainer = { portrait = At(CreateFrame("Frame", nil, win), 95, 705, 60), CircleMask = At(CreateFrame("Frame", nil, win), 95, 705, 60) }
win.PortraitContainer.portrait.GetTexture = function() return 136249 end
win.PortraitContainer.CircleMask.GetAtlas = function() return "CircleMask" end
win.NineSlice = { TopLeftCorner = At(CreateFrame("Frame", nil, win), 92, 708, 75) }
win.NineSlice.TopLeftCorner.GetAtlas = function() return "UI-Frame-PortraitMetal-CornerTopLeft" end
FAKE.trade = { line = 197, rank = 75, max = 150, recipes = { [3755] = true, [3757] = true } }
-- Their tab's textures: background, icon, the gold glow rim, the picked look (hidden on this tab).
do
    local ov = win.ProfessionsOverviewTab
    local function Tex(atlas, shown)
        local t = CreateFrame("Frame", nil, ov)
        t.GetObjectType = function() return "Texture" end
        t.GetAtlas = function() return atlas end
        if not shown then t:Hide() end
        return t
    end
    ov.Background, ov.Icon, ov.TabGlow, ov.SelectedTexture = Tex("tab-bg", true), Tex("icon", true), Tex("tab-glow", true), Tex("tab-picked")
    ov.GetRegions = function() return ov.Background, ov.Icon, ov.TabGlow, ov.SelectedTexture end
end
FireEvent("ADDON_LOADED", "Blizzard_Professions")
local tab = PT.Tab()
check(tab and tab._parent == win, "the tab is made on their window")
local atlases = {}
for _, o in ipairs(CREATED) do if o._parent == tab and o._atlas then atlases[o._atlas] = o end end
check(atlases["tab-bg"] and atlases["tab-glow"] and atlases["tab-glow"]:IsShown() and not atlases["icon"],
    "every texture of their tab is copied (the gold glow too), but not their icon")
check(tab.icon._texture:find("crestglow", 1, true) and tab.selected == atlases["tab-picked"] and not tab.selected:IsShown(),
    "our icon is the glowing crest; the picked look waits for our panel")
local pt = tab._pt
check(pt and pt[2] == win and pt[4] == 672 and pt[5] == -(700 - (640 - 5 * 57 - 55) + 2), "placed under the Recipe Book's tab, not on it")
book:Hide()
PT.Place()
check(tab._pt[5] == -(700 - (640 - 3 * 57 - 55) + 2), "with that one gone, under their lowest shown tab")

-- Requests: Bluey wants 2 Linen Bags (I can make), Bingo a Woolen Bag (I can make), Chilli a typed
-- "Shiny thing" (nobody knows), and one of mine.
local now = GetServerTime()
INJECT("YNM", Msg({ v = 1, t = "RQ", id = 100, rid = 3755, it = "Linen Bag", n = 2, note = "", u = now + 99999, ev = now }), "GUILD", "Bluey Heeler")
INJECT("YNM", Msg({ v = 1, t = "RQ", id = 101, rid = 3757, it = "Woolen Bag", n = 1, note = "ta", u = now + 99999, ev = now }), "GUILD", "Bingo Heeler")
INJECT("YNM", Msg({ v = 1, t = "RQ", id = 102, it = "Shiny thing", n = 1, note = "", u = now + 99999, ev = now }), "GUILD", "Chilli Heeler")
Tick(1)
ns.Requests.Post(3757, "Woolen Bag", 1, "")
Tick(1)
local c = PT.Counts()
check(c.requests == 4 and c.total == 5 and c.can == 3 and c.ready == 0,
    "items, not requests: 5 asked for in 4 requests, I can make 3, materials not known yet")
PT.Badge()
check(tab.badge:IsShown() and tab.badge.text:GetText() == "5", "our tab shows every item asked for (5)")
local tb = PT.TheirBadge(win.Professions1Tab)
check(tb and tb:IsShown() and tb.text:GetText() == "3" and tb._pt[2] == win.Professions1Tab, "their Tailoring tab shows the 3 I can make")
check(not PT.TheirBadge(win.Professions2Tab):IsShown(), "a tab with nothing I can make has no number")
check(PT.MyRecipe({ it = "linen bag", n = 1 }) == 3755, "a typed-in request with my recipe's name counts as mine to make")

-- Materials: a Linen Bag takes 3 Linen Cloth (2589), a Woolen Bag 3 Wool Cloth (2592). I carry 6 linen, 1 wool.
C_TradeSkillUI.GetRecipeSchematic = function(id)
    local mat = id == 3755 and 2589 or id == 3757 and 2592 or nil
    return mat and { reagentSlotSchematics = { { reagents = { { itemID = mat } }, quantityRequired = 3 } } } or nil
end
local oldCount = C_Item.GetItemCount
C_Item.GetItemCount = function(id) return id == 2589 and 6 or id == 2592 and 1 or 0 end
check(PT.HaveMats(ns.Requests.Store()["Bluey Heeler:100"]) == true, "6 linen covers 2 bags")
check(PT.HaveMats(ns.Requests.Store()["Bingo Heeler:101"]) == false, "1 wool is short")
c = PT.Counts()
check(c.can == 3 and c.ready == 2 and c.lines[197].ready, "2 bags ready, 1 short: their tab goes green")
PT.Badge()
-- Beside their recipes: how many are asked for (Linen Bag 2, Woolen Bag 1 - mine doesn't count).
win:Show()
check(PT.RowCounts() == 2 and PT.Label(1).text:GetText():find(" 2$") and PT.Label(1)._pt[2] == listRows[1]
    and PT.Label(2).text:GetText():find(" 1$"), "counts beside their recipe rows")
listRows[2].GetBottom = function() return 250 end
check(PT.RowCounts() == 1 and not PT.Label(2):IsShown(), "a row scrolled half out of the list gets none")
listRows[2].GetBottom = function() return 560 end
-- Their overview page: a Tailoring card (skill bar) and a Cooking card (no bar); a line under each.
local cards = CreateFrame("Frame", nil, win)
local tail, cook = CreateFrame("Frame", nil, cards), CreateFrame("Frame", nil, cards)
tail.skillLine, cook.skillLine = 197, 185
tail.StatusBar = CreateFrame("Frame", nil, tail)
cook.ProfessionName = cook:CreateFontString()
cards.GetChildren = function() return tail, cook end
win.BookPage = { ProfessionsContentFrame = cards }
local o = PT.Counts().open[197]
check(o and o.requests == 3 and o.items == 4, "Tailoring has 3 open requests, 4 items, mine included")
check(PT.CardLines() == 2, "a line on each card")
check(PT.CardLine(1).text:GetText():find("3 open guild requests (4 items)", 1, true) and PT.CardLine(1)._pt[2] == tail.StatusBar,
    "under the Tailoring bar: 3 open guild requests (4 items)")
check(PT.CardLine(1).can:GetText() == "|cff40ff40You can make 3|r" and PT.CardLine(1).can._pt[2] == PT.CardLine(1).text,
    "and on a second line under it, the 3 I can make, green (materials for some)")
check(PT.CardLine(2).text:GetText():find("No open guild requests", 1, true) and PT.CardLine(2)._pt[2] == cook.ProfessionName,
    "the Cooking card has no bar: under its name, none open")
cards:Hide()
check(PT.CardLines() == 0 and not PT.CardLine(1):IsShown(), "overview page not showing: no lines")
cards:Show()

-- The panel: Tailoring (on show) first, then Other.
win:Show()
tab:Click()
local panel = PT.Panel()
check(panel:IsShown() and tab.selected:IsShown(), "clicking the tab opens our panel, the tab looks picked")
check(panel:GetFrameStrata() == "DIALOG", "drawn one strata above the highest of their parts (the bars, HIGH)")
local corner = panel.top.parts.corner
check(corner and corner:IsShown() and corner._pt and corner._pt[4] == 92 - 100 and panel.top.parts.portrait:IsShown(),
    "their round corner is drawn again on top, where theirs is")
local g = PT.Groups()
check(#g == 2 and g[1].line == 197 and #g[1].list == 3 and g[2].line == 0 and #g[2].list == 1, "grouped: Tailoring first, typed one under Other")
check(panel.detail:IsShown() and panel.pick ~= nil, "the first request is picked and shown")
-- Pick Bluey's: I'll make it.
panel.pick = "Bluey Heeler:100"
PT.Refresh()
check(panel.detail.name:GetText():find("Linen Bag", 1, true) and panel.detail.mats:GetText():find("6/6", 1, true), "materials for all of it, with what I carry")
panel.detail.claim:Click()
Tick(1)
check(ns.Requests.Claimers(ns.Requests.Store()["Bluey Heeler:100"])[1] == ns.me, "I'll make it, from their window")
check(PT.RowCounts() == 0, "no counts on their rows while our panel covers them")
-- Add to shopping list: the recipe, with as many as asked for.
panel.detail.shop:Click()
local si = ns.Shop.Find(3755)
check(si and ns.Shop.List()[si].n == 2, "added to the shopping list, 2 of them")
if ns.ShopUI.Close then ns.ShopUI.Close() end
-- Open recipe: our panel closes, their list selects it.
panel.detail.open:Click()
check(picked == 3755 and not panel:IsShown(), "Open recipe selects it in their list")
-- The tick box turns the counts off.
panel.counts:SetChecked(false)
panel.counts:Click()
check(ns.settings.profCounts == false and PT.RowCounts() == 0, "unticked: no counts beside recipes")
panel.counts:SetChecked(true)
panel.counts:Click()
check(PT.RowCounts() == 2, "ticked again: back")
tab:Click()
PT.Refresh()
-- Pressing one of their tabs closes ours; pressing inside ours doesn't.
win.Professions1Tab._over = true
FireEvent("GLOBAL_MOUSE_DOWN", "LeftButton")
check(not panel:IsShown() and not tab.selected:IsShown(), "pressing their tab closes our panel")
win.Professions1Tab._over = nil
tab:Click()
FireEvent("GLOBAL_MOUSE_DOWN", "LeftButton")
check(panel:IsShown(), "a press elsewhere leaves it open")
-- Their window closes: ours goes with it, and opens closed next time.
tab:Hide()
check(not panel:IsShown(), "closing their window closes our panel")
-- Settings switch: off takes everything of ours off their window, on brings it back.
win:Show(); tab:Show(); tab:Click()
ns.settings.profWindow = false
PT.Apply()
check(not tab:IsShown() and not panel:IsShown() and not tab:IsVisible(), "switched off: our tab and panel gone")
check(not PT.TheirBadge(win.Professions1Tab):IsVisible() and not PT.Label(1):IsVisible() and not PT.CardLine(1):IsVisible(),
    "and the numbers on their tabs, beside recipes and on the overview page")
FireEvent("TRADE_SKILL_SHOW")
check(not tab:IsShown(), "opening a profession again doesn't bring it back")
ns.settings.profWindow = nil
PT.Apply()
check(tab:IsShown() and PT.TheirBadge(win.Professions1Tab):IsVisible(), "switched on: back")
tab:Hide()
-- Sim: fake guildies ask for things I can make (one with materials, one short); nothing leaves this screen.
SlashCmdList.YEAHNAHMATE("dev sim on")
Tick(20)
local sent = #SENT
SlashCmdList.YEAHNAHMATE("dev simcanmake")
Tick(1)
local kez, baz
for _, r in pairs(ns.Requests.Store()) do
    if r.owner == "Kezza Galah" and r.rid == 3755 then kez = r end
    if r.owner == "Bazza Stubbs" and r.rid == 3757 then baz = r end
end
check(kez and baz and ns.Requests.ICanMake(kez) and PT.HaveMats(kez) == true and PT.HaveMats(baz) == false,
    "fakes ask for a Linen Bag (materials in my bags) and a Woolen Bag (short)")
ns.Requests.Claim(kez.key, true)
Tick(1)
local leaked = false
for i = sent + 1, #SENT do if SENT[i].text:find("Kezza", 1, true) or SENT[i].text:find("Bazza", 1, true) then leaked = true end end
check(not leaked, "saying I'll make a fake's request sends nothing")
SlashCmdList.YEAHNAHMATE("dev sim off")
C_Item.GetItemCount, C_TradeSkillUI.GetRecipeSchematic = oldCount, nil
ProfessionsFrame = nil
check(#ERRORS == 0, "no errors (" .. tostring(ERRORS[1]) .. ")")
