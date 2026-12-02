-- The Shopping list window (UI/Shopping.lua): opened by a recipe's Shopping button, the Shopping
-- list button on Professions > Recipes, or /ynm shop; x at the top left; each recipe in its own
-- section with Clear (asks first) and Make < n >; materials with have / need and where they are;
-- the Total; Clear all (asks first); the bottom line and Auctionator list; scrolling; inside the window.
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true

Enum.BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5, Keyring = -1 }
for i = 1, 9 do Enum.BagIndex["CharacterBankTab_" .. i] = 5 + i; Enum.BagIndex["AccountBankTab_" .. i] = 14 + i end
local BAGS = { [2589] = 4, [2320] = 1 }
local BANK = {}
local bankShowing = false
C_Container = {
    GetContainerNumSlots = function(bag)
        if bag == 0 then return 16 end
        if bag == 6 and bankShowing then return 48 end
        return 0
    end,
    GetContainerItemInfo = function(bag, slot)
        local src = bag == 0 and BAGS or (bag == 6 and bankShowing and BANK) or {}
        local ids = {}
        for id in pairs(src) do ids[#ids + 1] = id end
        table.sort(ids)
        local id = ids[slot]
        return id and { itemID = id, stackCount = src[id] } or nil
    end,
}
C_Item.GetItemCount = function(id) return BAGS[id] or 0 end
local NAMES = { [2589] = "Linen Cloth", [2320] = "Coarse Thread" }
C_Item.GetItemNameByID = function(id) return NAMES[id] end
local SCHEM = { [3755] = { { 2589, 3 }, { 2320, 3 } }, [2963] = { { 2589, 2 } } }
C_TradeSkillUI.GetRecipeSchematic = function(id)
    local slots = {}
    for _, m in ipairs(SCHEM[id] or { { 2589, 1 } }) do slots[#slots + 1] = { quantityRequired = m[2], required = true, reagents = { { itemID = m[1] } } } end
    return { reagentSlotSchematics = slots }
end
FAKE.spells = FAKE.spells or {}
FAKE.spells[3755], FAKE.spells[2963] = "Linen Bag", "Bolt of Linen Cloth"

FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(5)
local L, SU, S = ns.L, ns.ShopUI, ns.Shop

-- Tooltip capture.
local lines = {}
GameTooltip.AddLine = function(self, t) lines[#lines + 1] = t end
GameTooltip.SetOwner = function() lines = {} end
local function Hover(f) if f._scripts.OnEnter then f._scripts.OnEnter(f) end end

-- /ynm shop opens it empty.
SlashCmdList.YEAHNAHMATE("shop")
local win = SU.Win()
check(win and win:IsShown() and SU.IsShown(), "/ynm shop opens the window")
check(win:GetFrameStrata() == "FULLSCREEN", "over the main window, like the roll pop-out")
check(win.close._pt[1] == "TOPLEFT" and win.close._pt[2] < 20 and win.close:GetText() == "x", "the close x is at the top left")
check(win.title:GetText():find(L.SHOP_TITLE, 1, true), "titled")
check(not win.clearAll:IsEnabled(), "Clear all is off with nothing listed")
check(win.rows[1]:IsShown() and win.rows[1].line.kind == "note" and win.rows[1].note:GetText():find(L.SHOP_EMPTY, 1, true), "empty: says how to add")
check(not win.auction:IsShown(), "no Auctionator button when the list is empty")
SlashCmdList.YEAHNAHMATE("shop")
check(not win:IsShown(), "/ynm shop again closes it")

-- A recipe's Shopping button adds it and opens the list.
SU.Open(3755)
local rows = win.rows
check(win:IsShown() and S.Count() == 1, "Shopping on a recipe adds it and opens the list")
check(rows[1].line.kind == "recipe" and rows[1].title:GetText():find("Linen Bag", 1, true) and rows[1].clear:IsShown(),
    "its section: the name and Clear")
check(rows[2].line.kind == "amount" and rows[2].amount:GetText() == "1" and not rows[2].less:IsEnabled(), "Make 1, < off at 1")
check(rows[3].line.kind == "mat" and rows[3].name:GetText():find("Linen Cloth", 1, true), "its first material")
check(rows[3].have:GetText():find("4 / 3", 1, true) and rows[3].have:GetText():find(ns.GREEN, 1, true), "4 cloth of 3: green")
check(rows[4].have:GetText():find("1 / 3", 1, true) and rows[4].have:GetText():find("ff6060", 1, true), "1 thread of 3: red")
check(rows[3].where:GetText():find(string.format(L.SHOP_BAGS, 4), 1, true) and rows[3].where:GetText():find(L.SHOP_BANK_NEVER, 1, true),
    "where: bags 4, bank not seen yet")
check(rows[2].can:GetText():find(string.format(L.SHOP_CAN_MAKE, 0), 1, true), "can make 0 now (1 thread)")
check(rows[5].line.kind == "total", "then the Total")
check(win.status:GetText():find(string.format(L.SHOP_TO_GET, 2), 1, true), "still to get: 2 items (2 thread)")
Hover(rows[3])
local tip = table.concat(lines, "\n")
check(tip:find(string.format(L.SHOP_WHERE_BAGS, 4), 1, true) and tip:find(L.SHOP_WHERE_BANK_NEVER, 1, true)
    and tip:find(L.SHOP_WHERE_PRIVATE, 1, true), "a material's tooltip: where it is, and that it stays private")

-- < > and typing.
rows[2].more:Click()
check(S.List()[1].n == 2 and rows[2].amount:GetText() == "2" and rows[3].have:GetText():find("4 / 6", 1, true), "> makes it 2: needs go up")
IsShiftKeyDown = function() return true end
rows[2].more:Click()
check(S.List()[1].n == 12, "Shift > adds 10")
rows[2].less:Click()
check(S.List()[1].n == 2, "Shift < takes 10")
IsShiftKeyDown = nil
rows[2].amount:SetFocus()
rows[2].amount:SetText("250")
rows[2].amount._scripts.OnEnterPressed(rows[2].amount)
rows[2].amount._scripts.OnEditFocusLost(rows[2].amount)
check(S.List()[1].n == 250 and not rows[2].more:IsEnabled() == false, "typing 250 and Enter: 250")
rows[2].amount:SetText("0")
rows[2].amount._scripts.OnEditFocusLost(rows[2].amount)
check(S.List()[1].n == 1 and rows[2].amount:GetText() == "1", "0 becomes 1")
rows[2].amount:SetText("999")
rows[2].amount._scripts.OnEditFocusLost(rows[2].amount)
check(S.List()[1].n == 999 and not rows[2].more:IsEnabled(), "999: > is off")
S.SetCount(1, 1)

-- The bank: opening it fills the where-line.
BANK[2589], BANK[2320] = 10, 20
bankShowing = true
FireEvent("BANKFRAME_OPENED"); Tick(1)
bankShowing = false
FireEvent("BANKFRAME_CLOSED")
Tick(1)
check(rows[3].where:GetText():find(string.format(L.SHOP_BANK, 10), 1, true) and rows[3].have:GetText():find("14 / 3", 1, true),
    "after the bank: Bank 10, have 14")
check(win.status:GetText():find(L.SHOP_GOT_ALL, 1, true), "nothing missing now: you have everything")
-- Seen long ago: says how long.
ns.db.chars[ns.me].inv.bankAt = time() - 4 * 86400
SU.Refresh()
check(rows[3].where:GetText():find(string.format(L.SHOP_BANK_OLD, 10, "4d"), 1, true), "an old bank says how old")
-- An alt.
ns.db.chars["Grunk Smith"] = { inv = { realm = GetRealmName(), faction = "Horde", bags = { [2589] = 6 }, bank = {} } }
SU.Refresh()
check(rows[3].where:GetText():find(string.format(L.SHOP_ALT, "Grunk", 6), 1, true), "an alt: by first name in the line")
Hover(rows[3])
check(table.concat(lines, "\n"):find(string.format(L.SHOP_WHERE_ALT, "Grunk Smith", 6, 0), 1, true), "and full name in the tooltip")

-- Shopping on a recipe already listed: no double, it lights up.
SU.Open(3755)
check(S.Count() == 1 and win.flashRid == 3755, "already listed: not added again, lit up")
-- A second recipe sharing Linen Cloth: the total adds them.
SU.Open(2963)
check(S.Count() == 2 and win.title:GetText():find(string.format(L.SHOP_N, 2), 1, true), "two recipes, the title says so")
local totalRow
for k, line in ipairs(win.lines) do if line.kind == "total" then totalRow = k end end
check(win.lines[totalRow + 1].kind == "mat" and win.lines[totalRow + 1].id == 2589 and win.lines[totalRow + 1].need == 3 + 2, "Total: 5 cloth (3 + 2)")

-- Clear on a recipe asks first.
win.offset = 0; SU.Refresh()
rows[1].clear:Click()
check(win.sure:IsShown() and win.sure.text:GetText() == string.format(L.SHOP_SURE_ONE, "Linen Bag", 1), "Clear asks first, naming it")
win.sure.no:Click()
check(not win.sure:IsShown() and S.Count() == 2, "No: kept")
rows[1].clear:Click()
win.sure.yes:Click()
check(S.Count() == 1 and S.List()[1].rid == 2963, "Yes: that recipe is gone")

-- Clear all asks first too.
SU.Open(3755)
win.clearAll:Click()
check(win.sure:IsShown() and win.sure.text:GetText() == string.format(L.SHOP_SURE_ALL, 2), "Clear all asks first")
win.sure.no:Click()
check(S.Count() == 2, "No: all kept")
win.clearAll:Click()
win.sure.yes:Click()
check(S.Count() == 0 and win.rows[1].line.kind == "note", "Yes: all gone, the empty note shows")
-- Closing hides the question.
win.clearAll:SetEnabled(true)
SU.Open(3755)
win.clearAll:Click()
SU.Close()
check(not win.sure:IsShown(), "closing the window drops an open question")

-- Auctionator: only when it's loaded.
check(not win.auction:IsShown(), "no Auctionator: no button")
Auctionator = { API = { v1 = { ConvertToSearchString = function() return "x" end, CreateShoppingList = function() end } } }
SU.Open()
check(win.auction:IsShown(), "Auctionator loaded: the button shows")
Auctionator = nil

-- Many recipes: the mouse wheel scrolls.
for k = 1, 8 do S.Add(5000 + k) end
SU.Refresh()
check(#win.lines > #win.rows and win.thumb:IsShown(), "more than fits: the scroll bar shows")
win._scripts.OnMouseWheel(win, -1)
check(win.offset == 1, "the wheel scrolls down")
win._scripts.OnMouseWheel(win, 5)
check(win.offset == 0, "and back up, not past the top")

-- Everything sits inside the window (320 wide).
local bad = {}
for _, o in ipairs(CREATED) do
    local parent, x = o._parent, (o._pt and o._pt[1] == "TOPLEFT" and type(o._pt[2]) == "number") and o._pt[2] or nil
    local depth = 0
    while x and parent and parent ~= win and depth < 4 do
        x = x + ((parent._pt and parent._pt[1] == "TOPLEFT" and type(parent._pt[2]) == "number") and parent._pt[2] or 0)
        parent, depth = parent._parent, depth + 1
    end
    if x and parent == win and o._w and x + o._w > 320 then bad[#bad + 1] = tostring(o._text or o._kind) .. " at " .. x .. "+" .. o._w end
end
check(#bad == 0, "nothing past the window's right edge " .. table.concat(bad, "; "))

-- The Professions tab's Shopping list button: says how many, opens and closes it with the same list.
SU.Close()
ns.UI.Open("professions")
Tick(1)
local p
for _, o in ipairs(CREATED) do if o.histView and o.shopBtn then p = o end end
check(p and p.shopBtn:GetText() == string.format(L.SHOP_OPEN_BTN_N, S.Count()), "the Professions tab's button: Shopping list (" .. S.Count() .. ")")
local before = S.Count()
p.shopBtn:Click()
check(SU.IsShown() and S.Count() == before, "it opens the window with the same list")
p.shopBtn:Click()
check(not SU.IsShown() and S.Count() == before, "and closes it; the list is kept")
check(#YeahNahMateDB.shop == before, "kept in saved data (there after /reload)")

-- While it's closed, bag changes do nothing to it.
FireEvent("BAG_UPDATE_DELAYED"); Tick(3)
check(not SU.IsShown(), "closed: stays closed")
