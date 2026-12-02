-- Shopping list: recipes I want to make, how many of each, the materials they need, and what I
-- already have and where (my bags, my bank, the warband bank, my other characters). The window is
-- UI/Shopping.lua.
--
-- The list is kept for the account (ns.db.shop), so it's the same on every character.
--
-- What I own stays on this computer: nothing here is ever sent to the guild.
--   Bags:  counted live for the character I'm on. A copy is saved (ns.db.chars[me].inv.bags) when they
--          change, so my other characters can count them.
--   Bank:  the game only shows a bank while it's open. On Forever the bank is tabs
--          (Enum.BagIndex.CharacterBankTab_1 to 9; the warband bank AccountBankTab_1 to 9), and with
--          the bank closed they read as empty (/ynm dev bankprobe, 2 Dec 2026). So it's read while open,
--          kept with the time, and shown as "seen N days ago". -1 is the keyring on Forever, not the bank.
--   Alts:  my characters on the same realm and faction (so the items could be mailed), from their last
--          saved bags and bank.
local ADDON, ns = ...

local S = {}
ns.Shop = S

S.MAX = 999                     -- most of one recipe
S.MAX_RECIPES = 30              -- recipes on the list
S.OLD_BANK = 3 * 86400          -- a bank seen longer ago than this shows grey
local SAVE_WAIT = 2             -- seconds after the bags change before their copy is saved

---------------------------------------------------------------------------------------------------
-- The list: { { rid = recipe ID, n = how many }, ... }

function S.List()
    if not ns.db then return {} end
    if type(ns.db.shop) ~= "table" then ns.db.shop = {} end
    local list = ns.db.shop
    -- Drop anything broken (a hand-edited save, an older version).
    for i = #list, 1, -1 do
        local e = list[i]
        if type(e) ~= "table" or type(e.rid) ~= "number" then table.remove(list, i)
        else e.n = S.Clamp(e.n) end
    end
    return list
end

function S.Clamp(n)
    n = tonumber(n) or 1
    n = math.floor(n)
    if n < 1 then return 1 end
    if n > S.MAX then return S.MAX end
    return n
end

function S.Find(rid)
    for i, e in ipairs(S.List()) do if e.rid == rid then return i end end
end

