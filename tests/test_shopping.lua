-- Shopping list rules (Shopping.lua): the list (add once, amounts 1-999, remove, clear, kept in saved
-- data), materials scaled and added up, what I own and where (bags live, the bank read only while
-- it's open, the warband bank, my other characters on the same realm and faction), Can make, and the
-- Auctionator list. Nothing is ever sent.
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true

-- Forever's containers (from /ynm dev bankprobe, 2 Dec 2026): bags 0-5 (5 the reagent bag), the bank
-- as tabs 6-14, the warband bank 15-23, and -1 the keyring.
Enum.BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5, Keyring = -1,
    Characterbanktab = -2, Accountbanktab = -3 }
for i = 1, 9 do Enum.BagIndex["CharacterBankTab_" .. i] = 5 + i; Enum.BagIndex["AccountBankTab_" .. i] = 14 + i end
local CONT = {}                 -- bag -> { slots = n, { id, n }, ... }
local bankShowing = false       -- with the bank closed its tabs read as empty, as in the game
local function IsBank(bag) return bag >= 6 end
C_Container = {
    GetContainerNumSlots = function(bag)
        local c = CONT[bag]
        if not c or (IsBank(bag) and not bankShowing) then return 0 end
        return c.slots
    end,
    GetContainerItemInfo = function(bag, slot)
        local c = CONT[bag]
        if not c or (IsBank(bag) and not bankShowing) then return nil end
        local it = c[slot]
        return it and { itemID = it[1], stackCount = it[2] } or nil
    end,
}
local function BagCount(id)
    local n = 0
    for bag = 0, 5 do for _, it in ipairs(CONT[bag] or {}) do if it[1] == id then n = n + it[2] end end end
    return n
