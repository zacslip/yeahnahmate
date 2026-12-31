-- The guild's own banner, made from its tabard: the cloth and the emblem in the guild's colours, the
-- tabard's edge round it, and the Horde's or the Alliance's crossed swords on top. The game gives the
-- emblem and the colours; the edge's style only shows in which border texture the tabard uses.
-- The small icons (minimap button, pop-ups, side tabs, guild marks) get a round one, and a line of text the
-- emblem alone. A guild without a tabard gets a plain banner in all of them: its side's colour and symbol
-- (the addon's own crest only for someone on neither side).
local ADDON, ns = ...
local UI = ns.UI

local T = {}
UI.Tabard = T

local MEDIA = "Interface\\AddOns\\YeahNahMate\\Media\\tabard"
local EMBLEMS, COLUMNS = "Interface\\GuildFrame\\GuildEmblemsLG_01", 16      -- 16 x 16 emblems, white
local W, H = 74, 69                 -- the cloth's art; the cloth itself is 54 of the 74 wide

-- The game's border textures, Textures\GuildEmblems\Border_<style>_<colour>: file ids in one run, each style
-- 17 colours x 2 (upper and lower half), then four newer styles of 4 colours x 2.
local FIRST, NEWER, LAST = 180162, 180366, 180397
function T.StyleOf(file)
    if type(file) == "string" then
        return tonumber(file:lower():match("border_(%d+)_"))
    end
    if type(file) ~= "number" or file < FIRST or file > LAST then return nil end
    if file < NEWER then return math.floor((file - FIRST) / 34) end
    return 6 + math.floor((file - NEWER) / 8)
end

local function EdgeStyle()
    if not GetGuildTabardFiles then return 0 end
    local files = { pcall(GetGuildTabardFiles) }
    for i = 2, 7 do
        local style = T.StyleOf(ns.Public(files[i]))
        if style and style <= 9 then return style end
    end
    return 0            -- can't tell: the plain ribbon
end

-- The game's tabard colours are for its dark cloth art; on their own they glare. So the
-- bright ones are turned down, a strong colour to `deep` and white to 0.82, and all go a little greyer.
-- A colour that's dark already stays as it is.
local GREYER = 0.15
local function Soft(c, deep)
    local r, g, b = c[1], c[2], c[3]
    local high, low = math.max(r, g, b), math.min(r, g, b)
    local strong = high > 0 and (high - low) / high or 0
    local k = high > 0 and math.min(1, (0.82 + (deep - 0.82) * strong) / high) or 1
    local grey = (r * 0.3 + g * 0.59 + b * 0.11) * GREYER
    return (r * (1 - GREYER) + grey) * k, (g * (1 - GREYER) + grey) * k, (b * (1 - GREYER) + grey) * k
end

local function Colour(c)
    if type(c) ~= "table" then return nil end
    local r, g, b = ns.Public(c.r, "number"), ns.Public(c.g, "number"), ns.Public(c.b, "number")
    return r and g and b and { r, g, b } or nil
end

-- My guild's tabard: { emblem, cloth, edge, ink (colours), style }, or nil (no guild, or no tabard designed).
-- Kept until the game says the tabard or my guild changed; "none" is asked again, as it may not be in yet.
-- T.test (the developer console's randomiser) stands in for it, and may name a faction too.
local mine
function T.Mine()
    if T.test then return T.test end
    if mine then return mine end
    local ask = C_GuildInfo and C_GuildInfo.GetGuildTabardInfo
    if not ask or not ns.Guild.name then return nil end
    local ok, info = pcall(ask, "player")
    if not ok or type(info) ~= "table" then return nil end
    local emblem = ns.Public(info.emblemStyle, "number")
    local cloth, edge, ink = Colour(info.backgroundColor), Colour(info.borderColor), Colour(info.emblemColor)
    if not (emblem and emblem >= 0 and cloth and edge and ink and ns.Public(info.emblemFileID)) then return nil end
    mine = { emblem = emblem, cloth = cloth, edge = edge, ink = ink, style = EdgeStyle() }
    return mine
end

-- My side, for the swords and the colour behind the banner (the randomiser's while it's on).
function T.Faction()
    return T.test and T.test.faction or UnitFactionGroup and UnitFactionGroup("player") or nil
end

-- No tabard: gold-edged cloth in the side's colour with the side's own symbol, from the game's countdown art.
-- The Horde's symbol is red, so on the red cloth it's drawn dark.
local PLAIN = {
    Horde = { sign = "Interface\\Timer\\Horde-Logo", cloth = { 0.68, 0.05, 0.04 }, edge = { 0.98, 0.8, 0.19 }, ink = { 0.07, 0.03, 0.03 },
              style = 0, faction = "Horde" },
    Alliance = { sign = "Interface\\Timer\\Alliance-Logo", cloth = { 0.07, 0.2, 0.55 }, edge = { 0.98, 0.8, 0.19 }, ink = { 1, 1, 1 },
                 style = 0, faction = "Alliance" },
}
T.PLAIN = PLAIN
-- What to draw: my guild's tabard, else the plain banner of my side; nil on neither side.
function T.Shown() return T.Mine() or PLAIN[T.Faction() or ""] end

-- Everything drawn from the tabard, redrawn when it changes (or first comes in, some time after log-in).
local drawn, shown = {}, nil
function T.Check()
    local g = T.Shown()
    if g == shown then return end
    shown = g
    for _, d in ipairs(drawn) do d.Refresh() end
end

local function Changed()
    mine = nil
    T.Check()
    UI.Dirty()
end
ns.Listen("ROSTER", T.Check)
ns.OnEvent("GUILDTABARD_UPDATE", Changed)
ns.OnEvent("PLAYER_GUILD_UPDATE", Changed)

local function EmblemAt(n)
    local col, row = n % COLUMNS, math.floor(n / COLUMNS)
    return col / COLUMNS, (col + 1) / COLUMNS, row / COLUMNS, (row + 1) / COLUMNS
end
-- The emblem in w by h, or the plain banner's symbol (a square: its art is 256, with empty edges).
local SIGN, SIGN_L, SIGN_R = 256, 24, 232
local function DrawEmblem(t, g, w, h, sign)
    if g.sign then
        t:SetTexture(g.sign)
        t:SetTexCoord(SIGN_L / SIGN, SIGN_R / SIGN, SIGN_L / SIGN, SIGN_R / SIGN)
        t:SetSize(sign, sign)
        t:SetVertexColor(g.ink[1], g.ink[2], g.ink[3])
    else
        t:SetTexture(EMBLEMS)
        t:SetTexCoord(EmblemAt(g.emblem))
        t:SetSize(w, h)
        t:SetVertexColor(Soft(g.ink, 0.72))
    end
end

-- A banner `scale` times its art's size, hanging with the top of its cloth at x, y (its middle) from the
-- parent's top left. b.Refresh() draws my guild's (or the plain one); it returns false, and hides itself, for neither side.
-- instead (optional): the crest texture that shows then.
function T.Make(parent, x, y, scale, instead)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(W * scale, H * scale)
    b:SetPoint("TOP", parent, "TOPLEFT", x, y + 3 * scale)
    local function Tex(layer, w, h, dy)
        local t = b:CreateTexture(nil, "ARTWORK", nil, layer)
        t:SetSize(w * scale, h * scale)
        t:SetPoint("CENTER", b, "TOP", 0, dy * scale)
        return t
    end
    b.cloth = Tex(0, W, H, -H / 2)
    b.cloth:SetAtlas("communities-guildbanner-background")
    b.edge = Tex(1, W, H, -H / 2)
    b.emblem = Tex(2, 44, 50, -33.5)
    -- the strip along the top: a dark line round it, the edge's colour, a lighter middle
    b.strip = Tex(3, 56, 5, -5)
    b.strip:SetColorTexture(0, 0, 0, 0.8)
    b.bar = Tex(4, 55, 3.6, -5)
    b.shine = Tex(5, 55, 1.2, -4.6)
    b.swords = Tex(6, 54, 54, 4)

    function b.Refresh()
        local g = T.Shown()
        b:SetShown(g ~= nil)
        if instead then instead:SetAlpha(g and 0 or 1) end
        if not g then return false end
        b.cloth:SetVertexColor(Soft(g.cloth, 0.5))
        b.edge:SetTexture(MEDIA .. g.style)
        b.edge:SetVertexColor(Soft(g.edge, 0.62))
        DrawEmblem(b.emblem, g, 44 * scale, 50 * scale, 36 * scale)
        local red, green, blue = Soft(g.edge, 0.62)
        b.bar:SetColorTexture(red * 0.75, green * 0.75, blue * 0.75, 1)
        b.shine:SetColorTexture(red, green, blue, 1)
        b.swords:SetAtlas(T.Faction() == "Alliance" and "allianceemblem" or "hordeemblem")
        return true
    end
    drawn[#drawn + 1] = b
    b.Refresh()
    return b
end

-- The small one, for icons: the game's own guild window art, drawn over `crest`, a texture of ours that's
-- already in place and shows when there's nothing to draw. size: how wide it is. layer, sub: the crest's own.
-- look: nil, a circle with the tabard's edge round it; "glow", a circle in a soft gold glow; "plain", a circle
-- for something that has its own ring; "square", cloth right to the sides. Only the first has the edge: beside
-- another ring or frame it was one ring too many, and the emblem too small.
-- b.Set(on, size) turns it off (the crest shows again) or resizes it. b.wide, b.high: another size for the cloth.
local ROUND = "Interface\\GuildFrame\\GuildFrame"
function T.Round(parent, crest, size, look, layer, sub)
    local b, on = {}, true
    layer, sub = layer or "ARTWORK", math.min(sub or 0, 3)
    local function Tex(add)
        local t = parent:CreateTexture(nil, layer, nil, sub + add)
        t:SetPoint("CENTER", crest, "CENTER")
        return t
    end
    if look == "glow" then
        b.glow = Tex(1)
        b.glow:SetTexture(MEDIA .. "glow")
    end
    b.cloth, b.emblem, b.edge = Tex(2), Tex(3), Tex(4)
    b.cloth:SetTexture(ROUND)
    if look == "square" then            -- from the middle of the circle, where it's all cloth
        b.cloth:SetTexCoord(0.6416, 0.6826, 0.6387, 0.7207)
    else
        b.cloth:SetTexCoord(0.63183594, 0.69238281, 0.61914063, 0.74023438)
    end
    b.edge:SetTexture(ROUND)
    b.edge:SetTexCoord(0.63183594, 0.69238281, 0.74414063, 0.86523438)

    function b.Refresh()
        local g = on and T.Shown() or nil
        crest:SetAlpha(g and 0 or 1)
        for _, k in ipairs({ "glow", "cloth", "emblem", "edge" }) do if b[k] then b[k]:SetShown(g ~= nil) end end
        if look then b.edge:Hide() end
        if not g then return end
        if b.glow then b.glow:SetSize(size * 64 / 50, size * 64 / 50) end
        b.cloth:SetSize(b.wide or size, b.high or size)
        b.edge:SetSize(size, size)
        local big = look and 1 or 0.78
        DrawEmblem(b.emblem, g, size * big, size * big * 8 / 7, size * big * 0.78)
        b.cloth:SetVertexColor(Soft(g.cloth, 0.5))
        b.edge:SetVertexColor(Soft(g.edge, 0.62))
    end
    function b.Set(want, wide)
        on, size = want, wide or size
        b.Refresh()
    end
    drawn[#drawn + 1] = b
    b.Refresh()
    return b
end

-- The emblem for a line of text, `height` tall (0: as tall as the text), or `icon` for neither side. In
-- its own colour, or if that's too dark to see on the chat's background, the tabard's brightest one, lightened.
local TEXT_LIGHT, TOO_DARK = 0.5, 0.35
local TRIM = 5              -- pixels of empty edge cut off each side of the emblem's 64
local markFor, markInk
function T.TextMark(icon, height)
    local g = T.Shown()
    if not g then return "|T" .. icon .. ":" .. height .. "|t" end
    if g.sign then          -- in its own colours: chat is dark, the banner's cloth isn't behind it
        return string.format("|T%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d|t", g.sign, height, height, SIGN, SIGN, SIGN_L, SIGN_R, SIGN_L, SIGN_R)
    end
    if markFor ~= g then
        local best, light = nil, -1
        for _, c in ipairs({ g.ink, g.edge, g.cloth }) do
            local l = c[1] * 0.3 + c[2] * 0.59 + c[3] * 0.11
            if light < TOO_DARK and l > light then best, light = c, l end
        end
        local lift = math.max(0, (TEXT_LIGHT - light) / (1 - light))
        markInk = {}
        for i = 1, 3 do markInk[i] = math.floor((best[i] + (1 - best[i]) * lift) * 255 + 0.5) end
        markFor = g
    end
    local col, row = g.emblem % COLUMNS, math.floor(g.emblem / COLUMNS)
    return string.format("|T%s:%d:%d:0:0:1024:1024:%d:%d:%d:%d:%d:%d:%d|t", EMBLEMS, height, height,
        col * 64 + TRIM, col * 64 + 64 - TRIM, row * 64 + TRIM, row * 64 + 64 - TRIM, markInk[1], markInk[2], markInk[3])
end
