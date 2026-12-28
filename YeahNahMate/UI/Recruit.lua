-- The addon recruiting drawer (Phase 13; data in Recruit.lua): a handshake tab on the main window's RIGHT
-- edge, up by the version number, in the style of our tab on the game's guild window (UI/GuildButton.lua),
-- with a gold "!" until I've said who got me onto the addon. Clicking it slides a panel out to the right,
-- from under the window; again slides it shut.
-- (A Guild recruiting tab above it was planned and dropped, 21 Nov; the page code still allows a second.)
--
-- Addon recruiting: who got me onto it (the question until answered, then a short note), the guildies
-- online without the addon (Share), and the leaderboard (All time / This month). Everything under the
-- top part moves up once I've answered, so there's no gap. The guild master and managers right-click a
-- leaderboard row to take a wrong claim off it.
local ADDON, ns = ...
local L = ns.L
local UI = ns.UI

local WIDTH = 280
local SPEED = WIDTH / 0.18      -- open or shut in about a fifth of a second
local TUCK = 3                  -- tucks under the window's border
local TOP = -26                 -- level with the top of the banner
local PANEL_H = 514             -- the window's 552, less TOP and the bottom gap (12)
local PAD = 14
local HANDSHAKE = "Interface\\Icons\\Achievement_Reputation_01"     -- picked in game, 21 Nov
local SHARE_ROWS, BOARD_MAX, PICK_ROWS = 6, 10, 19
local ROW_H = 17
local BODY_ANSWERED, BODY_CAN_FIX, BODY_ASKING = -82, -100, -150   -- where Share starts: under my note,
                                                                   -- its "wrong person" link, or the question

local holder, panel, tabs
local open = false              -- starts shut each login
local page = "addon"            -- the only page (see the top)
local period = "all"
local shareOffset, pickOffset = 0, 0
local pick                      -- the name I just chose, waiting for Yes: { name, fromList, at }
local CONFIRM_WAIT = 0.4        -- Yes ignores clicks this soon, so a double-click on a name can't confirm it

local function Backdrop(f, edge, alpha)
    if not f.SetBackdrop then return end
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = edge, insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    -- Solid, so the game's quest list or anything else behind doesn't show through.
    f:SetBackdropColor(0.05, 0.05, 0.06, alpha or 1)
    f:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
end

local function Tip(f, lines)
    f:SetScript("OnEnter", function(self)
        if self.hl then self.hl:Show() end
        local l = lines
        if type(lines) == "function" then l = lines(self) end
        if type(l) ~= "table" or #l == 0 then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(l[1], 1, 0.82, 0)
        for i = 2, #l do GameTooltip:AddLine(l[i], 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function(self)
        if self.hl then self.hl:Hide() end
        GameTooltip:Hide()
    end)
end

local function Wrapped(parent, text, font, x, y, w, h)
    local fs = UI.Text(parent, text, font, x, y, w)
    fs:SetWordWrap(true)
    fs:SetHeight(h)
    fs:SetJustifyV("TOP")
    return fs
end

local function Coloured(name)
    local m = ns.Guild.Get(name)
    if m and m.class then return "|c" .. ns.ClassHex(m.class) .. name .. "|r" end
    return name
end

local function Short(name) return name and (name:match("^%S+") or name) or "?" end

local function Step(self, elapsed)
    local w = self.shown + (open and 1 or -1) * SPEED * elapsed
    if w >= WIDTH then w = WIDTH elseif w <= 1 then w = 1 end
    self.shown = w
    self:SetWidth(w)
    panel:SetShown(w > 1)
    if (open and w >= WIDTH) or (not open and w <= 1) then self:SetScript("OnUpdate", nil) end
end

local function ShowPage()
    panel.addon:SetShown(page == "addon")
    -- The open page's tab glows (as on hover). A "checked" overlay washed the icon out to blank.
    for key, t in pairs(tabs) do
        t.sel = open and key == page
        if t.sel then t:LockHighlight() else t:UnlockHighlight() end
    end
end

-- Open or shut the drawer. which = a page ("addon", the only one) picks it (and a click on the page already
-- open shuts it); state = true / false forces it.
function UI.ToggleRecruit(state, which)
    if not holder then return end
    if which and which ~= page then
        page, open = which, true
    elseif state == nil then
        open = not open
    else
        open = state and true or false
    end
    holder:SetScript("OnUpdate", Step)
    ShowPage()
    if open then UI.RecruitRefresh() end
