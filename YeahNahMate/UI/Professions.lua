-- Professions tab, in the Ask tab's layout: "New request" and the views as cards on the left (Recipes,
-- Requests, History; like the Dungeons tab's). On the right, a strip with the
-- profession menu (all, or one of the guild's professions) and the search, then the view: Recipes
-- ("who can make...", in sections by type or by profession: each recipe's level and a tick whose tooltip lists its crafters; Ask opens our
-- whisper box prefilled, Request posts a craft request, Shopping adds it to the shopping list, UI/Shopping.lua), Requests
-- (crafters say "I'll make it", the poster marks it done and, when several were on it, ticks who
-- made it) or History.
local ADDON, ns = ...
local L = ns.L
local UI = ns.UI
local Text, Button, Row, Header, Box = UI.Text, UI.Button, UI.Row, UI.Header, UI.Box

local MENU_ROWS = 13            -- all professions + up to 12 of the guild's
local ROWS = 10                 -- recipe list rows (section headers count as rows)
local CARDS = 5
local RX, RW = UI.RX, UI.RW     -- the right side
local VIEW_NAMES = { L.WHO_MAKES_TAB, L.REQUESTS, L.HISTORY }

local function FirstName(name) return name:match("^%S+") or name end

local function Ago(secs)
    local mins = math.max(0, math.floor(secs / 60))
    if mins < 60 then return mins .. "m" end
    if mins < 1440 then return math.floor(mins / 60) .. "h" end
    return math.floor(mins / 1440) .. "d"
end

local function MemberName(name)
    local m = ns.Guild.Get(name)
    return m and UI.Name(m, true) or name
end

---------------------------------------------------------------------------------------------------
-- Build

-- "Open your Tailoring window once...": a gold box in the sidebar, under the cards, its
-- border slowly pulsing, while any of my crafting professions hasn't been read.
local NOTE_H = 66
local function BuildNote(p, y)
    local b = Box(p, 0, y, UI.SIDE_W, NOTE_H)
    b:SetBackdropColor(0.35, 0.25, 0, 0.55)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(22, 22)
    b.icon:SetPoint("TOPLEFT", 8, -8)
    b.icon:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
    b.text = Text(b, "", "GameFontNormalSmall", 34, -8, UI.SIDE_W - 42)
    b.text:SetWordWrap(true)
    b.text:SetHeight(NOTE_H - 14)
    b.text:SetJustifyV("TOP")
    b.t = 0
    b:SetScript("OnUpdate", function(self, elapsed)
        self.t = self.t + elapsed
        self:SetBackdropBorderColor(1, 0.82, 0, 0.55 + 0.45 * math.sin(self.t * 3))
    end)
    b:Hide()
    p.note = b
end

-- The sidebar, and the strip's profession menu (was the list down the left).
local function BuildSide(p)
    p.newBtn = Button(p, L.NEW_REQUEST, UI.SIDE_W, 0, 0, function()
        p.pickView(2)
        p.OpenForm({ item = "" })
    end, 34)
    if p.newBtn.SetNormalFontObject and GameFontNormalLarge then p.newBtn:SetNormalFontObject(GameFontNormalLarge) end
    -- The views as cards (like the Dungeons tab).
    local icons = { "Interface\\Icons\\INV_Misc_Book_09", "Interface\\Icons\\INV_Misc_Note_01", "Interface\\Icons\\INV_Misc_PocketWatch_01" }
    p.viewCards = {}
    for i, name in ipairs(VIEW_NAMES) do
        p.viewCards[i] = UI.SideBox(p, -46 - (i - 1) * 72, icons[i], name, function() p.pickView(i) end)
    end
    local line = p:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.9, 0.76, 0.36, 0.5)
    line:SetPoint("TOPLEFT", 0, -263)
    line:SetSize(UI.SIDE_W, 1)
    -- Opt in to the pop-up for requests I can make (like the Ask alert; off until clicked on).
    p.reqAlert = UI.SideBox(p, -272, "Interface\\Icons\\INV_Misc_Note_01", L.REQ_ALERT_CARD, function()
        ns.settings.pop.request = ns.settings.pop.request ~= true
        ns.Fire("SETTINGS")
        UI.Dirty()
    end)
    p.reqAlert:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L.REQ_ALERT_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    p.reqAlert:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    BuildNote(p, -342)

    p.viewTitle = UI.ViewTitle(p, 150)
    p.profBtn = Button(p, "", 150, RX + 156, 0, function() p.profMenu:SetShown(not p.profMenu:IsShown()) end)
    local menu = Box(p, RX + 156, -24, 260, 8 + MENU_ROWS * 26)
    menu:SetFrameLevel((p:GetFrameLevel() or 1) + 20)
    menu:SetBackdropColor(0, 0, 0, 0.97)
    menu:EnableMouse(true)
    menu:Hide()
    p.profMenu = menu
    p.lineRows = {}
    for i = 1, MENU_ROWS do
        local r = Row(menu, 4, -4 - (i - 1) * 26, 252, 25)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(20, 20)
        r.icon:SetPoint("LEFT", 3, 0)
        r.name = Text(r, "", "GameFontHighlightSmall", 28, -1, 220)
        r.info = Text(r, "", "GameFontDisableSmall", 28, -13, 220)
        r.sel = r:CreateTexture(nil, "BORDER")
        r.sel:SetAllPoints()
        r.sel:SetColorTexture(1, 0.82, 0, 0.18)
        r.sel:Hide()
        r:SetScript("OnClick", function(self)
            p.line, p.offset, p.reqOffset, p.histOffset = self.line, 0, 0, 0
            menu:Hide()
            UI.Dirty()
        end)
        p.lineRows[i] = r
    end
end

