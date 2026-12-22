-- The Raids tab's Stats and You views (numbers from RaidStats.lua). Both fit the 736 x 372 page under
-- the bar and share the same pieces: a range switch, a row of tiles, sub-tab buttons, and tables that
-- scroll with the mouse wheel.
--   Stats, overview: range (This reset / 4 wk / 12 wk / All time); 6 tiles with a change against the
--          period before; a card per raid (bosses down this reset of those known, Farm / Progressing,
--          best clear, raids run; click = its latest raid); under them Recent raids (click one to
--          open it), Progress (a bar a reset: how far the run got), Guild health, Biggest walls, Boss drops (what dropped,
--          not who got it: the master looter trades it on). Only the guild's raids (RN.IsGuild).
--   Stats, one raid: < Overview, the raid, < date > through that raid's records; 6 tiles against the
--          raid before; the timeline of pulls (green kill, red wipe; click one to see that fight alone:
--          the tiles, Damage & healing and Loot follow it); Bosses, Group, Damage & healing (every
--          player by name, sortable: DPS, HPS, damage, healing, taken), Loot.
--   Stats, one boss (from Boss bests): its kills in the period and everyone's numbers on it.
--   You:   only you see it (never sent): your raids, kills, weeks raided and streak, deaths, items;
--          Bosses (your damage and healing per boss), Raids, Loot, Other raids (raids that aren't the
--          guild's; click one for the one-raid view, < You back).
-- Player names on the Stats pages since 12 Dec (Zacslip: "i was wrong to assume people wouldnt want the
-- specific data"): damage and healing by name, everyone in the group.
local ADDON, ns = ...
local L = ns.L
local UI = ns.UI
local Text, Button, Row, Box = UI.Text, UI.Button, UI.Row, UI.Box

local PAGE_W, BAR_H, H = 736, 32, 372
local ROW_H = 17
local ICON_ROW_H = 24          -- loot tables: rows tall enough for a readable item icon
local ICON_SIZE = 20
local PLUS = "|TInterface\\Buttons\\UI-PlusButton-Up:14:14|t"      -- a folded raid on the You page
local MINUS = "|TInterface\\Buttons\\UI-MinusButton-Up:14:14|t"
local NO_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"   -- until the game knows the item
local RAIDS = { "bd", "hy", "on" }
local PERIOD_LABELS = { "reset", "4", "12", "all" }
local GOOD, BAD = "|cff6fc08a", "|cffe07a66"
local DIM = "|cffa8a8a8"                 -- numbers in a column the table isn't sorted by
local CELLBAR_GAP = 24                   -- a cell's bar starts this far in: clear of the column before

local TREND_BARS = 3                     -- groups shown side by side in a Progress week (more: in the tip)
local RS = function() return ns.RaidStats end

local function Tip(owner, lines)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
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

-- The item's own tooltip, then our lines under it (extra: who picked it up, where from).
local function ItemTip(owner, id, extra)
    if not GameTooltip or not id then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local ok = GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, id)
    if not ok then pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. id) end
    if extra and #extra > 0 then
        GameTooltip:AddLine(" ")
        for _, line in ipairs(extra) do GameTooltip:AddLine(line, 1, 1, 1, true) end
    end
    GameTooltip:Show()
end

-- Ctrl-click an item to see it on your character, like an item in your bags (Zacslip, 11 Dec). Opening
-- the dressing room goes through Blizzard's window code, which has tainted Forever's UI before: tested
-- in game first (11 Dec: dressing room, character window and a fight, no errors), then on for everyone.
-- Returns true when the click was a try-on. UI.tryOnLast: what the last one did, for the dev console.
function UI.TryOnClick(id)
    if not (id and IsControlKeyDown and IsControlKeyDown()) then return false end
    local link = "item:" .. id
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    if info then
        local ok, _, l = pcall(info, id)
        l = ok and ns.Public(l, "string")
        if l then link = l end
    end
    local ok, err = false, "the game has no DressUpItemLink"
    if DressUpItemLink then ok, err = pcall(DressUpItemLink, link) end
    UI.tryOnLast = string.format("item %d: %s (%s)", id, ok and "sent to the dressing room" or ("failed: " .. tostring(err)),
        date("%H:%M:%S"))
    ns.Log("try on " .. UI.tryOnLast)
    return true
end

-- An item's icon from the game's own item data; a question mark (and the game is asked) until it's loaded.
local function ItemIcon(id)
    local icon
    if id and C_Item and C_Item.GetItemIconByID then
        local ok, v = pcall(C_Item.GetItemIconByID, id)
        icon = ok and ns.Public(v) or nil
        if not icon and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
    return icon or NO_ICON
end

local function ClassRGB(c)
    local col = c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]
    if not col or c == "?" then return 0.6, 0.6, 0.6 end
    return col.r, col.g, col.b
end
local function ClassText(c)
    if c == "?" or not c then return ns.GREY .. L.RSTATS_CLASS_UNKNOWN .. "|r" end
    return "|c" .. ns.ClassHex(c) .. ns.ClassName(c) .. "|r"
end
-- A player's name in their class colour (Damage & healing, boss bests).
local function NameText(name, c)
    if not c or c == "?" or not RAID_CLASS_COLORS or not RAID_CLASS_COLORS[c] then return name end
    return "|c" .. ns.ClassHex(c) .. name .. "|r"
end
-- The players' table's sort (DPS first) and the boss page's (Best DPS first).
local PLAYER_SORTS = { dps = true, hps = true, dd = true, hd = true, td = true }
local BOSS_SORTS = { bestDps = true, avgDps = true, bestHps = true, avgHps = true, kills = true }
local function PlayerSort() return PLAYER_SORTS[ns.settings.raidPlayerSort or ""] and ns.settings.raidPlayerSort or "dps" end
local function BossSort() return BOSS_SORTS[ns.settings.raidBossSort or ""] and ns.settings.raidBossSort or "bestDps" end

-- Who a drop went to: their name in their class colour (Zacslip, 9 Dec), else the class (older
-- records kept only that).
local function LooterText(w, c)
    if not w then return ClassText(c) end
    if c == "?" or not c then return w end
    return "|c" .. ns.ClassHex(c) .. w .. "|r"
end

local function ItemText(id, q)
    local name = ns.Prof and ns.Prof.ItemName(id) or nil
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q or 1]
    local hex = c and ns.Public(c.hex, "string")
    return (hex or "") .. "[" .. (name or string.format(L.RSTATS_ITEM, id)) .. "]" .. (hex and "|r" or "")
end

-- A folded item (RaidStats.Collapse): its name with "x3" when picked up more than once.
local function FoldedText(d)
    return ItemText(d.i, d.q) .. (d.count > 1 and (ns.GOLD .. string.format(L.RSTATS_TIMES_SUFFIX, d.count) .. "|r") or "")
end
-- Where a folded item came from: the boss (or trash), "+N" when from more than one.
local function FoldedSource(d)
    local first = d.srcs[1]
    local text = (first and first ~= "") and first or (ns.GREY .. L.RSTATS_TRASH .. "|r")
    if #d.srcs > 1 then text = text .. ns.GREY .. string.format(L.RSTATS_MORE, #d.srcs - 1) .. "|r" end
    return text
