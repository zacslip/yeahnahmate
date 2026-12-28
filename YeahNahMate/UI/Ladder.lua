-- Ladder tab: how my levels compare with the fastest guildies, and boards for a bit of friendly competition.
-- Left: a card for each board with who's leading. Top right: today, this week or all time. My levels: my level
-- now on top, going down, with the top 3 on each. A click on a level shows everyone who has done it, a click
-- on a name that guildie's levels. The numbers come from Ladder.lua.
local ADDON, ns = ...
local L = ns.L
local UI = ns.UI
local Text, Button = UI.Text, UI.Button
local RX, RW = UI.RX, UI.RW

local LV_ROWS, ROWS = 9, 10     -- my levels (two lines each), a board
local LV_H, ROW_H = 32, 26
local CARD_H = 38               -- the boards fit the window's height
local TOP = -76                 -- the first row
local PER = { L.LAD_TODAY, L.LAD_WEEK, L.LAD_ALL }
local WHEN = { L.LAD_IN_TODAY, L.LAD_IN_WEEK, L.LAD_IN_ALL }
local GOLD_BAR, GREY_BAR = { 0.85, 0.65, 0.08 }, { 0.43, 0.43, 0.43 }

-- key, title, note; always = one score for all time
local BOARDS = {
    { "lvl", L.LAD_LEVELS },
    { "to", L.LAD_TO60, L.LAD_TO60_NOTE, always = true },
    { "foe", L.LAD_KILLS, L.LAD_KILLS_NOTE },
    { "dmg", L.LAD_DAMAGE, L.LAD_METER_NOTE },
    { "mend", L.LAD_HEALING, L.LAD_METER_NOTE },
    { "hurt", L.LAD_TAKEN, L.LAD_TAKEN_NOTE },
    { "dead", L.LAD_DEATHS, L.LAD_DEATHS_NOTE },
    { "life", L.LAD_LIFE, L.LAD_LIFE_NOTE, always = true, time = true },
    { "fly", L.LAD_FLY, L.LAD_FLY_NOTE, time = true },
}

local bd, per, level, who, off = 1, 2, nil, nil, 0

function UI.PlayTime(s)
    s = math.floor(s or 0)
    if s < 60 then return string.format(L.LAD_S, s) end
    local m = math.floor(s / 60 + 0.5)
    if m < 60 then return string.format(L.LAD_M, m) end
    if m < 1440 then return string.format(L.LAD_HM, math.floor(m / 60), m % 60) end
    local h = math.floor(m / 60 + 0.5)
    return string.format(L.LAD_DH, math.floor(h / 24), h % 24)
end
local Time = UI.PlayTime
local function Count(n)
    if n >= 1e6 then return string.format(L.LAD_MILLION, n / 1e6) end
    local s = tostring(math.floor(n))
    local out
    repeat out = s; s = s:gsub("^(%d+)(%d%d%d)", "%1,%2") until s == out
    return out
end
local function Away(k) return k >= 30 and string.format(L.LAD_AFK, Time(k)) or "" end
local function Name(p) return "|c" .. ns.ClassHex(p.c) .. p.name .. "|r" end
local function Levels(n) return string.format(n == 1 and L.LAD_ONE_LEVEL or L.LAD_N_LEVELS, n) end

-- A name you can click: that guildie's levels. Your own opens yours.
local function NameButton(parent, x, y, w, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetPoint("TOPLEFT", x, y)
    b:SetSize(w, 15)
    b.text = Text(b, "", "GameFontHighlightSmall", 0, -1, w)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 0.82, 0, 0.12)
    b:SetScript("OnClick", function(self) if self.go then onClick(self.go) end end)
    return b
end
local function ShowPlayer(name)
    bd, level, who, off = 1, nil, name ~= ns.me and name or nil, 0
    UI.Dirty()
end
local function ShowLevel(l)
    level, off = l, 0
    UI.Dirty()
end

