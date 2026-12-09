-- Raid teams from Discord (Raid-Helper), shown on Raids > Teams.
-- The YNM Raid Link app (tools/raidlink) runs on one guildie's PC, reads Raid-Helper and writes the
-- raids into the tiny YeahNahMateLink addon's Data.lua, which sets the global YeahNahMateLinkData.
-- It's read here at log-in or /reload; nothing is sent to anyone (sharing comes later).
--   A raid: title, start, leader, channel, its sign-ups and its comp (slots with a group number).
--   Teams: the comp's groups, split where a group number is skipped (groups 1-2 and 4-5 = two
--          teams); people signed up but in no group are "Not placed".
--   Names: Raid-Helper gives Discord names. A person is matched to a guildie by a link saved here
--          (Discord id -> character, kept per guild in raidLinks), else by name if exactly one
--          guildie fits ("guessed"); else they're unmatched until someone links them.
--   Invites: one click per invite, the game's own invite (UI.Invite), like the lineup's Gather.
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

-- Read (again) from the global; the tests call this after changing it.
function T.Load()
    raids, readAt = {}, nil
    local d = _G.YeahNahMateLinkData
    if type(d) ~= "table" or type(d.raids) ~= "table" then return raids end
    readAt = Num(d.at)
    for i, r in ipairs(d.raids) do
        if i > MAX_RAIDS then break end
        raids[#raids + 1] = Clean(r)
    end
    table.sort(raids, function(a, b) return a.start < b.start end)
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
function T.Teams(r)
    local teams, cur, last = {}, nil, nil
    for _, p in ipairs(r.slots) do
        if not cur or p.group > last + 1 then
            cur = { groups = {}, people = {} }
            teams[#teams + 1] = cur
        end
        if p.group ~= last then cur.groups[#cur.groups + 1] = p.group end
        cur.people[#cur.people + 1] = p
        last = p.group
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

local function Links()
    local g = ns.GuildData()
    if not g then return {} end
    if type(g.raidLinks) ~= "table" then g.raidLinks = {} end
    return g.raidLinks
end

-- Link a Discord id to a guildie (key), or key = false: "not a guildie, don't guess", or nil: forget.
function T.Link(uid, key)
    if type(uid) ~= "string" or uid == "" then return end
    if key == nil then Links()[uid] = nil
    elseif key == false then Links()[uid] = { none = true, at = GetServerTime() }
    else Links()[uid] = { k = key, at = GetServerTime() } end
    ns.Fire("RAID_TEAMS")
end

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
    local out = { app = T.HasApp(), at = readAt, raids = #list, people = 0, matched = 0, linked = 0, guessed = 0 }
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
    ns.Print(string.format("(dev) Raid link: app %s, %d raids, %d people, %d matched (%d linked, %d guessed)%s",
        out.app and "yes" or "no", out.raids, out.people, out.matched, out.linked, out.guessed,
        out.at and string.format(", written %d min ago", math.floor((GetServerTime() - out.at) / 60)) or ""))
    return out
end
--@end-do-not-package@
