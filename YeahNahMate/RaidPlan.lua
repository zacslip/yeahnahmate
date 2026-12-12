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
-- Raid-Helper's spec names, each one class (a 1 on the end tells two classes' same name apart) and a
-- role. Its "class" is often a role or a state (Tank, Healer, Melee, Ranged, Tentative), so the spec
-- says more. Someone has one sign-up with one spec; the leader can place them in the comp as another
-- (an off-spec), and then the comp's spec is the one that counts (FromDiscord).
local SPEC = {
    Protection = { "WARRIOR", "t" }, Arms = { "WARRIOR", "d" }, Fury = { "WARRIOR", "d" },
    Protection1 = { "PALADIN", "t" }, Holy1 = { "PALADIN", "h" }, Retribution = { "PALADIN", "d" },
    Guardian = { "DRUID", "t" }, Feral = { "DRUID", "d" }, Balance = { "DRUID", "d" }, Restoration = { "DRUID", "h" },
    Restoration1 = { "SHAMAN", "h" }, Elemental = { "SHAMAN", "d" }, Enhancement = { "SHAMAN", "d" },
    Holy = { "PRIEST", "h" }, Discipline = { "PRIEST", "h" }, Shadow = { "PRIEST", "d" },
    Assassination = { "ROGUE", "d" }, Combat = { "ROGUE", "d" }, Subtlety = { "ROGUE", "d" },
    Affliction = { "WARLOCK", "d" }, Demonology = { "WARLOCK", "d" }, Destruction = { "WARLOCK", "d" },
    Arcane = { "MAGE", "d" }, Fire = { "MAGE", "d" }, Frost = { "MAGE", "d" },
    Beastmastery = { "HUNTER", "d" }, Marksmanship = { "HUNTER", "d" }, Survival = { "HUNTER", "d" },
}
local RH_STATUS = { absence = "away", bench = "bench", tentative = "signed", late = "signed" }

---------------------------------------------------------------------------------------------------
-- Raid-Helper's words -> ours

-- (class token, role) from a Raid-Helper person (class, spec, role names as Raid-Helper writes them).
function RP.ClassRole(class, spec, role)
    class, spec, role = class or "", spec or "", (role or ""):lower()
    local known = SPEC[spec]
    if known then return known[1], known[2] end
    local token = class:upper():gsub("%s", "")
    local r = "d"
    if class == "Tank" or role:find("^tank") then
        r = "t"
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
-- The raid a Discord post is for: its title, else the channel it's posted in (13 Dec: "HEROIC TIER
-- THURSDAY" and "40 MAN ONY!!!" name no raid, but they sit in "OCE 20-Man Hyjal Summit" and
-- "40-Man Onyxia's Lair").
function RP.RaidOf(r)
    return RP.RaidFromTitle(r.title) or RP.RaidFromTitle(r.channel)
end

