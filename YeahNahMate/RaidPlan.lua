-- One raid, whatever it came from: what the Raids list and a raid's page read (Step 2 of the Teams
-- plan, 8 Dec). Two sources:
--   game:    a raid posted in the addon (Raids.lua): its sign-ups, In = placed, the rest the bench.
--   discord: a raid from the guild Discord's Raid-Helper (RaidTeams.lua), only while RaidTeams.On():
--            its sign-ups, and its comp's groups when the leader built one.
-- A plan: { source, id, title, start, leader, size, rd, hasGroups, hasComp,
--           people = { { key, name, uid, class, role, group, slot, status }, ... } }
--   class: the game's class token (WARRIOR...) or "". role: "t", "h", "d" or "".
--   status: "in" (placed / In), "signed" (signed up, not placed), "bench", "away" (Absence).
-- Teams: when more people are placed than the raid holds, the comp is split into teams of size/5
-- groups (Barrow Deeps 10 with groups 1, 2, 4, 5 placed = two raids of 10, seen 8 Dec), breaking where
-- a group number is skipped. One team otherwise, even if the leader skipped a group.
local ADDON, ns = ...

local RP = {}
ns.RaidPlan = RP

local LETTERS = "ABCDEFGH"
local PAST = 3 * 3600                    -- a raid stays listed for 3 hours after its start

local CLASS = { WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, PRIEST = true, SHAMAN = true,
    MAGE = true, WARLOCK = true, DRUID = true, DEATHKNIGHT = true, MONK = true, DEMONHUNTER = true, EVOKER = true }
-- Raid-Helper puts tanks under a "Tank" class with the spec telling which.
local TANK_SPEC = { Protection = "WARRIOR", Protection1 = "PALADIN", Guardian = "DRUID" }
local RH_STATUS = { absence = "away", bench = "bench", tentative = "signed", late = "signed" }

---------------------------------------------------------------------------------------------------
-- Raid-Helper's words -> ours

-- (class token, role) from a Raid-Helper person (class, spec, role names as Raid-Helper writes them).
function RP.ClassRole(class, spec, role)
    class, spec, role = class or "", spec or "", (role or ""):lower()
    local token = class:upper():gsub("%s", "")
    local r = "d"
    if class == "Tank" or role:find("^tank") then
        r = "t"
        if not CLASS[token] then token = TANK_SPEC[spec] or "" end
    elseif class == "Healer" or role:find("^heal") then
        r = "h"
    end
    if not CLASS[token] then token = "" end
    return token, r
end

-- The raid a Discord title is about (RaidData entry), by the raid's word ("barrow", "hyjal", ...).
function RP.RaidFromTitle(title)
    local low = (title or ""):lower()
    for _, r in ipairs(ns.RaidData.LIST) do
        if r.word and low:find(r.word, 1, true) then return r end
    end
    return nil
end

---------------------------------------------------------------------------------------------------
-- Making plans

local function SortPeople(list)
    local rank = { ["in"] = 1, signed = 2, bench = 3, away = 4 }
    table.sort(list, function(a, b)
        if a.status ~= b.status then return (rank[a.status] or 5) < (rank[b.status] or 5) end
        if a.group ~= b.group then return a.group < b.group end
        if a.slot ~= b.slot then return a.slot < b.slot end
        return a.name < b.name
    end)
end

-- A raid posted in the addon: it = { e, key, at } from Raids.List().
function RP.FromGame(it)
    local R, e = ns.Raids, it.e
    local plan = { source = "game", id = "g:" .. it.key, key = it.key, e = e, title = R.Name(e), start = it.at,
        leader = R.LeaderOf(e) or "", size = R.Size(e), rd = e.rd, hasGroups = false, hasComp = false, people = {} }
    for _, p in ipairs(R.People(e, it.at)) do
        local m = ns.Guild.Get(p.name)
        plan.people[#plan.people + 1] = { key = p.name, name = p.name, uid = "", class = m and m.class or "",
            role = p.r or "", group = 0, slot = 0,
            status = p.isIn and "in" or (p.a == "y" and "signed" or "bench") }
    end
    SortPeople(plan.people)
    return plan
end

