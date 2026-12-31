-- The guild banner from the tabard (UI/Tabard.lua): the edge's style from the border texture, the colours
-- and emblem on the banner, and the plain banner of my side for a guild without a tabard.
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN"); Tick(1)
local T = ns.UI.Tabard

check(T.StyleOf(180162) == 0 and T.StyleOf(180195) == 0, "the first style's files")
check(T.StyleOf(180196) == 1 and T.StyleOf(180365) == 5, "the next styles' files")
check(T.StyleOf(180366) == 6 and T.StyleOf(180397) == 9, "the four newer styles")
check(T.StyleOf(180161) == nil and T.StyleOf(180398) == nil and T.StyleOf(nil) == nil, "other files are no edge")
check(T.StyleOf("Textures\\GuildEmblems\\Border_03_12_TU_U") == 3, "a texture's name works too")

local crest, banner
ns.UI.Open("home"); Tick(1)
for _, o in ipairs(CREATED) do
    if o.crest and o.banner then crest, banner = o.crest, o.banner end
end
local function Plain(side) return banner:IsShown() and not crest:IsShown() and banner.emblem._texture == T.PLAIN[side].sign end
check(Plain("Horde"), "no tabard function: the Horde's plain banner")
local realSide = UnitFactionGroup
UnitFactionGroup = function() return "Alliance", "Alliance" end
FireEvent("GUILDTABARD_UPDATE"); Tick(1)
check(Plain("Alliance"), "the Alliance's for them")
UnitFactionGroup = function() return "Neutral", "Neutral" end
FireEvent("GUILDTABARD_UPDATE"); Tick(1)
check(crest:IsShown() and not banner:IsShown(), "on neither side: the addon's crest")
UnitFactionGroup = realSide

local info
C_GuildInfo.GetGuildTabardInfo = function() return info end
ns.UI.Dirty(); Tick(1)
check(Plain("Horde"), "no tabard designed: the plain banner")

local function C(r, g, b) return { r = r, g = g, b = b } end
info = { emblemStyle = 91, emblemFileID = 5, backgroundColor = C(0.4, 0, 0.1), borderColor = C(1, 0.8, 0), emblemColor = C(1, 1, 1) }
ns.UI.Dirty(); Tick(1)
check(banner:IsShown() and banner.emblem._texture ~= T.PLAIN.Horde.sign, "a tabard that arrives late: theirs takes over")
check(T.Mine().emblem == 91 and T.Mine().style == 0, "no border files: the plain ribbon")

GetGuildTabardFiles = function() return 1, 2, 3, 4, 180333, 180332 end
FireEvent("GUILDTABARD_UPDATE"); Tick(1)
check(T.Mine().style == 5, "the tabard changed: read again, bones")
GetGuildTabardFiles = function() error("not for addons") end
FireEvent("GUILDTABARD_UPDATE"); Tick(1)
check(T.Mine().style == 0, "the border files can't be read: the plain ribbon, no error")

info = { emblemStyle = Secret(), emblemFileID = 5, backgroundColor = C(0, 0, 0), borderColor = C(0, 0, 0), emblemColor = C(0, 0, 0) }
FireEvent("GUILDTABARD_UPDATE"); Tick(1)
check(Plain("Horde"), "a value we may not read: the plain banner")
info = nil
T.test = { emblem = 3, cloth = { 1, 1, 1 }, edge = { 0, 0, 0 }, ink = { 1, 0, 0 }, style = 9, faction = "Alliance" }
ns.UI.Dirty(); Tick(1)
check(banner:IsShown() and not crest:IsShown(), "a test banner shows in place of the real one")
check(T.Faction() == "Alliance", "on the side it names")
T.test = nil
ns.UI.Dirty(); Tick(1)
check(Plain("Horde"), "and the real one comes back")
check(T.Faction() == "Horde", "on my own side")
check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")

-- The small round one and the mark for lines of text.
local f = CreateFrame("Frame")
local own = f:CreateTexture()
local r = T.Round(f, own, 20, "glow")
check(r.cloth:IsShown() and r.emblem._texture == T.PLAIN.Horde.sign, "round: no tabard, the Horde's symbol")
check(T.TextMark("X", 0) == "|T" .. T.PLAIN.Horde.sign .. ":0:0:0:0:256:256:24:232:24:232|t", "text: no tabard, the Horde's symbol")
info = { emblemStyle = 17, emblemFileID = 5, backgroundColor = C(1, 0, 0), borderColor = C(0.1, 0.1, 0.1), emblemColor = C(0, 0, 0) }
FireEvent("GUILDTABARD_UPDATE"); Tick(1)
check(r.cloth:IsShown() and r.glow:IsShown() and r.emblem._texture ~= T.PLAIN.Horde.sign, "round: the tabard came in, drawn by itself")
check(not r.edge:IsShown(), "round with a glow: no edge as well")
check(T.Round(f, own, 20).edge:IsShown(), "round on its own: the edge")
local mark = T.TextMark("X", 14)
check(mark:find(":14:14:0:0:1024:1024:69:123:69:123:", 1, true), "text: emblem 17 is the second of the second row")
local red, green, blue = mark:match(":(%d+):(%d+):(%d+)|t$")
check(tonumber(red) == 255 and tonumber(green) > 60 and green == blue, "text: a black emblem borrows the cloth's red, lightened")
r.Set(false)
check(not r.cloth:IsShown() and not r.glow:IsShown(), "round: off, the texture under it shows")
info = nil
FireEvent("GUILDTABARD_UPDATE"); Tick(1)
r.Set(true)
check(r.cloth:IsShown() and r.emblem._texture == T.PLAIN.Horde.sign, "round: the tabard went, the plain one again")
check(#ERRORS == 0, "still no errors (" .. (ERRORS[1] or "none") .. ")")

-- Our side tab's icon: cut to the tab's shape by a copy of the game's mask; without one, a square inside it.
info = { emblemStyle = 17, emblemFileID = 5, backgroundColor = C(1, 0, 0), borderColor = C(1, 1, 1), emblemColor = C(1, 1, 1) }
FireEvent("GUILDTABARD_UPDATE"); Tick(1)
local PT, tab, theirs = ns.ProfTab, CreateFrame("Button"), CreateFrame("Button")
local plain = PT.TabardIcon(tab, nil, tab:CreateTexture())
check(plain.cloth:IsShown() and plain.cloth._w == 44, "side tab: nothing of theirs to copy, a square")
theirs.Mask = theirs:CreateTexture()
theirs.Mask.GetAtlas = function() return "common-sidetab-mask-c60" end
theirs.Mask.GetWidth, theirs.Mask.GetHeight = function() return 55 end, function() return 60 end
local masked
tab.CreateMaskTexture = function(self) masked = self:CreateTexture(); return masked end
local cut = PT.TabardIcon(tab, theirs, tab:CreateTexture())
check(masked and cut.cloth._w == 55 and cut.emblem._w == 44, "side tab: the cloth fills the tab, cut by the mask")
check(#ERRORS == 0, "side tabs: no errors (" .. (ERRORS[1] or "none") .. ")")
