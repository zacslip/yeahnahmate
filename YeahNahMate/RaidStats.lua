-- Raid stats: every number on the Raids tab's Stats pages and the You page, one small function each.
-- Read only: everything comes from the raid records (RaidNight.lua) and the all-time totals folded
-- from records too old to keep. The guild pages count by class or role, except loot (each drop shows
-- who got it by name, in their class colour, Zacslip 9 Dec) and damage and healing: every player by
-- name, per raid, per pull and per boss (Zacslip 12 Dec). The You page is the player's own numbers, kept on their PC only (RN.Mine).
local ADDON, ns = ...

local RS = {}
ns.RaidStats = RS

local DAY, WEEK = 86400, 7 * 86400
RS.ON_TIME = 15 * 60             -- a raid is on time if its record starts this soon after the posted time
RS.PERIODS = { "reset", "4", "12", "all" }

local function Now() return GetServerTime() end
-- Where the raid records come from: the saved ones, or the Raids tab's early look's examples
-- (RaidPreview.lua) while that's on.
local function RN()
    local P = ns.RaidPreview
    if P and P.On() then return P.RN end
    return ns.RaidNight
end
RS.RN = RN

---------------------------------------------------------------------------------------------------
-- Periods

-- When this raid week began: the game's weekly reset, else 7 days ago.
function RS.ResetStart()
    local now = Now()
    local f = C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset
    if f then
        local ok, s = pcall(f)
        s = ok and ns.Public(s, "number")
        if s and s > 0 and s <= WEEK then return now + s - WEEK end
    end
    return now - WEEK
end

-- since, and the period before it (prevFrom, prevTo), for a period name. All time: nil, nil, nil.
function RS.Range(period)
    local now = Now()
    if period == "reset" then
        local s = RS.ResetStart()
        return s, s - WEEK, s
    end
    local weeks = tonumber(period)
    if weeks then
        local s = now - weeks * WEEK
        return s, s - weeks * WEEK, s
    end
    return nil, nil, nil
end

-- Weeks are the game's reset weeks (11 Dec: they started on Monday 00:00 UTC, so a Monday night raid
-- fell in another week than that weekend's, and the current week held the last lockout's raids).
-- The reset's place in the week comes from the game, else Monday 00:00 UTC (5 Jan 1970 was one).
local phase, phaseAt
local function Phase()
    local now = Now()
    if phase and phaseAt and math.abs(now - phaseAt) < 60 then return phase end
    phase, phaseAt = 4 * DAY, now
    local f = C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset
    if f then
        local ok, s = pcall(f)
        s = ok and ns.Public(s, "number")
        -- Whole minutes, so the second the game reports doesn't move the weeks.
        if s and s > 0 and s <= WEEK then phase = math.floor(((now + s) % WEEK) / 60 + 0.5) * 60 % WEEK end
    end
    return phase
end
-- The week a time is in, and when a week starts.
function RS.Week(at) return math.floor((at - Phase()) / WEEK) end
function RS.WeekStart(w) return w * WEEK + Phase() end

