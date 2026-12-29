-- Calendar tab (from the mock-up): the month on the left, the chosen day's events on the right with
-- Going / Maybe / Can't, and a form for a new event (or editing your own).
local ADDON, ns = ...
local L = ns.L
local UI = ns.UI
local Text, Button, Box = UI.Text, UI.Button, UI.Box

local CELL_W, CELL_H = 64, 50
local X = 474
local RIGHT_W = 262
-- The day's event cards: a scrolling list, the scroll bar to the right of the cards.
local CARD_W, CARD_H, CARD_STEP = RIGHT_W - 16, 176, 180
local IW = CARD_W - 24          -- text width inside a card
local VIEW_H = 380              -- two cards and the top of a third (so it's clear there's more)
-- Levelling and other (older versions) show as social (Calendar.ShownKind).
local KIND = {
    s = { "ffff80ff", L.KIND_SOCIAL }, d = { "ffff9933", L.KIND_DUNGEON }, r = { "ffff5050", L.KIND_RAID },
}
local function KindOf(e) return KIND[ns.Calendar.ShownKind(e.k)] or KIND.s end
local KIND_ORDER = { "s", "d", "r" }
local KIND_READY = { s = true, d = true }           -- raid: the Raids tab posts them
local ROLE_ICON = {
    t = "|TInterface\\Icons\\INV_Shield_06:14|t",
    h = "|TInterface\\Icons\\Spell_Holy_Heal:14|t",
    d = "|TInterface\\Icons\\INV_Sword_04:14|t",
}
local MINUTES = { 0, 15, 30, 45 }
local FIRST_Y = -102            -- the event form: where the rows under Event type and Time start

-- "7:30pm" in the player's local time.
function UI.TimeText(at)
    local t = date("*t", at)
    local h = t.hour % 12
    if h == 0 then h = 12 end
    return string.format("%d:%02d%s", h, t.min, t.hour < 12 and "am" or "pm")
end

-- "Tonight", "Tomorrow" or "Wed 12 Nov".
function UI.DayText(at)
    local t, now = date("*t", at), date("*t")
    local today = time({ year = now.year, month = now.month, day = now.day, hour = 12 })
    local that = time({ year = t.year, month = t.month, day = t.day, hour = 12 })
    local days = math.floor((that - today) / 86400 + 0.5)
    if days == 0 then return L.TODAY end
    if days == 1 then return L.TOMORROW end
    return date("%a %d %b", at)
end

local function Noon(y, m, d) return time({ year = y, month = m, day = d, hour = 12 }) end
local function Key(t) return date("%Y-%m-%d", t) end

-- A day's events: the guild's (Calendar.OnDay) and, while Discord raids show, Discord's raids
-- (RaidPlan.OnDay: { plan, key = "d:<id>", at }, no e). By time.
local function DayItems(y, m, d)
    local evs = ns.Calendar.OnDay(y, m, d)
    local dr = ns.RaidPlan.OnDay(y, m, d)
    if #dr == 0 then return evs end
    local out = {}
    for _, it in ipairs(evs) do out[#out + 1] = it end
    for _, it in ipairs(dr) do out[#out + 1] = it end
    table.sort(out, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.key < b.key end)
    return out
end

-- A Discord raid's name with its icon (size = the icon's size).
local function DiscordName(plan, size)
    local info = ns.RaidData.BY_CODE[plan.rd or ""]
    return ns.RaidData.IconText(info, size) .. " " .. (info and info.name or plan.title)
end

-- "Org bank (Orgrimmar)", "Orgrimmar", "Org bank", or nil: an event's meeting place in words.
function UI.PlaceText(e)
    local pl, pm = ns.Calendar.Place(e)
    local zone = pm and UI.Place.MapName(pm)
    if pl and zone and pl ~= zone then return pl .. " (" .. zone .. ")" end
    return pl or zone
end

-- An event's tooltip: its title, when, and the note (the card doesn't show the note).
function UI.EventTip(owner, e, at)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local k = KindOf(e)
    GameTooltip:AddLine("|c" .. k[1] .. e.title .. "|r")
    GameTooltip:AddLine(UI.DayText(at) .. " " .. UI.TimeText(at) .. "   " .. k[2], 0.62, 0.62, 0.62)
    local place = UI.PlaceText(e)
    if place then GameTooltip:AddLine(L.PLACE .. " " .. place, 0.4, 1, 0.4, true) end
    if e.note and e.note ~= "" then GameTooltip:AddLine(e.note, 1, 1, 1, true) end
    GameTooltip:Show()
end