-- The played time (gold) with the time away behind it (grey).
local function Bar(parent, x, y, w)
    local b = { w = w }
    local back = parent:CreateTexture(nil, "BACKGROUND", nil, 1)
    back:SetPoint("TOPLEFT", x, y); back:SetSize(w, 9); back:SetColorTexture(0, 0, 0, 0.5)
    b.gold = parent:CreateTexture(nil, "ARTWORK")
    b.gold:SetPoint("TOPLEFT", x, y); b.gold:SetColorTexture(unpack(GOLD_BAR))
    b.grey = parent:CreateTexture(nil, "ARTWORK")
    b.grey:SetPoint("TOPLEFT", b.gold, "TOPRIGHT", 0, 0); b.grey:SetColorTexture(unpack(GREY_BAR))
    function b.Show(on) back:SetShown(on); b.gold:SetShown(on); b.grey:SetShown(on) end
    function b.Set(gold, grey, most)
        b.Show(true)
        b.gold:SetSize(math.max(1, w * gold / most), 9)
        b.grey:SetSize(math.max(0.1, w * grey / most), 9)
        b.grey:SetShown(grey > 0)
    end
    return b
end

local function Build(p)
    p.cards = {}
    for i, b in ipairs(BOARDS) do
        local c = CreateFrame("Button", nil, p)
        c:SetSize(UI.SIDE_W, CARD_H)
        c.box = UI.Box(c, 0, 0, UI.SIDE_W, CARD_H)
        c.box:EnableMouse(false)
        c.title = Text(c.box, ns.GOLD .. b[2] .. "|r", "GameFontNormal", 10, -6, 150)
        c.lead = Text(c.box, "", "GameFontDisableSmall", 10, -21, 152)
        c.hl = c:CreateTexture(nil, "HIGHLIGHT")
        c.hl:SetAllPoints()
        c.hl:SetColorTexture(1, 0.82, 0, 0.08)
        c.green = c:CreateTexture(nil, "BORDER")
        c.green:SetPoint("TOPLEFT", 3, -3)
        c.green:SetPoint("BOTTOMRIGHT", -3, 3)
        c.green:SetColorTexture(0.2, 0.85, 0.3, 0.16)
        c.bar = c:CreateTexture(nil, "OVERLAY")
        c.bar:SetPoint("TOPLEFT", 0, 0)
        c.bar:SetSize(3, CARD_H)
        c.bar:SetColorTexture(1, 0.82, 0, 1)
        c:SetScript("OnClick", function() bd, level, who, off = i, nil, nil, 0; UI.Dirty() end)
        p.cards[i] = c
    end

    p.title = UI.ViewTitle(p, 270)
    p.pickPer, p.perButtons = UI.Choice(p, PER, RX + RW - 276, -2, { 80, 96, 92 }, function(i)
        if p.setting then return end
        per, off = i, 0
        UI.Dirty()
    end)

    -- The strip under the title: where you are, how to get back, what counts.
    p.back = Button(p, L.LAD_BACK, 70, RX, -30, function() ShowLevel(nil) end)
    p.prev = Button(p, "<", 24, RX + 78, -30, function() ShowLevel(math.max(1, (level or 2) - 1)) end)
    p.stepText = Text(p, "", "GameFontHighlight", RX + 104, -35, 64, "CENTER")
    p.next = Button(p, ">", 24, RX + 170, -30, function() ShowLevel(math.min(ns.Ladder.MaxLevel() - 1, (level or 0) + 1)) end)
    p.mineBtn = Button(p, L.LAD_MY_LEVELS, 100, RX, -30, function() ShowPlayer(ns.me) end)
    p.whose = Text(p, "", "GameFontHighlight", RX + 108, -35, 300)
    p.note = Text(p, "", "GameFontDisableSmall", RX + 4, -35, 420)

    p.heads = {}
    for i = 1, 6 do p.heads[i] = Text(p, "", "GameFontNormalSmall", RX, -58, 100) end
    local line = p:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.9, 0.76, 0.36, 0.35)
    line:SetPoint("TOPLEFT", RX, -73)
    line:SetSize(RW, 1)

    -- My levels, or a guildie's.
    p.lv = {}
    for i = 1, LV_ROWS do
        local r = UI.Row(p, RX, TOP - (i - 1) * LV_H, RW, LV_H - 1)
        r.level = Text(r, "", "GameFontNormal", 8, -9, 66)
        r.took = Text(r, "", "GameFontHighlightSmall", 78, -3, 110)
        r.afk = Text(r, "", "GameFontDisableSmall", 78, -17, 110)
        r.dead = Text(r, "", "GameFontHighlightSmall", 190, -10, 40)
        r.top = {}
        for j = 1, 3 do
            local b = NameButton(r, 232 + (j - 1) * 107, -2, 104, ShowPlayer)
            b.time = Text(r, "", "GameFontDisableSmall", 232 + (j - 1) * 107, -17, 104)
            r.top[j] = b
        end
        r:SetScript("OnClick", function(self) if self.l then ShowLevel(self.l) end end)
        p.lv[i] = r
    end
    -- A board, or everyone on one level.
    p.rows = {}
    for i = 1, ROWS do
        local r = UI.Row(p, RX, TOP - (i - 1) * ROW_H, RW, ROW_H - 1)
        r.place = Text(r, "", "GameFontHighlightSmall", 4, -7, 24, "RIGHT")
        r.name = NameButton(r, 38, -6, 140, ShowPlayer)
        r.a = Text(r, "", "GameFontHighlightSmall", 184, -7, 80)
        r.b = Text(r, "", "GameFontDisableSmall", 262, -7, 150)
        r.c = Text(r, "", "GameFontHighlightSmall", 352, -7, 40)
        r.wide = Bar(r, 270, -8, RW - 282)
        r.short = Bar(r, 400, -8, RW - 412)
        p.rows[i] = r
    end
    p.none = Text(p, "", "GameFontDisableSmall", RX + 8, TOP - 8, RW - 16)
    p.none:SetWordWrap(true)
    p.none:SetHeight(44)
    p.none:SetJustifyV("TOP")

    -- Under my levels: why the older ones aren't there.
    p.tip = Text(p, L.LAD_PAST_TIP, "GameFontDisableSmall", RX + 6, -367, RW - 12)

    local fl = p:CreateTexture(nil, "ARTWORK")
    fl:SetColorTexture(0.9, 0.76, 0.36, 0.35)
    fl:SetPoint("TOPLEFT", RX, -383)
    fl:SetSize(RW, 1)
    p.foot = Text(p, "", "GameFontNormalSmall", RX + 6, -391, RW - 12)
    p.pager = UI.Pager(p, RX + RW - 142, -31, function(d) off = math.max(0, off + d * LV_ROWS); UI.Dirty() end)
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, d) off = math.max(0, off - d); UI.Dirty() end)
end