-- The filter buttons and the sections each shows (Prof.CATS).
local FILTERS = {
    { L.F_ALL },
    { L.F_BAGS, bags = true },
    { L.F_ARMOUR, cloth = true, leather = true, mail = true, plate = true, armour = true },
    { L.F_WEAPONS, weapons = true, ammo = true },
    { L.F_POTIONS, potions = true },
    { L.F_FOOD, food = true, bandages = true },
    { L.F_ENCHANTS, enchants = true },
    { L.F_OTHER, goods = true, other = true },
}
local ROW_STEP = 29
local ROWS_Y = -70              -- the first row, under the column headings
local MADE_MAX = 20             -- crafters listed in the tick's tooltip
local UP = " |TInterface\\Buttons\\Arrow-Up-Up:12:12:0:-2|t"
local DOWN = " |TInterface\\Buttons\\Arrow-Down-Up:12:12:0:2|t"
-- Column headings: label, x, width, sort key (none: can't be sorted by).
local COLS = {
    { L.PROF_COL_RECIPE, 34, 196, "name" }, { L.COL_LEVEL, 240, 50, "level" }, { L.PROF_COL_MADE, 290, 54 },
}

-- Click a heading to sort each section by it, again to reverse, a third time for the usual order, as
-- on the Roster. The usual order is already by level, low to high (sortKey nil), so the first click on
-- Level reverses it. Not kept after /reload.
local function ClickSort(p, key)
    if key == "level" then
        if p.sortKey then p.sortKey, p.sortDesc = nil, nil else p.sortKey, p.sortDesc = "level", true end
    elseif p.sortKey ~= key then
        p.sortKey, p.sortDesc = key, false
    elseif not p.sortDesc then
        p.sortDesc = true
    else
        p.sortKey, p.sortDesc = nil, nil
    end
    p.offset = 0
    UI.Dirty()
end

-- Item tooltip for a recipe row (the item it makes, or the enchant spell), then the skill it needs, and
-- the materials and how many of each I carry (green: enough).
-- The first time, the game may still be loading the item: when it arrives the game rebuilds its
-- tooltip from scratch and our lines go. So after each draw we look again a moment later (and when a
-- name we showed as loading arrives): fewer lines than we drew means they went, and we draw again.
-- At most MAX_REDRAWS per hover, never from inside a draw, never straight from a game event: other
-- addons load items inside the item tooltip, and redrawing on every load looped until the game ran
-- out of stack (20 Nov).
local MAX_REDRAWS = 3
local tipRow, drawing = nil, false
local redraws, expect = 0, 0     -- this hover: redraws done; lines our last draw left (0: can't tell)
local hadMats = false            -- our last draw had the materials
local waiting = {}               -- item id -> true: a material shown as loading in this hover's tooltip
local RecipeTooltip

local function Ours(r)
    return tipRow == r and r:IsShown() and GameTooltip and GameTooltip:IsShown() and GameTooltip:GetOwner() == r
end
-- free: a redraw for names that loaded (bounded by the materials shown, once each), not counted
-- against MAX_REDRAWS, so a few names arriving together can't use up the "lines gone" redraws.
local function Redraw(r, why, free)
    if not Ours(r) or (not free and redraws >= MAX_REDRAWS) then return end
    if not free then redraws = redraws + 1 end
    ns.Log("materials tooltip drawn again (" .. why .. ")")
    ns.Safe(RecipeTooltip, r)
end
-- Look again after delay: are our lines still there (or did the game have no materials yet)?
local function CheckLater(r, delay)
    C_Timer.After(delay, function()
        if not Ours(r) then return end
        if not hadMats and ns.Prof.Materials(r.rid) then
            Redraw(r, "materials ready")
        elseif expect > 0 then
            local n = ns.Public(GameTooltip:NumLines(), "number")
            if n and n < expect then Redraw(r, "lines gone") end
        end
    end)
end

function RecipeTooltip(r)
    if not GameTooltip or not r.rid or drawing then return end
    drawing = true
    local first = tipRow ~= r
    local ok2, err = pcall(function()
        if first then wipe(waiting); redraws = 0 end
        tipRow = r
        GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
        local ok = false
        if r.itemID and GameTooltip.SetItemByID then ok = pcall(GameTooltip.SetItemByID, GameTooltip, r.itemID)
        elseif GameTooltip.SetSpellByID then ok = pcall(GameTooltip.SetSpellByID, GameTooltip, r.rid) end
        if not ok then GameTooltip:AddLine(r.recipe or "") end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(not r.skill and L.PROF_NEEDS_NONE
            or string.format(r.est and L.PROF_NEEDS_EST or L.PROF_NEEDS, r.skill), 1, 1, 1)
        if r.skill and r.est then GameTooltip:AddLine(L.PROF_NEEDS_HELP, 0.6, 0.6, 0.6, true) end
        local mats = ns.Prof.Materials(r.rid)
        if mats then
            GameTooltip:AddLine(L.PROF_MATS, 1, 0.82, 0)
            for _, m in ipairs(mats) do
                local name = ns.Prof.ItemName(m.id)
                if not name then
                    name = L.PROF_MATS_LOADING
                    if waiting[m.id] == nil then waiting[m.id] = true end
                end
                local have = ns.Prof.Carried(m.id)
                local icon = C_Item and C_Item.GetItemIconByID and ns.Public(C_Item.GetItemIconByID(m.id))
                local left = (icon and ("|T" .. icon .. ":14:14|t ") or "") .. name .. " x" .. m.n
                local right = string.format(L.PROF_MATS_HAVE, have)
                if have >= m.n then GameTooltip:AddDoubleLine(left, right, 1, 1, 1, 0.3, 1, 0.4)
                else GameTooltip:AddDoubleLine(left, right, 1, 1, 1, 0.6, 0.6, 0.6) end
            end
        end
        GameTooltip:Show()
        -- How many lines are up now (0 if the game won't say: then we can't tell, and don't look).
        expect = ns.Public(GameTooltip:NumLines(), "number") or 0
        hadMats = mats ~= nil
    end)
    drawing = false
    if not ok2 then error(err, 0) end
    CheckLater(r, 0.3)
    if first then CheckLater(r, 1) end
end
-- A material shown as loading arrived: draw again on the next frame (once per material; names
-- arriving in the same frame share one redraw).
local namePending = false
ns.Listen("ITEM_LOADED", function(id)
    if waiting[id] ~= true or not tipRow then return end
    waiting[id] = false
    if namePending then return end
    namePending = true
    local r = tipRow
    C_Timer.After(0, function()
        namePending = false
        Redraw(r, "a name loaded", true)
    end)
end)

-- The Made by tick's tooltip: how many can make it, then who (me, online, offline; RefreshWho's
-- order) and their skill.
local tickRow = nil             -- the row whose tick the mouse is on
local function MadeTooltip(r)
    if not GameTooltip or not r.people then return end
    local people, online = r.people, 0
    for _, m in ipairs(people) do if m.online or m.name == ns.me then online = online + 1 end end
    GameTooltip:SetOwner(r.made, "ANCHOR_RIGHT")
    if #people == 1 and people[1].name == ns.me then
        GameTooltip:AddLine(L.PROF_MADE_YOU, 1, 0.82, 0)
    elseif #people == 1 then
        GameTooltip:AddLine(string.format(L.PROF_MADE_1, online), 1, 0.82, 0)
    else
        GameTooltip:AddLine(string.format(L.PROF_MADE_N, #people, online), 1, 0.82, 0)
    end
    local skills = ns.Prof.lines[r.line] or {}
    for i = 1, math.min(#people, MADE_MAX) do
        local m = people[i]
        local skill = skills[m.name] or 0
        local name = UI.Name(m, m.name ~= ns.me) .. (m.name == ns.me and (ns.GREY .. " (" .. L.YOU .. ")|r") or "")
        GameTooltip:AddDoubleLine(name, skill > 0 and string.format(L.ASK_SKILL, skill) or " ", 1, 1, 1, 0.7, 0.7, 0.7)
    end
    if #people > MADE_MAX then GameTooltip:AddLine(string.format(L.PROF_MADE_MORE, #people - MADE_MAX), 0.6, 0.6, 0.6) end
    GameTooltip:Show()
end
local function TickLeft(r)
    if tickRow ~= r then return end
    tickRow = nil
    r.hl:Hide()
    if GameTooltip and GameTooltip:GetOwner() == r.made then GameTooltip:Hide() end
end

local function BuildHeads(p, v)
    p.recipeHeads = {}
    for i, c in ipairs(COLS) do
        local h = CreateFrame("Button", nil, v)
        h:SetPoint("TOPLEFT", RX + c[2], -53)
        h:SetSize(c[3], 16)
        h.label = Text(h, c[1], "GameFontNormalSmall", 0, -3, c[3], c[4] and "LEFT" or "CENTER")
        h.key = c[4]
        if h.key then
            h:SetScript("OnClick", function() ClickSort(p, h.key) end)
            h:SetScript("OnEnter", function(self)
                self.label:SetTextColor(1, 1, 1)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(L.SORT_TIP, 1, 1, 1)
                GameTooltip:Show()
            end)
            h:SetScript("OnLeave", function(self)
                self.label:SetTextColor(1, 0.82, 0)
                if GameTooltip then GameTooltip:Hide() end
            end)
        end
        p.recipeHeads[i] = h
    end
end

local function BuildWho(p)
    local v = CreateFrame("Frame", nil, p)
    v:SetAllPoints()
    p.whoView = v
    p.filter = 1
    p.open = {}                 -- section -> true/false once clicked (else the default for the view)
    local box = CreateFrame("EditBox", nil, v, "InputBoxTemplate")
    box:SetSize(116, 22)
    box:SetPoint("TOPLEFT", RX + 318, 0)
    box:SetAutoFocus(false)
    box:SetMaxLetters(40)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnTextChanged", function() p.offset = 0; wipe(p.open); if p:IsShown() then UI.Dirty() end end)
    box:SetScript("OnEditFocusGained", function() p.hint:Hide() end)
    box:SetScript("OnEditFocusLost", function(self) p.hint:SetShown((self:GetText() or "") == "") end)
    p.search = box
    p.hint = Text(v, L.SEARCH_HINT_SHORT, "GameFontDisableSmall", RX + 322, -6, 110)
    p.count = Text(v, "", "GameFontDisableSmall", RX + 446, -56, 102, "RIGHT")
    -- Sections by type (bags, potions...) or by profession. Says what a click shows, and is remembered.
    p.groupBtn = Button(v, "", 112, RX + 440, 0, function()
        ns.settings.profByLine = not ns.settings.profByLine or nil
        p.offset = 0
        p.profMenu:Hide()
        p.askMenu:Hide()
        UI.Dirty()
    end)
    p.groupBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L.PROF_GROUP_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    p.groupBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    -- Filter buttons: one click narrows the list to bags, armour, potions...
    local labels = {}
    for i, f in ipairs(FILTERS) do labels[i] = f[1] end
    p.pickFilter = UI.Choice(v, labels, RX, -26, 65, function(i)
        p.filter, p.offset = i, 0
        wipe(p.open)
        if p:IsShown() then UI.Dirty() end
    end)
    p.pickFilter(1)
    local line = v:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.9, 0.76, 0.36, 0.35)
    line:SetPoint("TOPLEFT", RX, -51)
    line:SetSize(RW, 1)

    BuildHeads(p, v)
    -- Over the Shopping column: opens or closes the shopping list, with how many recipes are on it.
    p.shopBtn = Button(v, L.SHOP_OPEN_BTN, 74, RX + 346, -50, function() if ns.ShopUI then ns.ShopUI.Toggle() end end, 18)
    p.shopBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L.SHOP_TITLE)
        GameTooltip:AddLine(L.SHOP_OPEN_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    p.shopBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    -- Each row is either a section header (click to open or close it) or a recipe.
    p.rows = {}
    for i = 1, ROWS do
        local r = Row(v, RX, ROWS_Y - (i - 1) * ROW_STEP, RW, ROW_STEP - 1)
        r.band = r:CreateTexture(nil, "BACKGROUND", nil, 1)
        r.band:SetAllPoints()
        r.band:SetColorTexture(1, 0.82, 0, 0.10)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(26, 26)
        r.icon:SetPoint("LEFT", 3, 0)
        r.item = Text(r, "", "GameFontHighlightSmall", 34, -2, 202)
        r.prof = Text(r, "", "GameFontDisableSmall", 34, -15, 202)
        r.level = Text(r, "", "GameFontHighlightSmall", 240, -8, 46)
        -- Made by: a tick, grey when everyone who can make it is offline. Its tooltip lists them.
        -- (No mouse wheel of its own, so scrolling over it still scrolls the list.)
        r.made = CreateFrame("Frame", nil, r)
        r.made:SetPoint("TOPLEFT", 290, 0)
        r.made:SetSize(50, ROW_STEP - 1)
        r.made:EnableMouse(true)
        r.made.tick = r.made:CreateTexture(nil, "ARTWORK")
        r.made.tick:SetSize(18, 18)
        r.made.tick:SetPoint("CENTER", 0, 0)
        r.made.tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
        r.made:SetScript("OnEnter", function()
            if r.cat then return end
            tickRow = r
            r.hl:Show()
            MadeTooltip(r)
        end)
        r.made:SetScript("OnLeave", function() TickLeft(r) end)
        r.made:SetScript("OnHide", function() TickLeft(r) end)
        r.arrow = r:CreateTexture(nil, "ARTWORK")
        r.arrow:SetSize(14, 14)
        r.arrow:SetPoint("LEFT", 8, 0)
        r.title = Text(r, "", "GameFontNormal", 30, -7, 500)
        -- Shopping: puts the recipe on the shopping list and opens it (UI/Shopping.lua).
        r.shop = Button(r, L.SHOPPING, 74, 346, -3, function()
            if r.rid and ns.ShopUI then ns.ShopUI.Open(r.rid) end
        end, 22)
        r.shop:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(L.SHOP_ADD_TIP)
            GameTooltip:AddLine(L.SHOP_ADD_TIP2, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        r.shop:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        -- Request: post it for any crafter. Ask: whisper the first online crafter.
        r.request = Button(r, L.REQUEST, 62, 426, -3, function()
            if r.rid then p.pickView(2); p.OpenForm({ rid = r.rid, item = r.recipe }) end
        end, 22)
        -- Ask (let people pick who): one crafter online goes straight to the whisper box; more
        -- opens a list of them (highest skill first) to pick from.
        r.ask = Button(r, L.ASK, 56, 492, -3, function()
            if not r.recipe or not r.askList or #r.askList == 0 then return end
            if #r.askList == 1 then
                p.askMenu:Hide()
                p.AskCrafter(r.askList[1].name, r.recipe)
            elseif p.askMenu:IsShown() and p.askMenu.row == r then
                p.askMenu:Hide()
            else
                p.ShowAskMenu(r, i)
            end
        end, 22)
        r:SetScript("OnClick", function(self)
            if self.cat then
                p.open[self.cat] = not self.isOpen
                -- The plain list's sections stay as they were left, after a /reload too (31 Dec: they all
                -- closed again, and it looked like the recipes were gone).
                if p.filter == 1 and not p.line and (p.search:GetText() or "") == "" then
                    if type(ns.settings.profOpen) ~= "table" then ns.settings.profOpen = {} end
                    ns.settings.profOpen[self.cat] = not self.isOpen or nil
                end
                UI.Dirty()
            end
        end)
        r:SetScript("OnEnter", function(self)
            self.hl:Show()
            if not self.cat then RecipeTooltip(self) end
        end)
        r:SetScript("OnLeave", function(self)
            self.hl:Hide()
            if tipRow == self then tipRow = nil end
            if GameTooltip then GameTooltip:Hide() end
        end)
        p.rows[i] = r
    end
    -- The "Ask who?" list, under (or over, near the bottom) the row's Ask button.
    local ASK_ROWS = 8
    local menu = Box(v, 0, 0, 236, 34 + ASK_ROWS * 22)
    menu:SetFrameLevel((v:GetFrameLevel() or 1) + 30)
    menu:SetBackdropColor(0, 0, 0, 0.97)
    menu:EnableMouse(true)
    menu:Hide()
    p.askMenu = menu
    menu.title = Text(menu, L.ASK_WHO, "GameFontNormal", 10, -9, 190)
    Button(menu, "x", 22, 208, -5, function() menu:Hide() end, 20)
    menu.rows = {}
    for j = 1, ASK_ROWS do
        local row = Row(menu, 6, -30 - (j - 1) * 22, 224, 21)
        row.name = Text(row, "", "GameFontHighlightSmall", 6, -4, 150)
        row.info = Text(row, "", "GameFontDisableSmall", 158, -5, 60, "RIGHT")
        row:SetScript("OnClick", function(self)
            menu:Hide()
            if self.who and menu.recipe then p.AskCrafter(self.who, menu.recipe) end
        end)
        menu.rows[j] = row
    end
    function p.AskCrafter(name, recipe)
        local who = ns.Guild.Get(name)
        if who then ns.Whisper.Open(who, string.format(L.ASK_TEXT, FirstName(who.name), recipe)) end
    end
    function p.ShowAskMenu(r, index)
        menu.row, menu.recipe, menu.rid = r, r.recipe, r.rid
        local n = math.min(#r.askList, ASK_ROWS)
        for j, row in ipairs(menu.rows) do
            local e = r.askList[j]
            row.who = e and e.name
            if e then
                local m = ns.Guild.Get(e.name)
                row.name:SetText(m and UI.Name(m) or e.name)
                row.info:SetText(e.skill and e.skill > 0 and string.format(L.ASK_SKILL, e.skill) or "")
                row.stripe:SetColorTexture(1, 1, 1, (j % 2 == 0) and 0.04 or 0)
                row:Show()
            else
                row:Hide()
            end
        end
        menu:SetHeight(36 + n * 22)
        menu:ClearAllPoints()
        if index > ROWS / 2 then
            menu:SetPoint("BOTTOMRIGHT", r.ask, "TOPRIGHT", 0, 2)
        else
            menu:SetPoint("TOPRIGHT", r.ask, "BOTTOMRIGHT", 0, -2)
        end
        menu:Show()
    end

    p.empty = Text(v, "", "GameFontDisableSmall", RX + 6, ROWS_Y - 8, RW - 12)
    p.empty:SetWordWrap(true)
    p.empty:SetHeight(40)
    p.empty:SetJustifyV("TOP")
    p.foot = Text(v, "", "GameFontDisableSmall", RX + 4, -366, 400)
    p.foot:SetWordWrap(true)
    p.foot:SetHeight(28)
    p.foot:SetJustifyV("TOP")
    p.pager = UI.Pager(v, 594, -364, function(d) p.offset = math.max(0, p.offset + d * ROWS); UI.Dirty() end)
end

local function BuildRequests(p)
    local v = CreateFrame("Frame", nil, p)
    v:SetAllPoints()
    p.reqView = v

    p.cards = {}
    for i = 1, CARDS do
        local c = Box(v, RX, -30 - (i - 1) * 64, RW, 60)
        c.item = Text(c, "", "GameFontNormal", 10, -8, 300)
        c.when = Text(c, "", "GameFontDisableSmall", 378, -9, 164, "RIGHT")
        c.who = Text(c, "", "GameFontHighlightSmall", 10, -25, 532)
        c.status = Text(c, "", "GameFontHighlightSmall", 10, -41, 300)
        -- Done: with two or more on it, first tick who made it (History says so).
        c.done = Button(c, L.DONE, 64, 402, -34, function()
            if not c.key then return end
            local pick = p.picking
            if pick and pick.key == c.key then
                local mk = {}
                for name in pairs(pick.mk) do mk[#mk + 1] = name end
                p.picking = nil
                ns.Requests.Finish(c.key, "done", mk)
                return
            end
            local store = ns.Requests.Store()
            local r = store and store[c.key]
            if r and #ns.Requests.Claimers(r) >= 2 then
                p.picking = { key = c.key, mk = {} }
                UI.Dirty()
            else
                p.picking = nil
                ns.Requests.Finish(c.key, "done")
            end
        end, 20)
        c.cancel = Button(c, L.CANCEL, 72, 470, -34, function()
            if not c.key then return end
            if p.picking and p.picking.key == c.key then p.picking = nil; UI.Dirty(); return end
            ns.Requests.Finish(c.key, "cancel")
        end, 20)
        -- One tick per guildie on it, up to five (the most a request can credit, Requests.lua).
        c.makers = {}
        for j = 1, 5 do
            local box, label = UI.Check(c, "", 6 + (j - 1) * 78, -36, false, function(on)
                local pick, name = p.picking, c.makers[j].name
                if pick and name then pick.mk[name] = on or nil end
            end)
            label:SetWidth(48)
            label:SetWordWrap(false)
            label:SetJustifyH("LEFT")
            c.makers[j] = { box = box, label = label }
        end
        c.claim = Button(c, L.ILL_MAKE_IT, 92, 374, -34, function() if c.key then ns.Requests.Claim(c.key, not c.claimed) end end, 20)
        c.whisper = Button(c, L.WHISPER, 70, 472, -34, function()
            local m = c.owner and ns.Guild.Get(c.owner)
            if m then ns.Whisper.Open(m, string.format(L.REQUEST_WHISPER, FirstName(m.name), c.itemName or "")) end
        end, 20)
        c.modX = UI.ModRemove(c, RW - 72, -5, function() return c.key end, function(k) ns.Requests.ModRemove(k) end)
        c:EnableMouseWheel(true)
        c:SetScript("OnMouseWheel", function(_, delta) p.reqOffset = math.max(0, (p.reqOffset or 0) - delta); UI.Dirty() end)
        p.cards[i] = c
    end
    p.reqEmpty = Text(v, L.NO_REQUESTS, "GameFontDisableSmall", RX + 6, -36, RW - 12)
    p.reqEmpty:SetWordWrap(true)
    p.reqEmpty:SetHeight(40)
    p.reqEmpty:SetJustifyV("TOP")
    p.reqPager = UI.Pager(v, 594, -352, function(d) p.reqOffset = math.max(0, (p.reqOffset or 0) + d * CARDS); UI.Dirty() end)
    p.reqFoot = Text(v, L.REQUESTS_FOOT, "GameFontDisableSmall", RX + 4, -356, 400)
    p.reqFoot:SetWordWrap(true)
    p.reqFoot:SetHeight(40)
    p.reqFoot:SetJustifyV("TOP")

    -- The new-request form (over the list).
    local f = CreateFrame("Frame", nil, v)
    f:SetAllPoints()
    f:Hide()
    p.formFrame = f
    -- Opens it empty (a cancelled one's text doesn't come back), with the recipe if one was picked.
    function p.OpenForm(form)
        p.form = form
        f.item:SetText(form.rid and "" or (form.item or ""))
        f.note:SetText("")
        UI.Dirty()
    end
    Header(f, L.NEW_REQUEST, RX, -30, RW)
    Text(f, L.REQUEST_ITEM, "GameFontHighlightSmall", RX + 4, -58)
    f.item = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.item:SetSize(300, 20)
    f.item:SetPoint("TOPLEFT", RX + 110, -54)
    f.item:SetAutoFocus(false)
    f.item:SetMaxLetters(50)
    f.item:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.item:SetScript("OnEnterPressed", function(self)
        -- Enter picks the first suggestion, if there is one.
        local first = f.sugg[1]
        if first:IsShown() and first.id then first:Click() end
        self:ClearFocus()
    end)
    f.item:SetScript("OnTextChanged", function(self, userInput) if userInput then UI.Dirty() end end)
    -- Drop an item from your bags on the box: its name, and the recipe if a guildie knows it.
    local function TakeDrop()
        if not p.form then return end
        local kind, _, link = GetCursorInfo()
        if kind ~= "item" or type(link) ~= "string" then return end
        local name = link:match("%[(.-)%]")
        ClearCursor()
        if not name then return end
        local rid = ns.Requests.RecipeFor(name)
        p.form.rid, p.form.item = rid, name
        f.item:SetText(name)
        f.item:ClearFocus()
        UI.Dirty()
    end
    f.item:SetScript("OnReceiveDrag", TakeDrop)
    f.item:SetScript("OnMouseUp", function() if GetCursorInfo() then TakeDrop() end end)
    f.fixed = Text(f, "", "GameFontNormal", RX + 112, -58, 290)
    -- Under the picked item, on its own line (it was cut off after the name).
    f.pickedNote = Text(f, ns.GREEN .. L.RECIPE_PICKED .. "|r", "GameFontHighlightSmall", RX + 112, -76, 370)
    f.change = Button(f, L.CHANGE, 70, RX + 410, -55, function()
        if not p.form then return end
        p.form.rid, p.form.item = nil, nil
        f.item:SetText("")
        UI.Dirty()
    end, 20)
    f.dropHint = Text(f, L.REQUEST_ITEM_HINT, "GameFontDisableSmall", RX + 112, -76, 370)

    -- Suggestions as you type: recipes from the guild's lists (and mine). Click one to pick it.
    f.suggBox = Box(f, RX + 106, -74, 380, 6 * 22 + 8)
    f.suggBox:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
    f.suggBox:SetBackdropColor(0, 0, 0, 0.95)
    f.suggBox:Hide()
    f.sugg = {}
    for i = 1, 6 do
        local r = Row(f.suggBox, 4, -4 - (i - 1) * 22, 372, 21)
        r.name = Text(r, "", "GameFontHighlightSmall", 4, -4, 230)
        r.info = Text(r, "", "GameFontDisableSmall", 236, -4, 132, "RIGHT")
        r:SetScript("OnClick", function(self)
            if not self.id or not p.form then return end
            p.form.rid, p.form.item = self.id, self.recipe
            f.item:SetText(self.recipe)
            f.item:ClearFocus()
            UI.Dirty()
        end)
        f.sugg[i] = r
    end
    Text(f, L.REQUEST_HOW_MANY, "GameFontHighlightSmall", RX + 4, -88)
    f.minus = Button(f, "-", 20, RX + 104, -84, function() if p.form then p.form.n = math.max(1, (p.form.n or 1) - 1); UI.Dirty() end end, 20)
    -- The number can be typed too (1-20): click it, type, Enter or click away.
    f.n = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.n:SetSize(22, 20)
    f.n:SetPoint("TOPLEFT", RX + 131, -84)
    f.n:SetAutoFocus(false)
    f.n:SetNumeric(true)
    f.n:SetMaxLetters(2)
    f.n:SetJustifyH("CENTER")
    local function TypedCount(self)
        if not p.form then return end
        local n = math.floor(tonumber(self:GetText()) or 0)
        p.form.n = math.max(1, math.min(20, n))
        self:SetText(tostring(p.form.n))
        self:ClearFocus()
        UI.Dirty()
    end
    f.n:SetScript("OnEnterPressed", TypedCount)
    f.n:SetScript("OnEditFocusLost", TypedCount)
    f.n:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.plus = Button(f, "+", 20, RX + 156, -84, function() if p.form then p.form.n = math.min(20, (p.form.n or 1) + 1); UI.Dirty() end end, 20)
    Text(f, L.NOTE, "GameFontHighlightSmall", RX + 4, -118)
    f.note = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.note:SetSize(370, 20)
    f.note:SetPoint("TOPLEFT", RX + 110, -114)
    f.note:SetAutoFocus(false)
    f.note:SetMaxLetters(80)
    f.note:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.note:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    f.noteHint = Text(f, L.REQUEST_NOTE_HINT, "GameFontDisableSmall", RX + 112, -138, 370)
    f.post = Button(f, L.POST, 110, RX, -164, function()
        -- A typed name that matches a recipe exactly is linked to it (so its crafters hear about it).
        if not p.form then return end
        local typed = f.item:GetText() or ""
        local rid = p.form.rid or ns.Requests.RecipeFor(typed)
        local key, why = ns.Requests.Post(rid, typed, p.form.n or 1, f.note:GetText() or "")
        if key then
            p.form = nil
            f.item:SetText(""); f.note:SetText("")
            UI.Dirty()
        else
            ns.Print(why == "full" and L.REQUEST_FULL or L.REQUEST_NEEDS_ITEM)
        end
    end, 24)
    f.cancel = Button(f, L.CANCEL, 90, RX + 120, -164, function() p.form = nil; UI.Dirty() end, 24)
    local tip = Text(f, L.REQUEST_TIP, "GameFontDisableSmall", RX + 4, -200, RW - 8)
    tip:SetWordWrap(true)
    tip:SetHeight(56)
    tip:SetJustifyV("TOP")
end

-- History: finished requests and each guildie's record, so the system isn't abused.
local HROWS = 11
local OUTCOME = { done = "|cff40ff40", cancel = "|cff9d9d9d", expired = "|cffff8040" }

local function BuildHistory(p)
    local v = CreateFrame("Frame", nil, p)
    v:SetAllPoints()
    p.histView = v
    p.histOffset = 0
    local box = CreateFrame("EditBox", nil, v, "InputBoxTemplate")
    box:SetSize(226, 22)
    box:SetPoint("TOPLEFT", RX + 318, 0)
    box:SetAutoFocus(false)
    box:SetMaxLetters(40)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnTextChanged", function(self)
        p.histHint:SetShown((self:GetText() or "") == "")
        p.histOffset = 0
        if p:IsShown() then UI.Dirty() end
    end)
    p.histFilter = box
    p.histHint = Text(v, L.HISTORY_FILTER_HINT, "GameFontDisableSmall", RX + 322, -6, 220)
    p.histSummary = Text(v, "", "GameFontHighlightSmall", RX + 4, -30, RW - 8)
    p.histSummary:SetWordWrap(true)
    p.histSummary:SetHeight(26)
    p.histSummary:SetJustifyV("TOP")
    p.histRows = {}
    for i = 1, HROWS do
        local r = Row(v, RX, -58 - (i - 1) * 26, RW, 24)
        r.item = Text(r, "", "GameFontHighlightSmall", 4, -1, 392)
        r.when = Text(r, "", "GameFontDisableSmall", 402, -1, 146, "RIGHT")
        r.what = Text(r, "", "GameFontDisableSmall", 4, -12, 544)
        -- Click a row to see that guildie's record.
        r:SetScript("OnClick", function(self)
            if self.owner then box:SetText(self.owner); UI.Dirty() end
        end)
        p.histRows[i] = r
    end
    p.histEmpty = Text(v, L.HISTORY_EMPTY, "GameFontDisableSmall", RX + 6, -64, RW - 12)
    p.histPager = UI.Pager(v, 594, -350, function(d) p.histOffset = math.max(0, p.histOffset + d * HROWS); UI.Dirty() end)
end

local function RefreshHistory(p)
    local R = ns.Requests
    local filter = p.histFilter:GetText() or ""
    local who = R.WhoIs(filter)
    if who then
        local s = R.Record(who)
        local m = ns.Guild.Get(who)
        p.histSummary:SetText(string.format(L.RECORD, m and UI.Name(m) or who, s.asked, s.done, s.cancel, s.expired, s.open, s.made)
            .. (s.letDown > 0 and ("  " .. "|cffff8040" .. string.format(L.RECORD_LETDOWN, s.letDown) .. "|r") or ""))
    else
        local list = R.History(p.line, "")
        local n = { done = 0, cancel = 0, expired = 0 }
        for _, r in ipairs(list) do n[R.Outcome(r)] = n[R.Outcome(r)] + 1 end
        p.histSummary:SetText(string.format(L.HISTORY_SUMMARY, #list, n.done, n.cancel, n.expired))
    end
    local list = R.History(p.line, who and "" or filter)
    if who then
        local mine = {}
        for _, r in ipairs(list) do if r.owner == who or (r.cl and r.cl[who]) then mine[#mine + 1] = r end end
        list = mine
    end
    local now = GetServerTime()
    local off = math.min(p.histOffset, math.max(0, #list - HROWS))
    p.histOffset = off
    p.histEmpty:SetShown(#list == 0)
    p.histPager.Set(off + 1, math.min(#list, off + HROWS), #list)
    for i, row in ipairs(p.histRows) do
        local r = list[off + i]
        row.owner = r and r.owner
        if r then
            local outcome = R.Outcome(r)
            row.item:SetText(R.ItemName(r) .. (r.n > 1 and (ns.GREY .. "  x" .. r.n .. "|r") or "")
                .. "   " .. ns.GREY .. L.ASKED_BY .. "|r " .. MemberName(r.owner))
            row.when:SetText(string.format(L.AGO, Ago(now - r.ended)))
            local claimers = R.Claimers(r)
            local names = {}
            local made = (outcome == "done" and r.mk) and R.Makers(r) or claimers
            for _, n in ipairs(outcome == "done" and made or claimers) do names[#names + 1] = MemberName(n) end
            local text = OUTCOME[outcome] .. (L["OUTCOME_" .. outcome:upper()]) .. "|r"
            if outcome == "done" and #names > 0 then
                text = text .. "  " .. string.format(L.MADE_BY, table.concat(names, ", "))
            elseif outcome == "expired" and #names > 0 then
                text = text .. "  " .. "|cffff8040" .. string.format(L.SAID_THEYD_MAKE, table.concat(names, ", ")) .. "|r"
            end
            row.what:SetText(text)
            row.stripe:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0)
            row:Show()
        else
            row:Hide()
        end
    end
end

local thePage
local function Build(p)
    thePage = p
    p.line = nil                -- nil = all professions
    p.offset, p.reqOffset = 0, 0
    p.view = 1
    p.histOffset = 0
    function p.pickView(i)
        p.view = i
        p.picking, p.form = nil, nil
        if p.profMenu then p.profMenu:Hide() end
        if p.askMenu then p.askMenu:Hide() end
        if p:IsShown() then UI.Dirty() end
    end
    BuildSide(p)
    BuildWho(p)
    BuildRequests(p)
    BuildHistory(p)
    p.pickView(1)
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, delta)
        if p.view == 1 then p.offset = math.max(0, p.offset - delta * 3)
        elseif p.view == 2 then p.reqOffset = math.max(0, p.reqOffset - delta)
        elseif p.view == 3 then p.histOffset = math.max(0, p.histOffset - delta * 3) end
        UI.Dirty()
    end)
end

---------------------------------------------------------------------------------------------------
-- Refresh

local function RefreshSide(p)
    local P, R = ns.Prof, ns.Requests
    p.viewTitle:SetText(VIEW_NAMES[p.view] or "")
    for i, c in ipairs(p.viewCards) do c.SetPicked(i == p.view) end
    local on = ns.settings.pop.request == true
    p.reqAlert.SetActive(on)
    p.reqAlert.text:SetText(on and (ns.GREEN .. L.Q_ALERT_ON .. "|r") or (ns.GREY .. L.Q_ALERT_OFF .. "|r"))
    p.reqAlert.pts:SetText(on and L.Q_ALERT_CLICK_OFF or L.Q_ALERT_CLICK_ON)
    -- Recipes: which professions, how many recipes or crafters.
    local rc = p.viewCards[1]
    local entry = p.line and P.lines[p.line]
    if entry then
        rc.icon:SetTexture(P.LineIcon(p.line))
        rc.text:SetText(P.LineName(p.line))
        local n = 0
        for _ in pairs(entry) do n = n + 1 end
        rc.pts:SetText(string.format(L.PROF_CARD_LINE, n or 0))
    else
        rc.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
        rc.text:SetText(L.PROF_ALL)
        rc.pts:SetText(string.format(L.PROF_CARD_ALL, P.RecipeCount()))
    end
    -- Requests: how many open, how many I could make.
    local open, canMake = R.List(p.line), 0
    for _, r in ipairs(open) do if r.owner ~= ns.me and R.ICanMake(r) then canMake = canMake + 1 end end
    p.viewCards[2].text:SetText(#open > 0 and string.format(L.REQ_CARD_OPEN, #open) or (ns.GREY .. L.REQ_CARD_NONE .. "|r"))
    p.viewCards[2].pts:SetText(canMake > 0 and (ns.GOLD .. string.format(L.REQ_CARD_CAN, canMake) .. "|r") or "")
    -- History: how many finished, how many made.
    local hist, made = R.History(p.line, ""), 0
    for _, r in ipairs(hist) do if R.Outcome(r) == "done" then made = made + 1 end end
    p.viewCards[3].text:SetText(string.format(L.HIST_CARD_N, #hist))
    p.viewCards[3].pts:SetText(string.format(L.HIST_CARD_MADE, made))
    local unread = P.Sharing() and P.Unread() or {}
    if #unread > 0 then
        local names = #unread == 1 and unread[1]
            or (table.concat(unread, ", ", 1, #unread - 1) .. " " .. L.AND .. " " .. unread[#unread])
        p.note.text:SetText(string.format(#unread == 1 and L.PROF_OPEN_YOURS or L.PROF_OPEN_YOURS_N, names))
    end
    p.note:SetShown(#unread > 0)
    local lines = P.Lines()
    for i, r in ipairs(p.lineRows) do
        local item = (i == 1) and { all = true } or lines[i - 1]
        if item then
            if item.all then
                r.line = nil
                r.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
                r.name:SetText(L.PROF_ALL)
                r.info:SetText(string.format(L.PROF_ALL_INFO, P.RecipeCount()))
            else
                r.line = item.line
                r.icon:SetTexture(P.LineIcon(item.line))
                r.name:SetText(P.LineName(item.line))
                r.info:SetText(string.format(L.PROF_INFO, item.count, item.count == 1 and L.GUILDIE or L.GUILDIES, item.top))
            end
            r.sel:SetShown(r.line == p.line)
            r.stripe:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0)
            r:Show()
        else
            r:Hide()
        end
    end
    if p.line and not P.lines[p.line] then p.line = nil end
    p.profBtn:SetText((p.line and P.LineName(p.line) or L.PROF_ALL) .. "  v")
end

-- The sections that have recipes, in order: types in Prof.CATS order, or professions by name.
local function Sections(byLine, has)
    local out = {}
    if not byLine then
        for _, cat in ipairs(ns.Prof.CATS) do if has[cat] then out[#out + 1] = cat end end
        return out
    end
    for id in pairs(has) do out[#out + 1] = id end
    table.sort(out, function(a, b)
        local an, bn = ns.Prof.LineName(a), ns.Prof.LineName(b)
        if an ~= bn then return an < bn end
        return a < b
    end)
    return out
end

-- The rows to show: section headers, and the recipes of open sections. With nothing searched or
-- filtered, sections start closed (a short list of what the guild makes); otherwise open. By
-- profession with one picked in the menu, its only section starts open too.
-- Two passes: count each section (no tables), then gather recipes only for open sections. With
-- every section closed (the usual first look), a 600-crafter guild's ~5000 recipes cost one loop.
local counts, gathered = {}, {}
local function WhoRows(p, list, query)
    local filter = FILTERS[p.filter] or FILTERS[1]
    local all = p.filter == 1
    local byLine = ns.settings.profByLine == true
    local field = byLine and "line" or "cat"        -- what a recipe's section is
    wipe(counts)
    local total = 0
    for _, e in ipairs(list) do
        if all or filter[e.cat] then
            counts[e[field]] = (counts[e[field]] or 0) + 1
            total = total + 1
        end
    end
    local sections = Sections(byLine, counts)
    local openByDefault = query ~= "" or not all or total <= 15 or (byLine and p.line ~= nil)
    local left = query == "" and all and not p.line and type(ns.settings.profOpen) == "table" and ns.settings.profOpen or nil
    local rows, anyOpen = {}, false
    local isOpen = {}
    for _, s in ipairs(sections) do
        local open = p.open[s]
        if open == nil then open = openByDefault or (left ~= nil and left[s] == true) end
        isOpen[s] = open
        if open then anyOpen = true end
    end
    wipe(gathered)
    if anyOpen then
        for _, e in ipairs(list) do
            local s = e[field]
            if isOpen[s] and (all or filter[e.cat]) then
                local c = gathered[s]
                if not c then c = {}; gathered[s] = c end
                c[#c + 1] = e
            end
        end
    end
    for _, s in ipairs(sections) do
        rows[#rows + 1] = { header = s, n = counts[s], open = isOpen[s] }
        local c = gathered[s]
        if c then for _, e in ipairs(c) do rows[#rows + 1] = e end end
    end
    return rows, total, anyOpen
end

local function CatName(cat) return L["CAT_" .. cat:upper()] or cat end

local QualityHex = UI.QualityHex

local function RefreshWho(p)
    local nShop = ns.Shop and ns.Shop.Count() or 0
    p.shopBtn:SetText(nShop > 0 and string.format(L.SHOP_OPEN_BTN_N, nShop) or L.SHOP_OPEN_BTN)
    if ns.ShopUI and ns.ShopUI.IsShown() then p.shopBtn:LockHighlight() else p.shopBtn:UnlockHighlight() end
    local P = ns.Prof
    -- The Ask list goes when its row now shows something else (a search, a scroll).
    if p.askMenu:IsShown() and (not p.askMenu.row:IsShown() or p.askMenu.row.rid ~= p.askMenu.rid) then p.askMenu:Hide() end
    local byLine = ns.settings.profByLine == true
    p.groupBtn:SetText(byLine and L.PROF_BY_TYPE or L.PROF_BY_LINE)
    local query = p.search:GetText() or ""
    p.hint:SetShown(query == "" and not p.search:HasFocus())
    local list, total, anyOpen = WhoRows(p, P.Search(p.line, query, p.sortKey or "level", p.sortDesc), query)
    local maxOffset = math.max(0, #list - ROWS)
    if p.offset > maxOffset then p.offset = maxOffset end
    p.count:SetText(string.format(L.FOUND, total))
    p.pager.Set(p.offset + 1, math.min(#list, p.offset + ROWS), #list)
    local empty = ""
    if total == 0 then empty = (query == "" and p.filter == 1) and L.PROF_EMPTY or L.PROF_NONE_HERE end
    p.empty:SetText(empty)
    for i, h in ipairs(p.recipeHeads) do
        local on = h.key and h.key == (p.sortKey or "level")
        h.label:SetText(COLS[i][1] .. (on and (p.sortDesc and DOWN or UP) or ""))
    end
    for i, r in ipairs(p.rows) do
        local e = list[p.offset + i]
        local header = e ~= nil and e.header ~= nil
        if e then
            r.band:SetShown(header)
            r.arrow:SetShown(header)
            r.title:SetShown(header)
            r.icon:SetShown(not header)
            r.item:SetShown(not header)
            r.prof:SetShown(not header)
            r.level:SetShown(not header)
            r.shop:SetShown(not header)
            if header then r.made:Hide() end
            r.request:SetShown(not header)
            r.ask:SetShown(not header)
        end
        if header then
            r.cat, r.isOpen = e.header, e.open
            r.rid, r.recipe, r.itemID, r.askTo, r.askList = nil, nil, nil, nil, nil
            r.skill, r.est, r.line, r.people = nil, nil, nil, nil
            r.arrow:SetTexture(e.open and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
            r.title:SetText((byLine and P.LineName(e.header) or CatName(e.header)) .. ns.GREY .. "  (" .. e.n .. ")|r")
            r.stripe:SetColorTexture(1, 1, 1, 0)
            r:Show()
        elseif e then
            r.cat, r.isOpen = nil, nil
            r.recipe, r.rid, r.itemID = e.name, e.id, e.item
            r.skill, r.est, r.line = e.skill, e.est, e.line
            r.icon:SetTexture(e.icon)
            local hex = QualityHex(e.item)
            r.item:SetText(hex and ("|c" .. hex .. e.name .. "|r") or e.name)
            r.prof:SetText(byLine and CatName(e.cat) or P.LineName(e.line))     -- the one the section doesn't say
            r.level:SetText(not e.skill and (ns.GREY .. L.PROF_NO_LEVEL .. "|r")
                or e.est and (ns.GREY .. string.format(L.PROF_EST, e.skill) .. "|r") or tostring(e.skill))
            local people, around = {}, false
            for _, name in ipairs(e.crafters) do
                local m = ns.Guild.Get(name)
                if m then
                    people[#people + 1] = m
                    if m.online or m.name == ns.me then around = true end
                end
            end
            table.sort(people, function(a, b)
                local am, bm = a.name == ns.me, b.name == ns.me
                if am ~= bm then return am end
                if a.online ~= b.online then return a.online end
                return a.name < b.name
            end)
            r.people = people
            r.made:SetShown(#people > 0)
            r.made.tick:SetDesaturated(not around)
            r.made.tick:SetAlpha(around and 1 or 0.6)
            -- Who Ask can whisper: the crafters online (not me), highest skill first.
            local skills = P.lines[e.line] or {}
            local askList = {}
            for _, m in ipairs(people) do
                if m.online and m.name ~= ns.me then askList[#askList + 1] = { name = m.name, skill = skills[m.name] or 0 } end
            end
            table.sort(askList, function(a, b)
                if a.skill ~= b.skill then return a.skill > b.skill end
                return a.name < b.name
            end)
            r.askList = askList
            r.askTo = askList[1] and askList[1].name
            r.ask:SetEnabled(#askList > 0)
            r.ask:SetText(#askList > 1 and string.format(L.ASK_N, #askList) or L.ASK)
            r.stripe:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0)
            r:Show()
        else
            r:Hide()
        end
    end
    -- The mouse is on a tick: its tooltip follows what the row shows now (a scroll, someone logging on).
    if tickRow then
        local r = tickRow
        if r:IsShown() and r.made:IsShown() and r.people then
            if GameTooltip and GameTooltip:GetOwner() == r.made then MadeTooltip(r) end
        else
            TickLeft(r)
        end
    end
    local foot = (total > 0 and not anyOpen) and L.PROF_FOOT_CLOSED or L.PROF_FOOT
    if not P.Sharing() and next(P.MyData().profs) then foot = L.PROF_YOURS_HIDDEN end
    p.foot:SetText(foot)
end

local function RefreshRequests(p)
    local R = ns.Requests
    local inForm = p.form ~= nil
    p.formFrame:SetShown(inForm)
    p.reqFoot:SetShown(not inForm)
    if inForm then
        for _, c in ipairs(p.cards) do c:Hide() end
        p.reqEmpty:Hide()
        p.reqPager.Set(1, 1, 1)
        local f, form = p.formFrame, p.form
        local fixed = form.rid ~= nil
        f.item:SetShown(not fixed)
        f.fixed:SetShown(fixed)
        f.change:SetShown(fixed)
        f.dropHint:SetShown(not fixed)
        f.fixed:SetText(fixed and (form.item or "") or "")
        f.pickedNote:SetShown(fixed)
        -- Suggestions while typing (two letters or more).
        local typed = (not fixed) and strtrim(f.item:GetText() or "") or ""
        local found = (#typed >= 2) and ns.Prof.Search(nil, typed) or {}
        if #found == 1 and strlower(found[1].name) == strlower(typed) then found = {} end   -- already exact
        f.suggBox:SetShown(#found > 0)
        for i, r in ipairs(f.sugg) do
            local e = found[i]
            r.id, r.recipe = e and e.id, e and e.name
            if e then
                r.name:SetText(e.name)
                r.info:SetText(ns.Prof.LineName(e.line) .. "  " .. ns.GREY .. string.format(L.N_CRAFTERS, #e.crafters) .. "|r")
                r:Show()
            else
                r:Hide()
            end
        end
        if not f.n:HasFocus() then f.n:SetText(tostring(form.n or 1)) end
        f.minus:SetEnabled((form.n or 1) > 1)
        f.plus:SetEnabled((form.n or 1) < 20)
        return
    end
    local list = R.List(p.line)
    local now = GetServerTime()
    local off = math.min(p.reqOffset or 0, math.max(0, #list - CARDS))
    p.reqOffset = off
    p.reqEmpty:SetShown(#list == 0)
    p.reqPager.Set(off + 1, math.min(#list, off + CARDS), #list)
    for i, c in ipairs(p.cards) do
        local r = list[off + i]
        c.key = r and r.key
        if r then
            local name = R.ItemName(r)
            local mine = r.owner == ns.me
            c.owner, c.itemName = r.owner, name
            c.item:SetText(name .. (r.n > 1 and (ns.GREY .. "  x" .. r.n .. "|r") or ""))
            c.when:SetText(string.format(L.POSTED_AGO, Ago(now - (r.at or now))))
            local line = R.Line(r)
            c.who:SetText(string.format(L.REQUEST_FOR, mine and L.YOU or MemberName(r.owner))
                .. (line and (ns.GREY .. "  " .. ns.Prof.LineName(line) .. "|r") or "")
                .. (r.note ~= "" and ("   \"" .. r.note .. "\"") or ""))
            local claimers = R.Claimers(r)
            c.claimed = r.cl and r.cl[ns.me] ~= nil
            local status
            if #claimers > 0 then
                local names = {}
                for _, n in ipairs(claimers) do names[#names + 1] = (n == ns.me) and L.YOU or MemberName(n) end
                status = ns.GREEN .. string.format(L.ON_IT, table.concat(names, ", ")) .. "|r"
            elseif not mine and R.ICanMake(r) then
                status = ns.GOLD .. L.YOU_CAN_MAKE .. "|r"
            else
                local can = R.Crafters(r)
                status = #can > 0 and (ns.GREY .. string.format(L.CAN_MAKE_IT, #can) .. "|r") or (ns.GREY .. L.NOBODY_YET .. "|r")
            end
            local picking = mine and p.picking and p.picking.key == r.key
            if picking then
                c.who:SetText(ns.GOLD .. L.WHO_MADE_IT .. "|r")
                status = ""
            end
            for j, mk in ipairs(c.makers) do
                local maker = picking and claimers[j]
                mk.name = maker or nil
                mk.box:SetShown(maker and true or false)
                mk.label:SetShown(maker and true or false)
                if maker then
                    mk.label:SetText(FirstName(maker))
                    mk.box:SetChecked(p.picking.mk[maker] == true)
                end
            end
            c.status:SetText(status)
            c.done:SetShown(mine)
            c.cancel:SetShown(mine)
            c.cancel:SetText(picking and L.BACK or L.CANCEL)
            c.claim:SetShown(not mine)
            c.whisper:SetShown(not mine and ns.Guild.Get(r.owner) ~= nil)
            c.claim:SetText(c.claimed and L.CANT_AFTER_ALL or L.ILL_MAKE_IT)
            local mod = not mine and not r.x and R.CanRemove()
            c.modX.Sync(mod)
            c.when:SetPoint("TOPLEFT", mod and 306 or 378, -9)
            c:Show()
        else
            c:Hide()
        end
    end
end

local function Refresh(p)
    RefreshSide(p)
    p.whoView:SetShown(p.view == 1)
    p.reqView:SetShown(p.view == 2)
    p.histView:SetShown(p.view == 3)
    if p.view == 1 then RefreshWho(p) elseif p.view == 2 then RefreshRequests(p) else RefreshHistory(p) end
end

UI.AddPage("professions", Build, Refresh)

-- Home's "Craft requests open" box opens the Requests view.
function UI.ShowRequests()
    if thePage and thePage.pickView then thePage.pickView(2) end
end
ns.Listen("PROFS", UI.Dirty)
ns.Listen("REQUESTS", UI.Dirty)
ns.Listen("ALTS", UI.Dirty)