end

function UI.RecruitOpen() return open end
function UI.RecruitPage() return page end

---------------------------------------------------------------------------------------------------
-- Refresh (the addon page)

local function RefreshTabs()
    if not tabs then return end
    tabs.addon.bang:SetShown(ns.Recruit.NeedsAnswer())
end

-- Where Share starts: asking (or correcting), answered with the link, or answered.
local function BodyTop()
    local R = ns.Recruit
    if not R.MyClaim() or R.Fixing() then return BODY_ASKING end
    return R.CanFix() and BODY_CAN_FIX or BODY_ANSWERED
end

local function RefreshMine()
    local R = ns.Recruit
    local p = panel.addon
    local c = R.MyClaim()
    local isFix = R.Fixing()
    local asking = c == nil or isFix
    p.question:SetShown(asking)
    p.answer:SetShown(not asking)
    p.fix:SetShown(not asking and R.CanFix())
    local top = BodyTop()
    p.body.top = top
    p.body:ClearAllPoints()
    p.body:SetPoint("TOPLEFT", 0, top)
    p.body:SetPoint("RIGHT")
    p.body:SetHeight(PANEL_H + top)
    if not asking then
        pick = nil
        if c.by == "" then p.answer:SetText(L.RECRUIT_SKIPPED)
        else p.answer:SetText(string.format(L.RECRUIT_YOU_SAID, Coloured(c.by))) end
        return
    end
    local q = p.question
    if pick and not R.CanPick(pick.name) then pick = nil end
    q.confirm:SetShown(pick ~= nil)
    if pick then
        q.confirm.text:SetText(string.format(L.RECRUIT_CONFIRM_TEXT, Coloured(pick.name)))
        q.confirm.note:SetText(isFix and L.RECRUIT_CONFIRM_LAST or L.RECRUIT_CONFIRM_ONCE)
    end
    q.title:SetText(ns.GOLD .. (isFix and L.RECRUIT_FIX_QUESTION or L.RECRUIT_QUESTION) .. "|r")
    q.once:SetText(isFix and L.RECRUIT_FIX_ONCE or L.RECRUIT_ONCE)
    q.keep:SetShown(isFix)
    q.skip:SetShown(not isFix)      -- a correction needs a name
    local picks = {}
    for _, s in ipairs(R.SharedWithMe()) do
        if R.CanPick(s.name) then picks[#picks + 1] = s end
    end
    for i, b in ipairs(q.suggest) do
        local s = picks[i]
        b.name = s and s.name
        b:SetShown(s ~= nil)
        if s then b:SetText(Short(s.name)) end
    end
    q.none:SetShown(#picks == 0)
end

local function RefreshShare()
    local p = panel.addon
    local list = ns.Recruit.Candidates()
    local maxOff = math.max(0, #list - SHARE_ROWS)
    if shareOffset > maxOff then shareOffset = maxOff end
    for i, r in ipairs(p.shareRows) do
        local c = list[i + shareOffset]
        r.c = c
        r:SetShown(c ~= nil)
        if c then
            r.name:SetText(Coloured(c.name) .. ns.GREY .. "  " .. (c.level or "") .. "|r")
            r.share:SetEnabled(ns.Recruit.CanShareTo(c.name))
            r.share:SetText(c.shared and L.RECRUIT_SHARED or L.RECRUIT_SHARE)
        end
    end
    p.shareEmpty:SetShown(#list == 0)
    p.shareMore:SetText(#list > SHARE_ROWS and string.format(L.RECRUIT_MORE, shareOffset + 1,
        math.min(#list, shareOffset + SHARE_ROWS), #list) or "")
end

-- How many leaderboard rows fit under the body's top (fewer while the question shows).
local function BoardRowsThatFit()
    local p = panel.addon
    local top = BodyTop() + p.boardTop
    return math.max(3, math.min(BOARD_MAX, math.floor((PANEL_H + top - 26) / ROW_H)))
end

local function RefreshBoard()
    local p = panel and panel.addon
    if not p or not p.boardRows then return end     -- still being built
    local R = ns.Recruit
    local list = R.Leaderboard(period)
    local me = ns.Alts.Person(ns.me)
    local fit = BoardRowsThatFit()
    for i, r in ipairs(p.boardRows) do
        local e = i <= fit and list[i] or nil
        r.e = e
        r:SetShown(e ~= nil)
        if e then
            r.place:SetText(i .. ".")
            r.name:SetText(e.name == me and (ns.GOLD .. Short(e.name) .. "|r") or Coloured(e.name))
            r.count:SetText(tostring(e.n))
        end
    end
    p.boardEmpty:SetShown(#list == 0)
    p.boardEmpty:SetText(period == "month" and L.RECRUIT_BOARD_EMPTY_MONTH or L.RECRUIT_BOARD_EMPTY)
    p.myPlace:ClearAllPoints()
    p.myPlace:SetPoint("TOPLEFT", PAD, p.boardTop - 50 - math.min(fit, math.max(#list, 1)) * ROW_H - 4)
    local place, n = R.MyPlace(period)
    if place and place > fit then p.myPlace:SetText(string.format(L.RECRUIT_MY_PLACE, place, n))
    elseif not place and #list > 0 then p.myPlace:SetText(L.RECRUIT_NOT_YET)
    else p.myPlace:SetText("") end
end

local function RefreshPick()
    local pk = panel.addon.picker
    if not pk:IsShown() then return end
    local query = pk.search:GetText() or ""
    pk.hint:SetShown(query == "" and not pk.search:HasFocus())
    local list = ns.Recruit.PickList(query)
    local maxOff = math.max(0, #list - PICK_ROWS)
    if pickOffset > maxOff then pickOffset = maxOff end
    for i, r in ipairs(pk.rows) do
        local e = list[i + pickOffset]
        r.who = e and e.name
        r:SetShown(e ~= nil)
        if e then
            r.text:SetText(Coloured(e.name))
            r.state:SetText(e.online and "" or L.RECRUIT_PICK_OFFLINE)
        end
    end
    pk.empty:SetShown(#list == 0)
    pk.more:SetText(#list > PICK_ROWS and string.format(L.RECRUIT_MORE, pickOffset + 1,
        math.min(#list, pickOffset + PICK_ROWS), #list) or "")
end

function UI.RecruitRefresh()
    RefreshTabs()
    if not panel or not open or page ~= "addon" then return end
    RefreshMine()
    RefreshShare()
    RefreshBoard()
    RefreshPick()
end

for _, e in ipairs({ "RECRUIT", "USERS", "ROSTER", "LOGIN" }) do
    ns.Listen(e, function() ns.Safe(UI.RecruitRefresh) end)
end

---------------------------------------------------------------------------------------------------
-- Build

local function Answer(by)
    pick = nil
    if ns.Recruit.Claim(by) then panel.addon.picker:Hide() end
    UI.RecruitRefresh()
end

-- A name was chosen: ask first, because it's easy to click the wrong row while scrolling.
local function AskPick(name, fromList)
    pick = { name = name, fromList = fromList, at = GetTime() }
    panel.addon.picker:Hide()
    UI.RecruitRefresh()
end

local function PageHead(p, icon, title, sub)
    local t = p:CreateTexture(nil, "ARTWORK")
    t:SetTexture(icon)
    t:SetSize(24, 24)
    t:SetPoint("TOPLEFT", PAD, -12)
    p.title = UI.Text(p, title, "GameFontNormal", PAD + 30, -12)
    p.sub = UI.Text(p, sub, "GameFontDisableSmall", PAD + 30, -28, WIDTH - PAD * 2 - 30)
    return t
end

-- Text you can click, like a link: underlined while the mouse is on it.
local function TextLink(parent, text, x, y, w, onClick, justify)
    local b = CreateFrame("Button", nil, parent)
    b:SetPoint("TOPLEFT", x, y)
    b:SetSize(w, 15)
    b.text = UI.Text(b, text, "GameFontDisableSmall", 0, -1, w, justify)
    b.line = b:CreateTexture(nil, "OVERLAY")
    b.line:SetColorTexture(0.4, 0.73, 1, 0.9)
    b.line:SetPoint("BOTTOMLEFT", 0, 0)
    b.line:SetPoint("BOTTOMRIGHT", 0, 0)
    b.line:SetHeight(1)
    b.line:Hide()
    b:SetScript("OnEnter", function(self) self.line:Show() end)
    b:SetScript("OnLeave", function(self) self.line:Hide() end)
    b:SetScript("OnHide", function(self) self.line:Hide() end)
    b:SetScript("OnClick", onClick)
    return b
end

-- "Accidentally credited the wrong person? Click here", then "Are you sure? Yes / No".
local function BuildFix(p)
    local f = CreateFrame("Frame", nil, p)
    f:SetPoint("TOPLEFT", 0, -80)
    f:SetSize(WIDTH, 16)
    function f.Confirm(on)
        f.ask:SetShown(not on)
        f.sure:SetShown(on)
        f.yes:SetShown(on)
        f.slash:SetShown(on)
        f.no:SetShown(on)
    end
    f.ask = TextLink(f, L.RECRUIT_FIX_ASK, PAD - 2, 0, WIDTH - 2 * PAD + 6, function() f.Confirm(true) end)
    f.sure = UI.Text(f, L.RECRUIT_FIX_SURE, "GameFontNormalSmall", PAD - 2, -1, 86)
    f.yes = TextLink(f, L.RECRUIT_FIX_YES, PAD + 88, 0, 24, function()
        f.Confirm(false)
        ns.Recruit.StartFix()
        UI.RecruitRefresh()
    end)
    f.slash = UI.Text(f, "/", "GameFontDisableSmall", PAD + 114, -1, 8)
    f.no = TextLink(f, L.RECRUIT_FIX_NO, PAD + 124, 0, 20, function() f.Confirm(false) end)
    f:SetScript("OnHide", function() f.Confirm(false) end)
    f.Confirm(false)
    return f
end

local function BuildQuestion(p)
    local q = CreateFrame("Frame", nil, p)
    q:SetPoint("TOPLEFT", 0, -50)
    q:SetSize(WIDTH, 96)
    q.title = UI.Text(q, ns.GOLD .. L.RECRUIT_QUESTION .. "|r", "GameFontNormalSmall", PAD, 0, WIDTH - 2 * PAD)
    q.none = UI.Text(q, L.RECRUIT_NOBODY_SHARED, "GameFontDisableSmall", PAD, -18, WIDTH - 2 * PAD)
    q.suggest = {}
    local bw = math.floor((WIDTH - 2 * PAD - 8) / 3)
    for i = 1, 3 do
        local b = UI.Button(q, "", bw, PAD + (i - 1) * (bw + 4), -16, function(self) if self.name then AskPick(self.name, false) end end, 22)
        Tip(b, function(self) return self.name and { self.name, L.RECRUIT_SUGGEST_TIP } end)
        q.suggest[i] = b
    end
    local w2 = math.floor((WIDTH - 2 * PAD - 4) / 2)
    local other = UI.Button(q, L.RECRUIT_SOMEONE_ELSE, w2, PAD, -42, function()
        pickOffset = 0
        p.picker.search:SetText("")
        p.picker:Show()
        p.picker.search:SetFocus()      -- ready to type
        RefreshPick()
    end, 22)
    Tip(other, { L.RECRUIT_SOMEONE_ELSE, L.RECRUIT_SOMEONE_ELSE_TIP })
    local skip = UI.Button(q, L.RECRUIT_SKIP, w2, PAD + w2 + 4, -42, function(self)
        if self.armed then Answer("") else self.armed = true; self:SetText(L.SURE) end
    end, 22)
    skip:HookScript("OnHide", function(self) self.armed = nil; self:SetText(L.RECRUIT_SKIP) end)
    Tip(skip, { L.RECRUIT_SKIP, L.RECRUIT_SKIP_TIP })
    q.skip = skip
    q.once = UI.Text(q, L.RECRUIT_ONCE, "GameFontDisableSmall", PAD, -70, WIDTH - 2 * PAD)
    q.keep = TextLink(q, L.RECRUIT_FIX_KEEP, WIDTH - PAD - 90, -71, 90, function()
        p.picker:Hide()
        ns.Recruit.StopFix()
        UI.RecruitRefresh()
    end, "RIGHT")
    q.keep:Hide()

    -- "Credit <name> for getting you onto the addon?" over the question, until Yes or Go back.
    local c = CreateFrame("Frame", nil, q, BackdropTemplateMixin and "BackdropTemplate" or nil)
    c:SetPoint("TOPLEFT", PAD - 6, 2)
    c:SetSize(WIDTH - 2 * PAD + 12, 94)
    c:SetFrameLevel(q:GetFrameLevel() + 6)
    Backdrop(c, 12)
    c:EnableMouse(true)
    c.text = Wrapped(c, "", "GameFontHighlightSmall", 10, -9, WIDTH - 2 * PAD - 8, 28)
    c.note = UI.Text(c, "", "GameFontDisableSmall", 10, -40, WIDTH - 2 * PAD - 8)
    local bw2 = math.floor((WIDTH - 2 * PAD - 12) / 2)
    c.yes = UI.Button(c, L.RECRUIT_CONFIRM_YES, bw2, 8, -62, function()
        if pick and GetTime() - pick.at >= CONFIRM_WAIT then Answer(pick.name) end
    end, 22)
    c.back = UI.Button(c, L.RECRUIT_CONFIRM_BACK, bw2, 12 + bw2, -62, function()
        local again = pick and pick.fromList
        pick = nil
        if again then p.picker:Show() end
        UI.RecruitRefresh()
    end, 22)
    c:Hide()
    q.confirm = c
    q:SetScript("OnHide", function()
        pick = nil
        c:Hide()
    end)
    return q
end

local function BuildPicker(p)
    local pk = CreateFrame("Frame", nil, p, BackdropTemplateMixin and "BackdropTemplate" or nil)
    pk:SetPoint("TOPLEFT", 6, -46)
    pk:SetPoint("BOTTOMRIGHT", -6, 6)
    pk:SetFrameLevel(p:GetFrameLevel() + 10)
    Backdrop(pk, 12)
    pk:EnableMouse(true)
    UI.Text(pk, ns.GOLD .. L.RECRUIT_PICK_TITLE .. "|r", "GameFontNormalSmall", 10, -10, WIDTH - 110)
    UI.Button(pk, L.CANCEL, 70, WIDTH - 12 - 82, -6, function() pk:Hide() end, 20)
    -- Narrows the list with every letter, like the Roster's search.
    local box = CreateFrame("EditBox", nil, pk, "InputBoxTemplate")
    box:SetSize(WIDTH - 44, 20)
    box:SetPoint("TOPLEFT", 16, -30)
    box:SetAutoFocus(false)
    box:SetMaxLetters(30)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnTextChanged", function()
        pickOffset = 0
        if pk:IsShown() then RefreshPick() end
    end)
    box:SetScript("OnEditFocusGained", function() pk.hint:Hide() end)
    box:SetScript("OnEditFocusLost", function(self) pk.hint:SetShown((self:GetText() or "") == "") end)
    pk.search = box
    pk.hint = UI.Text(pk, L.RECRUIT_PICK_SEARCH, "GameFontDisableSmall", 20, -34, WIDTH - 60)
    pk.rows = {}
    for i = 1, PICK_ROWS do
        local r = UI.Row(pk, 8, -54 - (i - 1) * 20, WIDTH - 28, 19)
        r.text = UI.Text(r, "", "GameFontHighlightSmall", 6, -3, WIDTH - 100)
        r.state = UI.Text(r, "", "GameFontDisableSmall", WIDTH - 90, -3, 56, "RIGHT")
        r:SetScript("OnClick", function(self) if self.who then AskPick(self.who, true) end end)
        pk.rows[i] = r
    end
    pk.empty = UI.Text(pk, L.RECRUIT_PICK_EMPTY, "GameFontDisableSmall", 10, -58, WIDTH - 40)
    pk.more = UI.Text(pk, "", "GameFontDisableSmall", 10, -54 - PICK_ROWS * 20, WIDTH - 40, "RIGHT")
    pk:EnableMouseWheel(true)
    pk:SetScript("OnMouseWheel", function(_, d) pickOffset = math.max(0, pickOffset - d * 3); RefreshPick() end)
    pk:SetScript("OnHide", function() box:ClearFocus() end)
    pk:Hide()
    return pk
end

-- Managers: right-click a leaderboard row to take one of that recruiter's claims off.
-- It opens upwards (the rows are near the panel's bottom, which cuts off anything below) and scrolls.
local HIDE_ROWS = 12
local function BuildHideMenu(p)
    local m = CreateFrame("Frame", nil, p, BackdropTemplateMixin and "BackdropTemplate" or nil)
    m:SetSize(WIDTH - 40, 40)
    m:SetFrameLevel(p:GetFrameLevel() + 12)
    Backdrop(m, 12)
    m:EnableMouse(true)
    m.title = UI.Text(m, "", "GameFontNormalSmall", 10, -8, WIDTH - 60)
    local list = UI.ScrollList(m, 6, -26, WIDTH - 72, HIDE_ROWS * 18, 18, function(child)
        local r = UI.Row(child, 0, 0, WIDTH - 72, 17)
        r.text = UI.Text(r, "", "GameFontHighlightSmall", 6, -2, WIDTH - 86)
        r:SetScript("OnClick", function(self)
            if m.armed == self.who then
                ns.Recruit.Hide(self.who); m:Hide(); UI.RecruitRefresh()
            else
                m.armed = self.who
                m.Draw()
            end
        end)
        return r
    end)
    m.rows, m.list = list.rows, list
    function m.Draw()
        local e = m.e
        list.Set(#e.recruits, math.min(HIDE_ROWS, #e.recruits) * 18, e.name, function(r, i)
            r.who = e.recruits[i]
            r.text:SetText(m.armed == r.who and ("|cffff6060" .. string.format(L.RECRUIT_HIDE_SURE, r.who) .. "|r")
                or string.format(L.RECRUIT_HIDE_ROW, r.who))
        end)
    end
    m:Hide()
    function m.Open(anchor, e)
        m.title:SetText(ns.GOLD .. string.format(L.RECRUIT_HIDE_TITLE, Short(e.name)) .. "|r")
        m.e, m.armed = e, nil
        list.key = nil                  -- from the top
        m.Draw()
        m:SetHeight(34 + math.min(HIDE_ROWS, #e.recruits) * 18)
        m:ClearAllPoints()
        m:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 10, 2)
        m:Show()
    end
    return m
end

-- Share and the leaderboard live in the body, which moves up once I've answered.
local function BuildBody(p)
    local b = CreateFrame("Frame", nil, p)
    b:SetPoint("TOPLEFT", 0, BODY_ASKING)
    b:SetPoint("RIGHT")
    b:SetHeight(PANEL_H + BODY_ASKING)
    p.body = b

    UI.Header(b, L.RECRUIT_SHARE_HEAD, PAD, 0, WIDTH - 2 * PAD)
    Wrapped(b, L.RECRUIT_SHARE_HINT, "GameFontDisableSmall", PAD, -20, WIDTH - 2 * PAD, 24)
    p.shareRows = {}
    for i = 1, SHARE_ROWS do
        local r = UI.Row(b, PAD - 4, -46 - (i - 1) * 21, WIDTH - 2 * PAD + 8, 20)
        r.name = UI.Text(r, "", "GameFontHighlightSmall", 6, -4, WIDTH - 2 * PAD - 80)
        r.share = UI.Button(r, L.RECRUIT_SHARE, 66, WIDTH - 2 * PAD - 66, -1, function()
            if r.c and ns.Recruit.Share(r.c.name) then UI.RecruitRefresh() end
        end, 18)
        Tip(r.share, { L.RECRUIT_SHARE, L.RECRUIT_SHARE_TIP })
        r:EnableMouseWheel(true)
        r:SetScript("OnMouseWheel", function(_, d) shareOffset = math.max(0, shareOffset - d); RefreshShare() end)
        p.shareRows[i] = r
    end
    p.shareEmpty = UI.Text(b, L.RECRUIT_SHARE_EMPTY, "GameFontDisableSmall", PAD, -50, WIDTH - 2 * PAD)
    p.shareMore = UI.Text(b, "", "GameFontDisableSmall", PAD, -48 - SHARE_ROWS * 21, WIDTH - 2 * PAD, "RIGHT")

    -- The leaderboard
    local y = -48 - SHARE_ROWS * 21 - 16
    p.boardTop = y
    UI.Header(b, L.RECRUIT_BOARD_HEAD, PAD, y, WIDTH - 2 * PAD)
    local choosePeriod = UI.Choice(b, { L.RECRUIT_ALL_TIME, L.RECRUIT_THIS_MONTH }, PAD, y - 22, 90, function(i)
        period = i == 2 and "month" or "all"
        RefreshBoard()
    end)
    choosePeriod(1)
    p.hideMenu = BuildHideMenu(p)
    p.boardRows = {}
    for i = 1, BOARD_MAX do
        local r = UI.Row(b, PAD - 4, y - 50 - (i - 1) * ROW_H, WIDTH - 2 * PAD + 8, ROW_H - 1)
        r.place = UI.Text(r, "", "GameFontDisableSmall", 4, -2, 24, "RIGHT")
        r.name = UI.Text(r, "", "GameFontHighlightSmall", 32, -2, WIDTH - 2 * PAD - 80)
        r.count = UI.Text(r, "", "GameFontNormalSmall", WIDTH - 2 * PAD - 40, -2, 36, "RIGHT")
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnClick", function(self, button)
            if button == "RightButton" and self.e and ns.Recruit.ICanHide() then p.hideMenu.Open(self, self.e) end
        end)
        Tip(r, function(self)
            if not self.e then return nil end
            local lines = { string.format(L.RECRUIT_BROUGHT, self.e.name, self.e.n) }
            for _, who in ipairs(self.e.recruits) do lines[#lines + 1] = who end
            if ns.Recruit.ICanHide() then lines[#lines + 1] = ns.GREY .. L.RECRUIT_HIDE_HINT .. "|r" end
            return lines
        end)
        p.boardRows[i] = r
    end
    p.boardEmpty = UI.Text(b, "", "GameFontDisableSmall", PAD, y - 54, WIDTH - 2 * PAD)
    p.myPlace = UI.Text(b, "", "GameFontNormalSmall", PAD, y - 50 - ROW_H - 4, WIDTH - 2 * PAD)
end

local function BuildAddonPage()
    local p = CreateFrame("Frame", nil, panel)
    p:SetAllPoints()
    PageHead(p, HANDSHAKE, L.RECRUIT_TITLE, L.RECRUIT_SUB)
    -- Answered: a short note in the space the question takes (two lines at most).
    p.answer = Wrapped(p, "", "GameFontHighlightSmall", PAD, -50, WIDTH - 2 * PAD, 28)
    p.fix = BuildFix(p)
    p.question = BuildQuestion(p)
    BuildBody(p)
    p.picker = BuildPicker(p)
    return p
end

local function MakeTab(frame, key, icon, y, tip)
    local t = CreateFrame("Button", nil, frame)
    t:SetSize(32, 32)
    t:SetPoint("TOPLEFT", holder, "TOPRIGHT", -1, y)
    t:SetFrameLevel(holder:GetFrameLevel())
    local bg = t:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\SpellBook\\SpellBook-SkillLineTab")
    bg:SetSize(64, 64)
    bg:SetPoint("TOPLEFT", -3, 11)
    t:SetNormalTexture(icon)
    t:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    t:SetScript("OnClick", function() UI.ToggleRecruit(nil, key) end)
    Tip(t, tip)
    return t
end

local function Build(frame)
    holder = CreateFrame("Frame", nil, frame)
    holder:SetPoint("TOPLEFT", frame, "TOPRIGHT", -TUCK, TOP)
    holder:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", -TUCK, 12)
    holder:SetWidth(1)
    holder.shown = 1
    holder:SetClipsChildren(true)
    -- Under the window's own parts, so the border overlaps the drawer's tucked-in edge.
    holder:SetFrameLevel(math.max(frame:GetFrameLevel() - 1, 0))

    -- Pinned to the holder's RIGHT edge: as the holder grows the panel looks like it slides out.
    panel = CreateFrame("Frame", nil, holder, BackdropTemplateMixin and "BackdropTemplate" or nil)
    panel:SetPoint("TOPRIGHT")
    panel:SetPoint("BOTTOMRIGHT")
    panel:SetWidth(WIDTH)
    Backdrop(panel, 14)
    panel:EnableMouse(true)
    panel:Hide()
    panel.addon = BuildAddonPage()

    -- The tabs ride along the drawer's right edge. They belong to the window, not the holder (it clips).
    tabs = {}
    tabs.addon = MakeTab(frame, "addon", HANDSHAKE, -14, function()
        local lines = { L.RECRUIT_TITLE, L.RECRUIT_TAB_TIP }
        if ns.Recruit.NeedsAnswer() then lines[#lines + 1] = ns.GOLD .. L.RECRUIT_TAB_ASK .. "|r" end
        return lines
    end)
    tabs.addon.bang = tabs.addon:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    tabs.addon.bang:SetPoint("TOPRIGHT", 6, 6)
    tabs.addon.bang:SetText(ns.GOLD .. "!|r")
    tabs.addon.bang:Hide()

    UI.recruitHolder, UI.recruitPanel, UI.recruitTabs = holder, panel, tabs
    UI.recruitTab = tabs.addon
    ShowPage()
    RefreshTabs()
end
UI.BuildRecruitDrawer = Build
