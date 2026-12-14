-- The Raids tab's Teams view: raids from Discord (Raid-Helper) through the YNM Raid Link app on a PC
-- (RaidTeams.lua has the rules). Fits the 736 x 372 page under the bar.
--   Top:   < Back (to the Raids list, where a Discord raid is opened: v.raidId), its day and time,
--          leader, channel, when it was read. The old < > raid arrows stay only for a page with no raidId.
--   Teams: a button per team (Team A, Team B, ..., Not placed) with how many are matched.
--   List:  two columns: group, Discord name, the guildie it matched (class colour, grey offline;
--          "?" = guessed from the name), spec, and a state (you, in group, invited; offline shows nothing).
--          Not in the guild (marked with Who is, or linked to someone who has left): the row stays,
--          tinted red, "Not in the guild" for the character, and the tooltip says so.
--          A click opens a menu: Invite (only for someone listed in the raid), Whisper, Who is this?
--          (the link box: the guild master and managers change it, everyone else sees it). Invite
--          next (listed only) / Make raid on the right.
--   No app yet: how to get it, in plain words.
local ADDON, ns = ...
local L = ns.L
local UI = ns.UI
local Text, Button, Row, Box = UI.Text, UI.Button, UI.Row, UI.Box

local PAGE_W, BAR_H, H = 736, 32, 372
local ROW_H, ROWS = 18, 14
local COL_W = 360
local MAX_TEAMS = 6
local COLS = { { "grp", 4, 20 }, { "discord", 26, 104 }, { "char", 132, 120 }, { "spec", 254, 64 }, { "state", 318, 40 } }
local GREEN, GREY, RED = "|cff40ff40", "|cff808080", "|cffff6060"

local T = function() return ns.RaidTeams end

local function Tip(owner, lines)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    for i, line in ipairs(lines) do
        if i == 1 then GameTooltip:AddLine(line) else GameTooltip:AddLine(line, 1, 1, 1, true) end
    end
    GameTooltip:Show()
end
local function NoTip() if GameTooltip then GameTooltip:Hide() end end

-- In the class colour of the person's spec (Raid-Helper's "class" is often Melee, Healer...).
local function ClassColoured(p, text)
    local token = ns.RaidPlan.ClassRole(p.class, p.spec, p.role)
    return "|c" .. ns.ClassHex(token ~= "" and token or p.class:upper()) .. text .. "|r"
end

local STATE_TEXT = {
    me = GREEN .. L.RTEAMS_STATE_ME .. "|r", group = GREEN .. L.RTEAMS_STATE_GROUP .. "|r",
    invited = "|cffe6c35c" .. L.RTEAMS_STATE_INVITED .. "|r",   -- offline: no word (the name is grey)
}

