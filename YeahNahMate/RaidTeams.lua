-- Raid teams from Discord (Raid-Helper), shown on Raids > Teams.
-- The YNM Raid Link app (tools/raidlink) runs on one guildie's PC, reads Raid-Helper and writes the
-- raids into the tiny YeahNahMateLink addon's Data.lua, which sets the global YeahNahMateLinkData.
-- It's read here at log-in or /reload. Shared with the guild (Zacslip, 9 Dec): the app holder's addon
-- sends the raids, and the guild master's and managers' Who is links, on the guild board's sync
-- (Board.kinds rdc and rdl: asking, copies, log-in catch-up). Only a manager's copies are taken.
--   A raid: title, start, leader, channel, its sign-ups and its comp (slots with a group number).
--   Teams: the comp's groups, split by the same rule as the Raids list and stats (RaidPlan.SplitsAt:
--          more placed than the raid holds = teams of its size, e.g. a 10 with groups 1-2 and 4-5 = two
--          teams); people signed up but in no group are "Not placed".
--   Names: Raid-Helper gives Discord names. A person is matched to a guildie by a link saved here
--          (Discord id -> character, the guild board's rdl, shared; only the guild master and managers
--          change them), else by name if exactly one guildie fits ("guessed"); else unmatched.
--   Invites: one click per invite, the game's own invite (UI.Invite), like the lineup's Gather. Only
--          someone listed in the raid (a team or Not placed) gets Invite (Zacslip, 9 Dec).
local ADDON, ns = ...

local T = {}
ns.RaidTeams = T

-- Teams is still an experiment (Zacslip, 8 Dec): off in released builds, so nothing a guild sees
-- mentions Discord, Raid-Helper or the Raid Link app. Tests switch it on with ns.raidTeams = true;
-- a copy installed from source can with /ynm dev teams on (the CurseForge build leaves that out).
T.ON = ns.raidTeams == true
function T.On() return T.ON == true end

local MAX_RAIDS, MAX_PEOPLE, MAX_TEXT = 12, 80, 80
local INVITE_GAP = 60                    -- seconds before the same person can be invited again
local AWAY = { absence = true, Absence = true }

local raids                              -- cleaned copy of YeahNahMateLinkData.raids
local readAt                             -- when the app wrote it
local invited = {}                       -- key -> GetTime() of my last invite

---------------------------------------------------------------------------------------------------
-- Reading the app's data (it's written by a program on a PC: check every value)

local function Str(v)
    if type(v) ~= "string" then return nil end
    if #v > MAX_TEXT then v = v:sub(1, MAX_TEXT) end
    return v
end
local function Num(v) return type(v) == "number" and v >= 0 and v < 2 ^ 40 and math.floor(v) or 0 end

local function Person(s, slot)
    if type(s) ~= "table" then return nil end
    local p = { uid = Str(s.u) or "", name = Str(s.n) or "?", class = Str(s.c) or "", spec = Str(s.s) or "",
        role = Str(s.r) or "", status = Str(s.st) or "" }
    if slot then
        p.group, p.slot = Num(s.g), Num(s.o)
        if p.group < 1 then return nil end
    end
    return p
end

