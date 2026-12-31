-- The Shopping list window: a small movable window (like the roll pop-out) over the game.
--   Top:    x (close, top left), the title and how many recipes, Clear all (asks first).
--   List:   each recipe in its own section: icon, name, Clear (asks first); Make < 5 > (Shift: 10)
--           and how many my bags make now; then its materials: icon, name, have / need (green:
--           enough, red: short) and where they are (bags, bank, warband bank, my other characters).
--           Then the Total: every material added up. Scrolls with the mouse wheel.
--   Bottom: how many items are still to get, and Auctionator list (only when Auctionator is loaded).
-- Opened by a recipe's Shopping button (adds it), the Shopping list button on Professions > Recipes,
-- or /ynm shop. Closing it keeps the list (Shopping.lua has the rules). Nothing here is sent anywhere.
local ADDON, ns = ...
local L = ns.L
local UI = ns.UI
local Text, Button = UI.Text, UI.Button

local SU = {}
ns.ShopUI = SU

local PW, PH = 320, 450
local ROW_H = 30
local ROWS = 12
local TOP = -34                 -- the first row
local RX, RW = 8, PW - 24       -- rows; the scroll bar sits right of them
local FLASH = 1.5               -- seconds a recipe stays lit after Shopping on one already listed
local RED, GREEN, GREY = "|cffff6060", ns.GREEN or "|cff40ff40", ns.GREY or "|cff9d9d9d"

local win

local function Tip(owner, lines)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    for i, line in ipairs(lines) do
        if i == 1 then GameTooltip:AddLine(line) else GameTooltip:AddLine(line, 1, 1, 1, true) end
    end
    GameTooltip:Show()
end
local function NoTip() if GameTooltip then GameTooltip:Hide() end end
local function WithTip(f, lines)
    f:SetScript("OnEnter", function(self) Tip(self, type(lines) == "function" and lines() or lines) end)
    f:SetScript("OnLeave", NoTip)
    return f
end

local function Ago(secs)
    local mins = math.max(0, math.floor(secs / 60))
    if mins < 60 then return mins .. "m" end
    if mins < 1440 then return math.floor(mins / 60) .. "h" end
    return math.floor(mins / 1440) .. "d"
end
SU.Ago = Ago

local function First(name) return name:match("^%S+") or name end

local function ItemIcon(id)
    if not (C_Item and C_Item.GetItemIconByID) then return nil end
    local ok, t = pcall(C_Item.GetItemIconByID, id)
    return ok and ns.Public(t) or nil
end

local function Colored(id, name)
    local hex = UI.QualityHex(id)
    return hex and ("|c" .. hex .. name .. "|r") or name
end

---------------------------------------------------------------------------------------------------
-- Where an item is, as one short line ("Bags 4 · Bank 10 · Grunk 6") and as tooltip lines.