-- Nights from since up to (not including) untilT, optionally one raid; newest first.
function RS.Nights(since, untilT, code)
    local out = {}
    for _, n in ipairs(RN().List(since, code)) do
        if not untilT or n.at < untilT then out[#out + 1] = n end
    end
    return out
end

---------------------------------------------------------------------------------------------------
-- One night

-- The key a boss is counted under (the same as the all-time totals').
function RS.BossKey(n, e) return (n.r == RN().OTHER and ("xx/" .. (n.zn or "?")) or n.r) .. ":" .. e.i end

-- Guildies with credit (in the group and online at a kill) against the raid post's In list: 0..1, or nil.
function RS.NightAttendance(n)
    if not n.pi or n.pi <= 0 then return nil end
    local got, any = {}, false
    for _, e in ipairs(n.e) do
        if e.o == 1 then
            any = true
            if e.k then for _, i in ipairs(e.k) do got[i] = true end
            else for i = 1, #n.m do got[i] = true end end
        end
    end
    if not any then return nil end
    local c = 0
    for _ in pairs(got) do c = c + 1 end
    return math.min(1, c / n.pi)
end

-- Did the raid start on time (the record began by the posted time + 15 min)? nil without a post.
function RS.OnTime(n)
    if not n.pa then return nil end
    return n.at <= n.pa + RS.ON_TIME
end

-- Everything one night's row needs.
function RS.Night(n)
    local s = { kills = 0, wipes = 0, epics = 0, deaths = 0, bossSecs = 0, dd = 0, ddSecs = 0, items = #n.l,
        players = #n.m + #n.x, gold = n.g or 0 }
    local first, last, killed = nil, nil, {}
    for _, e in ipairs(n.e) do
        first = first and math.min(first, e.s) or e.s
        last = last and math.max(last, e.f) or e.f
        s.bossSecs = s.bossSecs + (e.f - e.s)
        s.deaths = s.deaths + (e.dn or 0)
        if e.o == 1 then
            if not killed[e.i] then killed[e.i] = true; s.kills = s.kills + 1 end
            if e.dd and e.f > e.s then s.dd, s.ddSecs = s.dd + e.dd, s.ddSecs + (e.md or (e.f - e.s)) end
        else
            s.wipes = s.wipes + 1
        end
    end
    for _, l in ipairs(n.l) do if l.q >= 4 then s.epics = s.epics + 1 end end
    s.from, s.to = first, last
    s.length = (first and last and last > first) and (last - first) or nil
    s.bossPct = s.length and s.length > 0 and math.min(1, s.bossSecs / s.length) or nil
    s.dps = s.ddSecs > 0 and (s.dd / s.ddSecs) or nil
    s.hasMeter = s.ddSecs > 0
    return s
end

-- The night of the same raid before this one (for "vs last time"), or nil.
function RS.Before(n)
    local best
    for _, o in ipairs(RN().List(nil, n.r)) do
        if o.at < n.at and (n.r ~= RN().OTHER or o.zn == n.zn) and (not best or o.at > best.at) then best = o end
    end
    return best
end

---------------------------------------------------------------------------------------------------
-- The overview tiles

local function Sum(nights)
    local t = { nights = #nights, kills = 0, wipes = 0, epics = 0, gold = 0, attSum = 0, attN = 0 }
    for _, n in ipairs(nights) do
        local s = RS.Night(n)
        t.kills, t.wipes, t.epics, t.gold = t.kills + s.kills, t.wipes + s.wipes, t.epics + s.epics, t.gold + s.gold
        local a = RS.NightAttendance(n)
        if a then t.attSum, t.attN = t.attSum + a, t.attN + 1 end
    end
    return t
end

-- The all-time totals (nights too old to keep) added on.
local function AddTotals(t)
    local T = RN().Totals()
    for _, v in pairs(T.nights or {}) do t.nights = t.nights + v end
    for _, v in pairs(T.kills or {}) do t.kills = t.kills + v end
    for _, v in pairs(T.wipes or {}) do t.wipes = t.wipes + v end
    for q, v in pairs(T.quality or {}) do if q >= 4 then t.epics = t.epics + v end end
    for _, v in pairs(T.gold or {}) do t.gold = t.gold + v end
    t.attSum, t.attN = t.attSum + (T.attSum or 0), t.attN + (T.attN or 0)
    return t
end

-- { cur = {nights, kills, att, wipes, epics, gold}, prev = same or nil }
function RS.Overview(period)
    local since, pf, pt = RS.Range(period)
    local cur = Sum(RS.Nights(since))
    if not since then AddTotals(cur) end
    cur.att = cur.attN > 0 and cur.attSum / cur.attN or nil
    local prev
    if since then
        prev = Sum(RS.Nights(pf, pt))
        prev.att = prev.attN > 0 and prev.attSum / prev.attN or nil
    end
    return { cur = cur, prev = prev }
end

-- How many raids are logged in the period (all time: with the folded ones).
function RS.Logged(period)
    local since = RS.Range(period)
    local n = #RS.Nights(since)
    if not since then for _, v in pairs(RN().Totals().nights or {}) do n = n + v end end
    return n
end

---------------------------------------------------------------------------------------------------
-- Raid cards: progression per raid

-- Bosses of a raid the guild has killed (ever): { [boss key] = name }, and how many bosses the raid has
-- (the lockout's total once anyone's been saved, else the kills).
function RS.Learned(code)
    local out, n = {}, 0
    for _, night in ipairs(RN().List(nil, code)) do
        for _, e in ipairs(night.e) do
            local k = RS.BossKey(night, e)
            if e.o == 1 and not out[k] then out[k] = e.n; n = n + 1 end
        end
    end
    local T = RN().Totals()
    for k in pairs(T.kills or {}) do
        if k:match("^" .. code .. ":") and not out[k] then out[k] = (T.boss or {})[k] or "?"; n = n + 1 end
    end
    -- The raid's real boss count (from a lockout) once known, so one kill isn't "1 / 1".
    return out, math.max(n, RN().BossTotal(code))
end

-- Runs: one lockout of a raid, cleared over one or several raids (Zacslip 10 Dec: Hyjal takes several
-- raids, so "clear time" per raid meant nothing). Records with the same lockout ID (li) are one run.
-- A record without one (no boss down yet, or an older version) joins a run of the same raid in the same
-- reset week (the one with the same Discord team if several), else it's a run of its own.
-- Oldest first: { key, code, nights = { records, oldest first }, at, last, secs = raid time added up
-- (the days between don't count), wipes, down = bosses killed, of, full, fullAt = when the last boss
-- died, new = { names of bosses killed for the first time in this run } }.
local function Team(n) return type(n.p) == "string" and n.p:match("/(%d+)$") or "" end
-- "Bluey Heeler's group": a run's name, from its first raid's recorder.
function RS.GroupName(lead) return string.format(ns.L.RSTATS_GROUP_OF, lead or "?") end
function RS.RaidsText(n) return n == 1 and ns.L.RSTATS_RAIDS_1 or string.format(ns.L.RSTATS_RAIDS_N, n) end
function RS.Runs(code)
    local _, of = RS.Learned(code)
    local list = RN().List(nil, code)
    local recs = {}
    for i = #list, 1, -1 do recs[#recs + 1] = list[i] end           -- oldest first
    local runs, byKey = {}, {}
    local function Add(key, n)
        local r = byKey[key]
        if not r then
            r = { key = key, code = code, nights = {}, at = n.at, wk = RS.Week(n.at), team = Team(n) }
            byKey[key] = r; runs[#runs + 1] = r
        end
        r.nights[#r.nights + 1] = n
    end
    for _, n in ipairs(recs) do if n.li then Add("li:" .. n.li, n) end end
    -- A record without a lockout ID (no boss down yet) joins the same week's run that shares at least
    -- half its people: a lockout holds one group. The most shared wins, then a run with a lockout, then
    -- the same Discord team. Else it's a run of its own (11 Dec: a second group's wipe-only raid was
    -- added to the first group's run).
    for _, n in ipairs(recs) do
        if not n.li then
            local wk, team = RS.Week(n.at), Team(n)
            local mine = {}
            for _, k in ipairs(n.m or {}) do mine[k] = true end
            local need = math.max(1, math.ceil(#(n.m or {}) / 2))
            local pick, best
            for _, r in ipairs(runs) do
                if r.wk == wk then
                    local shared, seen = 0, {}
                    for _, x in ipairs(r.nights) do
                        for _, k in ipairs(x.m or {}) do
                            if mine[k] and not seen[k] then seen[k] = true; shared = shared + 1 end
                        end
                    end
                    local score = shared * 4 + (r.key:sub(1, 3) == "li:" and 2 or 0) + (r.team == team and 1 or 0)
                    if shared >= need and (not best or score > best) then pick, best = r, score end
                end
            end
            Add(pick and pick.key or ("wk:" .. wk .. "/" .. n.k), n)
        end
    end
    local seen = {}                                                   -- bosses killed in earlier runs
    table.sort(runs, function(a, b) return a.at < b.at end)
    for _, r in ipairs(runs) do
        table.sort(r.nights, function(a, b) return a.at < b.at end)
        -- Whose group: its leader in game (the first raid that knows it), else the first raid's recorder.
        for _, x in ipairs(r.nights) do if x.gl then r.lead = x.gl break end end
        r.lead = r.lead or (type(r.nights[1].k) == "string" and r.nights[1].k:match("^(.-)@%d+$")) or nil
        r.at, r.secs, r.wipes, r.down, r.of, r.new = r.nights[1].at, 0, 0, 0, of, {}
        local killed, lastKill = {}, nil
        for _, n in ipairs(r.nights) do
            local s = RS.Night(n)
            r.secs, r.wipes = r.secs + (s.length or 0), r.wipes + s.wipes
            r.last = math.max(r.last or 0, s.to or n.at)
            for _, e in ipairs(n.e) do
                if e.o == 1 then
                    local k = RS.BossKey(n, e)
                    if not killed[k] then
                        killed[k] = true; r.down = r.down + 1
                        lastKill = math.max(lastKill or 0, e.f)
                        if not seen[k] then r.new[#r.new + 1] = e.n end
                    end
                end
            end
        end
        for k in pairs(killed) do seen[k] = true end
        r.full = of > 0 and r.down >= of
        r.fullAt = r.full and lastKill or nil
    end
    return runs
end

-- The run a record belongs to, and how far it got by the end of that record: { run, down, nights, secs }.
function RS.RunOf(n)
    for _, r in ipairs(RS.Runs(n.r)) do
        for i, x in ipairs(r.nights) do
            if x.k == n.k then
                local killed, down, secs = {}, 0, 0
                for j = 1, i do
                    local y = r.nights[j]
                    secs = secs + (RS.Night(y).length or 0)
                    for _, e in ipairs(y.e) do
                        local k = RS.BossKey(y, e)
                        if e.o == 1 and not killed[k] then killed[k] = true; down = down + 1 end
                    end
                end
                return { run = r, down = down, nights = i, secs = secs }
            end
        end
    end
end

-- { code, name, size, down = bosses killed this reset, of = bosses known, status, best = raid time of the
--   best full clear (fewest raids, then least time; bestNights = its raids), furthest = most bosses in a run,
--   runs = nights in the period, latest = newest night or nil }
function RS.Card(code, period)
    local r = ns.RaidData.BY_CODE[code]
    local learned, of = RS.Learned(code)
    local resetFrom = RS.ResetStart()
    local newThisReset = false
    local best, latest
    for _, n in ipairs(RN().List(nil, code)) do latest = latest or n end
    -- This reset, each group's run on its own (11 Dec: two groups' kills were added into one count):
    -- groups = { { run, lead, down } }, furthest first; the card shows the furthest.
    local bestRun, furthest, furthestRun, groups, leads = nil, 0, nil, {}, {}
    for _, run in ipairs(RS.Runs(code)) do
        if run.down > furthest then furthest, furthestRun = run.down, run end
        leads[run.lead or "?"] = true
        if run.full and (not bestRun or #run.nights < #bestRun.nights
            or (#run.nights == #bestRun.nights and run.secs < bestRun.secs)) then bestRun = run end
        local killed, n = {}, 0
        for _, x in ipairs(run.nights) do
            if x.at >= resetFrom then
                for _, e in ipairs(x.e) do
                    local k = RS.BossKey(x, e)
                    if e.o == 1 and not killed[k] then killed[k] = true; n = n + 1 end
                end
            end
        end
        if run.last and run.last >= resetFrom then groups[#groups + 1] = { run = run, lead = run.lead, down = n } end
    end
    table.sort(groups, function(a, b) return a.down > b.down or (a.down == b.down and a.run.at < b.run.at) end)
    best = bestRun and bestRun.secs or nil
    -- A boss first killed this reset: still progressing.
    local T = RN().Totals()
    for k in pairs(learned) do
        local first = (T.firstKill or {})[k]
        if not first then
            for _, n in ipairs(RN().List(nil, code)) do
                for _, e in ipairs(n.e) do
                    if e.o == 1 and RS.BossKey(n, e) == k and (not first or e.f < first) then first = e.f end
                end
            end
        end
        if first and first >= resetFrom then newThisReset = true end
    end
    local d = groups[1] and groups[1].down or 0
    local nLeads = 0
    for _ in pairs(leads) do nLeads = nLeads + 1 end
    local status = "none"
    if latest then status = (of > 0 and d >= of and not newThisReset) and "farm" or "prog" end
    return { code = code, name = r and r.name or code, size = r and r.size or 0, down = d, of = of, status = status, groups = groups, manyGroups = nLeads > 1,
        best = best, bestNights = bestRun and #bestRun.nights or nil, bestLead = bestRun and bestRun.lead or nil,
        furthestLead = furthestRun and furthestRun.lead or nil, furthest = furthest, runs = #RS.Nights((RS.Range(period)), nil, code), latest = latest }
end

---------------------------------------------------------------------------------------------------
-- The overview's lower panel

-- Progress: the last `weeks` reset weeks of one raid, oldest first: { week, at, run, runs }. run = the
-- week's furthest run (most bosses, then fewest raids, then least raid time), or nil (no raid that
-- week); runs = every group's run that week, furthest first (11 Dec: one bar hid the other groups).
function RS.Trend(code, weeks)
    local now = RS.Week(Now())
    local out = {}
    for w = now - weeks + 1, now do out[#out + 1] = { week = w, at = RS.WeekStart(w) } end
    local function Better(a, b)
        return a.down > b.down or (a.down == b.down and (#a.nights < #b.nights
            or (#a.nights == #b.nights and a.secs < b.secs)))
    end
    for _, run in ipairs(RS.Runs(code)) do
        local slot = out[RS.Week(run.at) - (now - weeks + 1) + 1]
        if slot then
            slot.runs = slot.runs or {}
            slot.runs[#slot.runs + 1] = run
        end
    end
    for _, slot in ipairs(out) do
        if slot.runs then
            table.sort(slot.runs, Better)
            slot.run = slot.runs[1]
        end
    end
    return out
end

-- Guild health: attendance, on-time starts, roster depth (sign-ups against spots), players per raid.
function RS.Health(period)
    local since = RS.Range(period)
    local h = { attSum = 0, attN = 0, onN = 0, onYes = 0, depthSum = 0, depthN = 0, players = 0, nights = 0 }
    for _, n in ipairs(RS.Nights(since)) do
        h.nights = h.nights + 1
        h.players = h.players + #n.m + #n.x
        local a = RS.NightAttendance(n)
        if a then h.attSum, h.attN = h.attSum + a, h.attN + 1 end
        local on = RS.OnTime(n)
        if on ~= nil then h.onN, h.onYes = h.onN + 1, h.onYes + (on and 1 or 0) end
        local r = ns.RaidData.BY_CODE[n.r]
        if n.ps and r and r.size > 0 then h.depthSum, h.depthN = h.depthSum + n.ps / r.size, h.depthN + 1 end
    end
    if not since then
        local T = RN().Totals()
        h.attSum, h.attN = h.attSum + (T.attSum or 0), h.attN + (T.attN or 0)
        h.onN, h.onYes = h.onN + (T.onTimeN or 0), h.onYes + (T.onTimeYes or 0)
    end
    return {
        att = h.attN > 0 and h.attSum / h.attN or nil,
        onTime = h.onN > 0 and h.onYes / h.onN or nil,
        depth = h.depthN > 0 and h.depthSum / h.depthN or nil,
        players = h.nights > 0 and h.players / h.nights or nil,
        onN = h.onN,
    }
end

-- Biggest walls: bosses by wipes, most first: { key, name, raid, wipes, kills }.
function RS.Walls(period)
    local since = RS.Range(period)
    local by = {}
    local function Get(k, name, raid)
        local w = by[k]
        if not w then w = { key = k, name = name, raid = raid, wipes = 0, kills = 0 }; by[k] = w end
        return w
    end
    for _, n in ipairs(RS.Nights(since)) do
        for _, e in ipairs(n.e) do
            local w = Get(RS.BossKey(n, e), e.n, RN().RaidName(n))
            if e.o == 1 then w.kills = w.kills + 1 else w.wipes = w.wipes + 1 end
        end
    end
    -- Pulls until the guild's first kill (the kill counts), from every kept record: nil = not down yet.
    local pulls = {}
    for _, n in ipairs(RN().List()) do
        for _, e in ipairs(n.e) do
            local k = RS.BossKey(n, e)
            local p = pulls[k] or {}
            pulls[k] = p
            p[#p + 1] = { s = e.s, o = e.o }
        end
    end
    for k, p in pairs(pulls) do
        table.sort(p, function(a, b) return a.s < b.s end)
        for i, x in ipairs(p) do if x.o == 1 then p.toFirst = i; break end end
        -- Kills older than the kept records were folded into totals: the count from here would be wrong.
        local folded = (RN().Totals().kills or {})[k]
        if by[k] and not folded then by[k].toFirst, by[k].pulls = p.toFirst, #p end
    end
    if not since then
        local T = RN().Totals()
        for k, v in pairs(T.wipes or {}) do
            local code = k:match("^([^:]+)")
            local r = ns.RaidData.BY_CODE[code or ""]
            local w = Get(k, (T.boss or {})[k] or "?", r and r.name or "?")
            w.wipes = w.wipes + v
        end
        for k, v in pairs(T.kills or {}) do if by[k] then by[k].kills = by[k].kills + v end end
    end
    local out = {}
    for _, w in pairs(by) do if w.wipes > 0 then out[#out + 1] = w end end
    table.sort(out, function(a, b) if a.wipes ~= b.wipes then return a.wipes > b.wipes end return a.name < b.name end)
    return out
end

-- Loot by class: each class's share of the epics against its share of raid spots.
-- { class, epics, epicShare, spots, spotShare }, most epics first.
function RS.LootByClass(period)
    local since = RS.Range(period)
    local epics, spots, eAll, sAll = {}, {}, 0, 0
    for _, n in ipairs(RS.Nights(since)) do
        for _, c in ipairs(n.c) do spots[c] = (spots[c] or 0) + 1; sAll = sAll + 1 end
        for _, c in ipairs(n.x) do spots[c] = (spots[c] or 0) + 1; sAll = sAll + 1 end
        for _, l in ipairs(n.l) do
            if l.q >= 4 then epics[l.c] = (epics[l.c] or 0) + 1; eAll = eAll + 1 end
        end
    end
    if not since then
        local T = RN().Totals()
        for c, v in pairs(T.class or {}) do spots[c] = (spots[c] or 0) + v; sAll = sAll + v end
        for c, v in pairs(T.epicClass or {}) do epics[c] = (epics[c] or 0) + v; eAll = eAll + v end
    end
    local out = {}
    for c, s in pairs(spots) do
        if c ~= "?" then
            out[#out + 1] = { class = c, epics = epics[c] or 0, epicShare = eAll > 0 and (epics[c] or 0) / eAll or 0,
                spots = s, spotShare = sAll > 0 and s / sAll or 0 }
        end
    end
    for c, e in pairs(epics) do
        if not spots[c] and c ~= "?" then out[#out + 1] = { class = c, epics = e, epicShare = e / eAll, spots = 0, spotShare = 0 } end
    end
    table.sort(out, function(a, b) if a.epics ~= b.epics then return a.epics > b.epics end return a.class < b.class end)
    return out, eAll
end

-- Boss drops (Zacslip 10 Dec: the master looter trades loot on later, so who picked it up says
-- nothing): rare and better from a boss in guild raids of the period, one row per item, newest first.
-- { i, q, boss, raid, times, last }.
function RS.BossDrops(period)
    local since = RS.Range(period)
    local by, out = {}, {}
    for _, n in ipairs(RS.Nights(since)) do
        for _, l in ipairs(n.l) do
            local e = (l.e or 0) > 0 and n.e[l.e]
            if e and (l.q or 0) >= 3 then
                local d = by[l.i]
                if not d then
                    d = { i = l.i, q = l.q, boss = e.n, raid = RN().RaidName(n), times = 0, last = 0 }
                    by[l.i] = d
                    out[#out + 1] = d
                end
                d.times = d.times + 1
                if n.at > d.last then d.last, d.boss, d.raid = n.at, e.n, RN().RaidName(n) end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.last ~= b.last then return a.last > b.last end
        if a.q ~= b.q then return a.q > b.q end
        return a.i < b.i
    end)
    return out
end

-- My records that aren't guild raids (You > Other raids), in the period: { n, at, raid, pulls, kills,
-- items, gold }, newest first.
function RS.OtherRaids(period)
    local since = RS.Range(period)
    local out = {}
    for _, n in ipairs(RN().Others()) do
        if not since or n.at >= since then
            local kills = 0
            for _, e in ipairs(n.e) do if e.o == 1 then kills = kills + 1 end end
            out[#out + 1] = { n = n, at = n.at, raid = RN().RaidName(n), pulls = #n.e, kills = kills, items = #n.l, gold = n.g or 0 }
        end
    end
    return out
end

---------------------------------------------------------------------------------------------------
-- One raid's report

-- The guild's best kill time of a boss (kept nights and the all-time totals), or nil.
function RS.BestKill(key)
    local best = (RN().Totals().fightBest or {})[key]
    for _, n in ipairs(RN().List()) do
        for _, e in ipairs(n.e) do
            if e.o == 1 and e.f > e.s and RS.BossKey(n, e) == key and (not best or e.f - e.s < best) then best = e.f - e.s end
        end
    end
    return best
end

-- Bosses in the order first pulled: { key, name, kill = secs or nil (0 = a backup kill, no time), wipes,
-- deaths, vsLast = secs faster(-) / slower(+) than the raid before, best }.
function RS.NightBosses(n)
    local out, by = {}, {}
    for _, e in ipairs(n.e) do
        local k = RS.BossKey(n, e)
        local b = by[k]
        if not b then b = { key = k, name = e.n, wipes = 0, deaths = 0 }; by[k] = b; out[#out + 1] = b end
        b.deaths = b.deaths + (e.dn or 0)
        b.hasDeaths = b.hasDeaths or e.dn ~= nil
        if e.o == 1 then b.kill = e.f - e.s else b.wipes = b.wipes + 1 end
    end
    local before = RS.Before(n)
    local last = {}
    if before then
        for _, e in ipairs(before.e) do if e.o == 1 and e.f > e.s then last[RS.BossKey(before, e)] = e.f - e.s end end
    end
    for _, b in ipairs(out) do
        if b.kill and b.kill > 0 and last[b.key] then b.vsLast = b.kill - last[b.key] end
        b.best = RS.BestKill(b.key)
    end
    return out
end

-- The group: classes { class, n } most first, roles counts, and the post's numbers.
function RS.NightGroup(n)
    local cls, roles = {}, { t = 0, h = 0, d = 0, ["?"] = 0 }
    for i, c in ipairs(n.c) do
        cls[c] = (cls[c] or 0) + 1
        local r = n.ro[i]
        roles[(r == "t" or r == "h" or r == "d") and r or "?"] = roles[(r == "t" or r == "h" or r == "d") and r or "?"] + 1
    end
    for _, c in ipairs(n.x) do cls[c] = (cls[c] or 0) + 1 end
    local list = {}
    for c, v in pairs(cls) do list[#list + 1] = { class = c, n = v } end
    table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.class < b.class end)
    local att = RS.NightAttendance(n)
    local credited
    if att and n.pi then credited = math.floor(att * n.pi + 0.5) end
    return { classes = list, roles = roles, total = #n.m + #n.x, guild = #n.m, outside = #n.x,
        postIn = n.pi, postSigned = n.ps and n.pi and math.max(0, n.ps - n.pi) or nil, credited = credited }
end

-- Damage and healing by player (Zacslip 12 Dec: names, DPS, HPS, damage, healing, taken).

-- How long a pull was for the meter: its own length, else start to end; at least 1 s.
function RS.PullSecs(e) return math.max(1, e.md or (e.f - e.s)) end

-- Does this record have players' rows on any pull? (Records from before 0.36.0 don't.)
function RS.HasRows(n)
    for _, e in ipairs(n.e) do if e.pm then return true end end
    return false
end

-- Players on a record: the whole raid (every boss pull added up), or one pull (pull = its place in
-- n.e). Rows { name, class, dd, hd, td, dn, secs, fights, dps, hps }, most damage first. A player's
-- DPS and HPS are over the fights they were in.
function RS.Players(n, pull)
    local by, out = {}, {}
    for i, e in ipairs(n.e) do
        if not pull or pull == i then
            local secs = RS.PullSecs(e)
            for _, r in ipairs(ns.RaidNight.DecodeRows(n, e)) do
                local p = by[r.name]
                if not p then
                    p = { name = r.name, class = r.class, dd = 0, hd = 0, td = 0, dn = 0, secs = 0, fights = 0 }
                    by[r.name] = p
                    out[#out + 1] = p
                end
                p.dd, p.hd, p.td, p.dn = p.dd + r.dd, p.hd + r.hd, p.td + r.td, p.dn + r.dn
                p.secs, p.fights = p.secs + secs, p.fights + 1
            end
        end
    end
    for _, p in ipairs(out) do p.dps, p.hps = p.dd / math.max(1, p.secs), p.hd / math.max(1, p.secs) end
    table.sort(out, function(a, b) if a.dd ~= b.dd then return a.dd > b.dd end return a.name < b.name end)
    return out
end

-- Sort players by one of dps, hps, dd, hd, td (or any other number they hold), biggest first.
function RS.SortPlayers(list, by)
    table.sort(list, function(a, b)
        local x, y = a[by] or 0, b[by] or 0
        if x ~= y then return x > y end
        return a.name < b.name
    end)
    return list
end

-- One pull for the tiles: { e, secs, kill, deaths, dps, hps, taken, prev = the pull of the same boss
-- before it (this record, else the record of the same raid before) or nil }.
function RS.Pull(n, i)
    local e = n.e[i]
    if not e then return nil end
    local secs = RS.PullSecs(e)
    local out = { e = e, secs = e.f > e.s and (e.f - e.s) or e.md, kill = e.o == 1, deaths = e.dn,
        dps = e.dd and e.dd / secs or nil, hps = e.hd and e.hd / secs or nil, taken = e.td }
    for j = i - 1, 1, -1 do
        if n.e[j].i == e.i then out.prev = RS.Pull(n, j); out.prev.prev = nil; break end
    end
    if not out.prev then
        local b = RS.Before(n)
        if b then
            for j = #b.e, 1, -1 do
                if b.e[j].i == e.i then out.prev = RS.Pull(b, j); out.prev.prev = nil; break end
            end
        end
    end
    return out
end

-- Boss bests in the period (Zacslip 12 Dec): every boss with a kill, its kills, best kill time, and
-- the best DPS and HPS one player did on a kill (name, class, how much, when). All time adds the
-- bests kept from records too old to keep. Sorted by raid, then the order the bosses were first killed.
function RS.BossBests(period)
    local since = RS.Range(period)
    local by, out = {}, {}
    local function Better(cur, v, name, class, at)
        if v > 0 and (not cur or v > cur.v) then return { v = v, name = name, class = class, at = at } end
        return cur
    end
    for _, n in ipairs(RS.Nights(since)) do
        for _, e in ipairs(n.e) do
            if e.o == 1 then
                local k = RS.BossKey(n, e)
                local b = by[k]
                if not b then
                    b = { key = k, name = e.n, raid = RN().RaidName(n), code = n.r, kills = 0, first = e.f }
                    by[k] = b
                    out[#out + 1] = b
                end
                b.kills, b.first = b.kills + 1, math.min(b.first, e.f)
                if e.f > e.s and (not b.best or e.f - e.s < b.best) then b.best = e.f - e.s end
                local secs = RS.PullSecs(e)
                for _, r in ipairs(ns.RaidNight.DecodeRows(n, e)) do
                    b.dps = Better(b.dps, r.dd / secs, r.name, r.class, e.f)
                    b.hps = Better(b.hps, r.hd / secs, r.name, r.class, e.f)
                end
            end
        end
    end
    if not since then
        local T = RN().Totals()
        -- Bosses whose every record is too old to keep: from the folded totals alone.
        for k in pairs(T.kills or {}) do
            if not by[k] then
                local code = k:match("^([^:]+)")
                local r = ns.RaidData.BY_CODE[code or ""]
                local b = { key = k, name = (T.boss or {})[k] or "?", raid = r and r.name or k:match("^xx/(.-):%d+$") or "?",
                    code = code, kills = 0,
                    first = (T.firstKill or {})[k] or 0 }
                by[k] = b
                out[#out + 1] = b
            end
        end
        for _, b in ipairs(out) do
            local d, h = (T.pbestD or {})[b.key], (T.pbestH or {})[b.key]
            if type(d) == "table" then b.dps = Better(b.dps, d[1], d[2], d[3], d[4]) end
            if type(h) == "table" then b.hps = Better(b.hps, h[1], h[2], h[3], h[4]) end
            local fb = (T.fightBest or {})[b.key]
            if fb and (not b.best or fb < b.best) then b.best = fb end
            b.kills = b.kills + ((T.kills or {})[b.key] or 0)
        end
    end
    table.sort(out, function(a, b)
        if a.raid ~= b.raid then return a.raid < b.raid end
        if a.first ~= b.first then return a.first < b.first end
        return a.name < b.name
    end)
    return out
end

-- One boss's page (Zacslip 12 Dec): its kills in the period, newest first { n, i (place in n.e), at,
-- secs, dps (the group's), deaths, lead }, and every player on those kills { name, class, kills,
-- bestDps, avgDps, bestHps, avgHps } (average = over their kills: damage / seconds).
function RS.BossPage(key, period)
    local since = RS.Range(period)
    local kills, by, players = {}, {}, {}
    local name, raid
    for _, n in ipairs(RS.Nights(since)) do
        for i, e in ipairs(n.e) do
            if e.o == 1 and RS.BossKey(n, e) == key then
                name, raid = name or e.n, raid or RN().RaidName(n)
                local secs = RS.PullSecs(e)
                kills[#kills + 1] = { n = n, i = i, at = e.f, secs = e.f > e.s and (e.f - e.s) or nil,
                    dps = e.dd and e.dd / secs or nil, deaths = e.dn, lead = n.gl }
                for _, r in ipairs(ns.RaidNight.DecodeRows(n, e)) do
                    local p = by[r.name]
                    if not p then
                        p = { name = r.name, class = r.class, kills = 0, dd = 0, hd = 0, secs = 0, bestDps = 0, bestHps = 0 }
                        by[r.name] = p
                        players[#players + 1] = p
                    end
                    p.kills, p.dd, p.hd, p.secs = p.kills + 1, p.dd + r.dd, p.hd + r.hd, p.secs + secs
                    p.bestDps, p.bestHps = math.max(p.bestDps, r.dd / secs), math.max(p.bestHps, r.hd / secs)
                end
            end
        end
    end
    for _, p in ipairs(players) do p.avgDps, p.avgHps = p.dd / math.max(1, p.secs), p.hd / math.max(1, p.secs) end
    table.sort(kills, function(a, b) return a.at > b.at end)
    RS.SortPlayers(players, "bestDps")
    return { key = key, name = name, raid = raid, kills = kills, players = players }
end

---------------------------------------------------------------------------------------------------
-- Loot

-- What kind of item: { slot = text, mat = bool, boe = bool, set = bool }. From the game's own item data.
local kinds = {}
function RS.ItemKind(id)
    local k = kinds[id]
    if k and k.done then return k end
    k = { slot = "", mat = false, boe = false, set = false }
    local f = C_Item and C_Item.GetItemInfoInstant
    if f then
        local ok, _, itype, sub, loc, _, classID = pcall(f, id)
        if ok then
            loc = ns.Public(loc, "string")
            classID = ns.Public(classID, "number")
            local slot = loc and loc ~= "" and _G[loc]
            k.slot = (type(slot) == "string" and slot) or ns.Public(sub, "string") or ns.Public(itype, "string") or ""
            k.mat = classID == 7 or classID == 5        -- trade goods, reagents
        end
    end
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if info then
        local ok, name, _, _, _, _, _, _, _, _, _, _, _, _, bind, _, setID = pcall(info, id)
        if ok and name then
            k.boe = ns.Public(bind, "number") == 2
            k.set = (ns.Public(setID, "number") or 0) > 0
            k.done = true
        end
    end
    kinds[id] = k
    return k
end

-- Loot rows from some nights: { i, q, src (boss name or nil = trash), c (class), w (name, or nil in older
-- records), at, n (night) },
-- filtered by "all" / "boss" / "trash" / "epic" / "mat"; plus counts of everything (unfiltered).
-- pull: only the loot of that pull (its place in n.e), for one picked fight (12 Dec).
function RS.Loot(nights, filter, pull)
    local rows, counts = {}, { total = 0, epic = 0, set = 0, boe = 0, mat = 0, gold = 0 }
    for _, n in ipairs(nights) do
        counts.gold = counts.gold + (n.g or 0)
        for _, l in ipairs(n.l) do
            if not pull or l.e == pull then
                local src = l.e > 0 and n.e[l.e] and n.e[l.e].n or nil
                local k = RS.ItemKind(l.i)
                counts.total = counts.total + 1
                if l.q >= 4 then counts.epic = counts.epic + 1 end
                if k.set then counts.set = counts.set + 1 end
                if k.boe then counts.boe = counts.boe + 1 end
                if k.mat then counts.mat = counts.mat + 1 end
                local keep = filter == nil or filter == "all" or (filter == "boss" and src ~= nil) or (filter == "trash" and src == nil)
                    or (filter == "epic" and l.q >= 4) or (filter == "mat" and k.mat)
                if keep then rows[#rows + 1] = { i = l.i, q = l.q, src = src, c = l.c, w = l.w, at = n.at, n = n } end
            end
        end
    end
    return rows, counts
end

-- Loot rows folded to one row per item (Zacslip, 11 Dec: unique items with a count, everywhere the Raids
-- tab shows loot). rows = { i, q, src, c, w, at, raid }; returns { i, q, count, last (newest at), srcs =
-- { names, nil = trash as "" }, who = { { w, c } }, raids = { names } }, in the order first seen.
function RS.Collapse(rows)
    local out, by = {}, {}
    for _, l in ipairs(rows) do
        local d = by[l.i]
        if not d then
            d = { i = l.i, q = l.q or 0, count = 0, last = 0, srcs = {}, who = {}, raids = {}, seen = {} }
            by[l.i] = d
            out[#out + 1] = d
        end
        d.count = d.count + 1
        d.q = math.max(d.q, l.q or 0)
        if (l.at or 0) > d.last then d.last = l.at or 0 end
        local function Once(list, key, v)
            if d.seen[key] then return end
            d.seen[key] = true
            list[#list + 1] = v
        end
        Once(d.srcs, "s:" .. (l.src or ""), l.src or "")
        if l.w or l.c then Once(d.who, "w:" .. (l.w or "") .. "/" .. (l.c or ""), { w = l.w, c = l.c }) end
        if l.raid then Once(d.raids, "r:" .. l.raid, l.raid) end
    end
    for _, d in ipairs(out) do d.seen = nil end
    return out
end

-- Raids > Loot (Zacslip, 11 Dec): everything picked up in the guild's raids, every record kept, one
-- raid (code) or all (nil), folded to unique items. rarity: "epic" (4+), "rare" (3), "uncommon" (2),
-- "common" (1) or nil = all. Returns the items (best rarity first, then most picked up, then newest),
-- counts by rarity { epic, rare, uncommon, common, total, unique } over the raid (all rarities).
RS.RARITY = { epic = function(q) return q >= 4 end, rare = function(q) return q == 3 end,
    uncommon = function(q) return q == 2 end, common = function(q) return q <= 1 end }
function RS.AllLoot(code, rarity)
    local rows = {}
    for _, n in ipairs(RS.Nights(nil, nil, code)) do
        for _, l in ipairs(n.l) do
            local e = (l.e or 0) > 0 and n.e[l.e]
            rows[#rows + 1] = { i = l.i, q = l.q, src = e and e.n or nil, c = l.c, w = l.w, at = n.at, raid = RN().RaidName(n) }
        end
    end
    local all = RS.Collapse(rows)
    local counts = { epic = 0, rare = 0, uncommon = 0, common = 0, total = #rows, unique = #all }
    local out = {}
    local keep = rarity and RS.RARITY[rarity]
    for _, d in ipairs(all) do
        for name, f in pairs(RS.RARITY) do if f(d.q) then counts[name] = counts[name] + d.count end end
        if not keep or keep(d.q) then out[#out + 1] = d end
    end
    table.sort(out, function(a, b)
        if a.q ~= b.q then return a.q > b.q end
        if a.count ~= b.count then return a.count > b.count end
        if a.last ~= b.last then return a.last > b.last end
        return a.i < b.i
    end)
    return out, counts
end

---------------------------------------------------------------------------------------------------
-- The You page: my own numbers (this character, this PC only)

-- My records in the period (and raid: a raid key, nil = every raid), newest first.
function RS.MeList(since, raid)
    local out = {}
    for k, me in pairs(RN().Mine()) do
        if (not since or (me.at or 0) >= since) and #me.p + #me.l > 0 and (not raid or RN().MeRaidKey(me) == raid) then
            me.k = k
            out[#out + 1] = me
        end
    end
    table.sort(out, function(a, b) if a.at ~= b.at then return a.at > b.at end return a.k < b.k end)
    return out
end

-- Weeks in a row (up to this week, or last week if this one hasn't had a raid yet) with raid credit.
function RS.Streak(weeks)
    local w = RS.Week(Now())
    if not weeks[w] then w = w - 1 end
    local n = 0
    while weeks[w] do n, w = n + 1, w - 1 end
    return n
end

-- Does a boss key ("bd:123", "xx/Zone:45") belong to this raid key (nil = every raid)?
local function InRaid(key, raid) return not raid or key:sub(1, #raid + 1) == raid .. ":" end

-- { nights, kills, weeks, streak, last, deaths, items } for one raid, from my own records.
local function MeSummaryRaid(since, raid)
    local s = { nights = 0, kills = 0, weeks = 0, streak = 0, deaths = 0, items = 0 }
    local weeks, allWeeks = {}, {}
    for _, me in ipairs(RS.MeList(nil, raid)) do
        local inside = not since or me.at >= since
        local killed = false
        for _, p in ipairs(me.p) do
            if p.o == 1 then
                killed = true
                if inside then s.kills = s.kills + 1 end
            end
            if inside then s.deaths = s.deaths + (p.dead or 0) end
        end
        if inside then s.items = s.items + #me.l end
        if killed then
            allWeeks[RS.Week(me.at)] = true
            s.last = math.max(s.last or 0, me.at)
            if inside then s.nights = s.nights + 1; weeks[RS.Week(me.at)] = true end
        end
    end
    for _ in pairs(weeks) do s.weeks = s.weeks + 1 end
    s.streak = RS.Streak(allWeeks)
    if not since then
        local T = RN().MineTotals()
        s.nights = s.nights + ((T.nightsR or {})[raid] or 0)
        for k, v in pairs(T.kills or {}) do if InRaid(k, raid) then s.kills = s.kills + v end end
        for k, v in pairs(T.dead or {}) do if InRaid(k, raid) then s.deaths = s.deaths + v end end
        s.items = s.items + ((T.itemsR or {})[raid] or 0)
    end
    s.weeksOf = since and (RS.Week(Now()) - RS.Week(since) + 1) or nil
    return s
end

-- { nights, kills, weeks, streak, last, deaths, items } for me (raid: one raid key, nil = every raid).
function RS.MeSummary(period, raid)
    local since = RS.Range(period)
    if raid then return MeSummaryRaid(since, raid) end
    local a = RN().Attendance(since)[ns.me]
    local all = RN().Attendance(nil)[ns.me]
    local s = { nights = a and a.nights or 0, kills = a and a.kills or 0, weeks = a and a.weeks or 0,
        streak = all and RS.Streak(all.wk) or 0, last = all and all.last or nil, deaths = 0, items = 0 }
    for _, me in ipairs(RS.MeList(since)) do
        for _, p in ipairs(me.p) do s.deaths = s.deaths + (p.dead or 0) end
        s.items = s.items + #me.l
    end
    if not since then
        local T = RN().MineTotals()
        s.nights = s.nights + (T.nights or 0)
        for _, v in pairs(T.kills or {}) do s.kills = s.kills + v end
        for _, v in pairs(T.dead or {}) do s.deaths = s.deaths + v end
        s.items = s.items + (T.items or 0)
    end
    -- Out of how many weeks: every week the period touches (4 weeks back can touch 5).
    s.weeksOf = since and (RS.Week(Now()) - RS.Week(since) + 1) or nil
    return s
end

-- More for the You page's tiles (Zacslip 6 Dec: the cards looked bare): { kills, wipes, alive
-- (average of my kills, 0..1, nil = not known), epics, guild (the guild's raids in the period, nil =
-- not known for this pick) }.
function RS.MeExtras(period, raid)
    local since = RS.Range(period)
    local x = { kills = 0, wipes = 0, epics = 0 }
    local aSum, aN = 0, 0
    for _, me in ipairs(RS.MeList(since, raid)) do
        for _, p in ipairs(me.p) do
            if p.o == 1 then
                x.kills = x.kills + 1
                local secs = (p.f or 0) - (p.s or 0)
                if (p.dead or 0) == 0 and p.dd then aSum, aN = aSum + 1, aN + 1
                elseif (p.dead or 0) > 0 and p.dt and secs > 0 then aSum, aN = aSum + math.max(0, math.min(1, p.dt / secs)), aN + 1 end
            else
                x.wipes = x.wipes + 1
            end
        end
        for _, l in ipairs(me.l) do if (l.q or 0) >= 4 then x.epics = x.epics + 1 end end
    end
    if aN > 0 then x.alive = aSum / aN end
    if not since then
        local T = RN().MineTotals()
        for k, v in pairs(T.kills or {}) do if InRaid(k, raid) then x.kills = x.kills + v end end
        for k, v in pairs(T.wipes or {}) do if InRaid(k, raid) then x.wipes = x.wipes + v end end
    end
    if not raid then x.guild = RS.Logged(period)
    elseif since and ns.RaidData.BY_CODE[raid] then x.guild = #RS.Nights(since, nil, raid) end
    return x
end

-- Per boss: { key, name, raid, kills, wipes, dps (avg on kills), best, hps, taken (per sec), deaths,
-- lastDps, vsAvg (last kill's dps against the average, 1 = the same) }, raid by raid in boss order.
function RS.MeBosses(period, raid)
    local since = RS.Range(period)
    local by, order = {}, {}
    local list = RS.MeList(since, raid)
    for i = #list, 1, -1 do                       -- oldest first, so the last kill seen is the newest
        local me = list[i]
        local raidName = RN().RaidName(me)
        for _, p in ipairs(me.p) do
            local k = RN().MeRaidKey(me) .. ":" .. p.i
            local b = by[k]
            if not b then
                b = { key = k, name = p.n, raid = raidName, kills = 0, wipes = 0, deaths = 0, dd = 0, hd = 0, td = 0, secs = 0, n = 0 }
                by[k] = b; order[#order + 1] = b
            end
            b.first = math.min(b.first or math.huge, p.s - me.at)   -- how far into a raid it is reached
            b.deaths = b.deaths + (p.dead or 0)
            if p.o == 1 then
                b.kills = b.kills + 1
                if p.dd and p.f > p.s then
                    local secs = p.f - p.s
                    b.dd, b.hd, b.td, b.secs, b.n = b.dd + p.dd, b.hd + (p.hd or 0), b.td + (p.td or 0), b.secs + secs, b.n + 1
                    local dps = p.dd / secs
                    if not b.best or dps > b.best then b.best = dps end
                    b.lastDps = dps
                end
            else
                b.wipes = b.wipes + 1
            end
        end
    end
    if not since then
        local T = RN().MineTotals()
        for k, name in pairs(T.boss or {}) do
            local b = InRaid(k, raid) and by[k] or nil
            if InRaid(k, raid) and not b then
                local r = ns.RaidData.BY_CODE[k:match("^([^:]+)") or ""]
                b = { key = k, name = name, raid = r and r.name or "?", kills = 0, wipes = 0, deaths = 0, dd = 0, hd = 0, td = 0, secs = 0, n = 0 }
                by[k] = b; order[#order + 1] = b
            end
            if b then
            b.kills, b.wipes, b.deaths = b.kills + ((T.kills or {})[k] or 0), b.wipes + ((T.wipes or {})[k] or 0), b.deaths + ((T.dead or {})[k] or 0)
            b.dd, b.hd, b.td, b.secs = b.dd + ((T.dd or {})[k] or 0), b.hd + ((T.hd or {})[k] or 0), b.td + ((T.td or {})[k] or 0), b.secs + ((T.secs or {})[k] or 0)
            local best = (T.bestDps or {})[k]
            if best and (not b.best or best > b.best) then b.best = best end
            end
        end
    end
    for _, b in ipairs(order) do
        if b.secs > 0 then b.dps, b.hps, b.taken = b.dd / b.secs, b.hd / b.secs, b.td / b.secs end
        if b.lastDps and b.dps and b.dps > 0 then b.vsAvg = b.lastDps / b.dps end
    end
    -- Raid by raid, each raid's bosses in the order they're reached.
    table.sort(order, function(a, b)
        if a.raid ~= b.raid then return a.raid < b.raid end
        if (a.first or 1e12) ~= (b.first or 1e12) then return (a.first or 1e12) < (b.first or 1e12) end
        return a.name < b.name
    end)
    return order
end

-- My bosses grouped by raid (the You page's Bosses list, Zacslip 5 Dec): { raid, kills, wipes,
-- deaths, dps, best, hps, bosses = MeBosses rows }, raids in MeBosses' order.
function RS.MeBossGroups(period, raid)
    local groups, by = {}, {}
    for _, b in ipairs(RS.MeBosses(period, raid)) do
        local g = by[b.raid]
        if not g then
            g = { raid = b.raid, kills = 0, wipes = 0, deaths = 0, dd = 0, hd = 0, secs = 0, bosses = {} }
            by[b.raid] = g; groups[#groups + 1] = g
        end
        g.bosses[#g.bosses + 1] = b
        g.kills, g.wipes, g.deaths = g.kills + b.kills, g.wipes + b.wipes, g.deaths + b.deaths
        g.dd, g.hd, g.secs = g.dd + b.dd, g.hd + b.hd, g.secs + b.secs
        if b.best and (not g.best or b.best > g.best) then g.best = b.best end
    end
    for _, g in ipairs(groups) do
        if g.secs > 0 then g.dps, g.hps = g.dd / g.secs, g.hd / g.secs end
    end
    return groups
end

-- One row per raid: { at, raid, kills, wipes, deaths, dd, hd, secs }.
function RS.MeNights(period, raid)
    local out = {}
    for _, me in ipairs(RS.MeList((RS.Range(period)), raid)) do
        local row = { at = me.at, raid = RN().RaidName(me), kills = 0, wipes = 0, deaths = 0, dd = 0, hd = 0, secs = 0, items = #me.l }
        local killed = {}
        for _, p in ipairs(me.p) do
            row.deaths = row.deaths + (p.dead or 0)
            if p.o == 1 then
                if not killed[p.i] then killed[p.i] = true; row.kills = row.kills + 1 end
            else
                row.wipes = row.wipes + 1
            end
            if p.dd then row.dd, row.hd, row.secs = row.dd + p.dd, row.hd + (p.hd or 0), row.secs + math.max(1, p.f - p.s) end
        end
        out[#out + 1] = row
    end
    return out
end

-- My items: { i, q, src (boss or nil = trash), at, raid }, newest first.
function RS.MeLoot(period, raid)
    local out = {}
    for _, me in ipairs(RS.MeList((RS.Range(period)), raid)) do
        for j = #me.l, 1, -1 do
            local l = me.l[j]
            out[#out + 1] = { i = l.i, q = l.q, src = l.b, at = me.at, raid = RN().RaidName(me) }
        end
    end
    return out
end

-- The raids I have numbers for (the You page's drop-down): { { key, name } }, the guild's three
-- raids first (always listed), then any others in my records, history or totals.
function RS.MeRaids()
    local out, seen = {}, {}
    for _, code in ipairs({ "bd", "hy", "on" }) do
        local r = ns.RaidData.BY_CODE[code]
        if r then out[#out + 1] = { key = code, name = r.name }; seen[code] = true end
    end
    local extra = {}
    local function Note(key, name) if key and not seen[key] then seen[key] = true; extra[#extra + 1] = { key = key, name = name } end end
    for _, me in pairs(RN().Mine()) do
        local k = RN().MeRaidKey(me)
        Note(k, RN().RaidName(me))
    end
    local function FromBoss(b)
        local k = b:match("^(.*):[^:]*$")
        if k then Note(k, k:match("^xx/(.*)$") or ((ns.RaidData.BY_CODE[k] or {}).name) or k) end
    end
    for b in pairs(RN().MineHist()) do FromBoss(b) end
    for b in pairs(RN().MineTotals().boss or {}) do FromBoss(b) end
    table.sort(extra, function(a, b) return a.name < b.name end)
    for _, e in ipairs(extra) do out[#out + 1] = e end
    return out
end

-- All raids on the You page's Overview: a row per raid I have numbers for in the period:
-- { key, name, nights, kills, deaths, items, dps, best, hps }.
function RS.MeRaidRows(period)
    local out = {}
    for _, r in ipairs(RS.MeRaids()) do
        local s = RS.MeSummary(period, r.key)
        if s.nights > 0 or s.kills > 0 or s.items > 0 then
            local g = RS.MeBossGroups(period, r.key)[1] or {}
            out[#out + 1] = { key = r.key, name = r.name, nights = s.nights, kills = s.kills, deaths = s.deaths, items = s.items,
                dps = g.dps, best = g.best, hps = g.hps }
        end
    end
    return out
end

-- One kill as the You page shows it: { at, secs, dps, hps, tps, dead, try (1 = first try, nil = not
-- known), share / hshare (my part of the group's damage / healing, 0..1), dt (when I died, seconds in),
-- alive (0..1 of the fight), ab, ic, dp, av (absorbs, interrupts, dispels, avoidable damage: nil when
-- the game didn't give them) }. r = a pull of mine or a kept-history row; w = wipes before it.
local function KillPoint(at, secs, r, w)
    local k = { at = at, secs = secs, dps = r.dd and r.dd / secs, hps = r.hd and r.hd / secs,
        tps = r.td and r.td / secs, taken = r.td, dead = r.dead or 0, try = w and (w + 1) or nil,
        ab = r.ab, ic = r.ic, dp = r.dp, av = r.av, dt = r.dt }
    if r.dd and r.gd and r.gd > 0 then k.share = math.min(1, r.dd / r.gd) end
    if r.hd and r.gh and r.gh > 0 then k.hshare = math.min(1, r.hd / r.gh) end
    if k.dead == 0 and r.dd then k.alive = 1
    elseif k.dead > 0 and r.dt then k.alive = math.max(0, math.min(1, r.dt / secs)) end
    return k
end

-- One boss's kills for its graph, oldest first (KillPoint rows) from my full records and the kept
-- history (older kills), never the same kill twice.
function RS.MeBossHistory(key, since)
    local raid, id = key:match("^(.*):([^:]*)$")
    local out = {}
    for _, me in ipairs(RS.MeList(since, raid)) do
        for _, p in ipairs(me.p) do
            if p.o == 1 and tostring(p.i) == id and p.f and p.s and p.f > p.s then
                out[#out + 1] = KillPoint(p.f, p.f - p.s, p, RN().WipesBefore(me, p))
            end
        end
    end
    local have = {}
    for _, k in ipairs(out) do have[k.at] = true end
    for _, h in ipairs(RN().MineHist()[key] or {}) do
        if (not since or h.at >= since) and not have[h.at] and h.secs and h.secs > 0 then
            out[#out + 1] = KillPoint(h.at, h.secs, h, h.w)
        end
    end
    table.sort(out, function(a, b) return a.at < b.at end)
    return out
end

-- A boss's kills summed up (the boss page's tiles, Zacslip 6 Dec): { kills, bestDps, bestHps,
-- fastest, last (the newest kill), share, hshare, alive (averages, 0..1), ab, ic, dp, av (averages a
-- kill), firstTry (kills on the first try, of tried = kills whose try is known) }. nil = no numbers.
function RS.MeBossSum(pts)
    local s = { kills = #pts, last = pts[#pts], firstTry = 0, tried = 0 }
    local sums, ns_ = {}, {}
    local function Avg(f, v) if v then sums[f] = (sums[f] or 0) + v; ns_[f] = (ns_[f] or 0) + 1 end end
    for _, k in ipairs(pts) do
        if k.dps and (not s.bestDps or k.dps > s.bestDps) then s.bestDps, s.bestDpsAt = k.dps, k.at end
        if k.hps and (not s.bestHps or k.hps > s.bestHps) then s.bestHps, s.bestHpsAt = k.hps, k.at end
        if not s.fastest or k.secs < s.fastest then s.fastest, s.fastestAt = k.secs, k.at end
        if k.try then s.tried = s.tried + 1; if k.try == 1 then s.firstTry = s.firstTry + 1 end end
        for _, f in ipairs({ "share", "hshare", "alive", "ab", "ic", "dp", "av" }) do Avg(f, k[f]) end
    end
    for f, v in pairs(sums) do s[f] = v / ns_[f] end
    return s
end

---------------------------------------------------------------------------------------------------
-- Text

-- 1:05:09 or 4:07.
function RS.Dur(secs)
    if not secs then return "-" end
    secs = math.floor(secs + 0.5)
    local h, m, s = math.floor(secs / 3600), math.floor(secs % 3600 / 60), secs % 60
    if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
    return string.format("%d:%02d", m, s)
end

-- 1.2M, 34.5k, 812.
function RS.Big(v)
    if not v then return "-" end
    if v >= 1e6 then return string.format("%.1fM", v / 1e6) end
    if v >= 1e4 then return string.format("%.0fk", v / 1e3) end
    if v >= 1e3 then return string.format("%.1fk", v / 1e3) end
    return tostring(math.floor(v + 0.5))
end

function RS.Pct(v) return v and (math.floor(v * 100 + 0.5) .. "%") or "-" end

-- 2900 -> "2,900".
function RS.Comma(v)
    local s = tostring(math.floor((v or 0) + 0.5))
    while true do
        local n
        s, n = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if n == 0 then break end
    end
    return s
end
-- Copper to "2,900g" (about).
function RS.Gold(copper) return RS.Comma(math.floor((copper or 0) / 10000)) .. "g" end
