-- Raids tab (Raids.lua has the rules). Laid out like the Clans tab: one bar along the top, the view
-- under it.
--   Bar:   Raids | Raid roll | Loot | Stats | You (kept after /reload), and Post a raid on the right.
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
--   Loot: every raid roll's winner the guild has heard of, newest first; mine can be taken out. Each
--          item has its icon (a question mark until the game knows it) and its rarity colour.
--   Discord raids (on for everyone since 9 Dec: RaidTeams.On()): Raid-Helper's raids join the Raids
--          list (RaidPlan.lua), tagged Discord; one opens on its teams page (UI/RaidTeams.lua), < Back to
--          the list. No Teams button (Zacslip, 8 Dec: one list on top, drill into a raid).
--   Stats: the guild's raid stats, no player names; You: my own raid numbers, only on this PC
--          (both in UI/RaidStats.lua). The old Attendance table is gone (Zacslip, 4 Dec): You replaced it.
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
local LOOT_ROWS = 12
local LOOT_ROW_H = 24          -- tall enough for a readable item icon
local LOOT_ICON_SIZE = 20
local NO_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"   -- until the game knows the item
local SURE_FOR = 5
local VIEWS = { "all", "roll", "loot", "stats", "you" }
local TICK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t"
local LEADER_ICON = "|TInterface\\GroupFrame\\UI-Group-LeaderIcon:12:12|t"
local LOOT_ICON = "|TInterface\\GroupFrame\\UI-Group-MasterLooter:12:12|t"
local MINUTES = { 0, 15, 30, 45 }
local STATUS_COL = { ["in"] = ns.GREEN or "|cff40ff40", signed = "|cffffffff", bench = "|cffe6c35c" }

local thePage

