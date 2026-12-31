-- Raid records: what one group did in one raid, recorded as it happens and shared with the guild, so
-- the raid stats count from the first kill. (Called "nights" in the code; players see "raids".)
-- A raid instance whose name isn't one of ours is still recorded, as "xx" with the game's name (zn),
-- so a first kill is never lost to a name we guessed wrong. Kills come from ENCOUNTER_END; BOSS_KILL and
-- the saved-raid list are backups (a kill they find that ENCOUNTER_END missed is kept with b = 1).
--
-- A night starts when I'm in a group inside one of our raids (Data/Raids.lua; matched loosely by the
-- instance's name) and goes on while that raid is the same and it's been less than GAP since its last
-- news. It holds:
--   members (guildies, credit) with class and role; classes of raiders not in the guild (no names);
--   every boss pull: id, name, start, end, kill or wipe, who was there at a kill (indexes into members,
--   none = everyone), the group's meter totals (dd damage, hd healing, td taken, dn deaths,
--   md the meter's fight length) and every player's own row (pm, see RN.EncodeRows: names in w/wc); loot from the loot lines (item, quality, which boss or trash, the looter's
--   class and name);
--   gold (about: my share times the group); the raid post it belongs to (its time, In and sign-up counts):
--   a raid posted in the addon, else the Discord raid and team the group is in (LinkDiscord).
-- Nothing comes from the combat log (Blizzard's only on Forever). Fight numbers come from the game's own
-- damage meter (C_DamageMeter, readable: meter probes 4 Dec), read once the fight is over: the group's
-- totals, and each player's damage, healing, damage taken and deaths by name (Zacslip 12 Dec: names on
-- the stats, everyone in the group, guildies or not). My own extras (absorbs, interrupts, when I died)
-- stay on this PC (raidMe).
--
-- Only guild raids are shared (10 Dec): a record linked to a guild Discord raid (RN.IsGuild). Other
-- records are kept on this PC for the You page and never sent; records heard without the link, from
-- older versions (no rf) or from before FRESH_AT are ignored.
-- li = the raid lockout ID (0.34.0+), gl = the group's leader in game, the first one seen (0.35.0+).
-- w/wc = the names (and classes) on the meter, pm on a pull = their rows (0.36.0+; older versions skip them).
-- Messages:
--   RN  { n, r, at, p, pa, pi, ps, m, c, ro, x, e, l, g, nv, dg, gs, li, gl, w, wc, rf }   the whole night (newer nv wins). GUILD
--       after each pull ends (and LOOT_SEND after new loot), from the night's recorder only: the group leader if they have the addon,
--       else the loot master, else the first addon user in the group. Everyone else in the group sends
--       their own copy only if nothing came within FALLBACK seconds. Held during a boss fight (Comm).
--   RNP { n, nv, i, of, s }   a record too big for one message (8 KB, Comm.lua): the RN message,
--       serialised, cut into parts (s = part i of `of`). The receiver puts them back together (same
--       sender, n and nv; parts kept PART_WAIT seconds) and reads it as an RN. Small ones still go as
--       RN, so older versions get them.
--   RNQ { h }   after log-in, to one guildie whose hello says they hold other nights: h = my nights of
--       the last SYNC_DAYS (key -> nv). The answer: their nights I lack or hold older, as RN whispers.
-- A night from GUILD counts only from a guildie in its members; one from a whisper only from a guildie.
-- Kept KEEP_DAYS; older nights are folded into all-time totals first (raidTotals), never just lost.
local ADDON, ns = ...

local RN = {}
ns.RaidNight = RN

RN.KEEP_DAYS, RN.SYNC_DAYS = 182, 28
RN.GAP = 4 * 3600                -- a night goes on while its last news is this recent
RN.FALLBACK = 30                 -- seconds to wait for the recorder before sending my own copy
RN.LOOT_WIN = 600                -- loot this soon after a kill (before the next pull) is that boss's
RN.MAX_M, RN.MAX_E, RN.MAX_L = 40, 60, 300
RN.MIN_WIPE = 30                 -- a wipe shorter than this (seconds) is a reset, not kept
RN.SHORT_SWEEP = 2               -- bump to take short wipes (and false kills, 2) out of saved records again (RN.Fresh)
-- Guild raids only (Zacslip, 10 Dec): a record counts for the guild when it's linked to one of the
-- guild's Discord raids (closest match, LinkDiscord). Every other record (pugs, other guilds' runs,
-- trash farms) is private: kept on this PC for the You page, never sent.
RN.RF = 2                        -- record format: records without it (older versions) are ignored
RN.MIN_VER = "0.33.0"            -- the recorder must have at least this version
RN.FRESH_AT = 1796889600         -- 10 Dec 2026 18:00 Brisbane: records from before (the first test
                                 -- raids, "for our use only") are cleared once and never taken again
RN.cur = nil                     -- the key of the night I'm in
RN.pretend = nil                 -- dev: a raid code to pretend I'm inside

local DAY = 86400
local function Now() return GetServerTime() end
local function Public(v, kind) return ns.Public(v, kind) end
local CLASSES = { WARRIOR = 1, PALADIN = 1, HUNTER = 1, ROGUE = 1, PRIEST = 1, SHAMAN = 1, MAGE = 1, WARLOCK = 1,
    DRUID = 1, DEATHKNIGHT = 1, MONK = 1, DEMONHUNTER = 1, EVOKER = 1, ["?"] = 1 }
local function Num(v, lo, hi) v = tonumber(v); if not v or v ~= v or v < lo or v > hi then return nil end return math.floor(v) end
local function Class(v) return (type(v) == "string" and CLASSES[v]) and v or "?" end

---------------------------------------------------------------------------------------------------
-- Storage

local freshing = false
function RN.Nights()
    local g = ns.GuildData()
    if not g then return {} end
    if type(g.raidNights) ~= "table" then g.raidNights = {} end
    -- The one-time clear runs before anything reads the records (not only 20 s after log-in).
    if (g.rnFresh ~= RN.FRESH_AT or g.rnShortSweep ~= RN.SHORT_SWEEP) and not freshing then
        freshing = true
        ns.Safe(RN.Fresh)
        freshing = false
    end
    return g.raidNights
end

function RN.Totals()
    local g = ns.GuildData()
    if not g then return {} end
    if type(g.raidTotals) ~= "table" then g.raidTotals = {} end
    return g.raidTotals
end

-- How many bosses a raid has. Hyjal's and Barrow Deeps' bosses are still encrypted in the game files
-- (checked 10 Dec), but a raid lockout lists every boss: the total comes from mine or a guildie's
-- lockout, else the raid's known count (Data/Raids.lua), else 0. It only grows.
function RN.BossTotal(code)
    local g = ns.GuildData()
    local t = g and type(g.raidBossN) == "table" and g.raidBossN or {}
    local r = ns.RaidData.BY_CODE[code]
    return math.max(tonumber(t[code]) or 0, r and r.bosses or 0)
end
function RN.NoteBossTotal(code, n)
    n = tonumber(n)
    local g = ns.GuildData()
    if not g or not ns.RaidData.BY_CODE[code] or not n or n < 1 or n > 40 then return end
    if type(g.raidBossN) ~= "table" then g.raidBossN = {} end
    if n > (tonumber(g.raidBossN[code]) or 0) then g.raidBossN[code] = math.floor(n) end
end

-- Is a record a guild raid: linked to a guild Discord raid (p = "d:<id>[/<team>]"), or to a raid
-- posted in the addon (the older way the guild organised raids)?
function RN.IsGuild(n)
    return type(n) == "table" and type(n.p) == "string" and n.p ~= ""
end
-- Did anything happen in it: a pull or loot?
function RN.HasNews(n) return #(n.e or {}) > 0 or #(n.l or {}) > 0 end
-- How much a copy says about its pulls: pulls with player rows, then pulls with meter numbers.
local function Detail(n)
    local rows, meter = 0, 0
    for _, e in ipairs(n.e) do
        if type(e.pm) == "string" and e.pm ~= "" then rows = rows + 1 end
        if e.dd then meter = meter + 1 end
    end
    return rows, meter
end
-- 15 Dec: copies of one raid usually tie on pulls and loot; the newest used to win, so a raider on an
-- older version (no player rows) logging in later hid the copy that had them. Detail first, then newest.
local function Fuller(a, b)
    local x, y = #a.e + #a.l, #b.e + #b.l
    if x ~= y then return x > y end
    local ar, am = Detail(a)
    local br, bm = Detail(b)
    if ar ~= br then return ar > br end
    if am ~= bm then return am > bm end
    return (a.nv or 0) > (b.nv or 0)
end

