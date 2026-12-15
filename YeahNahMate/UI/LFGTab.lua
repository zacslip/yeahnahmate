-- A Yeah Nah Mate tab on Blizzard's Looking For Group window (15 Dec, private/PLAN_groupfinder.md): a round side
-- tab under theirs (Listing, Browsing, Who), in their look, with a badge counting the guild's open dungeon
-- groups at my level; hover lists them. Step 1 of the plan: clicking opens our Dungeons tab (step 2 lays our
-- own panel over their window instead).
--
-- Checked on Forever (/ynmdev LFG window, 15 Dec): the window is LFGParentFrame (Blizzard_GroupFinder_VanillaStyle,
-- loaded on demand), NOT protected, side tabs 55x54 just past its right edge. As with the profession tab,
-- nothing of theirs is changed, hooked or switched: our tab is our own frame, a child of their window so it
-- shows and hides with it, placed by reading where their tabs are, their tab's textures copied by reading.
-- Another addon's tab in the same column is seen, so ours goes under it, never on it.
local ADDON, ns = ...
local L = ns.L
local UI = ns.UI

local LT = {}
ns.LFGTab = LT

local TAB_GAP = 2                  -- their tabs: 54 high, 56-58 apart
local TAB_ICON = "Interface\\AddOns\\YeahNahMate\\Media\\crestglow"
local TAB_ICON_SIZE = 54
local TAB_ICON_X, TAB_ICON_Y = -5, 0        -- as on the profession tab (his call there, 13 Dec)
local TIP_MAX = 8                  -- groups listed in the tooltip
local tab

local function Win() return type(LFGParentFrame) == "table" and LFGParentFrame or nil end

local function Call(obj, method, ...)
    local fn = type(obj) == "table" and obj[method]
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e = pcall(fn, obj, ...)
    if not ok then return nil end
    return a, b, c, d, e
end
local function Num(f, method)
    local v = Call(f, method)
    return ns.Public(v, "number")
end
local function FirstName(name) return (name or ""):match("^%S+") or name end

---------------------------------------------------------------------------------------------------
-- What the badge counts: open guild groups at my level (not my own), the same number as on Home.

