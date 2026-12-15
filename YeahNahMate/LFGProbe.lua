-- Looking For Group window probe (private/PLAN_groupfinder.md, 15 Dec): what we need before putting our own
-- side tab, a count badge and guild marks on Blizzard's Looking For Group window. Dev only: the CurseForge
-- build leaves all of this out.
--
-- The window (Forever's Blizzard_GroupFinder_VanillaStyle, Gethe/wow-ui-source branch forever, read 15 Dec):
-- LFGParentFrame with side tabs ListingTab / BrowsingTab / WhoListingTab and pages LFGListingFrame (dungeon
-- list: ActivityView.ScrollBox, rows with CheckButton, element data { buttonType, activityID, name }),
-- LFGBrowseFrame (ScrollBox; result rows' element data { resultID }, dividers { dividerType }; a card's
-- DataDisplay.Enumerate.Icons are the role circles, drawn from role COUNTS, not per member) and
-- LFGWhoListFrame. Names come from C_LFGList.GetSearchResultInfo(id).leaderName and
-- GetSearchResultPlayerInfo(id, i).name.
--
-- /ynm dev lfgprobe            With the window open: frame names, protected or not, side tabs and where they
--                              sit, the page showing, the dungeon rows (activity IDs, checkbox place, which of
--                              our dungeons they are), the browse rows (groups / players, role circles, can
--                              names and roles be read, how many are guildies). Reads only.
-- /ynm dev lfgprobe hover      For 20 s, notes every frame under the mouse.
-- /ynm dev lfgprobe watch      For 5 minutes, notes any blocked action and counts the window's events: list
--                              yourself, browse, refresh, send a message, invite.
-- /ynm dev lfgprobe marks on|off   Test marks on EVERY row (not only guildies, to judge the places): the round
--                              crest left of each dungeon checkbox, a gold ring on every role circle and the
--                              crest right of the circles on group cards, the crest on the right of player cards.
--                              Our own frames, anchored to their rows; nothing of theirs is changed.
--
-- Answers go to YeahNahMateDB.ideaprobe.lfgwin (saved at /reload). No one's name or text is kept: only
-- counts, frame names, dungeon (activity) names and numbers.
local ADDON, ns = ...

--@do-not-package@
local function Secret(v) return issecretvalue and issecretvalue(v) or false end
local function Store()
    YeahNahMateDB.ideaprobe = YeahNahMateDB.ideaprobe or {}
    local s = YeahNahMateDB.ideaprobe
    s.lfgwin = s.lfgwin or {}
    return s.lfgwin
end

local LP = {}
ns.LFGProbe = LP

local CREST = "Interface\\AddOns\\YeahNahMate\\Media\\crest"
local RING = "Interface\\AddOns\\YeahNahMate\\Media\\goldring"

local function Call(obj, method, ...)
    local fn = type(obj) == "table" and obj[method]
    if type(fn) ~= "function" then return nil, "no " .. method end
    local ok, a, b, c, d = pcall(fn, obj, ...)
    if not ok then return nil, "error: " .. tostring(a) end
    return a, b, c, d
end
local function Num(f, method)
    local v = Call(f, method)
    if type(v) ~= "number" or Secret(v) then return nil end
    return v
end
local function DebugName(f)
    local n = Call(f, "GetDebugName")
    if type(n) == "string" and not Secret(n) and n ~= "" then return n end
    n = Call(f, "GetName")
    return (type(n) == "string" and not Secret(n)) and n or "(no name)"
end
local function Frameish(v) return type(v) == "table" and type(v.GetObjectType) == "function" end
local function Loaded(name)
    if not (C_AddOns and C_AddOns.IsAddOnLoaded) then return "?" end
    local ok, v = pcall(C_AddOns.IsAddOnLoaded, name)
    return ok and (v and "loaded" or "not loaded") or "?"
end

local function Win() return type(LFGParentFrame) == "table" and LFGParentFrame or nil end

-- Where a frame sits against another: "wxh at x,y" from its top left, and outside its edge or not.
local function Place(f, win)
    local l, t, w, h = Num(f, "GetLeft"), Num(f, "GetTop"), Num(f, "GetWidth"), Num(f, "GetHeight")
    if not (l and t and w and h) then return "not placed" end
    local s = string.format("%dx%d", w, h)
    local wl, wt, wr = Num(win, "GetLeft"), Num(win, "GetTop"), Num(win, "GetRight")
    if wl and wt and wr then
        s = s .. string.format(" at %d,%d", l - wl, wt - t)
        if l >= wr - 2 then s = s .. " (outside, right)" elseif l + w <= wl + 2 then s = s .. " (outside, left)" end
    end
    return s
end

-- Is this name a guildie (nil: can't tell, e.g. secret or missing)?
local function IsGuildie(name)
    if type(name) ~= "string" or Secret(name) or name == "" then return nil end
    local key = ns.Key(name)
    if key and ns.Guild and ns.Guild.IsMember and ns.Guild.IsMember(key) then return true end
    return false
end

-- A plain table's simple fields, as "k=type" (or the value for numbers and booleans): no names kept.
local function Shape(t, keepStrings)
    if type(t) ~= "table" then return type(t) end
    local bits = {}
    for k, v in pairs(t) do
        local s
        if Secret(v) then s = "SECRET"
        elseif type(v) == "number" or type(v) == "boolean" then s = tostring(v)
        elseif type(v) == "string" then s = keepStrings and v:sub(1, 40) or ("str" .. #v)
        else s = type(v) end
        bits[#bits + 1] = tostring(k) .. "=" .. s
    end
    table.sort(bits)
    return table.concat(bits, ",")
end

local function ScrollRows(box, fn)
    if not (box and type(box.ForEachFrame) == "function") then return false end
    pcall(box.ForEachFrame, box, fn)
    return true
end
local function RowData(row)
    local node = Call(row, "GetElementData")
    if type(node) ~= "table" then return nil end
    local data = Call(node, "GetData")
    if type(data) == "table" then return data end
    return node
end

-- Our dungeons by lower-case name, to see whether the game's activities match them.
local function OurDungeon(name)
    if type(name) ~= "string" or not (ns.Dungeons and ns.Dungeons.BY_KEY) then return nil end
    local want = name:lower()
    for key, d in pairs(ns.Dungeons.BY_KEY) do
        if type(d.name) == "string" and d.name:lower() == want then return key end
    end
    return nil
end

---------------------------------------------------------------------------------------------------
-- The snapshot

local function Listing(win, out)
    local lf = LFGListingFrame
    local av = type(lf) == "table" and lf.ActivityView or nil
    local box = av and av.ScrollBox
    out.listing = { frame = lf and "yes" or "no", shown = lf and Call(lf, "IsShown") and true or false,
        activityView = av and (Call(av, "IsShown") and "shown" or "hidden") or "no", scrollbox = box and "yes" or "no",
        protected = lf and tostring(Call(lf, "IsProtected")) or "-" }
    if not box then return end
    local groups, acts, matched, unmatched, sample = 0, 0, 0, {}, {}
    ScrollRows(box, function(row)
        local d = RowData(row)
        if not d then return end
        if d.activityID then
            acts = acts + 1
            local info = C_LFGList and C_LFGList.GetActivityInfoTable and select(2, pcall(C_LFGList.GetActivityInfoTable, d.activityID))
            local name = type(info) == "table" and (info.fullName or info.shortName) or d.name
            local ours = OurDungeon(name) or OurDungeon(d.name)
            if ours then matched = matched + 1 elseif #unmatched < 20 then unmatched[#unmatched + 1] = tostring(name) end
            if #sample < 3 then
                local cb = row.CheckButton
                local rl, cl = Num(row, "GetLeft"), cb and Num(cb, "GetLeft")
                sample[#sample + 1] = {
                    data = Shape(d, true), info = Shape(info, true), ours = ours,
                    row = Place(row, win), check = cb and Place(cb, win) or "no CheckButton",
                    roomLeftOfCheck = (rl and cl) and (cl - rl) or nil,
                    parts = (function() local k = {}
                        for n, v in pairs(row) do if type(n) == "string" and Frameish(v) then k[#k + 1] = n end end
                        table.sort(k) return table.concat(k, ",") end)(),
                    protected = tostring(Call(row, "IsProtected")),
                }
            end
        else
            groups = groups + 1
        end
    end)
    out.listing.headers, out.listing.dungeonRows, out.listing.matchedOurs = groups, acts, matched
    out.listing.unmatched, out.listing.sample = unmatched, sample
end

local function Browse(win, out)
    local bf = LFGBrowseFrame
    local box = type(bf) == "table" and bf.ScrollBox or nil
    out.browse = { frame = bf and "yes" or "no", shown = bf and Call(bf, "IsShown") and true or false,
        scrollbox = box and "yes" or "no", protected = bf and tostring(Call(bf, "IsProtected")) or "-" }
    local api = C_LFGList or {}
    -- Every result the window holds (not only the rows in view).
    local total, results = nil, nil
    if type(api.GetFilteredSearchResults) == "function" then
        local ok, n, list = pcall(api.GetFilteredSearchResults)
        if ok then total, results = n, list end
    end
    if type(results) ~= "table" and type(api.GetSearchResults) == "function" then
        local ok, n, list = pcall(api.GetSearchResults)
        if ok then total, results = n, list end
    end
    local r = { total = Secret(total) and "SECRET" or total, groups = 0, players = 0, delisted = 0,
        leaderReadable = 0, leaderSecret = 0, leaderMissing = 0, leaderGuildie = 0,
        memberReadable = 0, memberSecret = 0, memberMissing = 0, memberGuildie = 0, roleReadable = 0,
        groupsWithGuildie = 0 }
    for i, id in ipairs(type(results) == "table" and results or {}) do
        if i > 100 then break end
        local ok, info = pcall(api.GetSearchResultInfo, id)
        if ok and type(info) == "table" then
            if not r.infoShape then r.infoShape = Shape(info) end
            local n = ns.Public(info.numMembers, "number") or 0
            if n > 1 then r.groups = r.groups + 1 else r.players = r.players + 1 end
            if info.isDelisted == true then r.delisted = r.delisted + 1 end
            local ln = info.leaderName
            if ln == nil then r.leaderMissing = r.leaderMissing + 1
            elseif Secret(ln) then r.leaderSecret = r.leaderSecret + 1
            else r.leaderReadable = r.leaderReadable + 1 end
            local any = IsGuildie(ln) == true
            if any then r.leaderGuildie = r.leaderGuildie + 1 end
            for m = 1, math.min(n, 10) do
                local ok2, mi = pcall(api.GetSearchResultPlayerInfo, id, m)
                if ok2 and type(mi) == "table" then
                    if not r.memberShape then r.memberShape = Shape(mi) end
                    if mi.name == nil then r.memberMissing = r.memberMissing + 1
                    elseif Secret(mi.name) then r.memberSecret = r.memberSecret + 1
                    else r.memberReadable = r.memberReadable + 1 end
                    if type(mi.assignedRole) == "string" and not Secret(mi.assignedRole) then r.roleReadable = r.roleReadable + 1 end
                    if IsGuildie(mi.name) == true then r.memberGuildie = r.memberGuildie + 1; any = true end
                elseif not r.memberShape then
                    r.memberShape = ok2 and type(mi) or ("error: " .. tostring(mi))
                end
            end
            if any and n > 1 then r.groupsWithGuildie = r.groupsWithGuildie + 1 end
            if i == 1 and type(api.GetSearchResultMemberCounts) == "function" then
                local ok3, mc = pcall(api.GetSearchResultMemberCounts, id)
                r.countsShape = ok3 and Shape(mc) or "error"
            end
            if i == 1 and type(api.GetSearchResultLeaderInfo) == "function" then
                local ok4, li = pcall(api.GetSearchResultLeaderInfo, id)
                r.leaderInfoShape = ok4 and Shape(li) or "error"
            end
        end
    end
    out.browse.results = r
    -- The rows in view: cards and dividers, the role circles' place and look.
    if not box then return end
    local rows = { cards = 0, dividers = 0, other = 0, sample = {} }
    ScrollRows(box, function(row)
        local d = RowData(row)
        if type(d) == "table" and d.resultID then
            rows.cards = rows.cards + 1
            if #rows.sample < 4 then
                local dd = row.DataDisplay
                local en = dd and dd.Enumerate
                local icons = {}
                for k, ic in ipairs(type(en) == "table" and type(en.Icons) == "table" and en.Icons or {}) do
                    if Call(ic, "IsShown") then
                        local a = Call(ic, "GetAtlas")
                        icons[#icons + 1] = k .. ":" .. (type(a) == "string" and not Secret(a) and a or "?") .. " " .. Place(ic, row)
                    end
                end
                local parts = {}
                for n, v in pairs(row) do if type(n) == "string" and Frameish(v) then parts[#parts + 1] = n end end
                table.sort(parts)
                rows.sample[#rows.sample + 1] = { row = Place(row, win), parts = table.concat(parts, ","),
                    dataDisplay = dd and Place(dd, row) or "none", enumerate = en and (Call(en, "IsShown") and "shown" or "hidden") or "none",
                    solo = dd and dd.Solo and (Call(dd.Solo, "IsShown") and "shown" or "hidden") or "none",
                    icons = icons, protected = tostring(Call(row, "IsProtected")),
                    nameColour = row.Name and (function() local cr, cg, cb = Call(row.Name, "GetTextColor")
                        return type(cr) == "number" and string.format("%.2f,%.2f,%.2f", cr, cg, cb) or "?" end)() or "-" }
            end
        elseif type(d) == "table" and d.dividerType then rows.dividers = rows.dividers + 1
        else rows.other = rows.other + 1 end
    end)
    out.browse.rows = rows
end

local function Snapshot()
    local out = { at = date("%H:%M:%S"), version = ns.VERSION, fn = {} }
    out.addon = Loaded("Blizzard_GroupFinder_VanillaStyle")
    out.lfgForever = type(_G.LFGForeverFrame) == "table" and "yes (another addon's window)" or "no"
    for _, k in ipairs({ "GetFilteredSearchResults", "GetSearchResults", "GetSearchResultInfo", "GetSearchResultPlayerInfo",
        "GetSearchResultMemberInfo", "GetSearchResultMemberCounts", "GetSearchResultLeaderInfo", "GetActivityInfoTable",
        "GetActiveEntryInfo", "HasActiveEntryInfo", "GetAvailableActivities", "Search", "CreateListing", "ApplyToGroup" }) do
        out.fn["C_LFGList." .. k] = (C_LFGList and type(C_LFGList[k]) == "function") and "yes" or "no"
    end
    local win = Win()
    out.window = win and "LFGParentFrame" or "none"
    if win then
        out.shown = Call(win, "IsShown") and true or false
        out.size = Place(win, win)
        out.protected = tostring(Call(win, "IsProtected"))
        out.forbidden = tostring(Call(win, "IsForbidden"))
        out.selectedTab = ns.Public(rawget(win, "selectedTab"), "number")
        out.strata = tostring(Call(win, "GetFrameStrata"))
        out.tabs = {}
        for _, k in ipairs({ "ListingTab", "BrowsingTab", "WhoListingTab" }) do
            local t = rawget(win, k)
            if type(t) == "table" then
                local parts = {}
                for n, v in pairs(t) do if type(n) == "string" and Frameish(v) then parts[#parts + 1] = n end end
                table.sort(parts)
                out.tabs[k] = (Call(t, "IsShown") and "shown " or "hidden ") .. Place(t, win) .. " protected " .. tostring(Call(t, "IsProtected"))
                    .. " parts " .. table.concat(parts, ",")
            else
                out.tabs[k] = "missing"
            end
        end
        out.children = {}
        local ok, kids = pcall(function() return { win:GetChildren() } end)
        for _, k in ipairs(ok and kids or {}) do
            out.children[#out.children + 1] = DebugName(k) .. " [" .. tostring(Call(k, "GetObjectType")) .. "] "
                .. (Call(k, "IsShown") and "shown " or "hidden ") .. Place(k, win)
        end
        Listing(win, out)
        Browse(win, out)
    end
    Store().snap = out
    LP.snap = out
    local outside = 0
    for _, c in ipairs(out.children or {}) do if c:find("outside", 1, true) then outside = outside + 1 end end
    local b = out.browse and out.browse.results
    out.summary = string.format("%s (%s, tab %s, protected %s); %d children, %d outside its edge; dungeon rows %s (%s ours); "
        .. "results %s: %s groups, %s players, leaders readable %s / secret %s, members readable %s, guildies %s",
        out.window, out.shown and "shown" or "not shown", tostring(out.selectedTab), tostring(out.protected), #(out.children or {}), outside,
        tostring(out.listing and out.listing.dungeonRows or "-"), tostring(out.listing and out.listing.matchedOurs or "-"),
        tostring(b and b.total or "-"), tostring(b and b.groups or "-"), tostring(b and b.players or "-"),
        tostring(b and b.leaderReadable or "-"), tostring(b and b.leaderSecret or "-"), tostring(b and b.memberReadable or "-"),
        tostring(b and (b.leaderGuildie + b.memberGuildie) or "-"))
    ns.Print("LFG window probe: " .. out.summary .. ". /reload saves.")
    return out
end

---------------------------------------------------------------------------------------------------
-- Hover: what's under the mouse, for 20 s.

local hoverTicker
local function Hover()
    if hoverTicker then hoverTicker:Cancel() end
    local s = Store()
    s.hover = { at = date("%H:%M:%S"), seen = {} }
    local seen, n = {}, 0
    hoverTicker = C_Timer.NewTicker(0.25, function()
        n = n + 1
        local f
        if GetMouseFoci then
            local ok, list = pcall(GetMouseFoci)
            f = ok and type(list) == "table" and list[1] or nil
        elseif GetMouseFocus then
            local ok, v = pcall(GetMouseFocus)
            f = ok and v or nil
        end
        if f and not seen[f] then
            seen[f] = true
            local win = Win()
            local parent = Call(f, "GetParent")
            local line = DebugName(f) .. " [" .. tostring(Call(f, "GetObjectType")) .. "] " .. (win and Place(f, win) or "")
                .. " parent " .. (parent and DebugName(parent) or "none") .. " protected " .. tostring(Call(f, "IsProtected"))
            table.insert(s.hover.seen, line)
            print("|cff33ff99YNM hover|r " .. line)
        end
        if n >= 80 then
            hoverTicker:Cancel(); hoverTicker = nil
            ns.Print("Hover watch done: " .. #s.hover.seen .. " frames noted. /reload saves.")
        end
    end)
    ns.Print("Hover watch on for 20 s: point at each side tab, a dungeon checkbox, a group card's role circles and a player card.")
end

---------------------------------------------------------------------------------------------------
-- Watch: blocked actions and the window's events, for 5 minutes.

local watchFrame = CreateFrame("Frame")
local watchUntil = 0
local EVENTS = { "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_RESULT_UPDATED",
    "LFG_LIST_ACTIVE_ENTRY_UPDATE", "LFG_LIST_APPLICANT_LIST_UPDATED", "LFG_LIST_APPLICANT_UPDATED", "LFG_LIST_SEARCH_FAILED",
    "LFG_LIST_AVAILABILITY_UPDATE", "LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS", "LFG_LIST_ENTRY_EXPIRED_TIMEOUT", "GROUP_ROSTER_UPDATE" }
watchFrame:SetScript("OnEvent", function(_, ev, who, what)
    if GetTime() > watchUntil then return end
    local w = Store().watch
    if not w then return end
    w.events[ev] = (w.events[ev] or 0) + 1
    if ev == "ADDON_ACTION_BLOCKED" or ev == "ADDON_ACTION_FORBIDDEN" then
        local line = ev .. ": " .. tostring(who) .. " " .. tostring(what)
        w.blocked = w.blocked or {}
        table.insert(w.blocked, line)
        ns.Print("|cffff5555" .. line .. "|r")
    end
end)
local function Watch()
    local s = Store()
    s.watch = { at = date("%H:%M:%S"), events = {} }
    watchUntil = GetTime() + 300
    for _, ev in ipairs(EVENTS) do pcall(watchFrame.RegisterEvent, watchFrame, ev) end
    C_Timer.After(301, function()
        for _, ev in ipairs(EVENTS) do pcall(watchFrame.UnregisterEvent, watchFrame, ev) end
        local w = Store().watch
        if w then w.done = date("%H:%M:%S") end
        ns.Print("LFG watch done: " .. LP.WatchSummary() .. ". /reload saves.")
    end)
    ns.Print("LFG watch on for 5 minutes: list yourself, browse and refresh, send a message, invite someone. Red lines = blocked.")
end
function LP.WatchSummary()
    local w = Store().watch
    if not w then return "not run" end
    local n = 0
    for _, c in pairs(w.events) do n = n + c end
    return string.format("%s%s: %d events, %s", w.at, w.done and (" to " .. w.done) or " (running)", n,
        w.blocked and ("|cffff5555" .. #w.blocked .. " blocked|r") or "nothing blocked")
end

---------------------------------------------------------------------------------------------------
-- Test marks on every row: where they'd sit, and whether anything gets blocked with them there.

local holder, pool, ticker = nil, {}, nil
local function Mark(i, kind)
    local m = pool[i]
    if not m then
        m = CreateFrame("Frame", nil, holder)
        m.tex = m:CreateTexture(nil, "OVERLAY")
        m.tex:SetAllPoints()
        pool[i] = m
    end
    m.tex:SetTexture(kind == "ring" and RING or CREST)
    m:ClearAllPoints()
    return m
end
local function DrawMarks()
    local win = Win()
    local used = 0
    if not (Store().marks and win and Call(win, "IsVisible")) then
        for _, m in ipairs(pool) do m:Hide() end
        return 0
    end
    local function Put(kind, size, point, rel, relPoint, x, y)
        used = used + 1
        local m = Mark(used, kind)
        m:SetSize(size, size)
        m:SetPoint(point, rel, relPoint, x, y)
        m:SetFrameLevel((Num(rel, "GetFrameLevel") or 1) + 10)
        m:Show()
    end
    -- Inside the list only (a row half scrolled out would leave a mark hanging).
    local function Inside(row, box)
        local t, b, bt, bb = Num(row, "GetTop"), Num(row, "GetBottom"), Num(box, "GetTop"), Num(box, "GetBottom")
        return t and b and bt and bb and t <= bt + 1 and b >= bb - 1 and Call(row, "IsVisible")
    end
    local av = LFGListingFrame and LFGListingFrame.ActivityView
    local lbox = av and av.ScrollBox
    if lbox and Call(lbox, "IsVisible") then
        ScrollRows(lbox, function(row)
            local d = RowData(row)
            if d and d.activityID and row.CheckButton and Inside(row, lbox) then
                Put("crest", 18, "RIGHT", row.CheckButton, "LEFT", -2, 0)
            end
        end)
    end
    local bbox = LFGBrowseFrame and LFGBrowseFrame.ScrollBox
    if bbox and Call(bbox, "IsVisible") then
        ScrollRows(bbox, function(row)
            local d = RowData(row)
            if not (d and d.resultID and Inside(row, bbox)) then return end
            local en = row.DataDisplay and row.DataDisplay.Enumerate
            if en and Call(en, "IsShown") and type(en.Icons) == "table" then
                for _, ic in ipairs(en.Icons) do
                    if Call(ic, "IsShown") then
                        local a = Call(ic, "GetAtlas")
                        if a ~= "groupfinder-icon-emptyslot" then
                            local w = Num(ic, "GetWidth") or 24
                            Put("ring", w + 4, "CENTER", ic, "CENTER", 0, 0)
                        end
                    end
                end
            end
            Put("crest", 22, "RIGHT", row, "RIGHT", -8, 0)
        end)
    end
    for i = used + 1, #pool do pool[i]:Hide() end
    return used
end
local function Marks(on)
    local s = Store()
    s.marks = on or nil
    if on then
        local win = Win()
        if not win then ns.Print("Open the Looking For Group window first (it loads the first time it opens).") s.marks = nil return end
        if not holder then
            holder = CreateFrame("Frame", nil, win)
            holder:SetAllPoints(win)
        end
        if not ticker then ticker = C_Timer.NewTicker(0.3, function() ns.Safe(DrawMarks) end) end
        s.marksAt = date("%H:%M:%S")
        ns.Print("Test marks on: every row gets one (not only guildies), to judge the places. Watch for red 'blocked' lines.")
    else
        if ticker then ticker:Cancel(); ticker = nil end
        DrawMarks()
        ns.Print("Test marks off.")
    end
end
function LP.MarkCount() return DrawMarks() end

function LP.Store() return Store() end

ns.devCommands.lfgprobe = function(arg)
    arg = arg or ""
    if arg == "hover" then ns.Safe(Hover)
    elseif arg == "watch" then ns.Safe(Watch)
    elseif arg == "marks on" or arg == "marks off" then ns.Safe(function() Marks(arg == "marks on") end)
    else ns.Safe(Snapshot) end
end
--@end-do-not-package@