function RP.FromDiscord(r)
    local info = RP.RaidOf(r)
    local plan = { source = "discord", id = "d:" .. r.id, raid = r, title = r.title, desc = r.desc, start = r.start,
        leader = r.leader, size = info and info.size or nil, rd = info and info.code or nil,
        hasGroups = #r.slots > 0, hasComp = r.hasComp, read = r.read, people = {} }
    local slotOf = {}
    for _, s in ipairs(r.slots) do if s.uid ~= "" then slotOf[s.uid] = s end end
    local seen = {}
    local function Add(p, s)
        -- Placed: as the comp has them (an off-spec counts as what they're placed as).
        local as = (s and s.spec ~= "") and s or p
        local class, role = RP.ClassRole(as.class, as.spec, as == p and p.role or "")
        local st = RH_STATUS[(p.status or ""):lower()] or RH_STATUS[(p.class or ""):lower()]
        if s then st = "in" end
        local person = { key = nil, name = p.name, uid = p.uid, class = class, role = role,
            group = s and s.group or 0, slot = s and s.slot or 0, status = st or "signed", spec = as.spec,
            tentative = (p.status or ""):lower() == "tentative" or nil }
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

-- Discord mode: Discord raids are showing (Teams on and the app's data here).
function RP.DiscordMode()
    if ns.RaidPreview and ns.RaidPreview.On() then return false end
    return ns.RaidTeams.On() and #ns.RaidTeams.Raids() > 0
end

-- Raids are organised on Discord (Zacslip, 9 Dec): no one posts a raid in the addon, Teams on or off.
-- Post a raid and the Calendar's Raid button grey out. The form's code stays for now; tests turn
-- POSTING on to keep it covered.
RP.POSTING = false
function RP.PostOff()
    return not RP.POSTING
end

-- The Discord raids starting on a day (local time), for the Calendar: { plan, key, at }, by start.
-- Past ones too (a past day still shows what was on), as long as the app still has them.
function RP.OnDay(y, m, d)
    local out = {}
    if not ns.RaidTeams.On() then return out end
    for _, r in ipairs(ns.RaidTeams.Raids()) do
        local t = date("*t", r.start)
        if t.year == y and t.month == m and t.day == d then
            local plan = RP.FromDiscord(r)
            out[#out + 1] = { plan = plan, key = plan.id, at = plan.start }
        end
    end
    table.sort(out, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.key < b.key end)
    return out
end

-- A link back to a Discord raid, for the Calendar card to copy: its post in Discord (Raid-Helper's
-- raid id is the post's message id) when the app saved the channel, else Raid-Helper's Web View.
function RP.Link(plan)
    local r = plan and plan.raid
    if not (r and r.id and r.id:match("^%d+$")) then return nil end
    if r.server ~= "" and r.chan ~= "" then
        return "https://discord.com/channels/" .. r.server .. "/" .. r.chan .. "/" .. r.id
    end
    return "https://raid-helper.xyz/event/" .. r.id
end

---------------------------------------------------------------------------------------------------
-- Teams and the bench

-- The one team rule, for the Raids list, Calendar, stats link and the Teams page (RaidTeams.Teams):
-- placed = people with a group, sorted by group then slot; size = what the raid holds (nil: unknown).
-- Split only when more are placed than the raid holds (or the size is unknown): into teams of size/5
-- groups, breaking early where a group number is skipped. Returns the teams { groups, people }, or
-- nil for one team.
function RP.SplitsAt(placed, size, hasGroups)
    if not hasGroups or (size ~= nil and #placed <= size) then return nil end
    local per = size and math.max(1, math.floor(size / 5)) or 8
    local teams, cur, last = {}, nil, nil
    for _, p in ipairs(placed) do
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
    return teams
end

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
    local split = RP.SplitsAt(placed, plan.size, plan.hasGroups)
    if not split then
        local t = { groups = {}, people = placed }
        local seenG = {}
        for _, p in ipairs(placed) do
            if p.group > 0 and not seenG[p.group] then seenG[p.group] = true; t.groups[#t.groups + 1] = p.group end
        end
        table.sort(t.groups)
        if #placed > 0 then teams[1] = t end
    else
        teams = split
        if #teams == 1 then teams[1].label = nil end
        for i, t in ipairs(#teams > 1 and teams or {}) do
            local letter = LETTERS:sub(i, i)
            t.label = string.format(ns.L.RTEAMS_TEAM, letter ~= "" and letter or tostring(i))
        end
    end
    return { teams = teams, bench = bench, away = away }
end

-- The Discord raid and team a raid record belongs to (Zacslip, 9 Dec: raids are organised on Discord,
-- so the stats link to Discord's raids): a Discord raid of the same raid (code) starting within 3 hours
-- of now, and of its teams the one with the most of my group in it (keys = set of guildie keys, me
-- included). A tie goes to the team already picked (keep = the record's link, "d:<id>/<n>"), then to
-- the first team, and between raids to the one starting nearer now. A raid with no comp (13 Dec:
-- Saturday's Onyxia 40 had 58 sign-ups and no groups, so its kill never linked and was never shared)
-- is one team of everyone signed up (not Tentative, Bench or Absence). Raids the lists have dropped
-- still count for SEEN_DAYS (RaidTeams.Known), so a record can link later. Returns
--   { plan, team (or nil when nobody in my group is placed), index, teams (how many), bench } or nil.
local function NoCompTeam(plan)
    local people, bench = {}, {}
    for _, p in ipairs(plan.people) do
        if p.status == "signed" and not p.tentative then people[#people + 1] = p
        elseif p.status ~= "away" then bench[#bench + 1] = p end
    end
    return { teams = #people > 0 and { { groups = {}, people = people } } or {}, bench = bench }
end
function RP.FindTeam(code, now, keys, keep)
    if not (code and ns.RaidTeams.On()) then return nil end
    local best, bestN, bestD
    for _, r in ipairs(ns.RaidTeams.Known()) do
        local d = math.abs(r.start - now)
        if d <= PAST then
            local plan = RP.FromDiscord(r)
            if plan.rd == code then
                local t = plan.hasGroups and RP.Teams(plan) or NoCompTeam(plan)
                local pick, pickI, pickN = nil, nil, 0
                for i, team in ipairs(t.teams) do
                    local n = 0
                    for _, p in ipairs(team.people) do if p.key and keys[p.key] then n = n + 1 end end
                    local kept = n > 0 and n == pickN and keep == ("d:" .. r.id .. "/" .. i)
                    if n > pickN or kept then pick, pickI, pickN = team, i, n end
                end
                -- At least one of its people must be in my group (10 Dec: a pug at the same time isn't ours).
                if pickN > 0 and (not best or pickN > bestN or (pickN == bestN and d < bestD)) then
                    best = { plan = plan, team = pick, index = pickI, teams = #t.teams, bench = #t.bench }
                    bestN, bestD = pickN, d
                end
            end
        end
    end
    return best
end

-- A Discord person's role (t, h, d or "") in a raid by its id, for the record's member roles.
function RP.DiscordRole(id, key)
    for _, r in ipairs(ns.RaidTeams.Known()) do
        if r.id == id then
            for _, p in ipairs(RP.FromDiscord(r).people) do
                if p.key == key then return p.role or "" end
            end
            return ""
        end
    end
    return ""
end

-- Placed against the raid's size, per team (Zacslip, 9 Dec: "20/10 (2 teams)" read as over-full):
-- "10/10" one team, "10/10 x2" teams the same, "10/10, 8/10" otherwise; no size known: "10 + 8".
-- No comp: nil.
function RP.PlacedText(plan)
    if plan.source == "discord" and not plan.hasGroups then return nil end
    local t = RP.Teams(plan)
    local counts, same = {}, true
    for i, team in ipairs(t.teams) do
        counts[i] = #team.people
        if counts[i] ~= counts[1] then same = false end
    end
    if #counts == 0 then counts[1] = 0 end
    if not plan.size then return table.concat(counts, " + ") end
    if #counts > 1 and same then return string.format(ns.L.RAIDS_PLACED_TIMES, counts[1], plan.size, #counts) end
    local parts = {}
    for i, n in ipairs(counts) do parts[i] = n .. "/" .. plan.size end
    return table.concat(parts, ", ")
end

-- What the Raids list shows for a plan: placed, signed up (incl. bench), away, teams (0 = no comp).
function RP.Summary(plan)
    local t = RP.Teams(plan)
    local placed = 0
    for _, team in ipairs(t.teams) do placed = placed + #team.people end
    return { placed = placed, signed = placed + #t.bench, away = t.away,
        teams = plan.hasGroups and #t.teams or 0, noComp = plan.source == "discord" and not plan.hasGroups }
end
