-- Guild marks in Blizzard's own Looking For Group lists (step 3, 15 Dec; places checked in game with the
-- test marks, /ynmdev "LFG window", and his answers in private/PLAN_groupfinder.md):
--   Listing page: the round crest to the left of a dungeon's tick box when a guild group is open for it
--     (posted in our Dungeons tab, or a guildie's listing in their finder); hovering it says who leads
--     it and who they're looking for.
--   Browse page, groups: the crest at the right of the card when a guildie is in the group (the game's
--     numGuildMates, or a guildie's name), and a gold ring round a guildie's role circle when we know
--     their role (the leader's, and other members' when the game gives their names).
--   Browse page, players listed alone: the crest at the right of the card when they're a guildie.
--   Never on my own listing (hasSelf), never on a delisted (greyed-out) one.
-- Nothing of theirs is changed: our marks are our own frames on a holder that is a child of their window,
-- placed against their rows, redrawn a few times a second while the window shows.
local ADDON, ns = ...
local L = ns.L

local LM = {}
ns.LFGMarks = LM

-- The tab's icon: the crest with a soft gold glow round it, the crest 50 of its 64 pixels (15 Dec, his ask:
-- "give them both gold glows like the tab button icon"). Sizes below are the crest's; the image is bigger.
local CREST = "Interface\\AddOns\\YeahNahMate\\Media\\crestglow"
local GLOW = 64 / 50
local RING = "Interface\\AddOns\\YeahNahMate\\Media\\goldring"
local EMPTY = "groupfinder-icon-emptyslot"
local ROLE_ORDER = { "TANK", "HEALER", "DAMAGER" }   -- their order, left to right
local EVERY = 0.25

local holder
local pool, used = {}, 0

local function Win() return type(LFGParentFrame) == "table" and LFGParentFrame or nil end
local function Call(obj, method, ...)
    local fn = type(obj) == "table" and obj[method]
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, obj, ...)
    if not ok then return nil end
    return a, b, c
end
local function Num(f, method) return ns.Public(Call(f, method), "number") end
local function FirstName(name) return (name or ""):match("^%S+") or name end

-- Settings > "Guild marks in LFG lists" (step 4, 15 Dec); read every redraw, so it takes effect at once.
function LM.On() return ns.settings.lfgMarks ~= false and ns.Features.On("dungeons") end

---------------------------------------------------------------------------------------------------
-- Who's a guildie in one of their results

local function Guildie(key) return key ~= nil and key ~= ns.me and ns.Guild.IsMember(key) end