end
-- Who picked a folded item up: the one name, or "3 people".
local function FoldedWho(d)
    if #d.who == 1 then return LooterText(d.who[1].w, d.who[1].c) end
    if #d.who == 0 then return ns.GREY .. "-" .. "|r" end
    return string.format(L.RSTATS_N_PEOPLE, #d.who)
end
-- Tooltip lines under a folded item: every source and everyone who picked it up.
local function FoldedTip(d, withWho)
    local t = {}
    if d.count > 1 then t[#t + 1] = ns.GOLD .. string.format(L.RSTATS_PICKED_N, d.count) .. "|r" end
    local srcs = {}
    for _, x in ipairs(d.srcs) do srcs[#srcs + 1] = x ~= "" and x or L.RSTATS_TRASH end
    if #srcs > 0 then t[#t + 1] = string.format(L.RSTATS_FROM_LIST, table.concat(srcs, ", ")) end
    if #d.raids > 0 then t[#t + 1] = string.format(L.RSTATS_IN_LIST, table.concat(d.raids, ", ")) end
    if withWho and #d.who > 0 then
        local who = {}
        for i, x in ipairs(d.who) do
            if i > 12 then who[#who + 1] = string.format(L.RSTATS_MORE, #d.who - 12) break end
            who[#who + 1] = LooterText(x.w, x.c)
        end
        t[#t + 1] = string.format(L.RSTATS_WENT_LIST, table.concat(who, ", "))
    end
    t[#t + 1] = ns.GREY .. L.RSTATS_LOOT_SHOWS_PICKUP .. "|r"
    return t
end

-- A change against before: "+3 vs before" in green when better, red when worse.
local function Delta(cur, prev, lowerBetter, fmt)
    if cur == nil or prev == nil then return "" end
    local d = cur - prev
    if math.abs(d) < 1e-9 then return ns.GREY .. L.RSTATS_SAME .. "|r" end
    local good = (d > 0) ~= (lowerBetter and true or false)
    local s = (d > 0 and "+" or "-") .. (fmt and fmt(math.abs(d)) or tostring(math.floor(math.abs(d) + 0.5)))
    return (good and GOOD or BAD) .. string.format(L.RSTATS_VS, s) .. "|r"
end

---------------------------------------------------------------------------------------------------
-- Pieces

local function Tile(parent, x, y, w, h)
    local t = Box(parent, x, y, w, h)
    t.label = Text(t, "", "GameFontNormalSmall", 8, -6, w - 16)
    t.value = Text(t, "", "GameFontHighlightLarge", 8, -19, w - 16)
    t.delta = Text(t, "", "GameFontDisableSmall", 8, -37, w - 16)
    -- side: a small second number to the right of the big one (the boss page fills its tiles with it).
    t.side = Text(t, "", "GameFontHighlightSmall", 8, -23, w - 16, "RIGHT")
    -- corner: the same, on the label's line (for a big number too wide to have one beside it).
    t.corner = Text(t, "", "GameFontHighlightSmall", 8, -6, w - 16, "RIGHT")
    t:EnableMouse(true)
    t:SetScript("OnEnter", function(self) if self.tip then Tip(self, self.tip) end end)
    t:SetScript("OnLeave", NoTip)
    function t.Set(label, value, delta, tip, side, corner)
        t.side:SetText(side or "")
        t.corner:SetText(corner or "")
        t.label:SetText(label)
        t.value:SetText(value)
        t.delta:SetText(delta or "")
        t.tip = tip
    end
    return t
end

local function Tiles(parent, y, count, h)
    local gap = 4
    local w = math.floor((PAGE_W - 20 - gap * (count - 1)) / count)
    local out = {}
    for i = 1, count do out[i] = Tile(parent, 10 + (i - 1) * (w + gap), y, w, h or 52) end
    return out
end

-- A table: its own frame (so the wheel scrolls it alone), gold headings, rows of cells.
-- cols = { { heading, x, w, justify, bar = true } }; a bar column draws a bar with its text after it.
-- t.Set(list): list = { { cells = { text or { text, bar = 0..1, rgb = {r,g,b}, tick = 0..1 } },
--   tip = function() return lines end, item = id, click = function() end, mine = bool } }.
-- cols: { head, x, width [, justify] }, plus bar = true (a bar with the text; no bar when the cell has
-- no bar number) or icon = true (an item icon before the text; the cell is { text, icon }), and
-- sort = key (the heading can be clicked: t.onSort(key); t.sortKey's heading shows white), or
-- cellbar = true: a number column whose bar is drawn inside its own cell, behind its number, with the
-- heading right above the numbers (23 Dec, Zacslip: on the players table the bar sat between two
-- columns' numbers, so it wasn't clear which numbers it showed). Its cell is { text, bar = 0..1, rgb };
-- when the table is sorted by another column its numbers are dimmed.
-- rowH: row height (default ROW_H).
local function Table(parent, x, y, w, nrows, cols, rowH)
    local RH = rowH or ROW_H
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", x, y)
    f:SetSize(w, 18 + nrows * RH + 16)
    local t = { frame = f, rows = {}, offset = 0, cols = cols, nrows = nrows }
    t.heads = {}
    for i, c in ipairs(cols) do
        if c.cellbar then
            t.heads[i] = Text(f, "", "GameFontNormalSmall", c[2] + 4, 0, c[3] - 10, "RIGHT")
        else
            t.heads[i] = Text(f, "", "GameFontNormalSmall", c[2] + 4, 0, c[3] - 4, c[4])
        end
        if c.sort then
            local hb = CreateFrame("Button", nil, f)
            hb:SetPoint("TOPLEFT", c[2], 2)
            hb:SetSize(c[3], 15)
            hb:SetScript("OnClick", function() if t.onSort then t.onSort(c.sort) end end)
            hb:SetScript("OnEnter", function(self) Tip(self, { c[1], L.RSTATS_SORT_TIP }) end)
            hb:SetScript("OnLeave", NoTip)
            t.heads[i].button = hb
        end
    end
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.9, 0.76, 0.36, 0.5)
    line:SetPoint("TOPLEFT", 0, -13)
    line:SetSize(w, 1)
    for i = 1, nrows do
        local r = Row(f, 0, -16 - (i - 1) * RH, w, RH - 1)
        r.cells, r.bars, r.ticks, r.icons = {}, {}, {}, {}
        local ty = -math.floor((RH - 13) / 2)
        for j, c in ipairs(cols) do
            if c.bar then
                local b = r:CreateTexture(nil, "ARTWORK")
                b:SetPoint("TOPLEFT", c[2] + 4, -4)
                b:SetSize(1, 8)
                r.bars[j] = b
                local tk = r:CreateTexture(nil, "OVERLAY")
                tk:SetPoint("TOPLEFT", c[2] + 4, -2)
                tk:SetSize(2, 12)
                tk:SetColorTexture(1, 1, 1, 0.9)
                r.ticks[j] = tk
                r.cells[j] = Text(r, "", "GameFontHighlightSmall", c[2] + c[3] - 52, -2, 50, "RIGHT")
            elseif c.cellbar then
                -- Grows left to right inside its own cell, behind the number (Zacslip: right to left
                -- "looks backwards"). It starts CELLBAR_GAP into the cell, so a short bar is never
                -- read as part of the column before.
                local b = r:CreateTexture(nil, "ARTWORK")
                b:SetPoint("TOPLEFT", c[2] + CELLBAR_GAP, -1)
                b:SetSize(1, RH - 3)
                r.bars[j] = b
                r.cells[j] = Text(r, "", "GameFontHighlightSmall", c[2] + 4, ty, c[3] - 10, "RIGHT")
            elseif c.icon then
                local ic = r:CreateTexture(nil, "ARTWORK")
                ic:SetSize(ICON_SIZE, ICON_SIZE)
                ic:SetPoint("TOPLEFT", c[2] + 4, -math.floor((RH - 1 - ICON_SIZE) / 2))
                ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)      -- trims the icon's own border
                r.icons[j] = ic
                r.cells[j] = Text(r, "", "GameFontHighlightSmall", c[2] + 8 + ICON_SIZE, ty, c[3] - 10 - ICON_SIZE, c[4])
            else
                r.cells[j] = Text(r, "", "GameFontHighlightSmall", c[2] + 4, ty, c[3] - 6, c[4])
            end
        end
        r:SetScript("OnClick", function(self)
            local d = self.data
            if d and d.item and UI.TryOnClick(d.item) then return end
            if d and d.click then d.click() end
        end)
        r:SetScript("OnEnter", function(self)
            self.hl:Show()
            local d = self.data
            if d and d.item then ItemTip(self, d.item, d.extra and d.extra())
            elseif d and d.tip then Tip(self, d.tip()) end
        end)
        r:SetScript("OnLeave", function(self) self.hl:Hide(); NoTip() end)
        t.rows[i] = r
    end
    t.empty = Text(f, "", "GameFontDisable", 8, -22, w - 16)
    t.empty:SetWordWrap(true)
    t.empty:SetHeight(60)
    t.empty:SetJustifyV("TOP")
    t.shown = Text(f, "", "GameFontDisableSmall", w - 200, -16 - nrows * RH - 1, 200, "RIGHT")
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, d) t.offset = math.max(0, t.offset - d * 3); UI.Dirty() end)
    function t.Heads(list)
        for i, h in ipairs(t.heads) do
            local on = cols[i].sort and cols[i].sort == t.sortKey
            h:SetText((on and "|cffffffff" or ns.GOLD) .. (list and list[i] or cols[i][1]) .. "|r")
        end
    end
    function t.SetSort(key)
        t.sortKey = key
        t.Heads()
    end
    t.Heads()
    function t.Set(list, emptyText)
        local n = #list
        local off = math.min(t.offset, math.max(0, n - nrows))
        t.offset = off
        t.empty:SetText(emptyText or "")
        t.empty:SetShown(n == 0)
        for i, r in ipairs(t.rows) do
            local d = list[off + i]
            r.data = d
            if d then
                for j, c in ipairs(cols) do
                    local v = d.cells[j]
                    if c.bar then
                        local bw = c[3] - 58
                        local frac = type(v) == "table" and v.bar or 0
                        r.bars[j]:SetShown(type(v) == "table" and v.bar ~= nil)
                        r.bars[j]:SetWidth(math.max(1, bw * math.max(0, math.min(1, frac or 0))))
                        local rgb = type(v) == "table" and v.rgb or { 0.9, 0.76, 0.36 }
                        r.bars[j]:SetColorTexture(rgb[1], rgb[2], rgb[3], 0.85)
                        local tk = type(v) == "table" and v.tick
                        r.ticks[j]:SetShown(tk ~= nil)
                        if tk then r.ticks[j]:SetPoint("TOPLEFT", c[2] + 4 + math.floor(bw * math.max(0, math.min(1, tk))), -2) end
                    end
                    if c.icon then r.icons[j]:SetTexture(type(v) == "table" and v.icon or NO_ICON) end
                    local text = type(v) == "table" and (v.text or "") or (v or "")
                    if c.cellbar then
                        local frac = type(v) == "table" and v.bar
                        r.bars[j]:SetShown(frac ~= nil)
                        if frac then
                            local rgb = v.rgb or { 0.9, 0.76, 0.36 }
                            r.bars[j]:SetWidth(math.max(1, (c[3] - CELLBAR_GAP - 2) * math.max(0, math.min(1, frac))))
                            r.bars[j]:SetColorTexture(rgb[1], rgb[2], rgb[3], 0.45)
                        end
                        if t.sortKey and c.sort ~= t.sortKey and text ~= "" then text = DIM .. text .. "|r" end
                    end
                    r.cells[j]:SetText(text)
                end
                r.stripe:SetColorTexture(1, 0.82, 0.2, d.mine and 0.13 or 0)
                if not d.mine then r.stripe:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0) end
                r:Show()
            else
                r:Hide()
            end
        end
        t.shown:SetText(n > nrows and string.format(L.SHOWN, off + 1, math.min(n, off + nrows), n) or "")
    end
    return t
end

local function Lit(btns, i)
    for j, b in ipairs(btns) do
        if j == i then b:LockHighlight(); b.sel:Show() else b:UnlockHighlight(); b.sel:Hide() end
    end
end

local function Period() return ns.settings.raidStatsPeriod or "4" end
local function PeriodIndex(v) for i, p in ipairs(PERIOD_LABELS) do if p == v then return i end end return 2 end

-- The range switch (shared by Stats and You).
local function RangeSwitch(parent)
    local labels = { L.RSTATS_RESET, string.format(L.RSTATS_WEEKS, 4), string.format(L.RSTATS_WEEKS, 12), L.RSTATS_ALL }
    local widths = { 80, 50, 54, 64 }
    local x = PAGE_W - (80 + 50 + 54 + 64 + 12) - 8
    local _, btns = UI.Choice(parent, labels, x, -4, widths, function(i)
        ns.settings.raidStatsPeriod = PERIOD_LABELS[i]
        UI.Dirty()
    end)
    for _, b in ipairs(btns) do WithTip(b, { L.RSTATS_RANGE, L.RSTATS_RANGE_TIP }) end
    return btns
end

---------------------------------------------------------------------------------------------------
-- Stats: the overview

local function BuildOverview(s)
    local o = CreateFrame("Frame", nil, s)
    o:SetPoint("TOPLEFT", 0, 0)
    o:SetSize(PAGE_W, H)
    s.ov = o
    o.title = Text(o, ns.GOLD .. L.RSTATS_TITLE .. "|r", "GameFontNormal", 10, -8, 150)
    o.sub = Text(o, "", "GameFontDisableSmall", 150, -10, 300)
    o.range = RangeSwitch(o)
    o.tiles = Tiles(o, -30, 6)
    -- The raid cards.
    o.cards = {}
    local cw = math.floor((PAGE_W - 20 - 8) / 3)
    for i, code in ipairs(RAIDS) do
        local c = CreateFrame("Button", nil, o)
        c:SetPoint("TOPLEFT", 10 + (i - 1) * (cw + 4), -86)
        c:SetSize(cw, 70)
        local box = Box(c, 0, 0, cw, 70)
        box:EnableMouse(false)
        c.name = Text(box, "", "GameFontNormal", 8, -6, cw - 100)
        c.status = Text(box, "", "GameFontHighlightSmall", cw - 98, -7, 90, "RIGHT")
        c.bosses = Text(box, "", "GameFontHighlightSmall", 8, -24, cw - 16)
        c.barBg = box:CreateTexture(nil, "ARTWORK")
        c.barBg:SetColorTexture(1, 1, 1, 0.1)
        c.barBg:SetPoint("TOPLEFT", 8, -40)
        c.barBg:SetSize(cw - 16, 6)
        c.barW = cw - 16
        c.bar = box:CreateTexture(nil, "OVERLAY")
        c.bar:SetPoint("TOPLEFT", 8, -40)
        c.bar:SetSize(1, 6)
        c.best = Text(box, "", "GameFontDisableSmall", 8, -52, cw - 16)
        c.hl = c:CreateTexture(nil, "HIGHLIGHT")
        c.hl:SetAllPoints()
        c.hl:SetColorTexture(1, 0.82, 0, 0.08)
        c.code = code
        c:SetScript("OnClick", function(self) if self.latest then s.OpenNight(self.latest) end end)
        WithTip(c, function()
            local t = { ns.RaidData.BY_CODE[code].name }
            -- Each group's run this reset (11 Dec: groups are kept apart, the card shows the furthest).
            if c.groups and #c.groups > 1 then
                t[#t + 1] = L.RSTATS_GROUPS_HEAD
                for _, g in ipairs(c.groups) do
                    t[#t + 1] = string.format(L.RSTATS_GROUP_LINE, RS().GroupName(g.lead), g.down, c.of or 0)
                end
            end
            if c.bestBy then t[#t + 1] = string.format(L.RSTATS_BEST_BY, RS().GroupName(c.bestBy)) end
            t[#t + 1] = c.latest and L.RSTATS_CARD_TIP or L.RSTATS_CARD_NONE
            return t
        end)
        o.cards[i] = c
    end
    -- The lower panel.
    local tabs = { L.RSTATS_TAB_RECENT, L.RSTATS_TAB_TREND, L.RSTATS_TAB_HEALTH, L.RSTATS_TAB_WALLS, L.RSTATS_TAB_DROPS, L.RSTATS_TAB_BESTS }
    o.TABS = { "recent", "trend", "health", "walls", "drops", "bests" }
    local _, tb = UI.Choice(o, tabs, 10, -160, { 96, 80, 96, 96, 104, 96 }, function(i)
        ns.settings.raidStatsTab = o.TABS[i]
        UI.Dirty()
    end)
    o.tabBtns = tb
    local PY = -188
    o.recent = Table(o, 10, PY, PAGE_W - 20, 8, {
        { L.RSTATS_COL_DATE, 0, 110 }, { L.RSTATS_COL_RAID, 112, 150 }, { L.RSTATS_COL_BOSSES, 264, 70 },
        { L.RSTATS_COL_LENGTH, 336, 80 }, { L.RSTATS_COL_WIPES, 418, 60 }, { L.RSTATS_COL_DEATHS, 480, 60 },
        { L.RSTATS_COL_EPICS, 542, 60 }, { L.RSTATS_COL_PLAYERS, 604, 56 }, { "", 642, 74, "RIGHT" } })
    -- It should be obvious a raid can be clicked (Zacslip 6 Dec, like You > Bosses' "Graph >"):
    -- a gold "Details >" on each row and a gold hint line.
    o.recentHint = Text(o.recent.frame, ns.GOLD .. L.RSTATS_RECENT_HINT .. "|r", "GameFontNormalSmall", 4, -16 - 8 * ROW_H - 1, 400)
    o.health = Table(o, 10, PY, PAGE_W - 20, 4, {
        { L.RSTATS_COL_WHAT, 0, 170 }, { "", 172, 320, bar = true }, { L.RSTATS_COL_MEANS, 494, 222 } })
    o.walls = Table(o, 10, PY, PAGE_W - 20, 9, {
        { L.RSTATS_COL_BOSS, 0, 220 }, { L.RSTATS_COL_RAID, 222, 150 }, { L.RSTATS_COL_WIPES, 374, 240, bar = true },
        { L.RSTATS_COL_KILLS, 616, 80 } })
    -- Boss drops (Zacslip 10 Dec): what dropped, not who got it (the master looter trades it on).
    o.drops = Table(o, 10, PY, PAGE_W - 20, 6, {
        { L.RSTATS_COL_ITEM, 0, 290, icon = true }, { L.RSTATS_COL_BOSS, 292, 180 }, { L.RSTATS_COL_RAID, 474, 120 },
        { L.RSTATS_COL_TIMES, 596, 56 }, { L.RSTATS_COL_LAST, 654, 62 } }, ICON_ROW_H)
    -- Boss bests (Zacslip 12 Dec): each boss's kills, best time and the top DPS / HPS by name; click one
    -- for its page.
    o.bests = Table(o, 10, PY, PAGE_W - 20, 8, {
        { L.RSTATS_COL_BOSS, 0, 170 }, { L.RSTATS_COL_RAID, 172, 100 }, { L.RSTATS_COL_KILLS, 274, 50 },
        { L.RSTATS_COL_BEST_TIME, 326, 70 }, { L.RSTATS_COL_TOP_DPS, 398, 160 }, { L.RSTATS_COL_TOP_HPS, 560, 156 } })
    o.bestsHint = Text(o.bests.frame, ns.GOLD .. L.RSTATS_BESTS_HINT .. "|r", "GameFontNormalSmall", 4, -16 - 8 * ROW_H - 1, 400)
    -- Progress: a bar a reset week (how far that week's run got).
    local tr = CreateFrame("Frame", nil, o)
    tr:SetPoint("TOPLEFT", 10, PY)
    tr:SetSize(PAGE_W - 20, 180)
    o.trend = tr
    tr.head = Text(tr, "", "GameFontHighlightSmall", 0, 0, 420)
    local _, rb = UI.Choice(tr, { "Barrow", "Hyjal", "Onyxia" }, PAGE_W - 20 - 3 * 70 - 8, 4, 70, function(i)
        ns.settings.raidStatsTrend = RAIDS[i]
        UI.Dirty()
    end)
    tr.raidBtns = rb
    tr.cols = {}
    for i = 1, 12 do
        local col = CreateFrame("Frame", nil, tr)
        col:SetSize(50, 150)
        -- One bar per group's run that week (11 Dec: one bar hid the other groups), side by side.
        col.bars, col.values = {}, {}
        for j = 1, TREND_BARS do
            col.bars[j] = col:CreateTexture(nil, "ARTWORK")
            col.bars[j]:SetSize(38, 1)
            col.values[j] = Text(col, "", "GameFontHighlightSmall", 0, 0, 50, "CENTER")
        end
        col.bar, col.value = col.bars[1], col.values[1]
        col.week = Text(col, "", "GameFontDisableSmall", 0, -138, 50, "CENTER")
        col:EnableMouse(true)
        col:SetScript("OnEnter", function(self) if self.tip then Tip(self, self.tip) end end)
        col:SetScript("OnLeave", NoTip)
        tr.cols[i] = col
    end
    tr.empty = Text(tr, "", "GameFontDisable", 8, -26, PAGE_W - 36)
end

local function RunTip(tip, run, of, named)
    if named then tip[#tip + 1] = ns.GOLD .. RS().GroupName(run.lead) .. "|r" end
    tip[#tip + 1] = (run.full and GOOD or "") .. string.format(L.RSTATS_TREND_BOSSES, run.down, of) .. (run.full and "|r" or "")
    tip[#tip + 1] = string.format(L.RSTATS_TREND_RUN, RS().RaidsText(#run.nights), RS().Dur(run.secs), run.wipes)
    if run.fullAt then tip[#tip + 1] = GOOD .. string.format(L.RSTATS_TREND_CLEARED, date("%a %d %b", run.fullAt)) .. "|r" end
    if #run.new > 0 then tip[#tip + 1] = string.format(L.RSTATS_TREND_NEW, table.concat(run.new, ", ")) end
end

local function RefreshTrend(o, period)
    local tr = o.trend
    local code = ns.settings.raidStatsTrend or "bd"
    local ri = 1
    for i, c in ipairs(RAIDS) do if c == code then ri = i end end
    Lit(tr.raidBtns, ri)
    local weeks = period == "12" and 12 or 8
    local list = RS().Trend(code, weeks)
    local any = false
    for _, w in ipairs(list) do if w.run then any = true end end
    local name = ns.RaidData.BY_CODE[code].name
    tr.head:SetText(string.format(L.RSTATS_TREND_HEAD, name))
    tr.empty:SetText(any and "" or string.format(L.RSTATS_TREND_EMPTY, name))
    local cw = math.floor((PAGE_W - 20) / weeks)
    for i, col in ipairs(tr.cols) do
        local w = list[i]
        col:SetShown(w ~= nil and any)
        if w then
            local runs = w.runs or {}
            local shown = math.min(#runs, TREND_BARS)
            col:ClearAllPoints()
            col:SetPoint("TOPLEFT", (i - 1) * cw, -22)
            col:SetSize(cw, 150)
            local latest = i == #list
            local inner = cw - 12
            local bw = shown > 1 and math.floor((inner - (shown - 1) * 2) / shown) or inner
            -- A value over each bar when there's room, else only over the furthest.
            local roomy = shown <= 1 or bw >= 24
            for j = 1, TREND_BARS do
                local bar, value, run = col.bars[j], col.values[j], runs[j]
                local on = j <= math.max(1, shown)
                bar:SetShown(on)
                value:SetShown(on and (roomy or j == 1))
                if on then
                    local of = run and math.max(run.of, run.down) or 0
                    -- Height = how far the run got; a raid with no boss down yet still shows a sliver.
                    local hgt = run and math.max(3, math.floor(104 * (of > 0 and run.down / of or 0))) or 1
                    local x = 6 + (j - 1) * (bw + 2)
                    bar:ClearAllPoints()
                    bar:SetPoint("BOTTOMLEFT", x, 14)
                    bar:SetSize(bw, hgt)
                    if not run then bar:SetColorTexture(1, 1, 1, 0.05)
                    elseif run.full then bar:SetColorTexture(0.44, 0.75, 0.54, latest and 1 or 0.6)
                    else bar:SetColorTexture(0.9, 0.76, 0.36, latest and 1 or 0.5) end
                    value:ClearAllPoints()
                    if roomy and shown > 1 then
                        value:SetPoint("BOTTOMLEFT", col, "BOTTOMLEFT", x - 6, 16 + hgt)
                        value:SetWidth(bw + 12)
                    else
                        value:SetPoint("BOTTOMLEFT", col, "BOTTOMLEFT", 0, 16 + hgt)
                        value:SetWidth(cw)
                    end
                    value:SetText(run and (run.down .. "/" .. of) or "")
                end
            end
            col.week:SetWidth(cw)
            col.week:SetText((latest and ns.GOLD or "") .. date("%d %b", w.at) .. (latest and "|r" or ""))
            if #runs > 0 then
                local tip = { string.format(L.RSTATS_TREND_WEEK, date("%d %b", w.at)) }
                for _, run in ipairs(runs) do
                    if #runs > 1 and #tip > 1 then tip[#tip + 1] = " " end
                    RunTip(tip, run, math.max(run.of, run.down), #runs > 1)
                end
                tip[#tip + 1] = ns.GREY .. L.RSTATS_TREND_RUN_TIP .. "|r"
                col.tip = tip
            else
                col.tip = { string.format(L.RSTATS_TREND_WEEK, date("%d %b", w.at)), L.RSTATS_TREND_NONE }
            end
        end
    end
end

local function RefreshOverview(s, period)
    local o = s.ov
    Lit(o.range, PeriodIndex(period))
    local R = RS()
    o.sub:SetText(string.format(L.RSTATS_LOGGED, R.Logged(period)))
    local ov = R.Overview(period)
    local c, p = ov.cur, ov.prev or {}
    local pct = function(v) return math.floor(v * 100 + 0.5) .. " pts" end
    -- Beside each big number: an average (Zacslip 6 Dec: the cards looked bare).
    local function Grey(t) return ns.GREY .. t .. "|r" end
    local function Per(v, n, fmt) return (v and n and n > 0) and Grey(string.format(fmt, string.format("%.1f", v / n))) or nil end
    local from = R.Range(period)
    local weeks = from and (R.Week(GetServerTime()) - R.Week(from) + 1) or nil
    o.tiles[1].Set(L.RSTATS_T_NIGHTS, tostring(c.nights), Delta(c.nights, p.nights), { L.RSTATS_T_NIGHTS, L.RSTATS_T_NIGHTS_TIP, L.RSTATS_T_SIDE_WEEK_TIP },
        Per(c.nights, weeks, L.RSTATS_SIDE_WEEK))
    o.tiles[2].Set(L.RSTATS_T_KILLS, tostring(c.kills), Delta(c.kills, p.kills), { L.RSTATS_T_KILLS, L.RSTATS_T_KILLS_TIP, L.RSTATS_T_SIDE_TIP },
        Per(c.kills, c.nights, L.RSTATS_SIDE_RAID))
    o.tiles[3].Set(L.RSTATS_T_ATT, R.Pct(c.att), Delta(c.att, p.att, false, pct), { L.RSTATS_T_ATT, L.RSTATS_T_ATT_TIP })
    o.tiles[4].Set(L.RSTATS_T_WIPES, tostring(c.wipes), Delta(c.wipes, p.wipes, true), { L.RSTATS_T_WIPES, L.RSTATS_T_WIPES_TIP, L.RSTATS_T_SIDE_TIP },
        Per(c.wipes, c.nights, L.RSTATS_SIDE_RAID))
    o.tiles[5].Set(L.RSTATS_T_EPICS, tostring(c.epics), Delta(c.epics, p.epics), { L.RSTATS_T_EPICS, L.RSTATS_T_EPICS_TIP, L.RSTATS_T_SIDE_TIP },
        Per(c.epics, c.nights, L.RSTATS_SIDE_RAID))
    o.tiles[6].Set(L.RSTATS_T_GOLD, R.Gold(c.gold), Delta(c.gold and c.gold / 10000, p.gold and p.gold / 10000, false,
        function(v) return R.Comma(v) .. "g" end), { L.RSTATS_T_GOLD, L.RSTATS_T_GOLD_TIP, L.RSTATS_T_CORNER_TIP }, nil,
        -- The gold number is too wide for one beside it: the average sits on the label's line (short label).
        (c.gold and c.nights > 0) and Grey(string.format(L.RSTATS_SIDE_RAID, R.Gold(c.gold / c.nights))) or nil)
    for _, card in ipairs(o.cards) do
        local d = R.Card(card.code, period)
        card.latest = d.latest and d.latest.k or nil
        card.name:SetText(ns.GOLD .. d.name .. "|r " .. ns.GREY .. "(" .. d.size .. ")|r")
        local st = d.status == "farm" and (GOOD .. L.RSTATS_FARM .. "|r") or (d.status == "prog" and (ns.GOLD .. L.RSTATS_PROG .. "|r"))
            or (ns.GREY .. L.RSTATS_NOT_YET .. "|r")
        card.status:SetText(st)
        card.groups, card.of = d.groups, math.max(d.of, d.down)
        local bossText = #d.groups > 1 and string.format(L.RSTATS_CARD_BOSSES_GROUPS, d.down, d.of, #d.groups)
            or string.format(L.RSTATS_CARD_BOSSES, d.down, d.of)
        card.bosses:SetText(d.of > 0 and bossText or (ns.GREY .. L.RSTATS_CARD_NO_KILLS .. "|r"))
        local full = d.of > 0 and d.down >= d.of
        card.bar:SetWidth(math.max(1, card.barW * (d.of > 0 and d.down / d.of or 0)))
        if full then card.bar:SetColorTexture(0.44, 0.75, 0.54, 1) else card.bar:SetColorTexture(0.91, 0.72, 0.35, 1) end
        card.bar:SetShown(d.down > 0)
        -- Which group did it, once more than one group has run this raid (11 Dec).
        local by = function(lead) return d.manyGroups and lead and (ns.GREY .. " - " .. lead .. "|r") or "" end
        card.bestBy = d.best and d.bestLead or ((d.furthest or 0) > 0 and d.furthestLead) or nil
        if d.best then card.best:SetText(string.format(L.RSTATS_CARD_BEST, R.Dur(d.best), R.RaidsText(d.bestNights), d.runs) .. by(d.bestLead))
        elseif (d.furthest or 0) > 0 then card.best:SetText(string.format(L.RSTATS_CARD_FURTHEST, d.furthest, math.max(d.of, d.furthest), d.runs) .. by(d.furthestLead))
        else card.best:SetText(string.format(L.RSTATS_CARD_NOT_CLEARED, d.runs)) end
    end
    local tab = ns.settings.raidStatsTab or "recent"
    local ti = 1
    for i, t in ipairs(o.TABS) do if t == tab then ti = i end end
    tab = o.TABS[ti]
    Lit(o.tabBtns, ti)
    for _, t in ipairs(o.TABS) do
        local f = o[t]
        if f.frame then f.frame:SetShown(t == tab) else f:SetShown(t == tab) end
    end
    local since = R.Range(period)
    if tab == "recent" then
        local rows = {}
        -- Which group's run each raid is in, and how many groups ran that raid that week (11 Dec:
        -- rows from two groups looked the same; the group shows when there was more than one).
        local runOf, perWeek = {}, {}
        for _, code in ipairs(RAIDS) do
            for _, run in ipairs(R.Runs(code)) do
                local wk = code .. ":" .. run.wk
                perWeek[wk] = (perWeek[wk] or 0) + 1
                for _, x in ipairs(run.nights) do runOf[x.k] = run end
            end
        end
        for _, n in ipairs(R.Nights(since)) do
            local ns_ = R.Night(n)
            local _, of = R.Learned(n.r)
            local key = n.k
            local run = runOf[n.k]
            local group = run and (perWeek[n.r .. ":" .. run.wk] or 0) > 1 and R.GroupName(run.lead) or nil
            rows[#rows + 1] = { cells = { UI.DayText(n.at), ns.GOLD .. ns.RaidNight.RaidName(n) .. "|r"
                .. (group and (ns.GREY .. " - " .. (run.lead or "?") .. "|r") or ""),
                n.r == ns.RaidNight.OTHER and tostring(ns_.kills) or (ns_.kills .. "/" .. math.max(of, ns_.kills)),
                R.Dur(ns_.length), ns_.wipes > 0 and (BAD .. ns_.wipes .. "|r") or "0",
                ns_.hasMeter and tostring(ns_.deaths) or "-", tostring(ns_.epics), tostring(ns_.players),
                ns.GOLD .. L.RSTATS_DETAILS_LINK .. "|r" },
                tip = function()
                    local t = { ns.RaidNight.RaidName(n) .. ", " .. UI.DayText(n.at) }
                    if group then t[#t + 1] = group end
                    t[#t + 1] = L.RSTATS_OPEN_TIP
                    return t
                end,
                click = function() s.OpenNight(key) end }
        end
        o.recent.Set(rows, L.RSTATS_EMPTY)
        o.recentHint:SetShown(#rows > 0)
    elseif tab == "trend" then
        RefreshTrend(o, period)
    elseif tab == "health" then
        local h = R.Health(period)
        local function Row_(label, v, frac, means, tip)
            return { cells = { label, { text = v, bar = frac or 0, rgb = { 0.44, 0.75, 0.54 } }, ns.GREY .. means .. "|r" },
                tip = function() return { label, tip } end }
        end
        o.health.Set({
            Row_(L.RSTATS_H_ATT, R.Pct(h.att), h.att, L.RSTATS_H_ATT_MEANS, L.RSTATS_T_ATT_TIP),
            Row_(L.RSTATS_H_ONTIME, R.Pct(h.onTime), h.onTime, L.RSTATS_H_ONTIME_MEANS, L.RSTATS_H_ONTIME_TIP),
            Row_(L.RSTATS_H_DEPTH, R.Pct(h.depth), h.depth and math.min(1, h.depth / 1.5), L.RSTATS_H_DEPTH_MEANS, L.RSTATS_H_DEPTH_TIP),
            Row_(L.RSTATS_H_PLAYERS, h.players and string.format("%.1f", h.players) or "-", h.players and math.min(1, h.players / 40),
                L.RSTATS_H_PLAYERS_MEANS, L.RSTATS_H_PLAYERS_TIP),
        }, L.RSTATS_EMPTY)
    elseif tab == "walls" then
        local list = R.Walls(period)
        local most = list[1] and list[1].wipes or 1
        local rows = {}
        for _, w in ipairs(list) do
            rows[#rows + 1] = { cells = { w.name, ns.GREY .. w.raid .. "|r", { text = BAD .. w.wipes .. "|r", bar = w.wipes / most, rgb = { 0.88, 0.48, 0.4 } },
                tostring(w.kills) }, tip = function()
                local t = { w.name, string.format(L.RSTATS_WALL_TIP, w.wipes, w.kills) }
                if w.toFirst then t[#t + 1] = string.format(L.RSTATS_WALL_FIRST, w.toFirst)
                elseif w.pulls then t[#t + 1] = string.format(L.RSTATS_WALL_NOT_YET, w.pulls) end
                return t
            end }
        end
        o.walls.Set(rows, L.RSTATS_WALLS_EMPTY)
    elseif tab == "bests" then
        local rows = {}
        local function Who(b)
            if not b then return "-" end
            return string.format(L.RSTATS_BEST_WHO, NameText(b.name, b.class), R.Big(b.v))
        end
        for _, b in ipairs(R.BossBests(period)) do
            local key, name = b.key, b.name
            rows[#rows + 1] = { cells = { b.name, ns.GREY .. b.raid .. "|r", tostring(b.kills), b.best and R.Dur(b.best) or "-",
                Who(b.dps), Who(b.hps) },
                tip = function()
                    local t = { b.name .. ns.GREY .. " - " .. b.raid .. "|r" }
                    if b.dps then t[#t + 1] = string.format(L.RSTATS_BEST_ON, L.RSTATS_COL_TOP_DPS, Who(b.dps), date("%d %b", b.dps.at)) end
                    if b.hps then t[#t + 1] = string.format(L.RSTATS_BEST_ON, L.RSTATS_COL_TOP_HPS, Who(b.hps), date("%d %b", b.hps.at)) end
                    t[#t + 1] = L.RSTATS_BESTS_TIP
                    t[#t + 1] = ns.GREY .. L.RSTATS_BESTS_HINT .. "|r"
                    return t
                end,
                click = function() s.OpenBoss(key, name) end }
        end
        o.bests.Set(rows, L.RSTATS_BESTS_EMPTY)
        o.bestsHint:SetShown(#rows > 0)
    elseif tab == "drops" then
        local rows = {}
        for _, d in ipairs(R.BossDrops(period)) do
            rows[#rows + 1] = { cells = { { text = ItemText(d.i, d.q), icon = ItemIcon(d.i) }, d.boss, ns.GREY .. d.raid .. "|r",
                tostring(d.times), ns.GREY .. date("%d %b", d.last) .. "|r" }, item = d.i }
        end
        o.drops.Set(rows, L.RSTATS_DROPS_EMPTY)
    end
end

---------------------------------------------------------------------------------------------------
-- Stats: one raid

local LOOT_FILTERS = { "all", "boss", "trash", "epic", "mat" }

local function BuildReport(s)
    local r = CreateFrame("Frame", nil, s)
    r:SetPoint("TOPLEFT", 0, 0)
    r:SetSize(PAGE_W, H)
    s.rp = r
    r.back = WithTip(Button(r, L.RSTATS_BACK, 92, 8, -6, function()
        s.night, s.pull = nil, nil
        -- Opened from You > Other raids: back there. From a boss page: back to it (s.boss is kept).
        if s.fromYou then s.fromYou = nil; ns.settings.raidView = "you" end
        if not s.fromBoss then s.boss = nil end
        s.fromBoss = nil
        UI.Dirty()
    end, 22), function()
        if s.fromYou then return { L.RYOU_BACK_YOU, L.RYOU_BACK_YOU_TIP } end
        if s.fromBoss then return { L.RSTATS_BACK_BOSS, L.RSTATS_BACK_BOSS_TIP } end
        return { L.RSTATS_BACK, L.RSTATS_BACK_TIP }
    end)
    r.title = Text(r, "", "GameFontNormalLarge", 108, -9, 230)
    r.prev = WithTip(Button(r, "<", 24, 470, -6, function() s.Step(1) end, 22), { L.RSTATS_PREV })
    r.date = Text(r, "", "GameFontHighlight", 496, -10, 150, "CENTER")
    r.next = WithTip(Button(r, ">", 24, 648, -6, function() s.Step(-1) end, 22), { L.RSTATS_NEXT })
    r.meta = Text(r, "", "GameFontHighlightSmall", 10, -30, PAGE_W - 20, "RIGHT")
    r.tiles = Tiles(r, -46, 6)
    -- The timeline.
    local tl = CreateFrame("Frame", nil, r)
    tl:SetPoint("TOPLEFT", 10, -102)
    tl:SetSize(PAGE_W - 20, 14)
    r.tl = tl
    tl.bg = tl:CreateTexture(nil, "BACKGROUND")
    tl.bg:SetAllPoints()
    tl.bg:SetColorTexture(1, 1, 1, 0.08)
    tl.segs = {}
    tl.from = Text(r, "", "GameFontDisableSmall", 10, -118, 120)
    tl.mid = Text(r, "", "GameFontDisableSmall", PAGE_W / 2 - 60, -118, 120, "CENTER")
    tl.to = Text(r, "", "GameFontDisableSmall", PAGE_W - 130, -118, 120, "RIGHT")
    tl.none = Text(r, "", "GameFontDisableSmall", 14, -103, 400)
    -- The picked fight: a white frame around its block.
    tl.pick = tl:CreateTexture(nil, "BORDER")
    tl.pick:SetColorTexture(1, 1, 1, 1)
    tl.pick:Hide()
    -- Each block is a button (Zacslip 12 Dec: "each section on the timeline should be selectable"):
    -- a click shows that fight alone, a second click (or Whole raid) the whole raid again.
    function tl.Seg(i)
        local g = tl.segs[i]
        if g then return g end
        g = CreateFrame("Button", nil, tl)
        g.tex = g:CreateTexture(nil, "ARTWORK")
        g.tex:SetAllPoints()
        g:SetScript("OnEnter", function(self) if self.tip then Tip(self, self.tip) end end)
        g:SetScript("OnLeave", NoTip)
        g:SetScript("OnClick", function(self)
            s.pull = (s.pull ~= self.idx) and self.idx or nil
            UI.Dirty()
        end)
        tl.segs[i] = g
        return g
    end
    r.showing = Text(r, "", "GameFontHighlightSmall", 10, -119, PAGE_W - 130)
    r.whole = WithTip(Button(r, L.RSTATS_WHOLE, 100, PAGE_W - 110, -117, function()
        s.pull = nil
        UI.Dirty()
    end, 16), { L.RSTATS_WHOLE, L.RSTATS_WHOLE_TIP })
    -- Sub-tabs.
    r.TABS = { "bosses", "group", "meter", "loot" }
    local _, tb = UI.Choice(r, { L.RSTATS_TAB_BOSSES, L.RSTATS_TAB_GROUP, L.RSTATS_TAB_METER, L.RSTATS_TAB_LOOT }, 10, -132,
        { 70, 64, 124, 56 }, function(i) ns.settings.raidReportTab = r.TABS[i]; UI.Dirty() end)
    r.tabBtns = tb
    -- Loot filters and which raids.
    local fl = { L.RSTATS_F_ALL, L.RSTATS_F_BOSS, L.RSTATS_F_TRASH, L.RSTATS_F_EPIC, L.RSTATS_F_MAT }
    local _, fb = UI.Choice(r, fl, 340, -132, { 40, 60, 52, 46, 74 }, function(i) ns.settings.raidLootFilter = LOOT_FILTERS[i]; UI.Dirty() end)
    r.filterBtns = fb
    r.scope, r.scopeText = UI.Check(r, L.RSTATS_SCOPE_ALL, 632, -131, false, function(on)
        ns.settings.raidLootAll = on
        UI.Dirty()
    end)
    WithTip(r.scope, { L.RSTATS_SCOPE_ALL, L.RSTATS_SCOPE_ALL_TIP })
    local PY = -160
    r.bosses = Table(r, 10, PY, PAGE_W - 20, 10, {
        { L.RSTATS_COL_BOSS, 0, 220 }, { L.RSTATS_COL_KILLTIME, 222, 90 }, { L.RSTATS_COL_WIPES, 314, 60 },
        { L.RSTATS_COL_DEATHS, 376, 60 }, { L.RSTATS_COL_VSLAST, 438, 140 }, { L.RSTATS_COL_BEST, 580, 136 } })
    -- Every player by name (Zacslip 12 Dec), sortable by any number; the sorted column gets the bars,
    -- each inside its own number's cell (23 Dec).
    r.meter = Table(r, 10, PY, PAGE_W - 20, 9, {
        { L.RSTATS_COL_NAME, 0, 176 }, { L.RSTATS_COL_DPS, 178, 106, cellbar = true, sort = "dps" },
        { L.RSTATS_COL_HPS, 286, 106, cellbar = true, sort = "hps" }, { L.RSTATS_COL_DAMAGE, 394, 106, cellbar = true, sort = "dd" },
        { L.RSTATS_COL_HEALING, 502, 106, cellbar = true, sort = "hd" }, { L.RSTATS_COL_TAKEN, 610, 106, cellbar = true, sort = "td" } })
    r.meter.onSort = function(key) ns.settings.raidPlayerSort = key; UI.Dirty() end
    r.meterNote = Text(r, ns.GREY .. L.RSTATS_PLAYERS_WHOLE .. "|r", "GameFontDisableSmall", 10, -352, PAGE_W - 220)
    r.loot = Table(r, 10, PY, PAGE_W - 20, 7, {
        { L.RSTATS_COL_ITEM, 0, 280, icon = true }, { L.RSTATS_COL_SLOT, 282, 130 }, { L.RSTATS_COL_SOURCE, 414, 160 },
        { L.RSTATS_COL_WENT, 576, 140 } }, ICON_ROW_H)
    r.lootCounts = Text(r, "", "GameFontHighlightSmall", 10, -352, PAGE_W - 20)
    -- The group.
    local g = CreateFrame("Frame", nil, r)
    g:SetPoint("TOPLEFT", 10, PY)
    g:SetSize(PAGE_W - 20, 200)
    r.group = g
    g.roles = Text(g, "", "GameFontHighlightSmall", 0, 0, PAGE_W - 20)
    g.post = Text(g, "", "GameFontHighlightSmall", 0, -16, PAGE_W - 20)
    g.barBg = g:CreateTexture(nil, "BACKGROUND")
    g.barBg:SetColorTexture(1, 1, 1, 0.08)
    g.barBg:SetPoint("TOPLEFT", 0, -36)
    g.barBg:SetSize(PAGE_W - 20, 12)
    g.segs = {}
    for i = 1, 14 do
        local t = g:CreateTexture(nil, "ARTWORK")
        t:SetHeight(12)
        g.segs[i] = t
    end
    g.classes = Table(g, 0, -56, PAGE_W - 20, 7, {
        { L.RSTATS_COL_CLASS, 0, 180 }, { L.RSTATS_COL_PLAYERS, 182, 90 }, { L.RSTATS_COL_SHARE, 274, 442, bar = true } })

    -- Step through this raid's records: +1 = older, -1 = newer.
    function s.Step(d)
        local n = s.night and RS().RN().Nights()[s.night]
        if not n then return end
        local list = RS().RN().List(nil, n.r)
        for i, x in ipairs(list) do
            if x.k == n.k and list[i + d] then s.night, s.pull = list[i + d].k, nil; break end
        end
        UI.Dirty()
    end
end

local function RefreshReport(s, n)
    local r = s.rp
    local R, RN = RS(), RS().RN()
    local st = R.Night(n)
    local before = R.Before(n)
    local sb = before and R.Night(before) or {}
    local _, of = R.Learned(n.r)
    r.title:SetText(ns.GOLD .. RN.RaidName(n) .. "|r")
    r.date:SetText(date("%a %d %b", n.at))
    r.back:SetText(s.fromYou and L.RYOU_BACK_YOU or (s.fromBoss and L.RSTATS_BACK_BOSS) or L.RSTATS_BACK)
    if s.pull and not n.e[s.pull] then s.pull = nil end
    local pick = s.pull
    local pp = pick and R.Pull(n, pick)
    local guild = RN.IsGuild(n)
    local list = guild and RN.List(nil, n.r) or { n }        -- another raid (You): no stepping
    local idx = 1
    for i, x in ipairs(list) do if x.k == n.k then idx = i end end
    r.prev:SetEnabled(idx < #list)
    r.next:SetEnabled(idx > 1)
    local when = st.from and (UI.TimeText(st.from) .. " - " .. UI.TimeText(st.to)) or UI.TimeText(n.at)
    local run = guild and n.r ~= RN.OTHER and R.RunOf(n)
    r.meta:SetText(string.format(L.RSTATS_META, when, st.players,
        n.r == RN.OTHER and tostring(st.kills) or (st.kills .. "/" .. math.max(of, st.kills)))
        .. ((run and run.nights > 1) and string.format(L.RSTATS_META_RUN, run.down, math.max(of, run.down), R.RaidsText(run.nights)) or ""))
    local T = r.tiles
    if pp then
        -- One fight picked: its own numbers, against the pull of the same boss before it.
        local pv = pp.prev or {}
        local vsP = pp.prev and string.format(L.RSTATS_VS_PULL, date("%d %b %H:%M", pp.prev.e.s)) or L.RSTATS_NO_PULL_BEFORE
        local bothKills = pp.kill and pv.kill
        T[1].Set(L.RSTATS_T_FIGHT, pp.secs and R.Dur(pp.secs) or "-", bothKills and Delta(pp.secs, pv.secs, true, R.Dur) or "",
            { L.RSTATS_T_FIGHT, L.RSTATS_T_FIGHT_TIP, vsP })
        T[2].Set(L.RSTATS_T_RESULT, pp.kill and (GOOD .. L.RSTATS_KILL .. "|r") or (BAD .. L.RSTATS_WIPE .. "|r"),
            ns.GREY .. string.format(L.RSTATS_PULL_N, pick) .. "|r", { L.RSTATS_T_RESULT, L.RSTATS_T_RESULT_TIP })
        -- 18 Dec: a pull the meter couldn't be read for says so (not "-"), and numbers taken from
        -- another raider's copy say that in the tooltip.
        local nr = (not pp.e.dd and not pp.e.dn and not pp.e.hd) and (ns.GREY .. L.RSTATS_NOT_READ .. "|r") or nil
        -- 23 Dec: and numbers added up from the meter's pieces, or read by difference, say how.
        local how = (pp.e.rv == "p" and L.RSTATS_PIECES_TIP) or (pp.e.rv == "o" and L.RSTATS_DIFF_TIP) or nil
        if pp.e.fl then how = how and (L.RSTATS_FROM_COPY_TIP .. " " .. how) or L.RSTATS_FROM_COPY_TIP end
        local note = nr and (ns.GREY .. L.RSTATS_NOT_READ_TIP .. "|r") or (how and (ns.GREY .. how .. "|r")) or nil
        local function PullTip(a, b) return { a, b, vsP, note } end
        T[3].Set(L.RSTATS_T_DEATHS, nr or (pp.deaths and tostring(pp.deaths) or "-"), Delta(pp.deaths, pv.deaths, true),
            PullTip(L.RSTATS_T_DEATHS, L.RSTATS_T_PULL_DEATHS_TIP))
        T[4].Set(L.RSTATS_T_PULL_DPS, nr or R.Big(pp.dps), Delta(pp.dps, pv.dps, false, R.Big), PullTip(L.RSTATS_T_PULL_DPS, L.RSTATS_T_PULL_DPS_TIP))
        T[5].Set(L.RSTATS_T_PULL_HPS, nr or R.Big(pp.hps), Delta(pp.hps, pv.hps, false, R.Big), PullTip(L.RSTATS_T_PULL_HPS, L.RSTATS_T_PULL_HPS_TIP))
        T[6].Set(L.RSTATS_T_TAKEN, nr or R.Big(pp.taken), Delta(pp.taken, pv.taken, true, R.Big), PullTip(L.RSTATS_T_TAKEN, L.RSTATS_T_TAKEN_TIP))
    end
    local vs = before and string.format(L.RSTATS_VS_DATE, date("%d %b", before.at)) or L.RSTATS_NO_BEFORE
    if not pp then
    T[1].Set(L.RSTATS_T_CLEAR, R.Dur(st.length), Delta(st.length, sb.length, true, R.Dur), { L.RSTATS_T_CLEAR, L.RSTATS_T_CLEAR_TIP, vs })
    T[2].Set(L.RSTATS_T_BOSSPCT, R.Pct(st.bossPct), Delta(st.bossPct, sb.bossPct, false, function(v) return math.floor(v * 100 + 0.5) .. " pts" end),
        { L.RSTATS_T_BOSSPCT, L.RSTATS_T_BOSSPCT_TIP, vs })
    T[3].Set(L.RSTATS_T_WIPES, tostring(st.wipes), Delta(st.wipes, sb.wipes, true), { L.RSTATS_T_WIPES, L.RSTATS_T_WIPES_ONE_TIP, vs })
    T[4].Set(L.RSTATS_T_DEATHS, st.hasMeter and tostring(st.deaths) or "-",
        st.hasMeter and sb.hasMeter and Delta(st.deaths, sb.deaths, true) or "", { L.RSTATS_T_DEATHS, L.RSTATS_T_DEATHS_TIP, vs })
    T[5].Set(L.RSTATS_T_DPS, R.Big(st.dps), Delta(st.dps, sb.dps, false, R.Big), { L.RSTATS_T_DPS, L.RSTATS_T_DPS_TIP, vs })
    T[6].Set(L.RSTATS_T_EPICS, tostring(st.epics), Delta(st.epics, sb.epics), { L.RSTATS_T_EPICS, L.RSTATS_T_EPICS_ONE_TIP, vs })
    end
    -- The timeline.
    local tl = r.tl
    local span = (st.from and st.to and st.to > st.from) and (st.to - st.from) or nil
    local W = PAGE_W - 20
    for i, e in ipairs(n.e) do
        local g = tl.Seg(i)
        if span then
            local x = math.floor((e.s - st.from) / span * W)
            local w = math.max(3, math.floor((e.f - e.s) / span * W))
            g:ClearAllPoints()
            g:SetPoint("TOPLEFT", math.min(x, W - 3), 0)
            g:SetSize(w, 14)
            -- A fight picked: the others fade, the picked one gets a white frame.
            local a = (pick and pick ~= i) and 0.4 or 0.95
            if e.o == 1 then g.tex:SetColorTexture(0.44, 0.75, 0.54, a) else g.tex:SetColorTexture(0.88, 0.48, 0.4, a) end
            g.idx = i
            g.tip = { e.n, (e.o == 1 and (GOOD .. L.RSTATS_KILL .. "|r") or (BAD .. L.RSTATS_WIPE .. "|r"))
                .. "  " .. UI.TimeText(e.s) .. (e.f > e.s and ("  (" .. R.Dur(e.f - e.s) .. ")") or ""), ns.GREY .. L.RSTATS_TL_TIP_CLICK .. "|r" }
            if pick == i then
                tl.pick:ClearAllPoints()
                tl.pick:SetPoint("TOPLEFT", g, "TOPLEFT", -2, 2)
                tl.pick:SetPoint("BOTTOMRIGHT", g, "BOTTOMRIGHT", 2, -2)
            end
            g:Show()
        else
            g:Hide()
        end
    end
    for i = #n.e + 1, #tl.segs do tl.segs[i]:Hide() end
    tl.none:SetText(span and "" or L.RSTATS_TL_NONE)
    -- A pull picked: the Showing line and Whole raid always show (also with no timeline to click,
    -- a record whose only kill has no length), so there's always a way back.
    local picked = pp and true or false
    tl.pick:SetShown(picked and span and true or false)
    tl.from:SetText((span and not picked) and UI.TimeText(st.from) or "")
    tl.mid:SetText((span and not picked) and UI.TimeText(st.from + span / 2) or "")
    tl.to:SetText((span and not picked) and UI.TimeText(st.to) or "")
    r.showing:SetText(picked and string.format(L.RSTATS_TL_SHOWING, pp.e.n, pick, #n.e,
        (pp.kill and (GOOD .. L.RSTATS_KILL .. "|r") or (BAD .. L.RSTATS_WIPE .. "|r"))
        .. (pp.secs and (" " .. R.Dur(pp.secs)) or "")) or "")
    r.whole:SetShown(picked and true or false)
    -- Sub-tabs.
    local tab = ns.settings.raidReportTab or "bosses"
    local ti = 1
    for i, t in ipairs(r.TABS) do if t == tab then ti = i end end
    tab = r.TABS[ti]
    Lit(r.tabBtns, ti)
    r.bosses.frame:SetShown(tab == "bosses")
    r.meter.frame:SetShown(tab == "meter")
    r.meterNote:SetShown(tab == "meter" and not pp)
    r.loot.frame:SetShown(tab == "loot")
    r.lootCounts:SetShown(tab == "loot")
    r.group:SetShown(tab == "group")
    for _, b in ipairs(r.filterBtns) do b:SetShown(tab == "loot") end
    r.scope:SetShown(tab == "loot")
    r.scopeText:SetShown(tab == "loot")
    if tab == "bosses" then
        local rows = {}
        for _, b in ipairs(R.NightBosses(n)) do
            local vsl = ""
            if b.vsLast then
                vsl = (b.vsLast <= 0 and (GOOD .. "-" .. R.Dur(-b.vsLast)) or (BAD .. "+" .. R.Dur(b.vsLast))) .. "|r"
            end
            rows[#rows + 1] = { cells = { b.name,
                b.kill and (b.kill > 0 and (GOOD .. R.Dur(b.kill) .. "|r") or (GOOD .. L.RSTATS_KILLED .. "|r")) or (BAD .. L.RSTATS_NOT_KILLED .. "|r"),
                b.wipes > 0 and (BAD .. b.wipes .. "|r") or "0", b.hasDeaths and tostring(b.deaths) or "-", vsl,
                b.best and R.Dur(b.best) or "-" },
                mine = pp and R.BossKey(n, pp.e) == b.key or nil,
                tip = function() return { b.name, L.RSTATS_BOSS_TIP } end }
        end
        r.bosses.Set(rows, L.RSTATS_NO_PULLS)
    elseif tab == "meter" then
        -- Everyone by name: the whole raid, or the picked fight.
        local key = PlayerSort()
        r.meter.SetSort(key)
        local players = R.SortPlayers(R.Players(n, pick), key)
        local most = 0
        for _, p in ipairs(players) do most = math.max(most, p[key] or 0) end
        local rows = {}
        for _, p in ipairs(players) do
            local cr, cg, cb = ClassRGB(p.class)
            local function Cell(k, v)
                return { text = R.Big(v), bar = (k == key and most > 0) and (v or 0) / most or nil, rgb = { cr, cg, cb } }
            end
            rows[#rows + 1] = { cells = { NameText(p.name, p.class), Cell("dps", p.dps), Cell("hps", p.hps), Cell("dd", p.dd),
                Cell("hd", p.hd), Cell("td", p.td) },
                mine = p.name == ns.me or nil,
                tip = function()
                    return { NameText(p.name, p.class), string.format(L.RSTATS_PLAYER_TIP_DPS, R.Big(p.dps), R.Big(p.hps)),
                        string.format(L.RSTATS_PLAYER_TIP_AMOUNTS, R.Comma(p.dd), R.Comma(p.hd), R.Comma(p.td)),
                        pick and string.format(L.RSTATS_PLAYER_TIP_FIGHT, p.dn)
                            or string.format(L.RSTATS_PLAYER_TIP_FIGHTS, p.fights, R.Dur(p.secs), p.dn) }
                end }
        end
        r.meter.Set(rows, pick and L.RSTATS_PLAYERS_EMPTY_PULL or L.RSTATS_PLAYERS_EMPTY)
    elseif tab == "loot" then
        local filter = ns.settings.raidLootFilter or "all"
        local fi = 1
        for i, f in ipairs(LOOT_FILTERS) do if f == filter then fi = i end end
        Lit(r.filterBtns, fi)
        local all = ns.settings.raidLootAll and true or false
        r.scope:SetChecked(all)
        local nights = (all and RN.IsGuild(n)) and R.Nights((R.Range(Period())), nil, n.r) or { n }
        -- A picked fight: its loot only, and only when the list is this raid alone (with All raids
        -- ticked the list is every raid of the period, so the pick doesn't apply).
        local onePull = (pick and #nights == 1 and nights[1] == n) and pick or nil
        local rows_, counts = R.Loot(nights, LOOT_FILTERS[fi], onePull)
        for _, l in ipairs(rows_) do l.raid = all and (ns.RaidNight.RaidName(l.n) .. ", " .. date("%d %b", l.at)) or nil end
        local rows = {}
        -- One row per item, with how many (Zacslip, 11 Dec).
        for _, d in ipairs(R.Collapse(rows_)) do
            rows[#rows + 1] = { cells = { { text = FoldedText(d), icon = ItemIcon(d.i) }, ns.GREY .. R.ItemKind(d.i).slot .. "|r",
                FoldedSource(d) .. (all and (ns.GREY .. "  " .. date("%d %b", d.last) .. "|r") or ""),
                FoldedWho(d) }, item = d.i, extra = function() return FoldedTip(d, true) end }
        end
        r.loot.Set(rows, L.RSTATS_LOOT_EMPTY)
        if onePull then
            r.lootCounts:SetText(string.format(L.RSTATS_LOOT_COUNTS_PULL, counts.total, counts.epic, counts.set, counts.boe, counts.mat))
        else
            r.lootCounts:SetText(string.format(L.RSTATS_LOOT_COUNTS, counts.total, counts.epic, counts.set, counts.boe, counts.mat, R.Gold(counts.gold)))
        end
    elseif tab == "group" then
        local g = r.group
        local d = R.NightGroup(n)
        g.roles:SetText(string.format(L.RSTATS_ROLES, d.total, UI.ROLE_ICON.t, d.roles.t, UI.ROLE_ICON.h, d.roles.h, UI.ROLE_ICON.d, d.roles.d,
            d.roles["?"], d.outside))
        g.post:SetText(d.postIn and string.format(L.RSTATS_POST_LINE, d.postIn, d.postSigned or 0, d.credited or 0) or (ns.GREY .. L.RSTATS_NO_POST .. "|r"))
        local x, W2 = 0, PAGE_W - 20
        for i, t in ipairs(g.segs) do
            local c = d.classes[i]
            if c and d.total > 0 then
                local w = math.max(1, math.floor(W2 * c.n / d.total))
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", x, -36)
                t:SetWidth(w)
                t:SetColorTexture(ClassRGB(c.class))
                t:Show()
                x = x + w
            else
                t:Hide()
            end
        end
        local rows = {}
        for _, c in ipairs(d.classes) do
            local cr, cg, cb = ClassRGB(c.class)
            local share = c.n / math.max(1, d.total)
            rows[#rows + 1] = { cells = { ClassText(c.class), tostring(c.n), { text = R.Pct(share), bar = share, rgb = { cr, cg, cb } } } }
        end
        g.classes.Set(rows, L.RSTATS_NO_PULLS)
    end
end

---------------------------------------------------------------------------------------------------
-- Raids > Loot (Zacslip, 11 Dec): everything picked up in the guild's raids, from the raid records:
-- pick a raid (or all), then a rarity; one row per item with how many. Before, this listed only the
-- addon's raid roll winners, and the guild hands loot out with master loot, so it stayed empty.

local LOOT_RAIDS = { false, "bd", "hy", "on" }          -- false = every raid
local RARITIES = { false, "epic", "rare", "uncommon", "common" }

function UI.RaidLootBuild(p)
    local b = Box(p, 0, -BAR_H, PAGE_W, H)
    b.title = Text(b, "", "GameFontNormal", 10, -8, 460)
    Text(b, L.RLOOT_RAID, "GameFontHighlightSmall", 10, -34, 40)
    local _, rb = UI.Choice(b, { L.RLOOT_ALL, "Barrow", "Hyjal", "Onyxia" }, 48, -28, { 44, 70, 60, 64 }, function(i)
        ns.settings.raidLootRaid = LOOT_RAIDS[i] or nil
        b.table.offset = 0
        UI.Dirty()
    end)
    b.raidBtns = rb
    Text(b, L.RLOOT_RARITY, "GameFontHighlightSmall", 330, -34, 50)
    local _, qb = UI.Choice(b, { L.RLOOT_ALL, L.RLOOT_EPIC, L.RLOOT_RARE, L.RLOOT_UNCOMMON, L.RLOOT_COMMON }, 384, -28,
        { 44, 64, 64, 80, 72 }, function(i)
            ns.settings.raidLootRarity = RARITIES[i] or nil
            b.table.offset = 0
            UI.Dirty()
        end)
    b.rarityBtns = qb
    b.counts = Text(b, "", "GameFontHighlightSmall", 10, -58, PAGE_W - 20)
    b.table = Table(b, 10, -78, PAGE_W - 20, 10, {
        { L.RSTATS_COL_ITEM, 0, 290, icon = true }, { L.RSTATS_COL_SLOT, 292, 120 }, { L.RSTATS_COL_SOURCE, 414, 170 },
        { L.RLOOT_COL_COUNT, 586, 50 }, { L.RSTATS_COL_LAST, 638, 78 } }, ICON_ROW_H)
    b.hint = Text(b, ns.GREY .. L.RLOOT_HINT .. "|r", "GameFontDisableSmall", 10, -H + 14, PAGE_W - 240)
    return b
end

local function Quality(q)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    return c and ns.Public(c.hex, "string") or ""
end

function UI.RaidLootRefresh(p)
    local b = p.loot
    local R = RS()
    local code, rarity = ns.settings.raidLootRaid, ns.settings.raidLootRarity
    for i, c in ipairs(LOOT_RAIDS) do if (c or nil) == code then Lit(b.raidBtns, i) end end
    for i, r in ipairs(RARITIES) do if (r or nil) == rarity then Lit(b.rarityBtns, i) end end
    local list, c = R.AllLoot(code, rarity)
    b.title:SetText(string.format(L.RLOOT_TITLE, c.total, c.unique))
    b.counts:SetText(string.format(L.RLOOT_COUNTS, Quality(4), c.epic, Quality(3), c.rare, Quality(2), c.uncommon, Quality(1), c.common))
    local rows = {}
    for _, d in ipairs(list) do
        rows[#rows + 1] = { cells = { { text = ItemText(d.i, d.q), icon = ItemIcon(d.i) }, ns.GREY .. R.ItemKind(d.i).slot .. "|r",
            FoldedSource(d) .. (code == nil and #d.raids > 0 and (ns.GREY .. "  " .. d.raids[1] .. (#d.raids > 1 and "+" or "") .. "|r") or ""),
            ns.GOLD .. tostring(d.count) .. "|r", ns.GREY .. date("%d %b", d.last) .. "|r" },
            item = d.i, extra = function() return FoldedTip(d, true) end }
    end
    local empty = (c.total == 0) and L.RLOOT_EMPTY or string.format(L.RLOOT_EMPTY_RARITY, (rarity and L["RLOOT_" .. rarity:upper()] or ""):lower())
    b.table.Set(rows, empty)
end

---------------------------------------------------------------------------------------------------
-- Stats: one boss (from Boss bests, Zacslip 12 Dec): its kills in the period (click one: that raid
-- with that kill picked) and everyone's numbers on it, sortable.

local function BuildBoss(s)
    local b = CreateFrame("Frame", nil, s)
    b:SetPoint("TOPLEFT", 0, 0)
    b:SetSize(PAGE_W, H)
    s.bp = b
    b.back = WithTip(Button(b, L.RSTATS_BACK, 92, 8, -6, function()
        s.boss, s.bossName = nil, nil
        UI.Dirty()
    end, 22), { L.RSTATS_BACK, L.RSTATS_BACK_TIP })
    b.title = Text(b, "", "GameFontNormalLarge", 108, -9, 230)
    b.sub = Text(b, "", "GameFontDisableSmall", 108, -30, 300)
    b.range = RangeSwitch(b)
    b.kills = Table(b, 10, -44, PAGE_W - 20, 5, {
        { L.RSTATS_COL_DATE, 0, 130 }, { L.RSTATS_COL_GROUP, 132, 200 }, { L.RSTATS_COL_KILLTIME, 334, 100 },
        { L.RSTATS_COL_RAID_DPS, 436, 140 }, { L.RSTATS_COL_DEATHS, 578, 138 } })
    b.players = Table(b, 10, -166, PAGE_W - 20, 10, {
        { L.RSTATS_COL_NAME, 0, 176 }, { L.RSTATS_COL_KILLS, 178, 70, cellbar = true, sort = "kills" },
        { L.RSTATS_COL_BEST_DPS, 250, 116, cellbar = true, sort = "bestDps" }, { L.RSTATS_COL_AVG_DPS, 368, 116, cellbar = true, sort = "avgDps" },
        { L.RSTATS_COL_BEST_HPS, 486, 116, cellbar = true, sort = "bestHps" }, { L.RSTATS_COL_AVG_HPS, 604, 112, cellbar = true, sort = "avgHps" } })
    b.players.onSort = function(key) ns.settings.raidBossSort = key; UI.Dirty() end
end

local function RefreshBossPage(s, period)
    local b = s.bp
    local R = RS()
    Lit(b.range, PeriodIndex(period))
    local d = R.BossPage(s.boss, period)
    b.title:SetText(ns.GOLD .. (d.name or s.bossName or "?") .. "|r")
    b.sub:SetText((d.raid and (d.raid .. "  ") or "") .. (#d.kills == 1 and L.RSTATS_BOSS_SUB_1 or string.format(L.RSTATS_BOSS_SUB, #d.kills)))
    local rows = {}
    for _, k in ipairs(d.kills) do
        local key, idx = k.n.k, k.i
        rows[#rows + 1] = { cells = { UI.DayText(k.at), k.lead and R.GroupName(k.lead) or "-", k.secs and R.Dur(k.secs) or "-",
            R.Big(k.dps), k.deaths and tostring(k.deaths) or "-" },
            tip = function() return { (d.name or "?") .. ", " .. UI.DayText(k.at), L.RSTATS_BOSS_KILL_TIP } end,
            click = function() s.OpenNight(key, idx, true) end }
    end
    b.kills.Set(rows, L.RSTATS_BOSS_KILLS_EMPTY)
    local key = BossSort()
    b.players.SetSort(key)
    local list = R.SortPlayers(d.players, key)
    local most = 0
    for _, p in ipairs(list) do most = math.max(most, p[key] or 0) end
    local prow = {}
    for _, p in ipairs(list) do
        local cr, cg, cb = ClassRGB(p.class)
        local function Cell(k, v)
            return { text = R.Big(v), bar = (k == key and most > 0) and (v or 0) / most or nil, rgb = { cr, cg, cb } }
        end
        local kills = Cell("kills", p.kills)
        kills.text = tostring(p.kills or 0)
        prow[#prow + 1] = { cells = { NameText(p.name, p.class), kills, Cell("bestDps", p.bestDps), Cell("avgDps", p.avgDps),
            Cell("bestHps", p.bestHps), Cell("avgHps", p.avgHps) },
            mine = p.name == ns.me or nil,
            tip = function() return { NameText(p.name, p.class), string.format(L.RSTATS_BOSS_PLAYER_TIP, p.kills) } end }
    end
    b.players.Set(prow, L.RSTATS_BOSS_PLAYERS_EMPTY)
end

function UI.RaidStatsBuild(p)
    local s = Box(p, 0, -BAR_H, PAGE_W, H)
    p.stats = s
    BuildOverview(s)
    BuildReport(s)
    BuildBoss(s)
    -- pull: a fight to pick on opening (its place in the record); fromBoss: < Back goes to the boss page.
    function s.OpenNight(key, pull, fromBoss)
        s.night, s.pull, s.fromBoss = key, pull, fromBoss or nil
        UI.Dirty()
    end
    function s.OpenBoss(key, name)
        s.boss, s.bossName = key, name
        UI.Dirty()
    end
    p.you = UI.RaidYouBuild(p)
end

function UI.RaidStatsRefresh(p)
    local s = p.stats
    local n = s.night and RS().RN().Nights()[s.night]
    if not n then s.night, s.pull, s.fromBoss = nil, nil, nil end
    local boss = not n and s.boss
    s.ov:SetShown(n == nil and not boss)
    s.rp:SetShown(n ~= nil)
    s.bp:SetShown(boss and true or false)
    if n then RefreshReport(s, n) elseif boss then RefreshBossPage(s, Period()) else RefreshOverview(s, Period()) end
end

---------------------------------------------------------------------------------------------------
-- You

-- You v2 (Zacslip 5 Dec): a raid drop-down (All raids, or one raid: everything on the page follows
-- it), tabs Overview | Bosses | Loot, a boss's history (graph + kills) when one is clicked, and Back
-- up / Restore (a code to keep: the numbers live only in the WTF folder).
local NIGHT_COLS = {
    { L.RSTATS_COL_DATE, 0, 110 }, { L.RSTATS_COL_RAID, 112, 150 }, { L.RSTATS_COL_KILLS, 264, 50 },
    { L.RSTATS_COL_WIPES, 316, 50 }, { L.RSTATS_COL_DEATHS, 368, 56 }, { L.RYOU_COL_DAMAGE, 426, 90 },
    { L.RYOU_COL_HEALING, 518, 90 }, { L.RYOU_COL_ITEMS, 610, 106 } }
-- The graph's lines: key, label, colour, value from a kill, text.
local LINES = {
    { "dps", L.RYOU_LINE_DPS, { 1, 0.55, 0.25 }, function(k) return k.dps end, function(v) return RS().Big(v) end },
    { "hps", L.RYOU_LINE_HPS, { 0.35, 0.85, 0.45 }, function(k) return k.hps end, function(v) return RS().Big(v) end },
    { "time", L.RYOU_LINE_TIME, { 0.4, 0.65, 1 }, function(k) return k.secs end, function(v) return RS().Dur(v) end },
    { "taken", L.RYOU_LINE_TAKEN, { 0.8, 0.5, 1 }, function(k) return k.taken end, function(v) return RS().Big(v) end },
    { "deaths", L.RYOU_LINE_DEATHS, { 1, 0.3, 0.3 }, function(k) return k.dead end, function(v) return tostring(v) end, true },
}
local function Hex(c) return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end
local function LineOn(key)
    local t = ns.settings.raidYouLines
    return not (type(t) == "table" and t[key] == false)
end

local function BuildBackup(y, PY)
    local b = Box(y, 10, PY, PAGE_W - 20, 240)
    b:SetFrameLevel((y:GetFrameLevel() or 1) + 10)
    b:SetBackdropColor(0, 0, 0, 0.97)
    b:EnableMouse(true)
    b:Hide()
    Text(b, ns.GOLD .. L.RYOU_BACKUP_HEAD .. "|r", "GameFontNormal", 12, -10, 500)
    local how = Text(b, L.RYOU_BACKUP_TIP .. "\n\n" .. L.RYOU_BACKUP_HOW, "GameFontHighlightSmall", 12, -30, PAGE_W - 48)
    how:SetWordWrap(true)
    how:SetHeight(84)
    how:SetJustifyV("TOP")
    b.copy = UI.CopyBox(b, 104, -124, PAGE_W - 150)
    if b.copy.SetMaxLetters then b.copy:SetMaxLetters(0) end
    WithTip(Button(b, L.RYOU_BACKUP_MAKE, 90, 10, -122, function()
        local code = ns.RaidNight.MeBackup()
        b.copy.SetValue(code)
        b.copy:SetFocus()
        b.copy:HighlightText()
        b.status:SetText(GOOD .. string.format(L.RYOU_BACKUP_MADE, #code) .. "|r")
    end), { L.RYOU_BACKUP_MAKE, L.RYOU_BACKUP_MAKE_TIP })
    Text(b, L.RYOU_RESTORE_LABEL, "GameFontHighlightSmall", 12, -160, 140)
    local paste = CreateFrame("EditBox", nil, b, "InputBoxTemplate")
    paste:SetSize(PAGE_W - 270, 20)
    paste:SetPoint("TOPLEFT", 150, -156)
    paste:SetAutoFocus(false)
    if paste.SetMaxLetters then paste:SetMaxLetters(0) end
    paste:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    paste:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    b.paste = paste
    WithTip(Button(b, L.RYOU_RESTORE, 90, PAGE_W - 116, -154, function()
        local ok, a1, a2 = ns.RaidNight.MeRestore(paste:GetText() or "")
        if ok then
            b.status:SetText(GOOD .. string.format(L.RYOU_RESTORE_DONE, a1, a2) .. "|r")
            paste:SetText("")
        elseif a1 == "other" then
            b.status:SetText(BAD .. string.format(L.RYOU_RESTORE_OTHER, tostring(a2 or "?")) .. "|r")
        else
            b.status:SetText(BAD .. L.RYOU_RESTORE_BAD .. "|r")
        end
        UI.Dirty()
    end), { L.RYOU_RESTORE, L.RYOU_RESTORE_TIP })
    b.status = Text(b, "", "GameFontHighlightSmall", 12, -190, PAGE_W - 140)
    Button(b, L.RYOU_CLOSE, 80, PAGE_W - 106, -206, function() y.showBackup = nil; UI.Dirty() end)
    return b
end

function UI.RaidYouBuild(p)
    local y = Box(p, 0, -BAR_H, PAGE_W, H)
    y.title = Text(y, "", "GameFontNormal", 10, -8, 200)
    y.note = Text(y, ns.GREY .. L.RYOU_NOTE .. "|r", "GameFontDisableSmall", 10, -24, 440)
    y.range = RangeSwitch(y)
    y.tiles = Tiles(y, -40, 5)
    y.TABS = { "overview", "bosses", "loot", "others" }
    local _, tb = UI.Choice(y, { L.RYOU_TAB_OVERVIEW, L.RYOU_TAB_BOSSES, L.RYOU_TAB_LOOT, L.RYOU_TAB_OTHERS }, 10, -98, { 76, 70, 56, 86 }, function(i)
        ns.settings.raidYouTab = y.TABS[i]
        y.boss = nil
        UI.Dirty()
    end)
    y.tabBtns = tb
    -- The raid drop-down.
    y.raidLabel = Text(y, L.RYOU_RAID, "GameFontNormalSmall", 318, -104, 40)
    y.raidMenu = UI.PickMenu(y, 190, 10)
    y.raidBtn = WithTip(Button(y, "", 190, 356, -98, function(self)
        local list = RS().MeRaids()
        local labels = { L.RYOU_ALL_RAIDS }
        for i, r in ipairs(list) do labels[i + 1] = r.name end
        y.raidMenu.Open(self, labels, function(i)
            local r = i > 1 and list[i - 1] or nil
            ns.settings.raidYouRaid = r and r.key or nil
            y.boss = nil
            UI.Dirty()
        end)
    end), { L.RYOU_RAID_PICK, L.RYOU_RAID_PICK_TIP })
    y.backupBtn = WithTip(Button(y, L.RYOU_BACKUP, 80, PAGE_W - 90, -98, function()
        y.showBackup = not y.showBackup or nil
        UI.Dirty()
    end), { L.RYOU_BACKUP, L.RYOU_BACKUP_TIP })
    local PY = -126
    -- Overview: All raids = a row per raid, then my raid dates; one raid = its raid dates.
    y.raidRows = Table(y, 10, PY, PAGE_W - 20, 4, {
        { L.RSTATS_COL_RAID, 0, 220 }, { L.RYOU_COL_RAIDS, 222, 60 }, { L.RSTATS_COL_KILLS, 284, 50 },
        { L.RYOU_COL_DPS, 336, 66 }, { L.RYOU_COL_BEST, 404, 66 }, { L.RYOU_COL_HPS, 472, 66 },
        { L.RSTATS_COL_DEATHS, 540, 56 }, { L.RYOU_COL_ITEMS, 598, 118 } })
    y.nightsAll = Table(y, 10, PY - 106, PAGE_W - 20, 6, NIGHT_COLS)
    y.nights = Table(y, 10, PY, PAGE_W - 20, 12, NIGHT_COLS)
    -- Bosses: All raids = a gold row per raid with my totals (click folds it), its bosses under it;
    -- one raid = its bosses. Click a boss: its history.
    y.bosses = Table(y, 10, PY, PAGE_W - 20, 12, {
        { L.RSTATS_COL_BOSS, 0, 242 }, { L.RSTATS_COL_KILLS, 244, 46 },
        { L.RYOU_COL_DPS, 292, 66 }, { L.RYOU_COL_BEST, 360, 66 }, { L.RYOU_COL_HPS, 428, 66 },
        { L.RSTATS_COL_DEATHS, 496, 52 }, { L.RYOU_COL_LAST, 550, 92 }, { "", 644, 72, "RIGHT" } })
    -- It isn't obvious a boss can be clicked (Zacslip 6 Dec): a gold "Graph >" on each boss row and a hint line.
    -- Gold, so it reads as an instruction (Zacslip 6 Dec: still not clear enough).
    y.bossHint = Text(y.bosses.frame, ns.GOLD .. L.RYOU_BOSS_HINT .. "|r", "GameFontNormalSmall", 4, -16 - 12 * ROW_H - 1, 400)
    y.loot = Table(y, 10, PY, PAGE_W - 20, 8, {
        { L.RSTATS_COL_ITEM, 0, 300, icon = true }, { L.RSTATS_COL_SLOT, 302, 130 }, { L.RSTATS_COL_SOURCE, 434, 150 },
        { L.RSTATS_COL_RAID, 586, 130 } }, ICON_ROW_H)
    -- Other raids (Zacslip 10 Dec): raids that aren't the guild's (pugs, other guilds, farming), kept
    -- on this PC only; click one for the same view as a guild raid.
    y.others = Table(y, 10, PY, PAGE_W - 20, 12, {
        { L.RSTATS_COL_DATE, 0, 110 }, { L.RSTATS_COL_RAID, 112, 170 }, { L.RYOU_COL_PULLS, 284, 56 },
        { L.RSTATS_COL_KILLS, 342, 50 }, { L.RYOU_COL_ITEMS, 394, 60 }, { L.RYOU_COL_GOLD, 456, 110 }, { "", 568, 148, "RIGHT" } })
    -- One boss: < Back, its name, the line ticks, the graph, its kills.
    local d = CreateFrame("Frame", nil, y)
    d:SetAllPoints()
    d:Hide()
    y.detail = d
    WithTip(Button(d, L.RYOU_BACK, 60, 10, PY, function() y.boss = nil; UI.Dirty() end), { L.RYOU_BACK, L.RYOU_BACK_TIP })
    d.name = Text(d, "", "GameFontNormal", 78, PY - 4, 240)
    d.checks = {}
    local xs = { 322, 386, 450, 540, 652 }   -- room for each label (Dmg taken overlapped Deaths)
    for i, ln in ipairs(LINES) do
        local c = UI.Check(d, Hex(ln[3]) .. ln[2] .. "|r", xs[i], PY + 2, LineOn(ln[1]), function(on)
            ns.settings.raidYouLines = type(ns.settings.raidYouLines) == "table" and ns.settings.raidYouLines or {}
            if on then ns.settings.raidYouLines[ln[1]] = nil else ns.settings.raidYouLines[ln[1]] = false end
            UI.Dirty()
        end)
        WithTip(c, { ln[2], L.RYOU_LINE_TIP })
        d.checks[i] = c
    end
    -- The boss's own tiles (Zacslip 6 Dec): kills and tries, averages with my share, bests, deaths.
    d.tiles = Tiles(d, -40, 7)
    d.graph = UI.LineGraph(d, 10, PY - 26, PAGE_W - 20, 104)
    d.extra = Text(d, "", "GameFontHighlightSmall", 12, PY - 134, PAGE_W - 30)
    local kc, x = {}, 0
    for _, c in ipairs({ { L.RSTATS_COL_DATE, 92 }, { L.RYOU_COL_TRY, 36 }, { L.RYOU_COL_TIME, 48 }, { L.RYOU_LINE_DPS, 52 },
        { L.RYOU_COL_SHARE, 46 }, { L.RYOU_LINE_HPS, 52 }, { L.RYOU_COL_HSHARE, 46 }, { L.RYOU_COL_ABSORBS, 54 },
        { L.RYOU_COL_TAKEN, 60 }, { L.RYOU_COL_AVOID, 54 }, { L.RYOU_COL_INT, 30 }, { L.RYOU_COL_DISP, 34 }, { L.RYOU_COL_DIED, 84 } }) do
        kc[#kc + 1] = { c[1], x, c[2] }
        x = x + c[2] + 2
    end
    d.kills = Table(d, 10, PY - 150, PAGE_W - 20, 3, kc)
    y.backup = BuildBackup(y, PY)
    return y
end

-- The You page's boss history: the graph and the kills, the tiles for that boss.
local function RefreshBoss(y, period, raid)
    local R = RS()
    local d = y.detail
    local key = y.boss
    local since = R.Range(period)
    local pts = R.MeBossHistory(key, since)
    local raidKey = key:match("^(.*):[^:]*$")
    local b
    for _, x in ipairs(R.MeBosses(period, raidKey)) do if x.key == key then b = x end end
    local raidName
    for _, r in ipairs(R.MeRaids()) do if r.key == raidKey then raidName = r.name end end
    d.name:SetText(ns.GOLD .. (y.bossName or (b and b.name) or "?") .. "|r  " .. ns.GREY .. (raidName or "") .. "|r")
    local S = R.MeBossSum(pts)
    local last = S.last
    local function Grey(t) return ns.GREY .. t .. "|r" end
    -- Last kill against my best: "Last -8%" (red under, green at the best).
    local function VsBest(v, best, lowerBetter)
        if not v or not best or best <= 0 or #pts < 2 then return "" end
        local pc = math.floor(((lowerBetter and (best / v) or (v / best)) - 1) * 100 + 0.5)
        return (pc >= 0 and GOOD or BAD) .. string.format(L.RYOU_LAST_VS, pc >= 0 and L.RYOU_AT_BEST or (pc .. "%")) .. "|r"
    end
    local kills, wipes = b and b.kills or 0, b and b.wipes or 0
    local T = d.tiles
    -- Under it only the wipes (the tile is narrow); tries a kill and first tries in its tooltip.
    -- Each tile: the big number, a small one beside it (Zacslip 6 Dec: "those cards look a little
    -- empty"), and a line under it.
    local function Day(at) return at and Grey(date("%d %b", at)) or nil end
    local function LastOf(v, fmt) return v and Grey(string.format(L.RYOU_SIDE_LAST, fmt(v))) or nil end
    local tries = kills > 0 and string.format("%.1f", (kills + wipes) / kills) or nil
    T[1].Set(L.RSTATS_T_KILLS, tostring(kills), Grey(string.format(L.RYOU_WIPES, wipes)), { L.RSTATS_T_KILLS, L.RYOU_T_TRIES_TIP,
        tries and string.format(L.RYOU_TRIES_A_KILL, tries) or nil,
        S.tried > 0 and string.format(L.RYOU_FIRST_TRY, S.firstTry, S.tried) or nil },
        tries and Grey(string.format(L.RYOU_SIDE_TRIES, tries)) or nil)
    T[2].Set(L.RYOU_COL_DPS, R.Big(b and b.dps), S.share and Grey(string.format(L.RYOU_OF_GROUP, R.Pct(S.share))) or "",
        { L.RYOU_COL_DPS, L.RYOU_T_DPS_TIP, L.RYOU_T_SHARE_TIP, L.RYOU_T_SIDE_LAST_TIP }, LastOf(last and last.dps, R.Big))
    T[3].Set(L.RYOU_COL_HPS, R.Big(b and b.hps), S.hshare and Grey(string.format(L.RYOU_OF_GROUP, R.Pct(S.hshare))) or "",
        { L.RYOU_COL_HPS, L.RYOU_T_HPS_TIP, L.RYOU_T_SHARE_TIP, L.RYOU_T_SIDE_LAST_TIP }, LastOf(last and last.hps, R.Big))
    T[4].Set(L.RYOU_COL_BEST, R.Big(S.bestDps), VsBest(last and last.dps, S.bestDps), { L.RYOU_COL_BEST, L.RYOU_T_BEST_TIP, L.RYOU_T_LAST_TIP, L.RYOU_T_SIDE_DAY_TIP },
        Day(S.bestDpsAt))
    T[5].Set(L.RYOU_COL_BEST_HPS, R.Big(S.bestHps), VsBest(last and last.hps, S.bestHps), { L.RYOU_COL_BEST_HPS, L.RYOU_T_BEST_HPS_TIP, L.RYOU_T_LAST_TIP, L.RYOU_T_SIDE_DAY_TIP },
        Day(S.bestHpsAt))
    T[6].Set(L.RYOU_COL_FASTEST, R.Dur(S.fastest), VsBest(last and last.secs, S.fastest, true),
        { L.RYOU_COL_FASTEST, L.RYOU_T_FASTEST_TIP, L.RYOU_T_LAST_TIP, L.RYOU_T_SIDE_DAY_TIP },
        Day(S.fastestAt))
    T[7].Set(L.RSTATS_T_DEATHS, tostring(b and b.deaths or 0), S.alive and Grey(string.format(L.RYOU_ALIVE, R.Pct(S.alive))) or "",
        { L.RSTATS_T_DEATHS, L.RYOU_T_DEATHS_TIP, L.RYOU_T_ALIVE_TIP })
    -- The extra lists, only once the game has given them (averages a kill).
    local bits = {}
    if S.ab then bits[#bits + 1] = string.format(L.RYOU_AVG_ABSORBS, R.Big(S.ab)) end
    if S.ic then bits[#bits + 1] = string.format(L.RYOU_AVG_INT, string.format("%.1f", S.ic)) end
    if S.dp then bits[#bits + 1] = string.format(L.RYOU_AVG_DISP, string.format("%.1f", S.dp)) end
    if S.av then bits[#bits + 1] = string.format(L.RYOU_AVG_AVOID, R.Big(S.av)) end
    d.extra:SetText(#bits > 0 and (ns.GOLD .. L.RYOU_AVG_KILL .. "|r  " .. table.concat(bits, ",  ")) or "")
    local shown, all = {}, {}
    for i, ln in ipairs(LINES) do
        d.checks[i]:SetChecked(LineOn(ln[1]))
        local se = { rgb = ln[3], label = ln[2], get = ln[4], fmt = ln[5], dotsOnly = ln[6] }
        all[#all + 1] = se
        if LineOn(ln[1]) then shown[#shown + 1] = se end
    end
    d.graph.Set(pts, shown, all, L.RYOU_GRAPH_EMPTY)
    local rows = {}
    local function N(v) return v and tostring(math.floor(v + 0.5)) or "-" end
    for i = #pts, 1, -1 do
        local k = pts[i]
        local died = "-"
        if k.dead > 0 then died = BAD .. (k.dt and string.format(L.RYOU_DIED_AT, R.Dur(k.dt), R.Dur(k.secs)) or L.RYOU_DIED) .. "|r" end
        local try = k.try and (k.try == 1 and (GOOD .. "1|r") or tostring(k.try)) or "-"
        rows[#rows + 1] = { cells = { date("%d %b %Y", k.at), try, R.Dur(k.secs), R.Big(k.dps), R.Pct(k.share), R.Big(k.hps), R.Pct(k.hshare),
            k.ab and R.Big(k.ab) or "-", R.Big(k.taken), k.av and R.Big(k.av) or "-", N(k.ic), N(k.dp), died },
            tip = function()
                local t = { date("%a %d %b %Y", k.at) }
                if k.try then t[#t + 1] = string.format(L.RYOU_TIP_TRY, k.try) end
                if k.alive then t[#t + 1] = string.format(L.RYOU_TIP_ALIVE, R.Pct(k.alive)) end
                t[#t + 1] = L.RYOU_KILL_TIP
                return t
            end }
    end
    d.kills.Set(rows, L.RYOU_GRAPH_EMPTY)
end

function UI.RaidYouRefresh(p)
    local y = p.you
    local R = RS()
    local period = Period()
    Lit(y.range, PeriodIndex(period))
    y.title:SetText(ns.GOLD .. string.format(L.RYOU_TITLE, ns.me or "?") .. "|r")
    -- The picked raid (gone from the list: back to All raids).
    local raid, raidName = ns.settings.raidYouRaid, nil
    if raid then
        for _, r in ipairs(R.MeRaids()) do if r.key == raid then raidName = r.name end end
        if not raidName then raid = nil; ns.settings.raidYouRaid = nil end
    end
    y.raidBtn:SetText((raidName or L.RYOU_ALL_RAIDS) .. "  v")
    local tab = ns.settings.raidYouTab or "bosses"
    if tab == "nights" then tab = "overview" end          -- the old Raids tab
    local ti = 1
    for i, t in ipairs(y.TABS) do if t == tab then ti = i end end
    tab = y.TABS[ti]
    Lit(y.tabBtns, ti)
    local detail = tab == "bosses" and y.boss ~= nil and not y.showBackup
    y.backup:SetShown(y.showBackup == true)
    y.detail:SetShown(detail)
    for _, t in ipairs(y.tiles) do t:SetShown(not detail) end
    local list = not y.showBackup and not detail
    y.raidRows.frame:SetShown(list and tab == "overview" and raid == nil)
    y.nightsAll.frame:SetShown(list and tab == "overview" and raid == nil)
    y.nights.frame:SetShown(list and tab == "overview" and raid ~= nil)
    y.bosses.frame:SetShown(list and tab == "bosses")
    y.loot.frame:SetShown(list and tab == "loot")
    y.others.frame:SetShown(list and tab == "others")
    y.raidLabel:SetShown(tab ~= "others")
    y.raidBtn:SetShown(tab ~= "others")
    if detail then
        RefreshBoss(y, period, raid)
        return
    end
    local s = R.MeSummary(period, raid)
    -- Each tile: the big number, a small one beside it and a line under it (Zacslip 6 Dec: bare cards).
    local x = R.MeExtras(period, raid)
    local function Grey(t) return ns.GREY .. t .. "|r" end
    local guildOk = x.guild and x.guild > 0
    y.tiles[1].Set(L.RSTATS_T_NIGHTS, tostring(s.nights),
        guildOk and Grey(string.format(L.RYOU_ATTENDED, R.Pct(math.min(1, s.nights / x.guild)))) or "",
        { L.RSTATS_T_NIGHTS, L.RYOU_T_NIGHTS_TIP, guildOk and L.RYOU_T_GUILD_RAIDS_TIP or nil },
        guildOk and Grey(string.format(L.RYOU_SIDE_OF, x.guild)) or nil)
    y.tiles[2].Set(L.RSTATS_T_KILLS, tostring(s.kills),
        x.kills > 0 and Grey(string.format(L.RYOU_SIDE_TRIES_KILL, string.format("%.1f", (x.kills + x.wipes) / x.kills))) or "",
        { L.RSTATS_T_KILLS, L.RYOU_T_KILLS_TIP, L.RYOU_T_TRIES_TIP }, Grey(string.format(L.RYOU_WIPES, x.wipes)))
    y.tiles[3].Set(L.RYOU_T_WEEKS, s.weeksOf and string.format(L.RYOU_OF, s.weeks, s.weeksOf) or tostring(s.weeks),
        s.streak > 0 and (GOOD .. string.format(L.RYOU_STREAK, s.streak) .. "|r") or "", { L.RYOU_T_WEEKS, L.RYOU_T_WEEKS_TIP })
    y.tiles[4].Set(L.RSTATS_T_DEATHS, tostring(s.deaths), x.alive and Grey(string.format(L.RYOU_ALIVE, R.Pct(x.alive))) or "",
        { L.RSTATS_T_DEATHS, L.RYOU_T_DEATHS_TIP, L.RYOU_T_ALIVE_TIP, L.RYOU_T_A_KILL_TIP },
        s.kills > 0 and Grey(string.format(L.RYOU_SIDE_A_KILL, string.format("%.1f", s.deaths / s.kills))) or nil)
    y.tiles[5].Set(L.RYOU_T_ITEMS, tostring(s.items), s.last and (ns.GREY .. string.format(L.RYOU_LAST, UI.DayText(s.last)) .. "|r") or "",
        { L.RYOU_T_ITEMS, L.RYOU_T_ITEMS_TIP }, x.epics > 0 and Grey(string.format(L.RYOU_SIDE_EPIC, x.epics)) or nil)
    if y.showBackup then return end
    if tab == "overview" then
        local nrows = {}
        for _, row in ipairs(R.MeNights(period, raid)) do
            nrows[#nrows + 1] = { cells = { UI.DayText(row.at), ns.GOLD .. row.raid .. "|r", tostring(row.kills),
                row.wipes > 0 and (BAD .. row.wipes .. "|r") or "0", tostring(row.deaths),
                row.secs > 0 and R.Big(row.dd) or "-", row.secs > 0 and R.Big(row.hd) or "-", tostring(row.items) } }
        end
        if raid then
            y.nights.Set(nrows, L.RYOU_EMPTY)
        else
            local rr = {}
            for _, r in ipairs(R.MeRaidRows(period)) do
                rr[#rr + 1] = { mine = true, cells = { ns.GOLD .. r.name .. "|r", tostring(r.nights), tostring(r.kills), R.Big(r.dps),
                    R.Big(r.best), R.Big(r.hps), tostring(r.deaths), tostring(r.items) },
                    click = function() ns.settings.raidYouRaid = r.key; UI.Dirty() end,
                    tip = function() return { r.name, string.format(L.RYOU_ROW_TIP, r.name) } end }
            end
            y.raidRows.Set(rr, L.RYOU_EMPTY)
            y.nightsAll.Set(nrows, "")
        end
    elseif tab == "bosses" then
        local rows = {}
        local function BossRow(b, indent)
            local last = ""
            if b.vsAvg then
                local pc = math.floor((b.vsAvg - 1) * 100 + 0.5)
                last = (pc >= 0 and GOOD or BAD) .. string.format(L.RYOU_VS_AVG, (pc >= 0 and "+" or "") .. pc) .. "|r"
            end
            return { cells = { indent .. b.name, tostring(b.kills), R.Big(b.dps), R.Big(b.best), R.Big(b.hps), tostring(b.deaths), last,
                ns.GOLD .. L.RYOU_GRAPH_LINK .. "|r" },
                click = function() y.boss, y.bossName = b.key, b.name; UI.Dirty() end,
                tip = function() return { b.name, string.format(L.RYOU_BOSS_TIP, b.kills, b.wipes, R.Big(b.n > 0 and b.td / b.n or nil)), L.RYOU_BOSS_CLICK } end }
        end
        if raid then
            for _, b in ipairs(R.MeBosses(period, raid)) do rows[#rows + 1] = BossRow(b, "") end
        else
            ns.settings.raidYouFold = ns.settings.raidYouFold or {}
            local fold = ns.settings.raidYouFold
            for _, g in ipairs(R.MeBossGroups(period)) do
                local shut = fold[g.raid] == true
                rows[#rows + 1] = { mine = true, cells = { (shut and PLUS or MINUS) .. " " .. ns.GOLD .. g.raid .. "|r", tostring(g.kills),
                    R.Big(g.dps), R.Big(g.best), R.Big(g.hps), tostring(g.deaths), ns.GREY .. string.format(L.RYOU_RAID_BOSSES, #g.bosses) .. "|r" },
                    click = function() fold[g.raid] = (not shut) or nil; UI.Dirty() end,
                    tip = function() return { g.raid, string.format(L.RYOU_RAID_TIP, #g.bosses, g.kills, g.wipes) } end }
                if not shut then
                    for _, b in ipairs(g.bosses) do rows[#rows + 1] = BossRow(b, "      ") end
                end
            end
        end
        y.bosses.Set(rows, L.RYOU_EMPTY)
        y.bossHint:SetShown(#rows > 0)
    elseif tab == "others" then
        local rows = {}
        for _, o in ipairs(R.OtherRaids(period)) do
            rows[#rows + 1] = { cells = { UI.DayText(o.at), ns.GOLD .. o.raid .. "|r", tostring(o.pulls), tostring(o.kills),
                tostring(o.items), o.gold > 0 and R.Gold(o.gold) or "-", ns.GOLD .. L.RSTATS_DETAILS_LINK .. "|r" },
                click = function()
                    p.stats.night, p.stats.fromYou, p.stats.pull, p.stats.fromBoss = o.n.k, true, nil, nil
                    ns.settings.raidView = "stats"
                    UI.Dirty()
                end,
                tip = function() return { o.raid, L.RYOU_OTHERS_TIP } end }
        end
        y.others.Set(rows, L.RYOU_OTHERS_EMPTY)
    else
        local rows = {}
        y.loot.Heads({ L.RSTATS_COL_ITEM, L.RSTATS_COL_SLOT, L.RSTATS_COL_SOURCE, raid and L.RSTATS_COL_DATE or L.RSTATS_COL_RAID })
        -- One row per item, with how many (Zacslip, 11 Dec); the newest raid it came from.
        local mine = R.MeLoot(period, raid)
        local newest = {}
        for _, l in ipairs(mine) do
            local had = newest[l.i]
            if not had or l.at > had.at then newest[l.i] = l end
        end
        for _, d in ipairs(R.Collapse(mine)) do
            local l = newest[d.i]
            rows[#rows + 1] = { cells = { { text = FoldedText(d), icon = ItemIcon(d.i) }, ns.GREY .. R.ItemKind(d.i).slot .. "|r",
                FoldedSource(d),
                ns.GREY .. (raid and date("%d %b", l.at) or (l.raid .. ", " .. date("%d %b", l.at))) .. "|r" }, item = d.i,
                extra = function() return FoldedTip(d, false) end }
        end
        y.loot.Set(rows, L.RYOU_LOOT_EMPTY)
    end
end

ns.Listen("ITEM_LOADED", function() if UI.Showing("raids") then UI.Dirty() end end)
