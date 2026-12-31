-- A Yeah Nah Mate tab on Blizzard's profession window (13 Dec, private/PLAN_profwindow.md): a round side
-- tab under theirs, in their look, with a count badge (requests you can make: green when you have the
-- materials for at least one, yellow when you're short). Clicking it lays our guild requests panel over
-- the window's content: requests grouped under profession headers like their recipe list, the picked one
-- on the right with its materials, and a way back to the addon.
--
-- Checked on Forever (/ynmdev Prof window, 13 Dec): the window is ProfessionsFrame and it's PROTECTED,
-- so nothing of theirs is changed, hooked or switched: our tab and panel are our own frames, children of
-- their window so they show and hide with it, placed by reading where their tabs are. Their tabs'
-- textures, their list's header and row look are read and copied onto our own frames. Another addon's
-- tab in the same column (the Forever Recipe Book's) is seen, so ours goes under it, never on it.
-- Clicking one of their tabs (mouse down over it) closes our panel.
local ADDON, ns = ...
local L = ns.L
local UI = ns.UI

local PT = {}
ns.ProfTab = PT

local TAB_GAP = 2                  -- their tabs: 55 high, 57 apart
local ROW_H, HEAD_H = 20, 25       -- their recipe rows and headers
local LIST_W = 290
local tab, panel                   -- ours, made once their window exists

local function Win() return type(ProfessionsFrame) == "table" and ProfessionsFrame or nil end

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
-- Copying their look onto our frames (reads only)

-- One texture of theirs onto one of ours: atlas or file, coordinates, colour, size. False if there's
-- nothing to copy or the game refuses it (27 Dec: a texture ID over 2^31 is an "integer overflow" error).
local function CopyTexture(from, to)
    if type(from) ~= "table" or not to then return false end
    local atlas = ns.Public(Call(from, "GetAtlas"), "string")
    if atlas and atlas ~= "" then
        if not pcall(to.SetAtlas, to, atlas) then return false end
    else
        local file = Call(from, "GetTexture")
        if file == nil then return false end
        if not pcall(to.SetTexture, to, file) then return false end
        local a, b, c, d, e = Call(from, "GetTexCoord")
        if type(a) == "number" then pcall(to.SetTexCoord, to, a, b, c, d, e) end
    end
    local r, g, b, a = Call(from, "GetVertexColor")
    if type(r) == "number" then to:SetVertexColor(r, g, b, a or 1) end
    local alpha = Num(from, "GetAlpha")
    if alpha then to:SetAlpha(alpha) end
    local blend = ns.Public(Call(from, "GetBlendMode"), "string")
    if blend then pcall(to.SetBlendMode, to, blend) end
    return true
end

-- Their texture's anchors, moved from their frame (src) to ours (dst). Anchors to anything else
-- of theirs fall back to filling ours.
local function CopyPoints(from, to, src, dst)
    local n = Num(from, "GetNumPoints") or 0
    to:ClearAllPoints()
    local placed = false
    for i = 1, n do
        local p, rel, rp, x, y = Call(from, "GetPoint", i)
        if type(p) == "string" and (rel == nil or rel == src) then
            to:SetPoint(p, dst, rp or p, x or 0, y or 0)
            placed = true
        end
    end
    if not placed then to:SetAllPoints(dst) end
    local w, h = Num(from, "GetWidth"), Num(from, "GetHeight")
    if w and h and n < 2 then to:SetSize(w, h) end
end

-- The guild's tabard as one of our side tabs' icon: the cloth fills the tab and is cut to its shape by the game's
-- own mask, like the icons on their tabs. Without the mask it's a square inside the tab's frame.
local function TabardIcon(btn, ref, icon, layer, sub)
    local b = UI.Tabard.Round(btn, icon, 44, "square", layer, sub)
    local atlas = ns.Public(Call(ref and ref.Mask, "GetAtlas"), "string")
    if not (atlas and atlas ~= "" and btn.CreateMaskTexture) then return b end
    local ok = pcall(function()
        local mask = btn:CreateMaskTexture()
        mask:SetAtlas(atlas)
        CopyPoints(ref.Mask, mask, ref, btn)
        b.cloth:AddMaskTexture(mask)
    end)
    if ok then
        b.wide, b.high = Num(ref.Mask, "GetWidth") or 55, Num(ref.Mask, "GetHeight") or 60
        b.cloth:ClearAllPoints()
        b.cloth:SetPoint("CENTER", btn, "CENTER")
        b.Refresh()
    end
    return b
end

-- Every shown texture of their frame, copied onto ours (same layers). Returns how many.
local function CopyLook(src, dst)
    if type(src) ~= "table" or type(src.GetRegions) ~= "function" then return 0 end
    local ok, regions = pcall(function() return { src:GetRegions() } end)
    if not ok then return 0 end
    local n = 0
    for _, rg in ipairs(regions) do
        if Call(rg, "GetObjectType") == "Texture" and Call(rg, "IsShown") then
            local layer, sub = Call(rg, "GetDrawLayer")
            local t = dst:CreateTexture(nil, layer or "BACKGROUND", nil, ns.Public(sub, "number"))
            if CopyTexture(rg, t) then
                CopyPoints(rg, t, src, dst)
                n = n + 1
            else
                t:Hide()
            end
        end
    end
    return n
end

---------------------------------------------------------------------------------------------------
-- What the badge counts

-- My recipes: id -> profession, lower-case name -> id (rebuilt when my lists change).
local mineById, mineByName
ns.Listen("PROFS", function() mineById, mineByName = nil, nil end)
local function Mine()
    if not mineById then
        mineById, mineByName = {}, {}
        for line, d in pairs(ns.Prof.MyData().profs or {}) do
            for _, id in ipairs(d.i or {}) do
                mineById[id] = line
                local n = ns.Prof.RecipeName(id)
                if n then mineByName[strlower(n)] = id end
            end
        end
    end
    return mineById, mineByName
end

-- My recipe for a request (its own recipe, or mine with exactly its item's name) and its profession.
function PT.MyRecipe(r)
    local byId, byName = Mine()
    if r.rid and byId[r.rid] then return r.rid, byId[r.rid] end
    local id = byName[strlower(ns.Requests.ItemName(r))]
    if id then return id, byId[id] end
    return nil
end
function PT.LineOf(r)
    local line = ns.Requests.Line(r)
    if line then return line end
    local _, mine = PT.MyRecipe(r)
    return mine
end

-- Do I have the materials for this request (all of it: n of the item)? true / false / nil (not known).
function PT.HaveMats(r)
    local rid = PT.MyRecipe(r) or r.rid
    local mats = rid and ns.Prof.Materials(rid)
    if not mats then return nil end
    for _, m in ipairs(mats) do
        if ns.Prof.Carried(m.id) < m.n * (r.n or 1) then return false end
    end
    return true
end

-- The numbers on the tabs and beside recipes count items, not requests (10 bandages count 10):
--   total, requests   every open request in the guild (items, requests)
--   can, ready        items in others' requests I can make; of those, ones I have the materials for
--   lines[line]       { n = items I can make in that profession, ready = true if any has materials }
--   recipes[id]       items asked for that my recipe makes
--   open[line]        { requests, items } every open request in that profession (the overview page)
function PT.Counts()
    local c = { total = 0, requests = 0, can = 0, ready = 0, lines = {}, recipes = {}, open = {} }
    for _, r in ipairs(ns.Requests.List()) do
        local n = r.n or 1
        c.total, c.requests = c.total + n, c.requests + 1
        local pl = PT.LineOf(r)
        if pl then
            local o = c.open[pl] or { requests = 0, items = 0 }
            o.requests, o.items = o.requests + 1, o.items + n
            c.open[pl] = o
        end
        if r.owner ~= ns.me then
            local id, line = PT.MyRecipe(r)
            if id then
                local have = PT.HaveMats(r)
                c.can = c.can + n
                if have then c.ready = c.ready + n end
                local l = c.lines[line] or { n = 0 }
                l.n = l.n + n
                if have then l.ready = true end
                c.lines[line] = l
                c.recipes[id] = (c.recipes[id] or 0) + n
            end
        end
    end
    return c
end

-- A round badge with a number, twice the size of the game's small ones.
local GREEN_BG, YELLOW_BG, GOLD_BG = { 0.15, 0.7, 0.15 }, { 0.85, 0.7, 0.1 }, { 0.75, 0.2, 0.15 }
local function MakeBadge(parent, size)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(size, size)
    b.bg = b:CreateTexture(nil, "ARTWORK")
    b.bg:SetAllPoints()
    b.bg:SetTexture("Interface\\COMMON\\Indicator-Gray")
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    pcall(b.text.SetFont, b.text, STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", math.floor(size * 0.55), "OUTLINE")
    b.text:SetPoint("CENTER", 0, 0)
    b:Hide()
    return b
end
local function SetBadge(b, n, colour)
    b:SetShown(n > 0)
    b.text:SetText(n > 0 and tostring(n) or "")
    b.bg:SetVertexColor(colour[1], colour[2], colour[3], 1)
end
PT.GREEN_BG, PT.YELLOW_BG = GREEN_BG, YELLOW_BG
-- Shared with the Looking For Group tab (UI/LFGTab.lua): copying their look, our badges.
PT.TabardIcon = TabardIcon
PT.CopyTexture, PT.CopyPoints, PT.MakeBadge, PT.SetBadge, PT.GOLD_BG = CopyTexture, CopyPoints, MakeBadge, SetBadge, GOLD_BG

---------------------------------------------------------------------------------------------------
-- The tab

local function ColumnTabs(win)
    local list = {}
    if type(win.ProfessionsOverviewTab) == "table" then list[#list + 1] = win.ProfessionsOverviewTab end
    for i = 1, 12 do
        local t = win["Professions" .. i .. "Tab"]
        if type(t) == "table" then list[#list + 1] = t end
    end
    -- Others in the same column (another addon's tab): shown children lined up with the first, same width.
    local first = list[1]
    local left, width = Num(first, "GetLeft"), Num(first, "GetWidth")
    if left and width and type(win.GetChildren) == "function" then
        local known = {}
        for _, t in ipairs(list) do known[t] = true end
        local ok, kids = pcall(function() return { win:GetChildren() } end)
        for _, k in ipairs(ok and kids or {}) do
            if k ~= tab and k ~= panel and not known[k] then
                local l, w = Num(k, "GetLeft"), Num(k, "GetWidth")
                if l and w and math.abs(l - left) < 4 and math.abs(w - width) < 4 then list[#list + 1] = k end
            end
        end
    end
    return list
end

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
        tab:SetPoint("TOPLEFT", win, "TOPRIGHT", -1, -60 - 8 * 57)
    end
end
PT.Place = Place

-- Their profession tabs: which profession each is. The tab may carry its skill line; else its icon is
-- matched with the game's list of my professions (GetProfessions / GetProfessionInfo).
local lineByIcon
local function TabLine(t)
    for _, k in ipairs({ "professionID", "skillLineID", "tradeSkillID", "skillLine" }) do
        local v = ns.Public(type(t) == "table" and t[k], "number")
        if v then return v end
    end
    if not lineByIcon then
        lineByIcon = {}
        if GetProfessions and GetProfessionInfo then
            local list = { pcall(GetProfessions) }
            for i = 2, #list do
                local idx = list[i]
                if type(idx) == "number" then
                    local ok, _, icon, _, _, _, _, line = pcall(GetProfessionInfo, idx)
                    if ok and icon and type(line) == "number" then lineByIcon[icon] = line end
                end
            end
        end
    end
    local icon = Call(t and t.Icon, "GetTexture")
    return icon and lineByIcon[icon] or nil
end
ns.OnEvent("SKILL_LINES_CHANGED", function() lineByIcon = nil end)

local counts, countsAt = nil, -10
local function Counted()
    if not counts or GetTime() - countsAt > 2 then counts, countsAt = PT.Counts(), GetTime() end
    return counts
end
local function Stale() counts = nil end

-- Badges on their tabs (our own frames, anchored to theirs): items I can make in that profession.
local theirBadges = {}
local function TheirBadges()
    local win = Win()
    if not win then return end
    local c = Counted()
    for i = 1, 12 do
        local t = win["Professions" .. i .. "Tab"]
        if type(t) == "table" then
            local b = theirBadges[t]
            if not b then
                b = MakeBadge(tab, 32)
                b:ClearAllPoints()
                b:SetPoint("TOPRIGHT", t, "TOPRIGHT", 6, 6)
                theirBadges[t] = b
            end
            b:SetFrameLevel((Num(t, "GetFrameLevel") or 1) + 10)
            local line = Call(t, "IsShown") and TabLine(t)
            local l = line and c.lines[line]
            SetBadge(b, l and l.n or 0, (l and l.ready) and GREEN_BG or YELLOW_BG)
        end
    end
end
PT.TheirBadges = TheirBadges
-- For the dev console: which profession each of their tabs was matched to.
function PT.TabReport()
    local win = Win()
    if not win then return "no profession window yet" end
    local out = {}
    for i = 1, 12 do
        local t = win["Professions" .. i .. "Tab"]
        if type(t) == "table" and Call(t, "IsShown") then
            local line = TabLine(t)
            out[#out + 1] = i .. "=" .. (line and ns.Prof.LineName(line) or "?")
        end
    end
    return #out > 0 and table.concat(out, ", ") or "no tabs shown"
end
function PT.TheirBadge(t) return theirBadges[t] end

local function Badge()
    if not tab then return end
    Stale()
    SetBadge(tab.badge, Counted().total, GOLD_BG)
    TheirBadges()
end
PT.Badge = Badge

local function TabTip(self)
    if not GameTooltip then return end
    local c = Counted()
    local open, can, ready = c.total, c.can, c.ready
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.PROFTAB_TITLE)
    GameTooltip:AddLine(string.format(L.PROFTAB_TIP_OPEN, open, c.requests), 1, 1, 1)
    if can > 0 then
        GameTooltip:AddLine(string.format(L.PROFTAB_TIP_CAN, can), 1, 0.82, 0)
        if ready > 0 then GameTooltip:AddLine(string.format(L.PROFTAB_TIP_READY, ready), 0.25, 1, 0.25) end
        if can - ready > 0 then GameTooltip:AddLine(string.format(L.PROFTAB_TIP_SHORT, can - ready), 1, 0.82, 0.1) end
    else
        GameTooltip:AddLine(L.PROFTAB_TIP_NONE, 0.62, 0.62, 0.62)
    end
    GameTooltip:AddLine(L.PROFTAB_TIP_CLICK, 0.62, 0.62, 0.62)
    GameTooltip:Show()
end

-- Our icon: the guild crest with a soft gold glow round it (Media/crestglow.tga, tools/art/make_crest.py),
-- filling the tab, not cut round like theirs so the glow shows.
local ROW_ICON = "Interface\\AddOns\\YeahNahMate\\Media\\crestowl"   -- the owl alone, centred
local TAB_ICON = "Interface\\AddOns\\YeahNahMate\\Media\\crestglow"
local TAB_ICON_SIZE = 54
local TAB_ICON_X, TAB_ICON_Y = -5, 0        -- 5 left of centre (his call, 13 Dec)

local function MakeTab(win)
    tab = CreateFrame("Button", nil, win)
    local ref = win.ProfessionsOverviewTab or win.Professions1Tab
    tab:SetSize(Num(ref, "GetWidth") or 55, Num(ref, "GetHeight") or 55)
    -- Every texture of their tab, in their look (the background, the gold rim and glow, the highlight),
    -- except the icon (ours) and the "picked" look (shown only while our panel is open).
    local icon, selected
    local copied = 0
    local ok, regions = pcall(function() return { ref:GetRegions() } end)
    for _, rg in ipairs(ok and regions or {}) do
        local kind = Call(rg, "GetObjectType")
        if kind == "Texture" and rg ~= ref.Mask then
            local layer, sub = Call(rg, "GetDrawLayer")
            local t = tab:CreateTexture(nil, layer or "ARTWORK", nil, ns.Public(sub, "number"))
            if rg == ref.Icon then
                t:SetTexture(TAB_ICON)
                t:SetSize(TAB_ICON_SIZE, TAB_ICON_SIZE)
                t:SetPoint("CENTER", TAB_ICON_X, TAB_ICON_Y)
                icon = t
                TabardIcon(tab, ref, t, layer, ns.Public(sub, "number"))
            elseif CopyTexture(rg, t) then
                copied = copied + 1
                CopyPoints(rg, t, ref, tab)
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
        TabardIcon(tab, ref, icon)
    end
    if copied == 0 then                  -- none of their look: a plain one
        local bg = tab:CreateTexture(nil, "BACKGROUND")
        tab.plain = bg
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
    -- The badge: every item asked for in the guild's open requests, top right.
    tab.badge = MakeBadge(tab, 32)
    tab.badge:SetPoint("TOPRIGHT", 6, 6)
    tab.badge:SetFrameLevel((tab:GetFrameLevel() or 1) + 10)

    tab:SetScript("OnClick", function() PT.Toggle() end)
    tab:SetScript("OnEnter", TabTip)
    tab:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    tab:SetScript("OnShow", function() Place(); Badge(); C_Timer.After(0.2, Place) end)
    tab:SetScript("OnHide", function() if panel then panel:Hide() end end)
    -- Their tabs come and go with professions, and another addon's tab may arrive late: look again now and then.
    local since = 0
    local quick = 0
    tab:SetScript("OnUpdate", function(_, elapsed)
        since, quick = since + elapsed, quick + elapsed
        if since >= 1 then since = 0; Place(); TheirBadges() end
        if quick >= 0.25 then quick = 0; PT.RowCounts(); PT.CardLines() end
    end)
    Place()
    Badge()
end

---------------------------------------------------------------------------------------------------
-- Beside their recipes: how many are asked for (our own labels laid over their rows, looked at four
-- times a second; nothing of theirs is hooked). Off with the tick box under our list.

local labels = {}
local function Counting() return ns.settings.profCounts ~= false end
function PT.RowCounts()
    local win = Win()
    local box = win and win.CraftingPage and win.CraftingPage.RecipeList and win.CraftingPage.RecipeList.ScrollBox
    local used = 0
    if box and Counting() and not (panel and panel:IsShown()) and Call(box, "IsVisible") and type(box.ForEachFrame) == "function" then
        local c = Counted()
        local top, bottom = Num(box, "GetTop"), Num(box, "GetBottom")
        pcall(box.ForEachFrame, box, function(row)
            local node = Call(row, "GetElementData")
            local data = node and Call(node, "GetData")
            local id = type(data) == "table" and data.recipeInfo and ns.Public(data.recipeInfo.recipeID, "number")
            local n = id and c.recipes[id]
            if not n then return end
            -- Only rows fully inside the list (a row scrolled half out would leave our label hanging).
            local rt, rb = Num(row, "GetTop"), Num(row, "GetBottom")
            if not (rt and rb and top and bottom) or rt > top + 1 or rb < bottom - 1 or not Call(row, "IsVisible") then return end
            used = used + 1
            local lb = labels[used]
            if not lb then
                lb = CreateFrame("Frame", nil, tab)
                lb:SetSize(60, 18)
                lb.text = lb:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                lb.text:SetPoint("RIGHT", 0, 0)
                labels[used] = lb
            end
            lb:ClearAllPoints()
            lb:SetPoint("RIGHT", row, "RIGHT", -4, 0)
            lb:SetFrameLevel((Num(row, "GetFrameLevel") or 1) + 5)
            lb.text:SetText(UI.Tabard.TextMark(ROW_ICON, 14) .. " " .. n)
            lb:Show()
        end)
    end
    for i = used + 1, #labels do labels[i]:Hide() end
    return used
end
function PT.Label(i) return labels[i] end

-- On their overview page (13 Dec): a line under each profession's bar with that profession's open
-- requests. Their cards carry skillLine (BookPage.ProfessionsContentFrame.PrimaryProfession1 etc., found
-- by the overview probe); our own text, laid over the card, nothing of theirs touched.
local cardLines = {}
function PT.CardLines()
    local win = Win()
    local bp = win and win.BookPage
    local holder = type(bp) == "table" and bp.ProfessionsContentFrame or nil
    if type(holder) ~= "table" then holder = nil end
    local used = 0
    if holder and Call(holder, "IsVisible") and not (panel and panel:IsShown()) and type(holder.GetChildren) == "function" then
        local c = Counted()
        local ok, cards = pcall(function() return { holder:GetChildren() } end)
        for _, card in ipairs(ok and cards or {}) do
            local line = type(card) == "table" and ns.Public(rawget(card, "skillLine"), "number")
            if line and Call(card, "IsVisible") then
                used = used + 1
                local cl = cardLines[used]
                if not cl then
                    cl = CreateFrame("Frame", nil, tab)
                    cl:SetSize(300, 32)
                    cl.text = cl:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                    cl.can = cl:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                    cardLines[used] = cl
                end
                cl:ClearAllPoints()
                cl.text:ClearAllPoints()
                cl.can:ClearAllPoints()
                local bar = card.StatusBar
                if type(bar) == "table" and Call(bar, "IsShown") then
                    cl:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 2, -8)        -- under the skill bar
                    cl.text:SetPoint("TOPLEFT", 0, 0)
                    cl.can:SetPoint("TOPLEFT", cl.text, "BOTTOMLEFT", 18, -4)   -- second line, under the words
                else
                    local name = card.ProfessionName
                    if type(name) ~= "table" then
                        for _, rg in ipairs({ Call(card, "GetRegions") }) do
                            if Call(rg, "GetObjectType") == "FontString" and Call(rg, "IsShown") then name = rg; break end
                        end
                    end
                    if type(name) == "table" then
                        cl:SetPoint("TOP", name, "BOTTOM", 0, -6)           -- a card with no bar: under its name
                    else
                        cl:SetPoint("TOP", card, "TOP", 0, -48)
                    end
                    cl.text:SetPoint("TOP", 0, 0)
                    cl.can:SetPoint("TOP", cl.text, "BOTTOM", 0, -4)
                end
                cl:SetFrameLevel((Num(card, "GetFrameLevel") or 1) + 10)
                local o = c.open[line]
                if o and o.requests > 0 then
                    local one = o.requests == 1
                    local words
                    if o.items > o.requests then
                        words = one and L.PROFTAB_CARD_ONE_ITEMS:format(o.items) or L.PROFTAB_CARD_ITEMS:format(o.requests, o.items)
                    else
                        words = one and L.PROFTAB_CARD_ONE or L.PROFTAB_CARD:format(o.requests)
                    end
                    -- What I can make of them (items, like the number on their tab): green with the
                    -- materials in my bags, yellow short.
                    local mine = c.lines[line]
                    cl.can:SetText((mine and mine.n > 0) and ((mine.ready and "|cff40ff40" or "|cffffd200")
                        .. L.PROFTAB_CARD_CAN:format(mine.n) .. "|r") or "")
                    cl.text:SetText(UI.Tabard.TextMark(ROW_ICON, 14) .. " " .. words)
                    cl.text:SetTextColor(1, 0.82, 0)
                else
                    cl.text:SetText(UI.Tabard.TextMark(ROW_ICON, 14) .. " " .. L.PROFTAB_CARD_NONE)
                    cl.can:SetText("")
                    cl.text:SetTextColor(0.6, 0.6, 0.6)
                end
                cl:Show()
            end
        end
    end
    for i = used + 1, #cardLines do cardLines[i]:Hide() end
    return used
end
function PT.CardLine(i) return cardLines[i] end

---------------------------------------------------------------------------------------------------
-- The panel

local function CurrentLine()
    local api = C_TradeSkillUI
    if not (api and api.GetBaseProfessionInfo) then return nil end
    local ok, info = pcall(api.GetBaseProfessionInfo)
    return ok and type(info) == "table" and ns.Public(info.professionID, "number") or nil
end

-- The requests in groups: the profession on show first, then mine, then the rest; requests with no
-- known profession last.
function PT.Groups()
    local by, order = {}, {}
    for _, r in ipairs(ns.Requests.List()) do
        local line = PT.LineOf(r) or 0
        if not by[line] then by[line] = {}; order[#order + 1] = line end
        table.insert(by[line], r)
    end
    local cur = CurrentLine()
    local mine = {}
    for line in pairs(ns.Prof.MyData().profs or {}) do mine[line] = true end
    local function Rank(line)
        if line == cur then return 0 end
        if line == 0 then return 3 end
        return mine[line] and 1 or 2
    end
    table.sort(order, function(a, b)
        local ra, rb = Rank(a), Rank(b)
        if ra ~= rb then return ra < rb end
        return ns.Prof.LineName(a) < ns.Prof.LineName(b)
    end)
    local out = {}
    for _, line in ipairs(order) do
        out[#out + 1] = { line = line, name = line == 0 and L.PROFTAB_OTHER or ns.Prof.LineName(line), list = by[line] }
    end
    return out
end

-- Their list's header and row look, copied once their list has rows to copy from.
local look = {}
local function FindLook()
    if look.head and look.row then return end
    local win = Win()
    local box = win and win.CraftingPage and win.CraftingPage.RecipeList and win.CraftingPage.RecipeList.ScrollBox
    if not (box and type(box.ForEachFrame) == "function") then return end
    pcall(box.ForEachFrame, box, function(row)
        local node = Call(row, "GetElementData")
        local data = node and Call(node, "GetData")
        if type(data) ~= "table" then return end
        if data.categoryInfo and not look.head then look.head = row
        elseif data.recipeInfo and not look.row then look.row = row end
    end)
end

local function Font(fs, from, fallback)
    local obj = from and Call(from, "GetFontObject")
    if obj then pcall(fs.SetFontObject, fs, obj) else fs:SetFontObject(fallback) end
end

local function Dress(f, kind)
    if f.dressed then return end
    FindLook()
    local src = kind == "head" and look.head or look.row
    if kind == "head" then
        f.text = f:CreateFontString(nil, "OVERLAY")
        Font(f.text, src and src.ButtonText, "GameFontNormal")
        f.text:SetPoint("LEFT", 10, 0)
        f.count = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        f.count:SetPoint("RIGHT", -10, 0)
        if not (src and CopyLook(src, f) > 0) then
            local bg = f:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            bg:SetColorTexture(0.2, 0.16, 0.08, 0.8)
        end
    else
        f.text = f:CreateFontString(nil, "OVERLAY")
        Font(f.text, src and src.Label, "GameFontHighlightSmall")
        f.text:SetPoint("LEFT", 18, 0)
        f.text:SetPoint("RIGHT", -70, 0)
        f.text:SetJustifyH("LEFT")
        f.text:SetWordWrap(false)
        f.who = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        f.who:SetPoint("RIGHT", -6, 0)
        f.who:SetWidth(64)
        f.who:SetJustifyH("RIGHT")
        f.who:SetWordWrap(false)
        f.hl = CreateFrame("Frame", nil, f)
        f.hl:SetAllPoints()
        f.hl:Hide()
        if not (src and src.HighlightOverlay and CopyLook(src.HighlightOverlay, f.hl) > 0) then
            local t = f.hl:CreateTexture(nil, "ARTWORK")
            t:SetAllPoints()
            t:SetColorTexture(1, 1, 1, 0.08)
        end
        f.sel = CreateFrame("Frame", nil, f)
        f.sel:SetAllPoints()
        f.sel:Hide()
        if not (src and src.SelectedOverlay and CopyLook(src.SelectedOverlay, f.sel) > 0) then
            local t = f.sel:CreateTexture(nil, "ARTWORK")
            t:SetAllPoints()
            t:SetColorTexture(1, 0.82, 0, 0.18)
        end
    end
    f.dressed = true
end

local heads, rows = {}, {}
local function Row(pool, i)
    local r = pool[i]
    if r then return r end
    r = CreateFrame("Button", nil, panel.child)
    r:SetSize(LIST_W - 36, ROW_H)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnClick", function(self)
        if self.line then
            panel.collapsed[self.line] = not panel.collapsed[self.line] or nil
        elseif self.key then
            panel.pick = self.key
        end
        PT.Refresh()
    end)
    r:SetScript("OnEnter", function(self) if self.hl then self.hl:Show() end end)
    r:SetScript("OnLeave", function(self) if self.hl then self.hl:Hide() end end)
    pool[i] = r
    return r
end

local function Colour(r)
    if r.owner == ns.me then return ns.GREY end
    if not ns.Requests.ICanMake(r) then return "|cffffffff" end
    return PT.HaveMats(r) and ns.GREEN or "|cffffd100"
end

local function Detail(r)
    local d = panel.detail
    d:SetShown(r ~= nil)
    panel.none:SetShown(r == nil)
    if not r then return end
    local R = ns.Requests
    local name = R.ItemName(r)
    local line = PT.LineOf(r)
    local myId, myLine = PT.MyRecipe(r)
    local rid = myId or r.rid
    local item, _, icon = nil, nil, nil
    if rid then item, _, icon = ns.Prof.ItemInfo(rid, line) end
    d.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    local hex = UI.QualityHex(item)
    d.name:SetText((hex and ("|c" .. hex) or "") .. name .. (hex and "|r" or "") .. (r.n > 1 and (ns.GREY .. "  x" .. r.n .. "|r") or ""))
    local mine = r.owner == ns.me
    local m = ns.Guild.Get(r.owner)
    d.who:SetText(string.format(L.REQUEST_FOR, mine and L.YOU or (m and UI.Name(m, true) or r.owner))
        .. (line and (ns.GREY .. "  " .. ns.Prof.LineName(line) .. "|r") or ""))
    d.note:SetText(r.note ~= "" and ("\"" .. r.note .. "\"") or "")
    local claimers = R.Claimers(r)
    local status
    if #claimers > 0 then
        local names = {}
        for _, n in ipairs(claimers) do names[#names + 1] = (n == ns.me) and L.YOU or FirstName(n) end
        status = ns.GREEN .. string.format(L.ON_IT, table.concat(names, ", ")) .. "|r"
    elseif not mine and R.ICanMake(r) then
        status = ns.GOLD .. L.YOU_CAN_MAKE .. "|r"
    else
        local can = R.Crafters(r)
        status = #can > 0 and (ns.GREY .. string.format(L.CAN_MAKE_IT, #can) .. "|r") or (ns.GREY .. L.NOBODY_YET .. "|r")
    end
    d.status:SetText(status)
    -- Materials for all of it, with what I carry.
    local mats = rid and ns.Prof.Materials(rid)
    local lines = {}
    for _, mt in ipairs(mats or {}) do
        local need, have = mt.n * (r.n or 1), ns.Prof.Carried(mt.id)
        local iname = ns.Prof.ItemName(mt.id) or "..."
        lines[#lines + 1] = (have >= need and ns.GREEN or "|cffff5555") .. have .. "/" .. need .. "|r  " .. iname
    end
    if #lines == 0 then lines[1] = ns.GREY .. (rid and (ns.Prof.MaterialsNone(rid) and L.PROFTAB_NO_MATS or "...") or L.PROFTAB_NO_RECIPE) .. "|r" end
    d.mats:SetText(table.concat(lines, "\n"))
    d.claimed = r.cl and r.cl[ns.me] ~= nil
    d.claim:SetShown(not mine)
    d.claim:SetText(d.claimed and L.CANT_AFTER_ALL or L.ILL_MAKE_IT)
    d.whisper:SetShown(not mine and m ~= nil)
    d.open:SetShown(myId ~= nil)
    d.shop:SetShown(myId ~= nil and ns.ShopUI ~= nil)
    d.key, d.owner, d.itemName, d.rid, d.line, d.n = r.key, r.owner, name, myId, myLine, r.n or 1
end

-- Open my recipe in their window: our panel closes, their window goes to that profession (the game's own
-- C_TradeSkillUI.OpenTradeSkill, when it's another) and their list selects it (RecipeList:SelectRecipe,
-- checked on Forever 13 Dec; C_TradeSkillUI.OpenRecipe did nothing there).
function PT.OpenRecipe(rid, line)
    local api = C_TradeSkillUI or {}
    if panel then panel:Hide() end
    local function Select()
        local win = Win()
        local rl = win and win.CraftingPage and win.CraftingPage.RecipeList
        if not (rl and type(rl.SelectRecipe) == "function" and CurrentLine() == line) then return false end
        local ok, info = pcall(api.GetRecipeInfo, rid)
        if not (ok and type(info) == "table") then return false end
        return (pcall(rl.SelectRecipe, rl, info, true))
    end
    if CurrentLine() ~= line and type(api.OpenTradeSkill) == "function" then pcall(api.OpenTradeSkill, line) end
    if Select() then return true end
    local tries = 0
    local function Again()
        tries = tries + 1
        if Select() then return end
        if tries < 6 then C_Timer.After(0.25, Again)
        else ns.Print(string.format(L.PROFTAB_OPEN_FIRST, ns.Prof.LineName(line))) end
    end
    C_Timer.After(0.25, Again)
    return false
end

function PT.Refresh()
    if not (panel and panel:IsShown()) then return end
    local groups = PT.Groups()
    local y, hi, i, found = 0, 0, 0, nil
    for _, g in ipairs(groups) do
        hi = hi + 1
        local h = Row(heads, hi)
        Dress(h, "head")
        h:SetHeight(HEAD_H)
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", 4, -y)
        h.line, h.key = g.line, nil
        h.text:SetText(g.name)
        h.count:SetText(tostring(#g.list))
        h:Show()
        y = y + HEAD_H + 2
        if not panel.collapsed[g.line] then
            for _, r in ipairs(g.list) do
                i = i + 1
                local row = Row(rows, i)
                Dress(row, "row")
                row:SetHeight(ROW_H)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 4, -y)
                row.line, row.key = nil, r.key
                row.text:SetText(Colour(r) .. ns.Requests.ItemName(r) .. "|r" .. (r.n > 1 and (ns.GREY .. " x" .. r.n .. "|r") or ""))
                row.who:SetText(r.owner == ns.me and L.YOU or FirstName(r.owner))
                local picked = panel.pick == r.key
                if picked then found = r end
                row.sel:SetShown(picked)
                row:Show()
                y = y + ROW_H
            end
        end
    end
    for j = hi + 1, #heads do heads[j]:Hide(); heads[j].line = nil end
    for j = i + 1, #rows do rows[j]:Hide(); rows[j].key = nil end
    panel.child:SetHeight(math.max(1, y))
    -- The scroll bar only when the list is longer than the box.
    local bar = panel.scroll.ScrollBar
    if type(bar) == "table" then
        local view = Num(panel.scroll, "GetHeight") or 0
        bar:SetShown(y > view + 1)
        if y <= view + 1 then pcall(panel.scroll.SetVerticalScroll, panel.scroll, 0) end
    end
    panel.empty:SetShown(#groups == 0)
    -- Nothing picked (or it's gone): the first of the profession on show.
    if not found and groups[1] and groups[1].list[1] and not panel.collapsed[groups[1].line] then
        found = groups[1].list[1]
        panel.pick = found.key
        for _, row in ipairs(rows) do if row.key == found.key then row.sel:Show() end end
    end
    Detail(found)
    local total = 0
    for _, g in ipairs(groups) do total = total + #g.list end
    panel.sub:SetText(string.format(L.PROFTAB_SUB, total))
    Badge()
end

-- Above everything of their window: one strata above the highest any of its parts uses (seen 13 Dec:
-- their page's parts sit many levels up, and the overview's skill bars a strata above the window).
-- Reads only; our own tab and panel are left out.
local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
local RANK = {}
for i, st in ipairs(STRATA) do RANK[st] = i end
local function Highest(f, depth, best)
    local st = ns.Public(Call(f, "GetFrameStrata"), "string")
    if st and RANK[st] and RANK[st] > best then best = RANK[st] end
    if depth <= 0 or type(f.GetChildren) ~= "function" then return best end
    local ok, kids = pcall(function() return { f:GetChildren() } end)
    for _, k in ipairs(ok and kids or {}) do
        if k ~= panel and k ~= tab then best = Highest(k, depth - 1, best) end
    end
    return best
end
-- Their window's round corner (the profession's portrait and its metal ring) pokes down into our panel's
-- area; above everything, ours would cut it in half (seen 13 Dec). So it's copied and drawn again on top,
-- exactly where theirs is: the portrait (masked round), then the corner art over it.
local function Over(key, src, layer, sub, mask)
    local top = panel.top
    local t = top.parts[key]
    if not t then
        t = mask and top:CreateMaskTexture() or top:CreateTexture(nil, layer, nil, sub)
        top.parts[key] = t
    end
    local l, tp, w, h = Num(src, "GetLeft"), Num(src, "GetTop"), Num(src, "GetWidth"), Num(src, "GetHeight")
    local pl, pt = Num(panel, "GetLeft"), Num(panel, "GetTop")
    if not (l and tp and w and h and pl and pt) or not Call(src, "IsShown") or not CopyTexture(src, t) then
        t:Hide()
        return nil
    end
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", panel, "TOPLEFT", l - pl, tp - pt)
    t:SetSize(w, h)
    t:Show()
    return t
end
function PT.Corner(win)
    local pc, ns9 = win.PortraitContainer, win.NineSlice
    local portrait = pc and Over("portrait", pc.portrait, "ARTWORK", 0)
    local mask = pc and Over("mask", pc.CircleMask, nil, nil, true)
    if portrait and mask and not panel.top.masked then
        pcall(portrait.AddMaskTexture, portrait, mask)
        panel.top.masked = true
    end
    if ns9 then Over("corner", ns9.TopLeftCorner, "OVERLAY", 0) end
end

function PT.Above(win)
    local best = Highest(win, 8, RANK.MEDIUM)
    panel:SetFrameStrata(STRATA[math.min(best + 1, RANK.FULLSCREEN_DIALOG)])
    panel:SetFrameLevel(100)
    if panel.top then panel.top:SetFrameLevel(120) end
end
local Above = PT.Above

local function MakePanel(win)
    panel = CreateFrame("Frame", nil, win)
    panel:SetPoint("TOPLEFT", win, "TOPLEFT", 4, -30)
    panel:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -4, 4)
    -- Their page's parts sit many levels above the window, so a level isn't enough: one layer (strata) up.
    Above(win)
    panel:EnableMouse(true)
    panel:Hide()
    panel.collapsed = {}
    -- Their window's background, copied; else a plain dark one.
    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    if not CopyTexture(win.Bg, bg) then bg:SetColorTexture(0.06, 0.06, 0.06, 0.97) end
    local under = panel:CreateTexture(nil, "BACKGROUND", nil, -1)
    under:SetAllPoints()
    under:SetColorTexture(0, 0, 0, 1)
    -- The strip under their title, up to (not over) their close button.
    local cap = CreateFrame("Frame", nil, panel)
    cap:SetPoint("BOTTOMLEFT", panel, "TOPLEFT", 0, 0)
    cap:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -32, 8)
    cap:EnableMouse(true)
    -- Above the strip: their corner, drawn again (PT.Corner).
    panel.top = CreateFrame("Frame", nil, panel)
    panel.top:SetAllPoints()
    panel.top.parts = {}
    local capBg = cap:CreateTexture(nil, "BACKGROUND")
    capBg:SetAllPoints()
    if not CopyTexture(win.Bg, capBg) then capBg:SetColorTexture(0.06, 0.06, 0.06, 0.97) end

    local crest = panel:CreateTexture(nil, "ARTWORK")
    crest:SetTexture(UI.ICON)
    crest:SetSize(28, 28)
    crest:SetPoint("TOPLEFT", 60, -8)
    UI.Tabard.Round(panel, crest, 30)
    panel.title = UI.Text(panel, L.PROFTAB_TITLE, "GameFontNormalLarge", 94, -10)
    panel.sub = UI.Text(panel, "", "GameFontHighlightSmall", 94, -28, 380)
    panel.addon = UI.Button(panel, L.PROFTAB_OPEN_ADDON, 170, 0, 0, function()
        panel:Hide()
        UI.Open("professions")
        if UI.ShowRequests then UI.ShowRequests() end
    end, 22)
    panel.addon:ClearAllPoints()
    panel.addon:SetPoint("TOPRIGHT", -10, -10)

    -- The list, on the left like theirs.
    local box = UI.Box(panel, 8, -44, LIST_W, 10)
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", 8, -44)
    box:SetPoint("BOTTOMLEFT", 8, 32)
    box:SetWidth(LIST_W)
    local sf = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 4, -6)
    sf:SetPoint("BOTTOMRIGHT", -26, 6)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(LIST_W - 30, 1)
    sf:SetScrollChild(child)
    panel.scroll, panel.child = sf, child
    panel.empty = UI.Text(box, L.PROFTAB_EMPTY, "GameFontDisableSmall", 12, -12, LIST_W - 24)
    -- The counts beside their recipes, on unless unticked.
    local countsLabel
    panel.counts, countsLabel = UI.Check(panel, L.PROFTAB_COUNTS, 8, 0, Counting(), function(on)
        ns.settings.profCounts = on
        PT.RowCounts()
    end)
    panel.counts:ClearAllPoints()
    panel.counts:SetPoint("BOTTOMLEFT", 8, 4)
    countsLabel:ClearAllPoints()
    countsLabel:SetPoint("LEFT", panel.counts, "RIGHT", 4, 0)
    panel.empty:SetWordWrap(true)

    -- The picked request, on the right.
    local DX, DW = LIST_W + 22, 340
    local d = CreateFrame("Frame", nil, panel)
    d:SetPoint("TOPLEFT", DX, -44)
    d:SetPoint("BOTTOMRIGHT", -10, 8)
    panel.detail = d
    d.icon = d:CreateTexture(nil, "ARTWORK")
    d.icon:SetSize(40, 40)
    d.icon:SetPoint("TOPLEFT", 4, -4)
    d.name = UI.Text(d, "", "GameFontNormalLarge", 52, -6, DW - 56)
    d.who = UI.Text(d, "", "GameFontHighlight", 52, -28, DW - 56)
    d.note = UI.Text(d, "", "GameFontHighlightSmall", 4, -56, DW)
    d.note:SetWordWrap(true)
    d.note:SetHeight(28)
    d.note:SetJustifyV("TOP")
    d.status = UI.Text(d, "", "GameFontHighlight", 4, -88, DW)
    UI.Header(d, L.PROFTAB_MATS, 4, -116, DW)
    d.mats = UI.Text(d, "", "GameFontHighlight", 8, -140, DW - 8)
    d.mats:SetWordWrap(true)
    d.mats:SetHeight(200)
    d.mats:SetJustifyV("TOP")
    d.mats:SetSpacing(4)
    d.claim = UI.Button(d, L.ILL_MAKE_IT, 110, 4, -360, function()
        if d.key then ns.Requests.Claim(d.key, not d.claimed) end
    end)
    d.whisper = UI.Button(d, L.WHISPER, 90, 120, -360, function()
        local m = d.owner and ns.Guild.Get(d.owner)
        if m then ns.Whisper.Open(m, string.format(L.REQUEST_WHISPER, FirstName(m.name), d.itemName or "")) end
    end)
    d.open = UI.Button(d, L.PROFTAB_OPEN_RECIPE, 110, 4, -388, function()
        if d.rid then PT.OpenRecipe(d.rid, d.line) end
    end)
    d.shop = UI.Button(d, L.PROFTAB_SHOP, 160, 120, -388, function()
        if not (d.rid and ns.ShopUI) then return end
        ns.ShopUI.Open(d.rid)
        local i = ns.Shop.Find(d.rid)
        if i then ns.Shop.SetCount(i, math.max(d.n or 1, (ns.Shop.List()[i] or {}).n or 1)); ns.ShopUI.Refresh() end
    end)
    panel.none = UI.Text(panel, L.PROFTAB_PICK, "GameFontDisable", DX + 4, -52, DW)
    -- What the colours mean, at the foot of the right side.
    local key = UI.Text(panel, L.PROFTAB_KEY, "GameFontDisableSmall", 0, 0, DW)
    key:ClearAllPoints()
    key:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", DX + 4, 14)
    key:SetWordWrap(true)

    panel:SetScript("OnShow", function()
        Above(win)
        PT.Corner(win)
        if tab then tab.selected:Show() end
        PT.Refresh()
    end)
    panel:SetScript("OnHide", function() if tab then tab.selected:Hide() end end)
    -- A mouse press on one of their tabs (or anything of theirs outside our panel and tab) closes ours.
    pcall(panel.RegisterEvent, panel, "GLOBAL_MOUSE_DOWN")
    panel:SetScript("OnEvent", function()
        if not panel:IsShown() then return end
        if Call(tab, "IsMouseOver") then return end
        local w = Win()
        for _, t in ipairs(w and ColumnTabs(w) or {}) do
            if Call(t, "IsShown") and Call(t, "IsMouseOver") then panel:Hide() return end
        end
    end)
end

function PT.Toggle()
    if not panel then return end
    panel:SetShown(not panel:IsShown())
end
function PT.Panel() return panel end
function PT.Tab() return tab end

---------------------------------------------------------------------------------------------------
-- Made once their window exists (it loads on demand), never in a fight.

-- Settings > Professions > "Our tab on the profession window" (13 Dec): off takes everything of ours off
-- their window (our tab, its panel, the numbers on their tabs, the counts beside recipes and the overview
-- lines are all children of our tab, so hiding it hides them all and stops their updates).
function PT.Enabled() return ns.settings.profWindow ~= false and ns.Features.On("professions") end

local function Make()
    if not PT.Enabled() then return false end
    if tab then return true end
    local win = Win()
    if not win then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    MakeTab(win)
    MakePanel(win)
    return true
end
PT.Make = Make

-- After the switch changes: off hides ours, on makes it (if their window has loaded) and shows it.
function PT.Apply()
    if not PT.Enabled() then
        if tab then tab:Hide() end
        return
    end
    if Make() then
        tab:Show()
        Place()
        Badge()
    end
end

ns.OnEvent("ADDON_LOADED", function(name) if name == "Blizzard_Professions" then Make() end end)
ns.OnEvent("TRADE_SKILL_SHOW", function() if Make() then Place(); Badge() end end)
ns.OnEvent("PLAYER_REGEN_ENABLED", function() if not tab and Win() and Call(Win(), "IsShown") then Make() end end)
ns.OnEvent("BAG_UPDATE_DELAYED", function() if tab and tab:IsVisible() then Badge(); PT.Refresh() end end)
ns.Listen("REQUESTS", function() if tab then Badge(); PT.Refresh() end end)
ns.Listen("PROFS", function() if tab then Badge(); PT.Refresh() end end)
ns.Listen("ITEM_LOADED", function() if panel and panel:IsShown() then PT.Refresh() end end)