end
C_Item.GetItemCount = function(id) return BagCount(id) end
local NAMES = { [2589] = "Linen Cloth", [2320] = "Coarse Thread", [2996] = "Bolt of Linen Cloth" }
C_Item.GetItemNameByID = function(id) return NAMES[id] end
-- Linen Bag (3755): 3 Linen Cloth + 3 Coarse Thread. Bolt of Linen Cloth (2963): 2 Linen Cloth.
local SCHEM = {
    [3755] = { { 2589, 3 }, { 2320, 3 } },
    [2963] = { { 2589, 2 } },
}
C_TradeSkillUI.GetRecipeSchematic = function(id)
    local s = SCHEM[id]
    local slots = {}
    for _, m in ipairs(s or {}) do slots[#slots + 1] = { quantityRequired = m[2], required = true, reagents = { { itemID = m[1] } } } end
    return { reagentSlotSchematics = slots }
end

FireEvent("PLAYER_LOGIN")
Tick(5)
local S = ns.Shop

-- The list
check(S.Count() == 0 and #S.List() == 0, "starts empty")
local i, added = S.Add(3755)
check(i == 1 and added and S.List()[1].n == 1, "Add: 1 of the recipe")
i, added = S.Add(3755)
check(i == 1 and not added and S.Count() == 1, "adding it again doesn't double it up")
S.Step(1, 1); S.Step(1, 10)
check(S.List()[1].n == 12, "Step: +1, +10")
S.Step(1, -50)
check(S.List()[1].n == 1, "can't go under 1")
S.SetCount(1, "250")
check(S.List()[1].n == 250, "a typed number")
S.SetCount(1, 5000)
check(S.List()[1].n == S.MAX, "can't go over " .. S.MAX)
S.SetCount(1, "abc")
check(S.List()[1].n == 1, "not a number: 1")
S.SetCount(1, 2)
S.Add(2963)
check(S.Count() == 2 and YeahNahMateDB.shop[2].rid == 2963, "a second recipe; the list is in the saved data")

-- Materials, scaled, and the total adds the shared Linen Cloth.
local mats = S.Mats(3755, 2)
check(mats and mats[1].id == 2589 and mats[1].need == 6 and mats[2].need == 6, "2 Linen Bags: 6 cloth, 6 thread")
local total = S.Total()
check(#total == 2 and total[1].id == 2589 and total[1].need == 6 + 2 and total[2].need == 6, "total: 8 cloth (6 + 2), 6 thread")
check(select(2, S.Mats(9999, 1)) == "loading", "no materials yet: loading")
Tick(1); S.Mats(9999, 1); Tick(1); S.Mats(9999, 1); Tick(1)
check(select(2, S.Mats(9999, 1)) == "none", "the game had none after a few tries: none")

-- What I own: bags live.
CONT[0] = { slots = 16, { 2589, 4 }, { 2320, 1 } }
CONT[5] = { slots = 8, { 2589, 1 } }               -- the reagent bag counts as bags
local w = S.Where(2589)
check(w.have == 5 and w.parts[1].kind == "bags" and w.parts[1].n == 5, "bags: 5 cloth (backpack + reagent bag)")
check(w.parts[2].kind == "bank" and w.parts[2].at == nil, "the bank isn't seen yet")
check(S.CanMake(3755) == 0 and S.CanMake(2963) == 2, "can make now: no bags (1 thread), 2 bolts")

-- The bank: read only while open.
CONT[6] = { slots = 48, { 2589, 10 }, { 2320, 20 } }
CONT[7] = { slots = 10, { 2589, 2 } }
CONT[-1] = { slots = 32, { 2589, 99 } }            -- keyring: never counted
FireEvent("BANKFRAME_OPENED")                       -- the window opens before its tabs fill in
check(S.Where(2589).parts[2].at == nil, "opened but the tabs read empty: nothing saved yet")
bankShowing = true
Tick(1)
w = S.Where(2589)
check(w.parts[2].kind == "bank" and w.parts[2].n == 12 and w.parts[2].at, "bank: 12 cloth over two tabs, with when it was seen")
check(w.have == 17, "have: 5 bags + 12 bank (keyring left out)")
CONT[6][1] = { 2589, 30 }
FireEvent("PLAYERBANKSLOTS_CHANGED")
check(S.Where(2589).parts[2].n == 32, "a bank change while open is read")
bankShowing = false
FireEvent("BANKFRAME_CLOSED")
CONT[6][1] = { 2589, 1 }
FireEvent("BAG_UPDATE_DELAYED"); Tick(3)
check(S.Where(2589).parts[2].n == 32, "closed: the saved bank stays (an empty read changes nothing)")

-- The warband bank (account-wide).
CONT[15] = { slots = 20, { 2320, 7 } }
bankShowing = true
FireEvent("BANKFRAME_OPENED"); Tick(1)
bankShowing = false
FireEvent("BANKFRAME_CLOSED")
local wb
for _, p in ipairs(S.Where(2320).parts) do if p.kind == "warband" then wb = p end end
check(wb and wb.n == 7, "warband bank: 7 thread")

-- My other characters: same realm and faction only.
local realm = GetRealmName()
ns.db.chars["Grunk Smith"] = { inv = { realm = realm, faction = "Horde", bags = { [2589] = 4 }, bank = { [2589] = 2 }, bankAt = time() - 5 * 86400 } }
ns.db.chars["Ally Person"] = { inv = { realm = realm, faction = "Alliance", bags = { [2589] = 50 } } }
ns.db.chars["Far Away"] = { inv = { realm = "Another Realm", faction = "Horde", bags = { [2589] = 50 } } }
ns.db.chars["Empty Alt"] = { inv = { realm = realm, faction = "Horde", bags = { [1] = 1 } } }
w = S.Where(2589)
local alts = {}
for _, p in ipairs(w.parts) do if p.kind == "alt" then alts[#alts + 1] = p end end
check(#alts == 1 and alts[1].name == "Grunk Smith" and alts[1].n == 6 and alts[1].bags == 4 and alts[1].bank == 2,
    "alts: only Grunk Smith (same realm and faction), 4 bags + 2 bank")
check(w.have == 5 + 3 + 6, "have: bags, bank (read again with the warband bank: 3), alt")
check(ns.db.chars[ns.me].inv.realm == realm and ns.db.chars[ns.me].inv.faction == "Horde", "my own save has realm and faction")
check(ns.db.chars[ns.me].inv.bags[2589] == 5, "my bags were saved for my other characters")

-- Auctionator: not there.
check(not S.HasAuctionator() and S.ToAuctionator() == nil, "no Auctionator: no list")
local made
Auctionator = { API = { v1 = {
    ConvertToSearchString = function(caller, term) return caller .. ":" .. term.searchString .. ":" .. tostring(term.isExact) .. ":" .. term.quantity end,
    CreateShoppingList = function(caller, name, terms) made = { caller = caller, name = name, terms = terms } end,
} } }
check(S.HasAuctionator(), "Auctionator found")
-- 2 Linen Bags + 1 bolt: 8 cloth (have 14) and 6 thread (have 1 bag + 20 bank + 7 warband = 28): nothing missing.
check(S.ToAuctionator() == 0 and made == nil, "nothing missing: no list made")
S.SetCount(1, 20)                                   -- 60 thread, 60 + 2 cloth
local n = S.ToAuctionator()
check(n == 2 and made and made.caller == "YeahNahMate" and made.name == S.AUCTIONATOR_LIST, "a list of the 2 missing items")
check(made.terms[1] == "YeahNahMate:Linen Cloth:true:" .. (62 - 14) and made.terms[2] == "YeahNahMate:Coarse Thread:true:" .. (60 - 28),
    "exact names and the missing amounts: " .. table.concat(made.terms, ", "))
Auctionator.API.v1.CreateShoppingList = function() error("old Auctionator") end
check(S.ToAuctionator() == nil, "Auctionator saying no: nil, no error")
Auctionator = nil

-- Remove and clear.
S.Remove(1)
check(S.Count() == 1 and S.List()[1].rid == 2963, "Remove takes the one asked for")
S.Clear()
check(S.Count() == 0 and #YeahNahMateDB.shop == 0, "Clear empties the list")
for k = 1, S.MAX_RECIPES + 3 do S.Add(10000 + k) end
check(S.Count() == S.MAX_RECIPES and S.Add(99999) == nil, "the list stops at " .. S.MAX_RECIPES .. " recipes")
S.Clear()

-- A broken save is tidied, not an error.
YeahNahMateDB.shop = { { rid = 3755, n = -4 }, "junk", { n = 3 }, { rid = 2963, n = 1e9 } }
check(S.Count() == 2 and S.List()[1].n == 1 and S.List()[2].n == S.MAX, "a broken save: bad entries dropped, amounts fixed")

-- Nothing about what I own goes anywhere: neither Shopping file talks to the guild or chat.
for _, path in ipairs({ "YeahNahMate/Shopping.lua", "YeahNahMate/UI/Shopping.lua" }) do
    local f = assert(io.open(path, "rb")); local code = f:read("*a"); f:close()
    code = code:gsub("%-%-[^\n]*", "")
    check(not code:find("ns.Comm", 1, true) and not code:find("SendChatMessage", 1, true) and not code:find("Broadcast", 1, true),
        path .. ": sends nothing")
end