function SU.WhereLine(w)
    local out = {}
    for _, p in ipairs(w.parts) do
        if p.kind == "bags" then out[#out + 1] = string.format(L.SHOP_BAGS, p.n)
        elseif p.kind == "bank" then
            if not p.at then out[#out + 1] = L.SHOP_BANK_NEVER
            elseif p.n > 0 then
                local age = time() - p.at
                out[#out + 1] = age > ns.Shop.OLD_BANK and string.format(L.SHOP_BANK_OLD, p.n, Ago(age)) or string.format(L.SHOP_BANK, p.n)
            end
        elseif p.kind == "warband" then out[#out + 1] = string.format(L.SHOP_WARBAND, p.n)
        elseif p.kind == "alt" then out[#out + 1] = string.format(L.SHOP_ALT, First(p.name), p.n) end
    end
    return table.concat(out, " \194\183 ")
end

function SU.WhereTip(id, need)
    local w = ns.Shop.Where(id)
    local name = ns.Prof.ItemName(id) or L.PROF_MATS_LOADING
    local lines = { Colored(id, name), string.format(L.SHOP_WHERE_NEED, need, w.have) }
    if w.have < need then lines[#lines + 1] = RED .. string.format(L.SHOP_WHERE_MISSING, need - w.have) .. "|r" end
    lines[#lines + 1] = " "
    lines[#lines + 1] = ns.GOLD .. L.SHOP_WHERE_TIP .. "|r"
    for _, p in ipairs(w.parts) do
        if p.kind == "bags" then lines[#lines + 1] = string.format(L.SHOP_WHERE_BAGS, p.n)
        elseif p.kind == "bank" then
            lines[#lines + 1] = p.at and string.format(L.SHOP_WHERE_BANK, p.n, Ago(time() - p.at)) or L.SHOP_WHERE_BANK_NEVER
        elseif p.kind == "warband" then lines[#lines + 1] = string.format(L.SHOP_WHERE_WARBAND, p.n, Ago(time() - p.at))
        elseif p.kind == "alt" then lines[#lines + 1] = string.format(L.SHOP_WHERE_ALT, p.name, p.bags, p.bank) end
    end
    lines[#lines + 1] = " "
    lines[#lines + 1] = GREY .. L.SHOP_WHERE_PRIVATE .. "|r"
    return lines
end

---------------------------------------------------------------------------------------------------
-- What the list shows, one line per row: { kind = "recipe" | "amount" | "mat" | "total" | "note", ... }

local function HasAlts()
    local realm = GetRealmName and ns.Public(GetRealmName(), "string")
    for key, c in pairs(ns.db and ns.db.chars or {}) do
        if key ~= ns.me and type(c) == "table" and type(c.inv) == "table" and c.inv.realm == realm then return true end
    end
    return false
end

function SU.Lines()
    local S = ns.Shop
    local out, loading = {}, false
    local list = S.List()
    if #list == 0 then
        out[1] = { kind = "note", text = GREY .. L.SHOP_EMPTY .. "|r" }
        return out, false
    end
    for i, e in ipairs(list) do
        out[#out + 1] = { kind = "recipe", i = i, e = e }
        out[#out + 1] = { kind = "amount", i = i, e = e }
        local mats, why = S.Mats(e.rid, e.n)
        if mats then
            for _, m in ipairs(mats) do out[#out + 1] = { kind = "mat", id = m.id, need = m.need } end
        else
            if why == "loading" then loading = true end
            out[#out + 1] = { kind = "note", text = GREY .. (why == "none" and L.SHOP_NO_MATS or L.SHOP_LOADING) .. "|r" }
        end
    end
    out[#out + 1] = { kind = "total" }
    for _, m in ipairs((S.Total())) do out[#out + 1] = { kind = "mat", id = m.id, need = m.need, total = true } end
    if not HasAlts() then out[#out + 1] = { kind = "note", text = GREY .. L.SHOP_ALTS_NOTE .. "|r" } end
    return out, loading
end

-- Still to get (items missing over the whole list), and whether my bags alone cover it.
function SU.Missing()
    local miss, bagsOnly, loading = 0, true, select(2, ns.Shop.Total())
    for _, m in ipairs((ns.Shop.Total())) do
        local have = ns.Shop.Where(m.id).have
        if have < m.need then miss = miss + (m.need - have) end
        if ns.Prof.Carried(m.id) < m.need then bagsOnly = false end
    end
    return miss, bagsOnly, loading
end

---------------------------------------------------------------------------------------------------
-- "Are you sure?": our own small box over the window (the game's pop-ups are off limits).

local function BuildSure(f)
    local b = UI.Box(f, 30, -150, PW - 60, 92)
    b:SetFrameLevel((f:GetFrameLevel() or 1) + 30)
    b:SetBackdropColor(0.08, 0.05, 0, 0.98)
    if b.SetBackdropBorderColor then b:SetBackdropBorderColor(1, 0.82, 0, 1) end
    b:EnableMouse(true)
    b.text = Text(b, "", "GameFontHighlight", 12, -12, PW - 84, "CENTER")
    b.text:SetWordWrap(true)
    b.text:SetHeight(36)
    b.yes = Button(b, L.SHOP_YES, 80, (PW - 60) / 2 - 86, -54, function()
        local fn = b.onYes
        b:Hide()
        if fn then fn() end
    end, 24)
    b.no = Button(b, L.SHOP_NO, 80, (PW - 60) / 2 + 6, -54, function() b:Hide() end, 24)
    b:SetScript("OnHide", function() b.onYes = nil end)
    b:Hide()
    return b
end

function SU.Ask(text, onYes)
    if not win then return end
    win.sure.text:SetText(text)
    win.sure.onYes = onYes
    win.sure:Show()
end

---------------------------------------------------------------------------------------------------
-- Build

local function SavePos(f)
    local x, y = f:GetLeft(), f:GetTop()
    if x and y then ns.settings.shopPos = { x = x, y = y } end
end

local function Apply(row)
    -- The recipe the amount was typed for: the row may show another by now (scrolled, or the list changed).
    local rid = row.typing or (row.line and row.line.e and row.line.e.rid)
    row.typing = nil
    for i, e in ipairs(ns.Shop.List()) do
        if e.rid == rid then ns.Shop.SetCount(i, row.amount:GetText()) break end
    end
    SU.Refresh()
end

local function Step(row, dir)
    if not row.entry then return end
    local shift = IsShiftKeyDown and IsShiftKeyDown()
    ns.Shop.Step(row.entry, dir * (shift and 10 or 1))
    SU.Refresh()
end

local function BuildRow(f, i)
    local r = CreateFrame("Frame", nil, f)
    r:SetPoint("TOPLEFT", RX, TOP - (i - 1) * ROW_H)
    r:SetSize(RW, ROW_H - 1)
    r:EnableMouse(true)
    r.band = r:CreateTexture(nil, "BACKGROUND")
    r.band:SetAllPoints()
    r.band:SetColorTexture(1, 0.82, 0, 0.10)
    r.band:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(22, 22)
    r.icon:SetPoint("TOPLEFT", 3, -3)
    -- Recipe and Total headings
    r.title = Text(r, "", "GameFontNormal", 30, -8, RW - 96)
    r.clear = WithTip(Button(r, L.SHOP_CLEAR, 56, RW - 60, -4, function()
        local e = r.entry and ns.Shop.List()[r.entry]
        if not e then return end
        local _, name = ns.Shop.RecipeInfo(e.rid)
        local idx = r.entry
        SU.Ask(string.format(L.SHOP_SURE_ONE, name or "?", e.n), function()
            -- Still the same recipe at that place? (The list may have changed under the question.)
            local now = ns.Shop.List()[idx]
            if now and now.rid == e.rid then ns.Shop.Remove(idx) end
            SU.Refresh()
        end)
    end, 22), { L.SHOP_CLEAR, L.SHOP_CLEAR_TIP })
    -- Make < 5 >
    r.make = Text(r, L.SHOP_MAKE, "GameFontNormalSmall", 30, -9, 40)
    r.less = WithTip(Button(r, "<", 22, 70, -4, function() Step(r, -1) end, 20), { L.SHOP_LESS_TIP })
    local box = CreateFrame("EditBox", nil, r, "InputBoxTemplate")
    box:SetSize(38, 20)
    box:SetPoint("TOPLEFT", 98, -4)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(3)
    box:SetJustifyH("CENTER")
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self)
        local e = r.entry and ns.Shop.List()[r.entry]
        if e then self:SetText(tostring(e.n)) end
        self:ClearFocus()
    end)
    box:SetScript("OnEditFocusGained", function() r.typing = r.line and r.line.e and r.line.e.rid end)
    box:SetScript("OnEditFocusLost", function() Apply(r) end)
    WithTip(box, function() return { string.format(L.SHOP_AMOUNT_TIP, ns.Shop.MAX) } end)
    r.amount = box
    r.more = WithTip(Button(r, ">", 22, 140, -4, function() Step(r, 1) end, 20), { L.SHOP_MORE_TIP })
    r.can = Text(r, "", "GameFontHighlightSmall", 166, -9, RW - 170, "RIGHT")
    -- A material
    r.mIcon = r:CreateTexture(nil, "ARTWORK")
    r.mIcon:SetSize(16, 16)
    r.mIcon:SetPoint("TOPLEFT", 14, -2)
    r.name = Text(r, "", "GameFontHighlightSmall", 34, -3, RW - 34 - 70)
    r.have = Text(r, "", "GameFontHighlightSmall", RW - 72, -3, 68, "RIGHT")
    r.where = Text(r, "", "GameFontDisableSmall", 34, -16, RW - 38)
    -- A note
    r.note = Text(r, "", "GameFontHighlightSmall", 8, -2, RW - 16)
    r.note:SetWordWrap(true)
    r.note:SetHeight(ROW_H - 4)
    r.note:SetJustifyV("TOP")
    r:SetScript("OnEnter", function(self)
        local line = self.line
        if not line then return end
        if line.kind == "mat" then Tip(self, SU.WhereTip(line.id, line.need))
        elseif line.kind == "recipe" then
            local _, name = ns.Shop.RecipeInfo(line.e.rid)
            local tip = { name or "?" }
            local rec = ns.Prof.recipes and ns.Prof.recipes[line.e.rid]
            if rec and type(rec.crafters) == "table" then
                local online = 0
                for _, who in ipairs(rec.crafters) do
                    local m = ns.Guild.Get(who)
                    if m and (m.online or m.name == ns.me) then online = online + 1 end
                end
                tip[#tip + 1] = string.format(L.SHOP_MADE_BY, #rec.crafters, online)
            end
            Tip(self, tip)
        elseif line.kind == "amount" then Tip(self, { L.SHOP_CAN_MAKE_TIP })
        elseif line.kind == "total" then Tip(self, { L.SHOP_TOTAL, L.SHOP_TOTAL_TIP }) end
    end)
    r:SetScript("OnLeave", NoTip)
    r:SetScript("OnMouseWheel", function(_, d) SU.Scroll(-d) end)
    r:EnableMouseWheel(true)
    return r
end

local function Build()
    local f = UI.Box(UIParent, 0, 0, PW, PH)
    f:ClearAllPoints()
    local pos = ns.settings.shopPos
    if type(pos) == "table" and pos.x and pos.y then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
    else f:SetPoint("LEFT", UIParent, "LEFT", 60, 40) end
    f:SetFrameStrata("FULLSCREEN")             -- over the main window (DIALOG), like the roll pop-out
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePos(self) end)
    f:SetBackdropColor(0, 0, 0, 0.85)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, d) SU.Scroll(-d) end)

    -- Top: x on the left, the title, Clear all on the right.
    f.close = WithTip(Button(f, "x", 22, 6, -6, function() SU.Close() end, 20), { L.SHOP_CLOSE, L.SHOP_CLOSE_TIP })
    f.title = Text(f, "", "GameFontNormal", 34, -10, PW - 34 - 86)
    f.clearAll = WithTip(Button(f, L.SHOP_CLEAR_ALL, 76, PW - 82, -6, function()
        local n = ns.Shop.Count()
        if n == 0 then return end
        SU.Ask(n == 1 and L.SHOP_SURE_ALL_1 or string.format(L.SHOP_SURE_ALL, n), function() ns.Shop.Clear(); SU.Refresh() end)
    end, 22), { L.SHOP_CLEAR_ALL, L.SHOP_CLEAR_ALL_TIP })
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.9, 0.76, 0.36, 0.35)
    line:SetPoint("TOPLEFT", 8, -30)
    line:SetSize(PW - 16, 1)

    f.rows = {}
    for i = 1, ROWS do f.rows[i] = BuildRow(f, i) end
    -- The scroll bar: a thin track, and a gold thumb for where the rows are.
    f.track = f:CreateTexture(nil, "ARTWORK")
    f.track:SetColorTexture(1, 1, 1, 0.06)
    f.track:SetPoint("TOPLEFT", PW - 12, TOP)
    f.track:SetSize(4, ROWS * ROW_H)
    f.thumb = f:CreateTexture(nil, "OVERLAY")
    f.thumb:SetColorTexture(1, 0.82, 0, 0.6)
    f.thumb:SetSize(4, ROW_H)

    -- Bottom: still to get, Auctionator list.
    local line2 = f:CreateTexture(nil, "ARTWORK")
    line2:SetColorTexture(0.9, 0.76, 0.36, 0.35)
    line2:SetPoint("TOPLEFT", 8, -PH + 40)
    line2:SetSize(PW - 16, 1)
    f.status = Text(f, "", "GameFontHighlight", 12, -PH + 26, PW - 24 - 118)
    f.auction = WithTip(Button(f, L.SHOP_AUCTIONATOR, 112, PW - 120, -PH + 32, function()
        local n = ns.Shop.ToAuctionator()
        if n == nil then ns.Print(L.SHOP_AUCTIONATOR_FAIL)
        elseif n == 0 then ns.Print(L.SHOP_AUCTIONATOR_NONE)
        else ns.Print(string.format(L.SHOP_AUCTIONATOR_DONE, ns.Shop.AUCTIONATOR_LIST, n)) end
    end, 22), function() return { L.SHOP_AUCTIONATOR, string.format(L.SHOP_AUCTIONATOR_TIP, ns.Shop.AUCTIONATOR_LIST) } end)

    f.sure = BuildSure(f)
    f.offset = 0
    f:SetScript("OnHide", function()
        for _, r in ipairs(f.rows) do r.amount:ClearFocus() end
        f.sure:Hide()
    end)
    f:Hide()
    return f
end

---------------------------------------------------------------------------------------------------
-- Draw

local refreshSoon = false
local function RefreshSoon(delay)
    if refreshSoon then return end
    refreshSoon = true
    C_Timer.After(delay or 0.1, function() refreshSoon = false; SU.Refresh() end)
end

local function ShowKind(r, kind)
    local recipe, amount, mat, note, total = kind == "recipe", kind == "amount", kind == "mat", kind == "note", kind == "total"
    r.icon:SetShown(recipe)
    r.title:SetShown(recipe or total)
    r.clear:SetShown(recipe)
    r.make:SetShown(amount)
    r.less:SetShown(amount)
    r.amount:SetShown(amount)
    r.more:SetShown(amount)
    r.can:SetShown(amount)
    r.mIcon:SetShown(mat)
    r.name:SetShown(mat)
    r.have:SetShown(mat)
    r.where:SetShown(mat)
    r.note:SetShown(note)
    r.band:SetShown(recipe or total)
end

local function Fill(r, line)
    r.line = line
    r.entry = line.i
    ShowKind(r, line.kind)
    if line.kind == "recipe" then
        local item, name, icon = ns.Shop.RecipeInfo(line.e.rid)
        r.icon:SetTexture(icon)
        r.title:SetText(item and Colored(item, name or "?") or (name or "?"))
        local lit = win.flashRid == line.e.rid and GetTime() < (win.flashUntil or 0)
        r.band:SetColorTexture(1, 0.82, 0, lit and 0.35 or 0.10)
    elseif line.kind == "amount" then
        if not r.amount:HasFocus() then r.amount:SetText(tostring(line.e.n)) end
        r.less:SetEnabled(line.e.n > 1)
        r.more:SetEnabled(line.e.n < ns.Shop.MAX)
        local can = ns.Shop.CanMake(line.e.rid)
        r.can:SetText(can and ((can >= line.e.n and GREEN or GREY) .. string.format(L.SHOP_CAN_MAKE, can) .. "|r") or "")
    elseif line.kind == "mat" then
        local name = ns.Prof.ItemName(line.id)
        r.mIcon:SetTexture(ItemIcon(line.id))
        r.name:SetText(name and Colored(line.id, name) or (GREY .. L.PROF_MATS_LOADING .. "|r"))
        local w = ns.Shop.Where(line.id)
        r.have:SetText((w.have >= line.need and GREEN or RED) .. w.have .. " / " .. line.need .. "|r")
        r.where:SetText(SU.WhereLine(w))
    elseif line.kind == "total" then
        r.title:SetText(ns.GOLD .. L.SHOP_TOTAL .. "|r")
        r.band:SetColorTexture(1, 0.82, 0, 0.10)
    elseif line.kind == "note" then
        r.note:SetText(line.text)
    end
end

function SU.Refresh()
    if not win or not win:IsShown() then return end
    local S = ns.Shop
    local n = S.Count()
    win.title:SetText(ns.GOLD .. L.SHOP_TITLE .. "|r" .. (n > 0 and (GREY .. "  " .. (n == 1 and L.SHOP_N_1 or string.format(L.SHOP_N, n)) .. "|r") or ""))
    win.clearAll:SetEnabled(n > 0)
    local lines, loading = SU.Lines()
    win.lines = lines
    local max = math.max(0, #lines - ROWS)
    win.offset = math.max(0, math.min(win.offset or 0, max))
    -- An amount still being typed when its row is about to show something else: save it first.
    for i, r in ipairs(win.rows) do
        local line = lines[win.offset + i]
        if r.typing and not (line and line.kind == "amount" and line.e.rid == r.typing) then
            if r.amount:HasFocus() then r.amount:ClearFocus() end
            if r.typing then Apply(r) end           -- (losing focus does it already, in the game)
            return SU.Refresh()
        end
    end
    for i, r in ipairs(win.rows) do
        local line = lines[win.offset + i]
        r:SetShown(line ~= nil)
        if line then Fill(r, line) else r.line, r.entry = nil, nil end
    end
    -- Scroll bar: only when there's more than fits.
    win.track:SetShown(max > 0)
    win.thumb:SetShown(max > 0)
    if max > 0 then
        local trackH = ROWS * ROW_H
        local h = math.max(16, trackH * ROWS / #lines)
        win.thumb:SetHeight(h)
        win.thumb:ClearAllPoints()
        win.thumb:SetPoint("TOPLEFT", PW - 12, TOP - (trackH - h) * win.offset / max)
    end
    -- Bottom line.
    if n == 0 then
        win.status:SetText("")
        win.auction:Hide()
    else
        local miss, bagsOnly, still = SU.Missing()
        local text
        if miss > 0 then text = RED .. (miss == 1 and L.SHOP_TO_GET_1 or string.format(L.SHOP_TO_GET, miss)) .. "|r"
        elseif still == 0 then text = GREEN .. (bagsOnly and L.SHOP_GOT_ALL_BAGS or L.SHOP_GOT_ALL) .. "|r"
        else text = "" end
        if still > 0 then text = text .. GREY .. (text ~= "" and "  " or "") .. string.format(L.SHOP_STILL_LOADING, still) .. "|r" end
        win.status:SetText(text)
        win.auction:SetShown(S.HasAuctionator())
        win.auction:SetEnabled(miss > 0)
    end
    -- Materials the game is still sending: look again shortly (Prof.Materials gives up after a few tries).
    if loading then RefreshSoon(0.3) end
end

function SU.Scroll(delta)
    if not win then return end
    local max = math.max(0, #(win.lines or {}) - ROWS)
    local new = math.max(0, math.min((win.offset or 0) + delta, max))
    if new ~= win.offset then win.offset = new; SU.Refresh() end
end

---------------------------------------------------------------------------------------------------
-- Open / close

-- rid: a recipe to add (or, if listed, to show lit up).
function SU.Open(rid)
    if not ns.Features.On("professions") then ns.Print(L.FEAT_OFF_CHAT) return end
    win = win or Build()
    win:Show()
    if rid then
        local i, added = ns.Shop.Add(rid)
        if not i then ns.Print(string.format(L.SHOP_FULL, ns.Shop.MAX_RECIPES))
        else
            win.flashRid, win.flashUntil = rid, GetTime() + FLASH
            C_Timer.After(FLASH + 0.05, function() SU.Refresh() end)
            -- Scroll so the recipe's heading is at the top.
            local lines = SU.Lines()
            for k, line in ipairs(lines) do
                if line.kind == "recipe" and line.e.rid == rid then win.offset = k - 1 break end
            end
            if added then ns.Log("shopping: recipe added") end
        end
    end
    SU.Refresh()
    UI.Dirty()
end

function SU.Close()
    if win then win:Hide() end
    UI.Dirty()
end

function SU.Toggle()
    if win and win:IsShown() then SU.Close() else SU.Open() end
end

function SU.IsShown() return win ~= nil and win:IsShown() end
function SU.Win() return win end        -- tests

-- Keep it up to date while it's open (all of these do nothing while it's closed).
ns.Listen("SHOP", function() SU.Refresh(); UI.Dirty() end)
ns.Listen("SHOP_INV", function() RefreshSoon(0.1) end)
ns.Listen("ITEM_LOADED", function() if SU.IsShown() then RefreshSoon(0.2) end end)