-- Ready for the raid (Raids.StatusFor, from the guildie's own addon): a short mark after their
-- character (orange k/n = saved, bosses down; the amulet icon, or a red ! without it, where the raid
-- needs one) and tooltip lines. Unknown (no addon, not heard yet): no mark, the tooltip says so.
local AMULET
local function AmuletIcon()
    if AMULET == nil then
        local ok, icon = pcall(C_Item.GetItemIconByID, ns.Raids.AMULET)
        AMULET = (ok and icon) and ("|T" .. icon .. ":12:12|t") or false
    end
    return AMULET or ""
end
local function Ready(key, info)
    local st = key and ns.Raids.StatusFor(key, info and info.code)
    if not st then return "", { GREY .. L.RAIDS_READY_UNKNOWN .. "|r" } end
    local mark, tip = {}, {}
    if info and info.needs then
        mark[#mark + 1] = st.has and AmuletIcon() or "|cffff6060!|r"
        tip[#tip + 1] = st.has and L.RAIDS_AMULET_YES or ("|cffff6060" .. L.RAIDS_AMULET_NO .. "|r")
    end
    if st.lock then
        mark[#mark + 1] = "|cffff9060" .. st.lock.k .. "/" .. st.lock.n .. "|r"
        tip[#tip + 1] = string.format(L.RAIDS_SAVED_TIP, st.lock.k, st.lock.n, math.floor(math.max(0, st.lock.r - GetServerTime()) / 3600))
    else
        tip[#tip + 1] = L.RAIDS_NOT_SAVED
    end
    return table.concat(mark, " "), tip
end

---------------------------------------------------------------------------------------------------
-- Build

local function BuildLinkBox(v)
    local lb = Box(v, PAGE_W - 250, -96, 244, 260)
    lb:SetFrameLevel((v:GetFrameLevel() or 1) + 20)
    lb:SetBackdropColor(0, 0, 0, 0.97)
    lb:EnableMouse(true)
    lb:Hide()
    v.linkBox = lb
    lb.title = Text(lb, "", "GameFontNormal", 10, -8, 196)
    lb.close = Button(lb, "x", 22, 244 - 28, -4, function() lb:Hide() end, 20)
    lb.typeLabel = Text(lb, L.RTEAMS_LINK_TYPE, "GameFontHighlightSmall", 10, -28, 224)
    -- Only the guild master and managers change it: everyone else sees who it is and why not.
    lb.readOnly = Text(lb, "", "GameFontHighlightSmall", 10, -30, 224)
    lb.readOnly:SetWordWrap(true)
    local eb = CreateFrame("EditBox", nil, lb, "InputBoxTemplate")
    eb:SetSize(214, 20)
    eb:SetPoint("TOPLEFT", 16, -44)
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(40)
    eb:SetScript("OnTextChanged", function() v.RefreshLink() end)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); lb:Hide() end)
    lb.edit = eb
    lb.rows = {}
    for i = 1, 8 do
        local r = Row(lb, 8, -68 - (i - 1) * ROW_H, 228, ROW_H - 1)
        r.text = Text(r, "", "GameFontHighlightSmall", 6, -3, 216)
        r:SetScript("OnClick", function(self)
            if self.key and lb.person then T().Link(lb.person.uid, self.key) end
            lb:Hide()
        end)
        lb.rows[i] = r
    end
    lb.none = Text(lb, "", "GameFontDisableSmall", 10, -72, 224)
    lb.notGuildie = Button(lb, L.RTEAMS_LINK_NONE, 112, 8, -228, function()
        if lb.person then T().Link(lb.person.uid, false) end
        lb:Hide()
    end, 22)
    lb.forget = Button(lb, L.RTEAMS_LINK_FORGET, 112, 124, -228, function()
        if lb.person then T().Link(lb.person.uid, nil) end
        lb:Hide()
    end, 22)
    lb:SetScript("OnHide", function() lb.person = nil; eb:ClearFocus() end)
end

function UI.RaidTeamsBuild(p)
    local v = Box(p, 0, -BAR_H, PAGE_W, H)
    p.teams = v
    v.offset = 0
    v.prev = Button(v, "<", 24, 8, -6, function() v.raid = (v.raid or 1) - 1; v.team, v.offset = 1, 0; UI.Dirty() end, 20)
    v.next = Button(v, ">", 24, 34, -6, function() v.raid = (v.raid or 1) + 1; v.team, v.offset = 1, 0; UI.Dirty() end, 20)
    v.back = Button(v, "< " .. L.BACK, 56, 8, -6, function()
        p.sel, v.raidId, v.team, v.offset = nil, nil, 1, 0
        v.linkBox:Hide(); v.menu:Hide()
        UI.Dirty()
    end, 20)
    v.back:Hide()
    v.title = Text(v, "", "GameFontNormalLarge", 70, -8, 340)
    v.read = Text(v, "", "GameFontNormalSmall", PAGE_W - 340, -10, 234, "RIGHT")
    v.refresh = UI.DiscordRefreshButton(v, PAGE_W - 102, -6)
    v.info = Text(v, "", "GameFontHighlightSmall", 10, -40, PAGE_W - 20)   -- below the title's icon

    v.teamBtns = {}
    for i = 1, MAX_TEAMS do
        local b = Button(v, "", 104, 8 + (i - 1) * 108, -52, function() v.team, v.offset = i, 0; v.linkBox:Hide(); v.menu:Hide(); UI.Dirty() end, 22)
        b.sel = b:CreateTexture(nil, "OVERLAY")
        b.sel:SetColorTexture(1, 0.82, 0, 1)
        b.sel:SetPoint("BOTTOMLEFT", 6, 2)
        b.sel:SetPoint("BOTTOMRIGHT", -6, 2)
        b.sel:SetHeight(2)
        b.sel:Hide()
        v.teamBtns[i] = b
    end
    -- Description (Zacslip, 13 Dec: the card cuts it short, so the raid's page shows it whole): a
    -- button after the team buttons; picked, the description takes the list's place.
    v.aboutBtn = Button(v, L.RTEAMS_ABOUT, 104, 8, -52, function() v.team, v.offset = "about", 0; v.linkBox:Hide(); v.menu:Hide(); UI.Dirty() end, 22)
    v.aboutBtn.sel = v.aboutBtn:CreateTexture(nil, "OVERLAY")
    v.aboutBtn.sel:SetColorTexture(1, 0.82, 0, 1)
    v.aboutBtn.sel:SetPoint("BOTTOMLEFT", 6, 2)
    v.aboutBtn.sel:SetPoint("BOTTOMRIGHT", -6, 2)
    v.aboutBtn.sel:SetHeight(2)
    v.aboutBtn.sel:Hide()
    v.aboutBtn:Hide()
    v.about = Box(v, 6, -80, PAGE_W - 12, H - 104)
    v.about.text = Text(v.about, "", "GameFontHighlight", 14, -12, PAGE_W - 40)
    v.about.text:SetWordWrap(true)
    v.about.text:SetHeight(H - 128)
    v.about.text:SetJustifyV("TOP")
    v.about:Hide()
    v.invite = Button(v, L.RTEAMS_INVITE_NEXT, 104, PAGE_W - 220, -52, function()
        local team = v.shownTeam
        if team then T().InviteNext(team) end
        UI.Dirty()
    end, 22)
    if v.invite.SetMotionScriptsWhileDisabled then v.invite:SetMotionScriptsWhileDisabled(true) end
    v.invite:SetScript("OnEnter", function(self)
        local lines = { L.RTEAMS_INVITE_NEXT, L.RTEAMS_INVITE_TIP }
        -- Greyed: say why (the raid leader saw it grey after 6 invites, 10 Dec).
        if not self:IsEnabled() and v.shownTeam then
            local c = T().Why(v.shownTeam)
            lines[#lines + 1] = "|cffe6c35c" .. L.RTEAMS_INVITE_NONE .. "|r"
            if c.unlinked > 0 then lines[#lines + 1] = string.format(L.RTEAMS_WHY_UNLINKED, c.unlinked) end
            if c.offline > 0 then lines[#lines + 1] = string.format(L.RTEAMS_WHY_OFFLINE, c.offline) end
            if c.invited > 0 then lines[#lines + 1] = string.format(L.RTEAMS_WHY_INVITED, c.invited) end
            if c.gone > 0 then lines[#lines + 1] = string.format(L.RTEAMS_WHY_GONE, c.gone) end
        end
        -- A full party (5) can't take more: it has to be a raid first.
        local n = GetNumGroupMembers and GetNumGroupMembers() or 0
        if n >= 5 and not (IsInRaid and IsInRaid()) then lines[#lines + 1] = "|cffff6060" .. L.RTEAMS_PARTY_FULL .. "|r" end
        Tip(self, lines)
    end)
    v.invite:SetScript("OnLeave", NoTip)
    v.makeRaid = Button(v, L.MAKE_RAID, 104, PAGE_W - 112, -52, function()
        ns.Gather.MakeRaid()
        UI.Dirty()
    end, 22)

    local heads = { L.RTEAMS_COL_GRP, L.RTEAMS_COL_DISCORD, L.RTEAMS_COL_CHAR, L.RTEAMS_COL_SPEC, "" }
    v.heads = {}
    for c = 0, 1 do
        for j, col in ipairs(COLS) do
            v.heads[#v.heads + 1] = Text(v, ns.GOLD .. heads[j] .. "|r", "GameFontNormalSmall", 8 + c * (COL_W + 8) + col[2], -80, col[3])
        end
    end
    local line = v:CreateTexture(nil, "ARTWORK")
    v.heads[#v.heads + 1] = line
    line:SetColorTexture(0.9, 0.76, 0.36, 0.5)
    line:SetPoint("TOPLEFT", 6, -94)
    line:SetSize(PAGE_W - 12, 1)

    v.rows = {}
    for i = 1, ROWS * 2 do
        local c = (i > ROWS) and 1 or 0
        local y = -98 - ((i - 1) % ROWS) * ROW_H
        local r = Row(v, 6 + c * (COL_W + 8), y, COL_W, ROW_H - 1)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.cells = {}
        for j, col in ipairs(COLS) do r.cells[j] = Text(r, "", "GameFontHighlightSmall", col[2], -3, col[3]) end
        r.gone = r:CreateTexture(nil, "BACKGROUND", nil, 1)
        r.gone:SetAllPoints()
        r.gone:SetColorTexture(0.6, 0.08, 0.08, 0.35)
        r.gone:Hide()
        -- Left or right click: the menu (Invite, Whisper, Who is). Clicking a name never invites anyone
        -- by itself (Zacslip, 9 Dec: names clicked to look invited people), and Who is opens only
        -- when picked (it popping up on every click was annoying).
        r:SetScript("OnClick", function(self)
            if not self.person then return end
            v.OpenMenu(self)
        end)
        r:SetScript("OnEnter", function(self)
            self.hl:Show()
            if self.tip then Tip(self, self.tip) end
        end)
        r:SetScript("OnLeave", function(self) self.hl:Hide(); NoTip() end)
        v.rows[i] = r
    end
    v.hint = Text(v, "|cffd8d8d8" .. L.RTEAMS_HINT .. "|r", "GameFontNormalSmall", 10, -H + 18, PAGE_W - 20)
    v.empty = Text(v, "", "GameFontHighlight", 24, -60, PAGE_W - 48)
    v.empty:SetWordWrap(true)
    v.empty:SetHeight(200)
    v.empty:SetJustifyV("TOP")
    v:EnableMouseWheel(true)
    v:SetScript("OnMouseWheel", function(_, d) v.offset = math.max(0, v.offset - d * 2); UI.Dirty() end)
    BuildLinkBox(v)
    v.menu = UI.PickMenu(v, 150, 4)

    -- The right-click menu: Invite and Whisper only where they can work (a guildie matched to this
    -- name; Invite also online and not in my group yet), else greyed; Who is always.
    function v.OpenMenu(row)
        v.linkBox:Hide()
        local pp, key = row.person, row.key
        local m = key and ns.Guild.Get(key)
        local canInvite = m ~= nil and row.state == "online" and T().Listed(v.shownRaid)
        local canWhisper = m ~= nil and m.online and key ~= ns.me
        local items, acts = {}, {}
        local function Add(label, ok, act)
            items[#items + 1] = ok and label or (GREY .. label .. "|r")
            acts[#acts + 1] = ok and act or false
        end
        Add(L.INVITE, canInvite, function() T().Invite(key); UI.Dirty() end)
        Add(L.WHISPER, canWhisper, function() ns.Whisper.Open(m) end)
        Add(L.RTEAMS_MENU_WHO, true, function() v.OpenLink(row, pp) end)
        v.menu.Open(row, items, function(i)
            if acts[i] then acts[i]() end
        end)
    end

    function v.OpenLink(row, person)
        local lb = v.linkBox
        lb.person = person
        lb.title:SetText(string.format(L.RTEAMS_LINK_TITLE, person.name))
        local key, how = T().Match(person)
        local can = T().CanLink()
        lb.typeLabel:SetShown(can); lb.edit:SetShown(can); lb.notGuildie:SetShown(can); lb.forget:SetShown(can)
        lb.readOnly:SetShown(not can)
        if not can then
            local now
            if key then now = string.format(how == "link" and L.RTEAMS_TIP_LINKED or L.RTEAMS_LINK_GUESS_RO, key)
            else now = how == "none" and L.RTEAMS_TIP_NONE or L.RTEAMS_TIP_UNMATCHED end
            lb.readOnly:SetText(now .. "\n\n" .. L.RTEAMS_LINK_READONLY)
        end
        lb.edit:SetText(key or "")
        lb:Show()
        if can then lb.edit:SetFocus() end
        v.RefreshLink()
    end
    function v.RefreshLink()
        local lb = v.linkBox
        if not lb:IsShown() then return end
        local found = T().CanLink() and T().Find(lb.edit:GetText(), #lb.rows) or {}
        for i, r in ipairs(lb.rows) do
            local m = found[i]
            r.key = m and m.name
            r.text:SetText(m and UI.Name(m, true) or "")
            r:SetShown(m ~= nil)
        end
        lb.none:SetText((#found == 0 and T().CanLink()) and L.RTEAMS_LINK_EMPTY or "")
    end
end

---------------------------------------------------------------------------------------------------
-- Refresh

-- The Discord list's age and Refresh, on the Raids list and the Teams page (Zacslip, 10 Dec).
-- The line: "Discord: read Today 9:17am (2 h ago)", orange once 6 h old; for a few seconds after a
-- Refresh, what came of it. The button: Refresh (asks the guild), or Reload to share where the Raid
-- Link app is installed (its Data.lua is only read at log-in or /reload).
local OLD_AFTER, RESULT_FOR = 6 * 3600, 20
local function ShortAgo(at)
    local mins = math.max(0, math.floor((GetServerTime() - at) / 60))
    if mins < 60 then return string.format(L.RAIDS_AGO_MINS, mins) end
    if mins < 48 * 60 then return string.format(L.RAIDS_AGO_HOURS, math.floor(mins / 60)) end
    return string.format(L.RAIDS_AGO_DAYS, math.floor(mins / 1440))
end
local resultAt, resultSeen
function UI.DiscordReadText()
    local res = T().refreshResult
    if res ~= resultSeen then
        resultSeen, resultAt = res, GetTime()
        C_Timer.After(RESULT_FOR + 0.1, function() UI.Dirty() end)       -- back to the read time
    end
    if res == "asking" then return "|cffe6c35c" .. L.RAIDS_REFRESH_ASKING .. "|r" end
    if res and resultAt and GetTime() - resultAt < RESULT_FOR then
        return res == "newer" and (GREEN .. L.RAIDS_REFRESH_NEWER .. "|r") or ("|cffe6c35c" .. L.RAIDS_REFRESH_NONE .. "|r")
    end
    local at = T().ReadInfo()
    if not at then return GREY .. L.RAIDS_READ_NONE .. "|r" end
    -- Short to fit beside the warning: "10:15am" today, else "Wed 10:15am" (the hover has the full date).
    local day = UI.DayText(at) == L.TODAY and "" or (date("%a", at) .. " ")
    local text = string.format(L.RAIDS_READ, day .. UI.TimeText(at), ShortAgo(at))
    return (GetServerTime() - at > OLD_AFTER and "|cffff9040" or "|cffd8d8d8") .. text .. "|r"
end
local function RefreshTip()
    local at, by = T().ReadInfo()
    local lines = { T().HasApp() and L.RAIDS_SHARE_RELOAD or L.RAIDS_REFRESH }
    if at then lines[#lines + 1] = string.format(L.RAIDS_READ_TIP, UI.DayText(at) .. " " .. UI.TimeText(at), by or "?") end
    lines[#lines + 1] = T().HasApp() and L.RAIDS_SHARE_RELOAD_TIP or L.RAIDS_REFRESH_TIP
    if not T().HasApp() and not T().CanRefresh() then lines[#lines + 1] = GREY .. L.RAIDS_REFRESH_WAIT .. "|r" end
    return lines
end
function UI.DiscordRefreshButton(parent, x, y)
    local b = Button(parent, L.RAIDS_REFRESH, 96, x, y, function()
        if T().HasApp() then ReloadUI() return end
        if T().Refresh() then C_Timer.After(T().REFRESH_GAP + 0.1, function() UI.Dirty() end) end
        UI.Dirty()
    end, 20)
    if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
    b:SetScript("OnEnter", function(self) Tip(self, RefreshTip()) end)
    b:SetScript("OnLeave", NoTip)
    return b
end
function UI.DiscordRefreshUpdate(b)
    local app = T().HasApp()
    b:SetText(app and L.RAIDS_SHARE_RELOAD or L.RAIDS_REFRESH)
    b:SetEnabled(app or (IsInGuild() and T().CanRefresh()))
end

local function ShowEmpty(v, text)
    v.empty:SetText(text)
    v.empty:Show()
    for _, b in ipairs(v.teamBtns) do b:Hide() end
    for _, r in ipairs(v.rows) do r:Hide() end
    v.aboutBtn:Hide(); v.about:Hide()
    v.prev:Hide(); v.next:Hide(); v.invite:Hide(); v.makeRaid:Hide(); v.hint:Hide()
    v.back:SetShown(v.raidId ~= nil)
    v.title:SetText(L.RTEAMS_TITLE)
    v.info:SetText("")
    v.read:SetText("")
    v.shownTeam = nil
end

function UI.RaidTeamsRefresh(p)
    local v = p.teams
    local list = T().Raids()
    local problem = T().LinkProblem()
    if #list == 0 then
        ShowEmpty(v, problem == "addon" and L.RTEAMS_LINK_ADDON_OLD or problem == "app" and L.RTEAMS_LINK_APP_OLD
            or T().HasApp() and L.RTEAMS_EMPTY_NO_RAIDS or L.RTEAMS_EMPTY_NO_APP)
        return
    end
    v.empty:Hide()
    v.hint:Show()
    -- Opened from the Raids list: that raid (it may have gone since: back to the list).
    if v.raidId then
        local found
        for i, it in ipairs(list) do if it.id == v.raidId then found = i end end
        if not found then ShowEmpty(v, L.RTEAMS_GONE); return end
        if v.shownId ~= v.raidId then v.team, v.offset = 1, 0 end
        v.raid = found
    end
    v.shownId = v.raidId
    v.raid = v.raid or T().NextIndex() or 1
    v.raid = math.max(1, math.min(v.raid, #list))
    local r = list[v.raid]
    v.back:SetShown(v.raidId ~= nil)
    v.prev:SetShown(#list > 1 and not v.raidId); v.next:SetShown(#list > 1 and not v.raidId)
    v.prev:SetEnabled(v.raid > 1); v.next:SetEnabled(v.raid < #list)
    v.title:SetText(ns.RaidData.IconText(ns.RaidPlan.RaidOf(r), 20) .. " " .. r.title)
    local when = r.start > 0 and (UI.DayText(r.start) .. ", " .. UI.TimeText(r.start)) or ""
    local parts = { when }
    if r.leader ~= "" then parts[#parts + 1] = string.format(L.RTEAMS_LEADER, r.leader) end
    if r.channel ~= "" then parts[#parts + 1] = r.channel end
    parts[#parts + 1] = string.format(L.RTEAMS_SIGNED, #r.signups - T().Away(r), T().Away(r))
    if not r.hasComp then parts[#parts + 1] = "|cffe6c35c" .. L.RTEAMS_NO_COMP .. "|r" end
    v.info:SetText(table.concat(parts, "   "))
    v.read:SetText(UI.DiscordReadText())
    UI.DiscordRefreshUpdate(v.refresh)

    local teams = T().Teams(r)
    local desc = r.desc or ""
    local about = v.team == "about" and desc ~= ""
    if not about then v.team = math.max(1, math.min(tonumber(v.team) or 1, math.max(1, #teams))) end
    for i, b in ipairs(v.teamBtns) do
        local t = teams[i]
        b:SetShown(t ~= nil)
        if t then
            local c = T().Counts(t)
            b:SetText(t.rest and string.format("%s (%d)", t.label, c.total) or string.format("%s %d/%d", t.label, c.group, c.total))
            if i == v.team then b:LockHighlight(); b.sel:Show() else b:UnlockHighlight(); b.sel:Hide() end
        end
    end
    local shownTeams = math.min(#teams, MAX_TEAMS)
    v.aboutBtn:SetShown(desc ~= "")
    v.aboutBtn:ClearAllPoints()
    v.aboutBtn:SetPoint("TOPLEFT", 8 + shownTeams * 108, -52)
    if about then v.aboutBtn:LockHighlight(); v.aboutBtn.sel:Show() else v.aboutBtn:UnlockHighlight(); v.aboutBtn.sel:Hide() end
    v.about:SetShown(about)
    v.about.text:SetText(about and desc or "")
    for _, h in ipairs(v.heads) do h:SetShown(not about) end
    v.hint:SetShown(not about)
    local team = not about and teams[v.team] or nil
    v.shownTeam = team
    v.shownRaid = r
    local nextKey = team and T().Next(team)
    v.invite:SetShown(team ~= nil and T().Listed(r))
    v.invite:SetEnabled(nextKey ~= nil)
    v.makeRaid:SetShown(ns.Gather.CanMakeRaid())

    local people = (team and team.people) or {}
    local maxOff = math.max(0, #people - ROWS * 2)
    v.offset = math.min(v.offset, maxOff)
    local inGroup = ns.Gather.GroupKeys()
    local info = ns.RaidPlan.RaidOf(r)
    for i, row in ipairs(v.rows) do
        local pp = people[i + v.offset]
        row.person = pp
        row:SetShown(pp ~= nil)
        if pp then
            local key, how = T().Match(pp)
            local m = key and ns.Guild.Get(key)
            local state = T().State(key, inGroup)
            local gone, goneKey = T().Gone(pp)
            row.key, row.state = key, state
            row.gone:SetShown(gone ~= nil)
            row.cells[1]:SetText(pp.group and tostring(pp.group) or "")
            row.cells[2]:SetText(gone and (RED .. pp.name .. "|r") or ClassColoured(pp, pp.name))
            local char
            if gone then
                char = RED .. L.RTEAMS_GONE_CHAR .. "|r"
            elseif m then
                char = UI.Name(m, true) .. (how == "name" and (GREY .. " ?|r") or "")
            elseif key then
                char = GREY .. key .. "|r"
            else
                char = "|cffff6060" .. L.RTEAMS_UNMATCHED .. "|r"
            end
            local mark, readyTip = "", nil
            if key then mark, readyTip = Ready(key, info) end
            if gone then mark = "" end
            row.cells[3]:SetText(mark ~= "" and (char .. " " .. mark) or char)
            row.cells[4]:SetText(ClassColoured(pp, pp.spec ~= "" and pp.spec or pp.class))
            row.cells[5]:SetText(STATE_TEXT[state] or "")
            local tip = { pp.name }
            if gone then
                tip[#tip + 1] = RED .. L.RTEAMS_GONE_TIP .. "|r"
                tip[#tip + 1] = gone == "left" and string.format(L.RTEAMS_GONE_LEFT, goneKey) or L.RTEAMS_TIP_NONE
                readyTip = nil
            elseif m then
                tip[#tip + 1] = string.format(how == "link" and L.RTEAMS_TIP_LINKED or L.RTEAMS_TIP_GUESSED, m.name)
            else
                tip[#tip + 1] = how == "none" and L.RTEAMS_TIP_NONE or L.RTEAMS_TIP_UNMATCHED
            end
            for _, line in ipairs(readyTip or {}) do tip[#tip + 1] = line end
            tip[#tip + 1] = L.RTEAMS_TIP_LINK
            row.tip = tip
        end
    end
    v.RefreshLink()
end

ns.Listen("RAID_TEAMS", function() if UI.Showing("raids") then UI.Dirty() end end)
ns.Listen("ROSTER", function() if UI.Showing("raids") and ns.settings.raidView == "teams" then UI.Dirty() end end)