local function Api(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if not ok then return nil end
    return v               -- not `ok and v or nil`: that tests v, an error if it's secret
end

-- nil (no mark), or { solo, roles = { TANK = n, ... guildies whose role we know } }.
function LM.Result(id)
    local api = C_LFGList
    if type(api) ~= "table" then return nil end
    local info = Api(api.GetSearchResultInfo, id)
    if type(info) ~= "table" then return nil end
    -- Secret in a fight: comparing one is an error (16 Dec), so ask first, and leave it unmarked.
    local delisted, mine = info.isDelisted, info.hasSelf
    if ns.IsSecret(delisted) or ns.IsSecret(mine) or ns.IsTrue(delisted) or ns.IsTrue(mine) then return nil end
    local members = ns.Public(info.numMembers, "number") or 1
    local leader = ns.Key(ns.Public(info.leaderName, "string"))
    local r = { solo = members <= 1, roles = {} }
    local any = (ns.Public(info.numGuildMates, "number") or 0) > 0
    local function Add(role)
        role = ns.Public(role, "string")
        if role and role ~= "" then r.roles[role] = (r.roles[role] or 0) + 1 end
    end
    local leaderSeen = false
    for i = 1, members do
        local m = Api(api.GetSearchResultPlayerInfo, id, i)
        local key = type(m) == "table" and ns.Key(ns.Public(m.name, "string"))
        if key then
            if key == leader or ns.IsTrue(m.isLeader) then leaderSeen = true end
            if Guildie(key) then any = true; Add(m.assignedRole) end
        end
    end
    if Guildie(leader) then
        any = true
        if not leaderSeen then
            local li = Api(api.GetSearchResultLeaderInfo, id)
            Add(type(li) == "table" and li.assignedRole)
        end
    end
    return any and r or nil
end

-- The guild's open groups for one of our dungeons: ours (not mine) and the finder's, as tooltip lines.
function LM.GroupsFor(key)
    local out = {}
    if not key then return out end
    local LT = ns.LFGTab
    for _, g in ipairs(ns.Dungeons.Groups()) do
        if g.d == key and not g.mine then out[#out + 1] = { FirstName(g.owner), LT.Wanted(g) } end
    end
    for _, f in ipairs(LT.FinderList()) do
        if f.d == key then
            local who = f.guildLeader and FirstName(f.leader)
                or string.format(f.mates == 1 and L.LFGTAB_MATES_1 or L.LFGTAB_MATES, f.mates)
            out[#out + 1] = { who, f.solo and L.LFGTAB_SOLO or string.format(L.LFGTAB_MEMBERS, f.members, f.max) }
        end
    end
    return out
end

---------------------------------------------------------------------------------------------------
-- Drawing

local function Tip(self)
    if not (self.key and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.Dungeons.Name(self.key))
    for _, line in ipairs(LM.GroupsFor(self.key)) do
        GameTooltip:AddDoubleLine(line[1], line[2], 1, 0.82, 0, 0.85, 0.85, 0.85)
    end
    -- "Click our crest tab" only while our tab is there (Settings can take it off).
    if not (ns.LFGTab and ns.LFGTab.Enabled) or ns.LFGTab.Enabled() then
        GameTooltip:AddLine(L.LFGMARK_TIP, 0.62, 0.62, 0.62, true)
    end
    GameTooltip:Show()
end

local function Mark(kind)
    used = used + 1
    local m = pool[used]
    if not m then
        m = CreateFrame("Frame", nil, holder)
        m.tex = m:CreateTexture(nil, "OVERLAY")
        m.tex:SetAllPoints()
        m.round = ns.UI.Tabard.Round(m, m.tex, 18, "glow", "OVERLAY")
        m:SetScript("OnEnter", Tip)
        m:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        pool[used] = m
    end
    m.tex:SetTexture(kind == "ring" and RING or CREST)
    m.key = nil
    m:EnableMouse(false)
    m:ClearAllPoints()
    return m
end

local function Put(kind, size, rel, point, relPoint, x, y)
    local m = Mark(kind)
    m.round.Set(kind ~= "ring", size)
    if kind ~= "ring" then size = math.floor(size * GLOW + 0.5) end
    m:SetSize(size, size)
    m:SetPoint(point, rel, relPoint, x, y)
    m:SetFrameLevel((Num(rel, "GetFrameLevel") or 1) + 10)
    m:Show()
    return m
end

local function Rows(box, fn)
    if box and type(box.ForEachFrame) == "function" and Call(box, "IsVisible") then pcall(box.ForEachFrame, box, fn) end
end
local function Data(row)
    local node = Call(row, "GetElementData")
    if type(node) ~= "table" then return nil end
    local d = Call(node, "GetData")
    return type(d) == "table" and d or node
end
-- Only rows wholly inside the list: one half scrolled out would leave a mark hanging over the edge.
local function Inside(row, box)
    local t, b, bt, bb = Num(row, "GetTop"), Num(row, "GetBottom"), Num(box, "GetTop"), Num(box, "GetBottom")
    return t and b and bt and bb and t <= bt + 1 and b >= bb - 1 and Call(row, "IsVisible")
end

-- Their dungeon row -> our key (their name, else the activity's).
local function RowDungeon(d)
    local LT = ns.LFGTab
    local key = LT.DungeonFor(ns.Public(d.name, "string"))
    if key or not d.activityID then return key end
    local a = C_LFGList and Api(C_LFGList.GetActivityInfoTable, d.activityID)
    return type(a) == "table" and LT.DungeonFor(ns.Public(a.fullName, "string")) or nil
end

local function Listing()
    local av = type(LFGListingFrame) == "table" and LFGListingFrame.ActivityView
    local box = av and av.ScrollBox
    Rows(box, function(row)
        local d = Data(row)
        if not (d and d.activityID and row.CheckButton and Inside(row, box)) then return end
        local key = RowDungeon(d)
        if key and #LM.GroupsFor(key) > 0 then
            -- Centred between the row's left edge and the tick box (his ask, 15 Dec).
            local rl, cl = Num(row, "GetLeft"), Num(row.CheckButton, "GetLeft")
            local m = (rl and cl and cl > rl) and Put("crest", 18, row, "CENTER", "LEFT", (cl - rl) / 2, 0)
                or Put("crest", 18, row.CheckButton, "RIGHT", "LEFT", -2, 0)
            m.key = key
            m:EnableMouse(true)
        end
    end)
end

-- A guildie's role circles: their circles run tanks, healers, damage, then empty places, left to right
-- (Icons[1] is the rightmost), so a guildie's role is one of that role's circles.
local function Rings(row, r)
    local en = row.DataDisplay and row.DataDisplay.Enumerate
    if not (en and Call(en, "IsShown") and type(en.Icons) == "table") then return end
    local shown = {}
    for i = #en.Icons, 1, -1 do
        local ic = en.Icons[i]
        if Call(ic, "IsShown") then shown[#shown + 1] = ic end
    end
    local byRole = {}
    local function Role(ic)
        local a = ns.Public(Call(ic, "GetAtlas"), "string") or ""
        if a == EMPTY then return nil end
        a = a:lower()
        if a:find("tank") then return "TANK" end
        if a:find("heal") then return "HEALER" end
        if a:find("dps") or a:find("damage") then return "DAMAGER" end
        return nil
    end
    for _, ic in ipairs(shown) do
        local role = Role(ic)
        if role then byRole[role] = byRole[role] or {}; table.insert(byRole[role], ic) end
    end
    for _, role in ipairs(ROLE_ORDER) do
        local list = byRole[role] or {}
        for i = 1, math.min(r.roles[role] or 0, #list) do
            local w = Num(list[i], "GetWidth") or 24
            Put("ring", w + 4, list[i], "CENTER", "CENTER", 0, 0)
        end
    end
end

local function Browse()
    local box = type(LFGBrowseFrame) == "table" and LFGBrowseFrame.ScrollBox
    Rows(box, function(row)
        local d = Data(row)
        if not (d and d.resultID and Inside(row, box)) then return end
        local r = LM.Result(d.resultID)
        if not r then return end
        if not r.solo then Rings(row, r) end
        Put("crest", 22, row, "RIGHT", "RIGHT", -16, 0)   -- in off the card's edge (his ask, 15 Dec)
    end)
end

function LM.Draw()
    -- In a fight the marks stay as they were: their lists' answers can be secret then (16 Dec).
    if InCombatLockdown and ns.IsTrue(InCombatLockdown()) then return used end
    used = 0
    local win = Win()
    local LT = ns.LFGTab
    local ours = LT and LT.Panel and LT.Panel()
    if holder and LM.On() and win and Call(win, "IsVisible") and not (ours and ours:IsShown()) then
        Listing()
        Browse()
    end
    for i = used + 1, #pool do pool[i]:Hide() end
    return used
end
function LM.Count() return used end
function LM.Pool() return pool end

local function Make()
    if holder then return true end
    local win = Win()
    if not win or (InCombatLockdown and InCombatLockdown()) then return false end
    holder = CreateFrame("Frame", nil, win)
    holder:SetAllPoints(win)
    -- Runs only while their window shows (a child's OnUpdate stops when it's hidden).
    local since = 0
    holder:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since >= EVERY then since = 0; ns.Safe(LM.Draw) end
    end)
    holder:SetScript("OnHide", function() for _, m in ipairs(pool) do m:Hide() end end)
    return true
end
LM.Make = Make

ns.OnEvent("ADDON_LOADED", function(name) if name == "Blizzard_GroupFinder_VanillaStyle" then Make() end end)
ns.Listen("LOGIN", function() Make() end)
ns.OnEvent("PLAYER_REGEN_ENABLED", function() if not holder and Win() then Make() end end)
