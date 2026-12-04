-- Raids tab (Raids.lua has the rules). Laid out like the Clans tab: one bar along the top, the view
-- under it.
--   Bar:   Raids | Raid roll | Loot | Attendance (kept after /reload), and Post a raid on the right.
--   Raids: every raid that's on or to come, soonest first: day, time, raid, leader, In against the
--          size, signed up, bench, and where I stand. Mine (posted, lead, joined) are gold rows with a
--          gold edge (one list since 4 Dec: My raids was barely used). Click one to open it.
--   A raid: on the left what it is (raid, time, leader, note, counts), my Sign up / Bench / Take me
--          off with my role, and for its poster or leader: Gather (on the day), Hand over, Edit,
--          Cancel. On the right the lineup: In, Signed up, Bench; its leader clicks a name to put them
--          In or take them out. While gathering, the Gather list takes the right side (UI/Gather.lua).
--   Post a raid: the raid (its size comes with it), the day, the time, weekly, a note.
--   Raid roll: my group on the left (leader crown, loot master's coin; the leader clicks a name to
--          make them loot master), the roll panel on the right (UI/ClanRoll.lua, the raid copy).
--   Loot: every raid roll's winner the guild has heard of, newest first; mine can be taken out.
--   Attendance: raid credit per guildie over 4 / 12 / 26 weeks (RaidNight.lua): nights, boss kills,
--          weeks raided, last raid. Credit = in the group and online at a boss kill; no bench credit.
local ADDON, ns = ...
local L = ns.L
local UI = ns.UI
local Text, Button, Row, Box = UI.Text, UI.Button, UI.Row, UI.Box

local PAGE_W, BAR_H, H = 736, 32, 372
local ROW_H = 18
local LIST_ROWS = 17
local LEFT_W = 360
local RIGHT_X = LEFT_W + 8
local RIGHT_W = PAGE_W - RIGHT_X
local LINE_ROWS = 17
local GROUP_W = 140
local LOOT_ROWS = 18
local SURE_FOR = 5
local VIEWS = { "all", "roll", "loot", "att" }
local ATT_ROWS = 15
local ATT_WEEKS = { 4, 12, 26 }
local TICK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t"
local LEADER_ICON = "|TInterface\\GroupFrame\\UI-Group-LeaderIcon:12:12|t"
local LOOT_ICON = "|TInterface\\GroupFrame\\UI-Group-MasterLooter:12:12|t"
local MINUTES = { 0, 15, 30, 45 }
local STATUS_COL = { ["in"] = ns.GREEN or "|cff40ff40", signed = "|cffffffff", bench = "|cffe6c35c" }

local thePage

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
    if f.SetMotionScriptsWhileDisabled then f:SetMotionScriptsWhileDisabled(true) end
    f:SetScript("OnEnter", function(self) Tip(self, type(lines) == "function" and lines() or lines) end)
    f:SetScript("OnLeave", NoTip)
    return f
end

-- A guildie's whole name in class colour (grey when offline).
local function Who(key)
    local m = ns.Guild.Get(key)
    if m then return UI.Name(m, true) end
    return key
end

local function View()
    local v = ns.settings.raidView
    if v == nil or v == "mine" then return "all" end     -- My raids is part of Raids now
    return v
end

local function StatusText(s)
    if not s then return "" end
    return (STATUS_COL[s] or "") .. L["RAIDS_ME_" .. string.upper(s)] .. "|r"
end

local function WhenText(at) return UI.DayText(at) .. ", " .. UI.TimeText(at) end

---------------------------------------------------------------------------------------------------
-- Build

local function BuildList(p)
    local b = Box(p, 0, -BAR_H, PAGE_W, H)
    p.list = b
    b.offset = 0
    b.title = Text(b, "", "GameFontNormal", 10, -8, 200)
    b.hint = Text(b, L.RAIDS_MINE_HINT, "GameFontDisableSmall", 214, -10, PAGE_W - 224, "RIGHT")
    local cols = { { L.RAIDS_COL_DAY, 8, 92 }, { L.RAIDS_COL_TIME, 102, 60 }, { L.RAIDS_COL_RAID, 164, 128 },
        { L.RAIDS_COL_LEADER, 294, 136 }, { L.RAIDS_COL_IN, 432, 56 }, { L.RAIDS_COL_SIGNED, 490, 70 },
        { L.RAIDS_COL_BENCH, 562, 50 }, { L.RAIDS_COL_ME, 614, 112 } }
    for _, c in ipairs(cols) do Text(b, ns.GOLD .. c[1] .. "|r", "GameFontNormalSmall", c[2], -28, c[3]) end
    local line = b:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.9, 0.76, 0.36, 0.5)
    line:SetPoint("TOPLEFT", 6, -42)
    line:SetSize(PAGE_W - 12, 1)
    b.rows = {}
    for i = 1, LIST_ROWS do
        local r = Row(b, 4, -46 - (i - 1) * ROW_H, PAGE_W - 8, ROW_H - 1)
        r.edge = r:CreateTexture(nil, "ARTWORK")
        r.edge:SetColorTexture(1, 0.82, 0.2, 0.9)
        r.edge:SetPoint("TOPLEFT", 0, 0)
        r.edge:SetSize(3, ROW_H - 1)
        r.cells = {}
        for j, c in ipairs(cols) do r.cells[j] = Text(r, "", "GameFontHighlightSmall", c[2] - 4, -3, c[3]) end
        r:SetScript("OnClick", function(self) if self.key then p.sel = self.key; p.form = nil; UI.Dirty() end end)
        r:SetScript("OnEnter", function(self) self.hl:Show(); if self.key then Tip(self, { L.RAIDS_OPEN_TIP }) end end)
        r:SetScript("OnLeave", function(self) self.hl:Hide(); NoTip() end)
        b.rows[i] = r
    end
    b.empty = Text(b, "", "GameFontDisable", 12, -52, PAGE_W - 24)
    b.shown = Text(b, "", "GameFontDisableSmall", PAGE_W - 220, -H + 18, 208, "RIGHT")
    b:EnableMouseWheel(true)
    b:SetScript("OnMouseWheel", function(_, d) b.offset = math.max(0, b.offset - d * 3); UI.Dirty() end)
end

