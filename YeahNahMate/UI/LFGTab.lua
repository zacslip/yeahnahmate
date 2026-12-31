-- A Yeah Nah Mate tab on Blizzard's Looking For Group window (15 Dec, private/PLAN_groupfinder.md): a round side
-- tab under theirs (Listing, Browsing, Who), in their look, with a badge counting the guild's open dungeon
-- groups at my level; hover lists them. Clicking it lays our page over theirs (step 2, 15 Dec), in their
-- look: open guild groups (and guildies in their own finder), available guildies, Start a group, I'm
-- available. Clicking one of their tabs goes back to their page.
--
-- Checked on Forever (/ynmdev LFG window, 15 Dec): the window is LFGParentFrame (Blizzard_GroupFinder_VanillaStyle,
-- loaded on demand), NOT protected, side tabs 55x54 just past its right edge. As with the profession tab,
-- nothing of theirs is changed, hooked or switched: our tab is our own frame, a child of their window so it
-- shows and hides with it, placed by reading where their tabs are, their tab's textures copied by reading.
-- Another addon's tab in the same column is seen, so ours goes under it, never on it.
local ADDON, ns = ...
local L = ns.L
local UI = ns.UI

local LT = {}
ns.LFGTab = LT

local TAB_GAP = 2                  -- their tabs: 54 high, 56-58 apart
local TAB_ICON = "Interface\\AddOns\\YeahNahMate\\Media\\crestglow"
local TAB_ICON_SIZE = 54
local TAB_ICON_X, TAB_ICON_Y = -5, 0        -- as on the profession tab (his call there, 13 Dec)
local TIP_MAX = 8                  -- groups listed in the tooltip
local tab, panel

local function Win() return type(LFGParentFrame) == "table" and LFGParentFrame or nil end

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
-- What the badge counts: open guild groups at my level (not my own), the same number as on Home.

---------------------------------------------------------------------------------------------------
-- Guildies in Blizzard's group finder (his ask, 15 Dec: count them too, addon or not). Only from the
-- results of his own searches there: we never search ourselves. A listing counts when its leader is a
-- guildie or the game says guildies are in it (numGuildMates); never his own (hasSelf), never a
-- delisted one, and not one whose leader also posted it in our Dungeons tab (counted there already).
-- Results older than FINDER_FRESH are dropped: the finder only updates when someone searches.

local FINDER_FRESH = 600
local finder = { at = 0, list = {} }

-- "Dire Maul (North)", "Stratholme (Main Gate)", "The Shaper's Terrace", "Scarlet Monastery - Graveyard"
-- -> our keys, by name with the punctuation, a leading "The" and "Scarlet Monastery"/"SM" taken out.
local function Plain(name)
    name = name:lower():gsub("^the%s+", ""):gsub("scarlet monastery", "sm")
    return (name:gsub("[^%a]", ""))
end
local byPlain
local function DungeonFor(name)
    if type(name) ~= "string" then return nil end
    if not byPlain then
        byPlain = {}
        for _, d in ipairs(ns.Dungeons.LIST) do byPlain[Plain(d[2])] = d[1] end
    end
    return byPlain[Plain(name)]
end
LT.DungeonFor = DungeonFor

local function ApiCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if not ok then return nil end
    return v               -- not `ok and v or nil`: that tests v, an error if it's secret
end