-- Nights, newest first, optionally only since a time and/or one raid: { night, ... }. nights: another
-- set of nights to list (for tests); default the saved ones.
-- From the saved ones, only guild raids with something in them, one per Discord raid and team (the
-- fullest copy), unless all. A weekly raid posted in the addon has the same p every week: copies of one
-- raid start within a day.
function RN.List(since, code, nights, all)
    local out = {}
    local pick = not nights and not all
    local best, posted = {}, {}
    for _, n in pairs(nights or RN.Nights()) do
        if (not since or (n.at or 0) >= since) and (not code or n.r == code) then
            if not pick then
                out[#out + 1] = n
            elseif RN.IsGuild(n) and RN.HasNews(n) and not n.p:match("^d:%d") then
                posted[#posted + 1] = n
            elseif RN.IsGuild(n) and RN.HasNews(n) then
                local b = best[n.p]
                if not b or Fuller(n, b) then best[n.p] = n end
            end
        end
    end
    table.sort(posted, function(a, b) return (a.at or 0) < (b.at or 0) end)
    local latest = {}
    for _, n in ipairs(posted) do
        local r = latest[n.p]
        if not r or (n.at or 0) - r.first > 86400 then
            r = { first = n.at or 0 }
            latest[n.p] = r
            best[r] = n
        elseif Fuller(n, best[r]) then
            best[r] = n
        end
    end
    if pick then for _, n in pairs(best) do out[#out + 1] = n end end
    table.sort(out, function(a, b) if a.at ~= b.at then return a.at > b.at end return a.k < b.k end)
    return out
end

-- My records that aren't guild raids (the You page's Other raids), newest first. all: every held one
-- that isn't a guild raid, not only mine.
function RN.Others(all)
    local out = {}
    for _, n in pairs(RN.Nights()) do
        if not RN.IsGuild(n) and RN.HasNews(n) and (all or n.mine) and not n.dev then out[#out + 1] = n end
    end
    table.sort(out, function(a, b) if a.at ~= b.at then return a.at > b.at end return a.k < b.k end)
    return out
end

-- The one-time clear (10 Dec): records, and my own numbers, from before FRESH_AT go.
-- Once per save: short wipes kept by older versions come out of the records already here.
local function SweepShortWipes(g)
    if g.rnShortSweep == RN.SHORT_SWEEP then return end
    g.rnShortSweep = RN.SHORT_SWEEP                -- first: a bad record can't make it run every time
    local gone = 0
    for _, n in pairs(type(g.raidNights) == "table" and g.raidNights or {}) do gone = gone + RN.DropShortWipes(n) end
    for _, n in pairs(type(g.raidNights) == "table" and g.raidNights or {}) do ns.Safe(RN.FillGaps, n) end
    for _, byKey in pairs(type(g.raidMe) == "table" and g.raidMe or {}) do
        for _, me in pairs(type(byKey) == "table" and byKey or {}) do gone = gone + RN.DropShortWipesMine(me) end
    end
    if gone > 0 then ns.Log("raid record: took out " .. gone .. " wipe(s) shorter than " .. RN.MIN_WIPE .. " s or false kill(s)") end
end

function RN.Fresh()
    local g = ns.GuildData()
    if g then SweepShortWipes(g) end
    if not g or g.rnFresh == RN.FRESH_AT then return 0 end
    local gone = 0
    local list = type(g.raidNights) == "table" and g.raidNights or {}
    for k, n in pairs(list) do
        if type(n) ~= "table" or (n.at or 0) < RN.FRESH_AT then list[k] = nil; gone = gone + 1 end
    end
    for _, byKey in pairs(type(g.raidMe) == "table" and g.raidMe or {}) do
        if type(byKey) == "table" then
            for k, me in pairs(byKey) do
                if type(me) ~= "table" or (me.at or 0) < RN.FRESH_AT then byKey[k] = nil end
            end
        end
    end
    for _, byBoss in pairs(type(g.raidMeHist) == "table" and g.raidMeHist or {}) do
        if type(byBoss) == "table" then
            for _, kills in pairs(byBoss) do
                if type(kills) == "table" then
                    for i = #kills, 1, -1 do
                        if type(kills[i]) ~= "table" or (kills[i].at or 0) < RN.FRESH_AT then table.remove(kills, i) end
                    end
                end
            end
        end
    end
    if RN.cur and not list[RN.cur] then RN.cur = nil end
    g.rnFresh = RN.FRESH_AT
    if gone > 0 then ns.Log("raid record: cleared " .. gone .. " test record(s) from before the update") end
    return gone
end

---------------------------------------------------------------------------------------------------
-- Where am I: one of our raids (its code), or nil.

-- "The Barrow Deeps", "Barrow Deeps!" and "barrow deeps" all match.
local function Loose(s)
    s = string.lower(s or ""):gsub("^the%s+", ""):gsub("[^%w]", "")
    return s
end
function RN.CodeFor(name)
    if type(name) ~= "string" or name == "" then return nil end
    local want = Loose(name)
    for _, r in ipairs(ns.RaidData.LIST) do
        if Loose(r.name) == want then return r.code end
    end
    for _, r in ipairs(ns.RaidData.LIST) do
        if r.word and want:find(r.word, 1, true) then return r.code end
    end
    return nil
end

-- Any raid that isn't ours is recorded as this, with the game's name for it.
RN.OTHER = "xx"
function RN.Known(code) return code == RN.OTHER or ns.RaidData.BY_CODE[code or ""] ~= nil end
function RN.RaidName(n)
    local r = n and ns.RaidData.BY_CODE[n.r or ""]
    return r and r.name or (n and n.zn) or "?"
end
RN.zone = nil                    -- the game's name for the raid I'm in now

local missLogged = {}
function RN.Here()
    if RN.pretend then RN.zone = nil return RN.pretend end
    if not GetInstanceInfo then return nil end
    local ok, name, kind = pcall(GetInstanceInfo)
    name, kind = ok and Public(name, "string"), ok and Public(kind, "string")
    if kind ~= "raid" then return nil end
    RN.zone = name and ns.CutLetters(name, 40) or nil
    local code = RN.CodeFor(name)
    if not code then
        if name and not missLogged[name] then
            missLogged[name] = true
            ns.Log("raid record: a raid we don't know by this name, recorded as another raid: " .. name)
        end
        code = RN.OTHER
    end
    return code
end

---------------------------------------------------------------------------------------------------
-- The group: who's in it now.

local function Raids() return ns.Raids end
local function Dev() return RN.pretend ~= nil end

-- Everyone in my group now: { { key, unit, class, guild = bool, on = connected } }. Fake guildies who
-- "joined" (sim) only count while pretending (dev).
function RN.Group()
    local out = {}
    for key, unit in pairs(Raids().Units()) do
        if unit == "sim" then
            if Dev() then
                local m = ns.Guild.Get(key)
                out[#out + 1] = { key = key, unit = unit, class = m and m.class or "WARRIOR", guild = true, on = true }
            end
        else
            local _, class = UnitClass(unit)
            local on = true
            if UnitIsConnected and unit ~= "player" then on = Public(UnitIsConnected(unit), "boolean") ~= false end
            local inGuild = unit ~= "player" and select(2, ns.Guild.UnitMember(unit)) or nil
            out[#out + 1] = { key = key, unit = unit, class = Public(class, "string") or "?",
                guild = key == ns.me or ns.Guild.IsMember(key) or inGuild == true, on = on }
        end
    end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end

-- Who records the night: the leader with the addon, else the loot master with it, else the first
-- addon user (by name). Me counts as an addon user.
local function HasAddon(key)
    if not key then return false end
    if key == ns.me then return true end
    local u = ns.Comm.users[key]
    if not u then return false end
    if u.sim then return Dev() end
    -- Older versions read the group in a fight and got nobody (10 Dec): they don't record for us.
    return ns.CompareVersions(u.ver or "0", RN.MIN_VER) >= 0
end
function RN.Recorder()
    if not Raids().InGroup() then return ns.me end
    local lead = Raids().Leader()
    if HasAddon(lead) then return lead end
    local lm = Raids().GameLootMaster() or Raids().PickedLootMaster()
    if HasAddon(lm) then return lm end
    for _, p in ipairs(RN.Group()) do
        if HasAddon(p.key) then return p.key end
    end
    return ns.me
end

---------------------------------------------------------------------------------------------------
-- The night I'm in.

-- The raid post this night belongs to: one for the same raid within 3 hours that I posted, lead,
-- or signed up for. Returns key, event, its time.
-- keys: the guildies in my group, me too. The raid most of them posted, lead or signed up for (a raider
-- who never signed up still records the guild's raid); a tie: mine first, then the closest in time.
local function FindPost(code, keys)
    local best, bestE, bestAt, bestD, bestMine, bestN
    local now = Now()
    local function On(e, at, k) return e.owner == k or e.ld == k or Raids().StatusOf(e, k, at) ~= nil end
    for _, it in ipairs(Raids().List()) do
        local e = it.e
        local d = math.abs(it.at - now)
        if e.rd == code and d <= 3 * 3600 then
            local mine, c = On(e, it.at, ns.me), 0
            for k in pairs(keys) do if On(e, it.at, k) then c = c + 1 end end
            local better
            if not best then better = true
            elseif c ~= bestN then better = c > bestN
            elseif mine ~= bestMine then better = mine
            else better = d < bestD end
            if c > 0 and better then
                best, bestE, bestAt, bestD, bestMine, bestN = it.key, e, it.at, d, mine, c
            end
        end
    end
    return best, bestE, bestAt
end

-- A Discord raid record link: p = "d:<raid id>" or "d:<raid id>/<team number>".
local function DiscordId(n)
    return type(n.p) == "string" and n.p:match("^d:(%d+)") or nil
end

local function Killed(n)
    for _, e in ipairs(n.e) do if e.o == 1 then return true end end
    return false
end

-- Raids organised on Discord (Zacslip, 9 Dec): link the record to the Discord raid and the team my
-- group is in (RaidPlan.FindTeam), for the stats: pa = its start (on time), pi = placed in that team
-- (attendance), ps = pi + the team's share of the bench (sign-up depth), roles from Discord. People
-- drift in after zoning, so the team is picked again until the first kill. A raid posted in the
-- addon (FindPost) wins: it's never replaced.
-- Only a group that's at least half guildies is a guild raid (Zacslip's rule, 10 Dec, back on 13 Dec:
-- a guildie signed up for the guild's raid who joins a pug at the same time mustn't link the pug to it).
-- Live: the group now. Later (keys given, Relink): the guildies the record holds against the biggest
-- the group was.
function RN.HalfGuild(n, live)
    local g, size = 0, 0
    if live then
        for _, p in ipairs(RN.Group()) do
            size = size + 1
            if p.guild then g = g + 1 end
        end
    else
        size = (n.gs or 0) > 0 and n.gs or (#n.m + #n.x)
        g = math.min(#n.m, size)
    end
    return size == 0 or g * 2 >= size
end

-- Link the record to a raid posted in the addon, by the same rule (half the group are guildies), picked
-- again as people come in until the first kill.
local function LinkPost(n)
    if n.p and (DiscordId(n) or Killed(n)) then return end
    if not RN.HalfGuild(n, true) then
        n.p, n.pa, n.pi, n.ps = nil, nil, nil, nil
        return
    end
    local keys = { [ns.me] = true }
    for _, p in ipairs(RN.Group()) do if p.key and p.guild then keys[p.key] = true end end
    local pk, pe, pat = FindPost(n.r, keys)
    if not pk then return end
    n.p, n.pa = pk, pat
    local c = Raids().Counts(pe, pat)
    n.pi, n.ps = c.total, c.total + c.signed
end

local function LinkDiscord(n, keys, at)
    if n.p and not DiscordId(n) then return end
    if n.p and Killed(n) then return end
    local live = not keys
    if live then
        keys = { [ns.me] = true }
        for _, p in ipairs(RN.Group()) do if p.key then keys[p.key] = true end end
    end
    local f = ns.RaidPlan and ns.RaidPlan.FindTeam(n.r, at or Now(), keys, n.p)
    if not f then return end
    if not RN.HalfGuild(n, live) then
        -- Before the first kill the link follows the group: a group now under half guildies loses it.
        if n.p then ns.Log("raid record: under half the group are guildies, not a guild raid") end
        n.p, n.pa, n.pi, n.ps = nil, nil, nil, nil
        return
    end
    n.p = "d:" .. f.plan.raid.id .. (f.index and ("/" .. f.index) or "")
    n.pa = f.plan.start
    if f.team then
        n.pi = #f.team.people
        n.ps = n.pi + math.floor(f.bench / math.max(1, f.teams) + 0.5)
    else
        n.pi, n.ps = nil, nil
    end
    -- Members taken before the link (or before Discord knew them) get their Discord role.
    local id = DiscordId(n)
    for i, k in ipairs(n.m) do
        if (n.ro[i] or "") == "" then n.ro[i] = ns.RaidPlan.DiscordRole(id, k) end
    end
end

local function RoleOf(key, post, at, n)
    local id = n and DiscordId(n)
    if id then return ns.RaidPlan.DiscordRole(id, key) end
    local a = post and post.rs and post.rs[key]
    if a and a.at == at and (a.r == "t" or a.r == "h" or a.r == "d") then return a.r end
    return ""
end

function RN.Current()
    local n = RN.cur and RN.Nights()[RN.cur]
    if n and Now() - (n.lt or n.at) > RN.GAP then RN.cur, n = nil, nil end
    return n
end

-- Start or carry on my night, if I'm in a group inside one of our raids.
local StartSaved                 -- below: note the saved list when a record starts or resumes
function RN.Check()
    if not ns.Features.On("raids") then return nil end      -- the guild switched Raids off: nothing is recorded
    local code = RN.Here()
    if not code or not (Raids().InGroup() or Dev()) then return nil end
    RN.Fresh()
    local n = RN.Current()
    if n and n.r == code and (code ~= RN.OTHER or n.zn == RN.zone) then return n end
    -- After a /reload: my latest night in this raid, if it's still going.
    for _, old in ipairs(RN.List(Now() - RN.GAP, code, nil, true)) do
        if Now() - (old.lt or old.at) <= RN.GAP and old.mine and (code ~= RN.OTHER or old.zn == RN.zone) then
            RN.cur = old.k
            StartSaved()
            return old
        end
    end
    local now = Now()
    n = { k = ns.me .. "@" .. now, r = code, at = now, lt = now, by = ns.me, m = {}, c = {}, ro = {}, x = {},
        e = {}, l = {}, g = 0, nv = 0, mine = true, dev = Dev() or nil, zn = code == RN.OTHER and RN.zone or nil }
    LinkPost(n)
    LinkDiscord(n)
    RN.Nights()[n.k] = n
    RN.cur = n.k
    StartSaved()
    ns.Log("raid record: started in " .. RN.RaidName(n))
    ns.Fire("RAID_NIGHT")
    return n
end

-- Add everyone in my group now to the night: guildies to members (with class and role), others as
-- classes only. Returns the present-at-a-kill indexes (connected guildies), and whether that's all.
local function TakeGroup(n)
    local idx = {}
    for i, k in ipairs(n.m) do idx[k] = i end
    local wasP, wasAt = n.p, n.pa
    LinkPost(n)
    LinkDiscord(n)
    local post, at
    if n.p then post, at = ns.Calendar.Store() and ns.Calendar.Store()[n.p], n.pa end
    if post and (n.p ~= wasP or at ~= wasAt) then       -- another raid than before: its roles
        for i, k in ipairs(n.m) do n.ro[i] = RoleOf(k, post, at, n) end
    end
    local present, x = {}, {}
    for _, p in ipairs(RN.Group()) do
        if p.guild then
            if not idx[p.key] and #n.m < RN.MAX_M then
                n.m[#n.m + 1] = p.key
                n.c[#n.m] = p.class
                n.ro[#n.m] = RoleOf(p.key, post, at, n)
                idx[p.key] = #n.m
            end
            if p.on and idx[p.key] then present[#present + 1] = idx[p.key] end
        else
            x[#x + 1] = p.class
        end
    end
    if #x > #n.x then n.x = x end            -- the most raiders from outside the guild seen at once
    local size = Public(GetNumGroupMembers and GetNumGroupMembers(), "number") or 0
    if size > (n.gs or 0) then n.gs = math.min(size, 40) end
    -- How the group's names matched the roster (dg, shared): "20: 3 roster, 15 first, 2 game, 0 none".
    -- Raid records counted only the recorder as a guildie (10 Dec); this shows why on the next ones.
    local c = { roster = 0, first = 0, game = 0, none = 0 }
    local total = 0
    for _, unit in pairs(Raids().Units()) do
        if unit ~= "player" and unit ~= "sim" then
            local _, _, how = ns.Guild.UnitMember(unit)
            c[how or "none"] = (c[how or "none"] or 0) + 1
            total = total + 1
        end
    end
    n.dg = string.format("%d: %d roster, %d first, %d game, %d none", total, c.roster, c.first, c.game, c.none)
    -- The group's leader in game, the first one seen (11 Dec: names the group on Raids > Stats; the
    -- recorder isn't always the leader, and one Discord post can hold two groups).
    if not n.gl then
        local lead = Raids().Leader()
        if lead then n.gl = lead end
    end
    table.sort(present)
    return present, #present == #n.m
end

-- Read my group into the record outside a fight too (10 Dec: records read only at a pull's end, in
-- combat, got nobody but the recorder; names may not be readable then). On joining, zoning in, after
-- a fight and on loot. A newer nv when someone new was added, so the next send carries them.
function RN.ReadGroup(n)
    if not n or (InCombatLockdown and InCombatLockdown()) then return false end
    local before, hadLead = #n.m + #n.x * 100 + (n.gs or 0) * 10000, n.gl
    local wasP = n.p
    TakeGroup(n)
    if #n.m + #n.x * 100 + (n.gs or 0) * 10000 ~= before or n.gl ~= hadLead or n.p ~= wasP then
        n.nv = math.max(Now(), n.nv + 1)
        ns.Fire("RAID_NIGHT")
        return true
    end
    return false
end
local readTimer
local function ReadSoon()
    if readTimer then return end
    readTimer = C_Timer.NewTimer(3, function()
        readTimer = nil
        ns.Safe(function() RN.ReadGroup(RN.Check()) end)
    end)
end

local pull = nil                 -- { id, name, s } the boss fight going on now
local heard = {}                 -- night key -> pulls in the newest copy heard from someone else

local function Packed(n)
    -- Only these fields go: my own numbers (raidMe) are never part of a night.
    return { t = "RN", n = n.k, r = n.r, zn = n.zn, at = n.at, p = n.p, pa = n.pa, pi = n.pi, ps = n.ps, m = n.m, c = n.c,
        ro = n.ro, x = n.x, e = n.e, l = n.l, g = n.g, nv = n.nv, dg = n.dg, gs = n.gs, li = n.li, gl = n.gl, w = n.w, wc = n.wc,
        rf = RN.RF }
end

local Ser = LibStub("AceSerializer-3.0")
RN.ONE_MAX = 7400                -- an RN up to this goes whole; bigger goes in parts of PART_SIZE
RN.PART_SIZE = 3800              -- a part's text is escaped again inside its message (each ^, ~ or space
                                 -- doubles): even all doubled it stays under 8 KB
RN.MAX_PARTS = 16
RN.PART_WAIT = 180

function RN.Send(n, channel, target)
    if not n or n.dev then
        if n then ns.Log("(dev) raid record kept on this screen") end
        return false
    end
    if not RN.IsGuild(n) then return false end      -- not a guild raid: stays on this PC
    channel = channel or "GUILD"
    local prio = channel == "WHISPER" and "BULK" or nil
    local msg = Packed(n)
    msg.v = ns.PROTOCOL
    local text = Ser:Serialize(msg)
    if #text <= RN.ONE_MAX then return ns.Comm.Send(msg, channel, target, prio) end
    local of = math.ceil(#text / RN.PART_SIZE)
    if of > RN.MAX_PARTS then
        -- Too big: leave players' rows out of the message, oldest wipes first, then oldest kills.
        -- The record on this PC keeps them all.
        local e, cut = {}, 0
        for i, x in ipairs(n.e) do e[i] = x end
        msg.e = e
        for _, kills in ipairs({ 0, 1 }) do
            for i, x in ipairs(e) do
                if of <= RN.MAX_PARTS then break end
                if x.pm and x.o == kills then
                    local copy = {}
                    for k, v in pairs(x) do copy[k] = v end
                    copy.pm = nil
                    e[i] = copy
                    cut = cut + 1
                    text = Ser:Serialize(msg)
                    of = math.ceil(#text / RN.PART_SIZE)
                end
            end
        end
        if cut > 0 then ns.Log("raid record: players' rows of " .. cut .. " pulls left out of the message (too big)") end
        if #text <= RN.ONE_MAX then return ns.Comm.Send(msg, channel, target, prio) end
    end
    if of > RN.MAX_PARTS then
        ns.Log("raid record: too big to send (" .. #text .. " bytes)")
        return false
    end
    for i = 1, of do
        ns.Comm.Send({ t = "RNP", n = n.k, nv = n.nv, i = i, of = of,
            s = text:sub((i - 1) * RN.PART_SIZE + 1, i * RN.PART_SIZE) }, channel, target, prio or "BULK")
    end
    return true
end

-- A pull ended: send it now if I record the night, else only if the recorder stays quiet.
local function Share(n, wait)            -- wait: always take turns
    if not wait and RN.Recorder() == ns.me then RN.Send(n) return end
    local want = #n.e
    -- A random extra wait, so several copies don't all go at the same moment (the first one heard stops the rest).
    C_Timer.After(RN.FALLBACK + math.random() * 20, function()
        if (heard[n.k] or 0) >= want or not RN.Nights()[n.k] then return end
        ns.Log("raid record: nothing from the recorder, sending my copy")
        RN.Send(n)
    end)
end

---------------------------------------------------------------------------------------------------
-- Every player's meter row on a pull (Zacslip 12 Dec: names, DPS, HPS, damage, healing, taken).
-- The night holds the names once (w, with their classes in wc); a pull's pm is one short string,
-- "i:dd:hd:td:dn" per player joined by commas, numbers in base 36 (i = the name's place in w,
-- dn = deaths). Kept this small so a 40-player raid of many pulls still fits one shared record.

RN.MAX_W = 80                    -- names on one night's meter
RN.MAX_PM = 4000                 -- letters in one pull's rows

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function B36(v)
    v = math.floor(tonumber(v) or 0)
    if v <= 0 then return "0" end
    local t = {}
    while v > 0 do
        local r = v % 36
        t[#t + 1] = DIGITS:sub(r + 1, r + 1)
        v = (v - r) / 36
    end
    return string.reverse(table.concat(t))
end
RN.B36 = B36
-- Base 36 back to a number, or nil (at most 8 digits: up to about 2.8 million million). Not
-- tonumber(s, 36): Lua 5.1 on Windows stops at 4294967295 there without saying so (seen in the tests).
local function D36(s)
    if type(s) ~= "string" or #s == 0 or #s > 8 then return nil end
    local v = 0
    for j = 1, #s do
        local d = DIGITS:find(s:sub(j, j), 1, true)
        if not d then return nil end
        v = v * 36 + d - 1
    end
    return v
end
RN.D36 = D36

-- A meter name, made safe and short: no colour codes or control letters, no realm. nil if none.
function RN.CleanName(v)
    if type(v) ~= "string" then return nil end
    local k = ns.Key((v:gsub("[|%c]", "")))
    if not k or k == "" or k == "?" then return nil end
    return ns.CutLetters(k, 40)
end

-- The place of a name in the night's list (added if new, while there's room), or nil.
function RN.NameIndex(n, name, class)
    n.w, n.wc = n.w or {}, n.wc or {}
    for i, x in ipairs(n.w) do
        if x == name then
            if (n.wc[i] or "?") == "?" and class and class ~= "?" then n.wc[i] = class end
            return i
        end
    end
    if #n.w >= RN.MAX_W then return nil end
    n.w[#n.w + 1] = name
    n.wc[#n.w] = class or "?"
    return #n.w
end

-- Rows { name, class, dd, hd, td, dn } into one pull's string (nil when there are none).
function RN.EncodeRows(n, rows)
    local out, seen = {}, {}
    for _, r in ipairs(rows or {}) do
        local i = r.name and RN.NameIndex(n, r.name, r.class)
        if i and not seen[i] then
            seen[i] = true
            local one = B36(i) .. ":" .. B36(r.dd) .. ":" .. B36(r.hd) .. ":" .. B36(r.td) .. ":" .. B36(r.dn)
            if #table.concat(out, ",") + #one + 1 > RN.MAX_PM then break end
            out[#out + 1] = one
        end
    end
    return #out > 0 and table.concat(out, ",") or nil
end

-- A pull's rows: { { i, name, class, dd, hd, td, dn } } (empty when the pull has none). Read again
-- only when the string or the name list changes.
local decoded = setmetatable({}, { __mode = "k" })
function RN.DecodeRows(n, e)
    if type(e) ~= "table" or type(e.pm) ~= "string" then return {} end
    local w, wc = n.w or {}, n.wc or {}
    local c = decoded[e]
    if c and c.pm == e.pm and c.nw == #w then return c.rows end
    local rows = {}
    for item in e.pm:gmatch("[^,]+") do
        local a, b, cc, d, f = item:match("^(%w+):(%w+):(%w+):(%w+):(%w+)$")
        local i = D36(a)
        if i and w[i] and w[i] ~= "?" then              -- "?" = a name that came in broken
            rows[#rows + 1] = { i = i, name = w[i], class = wc[i] or "?", dd = D36(b) or 0,
                hd = D36(cc) or 0, td = D36(d) or 0, dn = D36(f) or 0 }
        end
    end
    decoded[e] = { pm = e.pm, nw = #w, rows = rows }
    return rows
end

-- A pull's rows from a message, checked: every number a whole number in range, every name known,
-- one row per name. Returns the clean string, or nil.
local function CleanRows(pm, nw)
    if type(pm) ~= "string" or #pm > RN.MAX_PM then return nil end
    local out, seen = {}, {}
    for item in pm:gmatch("[^,]+") do
        local a, b, c, d, f = item:match("^(%w+):(%w+):(%w+):(%w+):(%w+)$")
        local i = Num(D36(a), 1, nw)
        local dd, hd, td, dn = Num(D36(b), 0, 2 ^ 40), Num(D36(c), 0, 2 ^ 40), Num(D36(d), 0, 2 ^ 40), Num(D36(f), 0, 200)
        if i and dd and hd and td and dn and not seen[i] then
            seen[i] = true
            out[#out + 1] = B36(i) .. ":" .. B36(dd) .. ":" .. B36(hd) .. ":" .. B36(td) .. ":" .. B36(dn)
        end
    end
    return #out > 0 and table.concat(out, ",") or nil
end
RN.CleanRows = CleanRows

-- A copy without rows (its recorder runs an older version) keeps the rows my own copy has for the
-- same pull (same boss, started within 10 s).
-- 18 Dec (private PLAN_fight_readings.md step 4): raiders fill each other's gaps. A pull with no meter
-- numbers (the meter's fight didn't match the pull on that raider's PC) takes them from another copy
-- that has them for the same pull, marked fl = 1 ("from another raider's copy"). Returns how many.
local GROUP_FIELDS = { "dd", "hd", "td", "dn", "md", "rv" }
local function KeepRows(n, prev)
    if not prev or prev == n or type(prev.e) ~= "table" or type(n.e) ~= "table" then return 0 end
    local got = 0
    for _, e in ipairs(n.e) do
        if not e.pm or not e.dd then
            for _, pe in ipairs(prev.e) do
                -- Same pull: same boss, started or ended within 10 s (a copy that missed the start,
                -- after a /reload, has s = f: 12 Dec Onyxia's kill showed 0 s on two copies).
                if pe.i == e.i and (math.abs((pe.s or 0) - (e.s or 0)) <= 10 or math.abs((pe.f or 0) - (e.f or 0)) <= 10) then
                    if not e.dd and pe.dd and pe.o == e.o then
                        for _, f in ipairs(GROUP_FIELDS) do e[f] = pe[f] end
                        if e.s == e.f and (pe.f or 0) > (pe.s or 0) then e.s = pe.s end
                        if e.o == 1 and type(pe.cm) == "table" then e.cm = pe.cm end
                        e.pm = nil                         -- rows go with the numbers they came with
                        e.fl = 1
                        got = got + 1
                    end
                    if not e.pm and pe.pm then
                        e.pm = RN.EncodeRows(n, RN.DecodeRows(prev, pe))
                    end
                    break
                end
            end
        end
    end
    return got
end
-- The other copies of the same raid (same Discord raid and team) fill each other's gaps.
function RN.FillGaps(n)
    if not RN.IsGuild(n) or type(n.e) ~= "table" then return 0 end
    local got = 0
    for _, o in pairs(RN.Nights()) do
        if o ~= n and type(o) == "table" and o.p == n.p and o.r == n.r and type(o.e) == "table"
            and math.abs((o.at or 0) - (n.at or 0)) <= DAY then
            got = got + KeepRows(n, o) + KeepRows(o, n)
        end
    end
    return got
end

---------------------------------------------------------------------------------------------------
-- The game's damage meter: group totals for the fight that just ended.

-- Meter types (Enum.DamageMeterType; the numbers the probe saw, if the game doesn't list them).
local function MeterType(name, fallback)
    local e = Enum and Enum.DamageMeterType
    return (type(e) == "table" and type(e[name]) == "number") and e[name] or fallback
end

-- One meter list's rows: per class { n = players, sum }, and my own row's amount (isLocalPlayer).
local function Rows(r, byClass, key)
    local mine
    if not r or type(r.combatSources) ~= "table" then return nil end
    for _, row in ipairs(r.combatSources) do
        if type(row) == "table" then
            local cls = Public(row.classFilename, "string")
            local amt = Public(row.totalAmount, "number")
            local who = Public(row.name, "string") or Public(row.sourceGUID, "string")
            if ns.IsTrue(row.isLocalPlayer) and amt then mine = math.floor(amt) end
            if cls and amt and amt >= 0 then
                local c = byClass[cls]
                if not c then c = { who = {}, n = 0, dd = 0, hd = 0 }; byClass[cls] = c end
                if who and not c.who[who] then c.who[who] = true; c.n = c.n + 1 end
                c[key] = c[key] + math.floor(amt)
            end
        end
    end
    return mine
end

-- The newest fight on the meter: { dd, hd, td, dn, md, pr, me } (md = its length in seconds), or nil.
-- pr = every player's row { name, class, dd, hd, td, dn } (shared on the pull, RN.EncodeRows);
-- me = my own row { dd, hd, td, dead, ab, ic, dp, av, gd, gh, dt }: kept on this PC only (raidMe), never
-- sent. ab/ic/dp/av = absorbs, interrupts, dispels, avoidable damage taken (only when the game gives
-- that list: left out otherwise, so the You page shows nothing rather than a false 0); gd/gh = the
-- whole group's damage / healing (for my share); dt = when I first died, seconds into the fight.
-- One reading: get(type name, fallback number) gives the game's list for that meter type; md = its length.
local function ReadFrom(get, md)
    local function Read(name, fallback)
        local ok2, r = pcall(get, MeterType(name, fallback))
        if not ok2 or type(r) ~= "table" then return nil end
        return r
    end
    local function Total(r)
        local v = r and Public(r.totalAmount, "number")
        return v and v >= 0 and math.floor(v) or nil
    end
    local out = { md = md }
    local rd, rh, rt = Read("DamageDone", 0), Read("HealingDone", 2), Read("DamageTaken", 7)
    out.dd, out.hd, out.td = Total(rd), Total(rh), Total(rt)
    local d = Read("Deaths", 9)                   -- one row per death (its total stays 0)
    local dead = 0
    if d and type(d.combatSources) == "table" then
        out.dn = #d.combatSources
        for _, row in ipairs(d.combatSources) do
            if type(row) == "table" and ns.IsTrue(row.isLocalPlayer) then dead = dead + 1 end
        end
    end
    if out.md then out.md = math.floor(out.md + 0.5) end
    if not out.dd and not out.hd and not out.dn then return nil end
    local myD = Rows(rd, {}, "dd")
    local myH = Rows(rh, {}, "hd")
    local myT = Rows(rt, {}, "dd")
    -- Every player's row, by name (pr), most damage first.
    local by, pr = {}, {}
    local function P(row)
        -- Players only: a row without a player class (a pet, a guardian, a helper) is left out.
        local name = type(row) == "table" and RN.CleanName(Public(row.name, "string"))
        local class = name and Class(Public(row.classFilename, "string"))
        if not name or class == "?" then return nil end
        local p = by[name]
        if not p then
            p = { name = name, class = class, dd = 0, hd = 0, td = 0, dn = 0 }
            by[name] = p
            pr[#pr + 1] = p
        end
        return p
    end
    for _, x in ipairs({ { rd, "dd" }, { rh, "hd" }, { rt, "td" } }) do
        if x[1] and type(x[1].combatSources) == "table" then
            for _, row in ipairs(x[1].combatSources) do
                local amt = type(row) == "table" and Public(row.totalAmount, "number")
                local p = amt and amt >= 0 and P(row)
                if p then p[x[2]] = p[x[2]] + math.floor(amt) end
            end
        end
    end
    -- Deaths: for players already seen above (a death row may come without a class).
    if d and type(d.combatSources) == "table" then
        for _, row in ipairs(d.combatSources) do
            local name = type(row) == "table" and RN.CleanName(Public(row.name, "string"))
            local p = name and by[name]
            if p then p.dn = p.dn + 1 end
        end
    end
    table.sort(pr, function(a, b) if a.dd ~= b.dd then return a.dd > b.dd end return a.name < b.name end)
    if #pr > 0 then out.pr = pr end
    if myD or myH or myT or dead > 0 then
        local me = { dd = myD or 0, hd = myH or 0, td = myT or 0, dead = dead, gd = out.dd, gh = out.hd }
        -- When I first died (Zacslip 6 Dec: death timing, time alive).
        if d and type(d.combatSources) == "table" then
            for _, row in ipairs(d.combatSources) do
                local t = type(row) == "table" and ns.IsTrue(row.isLocalPlayer) and Public(row.deathTimeSeconds, "number")
                if t and t >= 0 and (not me.dt or t < me.dt) then me.dt = math.floor(t + 0.5) end
            end
        end
        -- The extra lists (Zacslip 6 Dec): my amount, 0 if I'm not on a list the game did give.
        for _, x in ipairs({ { "ab", "Absorbs", 4 }, { "ic", "Interrupts", 5 }, { "dp", "Dispels", 6 }, { "av", "AvoidableDamageTaken", 8 } }) do
            local r = Read(x[2], x[3])
            if r and type(r.combatSources) == "table" then me[x[1]] = Rows(r, {}, "dd") or 0 end
        end
        out.me = me
    end
    return out
end

-- A fight on the meter by its id (the newest when id is nil). See ReadFrom for what comes back.
function RN.ReadMeter(id)
    local dm = C_DamageMeter
    if type(dm) ~= "table" or not dm.GetAvailableCombatSessions or not dm.GetCombatSessionFromID then return nil end
    local ok, list = pcall(dm.GetAvailableCombatSessions)
    if not ok or type(list) ~= "table" or #list == 0 then return nil end
    local entry = list[#list]
    if id then
        entry = nil
        for _, x in ipairs(list) do
            if type(x) == "table" and Public(x.sessionID, "number") == id then entry = x end
        end
        if not entry then return nil end
    end
    local sid = type(entry) == "table" and Public(entry.sessionID, "number")
    if not sid then return nil end
    return ReadFrom(function(kind) return dm.GetCombatSessionFromID(sid, kind) end,
        Public(entry.durationSeconds, "number"))
end

-- The game's Overall reading (it counts across fights), out of combat only (secret in combat). No length.
function RN.ReadOverall()
    if InCombatLockdown and InCombatLockdown() then return nil end
    local dm = C_DamageMeter
    if type(dm) ~= "table" or type(dm.GetCombatSessionFromType) ~= "function" then return nil end
    return ReadFrom(function(kind) return dm.GetCombatSessionFromType(0, kind) end, nil)
end

-- 23 Dec (private PLAN_fight_readings.md step 2). The second week of fight notes showed why pulls had no
-- numbers: the meter cut each Sonya Darkhallow wipe into 2-3 fights (67 + 139 + 21 s for a 236 s wipe),
-- and only the newest piece was read. And the Overall total before and after a pull matched the meter
-- exactly on every clean pull. So a pull's numbers can come from three places:
--   one fight   the meter's newest fight is the pull (about as long): as before;
--   pieces      every fight the meter started after the pull began, added up (rv = "p");
--   difference  Overall after the pull minus Overall before it (rv = "o"): everything done in between,
--               however the meter cut it (may hold trash pulled with the boss).
local function Plus(a, b) if a == nil then return b end if b == nil then return a end return a + b end
local function Minus(a, b) if a == nil or b == nil then return nil end return math.max(0, a - b) end
-- Two readings added up (pieces of one pull, in order: b came after a).
function RN.AddMeter(a, b)
    if not a then return b end
    if not b then return a end
    local out = { dd = Plus(a.dd, b.dd), hd = Plus(a.hd, b.hd), td = Plus(a.td, b.td), dn = Plus(a.dn, b.dn),
        md = Plus(a.md, b.md) }
    local by, pr = {}, {}
    for _, list in ipairs({ a.pr or {}, b.pr or {} }) do
        for _, p in ipairs(list) do
            local q = by[p.name]
            if not q then
                q = { name = p.name, class = p.class, dd = 0, hd = 0, td = 0, dn = 0 }
                by[p.name] = q
                pr[#pr + 1] = q
            end
            q.dd, q.hd, q.td, q.dn = q.dd + p.dd, q.hd + p.hd, q.td + p.td, q.dn + p.dn
        end
    end
    table.sort(pr, function(x, y) if x.dd ~= y.dd then return x.dd > y.dd end return x.name < y.name end)
    if #pr > 0 then out.pr = pr end
    if a.me or b.me then
        local ma, mb, me = a.me or {}, b.me or {}, {}
        for _, f in ipairs({ "dd", "hd", "td", "dead", "ab", "ic", "dp", "av", "gd", "gh" }) do me[f] = Plus(ma[f], mb[f]) end
        -- When I first died: in the first piece I died in, counted from the pull's start.
        me.dt = ma.dt or (mb.dt and mb.dt + (a.md or 0)) or nil
        out.me = me
    end
    return out
end
-- What was done between two Overall readings (after minus before). Only the lists both readings have.
function RN.SubMeter(after, before)
    if not after or not before then return nil end
    local out = { dd = Minus(after.dd, before.dd), hd = Minus(after.hd, before.hd), td = Minus(after.td, before.td),
        dn = Minus(after.dn, before.dn) }
    if not out.dd and not out.hd and not out.dn then return nil end
    local was = {}
    for _, p in ipairs(before.pr or {}) do was[p.name] = p end
    local pr = {}
    for _, p in ipairs(after.pr or {}) do
        local w = was[p.name] or { dd = 0, hd = 0, td = 0, dn = 0 }
        local q = { name = p.name, class = p.class, dd = math.max(0, p.dd - w.dd), hd = math.max(0, p.hd - w.hd),
            td = math.max(0, p.td - w.td), dn = math.max(0, p.dn - w.dn) }
        if q.dd + q.hd + q.td + q.dn > 0 then pr[#pr + 1] = q end
    end
    table.sort(pr, function(x, y) if x.dd ~= y.dd then return x.dd > y.dd end return x.name < y.name end)
    if #pr > 0 then out.pr = pr end
    if after.me and before.me then
        local me = {}
        for _, f in ipairs({ "dd", "hd", "td", "dead", "gd", "gh" }) do me[f] = Minus(after.me[f], before.me[f]) end
        out.me = me
    end
    return out
end

-- Is a meter length about the pull's length (30 s or 30 %)?
function RN.Fits(md, secs) return md ~= nil and secs ~= nil and math.abs(md - secs) <= math.max(30, secs * 0.3) end
-- Put the meter's numbers on a pull, if the meter's newest fight is that pull (about as long).
-- n: the night (for the players' names). how: "p" (pieces) or "o" (difference): already checked by
-- RN.ReadPull, kept on the pull as rv.
function RN.MeterOnPull(e, m, n, how)
    if not e or not m then return false end
    local secs = e.f - e.s
    if not how and m.md and not RN.Fits(m.md, secs) then
        ns.Log("raid record: the meter's last fight (" .. m.md .. " s) isn't this pull (" .. secs .. " s), left out")
        return false
    end
    e.dd, e.hd, e.td, e.dn, e.md = m.dd, m.hd, m.td, m.dn, m.md or (secs > 0 and secs or nil)
    e.rv = how
    if n and m.pr then e.pm = RN.EncodeRows(n, m.pr) end
    return true
end

---------------------------------------------------------------------------------------------------
-- My own raid numbers (the You page): kept on this PC only, for this character. Never in a message:
-- Packed() lists what's sent, and none of this is in a night. Each record holds its own copy of every
-- pull (boss, kill or wipe, times) so it never depends on the shared night's pull order.
--   raidMe[me][night key] = { r, zn, at, dev, p = { { i, n, o, s, f, dd, hd, td, dead } }, l = { { i, q, b } } }
--   raidMeTotals[me] = all-time sums, folded from records about to be pruned.
--   raidMeHist[me][boss key] = { { at, secs, dd, hd, td, dead, dev } }: every kill of mine, kept for
--          good (Zacslip 5 Dec: "keep every kill"), filled when a record is pruned, so the You page's
--          boss graphs go back further than the 26 weeks of full records. Never sent either.

function RN.Mine()
    local g = ns.GuildData()
    if not g or not ns.me then return {} end
    if type(g.raidMe) ~= "table" then g.raidMe = {} end
    if type(g.raidMe[ns.me]) ~= "table" then g.raidMe[ns.me] = {} end
    return g.raidMe[ns.me]
end
function RN.MineTotals()
    local g = ns.GuildData()
    if not g or not ns.me then return {} end
    if type(g.raidMeTotals) ~= "table" then g.raidMeTotals = {} end
    if type(g.raidMeTotals[ns.me]) ~= "table" then g.raidMeTotals[ns.me] = {} end
    return g.raidMeTotals[ns.me]
end

function RN.MineHist()
    local g = ns.GuildData()
    if not g or not ns.me then return {} end
    if type(g.raidMeHist) ~= "table" then g.raidMeHist = {} end
    if type(g.raidMeHist[ns.me]) ~= "table" then g.raidMeHist[ns.me] = {} end
    return g.raidMeHist[ns.me]
end
-- Which raid a record of mine is for: its raid code, or "xx/<zone>" for a raid we don't know.
function RN.MeRaidKey(me) return me.r == RN.OTHER and ("xx/" .. (me.zn or "?")) or me.r end

-- My record for a night (made the first time it's needed).
function RN.MeFor(n)
    local all = RN.Mine()
    local me = all[n.k]
    if not me then
        me = { r = n.r, zn = n.zn, at = n.at, dev = n.dev, p = {}, l = {} }
        all[n.k] = me
    end
    return me
end

-- A pull into my record; returns it so the meter row can be added once it's read.
local function MePull(n, e)
    local me = RN.MeFor(n)
    if #me.p >= RN.MAX_E then return nil end
    local p = { i = e.i, n = e.n, o = e.o, s = e.s, f = e.f }
    me.p[#me.p + 1] = p
    return p
end
-- My meter fields on a pull (and in the kept history).
RN.ME_FIELDS = { "dd", "hd", "td", "dead", "ab", "ic", "dp", "av", "gd", "gh", "dt" }
local function MeMeter(p, m)
    if not p or not m or not m.me then return end
    for _, f in ipairs(RN.ME_FIELDS) do p[f] = m.me[f] end
end

-- After a pull: wait till I'm out of combat (at most 60 s), read the meter, then go on.
local function AfterFight(then_)
    local waited = 0
    local function Try()
        if InCombatLockdown and InCombatLockdown() and waited < 60 then
            waited = waited + 2
            C_Timer.After(2, Try)
            return
        end
        ns.Safe(then_)
    end
    C_Timer.After(1, Try)
end

-- Drop wipes shorter than MIN_WIPE from a record (a reset, not a try). Versions before 0.33.0 kept
-- them, and a record started on one carries them on after the update (10 Dec Hyjal, pull 6: 1 s).
-- Loot points at pulls by place, so it moves with them; loot on a dropped pull becomes trash loot.
-- How long: from start to end, or the meter's length when the start wasn't seen (s = f: a /reload or
-- joining mid-fight). Unknown length: kept.
local function ShortWipe(e)
    if type(e) ~= "table" or e.o == 1 or e.b then return false end
    local s, f, md = tonumber(e.s), tonumber(e.f), tonumber(e.md)
    local secs = (s and f and f > s) and (f - s) or (md and md > 0 and md) or nil
    return secs ~= nil and secs < RN.MIN_WIPE
end
-- A false kill (17 Dec Hyjal): mid-wipe on Ala'ro the saved-raid list showed the boss "killed", so the
-- backup added a 0 s kill inside a 360 s wipe, and the raid kept wiping on it after. A kill with no
-- length (the backup's, or one whose start wasn't seen) that falls inside a wipe of the same boss is
-- that wipe, not a kill.
local function FalseKill(list, e)
    if type(e) ~= "table" or e.o ~= 1 then return false end
    local s, f = tonumber(e.s), tonumber(e.f)
    if not f or (not e.b and s ~= f) then return false end
    local want = Loose(e.n)
    for _, x in ipairs(list) do
        local xs, xf = type(x) == "table" and tonumber(x.s), type(x) == "table" and tonumber(x.f)
        if x ~= e and x.o ~= 1 and not x.b and xs and xf and xf > xs and xs <= f and f <= xf
            and Loose(x.n) == want then
            return true
        end
    end
    return false
end
local function DropIt(list, e) return ShortWipe(e) or FalseKill(list, e) end
function RN.DropShortWipes(n)
    if type(n) ~= "table" or type(n.e) ~= "table" then return 0 end
    local out, at, gone = {}, {}, 0
    for i, e in ipairs(n.e) do
        if DropIt(n.e, e) then gone = gone + 1 else out[#out + 1] = e; at[i] = #out end
    end
    if gone == 0 then return 0 end
    n.e = out
    for _, l in ipairs(type(n.l) == "table" and n.l or {}) do
        if type(l) == "table" and (tonumber(l.e) or 0) > 0 then l.e = at[l.e] or 0 end
    end
    return gone
end
-- The same for my own copy of a record (its loot names the boss, not the pull's place).
function RN.DropShortWipesMine(me)
    if type(me) ~= "table" or type(me.p) ~= "table" then return 0 end
    local drop = {}
    for i, p in ipairs(me.p) do drop[i] = DropIt(me.p, p) end
    local gone = 0
    for i = #me.p, 1, -1 do
        if drop[i] then table.remove(me.p, i); gone = gone + 1 end
    end
    return gone
end

---------------------------------------------------------------------------------------------------
-- Fight probe (13 Dec, private PLAN_fight_readings.md step 1): how the game's meter cuts a boss pull.
-- A middle Onyxia wipe got no numbers on any raider's copy (the meter's newest fight wasn't about as long
-- as the pull). Each pull now carries mr, a short note of what the meter showed, shared with the record
-- so every raider's copy tells us; nothing players see changes. Mob names and lengths only.
--   mr = "b<id> w<secs> d1 x1 r<why> n<secs> o<damage> a<secs> s<id:name:secs,...> +<id:name:secs,...>"
--   b = the meter's newest fight when the pull started, w = how long after the pull ended it was read,
--   d1 = I was dead at the end, x1 = the meter reset during the pull, r = ok / len (lengths didn't match)
--   / none (nothing to read), n = the newest fight's length at the read, o = the Overall damage done
--   since the last read out of combat before the pull, a = how old that read was at the pull's start,
--   s = the meter fights after b at the read, + = the same 5 s later if they changed.
RN.MR_MAX = 200
local probe = {}
RN.probe = probe
local function MeterList()
    local dm = C_DamageMeter
    if type(dm) ~= "table" or type(dm.GetAvailableCombatSessions) ~= "function" then return {} end
    local ok, list = pcall(dm.GetAvailableCombatSessions)
    return (ok and type(list) == "table") and list or {}
end
local function NewestID()
    local list = MeterList()
    local last = list[#list]
    return type(last) == "table" and Public(last.sessionID, "number") or nil
end
-- The fights after id: "id:name:secs,..." (names without the marks the note uses).
local function FightsAfter(id)
    local out = {}
    for _, x in ipairs(MeterList()) do
        local sid = type(x) == "table" and Public(x.sessionID, "number")
        if sid and (not id or sid > id) then
            local nm = (Public(x.name, "string") or "?"):gsub("[:,%s]+", "_"):sub(1, 24)
            local secs = Public(x.durationSeconds, "number")
            out[#out + 1] = sid .. ":" .. nm .. ":" .. (secs and math.floor(secs + 0.5) or "?")
        end
    end
    return table.concat(out, ",")
end
-- The Overall reading between bosses (probe.ov), the "before" of the next pull's difference. Taken 2 s
-- after combat ends and (23 Dec) again right after each pull's read: dead raiders leave combat before
-- the pull ends, so the first one is skipped then (pull still going), and on 18 Dec the Well of Sorrow
-- kill's difference held the wipe before it too (792403 + 990067, exactly).
function RN.ProbeOverall()
    if pull then return end                  -- between bosses only: a death mid-fight isn't "before"
    local v = RN.ReadOverall()
    if v and v.dd then probe.ov, probe.ovAt = v, Now() end
end
function RN.ProbeReset() probe.reset = true; probe.ov = nil end
local function Note(e, mr)
    e.mr = #mr > RN.MR_MAX and mr:sub(1, RN.MR_MAX) or mr
end
-- Kept on this PC too (the dev console's Raid log page): the last 60 pulls' notes.
local function KeepNote(n, e)
    YeahNahMateDB.ideaprobe = YeahNahMateDB.ideaprobe or {}
    local list = YeahNahMateDB.ideaprobe.fights or {}
    YeahNahMateDB.ideaprobe.fights = list
    list[#list + 1] = { at = e.f, k = n.k, b = e.n, o = e.o, secs = e.f - e.s, mr = e.mr }
    while #list > 60 do table.remove(list, 1) end
end
function RN.ProbeStart()
    probe.at, probe.base, probe.reset = Now(), NewestID(), false
    probe.ovBase, probe.ovAge = probe.ov, probe.ovAt and (Now() - probe.ovAt) or nil
end
-- After the read: what the meter showed, and why the numbers were or weren't taken.
function RN.ProbeNote(n, e, m, took)
    local parts = { "b" .. tostring(probe.base or "-"), "w" .. (Now() - e.f) }
    if UnitIsDeadOrGhost and ns.IsTrue(UnitIsDeadOrGhost("player")) then parts[#parts + 1] = "d1" end
    if probe.reset then parts[#parts + 1] = "x1" end
    parts[#parts + 1] = "r" .. (took and ((e.rv == "p" and "pc") or (e.rv == "o" and "ov") or "ok") or (m and "len" or "none"))
    local list = MeterList()                 -- n stays the newest fight's length (m may be pieces added up)
    local nmd = type(list[#list]) == "table" and Public(list[#list].durationSeconds, "number")
    if m and nmd then parts[#parts + 1] = "n" .. math.floor(nmd + 0.5) end
    local ov = not probe.reset and probe.ovBase and RN.ReadOverall()
    if ov and ov.dd and probe.ovBase.dd then parts[#parts + 1] = "o" .. (ov.dd - probe.ovBase.dd) .. " a" .. tostring(probe.ovAge) end
    local fights = FightsAfter(probe.base)
    parts[#parts + 1] = "s" .. fights
    Note(e, table.concat(parts, " "))
    local base = probe.base
    C_Timer.After(5, function()
        local again = FightsAfter(base)
        if again ~= fights then Note(e, e.mr .. " +" .. again) end
        KeepNote(n, e)
    end)
end

-- The meter's reading for a pull that just ended (step 2, see RN.AddMeter): the newest fight if it is
-- the pull; else every fight the meter started after the pull began, added up, if together they're
-- about as long; else the Overall difference. Pieces and difference need this pull's start to have
-- been seen (probe.at), and no meter reset since. Returns the reading and how (nil = one fight: then
-- RN.MeterOnPull still checks its length, and leaves it out if it isn't the pull).
function RN.ReadPull(e)
    local secs = e.f - e.s
    local newest = RN.ReadMeter()
    if newest and RN.Fits(newest.md, secs) then return newest, nil end
    if probe.reset or not probe.at or math.abs(probe.at - e.s) > 2 then return newest, nil end
    local sum, pieces = nil, 0
    for _, x in ipairs(MeterList()) do
        local sid = type(x) == "table" and Public(x.sessionID, "number")
        if sid and (not probe.base or sid > probe.base) then
            local m = RN.ReadMeter(sid)
            if m then sum, pieces = RN.AddMeter(sum, m), pieces + 1 end
        end
    end
    if pieces >= 2 and RN.Fits(sum.md, secs) then return sum, "p" end
    local d = probe.ovBase and RN.SubMeter(RN.ReadOverall(), probe.ovBase)
    if d and (d.dd or 0) > 0 then return d, "o" end
    return newest, nil
end

function RN.OnPullStart(id, name)
    local n = RN.Check()
    if not n then return end
    pull = { id = Public(id, "number"), name = Public(name, "string"), s = Now() }
    ns.Safe(RN.ProbeStart)
end

function RN.OnPullEnd(id, name, success)
    local n = RN.Check()
    if not n then pull = nil return end
    id, name = Public(id, "number"), Public(name, "string")
    if not id then pull = nil return end
    local now = Now()
    local seen = pull and pull.id == id
    local s = seen and pull.s or now
    pull = nil
    local ok = Public(success, "number") == 1 or success == true
    -- A wipe this short is a reset, not a try (a 19 s Onyxia "wipe" on 10 Dec). If its start wasn't
    -- seen (a /reload mid-fight) its length is unknown: kept, and the meter's length may come later.
    if not ok and seen and now - s < RN.MIN_WIPE then return end
    local present, all = TakeGroup(n)
    if #n.e >= RN.MAX_E then return end        -- loot points at pulls by place: never shift them
    local e = { i = id, n = name and ns.CutLetters(name, 40) or "?", s = s, f = now, o = ok and 1 or 0,
        k = (ok and not all) and present or nil }
    n.e[#n.e + 1] = e
    local mine = MePull(n, e)
    n.lt, n.nv = now, math.max(now, n.nv + 1)
    ns.Fire("RAID_NIGHT")
    AfterFight(function()
        RN.ReadGroup(n)                      -- names again, out of combat
        local m, how = RN.ReadPull(e)
        local took = RN.MeterOnPull(e, m, n, how)
        if took then
            MeMeter(mine, m)
            n.nv = math.max(Now(), n.nv + 1)
            ns.Fire("RAID_NIGHT")
        end
        ns.Safe(RN.ProbeNote, n, e, m, took)
        ns.Safe(RN.ProbeOverall)             -- the next pull's "before"
        Share(n)
    end)
end

---------------------------------------------------------------------------------------------------
-- Backup kills: if ENCOUNTER_END never comes in a new raid, BOSS_KILL or the saved-raid list still
-- catch the kill (its time is known, its fight length isn't: s = f).

-- Does the record already have this boss down (by id, or by name, loosely)?
local function HasKill(n, id, name)
    local want = name and Loose(name)
    for _, e in ipairs(n.e) do
        if e.o == 1 and ((id and id > 0 and e.i == id) or (want and want ~= "" and Loose(e.n) == want)) then return true end
    end
    return false
end
-- A made-up id for a boss known only by name (saved-raid list): the same name always gives the same id.
local function NameId(name)
    local h = 0
    for i = 1, #name do h = (h * 31 + name:byte(i)) % 900000 end
    return 1000000 + h
end

function RN.BackupKill(id, name, how)
    local n = RN.Check()
    if not n then return false end
    id, name = Public(id, "number"), Public(name, "string")
    if not name or name == "" or HasKill(n, id, name) or #n.e >= RN.MAX_E then return false end
    -- ENCOUNTER_END may still be on its way: a kill in the last 2 minutes with another name counts as it.
    local last = n.e[#n.e]
    if how == "saved" and last and last.o == 1 and Now() - last.f < 120 and not last.b then return false end
    -- Mid-fight the saved-raid list isn't to be trusted (17 Dec: Ala'ro showed "killed" during a wipe);
    -- the fight's own end says how it went.
    if how == "saved" and pull then return false end
    local now = Now()
    local present, all = TakeGroup(n)
    n.e[#n.e + 1] = { i = (id and id > 0) and id or NameId(Loose(name)), n = ns.CutLetters(name, 40), s = now, f = now, o = 1,
        k = (not all) and present or nil, b = 1 }
    MePull(n, n.e[#n.e])
    n.lt, n.nv = now, math.max(now, n.nv + 1)
    ns.Log("raid record: " .. name .. " kill caught by the backup (" .. how .. ")")
    ns.Fire("RAID_NIGHT")
    Share(n)
    return true
end

-- The saved-raid list: bosses that turned "killed" since the record started (or since the /reload).
local savedSeen = {}             -- record key -> { [loose boss name] = true } killed when first looked
local settling = {}              -- record key -> true until the game has answered our first ask: right after
                                 -- log-in its list is still empty, and says nothing about what's down
function RN.CheckSaved()
    local n = RN.Current()
    if not n or n.dev or not GetNumSavedInstances or not GetSavedInstanceEncounterInfo then return 0 end
    local ok, num = pcall(GetNumSavedInstances)
    num = ok and Public(num, "number") or 0
    -- The first look (when the record starts or resumes) only notes what's down already.
    local first = savedSeen[n.k] == nil or settling[n.k] == true
    savedSeen[n.k] = savedSeen[n.k] or {}
    local seen = savedSeen[n.k]
    local found = 0
    for i = 1, num do
        local ok2, name, lockId, _, _, locked = pcall(GetSavedInstanceInfo, i)
        name = ok2 and Public(name, "string")
        local code = name and (RN.CodeFor(name) or RN.OTHER)
        if name and Public(locked, "boolean") and code == n.r and (code ~= RN.OTHER or name == n.zn) then
            -- The lockout's ID: records on the same lockout are one run (a raid cleared over several
            -- raids). Shared with the record.
            lockId = Public(lockId, "number")
            if lockId and lockId > 0 and lockId < 2 ^ 53 and n.li ~= lockId then
                n.li = lockId
                n.nv = math.max((n.nv or 0) + 1, Now())
            end
            for j = 1, 40 do
                local ok3, boss, _, killed = pcall(GetSavedInstanceEncounterInfo, i, j)
                boss = ok3 and Public(boss, "string")
                if not boss then break end
                RN.NoteBossTotal(code, j)
                local key = Loose(boss)
                if Public(killed, "boolean") and not seen[key] then
                    seen[key] = true
                    if not first and RN.BackupKill(nil, boss, "saved") then found = found + 1 end
                end
            end
        end
    end
    return found
end

-- After a fight (out of combat), ask the game for the saved list again; UPDATE_INSTANCE_INFO answers.
local askedAt = 0
local function AskSaved()
    if not RN.Current() or GetTime() - askedAt < 20 or not RequestRaidInfo then return end
    askedAt = GetTime()
    pcall(RequestRaidInfo)
end
StartSaved = function()
    local n = RN.Current()
    if n and savedSeen[n.k] == nil and RequestRaidInfo then settling[n.k] = true end
    ns.Safe(RN.CheckSaved)
    askedAt = 0
    AskSaved()
end

---------------------------------------------------------------------------------------------------
-- Loot and gold, from the game's loot lines.

-- Which boss a drop now belongs to: the last kill, if it was recent and no pull has started since.
-- The window ends early when my next fight starts (10 Dec: the next trash pack's loot isn't the boss's).
RN.fightAt = 0                   -- when I last went into combat (PLAYER_REGEN_DISABLED)
local function Source(n)
    local last = n.e[#n.e]
    if last and last.o == 1 and not pull and Now() - last.f <= RN.LOOT_WIN and RN.fightAt <= last.f then return #n.e end
    return 0
end

local function ClassOfLooter(name)
    if type(name) ~= "string" or name == "" then return "?" end
    local key = ns.Key(name)
    local first = name:match("^([^%s%-]+)")
    for _, p in ipairs(RN.Group()) do
        if p.key == key or p.key:match("^([^%s]+)") == first then return p.class end
    end
    return "?"
end

-- Everything picked up but greys, from a boss or trash (Zacslip, 10 Dec: "track all loot that is
-- picked up and gold earned, everything except greys"). When the list is full, the oldest white goes
-- (then the oldest green) to make room; blues and epics are never pushed out.
function RN.OnLoot(link, looter)
    local n = RN.Check()
    if not n or type(link) ~= "string" then return false end
    local id = tonumber(link:match("item:(%d+)"))
    local q = ns.ItemQuality(link) or 0
    if not id then return false end
    local src = Source(n)
    if q < 1 then return false end
    if #n.l >= RN.MAX_L then
        local out
        for want = 1, 2 do
            if q >= want then
                for i, x in ipairs(n.l) do if (x.q or 0) <= want then out = i break end end
            end
            if out then break end
        end
        if not out then return false end
        table.remove(n.l, out)
    end
    -- Who got it, by name (Zacslip, 9 Dec: names on loot across the stats).
    local w = type(looter) == "string" and looter ~= "" and ns.Key((looter:gsub("[|%c]", ""))) or nil
    n.l[#n.l + 1] = { i = id, e = src, c = ClassOfLooter(looter), q = q, w = w and ns.CutLetters(w, 40) or nil }
    if looter == ns.me then
        local me = RN.MeFor(n)
        if #me.l < RN.MAX_L then me.l[#me.l + 1] = { i = id, q = q, b = src > 0 and n.e[src].n or nil } end
    end
    n.lt, n.nv = Now(), math.max(Now(), n.nv + 1)
    RN.ReadGroup(n)
    RN.LootChanged(n)
    ns.Fire("RAID_NIGHT")
    return true
end

-- Loot between pulls goes out too (10 Dec: a group farming trash after its last pull had loot nobody
-- else saw): the recorder sends the record LOOT_SEND after new loot, one send for everything in that
-- time. A pull ending sends it anyway.
RN.LOOT_SEND = 120
local lootTimer
function RN.LootChanged(n)
    if lootTimer or n.dev then return end
    lootTimer = C_Timer.NewTimer(RN.LOOT_SEND, function()
        lootTimer = nil
        local cur = RN.cur and RN.Nights()[RN.cur]
        if cur and RN.Recorder() == ns.me then RN.Send(cur) end
    end)
end

-- "1 Gold, 2 Silver, 3 Copper" in the game's own words -> copper.
local function MoneyWord(fmt, fallback)
    return (type(fmt) == "string" and fmt:gsub("%%d", "(%%d+)")) or fallback
end
function RN.ParseMoney(text)
    if type(text) ~= "string" then return 0 end
    local g = tonumber(text:match(MoneyWord(GOLD_AMOUNT, "(%d+) Gold"))) or 0
    local s = tonumber(text:match(MoneyWord(SILVER_AMOUNT, "(%d+) Silver"))) or 0
    local c = tonumber(text:match(MoneyWord(COPPER_AMOUNT, "(%d+) Copper"))) or 0
    return g * 10000 + s * 100 + c
end

-- My share of looted coin, times everyone in the group: about what the raid looted.
function RN.OnMoney(text)
    local n = RN.Check()
    if not n then return false end
    local copper = RN.ParseMoney(text)
    if copper <= 0 then return false end
    n.g = (n.g or 0) + copper * math.max(1, #RN.Group())
    return true
end

-- The game's loot line ("%s receives loot: %s.") as a pattern: each %s captures, %d is a number.
function RN.LinePattern(g)
    local pat = g:gsub("([%(%)%.%[%]%*%+%-%?%^%$])", "%%%1")
    pat = pat:gsub("%%%%", "%%"):gsub("%%s", "(.+)"):gsub("%%d", "%%d+")
    return "^" .. pat .. "$"
end
local LOOT_PATS
local function LootPatterns()
    local out = {}
    for _, g in ipairs({ LOOT_ITEM, LOOT_ITEM_MULTIPLE }) do
        if type(g) == "string" then out[#out + 1] = { pat = RN.LinePattern(g), other = true } end
    end
    for _, g in ipairs({ LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE }) do
        if type(g) == "string" then out[#out + 1] = { pat = RN.LinePattern(g), other = false } end
    end
    return out
end

-- A CHAT_MSG_LOOT line: who looted which item.
function RN.OnLootLine(text)
    if type(text) ~= "string" or not Public(text, "string") then return false end
    LOOT_PATS = LOOT_PATS or LootPatterns()
    for _, p in ipairs(LOOT_PATS) do
        local a, b = text:match(p.pat)
        if a then
            local who, rest = ns.me, a
            if p.other then who, rest = a, b end
            local link = rest and ns.FindItemLink(rest)
            if link then return RN.OnLoot(link, who) end
        end
    end
    return false
end

---------------------------------------------------------------------------------------------------
-- Receiving a night.


-- A message into a clean night, or nil.
function RN.Clean(msg)
    local now = Now()
    if type(msg.n) ~= "string" or #msg.n > 80 or not RN.Known(msg.r) then return nil end
    if msg.r == RN.OTHER and (type(msg.zn) ~= "string" or msg.zn == "") then return nil end
    local at, nv = Num(msg.at, 0, now + 600), Num(msg.nv, 0, now + 600)
    if not at or not nv or at < now - RN.KEEP_DAYS * DAY then return nil end
    local n = { k = msg.n, r = msg.r, at = at, nv = nv, lt = at, m = {}, c = {}, ro = {}, x = {}, e = {}, l = {},
        g = Num(msg.g, 0, 2 ^ 40) or 0, zn = msg.r == RN.OTHER and ns.CutLetters(msg.zn, 40) or nil,
        dg = type(msg.dg) == "string" and ns.CutLetters(msg.dg, 60) or nil, gs = Num(msg.gs, 0, 40),
        li = Num(msg.li, 1, 2 ^ 53 - 1),
        gl = type(msg.gl) == "string" and ns.Key(ns.CutLetters((msg.gl:gsub("[|%c]", "")), 40)) or nil }
    if type(msg.p) == "string" and #msg.p <= 80 then n.p = msg.p; n.pa = Num(msg.pa, 0, now + 30 * DAY) end
    n.pi, n.ps = Num(msg.pi, 0, 200), Num(msg.ps, 0, 200)
    local seen = {}
    if type(msg.m) == "table" then
        for i = 1, math.min(#msg.m, RN.MAX_M) do
            local k = type(msg.m[i]) == "string" and ns.Key(msg.m[i]) or nil
            if not k or seen[k] then return nil end              -- indexes must line up
            seen[k] = true
            n.m[i] = k
            n.c[i] = Class(type(msg.c) == "table" and msg.c[i])
            local r = type(msg.ro) == "table" and msg.ro[i]
            n.ro[i] = (r == "t" or r == "h" or r == "d") and r or ""
        end
    end
    if type(msg.x) == "table" then
        for i = 1, math.min(#msg.x, RN.MAX_M) do n.x[i] = Class(msg.x[i]) end
    end
    -- The meter's names (12 Dec): a bad one stays as "?" so the places in the list still line up.
    if type(msg.w) == "table" and #msg.w > 0 then
        n.w, n.wc = {}, {}
        for i = 1, math.min(#msg.w, RN.MAX_W) do
            n.w[i] = RN.CleanName(msg.w[i]) or "?"
            n.wc[i] = Class(type(msg.wc) == "table" and msg.wc[i])
        end
    end
    if type(msg.e) == "table" then
        for i = 1, math.min(#msg.e, RN.MAX_E) do
            local e = msg.e[i]
            if type(e) ~= "table" then return nil end
            local id, s, f = Num(e.i, 0, 2 ^ 31), Num(e.s, 0, now + 600), Num(e.f, 0, now + 600)
            if not id or not s or not f or f < s then return nil end
            local k
            if type(e.k) == "table" then
                k = {}
                for j = 1, math.min(#e.k, RN.MAX_M) do
                    local x = Num(e.k[j], 1, #n.m)
                    if x then k[#k + 1] = x end
                end
            end
            n.e[i] = { i = id, n = type(e.n) == "string" and ns.CutLetters(e.n, 40) or "?", s = s, f = f,
                o = e.o == 1 and 1 or 0, k = k, dd = Num(e.dd, 0, 2 ^ 40), hd = Num(e.hd, 0, 2 ^ 40),
                td = Num(e.td, 0, 2 ^ 40), dn = Num(e.dn, 0, 200), md = Num(e.md, 0, 86400), b = e.b == 1 and 1 or nil,
                pm = n.w and CleanRows(e.pm, #n.w) or nil,
                mr = type(e.mr) == "string" and ns.CutLetters(e.mr, RN.MR_MAX) or nil, fl = e.fl == 1 and 1 or nil,
                rv = (e.rv == "p" or e.rv == "o") and e.rv or nil }
            if type(e.cm) == "table" and e.o == 1 then
                local cm = {}
                for j = 1, math.min(#e.cm, 16) do
                    local c = e.cm[j]
                    local cls = type(c) == "table" and Class(c[1])
                    local np = type(c) == "table" and Num(c[2], 1, RN.MAX_M * 2)
                    if cls and cls ~= "?" and np then cm[#cm + 1] = { cls, np, Num(c[3], 0, 2 ^ 40) or 0, Num(c[4], 0, 2 ^ 40) or 0 } end
                end
                if #cm > 0 then n.e[i].cm = cm end
            end
            n.lt = math.max(n.lt, f)
        end
    end
    if type(msg.l) == "table" then
        for i = 1, math.min(#msg.l, RN.MAX_L) do
            local l = msg.l[i]
            local id = type(l) == "table" and Num(l.i, 1, 2 ^ 31)
            if id then
                local w = type(l.w) == "string" and ns.Key((l.w:gsub("[|%c]", ""))) or nil
                n.l[#n.l + 1] = { i = id, e = Num(l.e, 0, #n.e) or 0, c = Class(l.c), q = Num(l.q, 0, 7) or 0,
                    w = w and ns.CutLetters(w, 40) or nil }
            end
        end
    end
    return n
end

local function InMembers(n, key)
    for _, k in ipairs(n.m) do if k == key then return true end end
    return false
end

-- Take a night we've heard. A newer version replaces the whole night. A night from my own group with
-- another key is the same night: I take its key (the recorder's) for mine.
-- A copy that comes without a raid link (its recorder had no Discord data) keeps the link my own copy
-- has: the raid, its time and counts, and roles for members it has none for.
local function KeepLink(n, prev)
    if n.p or not (prev and prev.p) then return end
    n.p, n.pa, n.pi, n.ps = prev.p, prev.pa, prev.pi, prev.ps
    local role = {}
    for i, k in ipairs(prev.m or {}) do role[k] = prev.ro and prev.ro[i] end
    local id = DiscordId(n)
    for i, k in ipairs(n.m) do
        if (n.ro[i] or "") == "" then
            local r = (role[k] and role[k] ~= "") and role[k] or (id and ns.RaidPlan.DiscordRole(id, k)) or ""
            n.ro[i] = r
        end
    end
end

-- Could two records be the same raid? Not with different raid links (another team) or lockout IDs.
local function SameRaid(a, b)
    return a.r == b.r and (not a.p or not b.p or a.p == b.p) and (not a.li or not b.li or a.li == b.li)
end

-- A raider who joined late and became the recorder starts their own record, without the first bosses: put
-- in the pulls it lacks from the copy I hold, with who was there and the loot. A raid fights one boss at a
-- time, so a pull that overlaps one already there is the same one. Returns how many went in.
local function Merge(n, prev)
    if not prev or prev == n or n.dev or prev.dev or not SameRaid(n, prev) then return 0 end
    local add = {}
    for _, pe in ipairs(prev.e) do
        -- (a wipe that short, or without a known length, is a reset the recorder may have left out on purpose)
        local clash = (pe.o == 1 and HasKill(n, pe.i, pe.n)) or (pe.o ~= 1 and pe.f - (pe.s or pe.f) < RN.MIN_WIPE)
        for _, e in ipairs(n.e) do
            if (pe.s or pe.f) - 10 <= e.f and (e.s or e.f) - 10 <= pe.f then clash = true end
        end
        if not clash and #n.e + #add < RN.MAX_E then add[#add + 1] = pe end
    end
    if #add == 0 then return 0 end
    -- Everyone in my copy, by their place in this one. A pull without a list means "everyone", so those
    -- get their list before anybody is added.
    local place, whole = {}, #n.m
    for i, k in ipairs(n.m) do place[k] = i end
    for i, k in ipairs(prev.m) do
        if not place[k] and #n.m < RN.MAX_M then
            n.m[#n.m + 1] = k
            place[k] = #n.m
            n.c[#n.m], n.ro[#n.m] = prev.c[i] or "?", prev.ro and prev.ro[i] or ""
        end
    end
    if #n.m > whole then
        for _, e in ipairs(n.e) do
            if not e.k then
                e.k = {}
                for i = 1, whole do e.k[i] = i end
            end
        end
    end
    if #(prev.x or {}) > #(n.x or {}) then n.x = prev.x end
    -- The pulls, in order of time; loot follows its pull.
    local was, from = {}, {}
    for i, e in ipairs(n.e) do was[i] = e end
    for i, pe in ipairs(prev.e) do from[i] = pe end
    local new = {}                  -- my copy's pull -> the one put in
    for _, pe in ipairs(add) do
        local e = {}
        for f, v in pairs(pe) do e[f] = v end
        e.k = {}
        for i, k in ipairs(prev.m) do
            local there = pe.k == nil
            for _, j in ipairs(pe.k or {}) do if j == i then there = true end end
            if there and place[k] then e.k[#e.k + 1] = place[k] end
        end
        e.pm = pe.pm and RN.EncodeRows(n, RN.DecodeRows(prev, pe)) or nil
        new[pe] = e
        n.e[#n.e + 1] = e
    end
    table.sort(n.e, function(a, b) if a.s ~= b.s then return a.s < b.s end return a.f < b.f end)
    local at = {}
    for i, e in ipairs(n.e) do at[e] = i end
    local have = {}
    for _, l in ipairs(n.l) do
        l.e = was[l.e] and at[was[l.e]] or 0
        have[l.i] = (have[l.i] or 0) + 1
    end
    local function Loot(l, e)
        if #n.l < RN.MAX_L then n.l[#n.l + 1] = { i = l.i, e = e, c = l.c, q = l.q, w = l.w } end
    end
    for _, l in ipairs(prev.l) do
        local e = new[from[l.e]]
        if e then
            -- It may be there as trash loot already (they joined after the kill, while it was handed out).
            local there
            for _, x in ipairs(n.l) do if not there and x.e == 0 and x.i == l.i then there = x end end
            if there then
                there.e, there.w = at[e], there.w or l.w
                have[l.i] = (have[l.i] or 1) - 1
            else
                Loot(l, at[e])
            end
        elseif (have[l.i] or 0) > 0 then
            have[l.i] = have[l.i] - 1       -- both copies have this one
        else
            Loot(l, 0)
        end
    end
    n.g = math.max(n.g or 0, prev.g or 0)
    n.at, n.lt = math.min(n.at, prev.at), math.max(n.lt or n.at, prev.lt or prev.at)
    return #add
end
RN.Merge = Merge

-- Pulls went in: a newer version, shared so the recorder and everyone else have the whole raid too (the
-- first copy heard stops the others, see Share). Straight away only from the recorder in that raid's group:
-- once it has disbanded everyone would think they are, and all send at once.
local function Merged(n, got)
    if got == 0 then return end
    n.nv = n.nv + 1
    ns.Log("raid record: put " .. got .. " pull(s) it lacked into it")
    Share(n, not (Raids().InGroup() and RN.cur == n.k))
end

function RN.Take(n, from)
    local list = RN.Nights()
    heard[n.k] = math.max(heard[n.k] or 0, #n.e)    -- the sender's count, before short wipes go
    RN.DropShortWipes(n)
    local cur = RN.Current()
    local ours = cur and cur.k ~= n.k and cur.r == n.r and InMembers(n, ns.me) and math.abs(cur.at - n.at) <= RN.GAP
    if ours and not SameRaid(n, cur) then
        -- Another team's record: mine stays as it is. From someone in my group it's the raid I'm in now (an
        -- alt, after a raid with the other team).
        ours = false
        if Raids().Units()[from] then RN.cur, n.mine = n.k, true end
    end
    if ours then
        KeepLink(n, cur)
        KeepRows(n, cur)
        KeepRows(n, list[n.k])
        n.li = n.li or cur.li or (list[n.k] and list[n.k].li)                         -- a recorder on 0.33.0 sends no lockout ID
        n.gl = n.gl or cur.gl or (list[n.k] and list[n.k].gl)                         -- nor before 0.35.0 the group's leader
        list[cur.k] = nil
        -- My own record follows the night to its new key (added to one already there).
        local mine = RN.Mine()
        local old = mine[cur.k]
        if old then
            mine[cur.k] = nil
            local into = mine[n.k]
            if into then
                for _, x in ipairs(old.p) do into.p[#into.p + 1] = x end
                for _, x in ipairs(old.l) do into.l[#into.l + 1] = x end
                into.at = math.min(into.at, old.at)
            else
                mine[n.k] = old
            end
        end
        RN.cur = n.k
        n.mine = true
        if not list[n.k] or n.nv > list[n.k].nv then list[n.k] = n end
        list[n.k].mine = true
        Merged(list[n.k], Merge(list[n.k], cur))
        RN.FillGaps(list[n.k])
        ns.Log("raid record: joined " .. from .. "'s record of our raid")
        ns.Fire("RAID_NIGHT")
        return true
    end
    local old = list[n.k]
    if old and old.nv >= n.nv then
        -- Older than mine, but it can hold pulls mine lacks (I joined late and record; a raider sent theirs).
        local got = old.mine and Merge(old, n) or 0
        Merged(old, got)
        if got > 0 then ns.Fire("RAID_NIGHT") end
        return got > 0
    end
    KeepLink(n, old)
    KeepRows(n, old)
    if old then n.li, n.gl = n.li or old.li, n.gl or old.gl end   -- older recorders send no lockout ID / leader
    n.mine = n.mine or (old and old.mine) or nil
    list[n.k] = n
    -- A raid I was in: pulls my copy has and this one lacks stay.
    if old and old.mine then Merged(n, Merge(n, old)) end
    local got = RN.FillGaps(n)
    if got > 0 then ns.Log("raid record: " .. got .. " pull(s) got numbers from another raider's copy") end
    ns.Fire("RAID_NIGHT")
    return true
end

local function OnRN(msg, from, channel, isSelf)
    if isSelf or (channel ~= "GUILD" and channel ~= "WHISPER") or not ns.Guild.IsMember(from) then return end
    if msg.rf ~= RN.RF then return end                -- an older version's record
    local n = RN.Clean(msg)
    if not n then ns.Log("dropped: a raid record from " .. from .. " that doesn't add up") return end
    if not RN.IsGuild(n) or n.at < RN.FRESH_AT then return end
    if channel == "GUILD" and not InMembers(n, from) then
        ns.Log("dropped: a raid record from " .. from .. ", who wasn't in it")
        return
    end
    RN.Take(n, from)
end
ns.Comm.On("RN", OnRN)

-- Parts of a big record: kept by sender, record and version until all are here.
local parts = {}
ns.Comm.On("RNP", function(msg, from, channel, isSelf)
    if isSelf or (channel ~= "GUILD" and channel ~= "WHISPER") or not ns.Guild.IsMember(from) then return end
    local of, i = Num(msg.of, 2, RN.MAX_PARTS), Num(msg.i, 1, RN.MAX_PARTS)
    if type(msg.n) ~= "string" or #msg.n > 80 or not Num(msg.nv, 0, 2 ^ 40) or not of or not i or i > of
        or type(msg.s) ~= "string" or #msg.s > RN.PART_SIZE then return end
    local now = GetTime()
    for k, b in pairs(parts) do if now - b.at > RN.PART_WAIT then parts[k] = nil end end
    local key = from .. "|" .. msg.n .. "|" .. msg.nv
    local b = parts[key]
    if not b or b.of ~= of then
        local mine = 0
        for _, x in pairs(parts) do if x.from == from then mine = mine + 1 end end
        if mine >= 4 then return end                  -- a few records at once per sender, no more
        b = { from = from, of = of, got = 0, s = {}, at = now }
        parts[key] = b
    end
    if not b.s[i] then b.s[i], b.got = msg.s, b.got + 1 end
    if b.got < of then return end
    parts[key] = nil
    local ok, whole = Ser:Deserialize(table.concat(b.s))
    if not ok or type(whole) ~= "table" or whole.t ~= "RN" or whole.n ~= msg.n or whole.v ~= ns.PROTOCOL then
        ns.Log("dropped: a raid record in parts from " .. from .. " that doesn't add up")
        return
    end
    OnRN(whole, from, channel, false)
end)

---------------------------------------------------------------------------------------------------
-- Catching up after log-in.

local function Have()
    local h = {}
    for _, n in ipairs(RN.List(Now() - RN.SYNC_DAYS * DAY, nil, nil, true)) do
        if not n.dev and RN.IsGuild(n) then h[n.k] = n.nv end
    end
    return h
end
local SUM_MOD = 2147483647
function RN.Hash()
    local s = 0
    for k, v in pairs(Have()) do s = (s + v * 7 + #k) % SUM_MOD end
    return s
end

ns.Listen("HI_OUT", function(msg) msg.rnh = RN.Hash() end)

local loginAt, asked = nil, 0
ns.Listen("LOGIN", function() loginAt, asked = GetTime(), 0 end)
ns.Listen("HI_IN", function(msg, from)
    if type(msg.rnh) ~= "number" or msg.rnh == 0 or (ns.Sim and ns.Sim.IsFake(from)) then return end
    if not loginAt or GetTime() - loginAt > 180 or asked >= 2 or msg.rnh == RN.Hash() then return end
    asked = asked + 1
    C_Timer.After(asked * 6, function()
        if msg.rnh ~= RN.Hash() then ns.Comm.Send({ t = "RNQ", h = Have() }, "WHISPER", from) end
    end)
end)

local answered = {}
ns.Comm.On("RNQ", function(msg, from, channel, isSelf)
    if isSelf or channel ~= "WHISPER" or not ns.Guild.IsMember(from) then return end
    if answered[from] and GetTime() - answered[from] < 60 then return end
    answered[from] = GetTime()
    local h = type(msg.h) == "table" and msg.h or {}
    for _, n in ipairs(RN.List(Now() - RN.SYNC_DAYS * DAY, nil, nil, true)) do
        local theirs = tonumber(h[n.k])
        if not n.dev and RN.IsGuild(n) and (not theirs or theirs < n.nv) then RN.Send(n, "WHISPER", from) end
    end
end)

---------------------------------------------------------------------------------------------------
-- All-time totals: a night about to be pruned is folded in first.

local function Add(t, k, by) t[k] = (t[k] or 0) + (by or 1) end
local function Sub(T, name) if type(T[name]) ~= "table" then T[name] = {} end return T[name] end

-- Every number the stats pages need for All time, from one night.
function RN.Fold(n, T)
    T = T or RN.Totals()
    Add(Sub(T, "nights"), n.r)
    Add(Sub(T, "month"), date("%Y-%m", n.at) .. ":" .. n.r)
    Add(Sub(T, "weekday"), tonumber(date("%w", n.at)))
    Add(Sub(T, "raiders"), n.r, #n.m + #n.x)
    Add(Sub(T, "gold"), n.r, n.g or 0)
    for i, cls in ipairs(n.c) do
        Add(Sub(T, "class"), cls)
        Add(Sub(T, "role"), n.ro[i] ~= "" and n.ro[i] or "?")
    end
    for _, cls in ipairs(n.x) do Add(Sub(T, "class"), cls) end
    local first, last
    for _, e in ipairs(n.e) do
        local b = (n.r == RN.OTHER and ("xx/" .. (n.zn or "?")) or n.r) .. ":" .. e.i
        Sub(T, "boss")[b] = e.n
        if e.dd or e.hd or e.dn then                 -- the meter's group totals (kills and wipes)
            Add(Sub(T, "meterN"), b)
            Add(Sub(T, "damage"), b, e.dd or 0)
            Add(Sub(T, "healing"), b, e.hd or 0)
            Add(Sub(T, "taken"), b, e.td or 0)
            Add(Sub(T, "deaths"), b, e.dn or 0)
        end
        if e.o == 1 then
            Add(Sub(T, "kills"), b)
            local secs = e.f - e.s
            if secs > 0 then                      -- a backup kill has no fight length
                Add(Sub(T, "fightSum"), b, secs)
                Add(Sub(T, "fightN"), b)
                local best = Sub(T, "fightBest")
                if not best[b] or secs < best[b] then best[b] = secs end
            end
            local fk = Sub(T, "firstKill")
            if not fk[b] or e.f < fk[b] then fk[b] = e.f end
            -- The boss's best DPS and HPS by one player, with the name (12 Dec: boss bests, All time).
            local fs = math.max(1, e.md or secs)
            for _, r in ipairs(RN.DecodeRows(n, e)) do
                for _, x in ipairs({ { "pbestD", r.dd }, { "pbestH", r.hd } }) do
                    local v = x[2] / fs
                    local t = Sub(T, x[1])
                    if v > 0 and (not t[b] or v > t[b][1]) then t[b] = { v, r.name, r.class, e.f } end
                end
            end
            last = e.f
        else
            Add(Sub(T, "wipes"), b)
        end
        first = first or e.s
    end
    if first and last and last > first then
        Add(Sub(T, "lengthSum"), n.r, last - first)
        Add(Sub(T, "lengthN"), n.r)
    end
    for _, l in ipairs(n.l) do
        Add(Sub(T, "items"), l.i)
        Add(Sub(T, "quality"), l.q)
        Add(Sub(T, "lootClass"), l.c)
        if l.q >= 4 then Add(Sub(T, "epicClass"), l.c) end
    end
    -- Attendance against the raid post, and starting on time (ns.RaidStats has the rules).
    local att = ns.RaidStats and ns.RaidStats.NightAttendance(n)
    if att then T.attSum, T.attN = (T.attSum or 0) + att, (T.attN or 0) + 1 end
    local onTime = ns.RaidStats and ns.RaidStats.OnTime(n)
    if onTime ~= nil then T.onTimeN, T.onTimeYes = (T.onTimeN or 0) + 1, (T.onTimeYes or 0) + (onTime and 1 or 0) end
    for _, e in ipairs(n.e) do
        for _, c in ipairs(e.cm or {}) do         -- class sums for the damage & healing averages
            local key = c[1]
            Add(Sub(T, "cmN"), key, c[2])
            Add(Sub(T, "cmDD"), key, c[3])
            Add(Sub(T, "cmHD"), key, c[4])
            Add(Sub(T, "cmSecs"), key, c[2] * math.max(1, e.md or (e.f - e.s)))
        end
    end
    T.since = math.min(T.since or n.at, n.at)
end

-- Wipes on this boss earlier in the same raid record, before this kill (Zacslip 6 Dec: tries).
local function WipesBefore(me, kill)
    local w = 0
    for _, q in ipairs(me.p) do
        if q == kill then break end
        if q.i == kill.i then w = (q.o == 1) and 0 or (w + 1) end
    end
    return w
end
RN.WipesBefore = WipesBefore

-- My own record into my all-time totals (per boss: kills, wipes, damage, healing, taken, deaths, secs).
function RN.FoldMine(me, T, hist)
    T = T or RN.MineTotals()
    hist = hist or RN.MineHist()
    local rk = RN.MeRaidKey(me)
    Add(T, "nights")
    Add(Sub(T, "nightsR"), rk)
    Add(Sub(T, "itemsR"), rk, #me.l)
    for _, p in ipairs(me.p) do
        local b = rk .. ":" .. p.i
        Sub(T, "boss")[b] = p.n
        if p.o == 1 then Add(Sub(T, "kills"), b) else Add(Sub(T, "wipes"), b) end
        -- Every kill goes into the kept history (the boss graphs).
        if p.o == 1 and p.f and p.s and p.f > p.s then
            local h = Sub(hist, b)
            local row = { at = p.f, secs = p.f - p.s, n = p.n, w = WipesBefore(me, p) }
            for _, f in ipairs(RN.ME_FIELDS) do row[f] = p[f] end
            row.dead = p.dead or 0
            local there = false                    -- (a restored backup can have brought it already)
            for _, x in ipairs(h) do if x.at == row.at then there = true end end
            if not there then h[#h + 1] = row end
        end
        Add(Sub(T, "dead"), b, p.dead or 0)
        if p.dd then
            Add(Sub(T, "meterN"), b)
            Add(Sub(T, "dd"), b, p.dd)
            Add(Sub(T, "hd"), b, p.hd or 0)
            Add(Sub(T, "td"), b, p.td or 0)
            Add(Sub(T, "secs"), b, math.max(1, p.f - p.s))
            local dps = p.dd / math.max(1, p.f - p.s)
            local best = Sub(T, "bestDps")
            if p.o == 1 and (not best[b] or dps > best[b]) then best[b] = dps end
        end
    end
    Add(T, "items", #me.l)
    T.since = math.min(T.since or me.at, me.at)
end

function RN.Prune()
    local list, cut, n = RN.Nights(), Now() - RN.KEEP_DAYS * DAY, 0
    -- Several guildies record the same raid (same p): it counts once, from the fullest copy (as RN.List
    -- shows it), and only when every copy is old enough, so a later one can't be counted again.
    -- A weekly raid posted in the addon has the same p every week: copies of one raid start within a day.
    local raids, latest, sorted = {}, {}, {}        -- raids: record -> its raid
    for _, night in pairs(list) do
        if not night.dev and RN.IsGuild(night) then sorted[#sorted + 1] = night end
    end
    table.sort(sorted, function(a, b) return (a.at or 0) < (b.at or 0) end)
    for _, night in ipairs(sorted) do
        local id, at = night.p .. "/" .. tostring(night.r), night.at or 0
        local r = latest[id]
        if not r or at - r.first > DAY then r = { first = at }; latest[id] = r end
        raids[night], r.at = r, at
        if RN.HasNews(night) and (not r.best or Fuller(night, r.best)) then r.best = night end
    end
    for night, r in pairs(raids) do if r.at < cut and r.best == night then RN.Fold(night) end end
    for k, night in pairs(list) do
        local r = raids[night]
        if (r and r.at or night.at or 0) < cut then
            list[k] = nil
            n = n + 1
        end
    end
    local mine = RN.Mine()
    for k, me in pairs(mine) do
        if (me.at or 0) < cut then
            if not me.dev then
                RN.FoldMine(me)
                local T = RN.MineTotals()           -- remembered, so an old backup can't count it again
                T.done = type(T.done) == "table" and T.done or {}
                T.done[k] = me.at or 0
            end
            mine[k] = nil
        end
    end
    if n > 0 then ns.Log("raid record: " .. n .. " old raid(s) folded into the all-time totals") end
    return n
end

---------------------------------------------------------------------------------------------------
-- Attendance: credit = in the group and online at a boss kill (no bench credit).

-- { [key] = { nights, kills, weeks, last } } since a time. weeks = how many different weeks.
function RN.Attendance(since, nights)
    local out = {}
    for _, n in ipairs(RN.List(since, nil, nights)) do
        local got = {}
        for _, e in ipairs(n.e) do
            if e.o == 1 then
                if e.k then
                    for _, i in ipairs(e.k) do got[i] = (got[i] or 0) + 1 end
                else
                    for i = 1, #n.m do got[i] = (got[i] or 0) + 1 end
                end
            end
        end
        local week = ns.RaidStats.Week(n.at)                      -- the game's weeks, reset to reset
        for i, kills in pairs(got) do
            local key = n.m[i]
            local a = out[key]
            if not a then a = { nights = 0, kills = 0, wk = {}, weeks = 0, last = 0 }; out[key] = a end
            a.nights, a.kills = a.nights + 1, a.kills + kills
            if not a.wk[week] then a.wk[week] = true; a.weeks = a.weeks + 1 end
            if n.at > a.last then a.last = n.at end
        end
    end
    return out
end

---------------------------------------------------------------------------------------------------
-- Events

ns.OnEvent("ENCOUNTER_START", function(id, name) RN.OnPullStart(id, name) end)
ns.OnEvent("ENCOUNTER_END", function(id, name, _, _, success) RN.OnPullEnd(id, name, success) end)
-- Backups for the kill (pcall: an event this game doesn't have can't be registered).
pcall(ns.OnEvent, "BOSS_KILL", function(id, name)
    C_Timer.After(5, function() ns.Safe(RN.BackupKill, id, name, "boss kill") end)
end)
ns.OnEvent("UPDATE_INSTANCE_INFO", function()
    ns.Safe(RN.CheckSaved)
    local n = RN.Current()
    if n then settling[n.k] = nil end
end)
ns.OnEvent("PLAYER_REGEN_ENABLED", function() C_Timer.After(3, AskSaved) end)
ns.OnEvent("CHAT_MSG_LOOT", function(text) RN.OnLootLine(text) end)
ns.OnEvent("CHAT_MSG_MONEY", function(text)
    if type(text) ~= "string" or not Public(text, "string") then return end
    local split = type(LOOT_MONEY_SPLIT) == "string" and LOOT_MONEY_SPLIT:match("^(.-)%%s")
    local mine = type(YOU_LOOT_MONEY) == "string" and YOU_LOOT_MONEY:match("^(.-)%%s")
    if (split and text:find(split, 1, true)) or (mine and text:find(mine, 1, true)) then RN.OnMoney(text) end
end)
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE" }) do
    ns.OnEvent(ev, function() if RN.Check() then ReadSoon() end end)
end
ns.OnEvent("PLAYER_REGEN_ENABLED", function() if RN.Current() then ReadSoon() end end)
-- The fight probe: Overall before each pull (read 2 s after combat ends), and meter resets.
ns.OnEvent("PLAYER_REGEN_ENABLED", function() if RN.Current() then C_Timer.After(2, function() ns.Safe(RN.ProbeOverall) end) end end)
do
    local f = CreateFrame("Frame")
    if pcall(f.RegisterEvent, f, "DAMAGE_METER_RESET") then
        f:SetScript("OnEvent", function() ns.Safe(RN.ProbeReset) end)
    end
end
ns.OnEvent("PLAYER_REGEN_DISABLED", function() RN.fightAt = Now() end)
-- A newer Discord list: my own records of the last RELINK hours that aren't guild raids yet are
-- matched again (by who was in them and when), and sent if they link now. Also at log-in, and for a
-- week (13 Dec: Saturday's Onyxia kill never linked because its Discord raid had no comp; after the
-- fix, the raiders' own records link and go out when they log in on the new version).
RN.RELINK = 7 * 86400
function RN.Relink()
    local n = 0
    for _, night in pairs(RN.Nights()) do
        if night.mine and not night.dev and not RN.IsGuild(night) and Now() - (night.at or 0) <= RN.RELINK then
            local keys = { [ns.me] = true }
            for _, k in ipairs(night.m) do keys[k] = true end
            LinkDiscord(night, keys, night.at)
            if RN.IsGuild(night) then
                n = n + 1
                night.nv = math.max(Now(), night.nv + 1)
                ns.Log("raid record: linked to its Discord raid after all")
                -- Another raider's copy already here: the stats keep one per raid and team, no need to send mine.
                local held = false
                for _, o in pairs(RN.Nights()) do
                    if o ~= night and not o.mine and o.p == night.p and RN.HasNews(o) then held = true end
                end
                if night.k == RN.cur then Share(night) elseif not held then RN.Send(night) end
            end
        end
    end
    if n > 0 then ns.Fire("RAID_NIGHT") end
    return n
end
local relinkTimer
ns.Listen("RAID_TEAMS", function()
    if relinkTimer then return end
    relinkTimer = C_Timer.NewTimer(5, function() relinkTimer = nil; ns.Safe(RN.Relink) end)
end)
ns.Listen("LOGIN", function()
    C_Timer.After(20, function() ns.Safe(RN.Fresh); ns.Safe(RN.Prune); ns.Safe(RN.Relink) end)
end)

-- Dev only: the CurseForge build leaves this out (BigWigs packager's do-not-package markers).
--@do-not-package@
-- Everything made here is a dev night (n.dev): shown on this screen, never sent.
local function Fakes(n)
    local out = {}
    for _, m in ipairs(ns.Guild.list or {}) do
        if m.sim and #out < n then out[#out + 1] = m end
    end
    return out
end

-- /ynm dev raidpretend bd|hy|on|off   pretend I'm inside that raid (a night starts; fakes in my group count).
ns.devCommands.raidpretend = function(arg)
    local code = ns.RaidData.BY_CODE[arg or ""] and arg or nil
    RN.pretend = code
    if not code then RN.cur = nil; pull = nil end
    local n = code and RN.Check()
    ns.Fire("RAID_NIGHT")
    ns.Print("(dev) " .. (code and ("Pretending you're inside " .. ns.RaidData.BY_CODE[code].name .. (n and ": the raid record started." or ".")) or "Pretend raid off."))
end

-- /ynm dev raidpull [wipe]   a fake boss pull ends in my pretend night: a kill (or a wipe), 1-4 minutes long.
local fakeBoss = 0
ns.devCommands.raidpull = function(arg)
    local n = RN.pretend and RN.Check()
    if not n then ns.Print("(dev) Pretend you're in a raid first (Pretend raid).") return end
    local kills = 0
    for _, e in ipairs(n.e) do if e.o == 1 then kills = kills + 1 end end
    if arg ~= "wipe" then fakeBoss = kills end
    -- The meter's newest real fight (kill a mob first) gives the length and the numbers.
    local m = RN.ReadMeter()
    local secs = (m and m.md and m.md > 0) and m.md or math.random(60, 240)
    local now = Now()
    local present, all = TakeGroup(n)
    local ok = arg ~= "wipe"
    local e = { i = 90001 + fakeBoss, n = "Fake boss " .. (fakeBoss + 1), s = now - secs, f = now, o = ok and 1 or 0,
        k = (ok and not all) and present or nil }
    n.e[#n.e + 1] = e
    local mine = MePull(n, e)
    if RN.MeterOnPull(e, m, n) then MeMeter(mine, m) end
    n.lt, n.nv = now, math.max(now, n.nv + 1)
    ns.Fire("RAID_NIGHT")
    ns.Print(string.format("(dev) Fake boss %d %s after %d:%02d. %d in the raid. %s Nothing was sent.", fakeBoss + 1,
        ok and "killed" or "wiped", math.floor(secs / 60), secs % 60, #n.m,
        e.dd and string.format("Meter (your last real fight): damage %d, healing %d, taken %d, deaths %d.%s",
            e.dd or 0, e.hd or 0, e.td or 0, e.dn or 0,
            (mine and mine.dd) and string.format(" You: damage %d, healing %d, deaths %d.", mine.dd, mine.hd or 0, mine.dead or 0) or "")
            or "No meter fight to read (kill a mob first)."))
end

-- /ynm dev raidlootfake   three fake drops in my pretend night (looters' classes from the group).
ns.devCommands.raidlootfake = function()
    local n = RN.pretend and RN.Check()
    if not n then ns.Print("(dev) Pretend you're in a raid first (Pretend raid).") return end
    local g = RN.Group()
    for i, id in ipairs({ 17078, 18205, 17068 }) do
        local p = g[(i - 1) % math.max(1, #g) + 1]
        n.l[#n.l + 1] = { i = id, e = (#n.e > 0 and i < 3) and #n.e or 0, c = p and p.class or "?", q = 4 }
    end
    n.nv = math.max(Now(), n.nv + 1)
    ns.Fire("RAID_NIGHT")
    ns.Print("(dev) Three fake drops added to your pretend raid.")
end

-- /ynm dev raidhistory   8 weeks of fake nights (fakes and me), for Attendance and the stats. The
-- generator is in RaidFakes.lua.
ns.devCommands.raidhistory = function()
    local fakes = Fakes(30)
    if #fakes < 5 then ns.Print("(dev) This needs fake guildies: /ynm dev sim on") return end
    local made = ns.RaidFakes.MakeHistory(RN.Nights(), RN.Mine(), fakes)
    ns.Fire("RAID_NIGHT")
    ns.Print("(dev) " .. made .. " fake raids over 8 weeks (this screen only).")
end

-- Back up / Restore (the You page, Zacslip 5 Dec): my numbers live only in the game's WTF folder,
-- so a fresh WoW install or a new PC loses them. Back up makes a code (shown on screen, never
-- sent) holding this character's records, totals and kept kill history; Restore merges a code back
-- in and never overwrites what's already here. Fake (dev) data is left out.
local BACKUP_TAG = "YNMYOU1:"
function RN.MeBackup()
    local recs, hist = {}, {}
    for k, me in pairs(RN.Mine()) do if not me.dev then recs[k] = me end end
    for b, list in pairs(RN.MineHist()) do
        local keep = {}
        for _, h in ipairs(list) do if not h.dev then keep[#keep + 1] = h end end
        if #keep > 0 then hist[b] = keep end
    end
    return BACKUP_TAG .. LibStub("AceSerializer-3.0"):Serialize({ v = 1, who = ns.me, me = recs, t = RN.MineTotals(), h = hist })
end

-- Merge two totals tables: numbers keep the larger, name lists are joined.
local function MergeTotals(into, from)
    for k, v in pairs(from) do
        if type(v) == "number" then
            if k == "since" then into[k] = math.min(into[k] or v, v) else into[k] = math.max(into[k] or 0, v) end
        elseif type(v) == "table" then
            into[k] = type(into[k]) == "table" and into[k] or {}
            for k2, v2 in pairs(v) do
                if type(v2) == "number" then into[k][k2] = math.max(into[k][k2] or 0, v2)
                elseif type(v2) == "string" and into[k][k2] == nil then into[k][k2] = v2 end
            end
        end
    end
end

-- Returns ok, why ("bad", "other" = another character's code) or the counts added (records, kills).
function RN.MeRestore(code)
    if type(code) ~= "string" then return false, "bad" end
    code = code:gsub("^%s+", ""):gsub("%s+$", "")
    if code:sub(1, #BACKUP_TAG) ~= BACKUP_TAG then return false, "bad" end
    local ok, d = LibStub("AceSerializer-3.0"):Deserialize(code:sub(#BACKUP_TAG + 1))
    if not ok or type(d) ~= "table" or d.v ~= 1 or type(d.me) ~= "table" or type(d.h) ~= "table" or type(d.t) ~= "table" then
        return false, "bad"
    end
    if d.who ~= ns.me then return false, "other", d.who end
    local mine, hist = RN.Mine(), RN.MineHist()
    local recs, kills = 0, 0
    -- Already counted here: folded into the totals since the backup was made.
    local done, cut = RN.MineTotals().done, Now() - RN.KEEP_DAYS * DAY
    local function Counted(k, me)
        if type(done) == "table" and done[k] then return true end
        if me.at >= cut then return false end
        for _, p in ipairs(me.p) do             -- (folded before 0.41.0: its kills are in the history)
            for _, h in ipairs(type(p) == "table" and p.o == 1 and hist[RN.MeRaidKey(me) .. ":" .. tostring(p.i)] or {}) do
                if h.at == p.f then return true end
            end
        end
        return false
    end
    for k, me in pairs(d.me) do
        if type(k) == "string" and type(me) == "table" and type(me.at) == "number" and type(me.p) == "table"
            and type(me.l) == "table" and not mine[k] and not Counted(k, me) then
            mine[k] = me
            recs = recs + 1
        end
    end
    for b, list in pairs(d.h) do
        if type(b) == "string" and type(list) == "table" then
            local have, into = {}, hist[b] or {}
            for _, h in ipairs(into) do have[h.at] = true end
            for _, h in ipairs(list) do
                if type(h) == "table" and type(h.at) == "number" and not have[h.at] then
                    into[#into + 1] = h; have[h.at] = true; kills = kills + 1
                end
            end
            table.sort(into, function(x, y) return x.at < y.at end)
            if #into > 0 then hist[b] = into end
        end
    end
    MergeTotals(RN.MineTotals(), d.t)
    ns.Fire("RAID_NIGHT")
    return true, recs, kills
end

-- Clear fakes (Raids.lua's raidclear calls this): every dev night goes, pretend off.
function RN.ClearDev()
    local n = 0
    for k, night in pairs(RN.Nights()) do
        if night.dev then RN.Nights()[k] = nil; n = n + 1 end
    end
    local mine = RN.Mine()
    for k, me in pairs(mine) do if me.dev then mine[k] = nil end end
    -- Fake old kills in the kept history (Fake old kills).
    for b, list in pairs(RN.MineHist()) do
        for i = #list, 1, -1 do if list[i].dev then table.remove(list, i) end end
        if #list == 0 then RN.MineHist()[b] = nil end
    end
    RN.pretend, pull = nil, nil
    if RN.cur and not RN.Nights()[RN.cur] then RN.cur = nil end
    ns.Fire("RAID_NIGHT")
    return n
end

-- /ynm dev meterprobe   can an addon read Blizzard's damage meter (C_DamageMeter), and who's dead?
-- Reads only: Get/Is/Has/Can functions, never Reset/Set. Samples now, then 5 and 10 s later (click,
-- then hit a target dummy or a mob: the later samples are in combat). Saved in ideaprobe.meter.
local function Shape(v, depth, max)
    if v == nil then return "nil" end
    if issecretvalue and issecretvalue(v) then return "SECRET" end
    if type(v) ~= "table" then return type(v) .. ":" .. tostring(v):sub(1, 40) end
    if (depth or 0) >= (max or 2) then return "table" end
    local bits, n = {}, 0
    for k, x in pairs(v) do
        n = n + 1
        if n <= 12 then bits[#bits + 1] = tostring(k) .. "=" .. Shape(x, (depth or 0) + 1, max) end
    end
    return "{" .. table.concat(bits, ", ") .. (n > 6 and (", ... " .. n .. " keys") or "") .. "}"
end
-- Round 2 (4 Dec: the plain calls need arguments): every meter type and session type the game lists,
-- and the real reads with them, for the newest fight. Shapes show whether the numbers are secret.
local function Enums(name)
    local out = {}
    local e = Enum and Enum[name]
    if type(e) == "table" then for k, v in pairs(e) do out[#out + 1] = { k, v } end end
    table.sort(out, function(a, b) return tostring(a[2]) < tostring(b[2]) end)
    return out
end
local function MeterReads(s, dm)
    s.types, s.sessionTypes, s.reads = {}, {}, {}
    local types, stypes = Enums("DamageMeterType"), Enums("DamageMeterSessionType")
    for _, t in ipairs(types) do s.types[#s.types + 1] = t[1] .. "=" .. tostring(t[2]) end
    for _, t in ipairs(stypes) do s.sessionTypes[#s.sessionTypes + 1] = t[1] .. "=" .. tostring(t[2]) end
    local okL, list = pcall(dm.GetAvailableCombatSessions)
    local last = okL and type(list) == "table" and list[#list]
    local id = last and last.sessionID
    s.newest = last and (tostring(last.name) .. ", " .. tostring(last.durationSeconds) .. " s, id " .. tostring(id)) or "none"
    for _, t in ipairs(types) do
        if id and dm.GetCombatSessionFromID then
            local ok, r = pcall(dm.GetCombatSessionFromID, id, t[2])
            s.reads["ID " .. t[1]] = ok and Shape(r, 0, 4) or ("error: " .. tostring(r):sub(1, 100))
        end
        for _, st in ipairs(stypes) do
            if dm.GetCombatSessionFromType then
                local ok, r = pcall(dm.GetCombatSessionFromType, st[2], t[2])
                s.reads[st[1] .. " " .. t[1]] = ok and Shape(r, 0, 4) or ("error: " .. tostring(r):sub(1, 100))
            end
        end
    end
    for _, st in ipairs(stypes) do
        if dm.GetSessionDurationSeconds then
            local ok, r = pcall(dm.GetSessionDurationSeconds, st[2])
            s.reads["duration " .. st[1]] = ok and Shape(r) or ("error: " .. tostring(r):sub(1, 100))
        end
    end
end
local function MeterSample(tag)
    local s = { tag = tag, combat = InCombatLockdown and InCombatLockdown() or false, calls = {} }
    local dm = C_DamageMeter
    s.has = type(dm) == "table"
    if s.has then ns.Safe(MeterReads, s, dm) end
    if s.has then
        local names = {}
        for name, fn in pairs(dm) do if type(fn) == "function" then names[#names + 1] = name end end
        table.sort(names)
        s.fns = table.concat(names, ", ")
        for _, name in ipairs(names) do
            if name:match("^Get") or name:match("^Is") or name:match("^Has") or name:match("^Can") then
                local ok, a, b = pcall(dm[name])
                s.calls[name] = ok and (Shape(a) .. (b ~= nil and (" / " .. Shape(b)) or "")) or ("error: " .. tostring(a):sub(1, 80))
            end
        end
    end
    local ok, dead = pcall(UnitIsDeadOrGhost, "player")
    s.dead = ok and Shape(dead) or "error"
    local ok2, hp = pcall(UnitHealth, "player")
    s.health = ok2 and Shape(hp) or "error"
    return s
end
ns.devCommands.meterprobe = function()
    local db = YeahNahMateDB
    db.ideaprobe = db.ideaprobe or {}
    local out = { at = Now(), samples = { MeterSample("now") } }
    db.ideaprobe.meter = out
    local first = out.samples[1]
    ns.Print("(dev) Meter probe: C_DamageMeter " .. (first.has and "IS there" or "is NOT there") .. "; dead check " .. first.dead
        .. ". Hit a target now (kill it): samples at 5, 10 and 25 s. /reload after 25 s saves.")
    -- 4 Dec: also a sample each time a fight ends (out of combat again), up to 4 in the next 10 minutes,
    -- so a group test can fight, wait, and /reload any time after the "saved" line.
    local ends, f = 0, CreateFrame("Frame")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:SetScript("OnEvent", function(self)
        if Now() - out.at > 600 or ends >= 4 then self:UnregisterAllEvents() return end
        ends = ends + 1
        C_Timer.After(1, function()
            local s = MeterSample("fight end " .. ends)
            out.samples[#out.samples + 1] = s
            local n = 0
            for k, v in pairs(s.reads or {}) do if k:match("^Current ") then n = n + select(2, v:gsub("name=", "")) end end
            ns.Print("(dev) Meter probe: fight " .. ends .. " ended, saved (" .. n .. " meter rows). You can /reload now.")
        end)
    end)
    for _, t in ipairs({ 5, 10, 25 }) do
        C_Timer.After(t, function()
            local s = MeterSample(t .. " s")
            out.samples[#out.samples + 1] = s
            ns.Print("(dev) Meter probe " .. t .. " s" .. (s.combat and " (in combat)" or " (not in combat)") .. ": dead check " .. s.dead
                .. (s.has and (", " .. (function() local n = 0 for _ in pairs(s.calls) do n = n + 1 end return n end)() .. " meter reads saved") or ""))
        end)
    end
end

-- /ynm dev fightprobe   can we read the meter DURING a fight (for a fight breakdown, 5 Dec plan)?
-- Armed for 15 minutes: in each fight (up to 4) it reads MY row of the current fight every 2 s
-- (damage, healing, taken) and notes whether a boss encounter is on and the chat lock, each read as a
-- number or SECRET; after the fight, the Deaths list's times. Reads only. Saved in ideaprobe.fight.
local function MyRow(dm, mtype)
    local ok, r = pcall(dm.GetCombatSessionFromType, 1, mtype)          -- 1 = the current fight
    if not ok then return "error" end
    if type(r) ~= "table" or type(r.combatSources) ~= "table" then return "none" end
    for _, row in ipairs(r.combatSources) do
        if type(row) == "table" then
            local mine = row.isLocalPlayer
            if issecretvalue and issecretvalue(mine) then return "SECRET(row)" end
            if mine == true then
                local v = row.totalAmount
                if issecretvalue and issecretvalue(v) then return "SECRET" end
                return type(v) == "number" and math.floor(v) or ("?" .. type(v))
            end
        end
    end
    return "no row"
end
local probeBoss = false
ns.OnEvent("ENCOUNTER_START", function() probeBoss = true end)
ns.OnEvent("ENCOUNTER_END", function() probeBoss = false end)
ns.devCommands.fightprobe = function()
    local dm = C_DamageMeter
    local db = YeahNahMateDB
    db.ideaprobe = db.ideaprobe or {}
    local out = { at = Now(), fights = {} }
    db.ideaprobe.fight = out
    if type(dm) ~= "table" or not dm.GetCombatSessionFromType then
        out.none = true
        ns.Print("(dev) Fight probe: no C_DamageMeter.GetCombatSessionFromType on this client.")
        return
    end
    local f, ticker, cur = CreateFrame("Frame"), nil, nil
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    local function Read()
        if not cur then return end
        local lock = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
        local okL, locked = false, nil
        if lock then okL, locked = pcall(lock) end
        local s = { t = math.floor(GetTime() - cur.t0 + 0.5), boss = probeBoss, lock = okL and locked == true or false,
            d = MyRow(dm, MeterType("DamageDone", 0)), h = MyRow(dm, MeterType("HealingDone", 2)), tk = MyRow(dm, MeterType("DamageTaken", 7)) }
        cur.reads[#cur.reads + 1] = s
        for _, v in ipairs({ s.d, s.h, s.tk }) do
            if type(v) == "number" then cur.num = cur.num + 1 elseif tostring(v):find("SECRET", 1, true) then cur.secret = cur.secret + 1 end
        end
        if s.boss then cur.boss = true end
    end
    f:SetScript("OnEvent", function(self, ev)
        if Now() - out.at > 900 or #out.fights >= 4 then self:UnregisterAllEvents(); if ticker then ticker:Cancel() end return end
        if ev == "PLAYER_REGEN_DISABLED" then
            cur = { t0 = GetTime(), reads = {}, num = 0, secret = 0, boss = probeBoss }
            out.fights[#out.fights + 1] = cur
            ticker = C_Timer.NewTicker(2, function() ns.Safe(Read) end)
            ns.Safe(Read)
        elseif cur then
            if ticker then ticker:Cancel(); ticker = nil end
            local done = cur
            cur = nil
            done.secs = math.floor(GetTime() - done.t0 + 0.5)
            C_Timer.After(1, function()
                -- After the fight: the Deaths list's times (seconds into the fight).
                local ok, r = pcall(dm.GetCombatSessionFromType, 1, MeterType("Deaths", 9))
                if not ok or type(r) ~= "table" then ok, r = pcall(dm.GetCombatSessionFromType, 2, MeterType("Deaths", 9)) end
                local times = {}
                if ok and type(r) == "table" and type(r.combatSources) == "table" then
                    for _, row in ipairs(r.combatSources) do
                        local t = type(row) == "table" and row.deathTimeSeconds
                        times[#times + 1] = (issecretvalue and issecretvalue(t)) and "SECRET" or tostring(t)
                    end
                end
                done.deaths = table.concat(times, ", ")
                local line = string.format("fight %d%s, %d s: %d reads readable, %d SECRET%s", #out.fights, done.boss and " (BOSS)" or "",
                    done.secs, done.num, done.secret, done.deaths ~= "" and (", deaths at " .. done.deaths) or "")
                done.line = line
                ns.Print("(dev) Fight probe: " .. line .. ". /reload saves it.")
            end)
        end
    end)
    ns.Print("(dev) Fight probe armed for 15 min: fight a mob, then a dungeon boss. It reads your meter row every 2 s in each fight.")
end
--@end-do-not-package@