local function Names(list)
    local out = {}
    for _, name in ipairs(list) do
        local m = ns.Guild.Get(name)
        out[#out + 1] = m and UI.Name(m) or name
    end
    return table.concat(out, ", ")
end

local function Stepper(parent, label, x, y, get, set, lw)
    local s = {}
    lw = lw or 34
    s.label = Text(parent, label, "GameFontHighlightSmall", x, y - 4, lw)
    s.minus = Button(parent, "-", 18, x + lw, y, function() set(-1) end, 18)
    s.value = Text(parent, "", "GameFontHighlight", x + lw + 20, y - 3, 22, "CENTER")
    s.plus = Button(parent, "+", 18, x + lw + 44, y, function() set(1) end, 18)
    function s.Refresh() s.value:SetText(tostring(get())) end
    function s.SetShown(v) for _, w in ipairs({ s.label, s.minus, s.value, s.plus }) do w:SetShown(v) end end
    return s
end

---------------------------------------------------------------------------------------------------
-- Build

local function BuildGrid(p)
    local function Move(by)
        p.offset, p.sel = p.offset + by, nil
        p.mode = nil
        UI.Dirty()
    end
    Button(p, "<", 30, 0, 0, function() Move(-1) end)
    Button(p, ">", 30, 430, 0, function() Move(1) end)
    p.month = Text(p, "", "GameFontNormalLarge", 34, -2, 392, "CENTER")
    for i, n in ipairs({ L.MON, L.TUE, L.WED, L.THU, L.FRI, L.SAT, L.SUN }) do
        Text(p, n, "GameFontNormalSmall", (i - 1) * (CELL_W + 2), -28, CELL_W, "CENTER")
    end
    p.cells = {}
    for i = 1, 42 do
        local col, row = (i - 1) % 7, math.floor((i - 1) / 7)
        local c = CreateFrame("Button", nil, p)
        c:SetSize(CELL_W, CELL_H)
        c:SetPoint("TOPLEFT", col * (CELL_W + 2), -44 - row * (CELL_H + 2))
        c.edge = c:CreateTexture(nil, "BACKGROUND", nil, 0)
        c.edge:SetAllPoints()
        c.bg = c:CreateTexture(nil, "BACKGROUND", nil, 1)
        c.bg:SetPoint("TOPLEFT", 1, -1)
        c.bg:SetPoint("BOTTOMRIGHT", -1, 1)
        c.hl = c:CreateTexture(nil, "BORDER")
        c.hl:SetAllPoints(c.bg)
        c.hl:SetColorTexture(1, 0.82, 0, 0.10)
        c.hl:Hide()
        c.num = Text(c, "", "GameFontHighlightSmall", 4, -3)
        c.e1 = Text(c, "", "GameFontHighlightSmall", 4, -18, CELL_W - 6)
        c.e2 = Text(c, "", "GameFontHighlightSmall", 4, -32, CELL_W - 6)
        -- Hover: the day's events with their notes.
        c:SetScript("OnEnter", function(self)
            self.hl:Show()
            if not (GameTooltip and self.evs and #self.evs > 0) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            for n, item in ipairs(self.evs) do
                if n > 1 then GameTooltip:AddLine(" ") end
                if item.plan then
                    GameTooltip:AddLine("|c" .. KIND.r[1] .. DiscordName(item.plan) .. "|r")
                    GameTooltip:AddLine(UI.TimeText(item.at) .. "   " .. KIND.r[2] .. " " .. L.RAIDS_DISCORD_TAG, 0.62, 0.62, 0.62)
                else
                local k = KindOf(item.e)
                GameTooltip:AddLine("|c" .. k[1] .. item.e.title .. "|r")
                GameTooltip:AddLine(UI.TimeText(item.at) .. "   " .. k[2], 0.62, 0.62, 0.62)
                local place = UI.PlaceText(item.e)
                if place then GameTooltip:AddLine(L.PLACE .. " " .. place, 0.4, 1, 0.4, true) end
                if item.e.note and item.e.note ~= "" then GameTooltip:AddLine(item.e.note, 1, 1, 1, true) end
                end
            end
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function(self) self.hl:Hide(); if GameTooltip then GameTooltip:Hide() end end)
        c:SetScript("OnClick", function(self)
            if not self.day then return end
            p.sel, p.mode = self.day, nil
            UI.Dirty()
        end)
        p.cells[i] = c
    end
end

-- One event card in the day's scrolling list (made when a day has that many events).
local function NewCard(p, i)
        local b = Box(p.dayChild, 0, -(i - 1) * CARD_STEP, CARD_W, CARD_H)
        b.title = Text(b, "", "GameFontNormal", 12, -10, IW)
        -- My own events: Edit, Cancel and Mute sit on the time line (where the leader's name would be).
        b.edit = Button(b, L.EDIT, 38, 100, -24, function()
            p.mode, p.editKey, p.formLoaded = "edit", b.key, false
            UI.Dirty()
        end, 18)
        -- Cancelling my own event can't be undone (it's gone for the whole guild): click twice.
        b.remove = Button(b, L.REMOVE, 48, 140, -24, function()
            if b.sureOwn ~= b.key then b.sureOwn = b.key; UI.Dirty() return end
            b.sureOwn = nil
            ns.Calendar.Cancel(b.key)
        end, 18)
        b.mute = Button(b, L.NOTIFY_ON, 48, 190, -24, function() ns.Calendar.ToggleMute(b.key) end, 18)
        b.mute:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(L.NOTIFY_TIP, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b.mute:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        -- Editor ranks: Remove on other people's events, top right. Click twice.
        b.modEdit = Button(b, L.EDIT, 42, CARD_W - 116, -6, function()
            p.mode, p.editKey, p.formLoaded = "edit", b.key, false
            UI.Dirty()
        end, 18)
        b.modRemove = Button(b, L.CAL_REMOVE, 64, CARD_W - 70, -6, function(self)
            if b.sure ~= b.key then b.sure = b.key; UI.Dirty() return end
            b.sure = nil
            ns.Calendar.Remove(b.key)
        end, 18)
        b.modRemove:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(L.CAL_REMOVE_TIP, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b.modRemove:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        b.when = Text(b, "", "GameFontHighlightSmall", 12, -28, IW)
        -- The note isn't on the card: hovering over the event shows it (with the title).
        -- Meet at (when there's a place) moves the rest down a line; Pin puts its spot on the map.
        b.place = Text(b, "", "GameFontHighlightSmall", 12, -48, IW - 52)
        b.pin = Button(b, L.PIN, 50, CARD_W - 60, -44, function()
            local e = b.key and ns.Calendar.Store()[b.key]
            local pl, pm, x, y = ns.Calendar.Place(e)
            if not pm then return end
            if UI.Place.PinnedKey() == b.key then UI.Place.Unpin() return end
            UI.Place.Pin(b.key, pm, x, y, e.title, pl)
            ns.Print(string.format(L.PIN_SHOWN, pl or UI.Place.MapName(pm) or "?"))
        end, 18)
        b.pin:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(L.PIN_TIP, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b.pin:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        b.roles = Text(b, "", "GameFontHighlightSmall", 12, -48, IW)
        b.going = Text(b, "", "GameFontHighlightSmall", 12, -66, IW)
        b.going:SetWordWrap(true)
        b.going:SetHeight(74)
        b.going:SetJustifyV("TOP")
        b:EnableMouse(true)
        b:SetScript("OnEnter", function(self)
            if self.plan then
                if not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(DiscordName(self.plan))
                GameTooltip:AddLine(L.CAL_DISCORD_TIP, 1, 1, 1, true)
                GameTooltip:Show()
                return
            end
            local e = self.key and ns.Calendar.Store()[self.key]
            if e then UI.EventTip(self, e, self.at) end
        end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        b.yes = Button(b, L.GOING, 72, 10, -148, function()
            local e = b.key and ns.Calendar.Store()[b.key]
            if e and (e.nt + e.nh + e.nd) > 0 then b.picking = true; UI.Dirty()
            else ns.Calendar.Answer(b.key, b.at, "y") end
        end)
        b.maybe = Button(b, L.MAYBE, 72, 86, -148, function() ns.Calendar.Answer(b.key, b.at, "m") end)
        b.no = Button(b, L.CANT, 72, 162, -148, function() ns.Calendar.Answer(b.key, b.at, "n") end)
        b.pickT = Button(b, L.ROLE_TANK, 60, 10, -148, function() b.picking = false; ns.Calendar.Answer(b.key, b.at, "y", "t") end)
        b.pickH = Button(b, L.ROLE_HEALER_SHORT, 60, 74, -148, function() b.picking = false; ns.Calendar.Answer(b.key, b.at, "y", "h") end)
        b.pickD = Button(b, L.ROLE_DPS, 60, 138, -148, function() b.picking = false; ns.Calendar.Answer(b.key, b.at, "y", "d") end)
        b.pickBack = Button(b, "x", 24, 206, -148, function() b.picking = false; UI.Dirty() end)
        -- Gathering: the organiser's Gather button (in place of Can't, on the day), and everyone
        -- else's "Ask for an invite" while a gathering is on.
        b.gather = Button(b, L.GATHER, 72, 162, -148, function()
            local mine = ns.Gather.Mine()
            if (mine and mine.key == b.key and mine.at == b.at) or ns.Gather.Start(b.key, b.at) then
                p.mode = "gather"
                UI.Dirty()
            end
        end)
        b.askInv = Button(b, L.ASK_INVITE, CARD_W - 20, 10, -148, function() ns.Gather.AskInvite(b.key, b.at) end)
        -- A raid is run on the Raids tab: its card only opens it there.
        b.openRaid = Button(b, L.RAIDS_OPEN, CARD_W - 20, 10, -148, function() if b.key then UI.OpenRaid(b.key) end end)
        -- A Discord raid: the link to its Discord post, to copy (WoW can't open links).
        b.linkLabel = Text(b, ns.GREY .. L.CAL_DISCORD_LINK .. "|r", "GameFontHighlightSmall", 12, -118, 60)
        b.link = UI.CopyBox(b, 62, -114, CARD_W - 84)
        p.details[i] = b
        return b
end

-- The day's events: cards in a scrolling list (Zacslip, 5 Dec: the old two cards and a pager
-- weren't clear with more than 2 events). The scroll bar shows only when they don't all fit.
local function BuildDay(p)
    p.dayTitle = Text(p, "", "GameFontNormal", X, -4, 160)
    p.newBtn = Button(p, L.NEW_EVENT, 92, X + 170, 0, function() p.mode = "new"; p.editKey = nil; p.formLoaded = false; UI.Dirty() end)
    p.details = {}
    local sf = CreateFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", X - 4, -28)
    sf:SetSize(CARD_W, VIEW_H)
    sf.scrollBarHideable = true
    local bar = type(sf.ScrollBar) == "table" and sf.ScrollBar or nil      -- the template's scroll bar
    p.dayBar = bar
    if bar then
        sf.ScrollBar:ClearAllPoints()
        sf.ScrollBar:SetPoint("TOPLEFT", sf, "TOPRIGHT", 2, -16)
        sf.ScrollBar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 2, 16)
    end
    p.dayChild = CreateFrame("Frame", nil, sf)
    p.dayChild:SetSize(CARD_W, CARD_H)
    sf:SetScrollChild(p.dayChild)
    p.dayScroll = sf
    p.empty = Text(p, L.NOTHING_ON, "GameFontDisableSmall", X, -40, 256)
    p.empty:SetWordWrap(true)
    p.empty:SetHeight(30)
    p.empty:SetJustifyV("TOP")
end

local function BuildForm(p)
    local f = CreateFrame("Frame", nil, p)
    f:SetPoint("TOPLEFT", X, 0)
    f:SetSize(RIGHT_W, 410)
    p.form = f
    f.hour, f.minute, f.pm, f.kind, f.weekly = 7, 30, true, "s", false
    f.need = { t = 1, h = 1, d = 3 }
    f.im, f.an = 0, false

    f.header = UI.Header(f, "", 0, -4, RIGHT_W)
    -- Event type first (it decides what the form asks), then the time.
    Text(f, L.EVENT_TIME, "GameFontHighlightSmall", 2, -78)
    f.hourStep = Stepper(f, "", 40, -74, function() return f.hour end, function(d)
        f.hour = (f.hour + d - 1) % 12 + 1; UI.Dirty()
    end, 0)
    f.minStep = Stepper(f, ":", 104, -74, function() return string.format("%02d", f.minute) end, function(d)
        local i = 1
        for j, m in ipairs(MINUTES) do if m == f.minute then i = j end end
        f.minute = MINUTES[(i + d - 1) % #MINUTES + 1]; UI.Dirty()
    end, 8)
    f.pickPm = UI.Choice(f, { L.AM, L.PM }, 180, -74, 38, function(i) f.pm = (i == 2) end)

    Text(f, L.EVENT_KIND, "GameFontHighlightSmall", 2, -30)
    local kindButtons
    f.pickKind, kindButtons = UI.Choice(f, { L.KIND_SOCIAL, L.KIND_DUNGEON, L.KIND_RAID }, 0, -44, 84, function(i)
        f.kind = KIND_ORDER[i] or "s"; UI.Dirty()
    end)
    for i, k in ipairs(KIND_ORDER) do
        if not KIND_READY[k] then
            -- Raid: posted on the Raids tab (Raids.lua), so the button takes you there.
            local b = kindButtons[i]
            b:SetScript("OnClick", function() p.mode = nil; UI.PostRaid() end)
            -- Raids are organised on Discord (RaidPlan.PostOff), and the Raids tab's early look
            -- (RaidPreview.lua): no posting raids. RefreshForm greys it out.
            if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
            f.raidKind = b
            b:SetScript("OnEnter", function(self)
                if not GameTooltip then return end
                local preview = ns.RaidPreview and ns.RaidPreview.On()
                local tip = ns.RaidPlan.PostOff() and L.RAIDS_POST_DISCORD_TIP
                    or (preview and L.RAIDS_PREVIEW_POST_TIP or L.KIND_RAID_TIP)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(tip, 1, 1, 1, true)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        end
    end
    -- The rows under Kind sit in blocks that RefreshForm stacks: roles (dungeon only), the ticks, the
    -- title and note, important (Calendar moderators only, under a line), Save. A social event leaves
    -- no gap for the roles.
    local function Block(h)
        local b = CreateFrame("Frame", nil, f)
        b:SetSize(RIGHT_W, h)
        b:SetPoint("TOPLEFT", 0, FIRST_Y)
        b.h = h
        return b
    end
    local function Tip(widget, title, text)
        widget:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            if title then GameTooltip:AddLine(title) end
            GameTooltip:AddLine(text, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        widget:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end

    f.rolesBox = Block(82)
    f.rolesLabel = Text(f.rolesBox, L.ROLES_WANTED, "GameFontHighlightSmall", 2, 0)
    f.roles = UI.RoleCounts(f.rolesBox, 0, -14, function(r) return f.need[r] end, function(r, n) f.need[r] = n; UI.Dirty() end)

    -- "Tell me who's going": off for a new event (a big event would be a lot of pop-ups).
    f.ticksBox = Block(30)
    f.weeklyCheck = UI.Check(f.ticksBox, L.EVERY_WEEK, 0, 0, false, function(on) f.weekly = on end)
    f.notifyCheck = UI.Check(f.ticksBox, L.NOTIFY_ANSWERS, 112, 0, false, function(on) f.notify = on end)
    Tip(f.notifyCheck, nil, L.NOTIFY_TIP)

    -- The title, right above the note.
    f.titleBox = Block(28)
    Text(f.titleBox, L.EVENT_TITLE, "GameFontHighlightSmall", 2, -4)
    f.title = CreateFrame("EditBox", nil, f.titleBox, "InputBoxTemplate")
    f.title:SetSize(RIGHT_W - 50, 20)
    f.title:SetPoint("TOPLEFT", 48, 0)
    f.title:SetAutoFocus(false)
    f.title:SetMaxLetters(40)
    f.title:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.title:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    -- The note: three lines, shown when guildies hover over the event. No line breaks (they're cut).
    f.noteBox = Block(54)
    Text(f.noteBox, L.NOTE, "GameFontHighlightSmall", 2, -4)
    local bg = Box(f.noteBox, 44, 0, RIGHT_W - 44, 50)
    f.note = CreateFrame("EditBox", nil, bg)
    f.note:SetPoint("TOPLEFT", 6, -5)
    f.note:SetPoint("BOTTOMRIGHT", -6, 5)
    f.note:SetMultiLine(true)
    f.note:SetFontObject("GameFontHighlightSmall")
    f.note:SetAutoFocus(false)
    f.note:SetMaxLetters(ns.Calendar.MAX_NOTE)
    f.note:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.note:SetScript("OnTextChanged", function(self, userInput)
        local text = self:GetText() or ""
        if userInput and text:find("[\r\n]") then
            self:SetText((text:gsub("[\r\n]", "")))
            self:ClearFocus()                       -- Enter finishes the note
        end
    end)
    bg:EnableMouse(true)
    bg:SetScript("OnMouseDown", function() f.note:SetFocus() end)

    -- Meet at: a few words, and (Here) the spot where I'm standing.
    f.placeBox = Block(28)
    Text(f.placeBox, L.PLACE, "GameFontHighlightSmall", 2, -4)
    f.place = CreateFrame("EditBox", nil, f.placeBox, "InputBoxTemplate")
    f.place:SetSize(140, 20)
    f.place:SetPoint("TOPLEFT", 52, 0)
    f.place:SetAutoFocus(false)
    f.place:SetMaxLetters(ns.Calendar.MAX_PLACE)
    f.place:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.place:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    -- A spot was set: name the place after its map if nothing's written yet.
    local function SetSpot(mapID, x, y)
        f.spot = { mapID, x, y }
        if (f.place:GetText() or "") == "" then f.place:SetText(UI.Place.MapName(mapID) or "") end
        ns.Print(string.format(L.PLACE_SET, UI.Place.MapName(mapID) or "?"))
        UI.Dirty()
    end
    f.here = Button(f.placeBox, L.PLACE_HERE, 44, 196, 0, function()
        local m, x, y = ns.Map.MyPosition()
        if not m then ns.Print(L.PLACE_NO_HERE) return end
        SetSpot(m, math.floor(x * 1000 + 0.5), math.floor(y * 1000 + 0.5))
    end, 20)
    f.here:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L.PLACE_HERE_TIP, 1, 1, 1, true)
        if f.spot then
            GameTooltip:AddLine(string.format(L.PLACE_SPOT, UI.Place.MapName(f.spot[1]) or "?",
                math.floor(f.spot[2] / 10 + 0.5), math.floor(f.spot[3] / 10 + 0.5)), 0.4, 1, 0.4)
        end
        GameTooltip:Show()
    end)
    f.here:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.unspot = Button(f.placeBox, "x", 22, 240, 0, function()
        f.spot = nil
        f.place:SetText("")
        UI.Dirty()
    end, 20)
    Tip(f.unspot, nil, L.PLACE_CLEAR_TIP)

    -- Important (Calendar moderators only): remind everyone at any of 15 / 30 / 60 minutes before, and
    -- tell everyone now.
    f.impBox = Block(60)
    local line = f.impBox:CreateTexture(nil, "ARTWORK")      -- a line between the event and these
    line:SetColorTexture(0.9, 0.76, 0.36, 0.35)
    line:SetPoint("TOPLEFT", 0, -1)
    line:SetSize(RIGHT_W, 1)
    f.impLabel = Text(f.impBox, ns.GOLD .. L.IMP_REMIND .. "|r", "GameFontHighlightSmall", 2, -12)
    f.impChecks = {}
    for i, bt in ipairs(ns.Calendar.IM_TIMES) do
        local c = UI.Check(f.impBox, string.format(L.IMP_MINUTES, bt[2]), 66 + (i - 1) * 60, -6, false, function(on)
            local has = math.floor(f.im / bt[1]) % 2 == 1
            if on and not has then f.im = f.im + bt[1] elseif not on and has then f.im = f.im - bt[1] end
        end)
        Tip(c, L.IMPORTANT, L.IMP_TIP)
        f.impChecks[i] = c
    end
    f.anCheck = UI.Check(f.impBox, L.IMP_ANNOUNCE, 0, -30, false, function(on) f.an = on end)
    Tip(f.anCheck, L.IMPORTANT, L.IMP_TIP)

    f.saveBox = Block(80)
    f.save = Button(f.saveBox, L.SAVE, 110, 0, 0, function()
        local d = date("*t", p.formDay)
        local hour24 = (f.hour % 12) + (f.pm and 12 or 0)
        local at = time({ year = d.year, month = d.month, day = d.day, hour = hour24, min = f.minute, sec = 0 })
        local fields = { title = f.title:GetText() or "", at = at, k = f.kind,
            nt = f.need.t, nh = f.need.h, nd = f.need.d, note = f.note:GetText() or "", w = f.weekly, mute = not f.notify }
        if f.canImp and not (f.imFrom and f.imFrom[1] == f.im and f.imFrom[2] == f.an) then fields.im, fields.an = f.im, f.an end
        fields.pl = f.place:GetText() or ""
        if f.spot then fields.pm, fields.px, fields.py = f.spot[1], f.spot[2], f.spot[3] else fields.pm = 0 end
        local key, why = ns.Calendar.Save(p.editKey, fields)
        if why == "full" then ns.Print(string.format(L.EVENT_FULL, ns.Calendar.MAX_OWN)) return end
        if not key then ns.Print(L.EVENT_SAVE_FAILED[why] or L.EVENT_NEEDS_TITLE) return end
        p.mode = nil
        UI.Dirty()
    end, 24)
    f.cancel = Button(f.saveBox, L.CANCEL, 90, 120, 0, function() p.mode = nil; UI.Dirty() end, 24)
    f.tip = Text(f.saveBox, L.EVENT_TIP, "GameFontDisableSmall", 2, -32, RIGHT_W)
    f.tip:SetWordWrap(true)
    f.tip:SetHeight(28)
    f.tip:SetJustifyV("TOP")
end

local function Build(p)
    p.offset, p.sel = 0, nil
    BuildGrid(p)
    BuildDay(p)
    BuildForm(p)
    UI.GatherBuild(p, X, RIGHT_W)
end

---------------------------------------------------------------------------------------------------
-- Refresh

local function LoadForm(p)
    local f = p.form
    if p.formLoaded then return end
    p.formLoaded = true
    local e = p.editKey and ns.Calendar.Store()[p.editKey]
    if e then
        local t = date("*t", ns.Calendar.NextAt(e))      -- a weekly event: this week's
        p.formDay = Noon(t.year, t.month, t.day)
        f.hour = t.hour % 12; if f.hour == 0 then f.hour = 12 end
        f.minute = t.min - t.min % 15
        f.pm = t.hour >= 12
        f.kind = ns.Calendar.ShownKind(e.k)
        f.need = { t = e.nt > 0 and e.nt or 1, h = e.nh > 0 and e.nh or 1, d = e.nd > 0 and e.nd or 3 }
        f.weekly = e.w and true or false
        f.notify = not e.mute
        f.im, f.an = e.im or 0, e.an and true or false
        -- Flags from a member's copy (unconfirmed): shown as they are, but only sent if the moderator
        -- changes them (else saving would vouch for a copy's flags, or wipe real ones).
        f.imFrom = e.imCopy and { f.im, f.an } or nil
        f.title:SetText(e.title)
        f.note:SetText(e.note or "")
        local pl, pm = ns.Calendar.Place(e)
        f.place:SetText(pl or "")
        f.spot = pm and { pm, e.px, e.py } or nil
    else
        f.hour, f.minute, f.pm, f.kind, f.weekly = 7, 30, true, "s", false
        f.notify = false
        f.im, f.an, f.imFrom = 0, false, nil
        f.need = { t = 1, h = 1, d = 3 }
        f.title:SetText("")
        f.note:SetText("")
        f.place:SetText("")
        f.spot = nil
    end
    f.pickPm(f.pm and 2 or 1)
    for i, k in ipairs(KIND_ORDER) do if k == f.kind then f.pickKind(i) end end
    f.weeklyCheck:SetChecked(f.weekly)
    f.notifyCheck:SetChecked(f.notify)
    for i, bt in ipairs(ns.Calendar.IM_TIMES) do f.impChecks[i]:SetChecked(math.floor(f.im / bt[1]) % 2 == 1) end
    f.anCheck:SetChecked(f.an)
end

local function RefreshForm(p)
    local f = p.form
    LoadForm(p)
    f.header:SetText(string.format(p.editKey and L.EDIT_EVENT_ON or L.NEW_EVENT_ON, date("%a %d %b", p.formDay)))
    f.hourStep.Refresh()
    f.minStep.Refresh()
    if f.raidKind then
        f.raidKind:SetEnabled(not (ns.RaidPreview and ns.RaidPreview.On()) and not ns.RaidPlan.PostOff())
    end
    local roles = f.kind == "d"
    f.roles.Refresh()
    -- Stack the blocks: roles only for a dungeon, important only for Calendar moderators.
    f.canImp = ns.Calendar.CanRemove()
    f.rolesBox:SetShown(roles)
    f.impBox:SetShown(f.canImp)
    local y = FIRST_Y
    for _, b in ipairs({ f.rolesBox, f.ticksBox, f.titleBox, f.noteBox, f.placeBox, f.impBox, f.saveBox }) do
        if b:IsShown() then
            b:SetPoint("TOPLEFT", 0, y)
            y = y - b.h
        end
    end
    -- A new event when I already have the most upcoming ones: say why up front (Save says it again
    -- in chat, for when the form is too tall to show it here).
    local full = not p.editKey and ns.Calendar.Full()
    if full then
        f.tip:SetText("|cffff6060" .. string.format(L.EVENT_FULL, ns.Calendar.MAX_OWN) .. "|r")
        f.tip:SetHeight(40)
        f.tip:SetShown(y + 80 - 32 - 40 >= -410)
    else
        f.tip:SetText(L.EVENT_TIP)
        f.tip:SetHeight(28)
        f.tip:SetShown(y + 80 - 32 - 28 >= -410)  -- the tip only where it fits
    end
    -- Here gets a tick once the spot is set.
    f.here:SetText(f.spot and (L.PLACE_HERE .. " |TInterface\\RAIDFRAME\\ReadyCheck-Ready:12|t") or L.PLACE_HERE)
    f.unspot:SetEnabled(f.spot ~= nil or (f.place:GetText() or "") ~= "")
end

-- A Discord raid's card (Zacslip, 9 Dec): its name and icon, time and leader, In / signed up / bench
-- and where I stand, the link to its Discord post to copy, and Open on the Raids tab (its teams).
-- Nothing to answer here: sign-ups are on Discord.
local function DiscordCard(b, item)
    local plan = item.plan
    b.key, b.at, b.picking = item.key, item.at, false
    b.title:SetWidth(IW)
    b.title:SetText("|c" .. KIND.r[1] .. DiscordName(plan, 16) .. "|r")
    b.when:SetWidth(IW)
    b.when:SetText(UI.TimeText(item.at) .. "   " .. ns.GREY .. KIND.r[2] .. " " .. L.RAIDS_DISCORD_TAG .. "|r"
        .. (plan.leader ~= "" and ("   " .. plan.leader) or ""))
    b.place:SetText("")
    b.roles:SetPoint("TOPLEFT", 12, -48)
    b.going:SetPoint("TOPLEFT", 12, -66)
    b.going:SetHeight(40)
    local sum = ns.RaidPlan.Summary(plan)
    local t = ns.RaidPlan.Teams(plan)
    local bench, me = 0, nil
    for _, q in ipairs(t.bench) do if q.status == "bench" then bench = bench + 1 end end
    for _, q in ipairs(plan.people) do if q.key and q.key == ns.me then me = q end end
    local inText = sum.noComp and L.RAIDS_DISCORD_NO_COMP or ns.RaidPlan.PlacedText(plan)
    b.roles:SetText(string.format(L.CAL_DISCORD_COUNTS, inText, sum.signed - bench, bench))
    local st = me and (me.status == "in" and "in" or (me.status == "bench" and "bench" or (me.status == "signed" and "signed" or nil)))
    local mine = st and L["RAIDS_ME_" .. string.upper(st)] or (ns.GREY .. L.RAIDS_ME_NONE .. "|r")
    if me and me.group > 0 then mine = mine .. ns.GREY .. " " .. string.format(L.RAIDS_DISCORD_GROUP, me.group) .. "|r" end
    b.going:SetText(mine)
    b.link.SetValue(ns.RaidPlan.Link(plan) or "")
    for _, btn in ipairs({ b.yes, b.maybe, b.no, b.pickT, b.pickH, b.pickD, b.pickBack, b.gather, b.askInv,
        b.edit, b.remove, b.mute, b.modEdit, b.modRemove, b.pin }) do btn:Hide() end
    b.openRaid:Show()
    b:Show()
end

local function RefreshDetails(p, evs, past)
    local C = ns.Calendar
    local now = GetServerTime()
    for i = #p.details + 1, #evs do NewCard(p, i) end
    p.dayChild:SetHeight(math.max(CARD_H, #evs * CARD_STEP - 4))
    if p.dayBar then p.dayBar:SetShown(#evs * CARD_STEP - 4 > VIEW_H) end
    p.dayScroll:SetShown(#evs > 0)
    for i, b in ipairs(p.details) do
        local item = evs[i]
        b.plan = item and item.plan
        b.link:SetShown(b.plan ~= nil)
        b.linkLabel:SetShown(b.plan ~= nil)
        if item and item.plan then
            DiscordCard(b, item)
        elseif item then
            local e, at = item.e, item.at
            if b.key ~= item.key then b.picking = false end
            b.key, b.at = item.key, at
            local k = KindOf(e)
            -- Important: a gold "Important:" before the title (own events' time line has no room).
            b.title:SetText((C.IsImportant(e) and (ns.GOLD .. L.IMP_MARK .. ":|r ") or "") .. "|c" .. k[1] .. e.title .. "|r")
            local leader = ns.Guild.Get(e.owner)
            local own = e.owner == ns.me
            b.when:SetWidth(own and 86 or IW)
            b.when:SetText(UI.TimeText(at) .. "   " .. ns.GREY .. k[2] .. (e.w and (", " .. L.EVERY_WEEK_LOWER) or "")
                .. "|r" .. (own and "" or ("   " .. (leader and UI.Name(leader) or e.owner))))
            -- Meet at: a line of its own, the rest moves down.
            local placeText = UI.PlaceText(e)
            b.place:SetText(placeText and (ns.GREY .. L.PLACE .. "|r " .. placeText) or "")
            local _, pm = C.Place(e)
            b.pin:SetShown(pm ~= nil)
            b.pin:SetText(UI.Place.PinnedKey() == item.key and L.UNPIN or L.PIN)
            local dy = placeText and 18 or 0
            b.roles:SetPoint("TOPLEFT", 12, -48 - dy)
            b.going:SetPoint("TOPLEFT", 12, -66 - dy)
            b.going:SetHeight(74 - dy)
            local ans = C.Answers(e, at)
            if (e.nt + e.nh + e.nd) > 0 then
                local function R(r, need)
                    local have = ans.roles[r]
                    return ROLE_ICON[r] .. " " .. ((have >= need) and ns.GREEN or "|cffff8040") .. have .. "/" .. need .. "|r"
                end
                b.roles:SetText(R("t", e.nt) .. "    " .. R("h", e.nh) .. "    " .. R("d", e.nd))
            else
                b.roles:SetText(ns.GREY .. L.NO_ROLES .. "|r")
            end
            local over = at < now - 3 * 3600
            b.going:SetText((over and L.WENT or L.GOING_N) .. " (" .. #ans.y .. "): " .. Names(ans.y)
                .. (#ans.m > 0 and ("\n" .. ns.GREY .. L.MAYBE .. ":|r " .. Names(ans.m)) or "")
                .. (#ans.n > 0 and ("\n" .. ns.GREY .. L.CANT .. ": " .. #ans.n .. "|r") or ""))
            local mine, myRole = C.MyAnswer(e, at)
            local canAnswer = not over
            local picking = b.picking and canAnswer
            for _, btn in ipairs({ b.yes, b.maybe, b.no }) do btn:SetShown(not picking); btn:SetEnabled(canAnswer) end
            for _, btn in ipairs({ b.pickT, b.pickH, b.pickD, b.pickBack }) do btn:SetShown(picking) end
            b.yes:SetText(mine == "y" and (L.GOING .. (myRole and (" " .. ROLE_ICON[myRole]) or "") .. " *") or L.GOING)
            b.maybe:SetText(mine == "m" and (L.MAYBE .. " *") or L.MAYBE)
            b.no:SetText(mine == "n" and (L.CANT .. " *") or L.CANT)
            -- Gathering
            local G = ns.Gather
            local active = G.ActiveFor(item.key, at)
            local organiser = G.CanGather(ns.me, e) and G.Today(at) and not over
            if active and active.organiser ~= ns.me then
                for _, btn in ipairs({ b.yes, b.maybe, b.no, b.pickT, b.pickH, b.pickD, b.pickBack, b.gather }) do btn:Hide() end
                local asked = G.HaveAsked(item.key, at)
                b.askInv:Show()
                b.askInv:SetEnabled(not asked)
                b.askInv:SetText(asked and L.ASKED_INVITE or L.ASK_INVITE)
                b.roles:SetText(ns.GOLD .. string.format(L.GATHERING_BY, active.organiser:match("^%S+") or active.organiser) .. "|r")
            else
                b.askInv:Hide()
                b.gather:SetShown(organiser and not picking)
                if organiser and not picking then
                    b.no:Hide()
                    local mineG = G.Mine()
                    local open = mineG and mineG.key == item.key and mineG.at == at
                    b.gather:SetText(open and L.GATHER_OPEN or L.GATHER)
                end
            end
            -- A raid: In / signed up / bench instead of roles and answers; one button to the Raids tab.
            local raid = e.k == "r"
            b.openRaid:SetShown(raid)
            if raid then
                for _, btn in ipairs({ b.yes, b.maybe, b.no, b.pickT, b.pickH, b.pickD, b.pickBack, b.gather, b.askInv }) do btn:Hide() end
                local R = ns.Raids
                local c = R.Counts(e, at)
                b.roles:SetText(string.format(L.RAIDS_CARD_COUNTS, c.total, R.Size(e), c.signed, c.bench))
                local s = R.StatusOf(e, ns.me, at)
                b.going:SetText(s and (L["RAIDS_ME_" .. string.upper(s)]) or (ns.GREY .. L.RAIDS_ME_NONE .. "|r"))
            end
            b.edit:SetShown(own and not over and not raid)
            b.remove:SetShown(own)
            if b.sureOwn ~= b.key then b.sureOwn = nil end
            b.remove:SetText(b.sureOwn and L.SURE or L.REMOVE)
            local mod = not own and C.CanRemove()
            if b.sure ~= b.key then b.sure = nil end
            b.modRemove:SetShown(mod)
            b.modRemove:SetText(b.sure and L.SURE or L.CAL_REMOVE)
            b.modEdit:SetShown(mod and not over and not raid)
            b.title:SetWidth(mod and 114 or IW)
            b.mute:SetShown(own)
            b.mute:SetText(e.mute and L.NOTIFY_ON or L.NOTIFY_OFF)
            b:Show()
        else
            b.key = nil
            b:Hide()
        end
    end
end

local function Refresh(p)
    local now = date("*t")
    local y, m = now.year, now.month + p.offset
    while m > 12 do m = m - 12; y = y + 1 end
    while m < 1 do m = m + 12; y = y - 1 end
    local first = Noon(y, m, 1)
    local days = date("*t", Noon(y, m + 1, 0)).day
    local startCol = (date("*t", first).wday + 5) % 7        -- Monday first
    local todayKey = Key(Noon(now.year, now.month, now.day))
    p.month:SetText(date("%B %Y", first))
    if not p.sel then p.sel = (p.offset == 0) and now.day or 1 end
    if p.sel > days then p.sel = days end

    for i, c in ipairs(p.cells) do
        local d = i - startCol
        if d >= 1 and d <= days then
            c.day = d
            local t = Noon(y, m, d)
            local k = Key(t)
            local evs = DayItems(y, m, d)
            c.evs = evs
            local past = k < todayKey
            c.num:SetText((past and ns.GREY or "") .. d .. "|r")
            for j, fs in ipairs({ c.e1, c.e2 }) do
                local item = evs[j]
                if j == 2 and #evs > 2 then
                    fs:SetText(ns.GREY .. "+" .. (#evs - 1) .. " " .. L.MORE .. "|r")
                elseif item and item.plan then
                    fs:SetText("|c" .. (past and "ff808080" or KIND.r[1]) .. DiscordName(item.plan, 12) .. "|r")
                elseif item then
                    local kind = KindOf(item.e)
                    fs:SetText((ns.Calendar.IsImportant(item.e) and not past and (ns.GOLD .. "!|r") or "")
                        .. "|c" .. (past and "ff808080" or kind[1]) .. item.e.title .. "|r")
                else
                    fs:SetText("")
                end
            end
            -- today and the picked day in the same green as the active cards (was gold).
            if k == todayKey then c.edge:SetColorTexture(0.3, 0.9, 0.4, 1) else c.edge:SetColorTexture(0.3, 0.3, 0.3, 1) end
            if d == p.sel then c.bg:SetColorTexture(0.07, 0.2, 0.09, 0.95)
            else c.bg:SetColorTexture(0.06, 0.06, 0.06, past and 0.6 or 0.9) end
            c:Show()
        else
            c.day = nil
            c:Hide()
        end
    end

    local selT = Noon(y, m, p.sel)
    local past = Key(selT) < todayKey
    -- The Gather list takes the right side while the organiser has it open.
    if p.mode == "gather" and not ns.Gather.Mine() then p.mode = nil end
    local inGather = p.mode == "gather"
    p.gatherFrame:SetShown(inGather)
    if inGather then
        p.form:Hide()
        for _, w in ipairs({ p.dayTitle, p.newBtn, p.empty, p.dayScroll }) do w:Hide() end
        UI.GatherRefresh(p)
        return
    end
    local inForm = p.mode == "new" or p.mode == "edit"
    if p.mode == "new" and not p.formLoaded then p.formDay = selT end
    p.form:SetShown(inForm)
    for _, w in ipairs({ p.dayTitle, p.newBtn, p.empty }) do w:SetShown(not inForm) end
    if inForm then
        p.dayScroll:Hide()
        RefreshForm(p)
        return
    end
    p.dayTitle:SetText(date("%A %d %B", selT))
    p.newBtn:SetEnabled(not past)
    local evs = DayItems(y, m, p.sel)
    -- Another day picked: back to the top of its list.
    local dayKey = Key(selT)
    if p.listDay ~= dayKey then p.listDay = dayKey; p.dayScroll:SetVerticalScroll(0) end
    p.empty:SetShown(#evs == 0)
    p.empty:SetText(past and L.NOTHING_WAS_ON or L.NOTHING_ON)
    RefreshDetails(p, evs, past)
end

UI.AddPage("calendar", Build, Refresh)
ns.Listen("CALENDAR", UI.Dirty)
ns.Listen("GATHER", UI.Dirty)
ns.Listen("PLACE", UI.Dirty)