-- One result: nil, or { leader, d (our key or nil), name, at (my level), members, max, solo, mates }.
local function ReadResult(api, id)
    local info = ApiCall(api.GetSearchResultInfo, id)
    if type(info) ~= "table" then return nil end
    -- Delisted / mine: only a readable "no" lets it through. In a fight these can be secret, and
    -- comparing a secret is an error (Makronar's report, 16 Dec): then it's left out.
    local delisted, mine = info.isDelisted, info.hasSelf
    if ns.IsSecret(delisted) or ns.IsSecret(mine) or ns.IsTrue(delisted) or ns.IsTrue(mine) then return nil end
    local leader = ns.Key(ns.Public(info.leaderName, "string"))
    local mates = ns.Public(info.numGuildMates, "number") or 0
    local guildLeader = leader and ns.Guild.IsMember(leader) and leader ~= ns.me
    if not guildLeader and mates < 1 then return nil end
    local r = { leader = leader, guildLeader = guildLeader, mates = mates,
                members = ns.Public(info.numMembers, "number") or 1 }
    r.solo = r.members <= 1
    local ids = ns.Public(info.activityIDs, "table") or { ns.Public(info.activityID, "number") }
    for _, aid in ipairs(ids) do
        aid = ns.Public(aid, "number")
        local a = aid and ApiCall(api.GetActivityInfoTable, aid)
        if type(a) == "table" then
            local name = ns.Public(a.fullName, "string") or ns.Public(a.shortName, "string")
            -- Dungeons only: a raid, quest or PvP listing isn't one of ours (review, 15 Dec).
            local key = DungeonFor(name)
            local here = key and ns.Dungeons.AtMyLevel(key)
            if key and (not r.d or (here and not r.at)) then
                r.name, r.d, r.at = ns.Dungeons.Name(key), key, here
                r.max = ns.Public(a.maxNumPlayers, "number") or ns.Dungeons.Size(key)
            end
        end
    end
    if not r.d then return nil end
    r.max = r.max or 5
    return r
end
LT.ReadResult = ReadResult

-- Never in a fight (Makronar's report, 16 Dec): the finder's answers can be secret then, and the count
-- can wait. The read is put off until the fight ends (PLAYER_REGEN_ENABLED below).
local readAfterFight = false
local function InFight() return InCombatLockdown ~= nil and ns.IsTrue(InCombatLockdown()) end
local function ReadFinder()
    local api = C_LFGList
    if type(api) ~= "table" then return end
    if InFight() then readAfterFight = true return end
    readAfterFight = false
    local results
    if type(api.GetSearchResults) == "function" then
        local ok, _, list = pcall(api.GetSearchResults)
        if ok then results = ns.Public(list, "table") end
    end
    local list = {}
    for _, id in ipairs(results or {}) do
        id = ns.Public(id, "number")
        local r = id and ReadResult(api, id)
        if r then list[#list + 1] = r end
    end
    finder.list, finder.at = list, GetTime()
end
LT.ReadAfterFight = function() return readAfterFight end
LT.ReadFinder = ReadFinder

-- The finder's guild listings still fresh, minus leaders with a group in our Dungeons tab.
local function FinderList()
    if GetTime() - finder.at > FINDER_FRESH then return {} end
    local posted = {}
    for _, g in ipairs(ns.Dungeons.Groups()) do if g.owner then posted[g.owner] = true end end
    local list = {}
    for _, r in ipairs(finder.list) do
        if not (r.leader and posted[r.leader]) then
            r.at = ns.Dungeons.AtMyLevel(r.d)   -- again each time: I may have levelled since (review, 15 Dec)
            list[#list + 1] = r
        end
    end
    return list
end

LT.FinderList = FinderList

-- { count, groups = { ours at my level, not mine }, finder = { the finder's at my level }, others }
function LT.Counts()
    local D = ns.Dungeons
    local c = { count = 0, groups = {}, finder = {}, others = 0 }
    for _, g in ipairs(D.Groups()) do
        if not g.mine then
            if D.AtMyLevel(g.d) then
                c.count = c.count + 1
                c.groups[#c.groups + 1] = g
            else
                c.others = c.others + 1
            end
        end
    end
    for _, r in ipairs(FinderList()) do
        if r.at then
            c.count = c.count + 1
            c.finder[#c.finder + 1] = r
        else
            c.others = c.others + 1
        end
    end
    return c
end

-- "1 tank, 2 healers" from a group's open places (w*: what the leader still wants, as sent).
local function Wanted(g)
    local parts = {}
    for _, r in ipairs({ { "wt", L.LFGTAB_TANK, L.LFGTAB_TANKS }, { "wh", L.LFGTAB_HEALER, L.LFGTAB_HEALERS },
        { "wd", L.LFGTAB_DPS, L.LFGTAB_DPS } }) do
        local n = tonumber(g[r[1]]) or 0
        if n > 0 then parts[#parts + 1] = n .. " " .. (n == 1 and r[2] or r[3]) end
    end
    return #parts > 0 and table.concat(parts, ", ") or L.LFGTAB_FULL
end
LT.Wanted = Wanted

---------------------------------------------------------------------------------------------------
-- The tab

-- Is f anchored (directly or through a few frames) to ours? Another addon's tab hung under ours mustn't
-- count, or ours would move under it, it would follow, and both walk down the window (review, 15 Dec).
local function HangsOnOurs(f, depth)
    if depth > 4 or type(f) ~= "table" or type(f.GetNumPoints) ~= "function" then return false end
    local ok, n = pcall(f.GetNumPoints, f)
    for i = 1, ok and ns.Public(n, "number") or 0 do
        local got, _, rel = pcall(f.GetPoint, f, i)
        if got and rel ~= nil then
            if rel == tab or rel == panel or HangsOnOurs(rel, depth + 1) then return true end
        end
    end
    return false
end

local function ColumnTabs(win)
    local list = {}
    for _, k in ipairs({ "ListingTab", "BrowsingTab", "WhoListingTab" }) do
        local t = rawget(win, k)
        if type(t) == "table" then list[#list + 1] = t end
    end
    -- Others in the same column (another addon's tab): children lined up with the first, same width.
    local first = list[1]
    local left, width = Num(first, "GetLeft"), Num(first, "GetWidth")
    if left and width and type(win.GetChildren) == "function" then
        local known = {}
        for _, t in ipairs(list) do known[t] = true end
        local ok, kids = pcall(function() return { win:GetChildren() } end)
        for _, k in ipairs(ok and kids or {}) do
            if k ~= tab and k ~= panel and not known[k] and not HangsOnOurs(k, 0) then
                local l, w = Num(k, "GetLeft"), Num(k, "GetWidth")
                if l and w and math.abs(l - left) < 4 and math.abs(w - width) < 4 then list[#list + 1] = k end
            end
        end
    end
    return list
end
LT.ColumnTabs = ColumnTabs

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
        tab:SetPoint("TOPLEFT", win, "TOPRIGHT", -1, -59 - 3 * 57)
    end
end
LT.Place = Place

local function Badge()
    if not tab then return end
    ns.ProfTab.SetBadge(tab.badge, LT.Counts().count, ns.ProfTab.GOLD_BG)
end
LT.Badge = Badge

local function TabTip(self)
    if not GameTooltip then return end
    local c = LT.Counts()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.LFGTAB_TITLE)
    if c.count == 0 then
        GameTooltip:AddLine(L.LFGTAB_TIP_NONE, 0.62, 0.62, 0.62)
    else
        GameTooltip:AddLine(string.format(c.count == 1 and L.LFGTAB_TIP_OPEN_1 or L.LFGTAB_TIP_OPEN, c.count), 1, 1, 1)
        local shown = 0
        for _, g in ipairs(c.groups) do
            shown = shown + 1
            if shown > TIP_MAX then break end
            GameTooltip:AddDoubleLine(ns.Dungeons.Name(g.d) .. "  |cffbbbbbb" .. FirstName(g.owner) .. "|r", Wanted(g),
                1, 0.82, 0, 0.85, 0.85, 0.85)
        end
        if #c.finder > 0 and shown < TIP_MAX then
            GameTooltip:AddLine(L.LFGTAB_TIP_FINDER, 0.62, 0.62, 0.62)
        end
        for _, r in ipairs(c.finder) do
            shown = shown + 1
            if shown > TIP_MAX then break end
            local who = r.guildLeader and FirstName(r.leader) or string.format(
                r.mates == 1 and L.LFGTAB_MATES_1 or L.LFGTAB_MATES, r.mates)
            GameTooltip:AddDoubleLine(r.name .. "  |cffbbbbbb" .. who .. "|r",
                r.solo and L.LFGTAB_SOLO or string.format(L.LFGTAB_MEMBERS, r.members, r.max),
                1, 0.82, 0, 0.85, 0.85, 0.85)
        end
        local total = #c.groups + #c.finder
        if total > TIP_MAX then
            GameTooltip:AddLine(string.format(L.LFGTAB_TIP_MORE, total - TIP_MAX), 0.62, 0.62, 0.62)
        end
    end
    if c.others > 0 then
        GameTooltip:AddLine(string.format(c.others == 1 and L.LFGTAB_TIP_OTHERS_1 or L.LFGTAB_TIP_OTHERS, c.others), 0.62, 0.62, 0.62)
    end
    GameTooltip:AddLine(L.LFGTAB_TIP_CLICK, 0.62, 0.62, 0.62)
    GameTooltip:Show()
end

local function MakeTab(win)
    local PT = ns.ProfTab
    tab = CreateFrame("Button", nil, win)
    local ref = rawget(win, "WhoListingTab") or rawget(win, "BrowsingTab") or rawget(win, "ListingTab")
    tab:SetSize(Num(ref, "GetWidth") or 55, Num(ref, "GetHeight") or 54)
    -- Every texture of their tab, in their look (background, rim, highlight), except the icon (ours) and
    -- the "picked" look (shown only while our panel is open, step 2).
    local icon, selected
    local ok, regions = pcall(function() return { ref:GetRegions() } end)
    for _, rg in ipairs(ok and type(ref) == "table" and regions or {}) do
        if Call(rg, "GetObjectType") == "Texture" and rg ~= ref.Mask then
            local layer, sub = Call(rg, "GetDrawLayer")
            local t = tab:CreateTexture(nil, layer or "ARTWORK", nil, ns.Public(sub, "number"))
            if rg == ref.Icon then
                t:SetTexture(TAB_ICON)
                t:SetSize(TAB_ICON_SIZE, TAB_ICON_SIZE)
                t:SetPoint("CENTER", TAB_ICON_X, TAB_ICON_Y)
                icon = t
                PT.TabardIcon(tab, ref, t, layer, ns.Public(sub, "number"))
            elseif PT.CopyTexture(rg, t) then
                PT.CopyPoints(rg, t, ref, tab)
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
        PT.TabardIcon(tab, ref, icon)
        local bg = tab:CreateTexture(nil, "BACKGROUND")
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
    tab.badge = PT.MakeBadge(tab, 32)
    tab.badge:SetPoint("TOPRIGHT", 6, 6)
    tab.badge:SetFrameLevel((tab:GetFrameLevel() or 1) + 10)

    tab:SetScript("OnClick", function() LT.Toggle() end)
    tab:SetScript("OnEnter", TabTip)
    tab:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    tab:SetScript("OnShow", function() Place(); Badge(); C_Timer.After(0.2, Place) end)
    tab:SetScript("OnHide", function() if panel then panel:Hide() end end)
    -- Another addon's tab may arrive late: look again now and then.
    local since = 0
    tab:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        -- The badge too: finder listings drop out after 10 minutes with nothing else to redraw it.
        if since >= 1 then since = 0; Place(); Badge() end
    end)
    Place()
    Badge()
end

---------------------------------------------------------------------------------------------------
-- Our page (step 2): laid over their page, inside their window's frame, in their look (the stone strip,
-- the list background and border, their list's bars and highlights, their bottom buttons' places).
-- Their window's border, title and close button stay theirs and stay on top of nothing of ours.

local CARDS = 5
local CARD_W, CARD_H, CARD_GAP = 440, 72, 2
local LIST_Y = -64                  -- under the stone strip, as their list sits
local FORM_ROWS = 15
local FL_W = 220                    -- a form's dungeon list
local FX, FW = 232, 210             -- a form's right column
local SLOT_X = 282                  -- a group card's places (and the sign-up buttons under them)
local PAGES = { "LFGListingFrame", "LFGBrowseFrame", "LFGWhoListFrame" }

local function Page()
    for _, n in ipairs(PAGES) do
        local f = _G[n]
        if type(f) == "table" and Call(f, "IsShown") then return f end
    end
    return type(LFGBrowseFrame) == "table" and LFGBrowseFrame or nil
end

-- One of their textures copied by reading (else the same art by name, else nothing).
local function Their(src, dst, atlas)
    if src and ns.ProfTab.CopyTexture(src, dst) then return true end
    if atlas and dst.SetAtlas then
        local ok = pcall(dst.SetAtlas, dst, atlas)
        if ok then return true end
    end
    return false
end

local function Refresh() if LT.Refresh then LT.Refresh() end end

local function Kit() return UI.DungeonKit end

-- A card like their result rows: their bar behind, their blue bar on hover.
local function Card(parent, i)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(CARD_W, CARD_H)
    c:SetPoint("TOPLEFT", 7, LIST_Y - (i - 1) * (CARD_H + CARD_GAP))
    c.bg = c:CreateTexture(nil, "BACKGROUND")
    c.bg:SetPoint("TOPLEFT", 3, -2)
    c.bg:SetPoint("BOTTOMRIGHT", -3, 0)
    if not Their(nil, c.bg, "groupfinder-highlightbar") then c.bg:SetColorTexture(1, 1, 1, 0.05) end
    c.hl = c:CreateTexture(nil, "HIGHLIGHT")
    c.hl:SetPoint("TOPLEFT", 3, -3)
    c.hl:SetPoint("BOTTOMRIGHT", -3, -1)
    if Their(nil, c.hl, "groupfinder-highlightbar-blue") then c.hl:SetBlendMode("ADD")
    else c.hl:SetColorTexture(0.3, 0.5, 1, 0.12) end
    return c
end

local function MakeGroupCard(p, i)
    local K = Kit()
    local c = Card(p.groupsView, i)
    c.crown = c:CreateTexture(nil, "ARTWORK")
    c.crown:SetSize(16, 16)
    c.crown:SetPoint("TOPLEFT", 8, -12)
    if not Their(nil, c.crown, "groupfinder-icon-leader") then c.crown:SetAtlas(UI.LEADER_ATLAS) end
    c.name = UI.Text(c, "", "GameFontNormalLarge", 26, -12, SLOT_X - 32)
    c.title = UI.Text(c, "", "GameFontDisableLeft", 26, -32, SLOT_X - 32)
    c.line = UI.Text(c, "", "GameFontDisableSmall", 26, -51, SLOT_X - 32)
    c.slots = UI.RoleSlots(c, SLOT_X, -8, 26)
    c.status = UI.Text(c, "", "GameFontHighlightSmall", SLOT_X, -48, CARD_W - SLOT_X - 8)
    c.signT = UI.Button(c, K.ROLE_ICON.t .. " " .. L.ROLE_TANK, 50, SLOT_X, -42, function() ns.Dungeons.SignUp(c.key, "t") end)
    c.signH = UI.Button(c, K.ROLE_ICON.h .. " " .. L.ROLE_HEALER_SHORT, 50, SLOT_X + 52, -42, function() ns.Dungeons.SignUp(c.key, "h") end)
    c.signD = UI.Button(c, K.ROLE_ICON.d .. " " .. L.ROLE_DPS, 50, SLOT_X + 104, -42, function() ns.Dungeons.SignUp(c.key, "d") end)
    c.cancel = UI.Button(c, L.CANCEL, 58, CARD_W - 66, -42, function() ns.Dungeons.CancelSign(c.key) end)
    c.whisper = UI.Button(c, L.WHISPER, 70, SLOT_X, -42, function()
        local m = c.who and ns.Guild.Get(c.who)
        if m then ns.Whisper.Open(m, "") end
    end)
    c.invite = UI.Button(c, L.INVITE, 70, SLOT_X + 74, -42, function()
        local m = c.who and ns.Guild.Get(c.who)
        if m then UI.Invite(m) end
    end)
    return c
end

local function MakeAvailCard(p, i)
    local c = Card(p.availView, i)
    c.name = UI.Text(c, "", "GameFontNormalLarge", 12, -12, SLOT_X - 20)
    c.what = UI.Text(c, "", "GameFontHighlightSmall", 12, -33, SLOT_X - 20)
    c.note = UI.Text(c, "", "GameFontDisableSmall", 12, -51, SLOT_X - 20)
    c.rolesLabel = UI.Text(c, L.ROLES_LABEL, "GameFontHighlightSmall", SLOT_X, -16, 44)
    c.circles = {}
    for j = 1, 3 do
        local rc = UI.RoleCircle(c, 22)
        rc:SetPoint("TOPLEFT", SLOT_X + 46 + (j - 1) * 26, -10)
        c.circles[j] = rc
    end
    c:SetScript("OnEnter", function(self)
        if not self.allDungeons or not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L.UP_FOR)
        for _, n in ipairs(self.allDungeons) do GameTooltip:AddLine(n, 1, 1, 1) end
        if self.left then GameTooltip:AddLine(self.left, 0.62, 0.62, 0.62) end
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    c.whisper = UI.Button(c, L.WHISPER, 70, SLOT_X, -42, function()
        local m = c.who and ns.Guild.Get(c.who)
        if m then ns.Whisper.Open(m, string.format(L.AVAIL_WHISPER, FirstName(m.name), c.firstDungeon or "")) end
    end)
    c.invite = UI.Button(c, L.INVITE, 70, SLOT_X + 74, -42, function()
        local m = c.who and ns.Guild.Get(c.who)
        if m then UI.Invite(m) end
    end)
    c.stop = UI.Button(c, L.STOP_LISTING, 144, SLOT_X, -42, function() ns.Dungeons.StopAvailable() end)
    return c
end

local function Form(p)
    local f = CreateFrame("Frame", nil, p)
    f:SetPoint("TOPLEFT", 8, LIST_Y + 2)
    f:SetSize(CARD_W, CARDS * (CARD_H + CARD_GAP))
    f:Hide()
    return f
end

local function Wrapped(parent, text, x, y, w, h)
    local t = UI.Text(parent, text, "GameFontDisableSmall", x, y, w)
    t:SetWordWrap(true)
    t:SetHeight(h)
    t:SetJustifyV("TOP")
    return t
end

local function MakePostForm(p)
    local K = Kit()
    local f = Form(p)
    p.postForm = f
    f.picked, f.me, f.need = {}, nil, { t = 0, h = 0, d = 0 }
    UI.Text(f, L.PICK_DUNGEON, "GameFontHighlightSmall", 2, -2)
    f.rows = K.DungeonRows(f, -18, true, f.picked, FORM_ROWS, FL_W, Refresh)
    UI.Text(f, L.MY_ROLE, "GameFontHighlightSmall", FX + 2, -2)
    f.pickMe = UI.Choice(f, { L.ROLE_TANK, L.ROLE_HEALER_SHORT, L.ROLE_DPS }, FX, -16, 66, function(i)
        f.me = ({ "t", "h", "d" })[i]
        Refresh()
    end)
    UI.Text(f, L.GROUP_NEEDS, "GameFontHighlightSmall", FX + 2, -48, FW)
    local function Size() local k = next(f.picked); return ns.Dungeons.Size(k) end
    f.roles = UI.RoleCounts(f, FX - 4, -62, function(r) return f.need[r] end, function(r, n)
        f.need[r] = math.min(n, ns.Dungeons.WantRoom(r, f.need, nil, Size()))
        Refresh()
    end, nil, function(r) return ns.Dungeons.WantMax(r, Size()) end)
    UI.Text(f, L.NOTE, "GameFontHighlightSmall", FX + 2, -136)
    f.note = K.EditBox(f, FX + 34, -132, FW - 44)
    f.dungeonLine = UI.ReadyLine(f, FX, -158, FW)
    f.roleLine = UI.ReadyLine(f, FX, -184, FW)
    f.wantLine = UI.ReadyLine(f, FX, -210, FW)
    f.post = UI.Button(f, L.POST, 100, FX, -240, function()
        local key = next(f.picked)
        if not key then ns.Print(L.PICK_A_DUNGEON) return end
        if not f.me then ns.Print(L.READY_NO_ROLE) return end
        if ns.Dungeons.Post(key, f.me, f.need, f.note:GetText() or "") then
            wipe(f.picked)
            f.note:SetText("")
            f.need.t, f.need.h, f.need.d = 0, 0, 0
            f.pickMe(0)
            p.mode = "group"
            Refresh()
        end
    end, 24)
    f.cancel = UI.Button(f, L.CANCEL, 100, FX + 106, -240, function() p.mode = nil; Refresh() end, 24)
    Wrapped(f, L.POST_TIP, FX + 2, -274, FW - 4, 80)
end

local function MakeAvailForm(p)
    local K = Kit()
    local f = Form(p)
    p.availForm = f
    f.roles, f.picked, f.forIndex = { t = false, h = false, d = false }, {}, 2
    UI.Text(f, L.DUNGEONS_ID_RUN, "GameFontHighlightSmall", 2, -2, FL_W)
    f.rows = K.DungeonRows(f, -18, false, f.picked, FORM_ROWS, FL_W, Refresh)
    UI.Text(f, L.I_CAN_GO_AS, "GameFontHighlightSmall", FX + 2, -2)
    f.roleChecks = {}
    for i, r in ipairs({ "t", "h", "d" }) do
        local c = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
        c:SetSize(22, 22)
        c:SetPoint("TOPLEFT", FX, -14 - (i - 1) * 22)
        UI.Text(f, K.ROLE_ICON[r] .. " " .. K.ROLE_NAME[r], "GameFontHighlightSmall", FX + 24, -19 - (i - 1) * 22)
        c:SetScript("OnClick", function(self) f.roles[r] = self:GetChecked() and true or false; Refresh() end)
        f.roleChecks[r] = c
    end
    UI.Text(f, L.FOR, "GameFontHighlightSmall", FX + 2, -92)
    f.pickFor = UI.Choice(f, { L.FOR_1H, L.FOR_2H, L.FOR_TONIGHT }, FX + 26, -86, 58, function(i) f.forIndex = i end)
    f.pickFor(2)
    UI.Text(f, L.NOTE, "GameFontHighlightSmall", FX + 2, -120)
    f.note = K.EditBox(f, FX + 34, -116, FW - 44)
    f.dungeonLine = UI.ReadyLine(f, FX, -142, FW)
    f.roleLine = UI.ReadyLine(f, FX, -168, FW)
    f.go = UI.Button(f, L.IM_AVAILABLE, 120, FX, -198, function()
        local ds = {}
        for _, d in ipairs(ns.Dungeons.LIST) do if f.picked[d[1]] then ds[#ds + 1] = d[1] end end
        if not ns.Dungeons.SetAvailable(f.roles, ds, ns.Dungeons.FOR[f.forIndex], f.note:GetText() or "") then
            ns.Print(L.PICK_ROLE_AND_DUNGEON)
            return
        end
        p.mode, p.view = nil, 2
        Refresh()
    end, 24)
    f.stop = UI.Button(f, L.STOP, 84, FX + 126, -198, function() ns.Dungeons.StopAvailable() end, 24)
    f.status = UI.Text(f, "", "GameFontHighlightSmall", FX + 2, -230, FW - 4)
    Wrapped(f, L.AVAIL_TIP, FX + 2, -250, FW - 4, 90)
end

local function MakeMyGroup(p)
    local K = Kit()
    local f = Form(p)
    p.myGroup = f
    f.header = UI.Text(f, "", "GameFontNormal", 2, -2, CARD_W - 4)
    f.left = UI.Text(f, "", "GameFontDisableSmall", 2, -20, FL_W)
    UI.Text(f, L.STILL_LOOKING, "GameFontHighlightSmall", 2, -42)
    f.want = {}
    for i, r in ipairs({ "t", "h", "d" }) do
        local x = 4 + (i - 1) * 72
        local w = {}
        w.circle = UI.RoleCircle(f, 32)
        w.circle:SetPoint("TOPLEFT", x + 14, -58)
        w.circle.Set(r, "in", K.ROLE_NAME[r])
        w.minus = UI.Button(f, "-", 20, x, -94, function() ns.Dungeons.SetWant(r, ns.Dungeons.Wanted()[r] - 1) end, 20)
        w.value = UI.Text(f, "", "GameFontHighlight", x + 22, -97, 20, "CENTER")
        w.plus = UI.Button(f, "+", 20, x + 44, -94, function() ns.Dungeons.SetWant(r, ns.Dungeons.Wanted()[r] + 1) end, 20)
        f.want[r] = w
    end
    UI.Text(f, L.IN_GROUP_NOW, "GameFontHighlightSmall", 2, -126)
    f.slots = UI.RoleSlots(f, 4, -142, 26)
    f.close = UI.Button(f, L.CLOSE_GROUP, 120, 2, -184, function() ns.Dungeons.Close() end, 24)
    UI.Header(f, L.APPLICANTS, FX, -42, FW)
    f.apps = UI.ScrollList(f, FX, -62, FW - 22, 5 * 26, 26, function(child)
        local r = UI.Row(child, 0, 0, FW - 22, 24)
        r.name = UI.Text(r, "", "GameFontHighlightSmall", 4, -6, 94)
        r.invite = UI.Button(r, L.INVITE, 56, 102, -1, function()
            local m = r.who and ns.Guild.Get(r.who)
            if m then UI.Invite(m) end
        end, 22)
        r.decline = UI.Button(r, "x", 24, 162, -1, function() if r.who then ns.Dungeons.Decline(r.who) end end, 22)
        r.joined = UI.Text(r, "", "GameFontHighlightSmall", 102, -6, 84)
        return r
    end)
    f.noApps = Wrapped(f, L.NO_APPLICANTS, FX + 4, -66, FW - 8, 40)
end

-- Above their page: their page and its parts are MEDIUM; their round eye (top left) is HIGH and stays
-- over us. Should anything else of theirs sit higher, we go one above it.
local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
local RANK = {}
for i, st in ipairs(STRATA) do RANK[st] = i end
local function Highest(f, depth, best)
    local st = ns.Public(Call(f, "GetFrameStrata"), "string")
    if st and RANK[st] and RANK[st] > best then best = RANK[st] end
    if depth <= 0 or type(f.GetChildren) ~= "function" then return best end
    local ok, kids = pcall(function() return { f:GetChildren() } end)
    for _, k in ipairs(ok and kids or {}) do
        if k ~= panel and k ~= tab and k ~= _G.LFGParentFramePortrait then best = Highest(k, depth - 1, best) end
    end
    return best
end
local function Above(win)
    local best = Highest(win, 8, RANK.MEDIUM)
    panel:SetFrameStrata(STRATA[best > RANK.MEDIUM and math.min(best + 1, RANK.FULLSCREEN_DIALOG) or RANK.MEDIUM])
    panel:SetFrameLevel(500)
    if panel.top then panel.top:SetFrameLevel(540) end
end

-- Their frame's top-left corner (the ring round the eye) reaches down into our page: drawn again over
-- ours, exactly where theirs is, from the page showing under ours.
-- The eye itself too, under the ring: when something of theirs sits higher than usual, our page goes above
-- that and covered the eye's lower half (his screenshot, 31 Dec).
local function Again(src, t)
    local l, tp, w, h = Num(src, "GetLeft"), Num(src, "GetTop"), Num(src, "GetWidth"), Num(src, "GetHeight")
    local pl, pt = Num(panel, "GetLeft"), Num(panel, "GetTop")
    if not (type(src) == "table" and l and tp and w and h and pl and pt) or not ns.ProfTab.CopyTexture(src, t) then t:Hide() return end
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", panel, "TOPLEFT", l - pl, tp - pt)
    t:SetSize(w, h)
    t:Show()
end
local function Corner()
    local pg = Page()
    Again(pg and pg.NineSlice and pg.NineSlice.TopLeftCorner, panel.top.corner)
    local eye = _G.LFGParentFramePortrait
    Again(type(eye) == "table" and Call(eye, "IsShown") and eye.texture or nil, panel.top.eye)
end

local function MakePanel(win)
    panel = CreateFrame("Frame", nil, win)
    panel:SetPoint("TOPLEFT", win, "TOPLEFT", 2, -21)
    panel:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -2, 3)
    panel:EnableMouse(true)
    panel:Hide()
    Above(win)
    local p = panel
    p.view, p.offset = 1, 0
    local browse = type(LFGBrowseFrame) == "table" and LFGBrowseFrame or nil

    -- Their look: the stone strip, the list's background and border, the line over the bottom buttons.
    local stone = p:CreateTexture(nil, "BACKGROUND", nil, -5)
    stone:SetPoint("TOPLEFT", 0, -4)            -- 4 down: the gold line under their title bar stays in sight
    stone:SetPoint("BOTTOMRIGHT")
    if not Their(browse and browse.Bg, stone, "groupfinder-Stat-StoneBG") then stone:SetColorTexture(0.12, 0.11, 0.1, 1) end
    local under = p:CreateTexture(nil, "BACKGROUND", nil, -6)
    under:SetAllPoints(stone)
    under:SetColorTexture(0, 0, 0, 1)
    local art = CreateFrame("Frame", nil, p)
    art:SetPoint("TOPLEFT", 2, -59)
    art:SetPoint("BOTTOMRIGHT", -2, 0)
    local inset = browse and browse.Inset
    local artBg = art:CreateTexture(nil, "BACKGROUND")
    artBg:SetPoint("TOPLEFT", 3, -3)
    artBg:SetPoint("BOTTOMRIGHT", -3, 3)
    if not Their(inset and inset.CustomBG, artBg, "groupfinder-background") then artBg:SetColorTexture(0.05, 0.05, 0.05, 1) end
    local border = art:CreateTexture(nil, "BORDER")
    border:SetPoint("TOPLEFT", 0, 2)
    border:SetPoint("BOTTOMRIGHT", 0, 0)
    if not Their(inset and inset.Border, border, "common-insideframe") then border:Hide() end
    local bar = p:CreateTexture(nil, "OVERLAY")
    bar:SetPoint("LEFT", p, "BOTTOMLEFT", 2, 58)
    bar:SetPoint("RIGHT", p, "BOTTOMRIGHT", -2, 58)
    bar:SetHeight(8)
    if not Their(browse and browse.BarMiddle, bar, "groupfinder-ScrollLine") then bar:Hide() end
    p.top = CreateFrame("Frame", nil, p)
    p.top:SetAllPoints()
    p.top.corner = p.top:CreateTexture(nil, "OVERLAY")
    p.top.eye = p.top:CreateTexture(nil, "ARTWORK")

    -- In the strip, where their dropdowns sit: the two lists.
    p.pickView, p.viewButtons = UI.Choice(p, { L.OPEN_GROUPS, L.AVAILABLE_GUILDIES }, 64, -24, { 150, 150 }, function(i)
        if i == 0 then return end
        p.view, p.offset, p.mode = i, 0, nil
        Refresh()
    end)
    p.groupsView = CreateFrame("Frame", nil, p)
    p.groupsView:SetAllPoints()
    p.availView = CreateFrame("Frame", nil, p)
    p.availView:SetAllPoints()
    p.cards, p.avail = {}, {}
    for i = 1, CARDS do
        p.cards[i] = MakeGroupCard(p, i)
        p.avail[i] = MakeAvailCard(p, i)
    end
    p.groupsEmpty = Wrapped(p.groupsView, L.NO_GROUPS, 16, LIST_Y - 8, CARD_W - 20, 40)
    p.availEmpty = Wrapped(p.availView, L.NO_AVAILABLE, 16, LIST_Y - 8, CARD_W - 20, 40)
    for _, v in ipairs({ p.groupsView, p.availView }) do
        v:EnableMouseWheel(true)
        v:SetScript("OnMouseWheel", function(_, delta) p.offset = math.max(0, p.offset - delta); Refresh() end)
    end
    p.pager = UI.Pager(p, 454 / 2 - 72, -(511 - 46), function(d) p.offset = math.max(0, p.offset + d * CARDS); Refresh() end)

    MakePostForm(p)
    MakeAvailForm(p)
    MakeMyGroup(p)

    -- Their bottom buttons' places: Start a group (or my group) on the left, I'm available on the right.
    p.groupButton = UI.Button(p, L.START_GROUP, 130, 0, 0, function()
        local want = ns.Dungeons.MyGroup() and "group" or "post"
        p.mode = p.mode ~= want and want or nil
        Refresh()
    end, 28)
    p.groupButton:ClearAllPoints()
    p.groupButton:SetPoint("BOTTOMLEFT", 19, 13)
    p.availButton = UI.Button(p, L.IM_AVAILABLE, 130, 0, 0, function()
        p.mode = p.mode ~= "avail" and "avail" or nil
        Refresh()
    end, 28)
    p.availButton:ClearAllPoints()
    p.availButton:SetPoint("BOTTOMRIGHT", -19, 13)

    p:SetScript("OnShow", function()
        Above(win)
        Corner()
        if tab then tab.selected:Show() end
        if ns.Dungeons.MyGroup() and not p.mode then p.mode = "group" end
        Refresh()
    end)
    p:SetScript("OnHide", function() if tab then tab.selected:Hide() end end)
    -- "posted 5m ago" and the time left move on while it's open.
    local since = 0
    p:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since >= 5 then since = 0; Refresh() end
    end)
    -- A mouse press on one of their tabs goes back to their page.
    pcall(p.RegisterEvent, p, "GLOBAL_MOUSE_DOWN")
    p:SetScript("OnEvent", function()
        if not p:IsShown() or Call(tab, "IsMouseOver") then return end
        local w = Win()
        for _, t in ipairs(w and ColumnTabs(w) or {}) do
            if Call(t, "IsShown") and Call(t, "IsMouseOver") then p:Hide() return end
        end
    end)
end

---------------------------------------------------------------------------------------------------
-- Filling it in

local function RefreshGroups(p)
    local D, K = ns.Dungeons, Kit()
    local list = {}
    for _, g in ipairs(D.Groups()) do list[#list + 1] = { g = g } end
    for _, r in ipairs(FinderList()) do list[#list + 1] = { r = r } end
    local now = GetServerTime()
    p.offset = math.min(p.offset, math.max(0, #list - CARDS))
    p.groupsEmpty:SetShown(#list == 0)
    p.pager.Set(p.offset + 1, math.min(#list, p.offset + CARDS), #list)
    for i, c in ipairs(p.cards) do
        local e = list[p.offset + i]
        local g, r = e and e.g, e and e.r
        c.key, c.who = g and g.key, nil
        for _, b in ipairs({ c.signT, c.signH, c.signD, c.cancel, c.whisper, c.invite }) do b:Hide() end
        c.status:SetText("")
        if g then
            local d = D.BY_KEY[g.d]
            c.name:SetText(K.LeaderLine(g.owner))
            c.title:SetText((D.AtMyLevel(g.d) and ns.GREEN or "") .. d.name .. "|r  " .. ns.GREY .. "(" .. d.min .. "-" .. d.max .. ")|r")
            local note = (g.note ~= "" and ("   |cffffffff\"" .. g.note .. "\"|r") or "")
            c.line:SetText(string.format(L.POSTED_AGO, K.Duration(now - (g.at or now))) .. note)
            K.SetSlots(c.slots, g)
            local signed = D.signed[g.key]
            if g.mine then
                c.status:SetText(ns.GOLD .. L.YOUR_GROUP .. "|r")
            elseif signed == "x" then
                c.status:SetText(ns.GREY .. L.NOT_THIS_TIME .. "|r")
            elseif signed then
                c.status:SetText(string.format(L.SIGNED_AS, K.ROLE_NAME[signed]))
                c.status:SetWidth(CARD_W - SLOT_X - 74)
                c.cancel:Show()
            else
                c.signT:SetShown((g.wt or 0) > 0)
                c.signH:SetShown((g.wh or 0) > 0)
                c.signD:SetShown((g.wd or 0) > 0)
                if not ((g.wt or 0) > 0 or (g.wh or 0) > 0 or (g.wd or 0) > 0) then c.status:SetText(ns.GREEN .. L.FULL .. "|r") end
            end
            if not signed or signed == "x" then c.status:SetWidth(CARD_W - SLOT_X - 8) end
            c:Show()
        elseif r then
            -- From their finder: who, where, how full. Signing up is theirs (their Browse tab); a guildie
            -- listed alone can be whispered or invited from here, as on our available cards.
            local m = r.guildLeader and ns.Guild.Get(r.leader)
            c.name:SetText(m and K.LeaderLine(r.leader) or (r.leader or "?"))
            c.title:SetText((r.at and ns.GREEN or "") .. r.name .. "|r")
            local mates = r.guildLeader and "" or ("  " .. string.format(r.mates == 1 and L.LFGTAB_MATES_1 or L.LFGTAB_MATES, r.mates))
            c.line:SetText(ns.GOLD .. L.LFGPAGE_IN_FINDER .. "|r" .. mates)
            c.slots.Set(nil, r.solo and 1 or r.members, nil, r.max)
            if r.solo and m then
                c.who = r.leader
                c.status:SetText("")
                c.whisper:Show()
                c.invite:Show()
            else
                c.status:SetText(r.solo and L.LFGTAB_SOLO or L.LFGPAGE_APPLY)
                c.status:SetWidth(CARD_W - SLOT_X - 8)
            end
            c:Show()
        else
            c:Hide()
        end
    end
end

local function RefreshAvail(p)
    local D, K = ns.Dungeons, Kit()
    local list = D.Available()
    local now = GetServerTime()
    p.offset = math.min(p.offset, math.max(0, #list - CARDS))
    p.availEmpty:SetShown(#list == 0)
    p.pager.Set(p.offset + 1, math.min(#list, p.offset + CARDS), #list)
    for i, c in ipairs(p.avail) do
        local e = list[p.offset + i]
        c.who = e and e.name
        if e then
            local a = e.a
            local nr = 0
            for _, r in ipairs({ "t", "h", "d" }) do
                if a.r[r] then nr = nr + 1; c.circles[nr].Set(r, "in", K.ROLE_NAME[r]) end
            end
            for k = nr + 1, 3 do c.circles[k].Set(nil, nil) end
            c.name:SetText(K.LeaderLine(e.name) .. (a.mine and ("   " .. ns.GREEN .. "(" .. L.YOU .. ")|r") or ""))
            local names = {}
            for _, k in ipairs(a.ds) do names[#names + 1] = D.Name(k) end
            c.firstDungeon, c.allDungeons = names[1], names
            c.what:SetText(L.UP_FOR .. " " .. table.concat(names, ", "))
            c.left = string.format(L.FOR_ANOTHER, K.Duration(a.u - now))
            c.note:SetText((a.note ~= "" and ("\"" .. a.note .. "\"  ") or "") .. ns.GREY .. c.left .. "|r")
            local m = ns.Guild.Get(e.name)
            c.whisper:SetShown(not a.mine and m ~= nil)
            c.invite:SetShown(not a.mine and m ~= nil)
            c.stop:SetShown(a.mine == true)
            c:Show()
        else
            c:Hide()
        end
    end
end

local function RefreshPost(f)
    local D, K = ns.Dungeons, Kit()
    f.rows.Refresh()
    local key = next(f.picked)
    local trimmed = { t = 0, h = 0, d = 0 }
    for _, r in ipairs({ "t", "h", "d" }) do
        f.need[r] = math.min(f.need[r], D.WantRoom(r, trimmed, nil, D.Size(key)))
        trimmed[r] = f.need[r]
    end
    f.roles.Refresh()
    local okD = f.dungeonLine.Set(key and (L.READY_DUNGEON .. " " .. D.Name(key)) or nil, L.READY_NO_DUNGEON)
    local okR = f.roleLine.Set(f.me and (L.READY_MY_ROLE .. " " .. K.ROLE_ICON[f.me] .. " " .. K.ROLE_NAME[f.me]) or nil, L.READY_NO_ROLE)
    local wants = {}
    for _, r in ipairs({ "t", "h", "d" }) do
        if f.need[r] > 0 then wants[#wants + 1] = f.need[r] .. " " .. K.ROLE_ICON[r] end
    end
    local okW = f.wantLine.Set(#wants > 0 and (L.READY_WANT .. " " .. table.concat(wants, ", ")) or nil, L.READY_NO_WANT)
    f.post:SetEnabled(okD and okR and okW)
end

local function RefreshAvailForm(f)
    local K = Kit()
    local a = ns.Dungeons.MyAvail()
    if a and not f.loaded then
        f.loaded = true
        for r in pairs(f.roles) do f.roles[r] = a.r[r] or false end
        wipe(f.picked)
        for _, k in ipairs(a.ds) do f.picked[k] = true end
        f.note:SetText(a.note or "")
    end
    if not a then f.loaded = false end
    for r, c in pairs(f.roleChecks) do c:SetChecked(f.roles[r]) end
    f.rows.Refresh()
    local names, roles = {}, {}
    for _, d in ipairs(ns.Dungeons.LIST) do if f.picked[d[1]] then names[#names + 1] = ns.Dungeons.Name(d[1]) end end
    for _, r in ipairs({ "t", "h", "d" }) do if f.roles[r] then roles[#roles + 1] = K.ROLE_ICON[r] end end
    local shown = table.concat(names, ", ", 1, math.min(#names, 1)) .. (#names > 1 and ("  " .. string.format(L.READY_MORE, #names - 1)) or "")
    local okD = f.dungeonLine.Set(#names > 0 and (L.READY_DUNGEONS .. " " .. shown) or nil, L.READY_NO_DUNGEONS)
    local okR = f.roleLine.Set(#roles > 0 and (L.READY_ROLES .. " " .. table.concat(roles, " ")) or nil, L.READY_NO_ROLES)
    f.go:SetEnabled(okD and okR)
    f.stop:SetEnabled(a ~= nil)
    f.go:SetText(a and L.UPDATE or L.IM_AVAILABLE)
    if a then
        f.status:SetText(ns.GREEN .. L.YOURE_AVAILABLE .. "|r " .. string.format(L.FOR_ANOTHER, K.Duration(a.u - GetServerTime())))
    else
        f.status:SetText(ns.GREY .. L.NOT_AVAILABLE .. "|r")
    end
end

local function RefreshMyGroup(f)
    local D, K = ns.Dungeons, Kit()
    local g = D.MyGroup()
    if not g then return end
    f.header:SetText(string.format(L.YOUR_GROUP_FOR, D.Name(g.d)))
    f.left:SetText(string.format(L.ENDS_IN, K.Duration(g.u - GetServerTime())))
    local want = D.Wanted()
    for r, w in pairs(f.want) do
        w.value:SetText(tostring(want[r]))
        w.minus:SetEnabled(want[r] > 0)
        w.plus:SetEnabled(D.WantRoom(r) > want[r])
    end
    local shown = D.groups[ns.me .. ":" .. g.id]
    f.slots.SetShown(shown ~= nil)
    if shown then K.SetSlots(f.slots, shown) end
    local apps = D.Applicants()
    f.noApps:SetShown(#apps == 0)
    f.apps.Set(#apps, 5 * 26, g.id, function(r, i)
        local a = apps[i]
        r.who = a.name
        r.name:SetText(K.ROLE_ICON[a.r] .. " " .. K.MemberLine(a.name))
        r.invite:SetShown(not a.joined)
        r.decline:SetShown(not a.joined)
        r.joined:SetText(a.joined and (ns.GREEN .. L.JOINED .. "|r") or "")
    end)
end

function LT.Refresh()
    local p = panel
    if not (p and p:IsShown()) then return end
    local D = ns.Dungeons
    local g = D.MyGroup()
    if g and p.mode == "post" then p.mode = "group" end
    if not g and p.mode == "group" then p.mode = nil end
    local list = p.mode == nil
    for i, b in ipairs(p.viewButtons) do
        if list and p.view == i then b:LockHighlight(); b.sel:Show() else b:UnlockHighlight(); b.sel:Hide() end
    end
    local nGroups = #D.Groups() + #FinderList()
    p.viewButtons[1]:SetText(L.OPEN_GROUPS .. " (" .. nGroups .. ")")
    p.viewButtons[2]:SetText(L.AVAILABLE_GUILDIES .. " (" .. #D.Available() .. ")")
    p.groupButton:SetText(g and L.LOOKING_FOR_MORE or L.START_GROUP)
    p.availButton:SetText(D.MyAvail() and L.YOURE_AVAILABLE or L.IM_AVAILABLE)
    if p.mode == "post" or p.mode == "group" then p.groupButton:LockHighlight() else p.groupButton:UnlockHighlight() end
    if p.mode == "avail" then p.availButton:LockHighlight() else p.availButton:UnlockHighlight() end
    p.groupsView:SetShown(list and p.view == 1)
    p.availView:SetShown(list and p.view == 2)
    p.postForm:SetShown(p.mode == "post")
    p.availForm:SetShown(p.mode == "avail")
    p.myGroup:SetShown(p.mode == "group")
    p.pager.Set(1, 1, 1)
    if list then
        if p.view == 1 then RefreshGroups(p) else RefreshAvail(p) end
    elseif p.mode == "post" then RefreshPost(p.postForm)
    elseif p.mode == "avail" then RefreshAvailForm(p.availForm)
    else RefreshMyGroup(p.myGroup) end
end

function LT.Toggle()
    if not panel then return end
    panel:SetShown(not panel:IsShown())
end
function LT.Panel() return panel end

---------------------------------------------------------------------------------------------------
-- Made once their window exists (it loads on demand), never in a fight.

-- Settings > "Our tab on the LFG window" (step 4, 15 Dec): off takes our tab off their window, and with it
-- the badge and our page (both are ours, shown only through the tab).
function LT.Enabled() return ns.settings.lfgTab ~= false and ns.Features.On("dungeons") end

local function Make()
    if not LT.Enabled() then return false end
    if tab then return true end
    local win = Win()
    if not win then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    MakeTab(win)
    MakePanel(win)
    return true
end
LT.Make = Make
function LT.Tab() return tab end

-- After the switch changes: off hides ours, on makes it (if their window has loaded) and shows it.
function LT.Apply()
    if not LT.Enabled() then
        if panel then panel:Hide() end
        if tab then tab:Hide() end
        return
    end
    if Make() then
        tab:Show()
        Place()
        Badge()
    end
end

ns.OnEvent("ADDON_LOADED", function(name) if name == "Blizzard_GroupFinder_VanillaStyle" then Make() end end)
ns.Listen("LOGIN", function() Make() end)
ns.OnEvent("PLAYER_REGEN_ENABLED", function()
    if not tab and Win() then Make() end
    if readAfterFight then ReadFinder(); Badge(); LT.Refresh() end
end)
ns.OnEvent("PLAYER_LEVEL_UP", function() C_Timer.After(1, Badge) end)
ns.Listen("DUNGEONS", function() Badge(); LT.Refresh() end)
ns.Listen("ROSTER", function() LT.Refresh() end)
ns.OnEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED", function() ReadFinder(); Badge(); LT.Refresh() end)
-- One update per result can come in a burst: read them all once, a second after the first (review, 15 Dec).
local updatePending = false
ns.OnEvent("LFG_LIST_SEARCH_RESULT_UPDATED", function()
    if finder.at <= 0 or updatePending then return end
    updatePending = true
    C_Timer.After(1, function()
        updatePending = false
        ns.Safe(function() ReadFinder(); Badge(); LT.Refresh() end)
    end)
end)
