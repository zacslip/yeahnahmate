-- Ladder probe: what can the Ladder tab count on Forever? Dev only: the CurseForge build leaves all of
-- this out (BigWigs packager's do-not-package markers); a copy installed from source keeps it.
--
-- /ynm dev ladderprobe on      watches what the boards need as I play: time played, AFK, kills, deaths,
--                              levels, flights and what the damage meter gives after a fight. It only
--                              listens and reads. Stays on after /reload.
-- /ynm dev ladderprobe off     stops watching.
-- /ynm dev ladderprobe check   reads what can be read right now (resets, Legacy Challenges, statistics)
--                              and asks for time played once (the game prints its two /played lines).
-- /ynm dev ladderprobe clear   forgets the answers.
--
-- Answers go to YeahNahMateDB.ladderprobe (saved at /reload). No other player's name is kept.
local ADDON, ns = ...

--@do-not-package@
local MAX_ROWS, MAX_FIGHTS, MAX_FOUND = 80, 12, 400

ns.LadderProbe = {}
local P = ns.LadderProbe

local function Secret(v) return issecretvalue ~= nil and issecretvalue(v) == true end

local function Store()
    YeahNahMateDB.ladderprobe = YeahNahMateDB.ladderprobe or {}
    local s = YeahNahMateDB.ladderprobe
    for _, k in ipairs({ "events", "rows", "counts", "fights", "check" }) do s[k] = s[k] or {} end
    return s
end
P.Store = Store

-- What a value looks like: SECRET, or its kind and text. Tables a few levels down. Names are left out.
local HIDE = { name = true, sourceName = true, unitName = true, creatureName = true, sourceGUID = true }
local function Shape(v, depth)
    if Secret(v) then return "SECRET" end
    if v == nil then return "nil" end
    if type(v) ~= "table" then return type(v) .. ":" .. tostring(v):sub(1, 60) end
    if (depth or 0) >= 4 then return "table" end
    local bits, n = {}, 0
    for k, x in pairs(v) do
        n = n + 1
        if n <= 14 then
            local text = HIDE[k] and (Secret(x) and "SECRET" or type(x)) or Shape(x, (depth or 0) + 1)
            bits[#bits + 1] = tostring(k) .. "=" .. text
        end
    end
    table.sort(bits)
    return "{" .. table.concat(bits, ", ") .. (n > 14 and (", ... " .. n .. " keys") or "") .. "}"
end
P.Shape = Shape

local function Where()
    local inside, kind = false, nil
    if IsInInstance then inside, kind = IsInInstance() end
    if not Secret(inside) and inside then return "inside:" .. (Secret(kind) and "?" or tostring(kind)) end
    return "outside"
end
local function Inside() return Where() ~= "outside" end

local function Count(key, n) local c = Store().counts; c[key] = (c[key] or 0) + (n or 1) end
local function Row(what, text)
    local rows = Store().rows
    rows[#rows + 1] = date("%H:%M:%S") .. " " .. what .. ": " .. text
    while #rows > MAX_ROWS do table.remove(rows, 1) end
end

---------------------------------------------------------------------------------------------------
-- Watching

local afk, afkAt, flying, flyAt
local lastPlayed

local function CheckAFK(why)
    if not UnitIsAFK then Store().check.afk = "UnitIsAFK missing" return end
    local v = UnitIsAFK("player")
    if Secret(v) then Count("afkSecret") return end
    v = v and true or false
    if v == afk then return end
    if v then
        afkAt = GetTime()
        Count("afkOn")
        Row("AFK on", why)
    elseif afk then
        Count("afkOff")
        Row("AFK off", why .. ", after " .. math.floor(GetTime() - (afkAt or GetTime()) + 0.5) .. " s")
    end
    afk = v
end

local function CheckFlight()
    if not UnitOnTaxi then Store().check.taxi = "UnitOnTaxi missing" return end
    local v = UnitOnTaxi("player")
    if Secret(v) then Count("flightSecret") return end
    v = v and true or false
    if v == flying then return end
    if v then
        flyAt = GetTime()
        Row("Flight", "took off")
    elseif flying then
        Count("flight")
        Row("Flight", "landed after " .. math.floor(GetTime() - (flyAt or GetTime()) + 0.5) .. " s")
    end
    flying = v
end

-- After a fight: my own row in the newest fight, as damage, healing and absorbs. Is there anything in
-- it for one single hit, or only totals?
local TYPES = { { "DamageDone", 0 }, { "HealingDone", 2 }, { "Absorbs", 4 } }
local function ReadFight()
    local dm = C_DamageMeter
    if type(dm) ~= "table" or not dm.GetAvailableCombatSessions then Store().check.meter = "missing" return end
    if InCombatLockdown and InCombatLockdown() then return end
    local fights = Store().fights
    if #fights >= MAX_FIGHTS then return end
    local ok, list = pcall(dm.GetAvailableCombatSessions)
    local last = ok and type(list) == "table" and list[#list]
    local id = last and ns.Public(last.sessionID, "number")
    if not id then Count("fightNoSession") return end
    local guid = ns.Public(UnitGUID("player"), "string")
    local f = { at = date("%H:%M:%S"), where = Where(), length = Shape(last.durationSeconds) }
    for _, t in ipairs(TYPES) do
        local kind = Enum and Enum.DamageMeterType and Enum.DamageMeterType[t[1]] or t[2]
        if dm.GetCombatSessionSourceFromID then
            local ok2, r = pcall(dm.GetCombatSessionSourceFromID, id, kind, guid)
            f[t[1]] = ok2 and Shape(r):sub(1, 3000) or ("error: " .. tostring(r):sub(1, 120))
        else
            f[t[1]] = "GetCombatSessionSourceFromID missing"
        end
    end
    fights[#fights + 1] = f
    Count("fight")
end

-- The unit events that carry one hit's amount: is the amount readable? Counted, with the biggest seen.
local function OneHit(unit, action, crit, amount)
    if Secret(unit) or (unit ~= "player" and unit ~= "target") then return end
    if Secret(action) or Secret(amount) then Count("hit " .. unit .. " SECRET") return end
    local key = "hit " .. unit .. " " .. tostring(action)
    Count(key)
    local s = Store()
    s.biggest = s.biggest or {}
    if type(amount) == "number" and amount > (s.biggest[key] or 0) then s.biggest[key] = amount end
end

local HANDLERS = {
    TIME_PLAYED_MSG = function(total, level)
        Count("played")
        Store().check.played = Shape(total) .. " | " .. Shape(level)
        Row("Time played", "total " .. Shape(total) .. ", this level " .. Shape(level)
            .. (lastPlayed and (", " .. math.floor(GetTime() - lastPlayed + 0.5) .. " s after the last") or ""))
        lastPlayed = GetTime()
    end,
    PLAYER_FLAGS_CHANGED = function(unit)
        if Secret(unit) then Count("flagsUnitSecret") return end
        if unit == nil or unit == "player" then CheckAFK("event") end
    end,
    PLAYER_DEAD = function() Count(Inside() and "deathInside" or "deathOutside"); Row("Died", Where()) end,
    PLAYER_LEVEL_UP = function(level) Count("level"); Row("Level up", Shape(level)) end,
    PARTY_KILL = function(attacker, target)
        local place = Inside() and "Inside" or "Outside"
        local hidden = Secret(attacker) or Secret(target)
        if Secret(attacker) then Count("killHidden" .. place)
        else
            local me, pet = ns.Public(UnitGUID("player"), "string"), ns.Public(UnitGUID("pet"), "string")
            local who = attacker ~= nil and (attacker == me and "Mine" or attacker == pet and "Pet") or "Other"
            Count("kill" .. who .. place)
        end
        -- What died: only the kind of thing, never a name or an ID.
        local kind = not Secret(target) and type(target) == "string" and target:match("^(%a+)%-") or "?"
        if (Store().counts.killRows or 0) < 20 then
            Count("killRows")
            Row("Kill", place:lower() .. ", " .. (hidden and "something hidden" or "readable") .. ", target " .. kind)
        end
    end,
    UNIT_DIED = function(guid) Count(Secret(guid) and "unitDiedSecret" or "unitDied") end,
    UNIT_COMBAT = OneHit,
    PLAYER_REGEN_ENABLED = function() C_Timer.After(1, function() ns.Safe(ReadFight) end) end,
}

local frame, ticker
local function Start(playedOnly)
    local s = Store()
    if not frame then
        frame = CreateFrame("Frame")
        frame:SetScript("OnEvent", function(_, event, ...)
            local fn = HANDLERS[event]
            if fn then ns.Safe(fn, ...) end
        end)
    end
    if playedOnly then frame:RegisterEvent("TIME_PLAYED_MSG") return end
    for e in pairs(HANDLERS) do
        local ok = pcall(frame.RegisterEvent, frame, e)
        s.events[e] = ok and "listening" or "no such event"
    end
    afk, flying = nil, nil
    if not ticker then
        ticker = C_Timer.NewTicker(1, function() ns.Safe(CheckFlight); ns.Safe(CheckAFK, "look") end)
    end
end
local function Stop()
    if frame then frame:UnregisterAllEvents() end
    if ticker then ticker:Cancel(); ticker = nil end
end

---------------------------------------------------------------------------------------------------
-- Reading what's there right now

local function Try(key, fn, ...)
    local c = Store().check
    if type(fn) ~= "function" then c[key] = "missing" return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then c[key] = "error: " .. tostring(r[2]):sub(1, 120) return nil end
    c[key] = Shape(r[2])
    return r[2]
end

-- The Legacy Challenges (achievements to the game): the level ones, with their dates.
local function Legacy()
    local c = Store().check
    c.legacy, c.legacySeen = {}, 0
    if type(GetCategoryList) ~= "function" or type(GetCategoryNumAchievements) ~= "function"
        or type(GetAchievementInfo) ~= "function" then c.legacyResult = "functions missing" return end
    local ok, cats = pcall(GetCategoryList)
    if not ok or type(cats) ~= "table" then c.legacyResult = "no categories" return end
    for _, cat in ipairs(cats) do
        local okN, n = pcall(GetCategoryNumAchievements, cat, true)
        for i = 1, okN and ns.Public(n, "number") or 0 do
            local a = { pcall(GetAchievementInfo, cat, i) }
            local id, name, desc = ns.Public(a[2], "number"), ns.Public(a[3], "string"), ns.Public(a[9], "string") or ""
            if a[1] and id and name then
                c.legacySeen = c.legacySeen + 1
                local levels = desc:lower():find("level", 1, true) or name:find("^Novice ") or name:find("^Experienced ")
                    or name:find("^Master ")
                if levels and #c.legacy < MAX_FOUND then
                    c.legacy[#c.legacy + 1] = string.format("%d %s | %s | done %s | month %s day %s year %s | by me %s", id, name,
                        desc:sub(1, 80), Shape(a[5]), Shape(a[6]), Shape(a[7]), Shape(a[8]), Shape(a[14]))
                end
            end
        end
    end
    c.legacyResult = c.legacySeen .. " challenges read, " .. #c.legacy .. " about levels"
end

-- The game's own statistics page: kills, deaths and flights from before the addon. All of it is kept
-- (28 Dec: the first run stopped at 80 of 197, before total deaths and flights).
local function Statistics()
    local c = Store().check
    c.stats, c.statsSeen = {}, 0
    if type(GetStatisticsCategoryList) ~= "function" or type(GetStatistic) ~= "function" then c.statsResult = "functions missing" return end
    local ok, cats = pcall(GetStatisticsCategoryList)
    if not ok or type(cats) ~= "table" then c.statsResult = "no categories" return end
    for _, cat in ipairs(cats) do
        local okN, n = pcall(GetCategoryNumAchievements, cat, true)
        for i = 1, okN and ns.Public(n, "number") or 0 do
            local okA, id, name = pcall(GetAchievementInfo, cat, i)
            id, name = okA and ns.Public(id, "number"), ns.Public(name, "string")
            if id and name then
                c.statsSeen = c.statsSeen + 1
                if #c.stats < MAX_FOUND then
                    local okS, v = pcall(GetStatistic, id)
                    c.stats[#c.stats + 1] = id .. " " .. name .. " = " .. (okS and Shape(v) or "error")
                end
            end
        end
    end
    c.statsResult = c.statsSeen .. " statistics read, " .. #c.stats .. " kept"
end

function P.Check()
    -- One answer per character and level, so a second character doesn't replace the first; check = the newest.
    local s = Store()
    s.checks = s.checks or {}
    s.check = {}
    local c = s.check
    local _, class = UnitClass("player")
    s.checks[tostring(ns.Public(class, "string")) .. " " .. tostring(ns.Public(UnitLevel("player"), "number"))] = c
    -- Time played is heard even when not watching.
    if not P.On() then Start(true) end
    c.at, c.version = date("%Y-%m-%d %H:%M:%S"), ns.VERSION
    local D = C_DateAndTime or {}
    Try("dailyReset", D.GetSecondsUntilDailyReset)
    Try("weeklyReset", D.GetSecondsUntilWeeklyReset)
    Try("maxLevel", GetMaxPlayerLevel)
    Try("level", UnitLevel, "player")
    Try("isAFK", UnitIsAFK, "player")
    Try("onTaxi", UnitOnTaxi, "player")
    Try("xp", UnitXP, "player")
    ns.Safe(Legacy)
    ns.Safe(Statistics)
    if type(RequestTimePlayed) == "function" then
        c.askedPlayed = true
        RequestTimePlayed()
    else
        c.askedPlayed = "missing"
    end
end

---------------------------------------------------------------------------------------------------
-- What's done and what's left, for the console: { label, done, detail }.

function P.On() return Store().on == true end
function P.List()
    local s = Store()
    local c, k = s.counts, s.check
    local function N(key) return c[key] or 0 end
    local function Kills(place)
        local mine, hidden, other = N("killMine" .. place), N("killHidden" .. place), N("killOther" .. place) + N("killPet" .. place)
        return mine + hidden > 0, mine .. " mine, " .. other .. " others, " .. hidden .. " hidden"
    end
    local outOk, outText = Kills("Outside")
    local inOk, inText = Kills("Inside")
    return {
        { "Check now", k.at ~= nil, k.legacyResult and (k.legacyResult .. "; " .. tostring(k.statsResult)) },
        { "Time played", N("played") > 0, N("played") .. " answers" },
        { "Kill outside", outOk, outText },
        { "Kill in a dungeon", inOk, inText },
        { "Die once", N("deathOutside") + N("deathInside") > 0, (N("deathOutside") + N("deathInside")) .. " seen" },
        { "Take a flight", N("flight") > 0, N("flight") .. " landed" },
        { "Go AFK and back", N("afkOff") > 0, N("afkOn") .. " on, " .. N("afkOff") .. " off" },
        { "Level up", N("level") > 0, N("level") .. " seen" },
        { "Fights read", N("fight") > 0, N("fight") .. " of " .. MAX_FIGHTS },
    }
end

ns.devCommands.ladderprobe = function(arg)
    arg = arg or ""
    if arg == "on" then
        Store().on = true
        Start()
        ns.Print("Ladder probe on. Play as normal; it stays on after /reload.")
    elseif arg == "off" then
        Store().on = nil
        Stop()
        ns.Print("Ladder probe off.")
    elseif arg == "clear" then
        local on = Store().on
        YeahNahMateDB.ladderprobe = { on = on }
        ns.Print("Ladder probe answers cleared.")
    elseif arg == "check" then
        P.Check()
        ns.Print("Ladder probe: " .. tostring(Store().check.legacyResult) .. "; " .. tostring(Store().check.statsResult) .. ".")
    else
        for _, x in ipairs(P.List()) do ns.Print((x[2] and "done: " or "to do: ") .. x[1] .. " (" .. tostring(x[3] or "-") .. ")") end
    end
end

ns.Listen("LOGIN", function() if Store().on then Start() end end)
--@end-do-not-package@