local function Heads(p, list)
    for i, h in ipairs(p.heads) do
        local x = list[i]
        h:SetShown(x ~= nil)
        if x then
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", RX + x[1], -58)
            h:SetText(x[2])
        end
    end
end

-- My levels as rows, newest on top: my level now first, unless this is someone else.
local function LevelRows(p)
    local since, list = ns.Ladder.Since(per), {}
    for l, x in pairs(p and p.L or {}) do if x.at >= since then list[#list + 1] = { l = l, x = x } end end
    table.sort(list, function(a, b) return a.l > b.l end)
    return list
end

local function RefreshLevels(p, person, mine)
    local list = LevelRows(person)
    local done = #list
    local s = { t = 0, k = 0, d = 0, first = 0 }
    for _, r in ipairs(list) do
        s.t, s.k, s.d = s.t + r.x.t, s.k + r.x.k, s.d + r.x.d
        local best = ns.Ladder.Level(r.l)[1]
        if best and best.p == person then s.first = s.first + 1 end
    end
    local now = mine and ns.Ladder.Now()
    if now then table.insert(list, 1, { l = now.l, now = now }) end
    off = math.max(0, math.min(off, #list - LV_ROWS))
    p.pager.Set(off + 1, math.min(#list, off + LV_ROWS), #list)
    Heads(p, { { 8, L.LAD_LEVEL }, { 78, mine and L.LAD_YOU_TOOK or L.LAD_TOOK }, { 190, L.LAD_DEATHS_COL }, { 232, L.LAD_FASTEST },
        { 339, L.LAD_2ND }, { 446, L.LAD_3RD } })
    for i, r in ipairs(p.lv) do
        local e = list[off + i]
        r:SetShown(e ~= nil)
        r.l = e and e.l
        if e then
            r.level:SetText(string.format(L.LAD_LEVEL_N, e.l))
            if e.now then
                r.took:SetText(e.now.t and Time(e.now.t) or L.LAD_WAITING)
                r.afk:SetText(L.LAD_GOING)
                r.dead:SetText(e.now.d)
            else
                r.took:SetText(Time(e.x.t))
                r.afk:SetText(Away(e.x.k))
                r.dead:SetText(e.x.d)
            end
            local best = ns.Ladder.Level(e.l)
            for j, b in ipairs(r.top) do
                local x = best[j]
                b.go = x and x.p.name
                b:EnableMouse(x ~= nil)
                if not x then b.text:SetText(ns.GREY .. "-|r")
                elseif x.p.name == ns.me then b.text:SetText(ns.GREEN .. L.LAD_YOU .. "|r")
                else b.text:SetText(Name(x.p)) end
                b.time:SetText(x and Time(x.t) or "")
            end
            r.stripe:SetColorTexture(1, e.now and 0.82 or 1, e.now and 0 or 1, e.now and 0.12 or ((off + i) % 2 == 0 and 0.05 or 0))
        end
    end
    p.none:SetText(#list == 0 and (not mine and L.LAD_NO_LEVELS or person and person.l == ns.Ladder.MaxLevel() and L.LAD_NO_LEVELS_60 or L.LAD_NO_LEVELS_YOU) or "")
    if done == 0 then
        p.foot:SetText(mine and string.format(L.LAD_FOOT_NONE, WHEN[per]) or "")
    else
        p.foot:SetText(string.format(mine and L.LAD_FOOT_YOU or L.LAD_FOOT, string.format(done == 1 and L.LAD_ONE_DONE or L.LAD_N_DONE, done), WHEN[per], Time(s.t), Time(s.k),
            string.format(s.d == 1 and L.LAD_ONE_DEATH or L.LAD_N_DEATHS, s.d), s.first))
    end
end

-- Rows of a board: list = { { p, ... } }, fill(r, x) sets the rest.
local function RefreshRows(p, list, fill)
    local place
    for i, x in ipairs(list) do if x.p.name == ns.me then place = i end end
    for i, r in ipairs(p.rows) do
        local x = list[i]
        r:SetShown(x ~= nil)
        if x then
            r.place:SetText(i)
            r.name.go = x.p.name
            r.name.text:SetText(Name(x.p))
            r.a:SetText(""); r.b:SetText(""); r.c:SetText("")
            r.wide.Show(false); r.short.Show(false)
            fill(r, x)
            local mine = x.p.name == ns.me
            r.stripe:SetColorTexture(1, mine and 0.82 or 1, mine and 0 or 1, mine and 0.14 or (i % 2 == 0 and 0.05 or 0))
        end
    end
    p.none:SetText(#list == 0 and L.LAD_NOBODY or "")
    return place
end

local function Lead(b)
    local LD = ns.Ladder
    if b[1] == "lvl" then return Levels(#LevelRows(LD.Get(ns.me))) .. " " .. WHEN[per] end
    if b[1] == "to" then
        local x = LD.To60()[1]
        return x and (x.p.name .. ": " .. Time(x.n)) or L.LAD_NO_LEAD
    end
    local x = LD.Board(b[1], b.always and 3 or per)[1]
    return x and (x.p.name .. ": " .. (b.time and Time or Count)(x.n)) or L.LAD_NO_LEAD
end

local function Refresh(p)
    local LD = ns.Ladder
    LD.Fresh()
    if who and not LD.Get(who) then who = nil end

    local y = 0
    for i, b in ipairs(BOARDS) do
        local c = p.cards[i]
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", 0, y)
        y = y - CARD_H - 3
        c.lead:SetText(Lead(b))
        c.green:SetShown(i == bd)
        c.bar:SetShown(i == bd)
        if c.box.SetBackdropBorderColor then
            if i == bd then c.box:SetBackdropBorderColor(0.3, 0.9, 0.4, 0.9) else c.box:SetBackdropBorderColor(0.55, 0.55, 0.55, 0.9) end
        end
    end

    local b = BOARDS[bd]
    local levels = b[1] == "lvl"
    local list = levels and not level
    p.setting = true
    p.pickPer(b.always and 3 or per)
    p.setting = nil
    p.perButtons[1]:SetEnabled(not b.always)
    p.perButtons[2]:SetEnabled(not b.always)
    p.title:SetText(level and levels and string.format(L.LAD_LEVEL_N, level) or (levels and who and L.LAD_THEIR_LEVELS) or b[2])
    for _, f in ipairs({ p.back, p.prev, p.stepText, p.next }) do f:SetShown(levels and level ~= nil) end
    p.mineBtn:SetShown(list and who ~= nil)
    p.whose:SetShown(list and who ~= nil)
    p.tip:SetShown(list and who == nil)
    for _, r in ipairs(p.lv) do r:SetShown(false) end
    for _, r in ipairs(p.rows) do r:SetShown(false) end
    if not list then p.pager.Set(1, 1, 1) end
    p.note:ClearAllPoints()
    p.note:SetPoint("TOPLEFT", RX + ((levels and level) and 204 or 4), -35)

    if list then
        local person = LD.Get(who or ns.me)
        if who then p.whose:SetText(Name(person) .. (person.l and (", " .. string.format(L.LAD_LEVEL_LOW, person.l)) or "")) end
        p.note:SetText(who and "" or L.LAD_LEVELS_NOTE)
        RefreshLevels(p, person, who == nil)
    elseif levels then
        p.prev:SetEnabled(level > 1)
        p.next:SetEnabled(level < LD.MaxLevel() - 1)
        p.stepText:SetText(string.format(L.LAD_LEVEL_N, level))
        p.note:SetText(L.LAD_LEVEL_NOTE)
        Heads(p, { { 38, L.LAD_GUILDIE }, { 184, L.LAD_PLAYED }, { 262, L.LAD_AWAY }, { 352, L.LAD_DEATHS_COL } })
        local since, all, most = LD.Since(per), {}, 1
        for _, x in ipairs(LD.Level(level)) do
            if x.at >= since then all[#all + 1] = x; most = math.max(most, x.t + x.k) end
        end
        local place = RefreshRows(p, all, function(r, x)
            r.a:SetText(Time(x.t)); r.b:SetText(Away(x.k)); r.c:SetText(x.d)
            r.short.Set(x.t, x.k, most)
        end)
        p.foot:SetText(place and string.format(L.LAD_PLACE, place, #all, Time(all[place].t)) or L.LAD_NOT_THIS)
    elseif b[1] == "to" then
        local all = LD.To60()
        p.note:SetText(b[3])
        Heads(p, { { 38, L.LAD_GUILDIE }, { 184, L.LAD_PLAYED }, { 262, L.LAD_HIT60 } })
        local place = RefreshRows(p, all, function(r, x)
            r.a:SetText(Time(x.n))
            r.b:SetText(x.at and x.at > 0 and date("%d %b", x.at):gsub("^0", "") or "")
        end)
        local me = LD.Get(ns.me)
        local left = me and me.l and LD.MaxLevel() - me.l or 0
        p.foot:SetText(place and string.format(L.LAD_PLACE, place, #all, Time(all[place].n))
            or left > 0 and string.format(L.LAD_TO_GO, me.l, left) or "")
    else
        local all = LD.Board(b[1], b.always and 3 or per)
        local form, most = b.time and Time or Count, all[1] and all[1].n or 1
        p.note:SetText(b[3])
        Heads(p, { { 38, L.LAD_GUILDIE }, { 184, b.time and L.LAD_TIME or L.LAD_COUNT } })
        local place = RefreshRows(p, all, function(r, x) r.a:SetText(form(x.n)); r.wide.Set(x.n, 0, most) end)
        p.foot:SetText(place and string.format(L.LAD_PLACE, place, #all, form(all[place].n))
            or string.format(L.LAD_NOTHING, WHEN[b.always and 3 or per]))
    end
    -- Off in Settings: say so, since the guild can't see me on any of these.
    if not LD.Sharing() then p.foot:SetText(p.foot:GetText() .. "  " .. ns.GREY .. L.LAD_NOT_SHARED .. "|r") end
end

UI.AddPage("ladder", Build, Refresh, function() level, who, off = nil, nil, 0 end)
ns.Listen("LADDER", function() if UI.Showing("ladder") then UI.DirtySlow() end end)