local function BuildDetail(p)
    local d = Box(p, 0, -BAR_H, LEFT_W, H)
    p.detail = d
    d.title = Text(d, "", "GameFontNormalLarge", 12, -10, LEFT_W - 90)
    d.back = Button(d, L.BACK, 60, LEFT_W - 70, -8, function() p.sel = nil; p.sureCancel = nil; UI.Dirty() end, 22)
    d.when = Text(d, "", "GameFontHighlight", 12, -36, LEFT_W - 24)
    d.leader = Text(d, "", "GameFontHighlightSmall", 12, -56, LEFT_W - 24)
    d.note = Text(d, "", "GameFontHighlightSmall", 12, -74, LEFT_W - 24)
    d.note:SetWordWrap(true)
    d.note:SetHeight(40)
    d.note:SetJustifyV("TOP")
    d.counts = Text(d, "", "GameFontHighlightSmall", 12, -118, LEFT_W - 24)
    d.me = Text(d, "", "GameFontNormal", 12, -140, LEFT_W - 24)
    -- Joining, with my role.
    local jy = -162
    d.signup = WithTip(Button(d, L.RAIDS_SIGNUP, 100, 12, jy, function() p.Join("in") end, 22), { L.RAIDS_SIGNUP, L.RAIDS_SIGNUP_TIP })
    d.bench = WithTip(Button(d, L.RAIDS_BENCH, 100, 116, jy, function() p.Join("bench") end, 22), { L.RAIDS_BENCH, L.RAIDS_BENCH_TIP })
    d.off = WithTip(Button(d, L.RAIDS_OFF, 116, 220, jy, function() p.Join("off") end, 22), { L.RAIDS_OFF, L.RAIDS_OFF_TIP })
    d.roleLabel = Text(d, L.RAIDS_ROLE, "GameFontNormalSmall", 14, jy - 32, 60)
    d.pickRole, d.roleBtns = UI.Choice(d, { UI.ROLE_ICON.t .. " " .. L.ROLE_TANK, UI.ROLE_ICON.h .. " " .. L.ROLE_HEALER,
        UI.ROLE_ICON.d .. " " .. L.ROLE_DPS }, 70, jy - 28, 88, function(i)
        p.role = ({ "t", "h", "d" })[i]
        -- Already on it: the new role goes out with my answer.
        local e = p.SelEvent()
        local s = e and ns.Raids.StatusOf(e, ns.me)
        if s and p.role then ns.Raids.Join(p.sel, s == "bench" and "bench" or "in", p.role) end
    end)
    -- The poster's or leader's buttons.
    local ly = -232
    d.leadHead = UI.Header(d, L.RAIDS_LEAD_HEAD, 12, ly, LEFT_W - 24)
    d.gather = WithTip(Button(d, L.RAIDS_GATHER, 110, 12, ly - 24, function() p.Gather() end, 22),
        function() return { L.RAIDS_GATHER, p.gatherTip or L.RAIDS_GATHER_TIP } end)
    d.handover = WithTip(Button(d, L.RAIDS_HANDOVER, 110, 126, ly - 24, function(self) p.HandOverMenu(self) end, 22),
        { L.RAIDS_HANDOVER, L.RAIDS_HANDOVER_TIP })
    d.edit = WithTip(Button(d, L.RAIDS_EDIT, 110, 12, ly - 50, function() p.OpenForm(p.sel) end, 22), { L.RAIDS_EDIT, L.RAIDS_EDIT_TIP })
    d.cancel = WithTip(Button(d, L.RAIDS_CANCEL, 110, 126, ly - 50, function() p.CancelRaid() end, 22), { L.RAIDS_CANCEL, L.RAIDS_CANCEL_TIP })
    d.leadHint = Text(d, "", "GameFontDisableSmall", 12, ly - 80, LEFT_W - 24)
    d.leadHint:SetWordWrap(true)
    d.leadHint:SetHeight(42)
    d.leadHint:SetJustifyV("TOP")
    d.menu = UI.PickMenu(d, 200, 12)

    -- The lineup.
    local u = Box(p, RIGHT_X, -BAR_H, RIGHT_W, H)
    p.lineup = u
    u.offset = 0
    u.title = Text(u, "", "GameFontNormal", 10, -8, RIGHT_W - 20)
    u.hint = Text(u, "", "GameFontDisableSmall", 10, -26, RIGHT_W - 20)
    u.rows = {}
    for i = 1, LINE_ROWS do
        local r = Row(u, 4, -44 - (i - 1) * ROW_H, RIGHT_W - 8, ROW_H - 1)
        r.left = Text(r, "", "GameFontHighlightSmall", 4, -3, RIGHT_W - 170)
        r.right = Text(r, "", "GameFontHighlightSmall", RIGHT_W - 164, -3, 150, "RIGHT")
        r:SetScript("OnClick", function(self) if self.person then p.ToggleIn(self.person) end end)
        r:SetScript("OnEnter", function(self)
            self.hl:Show()
            if self.person and p.canLead then
                local lines = { self.person.name, self.person.isIn and L.RAIDS_TAKE_OUT_TIP or L.RAIDS_PUT_IN_TIP }
                for _, l in ipairs(p.ReadyLines(self.person.name)) do lines[#lines + 1] = l end
                Tip(self, lines)
            elseif self.person then
                local m = ns.Guild.Get(self.person.name)
                if m then
                    UI.MemberTooltip(self, m)
                    if GameTooltip then
                        for _, l in ipairs(p.ReadyLines(self.person.name)) do GameTooltip:AddLine(l, 1, 1, 1, true) end
                        GameTooltip:Show()
                    end
                end
            end
        end)
        r:SetScript("OnLeave", function(self) self.hl:Hide(); NoTip() end)
        u.rows[i] = r
    end
    u.empty = Text(u, L.RAIDS_NOBODY, "GameFontDisable", 12, -50, RIGHT_W - 24)
    u.shown = Text(u, "", "GameFontDisableSmall", RIGHT_W - 200, -H + 18, 188, "RIGHT")
    u:EnableMouseWheel(true)
    u:SetScript("OnMouseWheel", function(_, dd) u.offset = math.max(0, u.offset - dd * 3); UI.Dirty() end)
    UI.GatherBuild(p, RIGHT_X, RIGHT_W)
end

local function BuildForm(p)
    local f = Box(p, 0, -BAR_H, LEFT_W, H)
    p.formBox = f
    f.header = Text(f, "", "GameFontNormalLarge", 12, -10, LEFT_W - 90)
    Button(f, L.BACK, 60, LEFT_W - 70, -8, function() p.form = nil; UI.Dirty() end, 22)
    Text(f, L.RAIDS_FORM_RAID, "GameFontNormalSmall", 12, -44, 80)
    local labels = {}
    for _, r in ipairs(ns.RaidData.LIST) do labels[#labels + 1] = r.name end
    f.pickRaid, f.raidBtns = UI.Choice(f, labels, 12, -60, { 112, 112, 112 }, function(i)
        f.rd = ns.RaidData.LIST[i] and ns.RaidData.LIST[i].code
        p.RefreshForm()
    end)
    f.size = Text(f, "", "GameFontHighlightSmall", 100, -44, 200)
    -- The day: < Wed 9 Dec >
    Text(f, L.RAIDS_FORM_DAY, "GameFontNormalSmall", 12, -96, 80)
    f.dayDown = Button(f, "<", 22, 90, -92, function() f.day = f.day - 1; p.RefreshForm() end, 20)
    f.dayText = Text(f, "", "GameFontHighlight", 114, -95, 120, "CENTER")
    f.dayUp = Button(f, ">", 22, 236, -92, function() f.day = f.day + 1; p.RefreshForm() end, 20)
    -- The time: < 7 > : < 30 >  am / pm
    Text(f, L.RAIDS_FORM_TIME, "GameFontNormalSmall", 12, -124, 80)
    f.hourDown = Button(f, "<", 22, 90, -120, function() f.hour = (f.hour - 2) % 12 + 1; p.RefreshForm() end, 20)
    f.hourText = Text(f, "", "GameFontHighlight", 112, -123, 26, "CENTER")
    f.hourUp = Button(f, ">", 22, 138, -120, function() f.hour = f.hour % 12 + 1; p.RefreshForm() end, 20)
    f.minDown = Button(f, "<", 22, 166, -120, function() f.min = (f.min + #MINUTES - 2) % #MINUTES + 1; p.RefreshForm() end, 20)
    f.minText = Text(f, "", "GameFontHighlight", 188, -123, 26, "CENTER")
    f.minUp = Button(f, ">", 22, 214, -120, function() f.min = f.min % #MINUTES + 1; p.RefreshForm() end, 20)
    f.pickPm = UI.Choice(f, { "am", "pm" }, 244, -120, 44, function(i) f.pm = i == 2 end)
    f.weekly = UI.Check(f, L.RAIDS_FORM_WEEKLY, 10, -148, false, function(on) f.w = on end)
    Text(f, L.RAIDS_FORM_NOTE, "GameFontNormalSmall", 12, -184, 80)
    f.note = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.note:SetSize(LEFT_W - 30, 20)
    f.note:SetPoint("TOPLEFT", 18, -200)
    f.note:SetAutoFocus(false)
    f.note:SetMaxLetters(ns.Calendar.MAX_NOTE)
    f.note:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.note:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    f.save = Button(f, L.RAIDS_POST, 120, 12, -236, function() p.SaveForm() end, 24)
    f.why = Text(f, "", "GameFontHighlightSmall", 12, -268, LEFT_W - 24)
    f.why:SetWordWrap(true)
    f.why:SetHeight(60)
    f.why:SetJustifyV("TOP")
    f:HookScript("OnHide", function() f.note:ClearFocus() end)
    -- The right side while posting: what happens next.
    local h = Box(p, RIGHT_X, -BAR_H, RIGHT_W, H)
    p.formHelp = h
    UI.Header(h, L.RAIDS_FORM_HELP_HEAD, 12, -10, RIGHT_W - 24)
    local t = Text(h, L.RAIDS_FORM_HELP, "GameFontHighlightSmall", 12, -34, RIGHT_W - 24)
    t:SetWordWrap(true)
    t:SetHeight(300)
    t:SetJustifyV("TOP")
end

local function BuildRoll(p)
    local g = Box(p, 0, -BAR_H, GROUP_W, H)
    p.group = g
    g.title = Text(g, ns.GOLD .. L.RAIDS_GROUP .. "|r", "GameFontNormal", 8, -8, GROUP_W - 16)
    g.sub = Text(g, "", "GameFontDisableSmall", 8, -24, GROUP_W - 16)
    g.sub:SetWordWrap(true)
    g.sub:SetHeight(28)
    g.sub:SetJustifyV("TOP")
    g.offset = 0
    g.rows = {}
    for i = 1, 16 do
        local r = Row(g, 4, -56 - (i - 1) * ROW_H, GROUP_W - 8, ROW_H - 1)
        r.name = Text(r, "", "GameFontHighlightSmall", 2, -3, GROUP_W - 12)
        r:SetScript("OnClick", function(self)
            if not self.key or ns.Raids.MyRollRole() ~= "leader" then return end
            local R = ns.Raids
            R.PickLootMaster(R.PickedLootMaster() == self.key and nil or self.key)
            UI.Dirty()
        end)
        r:SetScript("OnEnter", function(self)
            self.hl:Show()
            if self.key and ns.Raids.MyRollRole() == "leader" then
                Tip(self, { self.key, ns.Raids.PickedLootMaster() == self.key and L.RAIDS_UNPICK_LM_TIP or L.RAIDS_PICK_LM_TIP })
            end
        end)
        r:SetScript("OnLeave", function(self) self.hl:Hide(); NoTip() end)
        g.rows[i] = r
    end
    g.empty = Text(g, L.RAIDS_NO_GROUP, "GameFontDisableSmall", 8, -58, GROUP_W - 16)
    g.empty:SetWordWrap(true)
    g.empty:SetHeight(80)
    g.empty:SetJustifyV("TOP")
    g:EnableMouseWheel(true)
    g:SetScript("OnMouseWheel", function(_, d) g.offset = math.max(0, g.offset - d * 3); UI.Dirty() end)
    p.roll = ns.ClanRollUI.Build(p, GROUP_W + 9, -BAR_H, { raid = true })
end

local function BuildLoot(p)
    local b = Box(p, 0, -BAR_H, PAGE_W, H)
    p.loot = b
    b.offset = 0
    b.title = Text(b, "", "GameFontNormal", 10, -8, 400)
    local cols = { { L.RAIDS_LOOT_WHEN, 8, 100 }, { L.RAIDS_LOOT_ITEM, 110, 230 }, { L.RAIDS_LOOT_WINNER, 344, 150 },
        { L.RAIDS_LOOT_ROLL, 496, 40 }, { L.RAIDS_LOOT_WHERE, 540, 110 }, { L.RAIDS_LOOT_BY, 652, 76 } }
    for _, c in ipairs(cols) do Text(b, ns.GOLD .. c[1] .. "|r", "GameFontNormalSmall", c[2], -28, c[3]) end
    local line = b:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.9, 0.76, 0.36, 0.5)
    line:SetPoint("TOPLEFT", 6, -42)
    line:SetSize(PAGE_W - 12, 1)
    b.rows = {}
    for i = 1, LOOT_ROWS do
        local r = Row(b, 4, -46 - (i - 1) * ROW_H, PAGE_W - 8, ROW_H - 1)
        r.cells = {}
        for j, c in ipairs(cols) do r.cells[j] = Text(r, "", "GameFontHighlightSmall", c[2] - 4, -3, c[3]) end
        r:SetScript("OnEnter", function(self)
            self.hl:Show()
            local e = self.entry
            if not e then return end
            local lines = { e.item and ns.ClanRoll.ItemName(e.item) or "?" }
            if e.msg then lines[#lines + 1] = e.msg end
            lines[#lines + 1] = string.format(L.RAIDS_LOOT_TIP_BY, e.by, date("%d %b %H:%M", e.at or 0))
            if e.by == ns.me then lines[#lines + 1] = ns.GREY .. L.RAIDS_LOOT_REMOVE_TIP .. "|r" end
            Tip(self, lines)
        end)
        r:SetScript("OnLeave", function(self) self.hl:Hide(); NoTip() end)
        r:RegisterForClicks("RightButtonUp")
        r:SetScript("OnClick", function(self)
            local e = self.entry
            if not e or e.by ~= ns.me then return end
            if p.sureLoot == e.id and GetTime() - (p.sureLootAt or 0) < SURE_FOR then
                ns.Raids.RemoveLoot(e.id)
                p.sureLoot = nil
            else
                p.sureLoot, p.sureLootAt = e.id, GetTime()
                ns.Print(L.RAIDS_LOOT_SURE)
            end
            UI.Dirty()
        end)
        b.rows[i] = r
    end
    b.empty = Text(b, L.RAIDS_LOOT_EMPTY, "GameFontDisable", 12, -52, PAGE_W - 24)
    b.shown = Text(b, "", "GameFontDisableSmall", PAGE_W - 220, -H + 18, 208, "RIGHT")
    b:EnableMouseWheel(true)
    b:SetScript("OnMouseWheel", function(_, d) b.offset = math.max(0, b.offset - d * 3); UI.Dirty() end)
end

-- Attendance: who got raid credit, over a period, sortable.
local ATT_COLS = { { "name", 8, 230 }, { "nights", 244, 80 }, { "kills", 330, 90 }, { "weeks", 426, 120 }, { "last", 552, 176 } }
local function AttWeeks() return ns.settings.raidAttWeeks or 4 end
local function BuildAtt(p)
    local b = Box(p, 0, -BAR_H, PAGE_W, H)
    p.att = b
    b.offset = 0
    b.title = Text(b, "", "GameFontNormal", 10, -8, 230)
    b.me = Text(b, "", "GameFontHighlightSmall", 244, -10, 290)
    local labels = {}
    for i, w in ipairs(ATT_WEEKS) do labels[i] = string.format(L.RAIDS_ATT_WEEKS, w) end
    b.pickWeeks, b.weekBtns = UI.Choice(b, labels, PAGE_W - 3 * 60 - 14, -4, 60, function(i)
        ns.settings.raidAttWeeks = ATT_WEEKS[i]
        b.offset = 0
        UI.Dirty()
    end)
    for _, btn in ipairs(b.weekBtns) do WithTip(btn, { L.RAIDS_ATT_PERIOD, L.RAIDS_ATT_PERIOD_TIP }) end
    local heads = { L.RAIDS_ATT_PLAYER, L.RAIDS_ATT_NIGHTS, L.RAIDS_ATT_KILLS, L.RAIDS_ATT_WEEKS_COL, L.RAIDS_ATT_LAST }
    b.heads = {}
    for i, c in ipairs(ATT_COLS) do
        local h = CreateFrame("Button", nil, b)
        h:SetPoint("TOPLEFT", c[2] - 4, -26)
        h:SetSize(c[3], 16)
        h.label = Text(h, "", "GameFontNormalSmall", 4, -2, c[3] - 8)
        h.text = heads[i]
        h:SetScript("OnClick", function()
            if ns.settings.raidAttSort == c[1] then ns.settings.raidAttDesc = not ns.settings.raidAttDesc
            else ns.settings.raidAttSort, ns.settings.raidAttDesc = c[1], c[1] ~= "name" end
            UI.Dirty()
        end)
        WithTip(h, { heads[i], L.RAIDS_ATT_SORT_TIP })
        b.heads[i] = h
    end
    local line = b:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.9, 0.76, 0.36, 0.5)
    line:SetPoint("TOPLEFT", 6, -42)
    line:SetSize(PAGE_W - 12, 1)
    b.rows = {}
    for i = 1, ATT_ROWS do
        local r = Row(b, 4, -46 - (i - 1) * ROW_H, PAGE_W - 8, ROW_H - 1)
        r.cells = {}
        for j, c in ipairs(ATT_COLS) do r.cells[j] = Text(r, "", "GameFontHighlightSmall", c[2] - 4, -3, c[3]) end
        r:SetScript("OnEnter", function(self)
            self.hl:Show()
            if self.key then Tip(self, p.AttTip(self.key)) end
        end)
        r:SetScript("OnLeave", function(self) self.hl:Hide(); NoTip() end)
        b.rows[i] = r
    end
    b.empty = Text(b, "", "GameFontDisable", 12, -52, PAGE_W - 24)
    b.empty:SetWordWrap(true)
    b.empty:SetHeight(60)
    b.empty:SetJustifyV("TOP")
    b.note = Text(b, ns.GREY .. L.RAIDS_ATT_NOTE .. "|r", "GameFontDisableSmall", 10, -H + 18, 480)
    b.shown = Text(b, "", "GameFontDisableSmall", PAGE_W - 220, -H + 18, 208, "RIGHT")
    b:EnableMouseWheel(true)
    b:SetScript("OnMouseWheel", function(_, d) b.offset = math.max(0, b.offset - d * 3); UI.Dirty() end)

    -- A guildie's nights in the period, newest first, for the row's tooltip.
    function p.AttTip(key)
        local since = GetServerTime() - AttWeeks() * 7 * 86400
        local lines = { Who(key) }
        local shown = 0
        for _, n in ipairs(ns.RaidNight.List(since)) do
            local idx
            for i, k in ipairs(n.m) do if k == key then idx = i end end
            if idx then
                local kills = 0
                for _, e in ipairs(n.e) do
                    if e.o == 1 then
                        local there = not e.k
                        for _, x in ipairs(e.k or {}) do if x == idx then there = true end end
                        if there then kills = kills + 1 end
                    end
                end
                if kills > 0 and shown < 8 then
                    shown = shown + 1
                    lines[#lines + 1] = string.format(L.RAIDS_ATT_TIP_NIGHT, UI.DayText(n.at), ns.RaidNight.RaidName(n), kills)
                end
            end
        end
        if shown == 0 then lines[#lines + 1] = L.RAIDS_ATT_TIP_NONE end
        return lines
    end
end

local function RefreshAtt(p)
    local b = p.att
    local weeks = AttWeeks()
    for i, w in ipairs(ATT_WEEKS) do
        local btn = b.weekBtns[i]
        if w == weeks then btn:LockHighlight(); btn.sel:Show() else btn:UnlockHighlight(); btn.sel:Hide() end
    end
    local since = GetServerTime() - weeks * 7 * 86400
    local att = ns.RaidNight.Attendance(since)
    local list = {}
    for key, a in pairs(att) do
        a.key = key
        list[#list + 1] = a
    end
    local sort, desc = ns.settings.raidAttSort or "kills", ns.settings.raidAttDesc
    if ns.settings.raidAttSort == nil then desc = true end
    table.sort(list, function(x, y)
        local a, c
        if sort == "name" then a, c = x.key, y.key else a, c = x[sort] or 0, y[sort] or 0 end
        if a ~= c then if desc then return a > c end return a < c end
        return x.key < y.key
    end)
    for i, h in ipairs(b.heads) do
        local mark = ATT_COLS[i][1] == sort and (desc and " v" or " ^") or ""
        h.label:SetText(ns.GOLD .. h.text .. mark .. "|r")
    end
    local n = #list
    b.title:SetText(string.format(L.RAIDS_ATT_TITLE, n))
    local mine = att[ns.me]
    b.me:SetText(mine and string.format(L.RAIDS_ATT_ME, mine.nights, mine.kills, mine.weeks, weeks) or (ns.GREY .. L.RAIDS_ATT_ME_NONE .. "|r"))
    b.empty:SetText(L.RAIDS_ATT_EMPTY)
    b.empty:SetShown(n == 0)
    local off = math.min(b.offset, math.max(0, n - ATT_ROWS))
    b.offset = off
    for i, r in ipairs(b.rows) do
        local a = list[off + i]
        r.key = a and a.key
        if a then
            local vals = { Who(a.key), tostring(a.nights), tostring(a.kills), string.format(L.RAIDS_ATT_OF, a.weeks, weeks),
                ns.GREY .. UI.DayText(a.last) .. "|r" }
            for j, cell in ipairs(r.cells) do cell:SetText(vals[j]) end
            r.stripe:SetColorTexture(1, 1, 1, (a.key == ns.me) and 0.1 or ((i % 2 == 0) and 0.04 or 0))
            r:Show()
        else
            r:Hide()
        end
    end
    b.shown:SetText(n > ATT_ROWS and string.format(L.SHOWN, off + 1, math.min(n, off + ATT_ROWS), n) or "")
end

local function Build(p)
    thePage = p
    UI.raidsPage = p
    local labels = { L.RAIDS_VIEW_ALL, L.RAIDS_VIEW_ROLL, L.RAIDS_VIEW_LOOT, L.RAIDS_VIEW_ATT }
    p.pickView, p.viewBtns = UI.Choice(p, labels, 0, 0, { 70, 80, 56, 86 }, function(i)
        ns.settings.raidView = VIEWS[i]
        -- Back to the top of that view: out of an open raid or the post form (even if it's already picked).
        p.form, p.sel, p.sureCancel = nil, nil, nil
        if p.mode == "gather" then p.mode = nil end
        UI.Dirty()
    end)
    p.post = WithTip(Button(p, L.RAIDS_POST_BTN, 120, PAGE_W - 120, 0, function() p.OpenForm(nil) end, 22),
        function() return { L.RAIDS_POST_BTN, ns.Calendar.Full() and string.format(L.EVENT_FULL, ns.Calendar.MAX_OWN) or L.RAIDS_POST_TIP } end)
    p.barHint = Text(p, "", "GameFontDisableSmall", 408, -2, PAGE_W - 120 - 414)
    p.barHint:SetWordWrap(true)
    p.barHint:SetHeight(28)
    p.barHint:SetJustifyV("TOP")
    BuildList(p)
    BuildDetail(p)
    BuildForm(p)
    BuildRoll(p)
    BuildLoot(p)
    BuildAtt(p)

    -- Tooltip lines about a guildie's amulet and lockout for the raid that's open.
    function p.ReadyLines(name)
        local e = p.readyRaid
        if not e then return {} end
        local R = ns.Raids
        local st = R.StatusFor(name, e.rd)
        if not st then return { ns.GREY .. L.RAIDS_READY_UNKNOWN .. "|r" } end
        local out = {}
        if R.Info(e) and R.Info(e).needs then out[#out + 1] = st.has and L.RAIDS_AMULET_YES or ("|cffff6060" .. L.RAIDS_AMULET_NO .. "|r") end
        if st.lock then
            local left = math.max(0, st.lock.r - GetServerTime())
            out[#out + 1] = string.format(L.RAIDS_SAVED_TIP, st.lock.k, st.lock.n, math.floor(left / 3600))
        else
            out[#out + 1] = L.RAIDS_NOT_SAVED
        end
        return out
    end

    function p.SelEvent()
        local store = ns.Calendar.Store()
        local e = p.sel and store and store[p.sel]
        if not e or e.x or e.k ~= "r" then return nil end
        return e
    end
    function p.MyRole()
        if p.role then return p.role end
        local mine = ns.Clans.MyRoles()
        return mine ~= "" and mine:sub(1, 1) or "d"
    end
    function p.Join(how)
        if not p.sel then return end
        ns.Raids.Join(p.sel, how, how ~= "off" and p.MyRole() or nil)
        UI.Dirty()
    end
    function p.ToggleIn(person)
        if not p.canLead or not p.sel then return end
        ns.Raids.SetIn(p.sel, person.name, not person.isIn)
        UI.Dirty()
    end
    function p.Gather()
        local e = p.SelEvent()
        if not e then return end
        local at = ns.Calendar.NextAt(e)
        local G = ns.Gather
        local mine = G.Mine()
        if (mine and mine.key == p.sel and mine.at == at) or G.Start(p.sel, at) then p.mode = "gather" end
        UI.Dirty()
    end
    function p.HandOverMenu(btn)
        local e = p.SelEvent()
        if not e or e.owner ~= ns.me then return end
        local names, items = {}, {}
        if e.ld then names[#names + 1] = false; items[#items + 1] = L.RAIDS_HANDOVER_BACK end
        for _, person in ipairs(ns.Raids.People(e)) do
            if person.name ~= ns.me and person.name ~= e.ld then
                names[#names + 1] = person.name
                items[#items + 1] = Who(person.name)
            end
        end
        if #items == 0 then ns.Print(L.RAIDS_HANDOVER_NOBODY) return end
        p.detail.menu.Open(btn, items, function(i)
            local who = names[i]
            ns.Raids.HandOver(p.sel, who or nil)
            UI.Dirty()
        end)
    end
    function p.CancelRaid()
        if p.sureCancel and GetTime() - p.sureCancel < SURE_FOR then
            ns.Raids.Cancel(p.sel)
            p.sel, p.sureCancel = nil, nil
        else
            p.sureCancel = GetTime()
            C_Timer.After(SURE_FOR, UI.Dirty)
        end
        UI.Dirty()
    end
    function p.OpenForm(key)
        local f = p.formBox
        p.form = key and "edit" or "new"
        p.editKey = key
        local e = key and ns.Calendar.Store()[key]
        local at = e and e.at or (GetServerTime() + 86400)
        local t = date("*t", at)
        f.day = math.floor((time({ year = t.year, month = t.month, day = t.day, hour = 12 }) - time({
            year = date("*t").year, month = date("*t").month, day = date("*t").day, hour = 12 })) / 86400 + 0.5)
        if e then
            f.hour = t.hour % 12; if f.hour == 0 then f.hour = 12 end
            f.min = 1
            for i, m in ipairs(MINUTES) do if m == t.min - t.min % 15 then f.min = i end end
            f.pm = t.hour >= 12
            f.rd = e.rd
            f.w = e.w and true or false
            f.note:SetText(e.note or "")
        else
            f.hour, f.min, f.pm, f.rd, f.w = 7, 3, true, nil, false
            f.note:SetText("")
        end
        f.pickPm(f.pm and 2 or 1)
        local pick = 0
        for i, r in ipairs(ns.RaidData.LIST) do if r.code == f.rd then pick = i end end
        f.pickRaid(pick)
        f.weekly:SetChecked(f.w)
        f.why:SetText("")
        p.RefreshForm()
        UI.Dirty()
    end
    -- The form's time as server time: the picked local day and time.
    function p.FormAt()
        local f = p.formBox
        local now = date("*t")
        local h = f.hour % 12 + (f.pm and 12 or 0)
        return time({ year = now.year, month = now.month, day = now.day + f.day, hour = h, min = MINUTES[f.min], sec = 0 })
    end
    function p.RefreshForm()
        local f = p.formBox
        f.day = math.max(0, math.min(60, f.day))
        local at = p.FormAt()
        f.header:SetText(p.form == "edit" and L.RAIDS_FORM_EDIT or L.RAIDS_FORM_NEW)
        f.dayText:SetText(date("%a %d %b", at))
        f.dayDown:SetEnabled(f.day > 0)
        f.hourText:SetText(tostring(f.hour))
        f.minText:SetText(string.format("%02d", MINUTES[f.min]))
        f.save:SetText(p.form == "edit" and L.RAIDS_SAVE or L.RAIDS_POST)
        local r = ns.RaidData.BY_CODE[f.rd or ""]
        f.size:SetText(r and (ns.GREY .. string.format(L.RAIDS_FORM_SIZE, r.size) .. "|r") or "")
    end
    function p.SaveForm()
        local f = p.formBox
        f.note:ClearFocus()
        if not f.rd then f.why:SetText("|cffff6060" .. L.RAIDS_FORM_PICK .. "|r") return end
        local at = p.FormAt()
        if at < GetServerTime() then f.why:SetText("|cffff6060" .. L.RAIDS_FORM_PAST .. "|r") return end
        local key, why = ns.Raids.Post({ rd = f.rd, at = at, note = f.note:GetText(), w = f.w }, p.editKey)
        if not key then
            f.why:SetText("|cffff6060" .. (why == "full" and string.format(L.EVENT_FULL, ns.Calendar.MAX_OWN) or L.RAIDS_FORM_FAILED) .. "|r")
            return
        end
        p.form, p.sel = nil, key
        UI.Dirty()
    end
end

---------------------------------------------------------------------------------------------------
-- Refresh

local function RefreshList(p)
    local b = p.list
    local list = ns.Raids.List()
    b.title:SetText(string.format(L.RAIDS_ALL_TITLE, #list))
    local off = math.min(b.offset, math.max(0, #list - LIST_ROWS))
    b.offset = off
    b.empty:SetText(L.RAIDS_ALL_EMPTY)
    b.hint:SetShown(#list > 0)
    b.empty:SetShown(#list == 0)
    for i, r in ipairs(b.rows) do
        local it = list[off + i]
        r.key = it and it.key
        if it then
            local e = it.e
            local c = ns.Raids.Counts(e, it.at)
            local size = ns.Raids.Size(e)
            local inText = c.total .. "/" .. size
            if c.total > size then inText = "|cffff6060" .. inText .. "|r" end
            local vals = { UI.DayText(it.at), UI.TimeText(it.at), ns.GOLD .. ns.Raids.Name(e) .. "|r",
                Who(ns.Raids.LeaderOf(e)), inText, tostring(c.signed), tostring(c.bench),
                StatusText(ns.Raids.StatusOf(e, ns.me, it.at)) }
            if e.owner == ns.me or e.ld == ns.me then vals[8] = vals[8] .. " " .. LEADER_ICON end
            for j, cell in ipairs(r.cells) do cell:SetText(vals[j]) end
            local mine = ns.Raids.IsMine(it)
            r.mine = mine
            r.edge:SetShown(mine)
            if mine then r.stripe:SetColorTexture(1, 0.82, 0.2, 0.13)
            else r.stripe:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0) end
            r:Show()
        else
            r:Hide()
        end
    end
    b.shown:SetText(#list > LIST_ROWS and string.format(L.SHOWN, off + 1, math.min(#list, off + LIST_ROWS), #list) or "")
end

-- Ready for the raid (Raids.StatusFor): a short mark for the lineup row, and tooltip lines.
local AMULET_ICON
local function AmuletIcon()
    if AMULET_ICON == nil then
        local ok, icon = pcall(C_Item.GetItemIconByID, ns.Raids.AMULET)
        AMULET_ICON = (ok and icon) and ("|T" .. icon .. ":12:12|t") or false
    end
    return AMULET_ICON or ""
end
local function ReadyMark(name, e)
    local R = ns.Raids
    local st = R.StatusFor(name, e.rd)
    if not st then return ns.GREY .. "?|r" end
    local parts = {}
    if st.lock then parts[#parts + 1] = "|cffff9060" .. string.format(L.RAIDS_SAVED, st.lock.k, st.lock.n) .. "|r" end
    if R.Info(e) and R.Info(e).needs then
        parts[#parts + 1] = st.has and AmuletIcon() or ("|cffff6060" .. L.RAIDS_NO_AMULET .. "|r")
    end
    return table.concat(parts, " ")
end

local function RefreshDetail(p)
    local d, u = p.detail, p.lineup
    local e = p.SelEvent()
    if not e then p.sel = nil; return false end
    local at = ns.Calendar.NextAt(e)
    local R = ns.Raids
    local canLead = R.CanLead(e)
    p.canLead = canLead
    d.title:SetText(ns.GOLD .. R.Name(e) .. "|r " .. ns.GREY .. "(" .. R.Size(e) .. ")|r")
    d.when:SetText(WhenText(at) .. (e.w and (ns.GREY .. "  " .. L.RAIDS_WEEKLY .. "|r") or ""))
    local leader = string.format(L.RAIDS_LEADER_LINE, Who(R.LeaderOf(e)))
    if e.ld then leader = leader .. ns.GREY .. "  " .. string.format(L.RAIDS_POSTED_BY, e.owner) .. "|r" end
    d.leader:SetText(leader)
    d.note:SetText(e.note or "")
    local c = R.Counts(e, at)
    local size = R.Size(e)
    d.counts:SetText(string.format(L.RAIDS_COUNTS, (c.total > size and "|cffff6060" or "") .. c.total .. "/" .. size .. "|r",
        UI.ROLE_ICON.t, c.t, UI.ROLE_ICON.h, c.h, UI.ROLE_ICON.d, c.d, c.signed, c.bench))
    local s = R.StatusOf(e, ns.me, at)
    d.me:SetText(s and (StatusText(s) .. ns.GREY .. "  " .. L["RAIDS_ME_" .. string.upper(s) .. "_TIP"] .. "|r") or (ns.GREY .. L.RAIDS_ME_NONE .. "|r"))
    d.signup:SetEnabled(s ~= "signed" and s ~= "in")
    d.bench:SetEnabled(s ~= "bench")
    d.off:SetEnabled(s ~= nil)
    -- My role: what I answered with, else my Clans tab roles.
    local a = e.rs and e.rs[ns.me]
    local role = (a and a.at == at and a.r) or p.MyRole()
    for i, r in ipairs({ "t", "h", "d" }) do
        local b = d.roleBtns[i]
        if r == role then b:LockHighlight(); b.sel:Show() else b:UnlockHighlight(); b.sel:Hide() end
    end
    -- Leading it.
    for _, f in ipairs({ d.gather, d.handover, d.edit, d.cancel, d.leadHint }) do f:SetShown(canLead) end
    d.leadHead:SetShown(canLead)
    if canLead then
        local G = ns.Gather
        local today = G.Today(at)
        local mine = G.Mine()
        local gathering = mine and mine.key == p.sel and mine.at == at
        d.gather:SetText(gathering and L.RAIDS_GATHER_LIST or L.RAIDS_GATHER)
        d.gather:SetEnabled((today or gathering) and true or false)
        p.gatherTip = today and L.RAIDS_GATHER_TIP or L.RAIDS_GATHER_NOT_YET
        local owner = e.owner == ns.me
        d.handover:SetEnabled(owner)
        d.edit:SetEnabled(owner)
        d.cancel:SetEnabled(owner)
        local sure = p.sureCancel and GetTime() - p.sureCancel < SURE_FOR
        d.cancel:SetText(sure and ("|cffff6060" .. L.RAIDS_CANCEL_SURE .. "|r") or L.RAIDS_CANCEL)
        d.leadHint:SetText(owner and L.RAIDS_LEAD_HINT or L.RAIDS_LEAD_HINT_LEADER)
    end

    -- The right side: the Gather list, or the lineup.
    if p.mode == "gather" and not ns.Gather.Mine() then p.mode = nil end
    local gather = p.mode == "gather"
    p.gatherFrame:SetShown(gather)
    u:SetShown(not gather)
    if gather then UI.GatherRefresh(p) return true end
    local people = R.People(e, at)
    local title = string.format(L.RAIDS_LINEUP_TITLE, c.total, size)
    if R.Info(e) and R.Info(e).needs and c.total > 0 then
        local have = 0
        for _, person in ipairs(people) do
            local st = person.isIn and R.StatusFor(person.name, e.rd)
            if st and st.has then have = have + 1 end
        end
        title = title .. ns.GREY .. "  " .. string.format(L.RAIDS_AMULET_COUNT, have, c.total) .. "|r"
    end
    u.title:SetText(title)
    p.readyRaid = e
    u.hint:SetText(canLead and L.RAIDS_LINEUP_HINT or L.RAIDS_LINEUP_HINT_MEMBER)
    local rows = {}
    local lastGroup
    for _, person in ipairs(people) do
        local group = person.isIn and "in" or (person.a == "y" and "signed" or "bench")
        if group ~= lastGroup then
            local n = group == "in" and c.total or (group == "signed" and c.signed or c.bench)
            rows[#rows + 1] = { head = L["RAIDS_GROUP_" .. string.upper(group)] .. " (" .. n .. ")" }
            lastGroup = group
        end
        rows[#rows + 1] = { person = person }
    end
    local off = math.min(u.offset, math.max(0, #rows - LINE_ROWS))
    u.offset = off
    u.empty:SetShown(#rows == 0)
    for i, r in ipairs(u.rows) do
        local row = rows[off + i]
        r.person = row and row.person
        if row and row.head then
            r.left:SetText(ns.GOLD .. row.head .. "|r")
            r.right:SetText("")
            r.stripe:SetColorTexture(1, 0.82, 0, 0.08)
            r:Show()
        elseif row then
            local person = row.person
            local m = ns.Guild.Get(person.name)
            local name = (person.isIn and (TICK .. " ") or "") .. Who(person.name)
            if person.name == R.LeaderOf(e) then name = name .. " " .. LEADER_ICON end
            r.left:SetText((person.r and UI.ROLE_ICON[person.r] or "") .. " " .. name)
            local online = m and m.level and (ns.GREY .. (m.online and L.RAIDS_ONLINE or L.RAIDS_OFFLINE) .. "|r") or ""
            local mark = ReadyMark(person.name, e)
            r.right:SetText(mark ~= "" and (mark .. "  " .. online) or online)
            r.stripe:SetColorTexture(1, 1, 1, (person.name == ns.me) and 0.1 or ((i % 2 == 0) and 0.04 or 0))
            r:Show()
        else
            r:Hide()
        end
    end
    u.shown:SetText(#rows > LINE_ROWS and string.format(L.SHOWN, off + 1, math.min(#rows, off + LINE_ROWS), #rows) or "")
    return true
end

local function RefreshRoll(p)
    local g = p.group
    local R = ns.Raids
    local units = R.Units()
    local list = {}
    if R.InGroup() then for k in pairs(units) do list[#list + 1] = k end end
    table.sort(list)
    local leader, gameLM, picked = R.Leader(), R.GameLootMaster(), R.PickedLootMaster()
    local role = R.MyRollRole()
    g.sub:SetText(role == "leader" and L.RAIDS_GROUP_SUB_LEADER or "")
    local off = math.min(g.offset, math.max(0, #list - #g.rows))
    g.offset = off
    g.empty:SetShown(#list == 0)
    for i, r in ipairs(g.rows) do
        local k = list[off + i]
        r.key = k
        if k then
            local name = Who(k)
            if k == leader then name = LEADER_ICON .. " " .. name end
            if k == gameLM or k == picked then name = LOOT_ICON .. " " .. name end
            r.name:SetText(name)
            r.stripe:SetColorTexture(1, 1, 1, (k == ns.me) and 0.1 or ((i % 2 == 0) and 0.04 or 0))
            r:Show()
        else
            r:Hide()
        end
    end
    p.roll:Show()
    p.roll.Refresh(R.ROLL)
end

local function RefreshLoot(p)
    local b = p.loot
    local all = ns.Raids.Loot()
    local n = #all
    b.title:SetText(string.format(L.RAIDS_LOOT_TITLE, n))
    local off = math.min(b.offset, math.max(0, n - LOOT_ROWS))
    b.offset = off
    b.empty:SetShown(n == 0)
    for i, r in ipairs(b.rows) do
        local e = all[n - off - i + 1]          -- newest first
        r.entry = e
        if e then
            local sure = p.sureLoot == e.id and e.by == ns.me and GetTime() - (p.sureLootAt or 0) < SURE_FOR
            local vals = { date("%d %b %H:%M", e.at or 0), (e.item or "?") .. (e.msg and (ns.GREY .. "  " .. e.msg .. "|r") or ""),
                Who(e.winner), ns.GOLD .. tostring(e.roll or "") .. "|r", ns.GREY .. (e.zone or "") .. "|r",
                sure and ("|cffff6060" .. L.RAIDS_LOOT_SURE_SHORT .. "|r") or (ns.GREY .. ((e.by or "?"):match("^%S+") or "?") .. "|r") }
            for j, cell in ipairs(r.cells) do cell:SetText(vals[j]) end
            r.stripe:SetColorTexture(1, 1, 1, (e.winner == ns.me) and 0.1 or ((i % 2 == 0) and 0.04 or 0))
            r:Show()
        else
            r:Hide()
        end
    end
    b.shown:SetText(n > LOOT_ROWS and string.format(L.SHOWN, off + 1, math.min(n, off + LOOT_ROWS), n) or "")
end

local function Refresh(p)
    local view = View()
    for i, v in ipairs(VIEWS) do
        local b = p.viewBtns[i]
        if v == view then b:LockHighlight(); b.sel:Show() else b:UnlockHighlight(); b.sel:Hide() end
    end
    local listView = view == "all"
    local form = listView and p.form ~= nil
    local detail = listView and not form and p.sel ~= nil and RefreshDetail(p)
    p.post:SetShown(listView)
    p.post:SetEnabled(not ns.Calendar.Full())
    p.list:SetShown(listView and not form and not detail)
    p.detail:SetShown(detail and true or false)
    p.lineup:SetShown(detail and p.mode ~= "gather" or false)
    if not detail then p.gatherFrame:Hide() end
    p.formBox:SetShown(form)
    p.formHelp:SetShown(form)
    p.group:SetShown(view == "roll")
    p.roll:SetShown(view == "roll")
    p.loot:SetShown(view == "loot")
    p.att:SetShown(view == "att")
    p.barHint:SetText(view == "roll" and L.RAIDS_ROLL_HINT or "")
    if form then p.RefreshForm()
    elseif listView and not detail then RefreshList(p)
    elseif view == "roll" then RefreshRoll(p)
    elseif view == "loot" then RefreshLoot(p)
    elseif view == "att" then RefreshAtt(p) end
end

UI.AddPage("raids", Build, Refresh)

ns.Listen("CALENDAR", UI.Dirty)
ns.Listen("CLANROLL", UI.Dirty)
ns.Listen("RAIDS_LOOT", UI.Dirty)
ns.Listen("RAIDS_LOOTMASTER", UI.Dirty)
ns.Listen("GATHER", UI.Dirty)
ns.Listen("RAIDS_STATUS", function() if UI.Showing("raids") then UI.Dirty() end end)
ns.Listen("RAID_NIGHT", function() if UI.Showing("raids") then UI.Dirty() end end)
ns.OnEvent("GROUP_ROSTER_UPDATE", function() if UI.Showing("raids") then UI.Dirty() end end)
-- Chat locked or unlocked (a boss fight): Start roll greys out and comes back.
pcall(ns.OnEvent, "ADDON_RESTRICTION_STATE_CHANGED", function() if UI.Showing("raids") then UI.Dirty() end end)

-- Open the Raids tab at one raid (its Calendar entry).
function UI.OpenRaid(key)
    ns.settings.raidView = "all"
    UI.Open("raids")
    if thePage then thePage.sel, thePage.form = key, nil end
    UI.Dirty()
end

-- Open the Raids tab's Post a raid form (the Calendar's Raid button).
function UI.PostRaid()
    if View() ~= "all" then ns.settings.raidView = "all" end
    UI.Open("raids")
    if thePage then thePage.OpenForm(nil) end
end
