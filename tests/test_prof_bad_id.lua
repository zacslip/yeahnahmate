-- 31 Dec: one guildie's saved list held recipe number 2331249630. The game errors on a number over 2^31, so
-- the whole Professions tab was empty ("1485 recipes", "0 found").
math.randomseed(46)
YeahNahMateDB = nil
local fmt = string.format
string.format = function(f, ...)          -- refuses a big number for %d, like the game
    if type(f) == "string" and f:find("%%d") then
        for i = 1, select("#", ...) do
            local v = select(i, ...)
            if type(v) == "number" and v > 2147483647 then error("integer overflow attempting to store " .. fmt("%.0f", v)) end
        end
    end
    return fmt(f, ...)
end
local BAD = 2331249630
check(not pcall(string.format, "Recipe %d", BAD), "the test refuses the number like the game does")
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN"); Tick(1)
local mate = "Bandit Heeler"
check(ns.Guild.IsMember(mate), "a guildie to use")
local function List() return { [171] = { r = 225, m = 300, i = { 2330, 2331, 2332, BAD } } } end
local function Page() for _, o in ipairs(CREATED) do if o.whoView then return o end end end

-- Already saved.
ns.Prof.Store()[mate] = { pv = 5, direct = true, p = List() }
ns.Prof.MarkDirty()
check(pcall(ns.UI.Open, "professions"), "the tab opens"); Tick(1)
check(Page().count:GetText() == ns.L.FOUND:format(3), "a saved list: the 3 real recipes show (" .. tostring(Page().count:GetText()) .. ")")
check(#ns.Prof.Store()[mate].p[171].i == 3, "and the bad number is gone from it, so it isn't passed on")

-- Arriving in a message.
local function Hear(t) INJECT("YNM", LibStub("AceSerializer-3.0"):Serialize(t), "GUILD", mate); Tick(2) end
Hear({ v = 1, t = "PROF", pv = GetServerTime(), p = List() })
check(#ns.Prof.Store()[mate].p[171].i == 3 and #ns.Prof.Search(nil, "") == 3, "a list heard: the 3 real recipes are kept")
local now = GetServerTime()
Hear({ v = 1, t = "RQ", id = 7, rid = BAD, it = "Big Bag", n = 1, u = now + 86400, at = now, ev = now })
local r = ns.Requests.List()[1]
check(r and r.rid == nil and ns.Requests.ItemName(r) == "Big Bag", "a request with the number keeps its item's name")
check(ns.Prof.RecipeName(BAD) == tostring(BAD), "its name is only the number, no error")
check(not ns.Prof.ValidID(BAD) and not ns.Prof.ValidID(1.5) and not ns.Prof.ValidID(0) and not ns.Prof.ValidID("7") and ns.Prof.ValidID(2147483647), "which numbers are fine")
check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
string.format = fmt