-- A raid from Raid-Helper: r = a cleaned raid from RaidTeams.Raids().
function RP.FromDiscord(r)
    local info = RP.RaidFromTitle(r.title)
    local plan = { source = "discord", id = "d:" .. r.id, raid = r, title = r.title, start = r.start,
        leader = r.leader, size = info and info.size or nil, rd = info and info.code or nil,
        hasGroups = #r.slots > 0, hasComp = r.hasComp, read = r.read, people = {} }
    local slotOf = {}
    for _, s in ipairs(r.slots) do if s.uid ~= "" then slotOf[s.uid] = s end end
    local seen = {}
    local function Add(p, s)
        local class, role = RP.ClassRole(p.class, p.spec, p.role)
        local st = RH_STATUS[(p.status or ""):lower()] or RH_STATUS[(p.class or ""):lower()]
        if s then st = "in" end
        local person = { key = nil, name = p.name, uid = p.uid, class = class, role = role,
            group = s and s.group or 0, slot = s and s.slot or 0, status = st or "signed", spec = p.spec }
        person.key = ns.RaidTeams.Match(person)
        plan.people[#plan.people + 1] = person
    end
    for _, p in ipairs(r.signups) do
        if p.uid == "" or not seen[p.uid] then
            seen[p.uid] = true
            Add(p, p.uid ~= "" and slotOf[p.uid] or nil)
        end
    end
    -- Placed by the leader without a sign-up (Raid-Helper allows it).
    for _, s in ipairs(r.slots) do
        if s.uid == "" or not seen[s.uid] then
            seen[s.uid] = true
            Add(s, s)
        end
    end
    SortPeople(plan.people)
    return plan
end

-- Every raid on or to come, soonest first: the addon's own, and Discord's while Teams is on.
function RP.All(now)
    now = now or GetServerTime()
    local out = {}
    for _, it in ipairs(ns.Raids.List()) do out[#out + 1] = RP.FromGame(it) end
    if ns.RaidTeams.On() then
        for _, r in ipairs(ns.RaidTeams.Raids()) do
            if r.start + PAST >= now then out[#out + 1] = RP.FromDiscord(r) end
        end
    end
    table.sort(out, function(a, b)
        if a.start ~= b.start then return a.start < b.start end
        return a.id < b.id
    end)
    return out
end

---------------------------------------------------------------------------------------------------
-- Teams and the bench

-- { teams = { { label, groups = {n...}, people = {...} }, ... }, bench = {...}, away = n }.
-- One team has no label (the page shows no team buttons). Bench: signed up or benched, not placed.
function RP.Teams(plan)
    local placed, bench, away = {}, {}, 0
    for _, p in ipairs(plan.people) do
        if p.status == "in" then placed[#placed + 1] = p
        elseif p.status == "away" then away = away + 1
        else bench[#bench + 1] = p end
    end
    local teams = {}
    -- Size unknown (a Discord title we can't place): split only where a group number is skipped.
    local split = plan.hasGroups and (plan.size == nil or #placed > plan.size)
    if not plan.hasGroups or not split then
        local t = { groups = {}, people = placed }
        local seenG = {}
        for _, p in ipairs(placed) do
            if p.group > 0 and not seenG[p.group] then seenG[p.group] = true; t.groups[#t.groups + 1] = p.group end
        end
        table.sort(t.groups)
        if #placed > 0 then teams[1] = t end
    else
        local per = plan.size and math.max(1, math.floor(plan.size / 5)) or 8
        local cur, last
        for _, p in ipairs(placed) do                       -- placed is sorted by group, then slot
            if p.group ~= last then
                if not cur or p.group > last + 1 or #cur.groups >= per then
                    cur = { groups = {}, people = {} }
                    teams[#teams + 1] = cur
                end
                cur.groups[#cur.groups + 1] = p.group
                last = p.group
            end
            cur.people[#cur.people + 1] = p
        end
        if #teams == 1 then teams[1].label = nil end
        for i, t in ipairs(#teams > 1 and teams or {}) do
            local letter = LETTERS:sub(i, i)
            t.label = string.format(ns.L.RTEAMS_TEAM, letter ~= "" and letter or tostring(i))
        end
    end
    return { teams = teams, bench = bench, away = away }
end

-- What the Raids list shows for a plan: placed, signed up (incl. bench), away, teams (0 = no comp).
function RP.Summary(plan)
    local t = RP.Teams(plan)
    local placed = 0
    for _, team in ipairs(t.teams) do placed = placed + #team.people end
    return { placed = placed, signed = placed + #t.bench, away = t.away,
        teams = plan.hasGroups and #t.teams or 0, noComp = plan.source == "discord" and not plan.hasGroups }
end