-- The early look (RaidPreview.lua): example raids and loot, Post and Raid roll off, warnings.
local function Preview() return ns.RaidPreview ~= nil and ns.RaidPreview.On() end
local ALERT_ICON = "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew"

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
    if v == "att" then return "you" end                  -- Attendance became the You page
    if v == "teams" then return "all" end                -- Teams was a button for a day (8 Dec); now in the list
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
    b.title = Text(b, "", "GameFontNormal", 10, -8, 80)
    -- Zacslip, 9 Dec: the list is new; Discord is the one to trust for now.
    b.warn = Text(b, "|T" .. ALERT_ICON .. ":14:14|t |cffffb040" .. L.RAIDS_LIST_WARN .. "|r", "GameFontNormalSmall", 92, -9, 360)
    -- The gold-rows hint moved into the title's hover (Zacslip, 10 Dec: the room is for the Discord
    -- list's read time and Refresh).
    b.titleHit = CreateFrame("Frame", nil, b)
    b.titleHit:SetPoint("TOPLEFT", 6, -4)
    b.titleHit:SetSize(84, 20)
    b.titleHit:EnableMouse(true)
    b.titleHit:SetScript("OnEnter", function(self) Tip(self, { b.title:GetText() or "", L.RAIDS_MINE_HINT }) end)
    b.titleHit:SetScript("OnLeave", NoTip)
    b.read = Text(b, "", "GameFontNormalSmall", 400, -10, 230, "RIGHT")   -- the warning ends ~390
    b.refresh = UI.DiscordRefreshButton(b, PAGE_W - 102, -5)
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
        r:SetScript("OnEnter", function(self)
            self.hl:Show()
            if self.key then Tip(self, { self.discord and L.RAIDS_OPEN_DISCORD_TIP or L.RAIDS_OPEN_TIP }) end
        end)
        r:SetScript("OnLeave", function(self) self.hl:Hide(); NoTip() end)
        b.rows[i] = r
    end
    b.empty = Text(b, "", "GameFontDisable", 12, -52, PAGE_W - 24)
    b.shown = Text(b, "", "GameFontDisableSmall", PAGE_W - 220, -H + 18, 208, "RIGHT")
    b:EnableMouseWheel(true)
    b:SetScript("OnMouseWheel", function(_, d) b.offset = math.max(0, b.offset - d * 3); UI.Dirty() end)
    -- The early look's warning (like the Leveling tab's QuestieDB notice), under the example raids.
    local w = Box(b, 30, -150, PAGE_W - 60, 200)
    b.preview = w
    w.icon = w:CreateTexture(nil, "ARTWORK")
    w.icon:SetSize(64, 64)
    w.icon:SetPoint("TOPLEFT", 20, -22)
    w.icon:SetTexture(ALERT_ICON)
    w.heading = Text(w, L.RAIDS_PREVIEW_HEAD, "GameFontNormalHuge", 100, -18, PAGE_W - 180)
    w.text = Text(w, L.RAIDS_PREVIEW_TEXT, "GameFontHighlight", 100, -54, PAGE_W - 180)
    w.text:SetWordWrap(true)
    w.text:SetHeight(64)
    w.text:SetJustifyV("TOP")
    w.ask = Text(w, "", "GameFontNormalLarge", 100, -126, PAGE_W - 180)
    w.ask:SetWordWrap(true)
    w.ask:SetHeight(40)
    w.ask:SetJustifyV("TOP")
    w.discord = UI.CopyBox(w, 94, -160, 220)
    w:Hide()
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
        local s = e and not e.preview and ns.Raids.StatusOf(e, ns.me)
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
    -- Starting values (OpenForm sets them again): the hidden form's buttons work even if it never opened.
    f.day, f.hour, f.min, f.pm, f.w = 1, 7, 3, true, false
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
            if not self.key or Preview() or ns.Raids.MyRollRole() ~= "leader" then return end
            local R = ns.Raids
            R.PickLootMaster(R.PickedLootMaster() == self.key and nil or self.key)
            UI.Dirty()
        end)
        r:SetScript("OnEnter", function(self)
            self.hl:Show()
            if self.key and not Preview() and ns.Raids.MyRollRole() == "leader" then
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
    -- The item column is wider than the others: icon, then the name in its rarity colour.
    local cols = { { L.RAIDS_LOOT_WHEN, 8, 90 }, { L.RAIDS_LOOT_ITEM, 102, 276 }, { L.RAIDS_LOOT_WINNER, 382, 142 },
        { L.RAIDS_LOOT_ROLL, 526, 34 }, { L.RAIDS_LOOT_WHERE, 562, 96 }, { L.RAIDS_LOOT_BY, 660, 72 } }
    for _, c in ipairs(cols) do Text(b, ns.GOLD .. c[1] .. "|r", "GameFontNormalSmall", c[2], -28, c[3]) end
    local line = b:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.9, 0.76, 0.36, 0.5)
    line:SetPoint("TOPLEFT", 6, -42)
    line:SetSize(PAGE_W - 12, 1)
    b.rows = {}
    for i = 1, LOOT_ROWS do
        local r = Row(b, 4, -46 - (i - 1) * LOOT_ROW_H, PAGE_W - 8, LOOT_ROW_H - 1)
        r.cells = {}
        for j, c in ipairs(cols) do
            local x, w = c[2] - 4, c[3]
            if j == 2 then x, w = x + LOOT_ICON_SIZE + 4, w - LOOT_ICON_SIZE - 4 end
            r.cells[j] = Text(r, "", "GameFontHighlightSmall", x, -6, w)
        end
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(LOOT_ICON_SIZE, LOOT_ICON_SIZE)
        r.icon:SetPoint("TOPLEFT", cols[2][2] - 4, -1)
        r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)      -- trims the icon's own border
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

