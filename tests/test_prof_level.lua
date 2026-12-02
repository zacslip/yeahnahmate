-- Professions > Recipes (0.29.0): each recipe's level (exact, estimated with a ~, or not known), sorting
-- inside the sections by level or name, the Made by tick and its list of crafters, the Skill needed line
-- in the recipe tooltip, and the greyed-out Shopping button.
YeahNahMateDB = nil
FAKE.roster = {
    { "Ned Jones", "Guild Master", 0, 22, "Shaman", "The Barrens", "", "", true, 0, "SHAMAN", 0, 0, false, false, 3, "Player-6797-0000NED1" },
    { "Bluey Heeler", "Member", 3, 20, "x", "Durotar", "", "", true, 0, "WARRIOR" },
    { "Bandit Heeler", "Member", 3, 20, "x", "Durotar", "", "", true, 0, "MAGE" },
    { "Chilli Heeler", "Member", 3, 20, "x", "Durotar", "", "", false, 0, "PRIEST" },
    { "Grandad Heeler", "Member", 3, 20, "x", "Durotar", "", "", true, 0, "ROGUE" },
    { "Socks Heeler", "Member", 3, 20, "x", "Durotar", "", "", true, 0, "MAGE" },
}
local crowd = {}
for i = 1, 25 do
    crowd[i] = string.format("Crowd Member%s", string.char(96 + i))
    FAKE.roster[#FAKE.roster + 1] = { crowd[i], "Member", 3, 20, "x", "Durotar", "", "", true, 0, "ROGUE" }
end
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, true
Tick(20)
local P, L, UI = ns.Prof, ns.L, ns.UI
local Ser = LibStub("AceSerializer-3.0")

---------------------------------------------------------------------------------------------------
-- The data

local both, bad, n = 0, 0, 0
for id, v in pairs(ns.RecipeSkill) do
    n = n + 1
    if ns.RecipeSkillEst[id] then both = both + 1 end
    if v < 1 or v > 400 then bad = bad + 1 end
end
for _, v in pairs(ns.RecipeSkillEst) do if v < 1 or v > 400 then bad = bad + 1 end end
check(n > 1500 and both == 0 and bad == 0, "levels: exact ones, none also estimated, all sensible (" .. n .. ")")
local s, e = P.RecipeSkill(18560)
check(s == 230 and e == false, "Mooncloth: 230 exactly, from its pattern")
s, e = P.RecipeSkill(3757)
check(s == ns.RecipeSkillEst[3757] and e == true, "Woolen Bag (from a trainer): an estimate")
s, e = P.RecipeSkill(20017)
check(s == 265 and e == false and ns.RecipeItem[20017] == nil, "an enchant has a level too, though it makes no item")
check(P.RecipeSkill(5) == nil, "not known: nil")

---------------------------------------------------------------------------------------------------
-- Sorting. Made-up recipes 1-6 in Tailoring with made-up levels: their names are "Recipe 70000N".

local LV = { [700001] = 100, [700002] = 50, [700003] = 50, [700006] = 5 }
for id, v in pairs(LV) do ns.RecipeSkill[id] = v end
ns.RecipeSkillEst[700004] = 75            -- 700005: not known
local pv = GetServerTime() - 100000
local function Send(name, line, rank, ids)
    pv = pv + 1
    INJECT("YNM", Ser:Serialize({ v = 1, t = "PROF", pv = pv, p = { [line] = { r = rank, m = 300, i = ids } } }), "GUILD", name)
    Deliver()
end
local function Ids(list)
    local out = {}
    for _, r in ipairs(list) do out[#out + 1] = r.id - 700000 end
    return table.concat(out, " ")
end
Send("Bluey Heeler", 197, 120, { 700001, 700002, 700003, 700004, 700005 })
check(Ids(P.Search(197, "")) == "1 2 3 4 5", "no sort asked for (the request form): A to Z")
check(Ids(P.Search(197, "", "level")) == "2 3 4 1 5", "by level: low to high, ties by name, not known last: " .. Ids(P.Search(197, "", "level")))
check(Ids(P.Search(197, "", "level", true)) == "1 4 2 3 5", "high to low: ties still by name, not known still last")
check(Ids(P.Search(197, "", "name", true)) == "5 4 3 2 1", "names Z to A")
check(Ids(P.Search(197, "", "name")) == "1 2 3 4 5", "names A to Z")
check(P.Search(nil, "", "level") == P.Search(nil, "", "level"), "the sorted list is kept, not sorted again each time")
check(Ids(P.Search(nil, "Recipe 70000", "level")) == "2 3 4 1 5", "a search keeps the order")
Send("Bandit Heeler", 197, 150, { 700001, 700006 })
check(Ids(P.Search(197, "", "level")) == "6 2 3 4 1 5", "a guildie's new recipe goes in its place")
check(Ids(P.Search(197, "")) == "1 2 3 4 5 6", "and the A to Z list is untouched")

---------------------------------------------------------------------------------------------------
-- The tab

Send("Chilli Heeler", 197, 90, { 700003 })
FAKE.trade = { line = 197, rank = 75, max = 150, recipes = { [700002] = true, [700004] = true } }
FAKE.professions = { 197 }
FireEvent("TRADE_SKILL_SHOW"); Tick(2)
FAKE.trade = nil
-- Who can make what after this: 1 Bluey + Bandit, 2 Bluey + me, 3 only Chilli (offline), 4 only me,
-- 5 Bluey, 6 Bandit.
Send("Bluey Heeler", 197, 120, { 700001, 700002, 700005 })
SlashCmdList.YEAHNAHMATE("")
UI.Select("professions"); Tick(1)
local p
for _, o in ipairs(CREATED) do if o.recipeHeads then p = o end end
local function Draw() UI.Dirty(); Tick(1) end
local function Shown()
    local out = {}
    for _, r in ipairs(p.rows) do if r:IsShown() and r.rid then out[#out + 1] = r.rid - 700000 end end
    return table.concat(out, " ")
end
local function RowOf(id)
    for _, r in ipairs(p.rows) do if r:IsShown() and r.rid == id then return r end end
end
p.line = 197
Draw()
check(p.rows[1].cat == "other" and Shown() == "6 2 3 4 1 5", "the tab opens by level, the section heading still first: " .. Shown())
local hName, hLevel, hMade = p.recipeHeads[1], p.recipeHeads[2], p.recipeHeads[3]
local function Arrow(h)
    local t = h.label:GetText()
    return t:find("Arrow-Up", 1, true) and "up" or t:find("Arrow-Down", 1, true) and "down" or "none"
end
check(Arrow(hLevel) == "up" and Arrow(hName) == "none" and Arrow(hMade) == "none", "an arrow on Level")
hLevel:Click(); Tick(1)
check(Shown() == "1 4 2 3 6 5" and Arrow(hLevel) == "down", "clicking Level reverses it: " .. Shown())
hLevel:Click(); Tick(1)
check(Shown() == "6 2 3 4 1 5" and Arrow(hLevel) == "up", "again: the usual order")
hName:Click(); Tick(1)
check(Shown() == "1 2 3 4 5 6" and Arrow(hName) == "up" and Arrow(hLevel) == "none", "Recipe: A to Z")
hName:Click(); Tick(1)
check(Shown() == "6 5 4 3 2 1" and Arrow(hName) == "down", "again: Z to A")
hName:Click(); Tick(1)
check(Shown() == "6 2 3 4 1 5" and Arrow(hLevel) == "up", "a third click: the usual order")
check(hMade:GetScript("OnClick") == nil, "Made by can't be sorted by")

-- By type or by profession: one button, and it's remembered.
do
    local function Heads()
        local out = {}
        for _, r in ipairs(p.rows) do if r:IsShown() and r.cat then out[#out + 1] = r.title:GetText():match("^[^|]+") end end
        return table.concat(out, ", ")
    end
    check(not ns.settings.profByLine and p.groupBtn:GetText() == L.PROF_BY_LINE and Heads() == L.CAT_OTHER,
        "sections start by type: " .. Heads())
    check(RowOf(700001).prof:GetText() == P.LineName(197), "by type: the small text is the profession")
    Send("Grandad Heeler", 171, 80, { 700007, 700008 })
    Send("Socks Heeler", 333, 80, { 20017 })
    p.groupBtn:Click(); Tick(1)
    check(ns.settings.profByLine == true and p.groupBtn:GetText() == L.PROF_BY_TYPE, "a click: by profession, remembered, and the button goes back")
    check(Heads() == "Tailoring" and Shown() == "6 2 3 4 1 5", "one profession picked: its section, open, by level: " .. Heads())
    check(RowOf(700001).prof:GetText() == L.CAT_OTHER, "by profession: the small text is the type")
    p.rows[1]:Click(); Tick(1)
    check(Heads() == "Tailoring" and Shown() == "", "its section can be closed")
    p.rows[1]:Click(); Tick(1)
    p.line = nil
    Draw()
    check(Heads() == "Alchemy, Enchanting, Tailoring", "all professions: a section each, A to Z: " .. Heads())
    p.search:SetText("Recipe 70000"); Draw()
    check(Heads() == "Alchemy, Tailoring" and RowOf(700008) ~= nil, "a search only shows the professions with a match: " .. Heads())
    p.search:SetText(""); Draw()
    p.pickFilter(7); Draw()
    check(Heads() == "Enchanting" and RowOf(20017) ~= nil, "the filter buttons still work: " .. Heads())
    p.pickFilter(1)
    p.groupBtn:Click(); Tick(1)
    check(not ns.settings.profByLine and p.groupBtn:GetText() == L.PROF_BY_LINE and not Heads():find("Tailoring", 1, true),
        "another click: by type again: " .. Heads())
    p.line = 197
    Draw()
end

check(RowOf(700001).level:GetText() == "100", "an exact level is plain")
check(RowOf(700004).level:GetText():find("~75", 1, true) and RowOf(700004).level:GetText():find(ns.GREY, 1, true), "an estimate is grey with a ~")
check(RowOf(700005).level:GetText():find(L.PROF_NO_LEVEL, 1, true), "not known: a dash")
check(not p.rows[1].made:IsShown() and not p.rows[1].shop:IsShown() and not p.rows[1].level:IsShown(), "none of it on a section heading")

-- Ticks: the texture's greyed-out state is recorded here (the stub ignores it).
for _, r in ipairs(p.rows) do r.made.tick.SetDesaturated = function(self, v) self.grey = v end end
Draw()
check(RowOf(700001).made:IsShown() and RowOf(700001).made.tick.grey == false, "someone's online: the tick is in colour")
check(RowOf(700003).made.tick.grey == true, "only an offline crafter: the tick is grey")
check(RowOf(700004).made.tick.grey == false, "only me: in colour")

-- The tooltips.
local lines, owner, shown = {}, nil, false
GameTooltip.SetOwner = function(self, o) owner, lines, shown = o, {}, false end
GameTooltip.GetOwner = function() return owner end
GameTooltip.AddLine = function(self, t) lines[#lines + 1] = t end
GameTooltip.AddDoubleLine = function(self, a, b) lines[#lines + 1] = a .. " || " .. b end
GameTooltip.Show = function() shown = true end
GameTooltip.Hide = function() owner, shown = nil, false end
GameTooltip.IsShown = function() return shown end
GameTooltip.NumLines = function() return #lines end
local function On(f) f:GetScript("OnEnter")(f) end
local function Off(f) f:GetScript("OnLeave")(f) end

local r2 = RowOf(700002)
On(r2); Off(r2); On(r2.made)
check(shown and owner == r2.made and lines[1] == string.format(L.PROF_MADE_N, 2, 2), "the tick: how many can make it, how many online: " .. tostring(lines[1]))
check(lines[2]:find(ns.me, 1, true) and lines[2]:find(L.YOU, 1, true) and lines[2]:find("skill 75", 1, true)
    and lines[3]:find("Bluey Heeler", 1, true) and lines[3]:find("skill 120", 1, true) and #lines == 3, "then me first, then the others, with their skill")
check(r2.hl:IsShown(), "the row stays lit")
Off(r2.made)
check(not shown and not r2.hl:IsShown(), "gone when the mouse leaves")
On(r2)
check(shown and owner == r2 and table.concat(lines, "\n"):find(string.format(L.PROF_NEEDS, 50), 1, true), "back on the row: the recipe's own tooltip")
Off(r2)
local r4 = RowOf(700004)
On(r4.made)
check(lines[1] == L.PROF_MADE_YOU and #lines == 2, "only me: says so")
Off(r4.made)
local r3 = RowOf(700003)
On(r3.made)
check(lines[1] == string.format(L.PROF_MADE_1, 0) and lines[2]:find(ns.GREY .. "Chilli Heeler", 1, true), "one, offline: grey name")
Off(r3.made)

-- Online before offline, A to Z in each.
Send("Chilli Heeler", 197, 90, { 700003, 700001 })
Draw()
local r1 = RowOf(700001)
On(r1.made)
check(lines[1] == string.format(L.PROF_MADE_N, 3, 2) and lines[2]:find("Bandit", 1, true) and lines[3]:find("Bluey", 1, true)
    and lines[4]:find("Chilli", 1, true), "online A to Z, then offline")

-- The list scrolls under the mouse: the tooltip follows the row's new recipe, or goes.
local row = r1
hLevel:Click(); Tick(1)
check(row.rid ~= 700001 and owner == row.made, "the row under the mouse shows another recipe now")
check(lines[1] ~= string.format(L.PROF_MADE_N, 3, 2) and #lines == 1 + #row.people and #row.people < 3
    and lines[2]:find(row.people[1].name, 1, true), "and the tooltip lists that one's crafters")
p.search:SetText("zzzz"); Draw()
check(not shown and not row.hl:IsShown(), "nothing in the row any more: the tooltip goes")
p.search:SetText(""); Draw()
hLevel:Click(); Tick(1)

-- A crowd: 20 names, then how many more.
for _, name in ipairs(crowd) do Send(name, 197, 10, { 700006 }) end
Draw()
local r6 = RowOf(700006)
On(r6.made)
check(lines[1] == string.format(L.PROF_MADE_N, 26, 26) and #lines == 22 and lines[22] == string.format(L.PROF_MADE_MORE, 6),
    "26 crafters: 20 listed, then +6 more (" .. #lines .. " lines)")
Off(r6.made)

-- The recipe tooltip's Skill needed line, with no materials known: if the game rebuilds its tooltip
-- and the line goes, it's drawn again.
On(r4)
local all = table.concat(lines, "\n")
check(all:find(string.format(L.PROF_NEEDS_EST, 75), 1, true) and not all:find(L.PROF_MATS, 1, true), "an estimate says so in the tooltip (no materials here)")
lines = { "The game's own line" }
Tick(0.4)
check(table.concat(lines, "\n"):find(string.format(L.PROF_NEEDS_EST, 75), 1, true), "the game rebuilt it: the line comes back")
Off(r4)
local r5 = RowOf(700005)
On(r5)
check(table.concat(lines, "\n"):find(L.PROF_NEEDS_NONE, 1, true), "not known: says so")
Off(r5)

-- Shopping: puts the recipe on the shopping list and opens it; sends nothing (test_shopping*.lua
-- has the rest).
local sent, whispers = #SENT, #WHISPERS
check(r2.shop:IsShown() and r2.shop:GetText() == L.SHOPPING and r2.shop:IsEnabled(), "Shopping: shown and on")
On(r2.shop)
check(lines[1] == L.SHOP_ADD_TIP, "its tooltip says it adds to the shopping list")
Off(r2.shop)
r2.shop:Click()
check(#SENT == sent and #WHISPERS == whispers and p.view == 1, "a click sends nothing and stays on Recipes")
check(ns.Shop.Find(r2.rid) and ns.ShopUI.IsShown(), "the recipe is on the list and the list is open")
ns.ShopUI.Close()
ns.Shop.Clear()

-- Request and Ask still work beside it.
check(r1.ask:IsEnabled() and r1.request:IsEnabled(), "Ask and Request are still on")
r1.request:Click(); Tick(1)
check(p.view == 2 and p.form and p.form.rid == r1.rid, "Request opens the form for that recipe")

-- Sim mode's fake recipes have all three kinds of level.
SlashCmdList.YEAHNAHMATE("dev sim on"); Tick(5)
local kinds = {}
for _, rec in ipairs(P.Search(nil, "")) do
    if rec.id > 990000 then kinds[rec.skill == nil and "none" or rec.est and "est" or "exact"] = true end
end
check(kinds.none and kinds.est and kinds.exact, "sim: exact, estimated and unknown levels")
SlashCmdList.YEAHNAHMATE("dev sim off"); Tick(1)
check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
