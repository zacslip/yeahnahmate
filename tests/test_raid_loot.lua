-- Raids > Loot from the raid records (11 Dec): every guild raid's loot, one raid or all, by rarity,
-- one row per item with how many; the same folding on Stats > a raid > Loot and You > Loot; Ctrl-click
-- an item to try it on (a test switch, off unless the dev console turns it on).
math.randomseed(21)
YeahNahMateDB = nil
FAKE.myRank = 4
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
ns.RaidNight.FRESH_AT, ns.RaidNight.MIN_VER = 0, "0"
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
local RN, RS, UI = ns.RaidNight, ns.RaidStats, ns.UI
local now = GetServerTime()
local me = ns.me

local function Rec(k, code, at, loot)
    local n = { k = k, r = code, at = at, nv = 1, p = "d:" .. k .. "/1", rf = 2, li = #k,
        m = { me, "Bluey Heeler" }, c = { "SHAMAN", "WARRIOR" }, ro = { "h", "t" }, x = {}, g = 0, l = {},
        e = { { i = 1, n = "Big Boss", s = at + 60, f = at + 300, o = 1 } } }
    for _, x in ipairs(loot) do
        n.l[#n.l + 1] = { i = x[1], q = x[2], e = x[3] or 0, c = "WARRIOR", w = x[4] or "Bluey Heeler" }
    end
    return n
end
local nights = RN.Nights()
-- Hyjal twice: the same epic both times (once from the boss, once from trash), a rare, a green twice.
nights.h1 = Rec("h1", "hy", now - 3 * 86400, { { 5001, 4, 1 }, { 6001, 3, 1 }, { 7001, 2 }, { 7001, 2, 0, "Bingo Heeler" } })
nights.h2 = Rec("h2", "hy", now - 86400, { { 5001, 4, 0, "Bingo Heeler" }, { 8001, 1 } })
nights.b1 = Rec("b1", "bd", now - 2 * 86400, { { 9001, 4, 1 } })

-- Folding.
local folded = RS.Collapse({ { i = 1, q = 2, src = "A", w = "X", c = "MAGE", at = 5 }, { i = 1, q = 2, w = "Y", at = 9 },
    { i = 2, q = 3, src = "A", w = "X", at = 1 } })
check(#folded == 2 and folded[1].count == 2 and folded[1].last == 9 and #folded[1].srcs == 2 and #folded[1].who == 2,
    "the same item folds into one row with a count, its sources and who picked it up")

-- Raids > Loot data.
local all, c = RS.AllLoot(nil, nil)
check(c.total == 7 and c.unique == 5, "every raid: 7 items, 5 different (" .. c.total .. ", " .. c.unique .. ")")
check(c.epic == 3 and c.rare == 1 and c.uncommon == 2 and c.common == 1, "counted by rarity")
check(all[1].q == 4 and all[1].i == 5001 and all[1].count == 2, "best rarity first, then the most picked up")
local hy = RS.AllLoot("hy", nil)
check(#hy == 4, "Hyjal only: 4 different items (" .. #hy .. ")")
local epics = RS.AllLoot(nil, "epic")
check(#epics == 2 and epics[1].count == 2, "Epic: two items, the Hyjal one twice")
local commons = RS.AllLoot("bd", "common")
check(#commons == 0, "no common items in Barrow")

-- The page.
UI.Open("raids")
Tick(1)
local p = UI.raidsPage
p.viewBtns[3]:Click(); Tick(1)
local b = p.loot
check(b:IsShown() and b.table.rows[1]:IsShown(), "Raids > Loot lists the records' loot")
check(b.table.rows[1].cells[4]:GetText():find("2", 1, true), "how many: 2 for the epic picked up twice")
check(b.title:GetText():find("7", 1, true), "the title counts the items")
b.raidBtns[3]:Click(); Tick(1)                 -- Hyjal
b.rarityBtns[2]:Click(); Tick(1)               -- Epic
check(ns.settings.raidLootRaid == "hy" and ns.settings.raidLootRarity == "epic", "raid and rarity picked")
check(b.table.rows[1]:IsShown() and not b.table.rows[2]:IsShown(), "Hyjal epics: one row")
b.rarityBtns[5]:Click(); Tick(1)               -- Common
check(b.table.rows[1]:IsShown(), "Hyjal commons: the white item")
b.raidBtns[2]:Click(); Tick(1)                 -- Barrow
check(not b.table.rows[1]:IsShown() and b.table.empty:IsShown(), "Barrow commons: none, says so")

-- Try on: off by default, so Ctrl-click does nothing special; on, it goes to the dressing room.
local dressed = {}
DressUpItemLink = function(link) dressed[#dressed + 1] = link; return true end
IsControlKeyDown = function() return true end
b.raidBtns[1]:Click(); b.rarityBtns[1]:Click(); Tick(1)
local row = b.table.rows[1]
row._scripts.OnClick(row)
check(#dressed == 0, "try-on off: nothing")
ns.settings.devTryOn = true
row._scripts.OnClick(row)
check(#dressed == 1 and UI.tryOnLast and UI.tryOnLast:find("dressing room", 1, true), "try-on on: Ctrl-click sends it ("
    .. tostring(UI.tryOnLast) .. ")")
IsControlKeyDown = function() return false end
row._scripts.OnClick(row)
check(#dressed == 1, "a plain click doesn't")
ns.settings.devTryOn = nil

-- Stats > a raid > Loot folds too.
ns.settings.raidView = "stats"
p.stats.OpenNight("h1"); Tick(1)
ns.settings.raidReportTab = "loot"
UI.Dirty(); Tick(1)
check(#ERRORS == 0, "no errors (" .. tostring(ERRORS[1]) .. ")")