-- { count, groups = { at my level, not mine }, others = how many more at other levels }
function LT.Counts()
    local D = ns.Dungeons
    local c = { count = 0, groups = {}, others = 0 }
    for _, g in ipairs(D.Groups()) do
        if not g.mine then
            if D.AtMyLevel(g.d) then
                c.count = c.count + 1
                c.groups[#c.groups + 1] = g
            else
                c.others = c.others + 1
            end
        end
    end
    return c
end

-- "1 tank, 2 healers" from a group's open places (w*: what the leader still wants, as sent).
local function Wanted(g)
    local parts = {}
    for _, r in ipairs({ { "wt", L.LFGTAB_TANK, L.LFGTAB_TANKS }, { "wh", L.LFGTAB_HEALER, L.LFGTAB_HEALERS },
        { "wd", L.LFGTAB_DPS, L.LFGTAB_DPS } }) do
        local n = tonumber(g[r[1]]) or 0
        if n > 0 then parts[#parts + 1] = n .. " " .. (n == 1 and r[2] or r[3]) end
    end
    return #parts > 0 and table.concat(parts, ", ") or L.LFGTAB_FULL
end

---------------------------------------------------------------------------------------------------
-- The tab

local function ColumnTabs(win)
    local list = {}
    for _, k in ipairs({ "ListingTab", "BrowsingTab", "WhoListingTab" }) do
        local t = rawget(win, k)
        if type(t) == "table" then list[#list + 1] = t end
    end
    -- Others in the same column (another addon's tab): children lined up with the first, same width.
    local first = list[1]
    local left, width = Num(first, "GetLeft"), Num(first, "GetWidth")
    if left and width and type(win.GetChildren) == "function" then
        local known = {}
        for _, t in ipairs(list) do known[t] = true end
        local ok, kids = pcall(function() return { win:GetChildren() } end)
        for _, k in ipairs(ok and kids or {}) do
            if k ~= tab and not known[k] then
                local l, w = Num(k, "GetLeft"), Num(k, "GetWidth")
                if l and w and math.abs(l - left) < 4 and math.abs(w - width) < 4 then list[#list + 1] = k end
            end
        end
    end
    return list
end
LT.ColumnTabs = ColumnTabs

-- Under the lowest shown tab in their column (theirs or another addon's).
local function Place()
    local win = Win()
    if not (win and tab) then return end
    local wl, wt = Num(win, "GetLeft"), Num(win, "GetTop")
    local lowest, x
    for _, t in ipairs(ColumnTabs(win)) do
        if Call(t, "IsShown") then
            local b, l = Num(t, "GetBottom"), Num(t, "GetLeft")
            if b and (not lowest or b < lowest) then lowest, x = b, l end
        end
    end
    tab:ClearAllPoints()
    if lowest and wl and wt then
        tab:SetPoint("TOPLEFT", win, "TOPLEFT", x - wl, -(wt - lowest + TAB_GAP))
    else
        tab:SetPoint("TOPLEFT", win, "TOPRIGHT", -1, -59 - 3 * 57)
    end
end
LT.Place = Place

local function Badge()
    if not tab then return end
    ns.ProfTab.SetBadge(tab.badge, LT.Counts().count, ns.ProfTab.GOLD_BG)
end
LT.Badge = Badge

local function TabTip(self)
    if not GameTooltip then return end
    local c = LT.Counts()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.LFGTAB_TITLE)
    if c.count == 0 then
        GameTooltip:AddLine(L.LFGTAB_TIP_NONE, 0.62, 0.62, 0.62)
    else
        GameTooltip:AddLine(string.format(c.count == 1 and L.LFGTAB_TIP_OPEN_1 or L.LFGTAB_TIP_OPEN, c.count), 1, 1, 1)
        for i, g in ipairs(c.groups) do
            if i > TIP_MAX then
                GameTooltip:AddLine(string.format(L.LFGTAB_TIP_MORE, #c.groups - TIP_MAX), 0.62, 0.62, 0.62)
                break
            end
            GameTooltip:AddDoubleLine(ns.Dungeons.Name(g.d) .. "  |cffbbbbbb" .. FirstName(g.owner) .. "|r", Wanted(g),
                1, 0.82, 0, 0.85, 0.85, 0.85)
        end
    end
    if c.others > 0 then
        GameTooltip:AddLine(string.format(c.others == 1 and L.LFGTAB_TIP_OTHERS_1 or L.LFGTAB_TIP_OTHERS, c.others), 0.62, 0.62, 0.62)
    end
    GameTooltip:AddLine(L.LFGTAB_TIP_CLICK, 0.62, 0.62, 0.62)
    GameTooltip:Show()
end

local function MakeTab(win)
    local PT = ns.ProfTab
    tab = CreateFrame("Button", nil, win)
    local ref = rawget(win, "WhoListingTab") or rawget(win, "BrowsingTab") or rawget(win, "ListingTab")
    tab:SetSize(Num(ref, "GetWidth") or 55, Num(ref, "GetHeight") or 54)
    -- Every texture of their tab, in their look (background, rim, highlight), except the icon (ours) and
    -- the "picked" look (shown only while our panel is open, step 2).
    local icon, selected
    local ok, regions = pcall(function() return { ref:GetRegions() } end)
    for _, rg in ipairs(ok and type(ref) == "table" and regions or {}) do
        if Call(rg, "GetObjectType") == "Texture" and rg ~= ref.Mask then
            local layer, sub = Call(rg, "GetDrawLayer")
            local t = tab:CreateTexture(nil, layer or "ARTWORK", nil, ns.Public(sub, "number"))
            if rg == ref.Icon then
                t:SetTexture(TAB_ICON)
                t:SetSize(TAB_ICON_SIZE, TAB_ICON_SIZE)
                t:SetPoint("CENTER", TAB_ICON_X, TAB_ICON_Y)
                icon = t
            elseif PT.CopyTexture(rg, t) then
                PT.CopyPoints(rg, t, ref, tab)
                if rg == ref.SelectedTexture then selected = t
                elseif not Call(rg, "IsShown") then t:Hide() end
            else
                t:Hide()
            end
        end
    end
    if not icon then
        icon = tab:CreateTexture(nil, "ARTWORK")
        icon:SetTexture(TAB_ICON)
        icon:SetPoint("CENTER", TAB_ICON_X, TAB_ICON_Y)
        icon:SetSize(TAB_ICON_SIZE, TAB_ICON_SIZE)
        local bg = tab:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.1, 0.1, 0.1, 0.9)
        local hl = tab:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.15)
    end
    if not selected then
        selected = tab:CreateTexture(nil, "OVERLAY")
        selected:SetAllPoints()
        selected:SetColorTexture(1, 0.82, 0, 0.25)
    end
    tab.icon, tab.selected = icon, selected
    tab.selected:Hide()
    tab.badge = PT.MakeBadge(tab, 32)
    tab.badge:SetPoint("TOPRIGHT", 6, 6)
    tab.badge:SetFrameLevel((tab:GetFrameLevel() or 1) + 10)

    tab:SetScript("OnClick", function() UI.Open("dungeons") end)
    tab:SetScript("OnEnter", TabTip)
    tab:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    tab:SetScript("OnShow", function() Place(); Badge(); C_Timer.After(0.2, Place) end)
    -- Another addon's tab may arrive late: look again now and then.
    local since = 0
    tab:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since >= 1 then since = 0; Place() end
    end)
    Place()
    Badge()
end

---------------------------------------------------------------------------------------------------
-- Made once their window exists (it loads on demand), never in a fight.

local function Make()
    if tab then return true end
    local win = Win()
    if not win then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    MakeTab(win)
    return true
end
LT.Make = Make
function LT.Tab() return tab end

ns.OnEvent("ADDON_LOADED", function(name) if name == "Blizzard_GroupFinder_VanillaStyle" then Make() end end)
ns.Listen("LOGIN", function() Make() end)
ns.OnEvent("PLAYER_REGEN_ENABLED", function() if not tab and Win() then Make() end end)
ns.OnEvent("PLAYER_LEVEL_UP", function() C_Timer.After(1, Badge) end)
ns.Listen("DUNGEONS", function() Badge() end)
