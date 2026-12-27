-- A picture ID too big for the game (27 Dec, a guildie's report: "integer overflow attempting to store
-- 3397245287" when the profession window loaded). Their textures can hand us an ID that SetTexture then
-- refuses: that picture is skipped, and our tab and panel are still made whole.
math.randomseed(27)
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
Tick(15)
local PT = ns.ProfTab
local BIG = 3397245287

local probe = CreateFrame("Frame"):CreateTexture()
local ok, err = pcall(probe.SetTexture, probe, BIG)
check(not ok and tostring(err):find("integer overflow", 1, true), "the stub refuses the ID like the game does")
check(PT.CopyTexture({ GetTexture = function() return BIG end }, probe) == false, "a refused ID: not copied, no error")
check(PT.CopyTexture({ GetTexture = function() return 136249 end }, probe) == true and probe:GetTexture() == 136249, "a normal ID is still copied")
probe.SetAtlas = function() error("no such atlas") end
check(PT.CopyTexture({ GetAtlas = function() return "gone" end }, probe) == false, "a refused atlas: not copied, no error")

-- Their window, every texture of the tab and the background with the bad ID.
local win = CreateFrame("Frame", "ProfessionsFrame", UIParent)
local ov = CreateFrame("Frame", nil, win)
win.ProfessionsOverviewTab = ov
local function Tex()
    local t = CreateFrame("Frame", nil, ov)
    t.GetObjectType = function() return "Texture" end
    t.GetTexture = function() return BIG end
    return t
end
ov.Background, ov.Icon, ov.SelectedTexture = Tex(), Tex(), Tex()
ov.GetRegions = function() return ov.Background, ov.Icon, ov.SelectedTexture end
win.Bg = Tex()
win.CraftingPage = {}
win.PortraitContainer = { portrait = Tex(), CircleMask = Tex() }
win.NineSlice = { TopLeftCorner = Tex() }
local before = #(YeahNahMateDB.errors or {})
FireEvent("ADDON_LOADED", "Blizzard_Professions")
Tick(2)
local tab, panel = PT.Tab(), PT.Panel()
check(tab and tab.icon and tab.selected and tab.badge, "our tab is made whole: icon, picked look, badge")
check(tab.plain and tab.plain:IsShown(), "none of their look could be copied: our plain background")
check(panel ~= nil, "and the panel")
PT.Toggle()
check(panel:IsShown() and tab.selected:IsShown(), "which opens")
check(#(YeahNahMateDB.errors or {}) == before, "no errors saved")
