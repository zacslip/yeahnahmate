-- The recipe list's headings (UI/Professions.lua): closed at first with a hint, and the ones opened stay open
-- after a /reload.
math.randomseed(45)
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, true
local ids = {}
for i = 1, 20 do ids[i] = 900000 + i end
ns.Prof.MyData().profs = { [171] = { r = 100, m = 300, i = ids } }
ns.settings.profByLine = true
ns.Prof.MarkDirty()
ns.UI.Open("professions"); Tick(1)
local page
for _, o in ipairs(CREATED) do if o.whoView then page = o end end
local function Shown()
    local n = 0
    for _, r in ipairs(page.rows) do if r:IsShown() then n = n + 1 end end
    return n
end
-- What a /reload forgets: the page's own state. The settings are saved.
local function Reload() page.open = {}; ns.UI.Dirty(); Tick(1) end
local function Click() page.rows[1]:GetScript("OnClick")(page.rows[1]); Tick(1) end
check(Shown() == 1 and page.rows[1].cat == 171, "one closed heading (" .. Shown() .. ")")
check(page.foot:GetText() == ns.L.PROF_FOOT_CLOSED, "with the hint to click it")
Click()
check(Shown() == 10 and page.foot:GetText() ~= ns.L.PROF_FOOT_CLOSED, "clicked: its recipes, no hint")
Reload()
check(Shown() == 10, "still open after a /reload (" .. Shown() .. ")")
Click()
check(Shown() == 1, "clicked again: closed")
Reload()
check(Shown() == 1, "and closed after a /reload")
check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