local function Build(p)
    thePage = p
    UI.raidsPage = p
    local teams = ns.RaidTeams.On()
    local labels = { L.RAIDS_VIEW_ALL, L.RAIDS_VIEW_ROLL, L.RAIDS_VIEW_LOOT, L.RAIDS_VIEW_STATS, L.RAIDS_VIEW_YOU }
    local widths = { 70, 80, 56, 60, 50 }
    local barW = 0
    for _, w in ipairs(widths) do barW = barW + w end
    p.pickView, p.viewBtns = UI.Choice(p, labels, 0, 0, widths, function(i)
        ns.settings.raidView = VIEWS[i]
        -- Back to the top of that view: out of an open raid or the post form (even if it's already picked).
        p.form, p.sel, p.sureCancel = nil, nil, nil
        if p.mode == "gather" then p.mode = nil end
        if p.stats then p.stats.night = nil end         -- Stats again: back to the overview
        UI.Dirty()
    end)
    p.post = WithTip(Button(p, L.RAIDS_POST_BTN, 120, PAGE_W - 120, 0, function() p.OpenForm(nil) end, 22),
        function()
            if ns.RaidPlan.PostOff() then return { L.RAIDS_POST_BTN, L.RAIDS_POST_DISCORD_TIP } end
            if Preview() then return { L.RAIDS_POST_BTN, L.RAIDS_PREVIEW_POST_TIP } end
            return { L.RAIDS_POST_BTN, ns.Calendar.Full() and string.format(L.EVENT_FULL, ns.Calendar.MAX_OWN) or L.RAIDS_POST_TIP }
        end)
    -- The early look: a warning mark beside You (Stats and You show example numbers).
    local ym = CreateFrame("Frame", nil, p)
    ym:SetSize(110, 22)
    ym:SetPoint("LEFT", p.viewBtns[#p.viewBtns], "RIGHT", 6, 0)
    ym.icon = ym:CreateTexture(nil, "ARTWORK")
    ym.icon:SetSize(20, 20)
    ym.icon:SetPoint("LEFT", 0, 0)
    ym.icon:SetTexture(ALERT_ICON)
    ym.text = ym:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    ym.text:SetPoint("LEFT", 24, 0)
    ym.text:SetText(L.RAIDS_PREVIEW_YOU)
    ym:EnableMouse(true)
    ym:SetScript("OnEnter", function(self) Tip(self, { L.RAIDS_PREVIEW_YOU, L.RAIDS_PREVIEW_YOU_TIP }) end)
    ym:SetScript("OnLeave", NoTip)
    p.youMark = ym
    -- Only on Raid roll, where Post a raid and the early-look mark aren't shown.
    p.barHint = Text(p, "", "GameFontDisableSmall", barW + 26, -2, PAGE_W - barW - 32)
    p.barHint:SetWordWrap(true)
    p.barHint:SetHeight(28)
    p.barHint:SetJustifyV("TOP")
    BuildList(p)
    BuildDetail(p)
    BuildForm(p)
    BuildRoll(p)
    BuildLoot(p)
    -- Raid roll is off in the early look: a notice where the roll would be (Zacslip: "just use the
    -- section where we would have the rolls happen"); the group list beside it shows an example group.
    local NW = PAGE_W - GROUP_W - 9
    local rn = Box(p, GROUP_W + 9, -BAR_H, NW, H)
    p.rollNote = rn
    rn.icon = rn:CreateTexture(nil, "ARTWORK")
    rn.icon:SetSize(64, 64)
    rn.icon:SetPoint("TOPLEFT", 24, -60)
    rn.icon:SetTexture(ALERT_ICON)
    Text(rn, L.RAIDS_PREVIEW_ROLL_HEAD, "GameFontNormalHuge", 104, -60, NW - 124)
    local rt = Text(rn, L.RAIDS_PREVIEW_ROLL_TEXT, "GameFontHighlightLarge", 104, -100, NW - 124)
    rt:SetWordWrap(true)
    rt:SetHeight(140)
    rt:SetJustifyV("TOP")
    rn:Hide()
    UI.RaidStatsBuild(p)
    if teams then UI.RaidTeamsBuild(p) end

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
        if Preview() then return p.sel and ns.RaidPreview.Raid(p.sel) or nil end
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
        if not p.sel or Preview() then return end
        ns.Raids.Join(p.sel, how, how ~= "off" and p.MyRole() or nil)
        UI.Dirty()
    end
    function p.ToggleIn(person)
        if not p.canLead or not p.sel or Preview() then return end
        ns.Raids.SetIn(p.sel, person.name, not person.isIn)
        UI.Dirty()
    end
    function p.Gather()
        local e = p.SelEvent()
        if not e or Preview() then return end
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
        if Preview() then return end                  -- posting is off in the early look
        if not key and ns.RaidPlan.PostOff() then return end    -- and raids are organised on Discord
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

-- A Discord raid's row: day, time, raid (tagged Discord), leader (Discord name), placed against the
-- size (or no comp), signed up, bench, and me (found by my character, matched or linked).
local function DiscordRow(r, plan, i)
    local sum = ns.RaidPlan.Summary(plan)
    local t = ns.RaidPlan.Teams(plan)
    local signed, bench, me = 0, 0, nil
    for _, q in ipairs(t.bench) do
        if q.status == "bench" then bench = bench + 1 else signed = signed + 1 end
    end
    for _, q in ipairs(plan.people) do if q.key and q.key == ns.me then me = q end end
    local info = ns.RaidPlan.RaidFromTitle(plan.title)
    local name = ns.RaidData.IconText(info) .. " " .. (info and info.name or plan.title) .. ns.GREY .. " " .. L.RAIDS_DISCORD_TAG .. "|r"
    local inText
    if sum.noComp then inText = ns.GREY .. L.RAIDS_DISCORD_NO_COMP .. "|r"
    else inText = ns.RaidPlan.PlacedText(plan) end
    local meText = ""
    if me then
        meText = StatusText(me.status == "in" and "in" or (me.status == "bench" and "bench" or (me.status == "signed" and "signed" or nil)))
        if me.group > 0 then meText = meText .. ns.GREY .. " " .. string.format(L.RAIDS_DISCORD_GROUP, me.group) .. "|r" end
    end
    local vals = { UI.DayText(plan.start), UI.TimeText(plan.start), ns.GOLD .. name .. "|r", plan.leader,
        inText, tostring(signed), tostring(bench), meText }
    for j, cell in ipairs(r.cells) do cell:SetText(vals[j]) end
    r.mine = me ~= nil and me.status ~= "away"
    r.edge:SetShown(r.mine)
    if r.mine then r.stripe:SetColorTexture(1, 0.82, 0.2, 0.13)
    else r.stripe:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0) end
    r:Show()
end

local function RefreshList(p)
    local b = p.list
    local preview = Preview()
    local list = preview and ns.RaidPreview.Raids() or ns.Raids.List()
    -- Discord's raids (dev builds with Teams on): in the same list, by start time.
    if not preview and ns.RaidTeams.On() then
        local merged = {}
        for _, it in ipairs(list) do merged[#merged + 1] = it end
        for _, plan in ipairs(ns.RaidPlan.All()) do
            if plan.source == "discord" then merged[#merged + 1] = { plan = plan, key = plan.id, at = plan.start } end
        end
        table.sort(merged, function(x, y) if x.at ~= y.at then return x.at < y.at end return x.key < y.key end)
        list = merged
    end
    b.title:SetText(string.format(L.RAIDS_ALL_TITLE, #list))
    b.preview:SetShown(preview)
    if preview then
        local dc = ns.Board and ns.Board.Discord and ns.Board.Discord()
        b.preview.ask:SetText(dc and L.RAIDS_PREVIEW_ASK or L.RAIDS_PREVIEW_ASK_NO_LINK)
        b.preview.discord:SetShown(dc ~= nil)
        if dc then b.preview.discord.SetValue(dc) end
    end
    local off = math.min(b.offset, math.max(0, #list - LIST_ROWS))
    b.offset = off
    b.empty:SetText(L.RAIDS_ALL_EMPTY)
    local discord = not preview and ns.RaidTeams.On()
    -- No list yet: Refresh only (nothing says Discord until a Discord raid is known, 9 Dec rule).
    b.read:SetShown(discord and (ns.RaidTeams.ReadInfo() ~= nil or ns.RaidTeams.refreshResult ~= nil)); b.refresh:SetShown(discord)
    if discord then
        b.read:SetText(UI.DiscordReadText())
        UI.DiscordRefreshUpdate(b.refresh)
    end
    b.empty:SetShown(#list == 0)
    for i, r in ipairs(b.rows) do
        local it = list[off + i]
        r.key = it and it.key
        r.discord = it and it.plan ~= nil
        if it and it.plan then
            DiscordRow(r, it.plan, i)
        elseif it then
            local e = it.e
            local c = ns.Raids.Counts(e, it.at)
            local size = ns.Raids.Size(e)
            local inText = c.total .. "/" .. size
            if c.total > size then inText = "|cffff6060" .. inText .. "|r" end
            local vals = { UI.DayText(it.at), UI.TimeText(it.at), ns.RaidData.IconText(ns.Raids.Info(e)) .. " " .. ns.GOLD .. ns.Raids.Name(e) .. "|r",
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
    d.title:SetText(ns.RaidData.IconText(R.Info(e), 20) .. " " .. ns.GOLD .. R.Name(e) .. "|r " .. ns.GREY .. "(" .. R.Size(e) .. ")|r")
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
    local example = e.preview == true                  -- the early look: nothing to join yet
    d.signup:SetEnabled(not example and s ~= "signed" and s ~= "in")
    d.bench:SetEnabled(not example and s ~= "bench")
    d.off:SetEnabled(not example and s ~= nil)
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
    local preview = Preview()
    local units = R.Units()
    local list = {}
    if preview then list = ns.RaidPreview.Group()
    elseif R.InGroup() then for k in pairs(units) do list[#list + 1] = k end end
    if not preview then table.sort(list) end
    local leader, gameLM, picked = R.Leader(), R.GameLootMaster(), R.PickedLootMaster()
    if preview then leader, gameLM, picked = list[1], list[2], nil end
    local role = preview and "member" or R.MyRollRole()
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
    if preview then return end                       -- the roll panel stays hidden (the notice is there)
    p.roll:Show()
    p.roll.Refresh(R.ROLL)
end

-- How a Loot entry's item looks: its name in rarity colour and its icon. The entry holds a game
-- link or a typed name. Rarity and icon come from the game's own item data; an item the game hasn't
-- loaded yet is asked for (ITEM_LOADED redraws the tab, UI/RaidStats.lua), and shows a question mark until then.
local function LootLook(item)
    if not item then return "?", NO_ICON end
    local name = ns.ClanRoll.ItemName(item)
    local id = tonumber(item:match("|Hitem:(%d+)") or "")
    if not id and C_Item and C_Item.GetItemInfoInstant then
        local ok, v = pcall(C_Item.GetItemInfoInstant, item)       -- a typed name the game knows
        id = ok and ns.Public(v, "number") or nil
    end
    local q, icon
    if id then
        if C_Item and C_Item.GetItemQualityByID then
            local ok, v = pcall(C_Item.GetItemQualityByID, id)
            q = ok and ns.Public(v, "number") or nil
        end
        if C_Item and C_Item.GetItemIconByID then
            local ok, v = pcall(C_Item.GetItemIconByID, id)
            icon = ok and ns.Public(v) or nil
        end
        if (not q or not icon) and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
    if not q and item:find("|Hitem:", 1, true) then q = ns.ItemQuality(item) end     -- the link's own colour
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    local hex = c and ns.Public(c.hex, "string")
    return hex and (hex .. name .. "|r") or name, icon or NO_ICON
end

local function RefreshLoot(p)
    local b = p.loot
    local all = Preview() and ns.RaidPreview.Loot() or ns.Raids.Loot()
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
            local itemText, icon = LootLook(e.item)
            r.icon:SetTexture(icon)
            local vals = { date("%d %b %H:%M", e.at or 0), itemText .. (e.msg and (ns.GREY .. "  " .. e.msg .. "|r") or ""),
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
    -- A Discord raid opened from the list (its key is "d:<id>"): its teams page.
    local dsel = listView and not form and p.teams ~= nil and type(p.sel) == "string" and p.sel:sub(1, 2) == "d:"
    local detail = listView and not form and p.sel ~= nil and not dsel and RefreshDetail(p)
    local preview = Preview()
    if preview then ns.RaidPreview.Seen() end
    p.post:SetShown(listView)
    p.post:SetEnabled(not preview and not ns.Calendar.Full() and not ns.RaidPlan.PostOff())
    p.youMark:SetShown(preview)
    p.list:SetShown(listView and not form and not detail and not dsel)
    p.detail:SetShown(detail and true or false)
    p.lineup:SetShown(detail and p.mode ~= "gather" or false)
    if not detail then p.gatherFrame:Hide() end
    p.formBox:SetShown(form)
    p.formHelp:SetShown(form)
    p.group:SetShown(view == "roll")
    p.roll:SetShown(view == "roll" and not preview)
    p.rollNote:SetShown(view == "roll" and preview)
    p.loot:SetShown(view == "loot")
    p.stats:SetShown(view == "stats")
    p.you:SetShown(view == "you")
    if p.teams then p.teams:SetShown(dsel) end
    p.barHint:SetText((view == "roll" and not preview) and L.RAIDS_ROLL_HINT or "")
    if form then p.RefreshForm()
    elseif dsel then p.teams.raidId = p.sel:sub(3); UI.RaidTeamsRefresh(p)
    elseif listView and not detail then RefreshList(p)
    elseif view == "roll" then RefreshRoll(p)
    elseif view == "loot" then RefreshLoot(p)
    elseif view == "stats" then UI.RaidStatsRefresh(p)
    elseif view == "you" then UI.RaidYouRefresh(p) end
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
    -- Raids are organised on Discord (RaidPlan.PostOff): no posting; the Raids tab opens on its list.
    UI.Open("raids")
    if thePage and not ns.RaidPlan.PostOff() then thePage.OpenForm(nil) end
end