-- Add a recipe (1 of it). Already on the list: nothing changes. Returns its place and true if added.
function S.Add(rid)
    if type(rid) ~= "number" then return nil, false end
    local i = S.Find(rid)
    if i then return i, false end
    local list = S.List()
    if #list >= S.MAX_RECIPES then return nil, false end
    list[#list + 1] = { rid = rid, n = 1 }
    ns.Fire("SHOP")
    return #list, true
end

function S.SetCount(i, n)
    local e = S.List()[i]
    if not e then return end
    local new = S.Clamp(n)
    if new ~= e.n then e.n = new; ns.Fire("SHOP") end
    return new
end

function S.Step(i, delta)
    local e = S.List()[i]
    if not e then return end
    return S.SetCount(i, e.n + delta)
end

function S.Remove(i)
    local list = S.List()
    if not list[i] then return end
    table.remove(list, i)
    ns.Fire("SHOP")
end

function S.Clear()
    wipe(S.List())
    ns.Fire("SHOP")
end

function S.Count() return #S.List() end

---------------------------------------------------------------------------------------------------
-- A recipe: what it makes, and its materials for n of it.

-- item ID (nil for an enchant), name, icon.
function S.RecipeInfo(rid)
    local item, _, icon = ns.Prof.ItemInfo(rid)
    local name = item and ns.Prof.ItemName(item)
    return item, name or ns.Prof.RecipeName(rid), icon
end

-- { { id, need }, ... } for n of the recipe; or nil and "loading" / "none".
function S.Mats(rid, n)
    local mats = ns.Prof.Materials(rid)
    if not mats then return nil, ns.Prof.MaterialsNone(rid) and "none" or "loading" end
    local out = {}
    for _, m in ipairs(mats) do out[#out + 1] = { id = m.id, need = m.n * (n or 1), per = m.n } end
    return out
end

-- How many I could make right now from what's in my bags.
function S.CanMake(rid)
    local mats = ns.Prof.Materials(rid)
    if not mats then return nil end
    local best
    for _, m in ipairs(mats) do
        local k = math.floor(ns.Prof.Carried(m.id) / m.n)
        if not best or k < best then best = k end
    end
    return best or 0
end

-- Every material on the list added up, in the order they first appear: { { id, need }, ... }, and
-- how many recipes are still loading.
function S.Total()
    local out, at, loading = {}, {}, 0
    for _, e in ipairs(S.List()) do
        local mats = S.Mats(e.rid, e.n)
        if mats then
            for _, m in ipairs(mats) do
                local t = at[m.id]
                if t then t.need = t.need + m.need
                else
                    t = { id = m.id, need = m.need }
                    at[m.id] = t
                    out[#out + 1] = t
                end
            end
        else
            loading = loading + 1
        end
    end
    return out, loading
end

---------------------------------------------------------------------------------------------------
-- What I own. Saved per character: ns.db.chars[key].inv = { bags = {[id] = n}, bank = {[id] = n},
-- bankAt = time, realm, faction }. The warband bank is for the whole account: ns.db.warband.

local function Me()
    if not ns.me or not ns.db then return nil end
    if type(ns.db.chars) ~= "table" then ns.db.chars = {} end
    local c = ns.db.chars[ns.me]
    if type(c) ~= "table" then c = {}; ns.db.chars[ns.me] = c end
    if type(c.inv) ~= "table" then c.inv = {} end
    return c.inv
end

local function Realm() return GetRealmName and ns.Public(GetRealmName(), "string") or nil end
local function Faction() return UnitFactionGroup and ns.Public(UnitFactionGroup("player"), "string") or nil end

-- Reads containers into { [item ID] = count }. Returns it and the number of slots seen.
local function Read(bags)
    local C = C_Container
    local out, slots = {}, 0
    if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo) then return out, 0 end
    for _, bag in ipairs(bags) do
        local ok, n = pcall(C.GetContainerNumSlots, bag)
        n = ok and ns.Public(n, "number") or 0
        slots = slots + n
        for slot = 1, n do
            local ok2, info = pcall(C.GetContainerItemInfo, bag, slot)
            if ok2 and type(info) == "table" then
                local id = ns.Public(info.itemID, "number")
                local count = ns.Public(info.stackCount, "number") or 1
                if id then out[id] = (out[id] or 0) + count end
            end
        end
    end
    return out, slots
end

-- Container numbers: my bags (backpack, 4 bags, the reagent bag), my bank tabs, warband bank tabs.
local function Bags()
    local E = Enum and Enum.BagIndex or {}
    local out = { E.Backpack or 0 }
    for i = 1, 4 do out[#out + 1] = E["Bag_" .. i] or i end
    out[#out + 1] = E.ReagentBag or 5
    return out
end
local function Tabs(prefix, first)
    local E = Enum and Enum.BagIndex or {}
    local out = {}
    for i = 1, 9 do
        local v = E[prefix .. i]
        if type(v) == "number" then out[#out + 1] = v end
    end
    -- Without the names (another game version): the numbers Forever uses.
    if #out == 0 and first then for i = 0, 8 do out[#out + 1] = first + i end end
    return out
end
S.BagIDs = Bags
function S.BankIDs() return Tabs("CharacterBankTab_", 6) end
function S.WarbandIDs() return Tabs("AccountBankTab_", nil) end

local function Stamp(inv)
    inv.realm = Realm() or inv.realm
    inv.faction = Faction() or inv.faction
end

function S.SaveBags()
    local inv = Me()
    if not inv then return end
    inv.bags = Read(Bags())
    inv.bagsAt = time()
    Stamp(inv)
end

-- The bank, while it's open. A read with no slots (the bank isn't really showing) changes nothing.
S.bankOpen = false
function S.ScanBank()
    local inv = Me()
    if not inv then return false end
    local changed = false
    local items, slots = Read(S.BankIDs())
    if slots > 0 then
        inv.bank, inv.bankAt = items, time()
        Stamp(inv)
        changed = true
    end
    local wb, wslots = Read(S.WarbandIDs())
    if wslots > 0 then
        ns.db.warband = { items = wb, at = time() }
        changed = true
    end
    if changed then ns.Fire("SHOP_INV") end
    return changed
end

local function Num(t, id) return (type(t) == "table" and tonumber(t[id])) or 0 end

-- Where I have an item: { have = total, parts = { { kind, n, name, at } ... } }
--   kind "bags" (live, this character), "bank" (this character's, at = when seen; n nil = never seen),
--   "warband", "alt" (name, n = bags + bank, bags, bank).
function S.Where(id)
    local out = { have = 0, parts = {} }
    local function Add(p) out.parts[#out.parts + 1] = p; out.have = out.have + (p.n or 0) end
    Add({ kind = "bags", n = ns.Prof.Carried(id) })
    local inv = Me()
    if inv and inv.bankAt then Add({ kind = "bank", n = Num(inv.bank, id), at = inv.bankAt })
    else out.parts[#out.parts + 1] = { kind = "bank" } end
    local wb = ns.db and ns.db.warband
    if type(wb) == "table" and wb.at then
        local n = Num(wb.items, id)
        if n > 0 then Add({ kind = "warband", n = n, at = wb.at }) end
    end
    local realm, faction = Realm(), Faction()
    local alts = {}
    for key, c in pairs(ns.db and ns.db.chars or {}) do
        local a = type(c) == "table" and c.inv
        if key ~= ns.me and type(a) == "table" and a.realm == realm and a.faction == faction then
            local bags, bank = Num(a.bags, id), Num(a.bank, id)
            if bags + bank > 0 then
                alts[#alts + 1] = { kind = "alt", name = key, n = bags + bank, bags = bags, bank = bank, at = a.bankAt }
            end
        end
    end
    table.sort(alts, function(x, y) if x.n ~= y.n then return x.n > y.n end return x.name < y.name end)
    for _, p in ipairs(alts) do Add(p) end
    return out
end

---------------------------------------------------------------------------------------------------
-- Auctionator: a shopping list of what's still missing. Only builds the list; the player searches
-- and buys at the auction house themselves.

S.AUCTIONATOR_LIST = "Yeah Nah Mate"

function S.HasAuctionator()
    local api = type(Auctionator) == "table" and type(Auctionator.API) == "table" and Auctionator.API.v1
    return type(api) == "table" and type(api.CreateShoppingList) == "function"
        and type(api.ConvertToSearchString) == "function" or false
end

-- Returns how many items went on the list (0: nothing missing), or nil if Auctionator isn't there or
-- said no.
function S.ToAuctionator()
    if not S.HasAuctionator() then return nil end
    local api = Auctionator.API.v1
    local terms = {}
    for _, m in ipairs((S.Total())) do
        local miss = m.need - S.Where(m.id).have
        local name = ns.Prof.ItemName(m.id)
        if miss > 0 and name then
            local ok, s = pcall(api.ConvertToSearchString, ADDON, { searchString = name, isExact = true, quantity = miss })
            if ok and type(s) == "string" then terms[#terms + 1] = s end
        end
    end
    if #terms == 0 then return 0 end
    local ok = pcall(api.CreateShoppingList, ADDON, S.AUCTIONATOR_LIST, terms)
    return ok and #terms or nil
end

---------------------------------------------------------------------------------------------------
-- Events. Light: a bag change only sets a timer (one at a time); the bank is read while it's open.

local savePending = false
local function SaveSoon()
    if savePending or not ns.me then return end
    savePending = true
    C_Timer.After(SAVE_WAIT, function()
        savePending = false
        ns.Safe(S.SaveBags)
        ns.Fire("SHOP_INV")
    end)
end

ns.Listen("LOGIN", function() ns.Safe(S.SaveBags) end)
ns.OnEvent("BAG_UPDATE_DELAYED", function()
    SaveSoon()
    if S.bankOpen then S.ScanBank() end
end)
ns.OnEvent("BANKFRAME_OPENED", function()
    S.bankOpen = true
    S.ScanBank()
    -- The tabs can fill in a moment after the window opens.
    C_Timer.After(0.5, function() if S.bankOpen then ns.Safe(S.ScanBank) end end)
end)
ns.OnEvent("PLAYERBANKSLOTS_CHANGED", function() if S.bankOpen then S.ScanBank() end end)
ns.OnEvent("BANKFRAME_CLOSED", function()
    -- Read once more on the way out (still showing at this moment), then stop.
    if S.bankOpen then S.ScanBank() end
    S.bankOpen = false
end)
ns.OnEvent("PLAYER_LOGOUT", function() if ns.me then S.SaveBags() end end)

-- Dev only (/ynmdev Shopping page): the CurseForge build leaves this out.
--   /ynm dev shop fill    puts 3 of the guild's recipes on the list and opens it
--   /ynm dev shop fakes   two pretend characters of mine holding the list's materials (so Where can be
--                         seen alone); "fakes off" takes them away
--   /ynm dev shop status  one line: recipes listed, bank seen, characters saved
--@do-not-package@
local FAKE_ALTS = { "Testy Alt", "Dummy Twink" }
S.dev = {}
function S.dev.Fill()
    local n = 0
    for _, e in ipairs(ns.Prof.Search(nil, "")) do
        if n >= 3 then break end
        if e.item and not S.Find(e.id) then S.Add(e.id); n = n + 1 end
    end
    if ns.ShopUI then ns.ShopUI.Open() end
    return n
end
function S.dev.Fakes(on)
    local chars = ns.db.chars
    for _, k in ipairs(FAKE_ALTS) do chars[k] = nil end
    if not on then ns.Fire("SHOP_INV") return 0 end
    local total = S.Total()
    for i, k in ipairs(FAKE_ALTS) do
        local bags, bank = {}, {}
        for j, m in ipairs(total) do
            if (j + i) % 2 == 0 then bags[m.id] = math.max(1, math.floor(m.need / 2)) else bank[m.id] = 1 + i end
        end
        chars[k] = { inv = { fake = true, realm = Realm(), faction = Faction(), bags = bags, bank = bank,
            bankAt = time() - i * 2 * 86400 } }
    end
    ns.Fire("SHOP_INV")
    return #total
end
function S.dev.Status()
    local inv = Me() or {}
    local saved = 0
    for _, c in pairs(ns.db.chars or {}) do if type(c) == "table" and type(c.inv) == "table" then saved = saved + 1 end end
    local wb = ns.db.warband
    return string.format("%d recipes listed. Bank: %s. Warband bank: %s. Characters with bags saved: %d. Auctionator: %s.",
        S.Count(), inv.bankAt and ("seen " .. date("%d %b %H:%M", inv.bankAt)) or "not seen yet",
        (type(wb) == "table" and wb.at) and ("seen " .. date("%d %b %H:%M", wb.at)) or "not seen", saved,
        S.HasAuctionator() and "loaded" or "not loaded")
end
ns.devCommands.shop = function(arg)
    if arg == "fill" then ns.Print("Shopping: " .. S.dev.Fill() .. " recipes added.")
    elseif arg == "fakes" then ns.Print("Shopping: 2 pretend characters hold some of " .. S.dev.Fakes(true) .. " materials.")
    elseif arg == "fakes off" then S.dev.Fakes(false); ns.Print("Shopping: pretend characters gone.")
    else ns.Print("Shopping: " .. S.dev.Status()) end
end
--@end-do-not-package@