-- A Discord id (server, channel, message): 15-22 digits, else "" (it goes into a link).
local function Snowflake(v)
    v = Str(v)
    return (v and v:match("^%d+$") and #v >= 15 and #v <= 22) and v or ""
end

local function Clean(r)
    if type(r) ~= "table" or not Str(r.id) then return nil end
    local out = { id = r.id, title = Str(r.title) or r.id, start = Num(r.start), leader = Str(r.leader) or "",
        channel = Str(r.channel) or "", server = Snowflake(r.server), chan = Snowflake(r.chan), updated = Num(r.updated), read = Num(r.read),
        hasComp = r.hasComp == true, signups = {}, slots = {} }
    for i, s in ipairs(type(r.signups) == "table" and r.signups or {}) do
        if i > MAX_PEOPLE then break end
        out.signups[#out.signups + 1] = Person(s, false)
    end
    for i, s in ipairs(type(r.slots) == "table" and r.slots or {}) do
        if i > MAX_PEOPLE then break end
        out.slots[#out.slots + 1] = Person(s, true)
    end
    table.sort(out.slots, function(a, b)
        if a.group ~= b.group then return a.group < b.group end
        return a.slot < b.slot
    end)
    return out
end

local Unpack                              -- a shared copy back into the app's shape (Sharing, below)
local function BoardStore() return ns.Board and ns.Board.Store() end

-- Read (again): the app's data on this PC, or the guild's shared copy if that's newer (or there's no
-- app here). The tests call this after changing the global.
function T.Load()
    raids, readAt = {}, nil
    local d = _G.YeahNahMateLinkData
    if type(d) ~= "table" or type(d.raids) ~= "table" then d = nil end
    local b = BoardStore()
    local shared = b and type(b.rdc) == "table" and type(b.rdc.r) == "table" and b.rdc or nil
    if shared and (not d or Num(shared.ev) > Num(d.at)) then
        d = { at = shared.ev, raids = Unpack(shared.r) }
        T.sharedBy = shared.by
    else
        T.sharedBy = nil
    end
    if not d then return raids end
    readAt = Num(d.at)
    for i, r in ipairs(d.raids) do
        if i > MAX_RAIDS then break end
        raids[#raids + 1] = Clean(r)
    end
    table.sort(raids, function(x, y) return x.start < y.start end)
    return raids
end

function T.Raids() return raids or T.Load() end
function T.ReadAt() T.Raids(); return readAt end
function T.HasApp() return type(_G.YeahNahMateLinkData) == "table" end

-- The raid to show first: the next one still to come (or under way for 3 hours), else the latest.
function T.NextIndex(now)
    local list = T.Raids()
    now = now or GetServerTime()
    for i, r in ipairs(list) do
        if r.start + 3 * 3600 >= now then return i end
    end
    return #list > 0 and #list or nil
end

---------------------------------------------------------------------------------------------------
-- Teams

local LETTERS = "ABCDEFGH"

-- { { label = "Team A", groups = {1, 2}, people = {...} }, ... }, then Not placed (if any) last.
-- The split is RaidPlan's (one rule everywhere); its size from the raid's name.
function T.Teams(r)
    local info = ns.RaidPlan.RaidFromTitle(r.title)
    local teams = ns.RaidPlan.SplitsAt(r.slots, info and info.size or nil, #r.slots > 0)
    if not teams then
        teams = {}
        if #r.slots > 0 then
            local one, last = { groups = {}, people = {} }, nil
            for _, p in ipairs(r.slots) do
                if p.group ~= last then one.groups[#one.groups + 1] = p.group; last = p.group end
                one.people[#one.people + 1] = p
            end
            teams[1] = one
        end
    end
    for i, t in ipairs(teams) do
        t.label = string.format(ns.L.RTEAMS_TEAM, LETTERS:sub(i, i) ~= "" and LETTERS:sub(i, i) or tostring(i))
    end
    local placed = {}
    for _, p in ipairs(r.slots) do placed[p.uid] = true end
    local rest = { label = ns.L.RTEAMS_NOT_PLACED, rest = true, people = {} }
    for _, p in ipairs(r.signups) do
        if not placed[p.uid] and not AWAY[p.status] and not AWAY[p.class] then rest.people[#rest.people + 1] = p end
    end
    if #rest.people > 0 then teams[#teams + 1] = rest end
    return teams
end

-- How many signed up as away (Raid-Helper's Absence).
function T.Away(r)
    local n = 0
    for _, p in ipairs(r.signups) do if AWAY[p.status] or AWAY[p.class] then n = n + 1 end end
    return n
end

---------------------------------------------------------------------------------------------------
-- Names: Discord -> guildie

-- The guild's links: the board's rdl = { l = { [Discord id] = { k = key } or { none = true } }, by, ev,
-- direct }. Links made before sharing (g.raidLinks, this PC only) move in as mine.
local function Links()
    local b = BoardStore()
    if not b then return {} end
    if type(b.rdl) ~= "table" or type(b.rdl.l) ~= "table" then
        local g = ns.GuildData()
        local old = g and type(g.raidLinks) == "table" and g.raidLinks or {}
        b.rdl = { l = old, by = ns.me, ev = next(old) and GetServerTime() or 0, direct = true }
        if g then g.raidLinks = nil end
    end
    return b.rdl.l
end

-- Who can change Who is: the guild master and the managers they named (GM tab), as for the clan ranks.
function T.CanLink() return ns.Board ~= nil and ns.Board.CanManage() end

local linkTimer
local function LinksMessage(rdl)
    local l = {}
    for uid, e in pairs(rdl.l) do
        if type(e) == "table" then
            if type(e.k) == "string" then l[uid] = e.k elseif e.none then l[uid] = false end
        end
    end
    return { t = "BRD", k = "rdl", l = l, ev = rdl.ev }
end
local function SendLinks()
    linkTimer = nil
    local b = BoardStore()
    if b and b.rdl and b.rdl.by == ns.me then ns.Board.Send(LinksMessage(b.rdl)) end
end

-- Link a Discord id to a guildie (key), or key = false: "not a guildie, don't guess", or nil: forget.
-- Shared with the guild a few seconds later (one message for several links in a row).
function T.Link(uid, key)
    if type(uid) ~= "string" or uid == "" or not T.CanLink() then return false end
    local l = Links()
    if key == nil then l[uid] = nil
    elseif key == false then l[uid] = { none = true, at = GetServerTime() }
    else l[uid] = { k = key, at = GetServerTime() } end
    local b = BoardStore()
    if b and b.rdl then
        b.rdl.by, b.rdl.ev, b.rdl.direct = ns.me, ns.Board.NextVersion(b.rdl.ev), true
        if linkTimer then linkTimer:Cancel() end
        linkTimer = C_Timer.NewTimer(T.LINK_SEND_GAP, function() ns.Safe(SendLinks) end)
    end
    ns.Fire("RAID_TEAMS")
    return true
end
T.LINK_SEND_GAP = 5

-- Each Discord name's possible character names, best first: the whole name, then without a
-- " - note" / "(note)" / " | note" on the end.
local function Candidates(name)
    local out, seen = {}, {}
    local function Add(s)
        s = s and s:gsub("^%s+", ""):gsub("%s+$", "")
        if s and s ~= "" and not seen[s:lower()] then seen[s:lower()] = true; out[#out + 1] = s end
    end
    Add(name)
    Add(name:match("^(.-)%s+%-%s+"))
    Add(name:match("^(.-)%s*%("))
    Add(name:match("^(.-)%s*|"))
    local first = out[1]
    for i = 1, #out do
        local k = ns.Key(out[i])              -- "First-Surname" is how some write a two-word name
        if k then Add(k) end
    end
    return out, first
end

local index, indexAt                      -- lower name -> key; lower first word -> key (false if 2+)
local function Index()
    local now = GetTime()
    if index and indexAt and now - indexAt < 5 then return index end
    index, indexAt = { full = {}, first = {} }, now
    for key in pairs(ns.Guild.members) do
        local low = key:lower()
        index.full[low] = key
        local f = low:match("^(%S+)")
        if f then
            if index.first[f] == nil then index.first[f] = key else index.first[f] = false end
        end
    end
    return index
end

-- (key or nil, how): how = "link" (someone linked them), "name" (guessed from the name) or nil.
function T.Match(p)
    local l = p.uid ~= "" and Links()[p.uid]
    if l and type(l.k) == "string" then return l.k, "link" end
    if l and l.none then return nil, "none" end
    local ix = Index()
    local cands = Candidates(p.name)
    for _, c in ipairs(cands) do
        local k = ix.full[c:lower()]
        if k then return k, "name" end
    end
    for _, c in ipairs(cands) do
        local f = c:lower():match("^(%S+)")
        local k = f and ix.first[f]
        if k then return k, "name" end
    end
    return nil, nil
end

-- Guildies whose name contains text (for the link box), online first, then A to Z.
function T.Find(text, max)
    text = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local out = {}
    if text == "" then return out end
    for key, m in pairs(ns.Guild.members) do
        if key:lower():find(text, 1, true) then out[#out + 1] = m end
    end
    table.sort(out, function(a, b)
        if (a.online and true or false) ~= (b.online and true or false) then return a.online and true or false end
        return a.name < b.name
    end)
    while #out > (max or 8) do out[#out] = nil end
    return out
end

---------------------------------------------------------------------------------------------------
-- Invites

-- One person's state for the list: "me", "group", "invited", "online", "offline", "unknown".
function T.State(key, inGroup)
    if not key then return "unknown" end
    if key == ns.me then return "me" end
    if (inGroup or ns.Gather.GroupKeys())[key] then return "group" end
    local m = ns.Guild.Get(key)
    if not m then return "unknown" end
    if invited[key] and GetTime() - invited[key] < INVITE_GAP then return "invited" end
    return m.online and "online" or "offline"
end

function T.Invite(key)
    local m = key and ns.Guild.Get(key)
    if not m or not m.online or key == ns.me then return false end
    invited[key] = GetTime()
    ns.UI.Invite(m)
    ns.Fire("RAID_TEAMS")
    return true
end

-- The first matched, online person of a team not in my group and not just invited.
function T.Next(team)
    local inGroup = ns.Gather.GroupKeys()
    for _, p in ipairs(team.people) do
        local key = T.Match(p)
        if T.State(key, inGroup) == "online" then return key end
    end
    return nil
end

function T.InviteNext(team)
    local key = T.Next(team)
    if key then T.Invite(key) end
    return key
end

-- Am I in this raid: matched to someone in a team or Not placed (not Away)? Only they get Invite.
function T.Listed(r)
    if not r then return false end
    for _, t in ipairs(T.Teams(r)) do
        for _, p in ipairs(t.people) do
            if T.Match(p) == ns.me then return true end
        end
    end
    return false
end

-- Counts for a team: matched, online (ready to invite), in my group.
function T.Counts(team)
    local inGroup = ns.Gather.GroupKeys()
    local c = { total = #team.people, matched = 0, ready = 0, group = 0 }
    for _, p in ipairs(team.people) do
        local key = T.Match(p)
        if key then c.matched = c.matched + 1 end
        local st = T.State(key, inGroup)
        if st == "online" then c.ready = c.ready + 1 end
        if st == "group" or st == "me" then c.group = c.group + 1 end
    end
    return c
end

---------------------------------------------------------------------------------------------------
-- Sharing with the guild (Board.kinds rdc and rdl)
--   rdc { d = raid, ev = when the app read Raid-Helper }: one raid each (a message is 8 KB at most),
--       from the app holder (a manager). A newer ev starts a new set (raids gone from Discord go);
--       the same ev adds to it. A raid: { id, title, start, leader, channel, server, chan, updated, read, comp,
--       p = { "uid\31name\31class\31spec\31role\31status\31x", ... }, g = { i, group, slot, ... } }:
--       one string per person (x = in the comp, not signed up), g = the comp (i = which person).
--       Raids over 2 days gone aren't sent. ~1-3 KB a raid.
--   rdl { l = { [Discord id] = character or false }, ev }: the Who is links.

local SEP = "\31"
local KEEP = 2 * 86400
local MAX_LINKS = 600

local function Field(v, max)
    v = tostring(v or ""):gsub("[%c]", "")
    if max and #v > max then v = ns.CutBytes(v, max) end
    return v
end

-- One raid as a message's d. cut: names and specs shortened, and keep: sign-ups kept (the comp's
-- people always are), for a raid too big for one message.
local function PackRaid(r, cut, keep)
    local p, g, at = {}, {}, {}
    local inComp = {}
    for _, x in ipairs(r.slots) do if x.uid ~= "" then inComp[x.uid] = true end end
    local function Add(x, compOnly)
        p[#p + 1] = table.concat({ Field(x.uid), Field(x.name, cut and 24), Field(x.class), Field(x.spec, cut and 12),
            Field(x.role), x.status == "primary" and "" or Field(x.status), compOnly and "x" or "" }, SEP)
        return #p
    end
    local kept = 0
    for _, x in ipairs(r.signups) do
        if inComp[x.uid] or kept < (keep or MAX_PEOPLE) then
            if not inComp[x.uid] then kept = kept + 1 end
            local i = Add(x, false)
            if x.uid ~= "" and not at[x.uid] then at[x.uid] = i end
        end
    end
    for _, x in ipairs(r.slots) do
        local i = x.uid ~= "" and at[x.uid] or Add(x, true)
        g[#g + 1], g[#g + 2], g[#g + 3] = i, x.group, x.slot
    end
    return { id = r.id, title = r.title, start = r.start, leader = r.leader, channel = r.channel,
        server = r.server, chan = r.chan, updated = r.updated, read = r.read, comp = r.hasComp or nil, p = p, g = g }
end

T.MAX_BYTES = 7400                        -- a message is 8000 at most (Comm.lua), with room for the rest
local Ser = LibStub and LibStub("AceSerializer-3.0", true)
local function Size(d) return Ser and #Ser:Serialize({ t = "BRD", k = "rdc", d = d, ev = 0, v = 1 }) or 0 end

local function Pack(list, now)
    local out = {}
    for _, r in ipairs(list) do
        if r.start + KEEP >= now and #out < MAX_RAIDS then
            local d = PackRaid(r)
            if Size(d) > T.MAX_BYTES then d = PackRaid(r, true) end
            local keep = #r.signups
            while Size(d) > T.MAX_BYTES and keep > 0 do
                keep = math.max(0, keep - 5)
                d = PackRaid(r, true, keep)
            end
            if keep < #r.signups then ns.Log(string.format("Discord raid %s: too big to share whole, some sign-ups left off", r.title)) end
            out[#out + 1] = d
        end
    end
    return out
end

-- Back into the app's shape; Clean (in Load) checks every value again.
Unpack = function(list)
    local out = {}
    for i, r in ipairs(type(list) == "table" and list or {}) do
        if i > MAX_RAIDS then break end
        if type(r) == "table" then
            local people, signups, slots = {}, {}, {}
            for j, s in ipairs(type(r.p) == "table" and r.p or {}) do
                if j > 2 * MAX_PEOPLE then break end
                if type(s) == "string" then
                    local f, k = {}, 0
                    for part in (s .. SEP):gmatch("(.-)" .. SEP) do k = k + 1; f[k] = part end
                    local x = { u = f[1], n = f[2], c = f[3], s = f[4], r = f[5], st = (f[6] ~= "" and f[6]) or "primary" }
                    people[j] = x
                    if f[7] ~= "x" and #signups < MAX_PEOPLE then signups[#signups + 1] = x end
                end
            end
            local g = type(r.g) == "table" and r.g or {}
            for j = 1, math.min(#g, 3 * MAX_PEOPLE), 3 do
                local x = type(g[j]) == "number" and people[g[j]]
                if x then
                    slots[#slots + 1] = { u = x.u, n = x.n, c = x.c, s = x.s, r = x.r, st = x.st, g = g[j + 1], o = g[j + 2] }
                end
            end
            out[#out + 1] = { id = r.id, title = r.title, start = r.start, leader = r.leader, channel = r.channel,
                server = r.server, chan = r.chan, updated = r.updated, read = r.read, hasComp = r.comp == true,
                signups = signups, slots = slots }
        end
    end
    return out
end

local function RaidMessage(rdc, raid) return { t = "BRD", k = "rdc", d = raid, ev = rdc.ev } end
local function SendRaids(rdc)
    for _, raid in ipairs(rdc.r) do ns.Board.Send(RaidMessage(rdc, raid)) end
end

local function Changed()
    raids = nil
    ns.Fire("RAID_TEAMS")
end

-- The app holder shares what the app read (if it's newer than what the guild has), once the roster
-- says they're a manager. At log-in and /reload: the app writes Data.lua, a /reload reads it.
function T.Share()
    local d = _G.YeahNahMateLinkData
    local b = BoardStore()
    if type(d) ~= "table" or type(d.raids) ~= "table" or not b or not ns.Board.IsManager(ns.me) then return false end
    local at = Num(d.at)
    if at == 0 or ns.Future(at, false) or (type(b.rdc) == "table" and Num(b.rdc.ev) >= at) then return false end
    local list = {}
    for i, r in ipairs(d.raids) do
        if i > MAX_RAIDS then break end
        list[#list + 1] = Clean(r)
    end
    b.rdc = { r = Pack(list, GetServerTime()), by = ns.me, ev = at, direct = true }
    SendRaids(b.rdc)
    Changed()
    return true
end
ns.Listen("ROSTER", function() ns.Safe(T.Share) end)

local function TakeRaids(author, msg, direct)
    local b = BoardStore()
    if not b then return false end
    if not ns.Board.IsManager(author) then
        ns.Log("dropped: Discord raids from " .. author .. ", who isn't the guild master or a manager")
        return false
    end
    local d = msg.d
    if type(d) ~= "table" or type(d.id) ~= "string" then return false end
    local held = type(b.rdc) == "table" and type(b.rdc.r) == "table" and b.rdc or nil
    if held and held.ev == msg.ev then
        -- The same set: add the raid (or its newer copy).
        if held.by ~= author then return false end
        for i, r in ipairs(held.r) do
            if type(r) == "table" and r.id == d.id then held.r[i] = d; ns.Safe(Changed) return true end
        end
        if #held.r >= MAX_RAIDS then return false end
        held.r[#held.r + 1] = d
        if direct then held.direct = true end
    elseif not held or ns.Newer(held.ev, held.direct, msg.ev, direct, true) then
        b.rdc = { r = { d }, by = author, ev = msg.ev, direct = direct or nil }
    else
        return false
    end
    ns.Safe(Changed)
    return true
end

local function TakeLinks(author, msg, direct)
    local b = BoardStore()
    if not b then return false end
    if not ns.Board.IsManager(author) then
        ns.Log("dropped: Who is links from " .. author .. ", who isn't the guild master or a manager")
        return false
    end
    if type(msg.l) ~= "table" then return false end
    Links()
    if b.rdl and not ns.Newer(b.rdl.ev, b.rdl.direct, msg.ev, direct, true) then return false end
    local l, n = {}, 0
    for uid, v in pairs(msg.l) do
        if n >= MAX_LINKS then break end
        if type(uid) == "string" and uid:match("^%d+$") and #uid <= 22 then
            local key = type(v) == "string" and ns.Key(v)
            if key then l[uid] = { k = key }; n = n + 1
            elseif v == false then l[uid] = { none = true }; n = n + 1 end
        end
    end
    b.rdl = { l = l, by = author, ev = msg.ev, direct = direct or nil }
    ns.Safe(Changed)
    return true
end

if ns.Board then
    ns.Board.kinds.rdc = {
        take = TakeRaids,
        all = function(add)
            local b = BoardStore()
            if b and type(b.rdc) == "table" and b.rdc.by and type(b.rdc.r) == "table" then
                for _, raid in ipairs(b.rdc.r) do add(RaidMessage(b.rdc, raid), b.rdc.by) end
            end
        end,
        evs = function(author, list)
            local b = BoardStore()
            -- One per raid held: a guildie missing one counts fewer and asks (Sync.lua).
            if b and type(b.rdc) == "table" and b.rdc.by == author and type(b.rdc.r) == "table" then
                for _ = 1, #b.rdc.r do list[#list + 1] = b.rdc.ev end
            end
        end,
    }
    ns.Board.kinds.rdl = {
        take = TakeLinks,
        all = function(add)
            local b = BoardStore()
            if b and type(b.rdl) == "table" and b.rdl.by and (b.rdl.ev or 0) > 0 then add(LinksMessage(b.rdl), b.rdl.by) end
        end,
        evs = function(author, list)
            local b = BoardStore()
            if b and type(b.rdl) == "table" and b.rdl.by == author and (b.rdl.ev or 0) > 0 then list[#list + 1] = b.rdl.ev end
        end,
    }
end

--@do-not-package@
-- Dev builds only: the saved switch counts too (/ynm dev teams on|off; the Raids bar is built once,
-- so it needs a /reload).
function T.On() return T.ON == true or (ns.settings ~= nil and ns.settings.devRaidTeams == true) end
ns.devCommands.teams = function(arg)
    if arg == "on" or arg == "off" then ns.settings.devRaidTeams = (arg == "on") or nil end
    ns.Print(string.format("(dev) Raids > Teams: %s%s", T.On() and "on" or "off",
        (arg == "on" or arg == "off") and " (/reload to apply)" or " (/ynm dev teams on|off)"))
    return T.On()
end

-- /ynm dev raidlink   what was read from the YNM Raid Link app: raids, people, matched (linked or
-- guessed). Returns the numbers too (the dev console shows them).
ns.devCommands.raidlink = function()
    local list = T.Raids()
    local out = { app = T.HasApp(), at = readAt, raids = #list, people = 0, matched = 0, linked = 0, guessed = 0,
        sharedBy = T.sharedBy }
    for _, r in ipairs(list) do
        for _, t in ipairs(T.Teams(r)) do
            for _, p in ipairs(t.people) do
                out.people = out.people + 1
                local _, how = T.Match(p)
                if how == "link" then out.linked = out.linked + 1 elseif how == "name" then out.guessed = out.guessed + 1 end
            end
        end
    end
    out.matched = out.linked + out.guessed
    ns.Print(string.format("(dev) Raid link: app %s%s, %d raids, %d people, %d matched (%d linked, %d guessed)%s",
        out.app and "yes" or "no", out.sharedBy and (", shared by " .. out.sharedBy) or "", out.raids, out.people, out.matched, out.linked, out.guessed,
        out.at and string.format(", written %d min ago", math.floor((GetServerTime() - out.at) / 60)) or ""))
    return out
end
--@end-do-not-package@
