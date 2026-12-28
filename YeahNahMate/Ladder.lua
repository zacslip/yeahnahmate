-- Ladder: friendly competition. This file counts my own scores and shares them; UI/Ladder.lua shows them.
--
-- Counted for each character, on this PC (db.chars[me].ladder):
--   levels    every level finished with the addon on: time played, time AFK, deaths, when.
--   foe       kills worth XP or honor (green to red, never grey): the game's own statistic, past ones too.
--   deaths    the game's statistic, with the death event filling in between.
--   dmg, mend, hurt   damage done, healing done, damage taken: the game's damage meter, read after each
--             fight (its Overall list, and what it grew by since the last look), from 0.41.0 on.
--   flight    time on flight paths, from 0.41.0 on.
--   life      longest time played without dying, from 0.41.0 on.
--   to 60     time played from 1 to 60, AFK counted in for everyone (nobody knows it for those who were 60
--             already), and the day it happened (the Legacy Challenges know it).
-- Single biggest hits can't be had: amounts are hidden, and the game leaves those statistics empty.
-- Time played is the game's own (/played). It includes AFK, so AFK is timed here and taken off. Asking for
-- it prints two lines in chat, so it's asked only when what was saved can't be right any more.
--
-- Messages (on unless Settings > "Share my Ladder scores" is off; character, scores and level times only,
-- never where or what):
--   LAD { ev = version, c = class, l = level, dk, wk = when this day / week ends, s = { scores }, L = "levels", n, h }
--       p = true: L holds only the newest levels; n and h (count and checksum of all) show if one's missing.
--       x = true: not sharing any more. o = author: a copy, only taken when we asked for it.
--   REQ { w = "LAD", h = { checksums } }: one online guildie sends the cards we're behind on.
-- An author logging in is caught up through Sync.lua. Copies carry no right and set nothing off.
local ADDON, ns = ...

local Ladder = {}
ns.Ladder = Ladder

local STAT = { foe = 1198, dead = 60 }
-- "Reach level 60 for the first time on a ...": the Legacy Challenge of each class (read in game 28 Dec 2026).
local MASTER = { DRUID = 61504, HUNTER = 61993, MAGE = 61996, PALADIN = 61999, PRIEST = 62002, ROGUE = 62005,
    SHAMAN = 62008, WARLOCK = 62011, WARRIOR = 61501 }
local COUNTED = { "foe", "dead", "fly", "dmg", "mend", "hurt" }
local METER = { dmg = { "DamageDone", 0 }, mend = { "HealingDone", 2 }, hurt = { "DamageTaken", 7 } }
local ACTIVE = 60               -- fighting or gaining XP this recently isn't AFK, whatever the flag says
local JUMP = 300                -- a statistic can't really rise this much between two looks
local SHORTEST = 10             -- a level "done" in less is two level-ups in one go, not a record
local GAP = 900                 -- scores go out at most this often
local RECENT = 3                -- levels sent along with the scores
local FIRST_ASK, SECOND_ASK, ASK_EVERY, ASK_WINDOW = 70, 300, 1200, 600
local GROUPS, MAX_CARDS = 32, 40
local SUM_MOD = 2147483647
local DAY, WEEK = 86400, 7 * 86400

local function Num(v, max)
    if type(v) ~= "number" or v ~= v or v < 0 or v > (max or 1e12) then return nil end
    return math.floor(v)
end
function Ladder.MaxLevel()
    return Num(ns.Public(GetMaxPlayerLevel and GetMaxPlayerLevel() or nil, "number"), 200) or 60
end
function Ladder.Sharing() return ns.settings.shareLadder ~= false end

---------------------------------------------------------------------------------------------------
-- Days and weeks: named by when they end (the game's own resets), rounded to the hour.

local function Ends(fn, length)
    local now = GetServerTime()
    local left = type(fn) == "function" and Num(ns.Public(fn(), "number"), length) or nil
    if left then return math.floor((now + (left > 0 and left or length)) / 3600 + 0.5) * 3600 end
    return (math.floor(now / length) + 1) * length
end
function Ladder.DayEnds() return Ends(C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset, DAY) end
function Ladder.WeekEnds() return Ends(C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset, WEEK) end
local function SameEnd(a, b) return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= 7200 end
-- When today (1) or this week (2) began; 0 for all time (3).
function Ladder.Since(per)
    if per == 1 then return Ladder.DayEnds() - DAY elseif per == 2 then return Ladder.WeekEnds() - WEEK end
    return 0
end

---------------------------------------------------------------------------------------------------
-- My own scores

local me                        -- db.chars[me].ladder, once logged in
local playedAt                  -- GetTime() that me.total and me.level were right at
local first = true              -- the first look at the statistics this session
local rolled = {}               -- a new day / week since I last played
local evs = {}                  -- counted from events, on top of the statistic
local lastActive = -1000
local lastTick, flying, deadNow
local changed = false           -- something to send

local function Mine()
    if me then return me end
    if not ns.me or not ns.db then return nil end
    ns.db.chars = ns.db.chars or {}
    local c = ns.db.chars[ns.me]
    if type(c) ~= "table" then c = {}; ns.db.chars[ns.me] = c end
    if type(c.ladder) ~= "table" then c.ladder = {} end
    me = c.ladder
    me.levels = me.levels or {}
    me.tot, me.day, me.week = me.tot or {}, me.day or {}, me.week or {}
    me.seen = me.seen or {}     -- statistics looked at before
    me.life = me.life or { cur = 0, best = 0 }
    return me
end
Ladder.Mine = Mine

local function MyLevel() return Num(ns.Public(UnitLevel("player"), "number"), 200) end
local function MyXP() return Num(ns.Public(UnitXP and UnitXP("player") or nil, "number")) end

-- One of the game's statistics ("5521", "--" for none), or nil when it can't be read.
local function Stat(id)
    if type(GetStatistic) ~= "function" then return nil end
    local ok, v = pcall(GetStatistic, id)
    v = ok and ns.Public(v) or nil
    if type(v) == "number" then return Num(v) end
    if type(v) ~= "string" then return nil end
    if v == "--" then return 0 end
    local digits = v:gsub("[,%. ]", ""):match("^%d+")
    return digits and Num(tonumber(digits)) or nil
end

-- A new day or week: what I have now is where it starts.
local function Roll()
    local d, w = Ladder.DayEnds(), Ladder.WeekEnds()
    if not SameEnd(me.dk, d) then
        me.dk = d
        if first then rolled.day = true end
        for _, k in ipairs(COUNTED) do me.day[k] = me.tot[k] or 0 end
    end
    if not SameEnd(me.wk, w) then
        me.wk = w
        if first then rolled.week = true end
        for _, k in ipairs(COUNTED) do me.week[k] = me.tot[k] or 0 end
    end
end

local function Raise(k, to)
    local old = me.tot[k] or 0
    if to > old then me.tot[k] = to; changed = true end
end

-- The statistic knows everything, from before the addon too. What it holds more at log-in happened since
-- I last played: it's today's (or this week's) only if that was still today (or this week).
local function ReadStats()
    for _, k in ipairs({ "foe", "dead" }) do
        local r = Stat(STAT[k])
        local old = me.tot[k] or 0
        if r and r > 0 then
            if first or r - old > JUMP then
                if r > old then
                    if k == "dead" then me.life.cur = 0 end         -- died without the addon watching
                    local late = not first or not me.seen[k]
                    if late or rolled.day then me.day[k] = (me.day[k] or 0) + r - old end
                    if late or rolled.week then me.week[k] = (me.week[k] or 0) + r - old end
                    me.tot[k] = r
                    changed = true
                end
                evs[k] = math.max(evs[k] or 0, r)
            else
                Raise(k, r)
                evs[k] = math.max(evs[k] or 0, r)
            end
        end
        if r then me.seen[k] = true end
    end
    first = false
end

-- The damage meter's Overall list only grows until it's reset, so what it grew by is what I did. Hidden in
-- a fight: read after it.
local meterDue = false
local function ReadMeter()
    if InCombatLockdown and InCombatLockdown() then return end
    meterDue = false
    local dm = C_DamageMeter
    if type(dm) ~= "table" or type(dm.GetCombatSessionFromType) ~= "function" then return end
    local now, any = {}, false
    for k, kind in pairs(METER) do
        local e = Enum and Enum.DamageMeterType
        local ok, r = pcall(dm.GetCombatSessionFromType, 0, type(e) == "table" and e[kind[1]] or kind[2])
        local rows = ok and type(r) == "table" and r.combatSources
        if type(rows) ~= "table" or ns.IsSecret(rows) then return end
        now[k] = 0
        for _, row in ipairs(rows) do
            -- Whose row it is can be hidden too. Taking that for "not on the list" would look like a meter
            -- reset, and count everything in it again.
            if type(row) == "table" and ns.IsSecret(row.isLocalPlayer) then return end
            if type(row) == "table" and ns.IsTrue(row.isLocalPlayer) then
                local n = Num(ns.Public(row.totalAmount, "number"))
                if not n then return end                -- still hidden: next time
                now[k], any = now[k] + n, true
            end
        end
    end
    local old = me.meter
    me.meter = now
    -- The first look ever is where it starts.
    if not old then return end
    local reset = not any
    for k in pairs(METER) do if now[k] < (old[k] or 0) then reset = true end end
    for k in pairs(METER) do
        local more = now[k] - (reset and 0 or old[k] or 0)
        if more > 0 then me.tot[k] = (me.tot[k] or 0) + more; changed = true end
    end
end
ns.OnEvent("PLAYER_REGEN_ENABLED", function()
    meterDue = true
    C_Timer.After(3, function() if meterDue and Mine() and me.lv and not first then ns.Safe(ReadMeter) end end)
end)
local function CountOne(k)
    if not Mine() then return end
    evs[k] = math.max(evs[k] or 0, me.tot[k] or 0) + 1
    Raise(k, evs[k])
end

-- Time played now: all of it, and at this level (nil until the game has told us).
local function Played()
    if not me or not playedAt then return nil end
    local gone = GetTime() - playedAt
    return me.total and me.total + gone, me.level and me.level + gone
end
-- Keep the saved numbers right up to now, so a /reload or log-out carries on from here.
local function Stamp()
    if not playedAt then return end
    me.total, me.level = Played()
    playedAt = GetTime()
    me.xp = MyXP()
end

local function ResetLevel(level, part)
    me.lv, me.k, me.d = level, 0, 0
    me.part = part or nil       -- its AFK and deaths are only known from here on
end

-- 60 already, or just now: time played up to then, AFK and all, so it's the same for everyone.
local function To60(at)
    local total, level = Played()
    if me.to or not total or not level or me.lv ~= Ladder.MaxLevel() then return end
    me.to = { t = math.max(0, math.floor(total - level)), at = at }
    changed = true
end
-- The day I hit 60, from the Legacy Challenge (kept only for this account's first of the class).
local function DateOf60()
    if not me.to or me.to.at then return end
    local _, class = UnitClass("player")
    local id = MASTER[ns.Public(class, "string") or ""]
    if not id or type(GetAchievementInfo) ~= "function" then return end
    local r = { pcall(GetAchievementInfo, id) }
    if not r[1] or not ns.IsTrue(r[5]) or not ns.IsTrue(r[14]) then return end
    local m, d, y = Num(ns.Public(r[6], "number"), 12), Num(ns.Public(r[7], "number"), 31), Num(ns.Public(r[8], "number"), 3000)
    if not m or not d or not y or m < 1 or d < 1 then return end
    if y < 100 then y = y + 2000 end
    me.to.at = time({ year = y, month = m, day = d, hour = 12 })
    changed = true
end

local sendSoon
local function LevelUp(new)
    new = Num(ns.Public(new, "number"), 200) or MyLevel()
    if not Mine() or not new or new == me.lv then return end
    local old, _, level = me.lv, Played()
    if old and new > old and level and level >= SHORTEST then
        me.levels[old] = { t = math.max(1, math.floor(level - me.k)), k = math.floor(me.k), d = me.d, at = GetServerTime(),
            p = me.part }
    end
    ResetLevel(new)
    -- The clock at this level starts again, known even if the game never answered.
    local total = Played()
    me.total, me.level, playedAt = total, 0, GetTime()
    me.xp = MyXP()
    To60(GetServerTime())
    changed = true
    sendSoon()
    ns.Fire("LADDER")
end

local function Tick()
    if not Mine() or not me.lv then return end
    local now = GetTime()
    local dt = math.min(10, now - (lastTick or now))
    lastTick = now
    if dt <= 0 then return end
    if InCombatLockdown and InCombatLockdown() then lastActive = now end
    local afk = UnitIsAFK and ns.IsTrue(UnitIsAFK("player")) and now - lastActive > ACTIVE
    if afk then
        me.k = me.k + dt
    elseif not deadNow then
        me.life.cur = me.life.cur + dt
        if me.life.cur > me.life.best then me.life.best = me.life.cur; changed = true end
    end
    if deadNow and UnitIsDeadOrGhost and ns.Public(UnitIsDeadOrGhost("player"), "boolean") == false then deadNow = nil end
    if UnitOnTaxi and ns.IsTrue(UnitOnTaxi("player")) then
        me.tot.fly = (me.tot.fly or 0) + dt
        flying, changed = true, true
    elseif flying then
        flying = nil
        ns.Fire("LADDER")
    end
    if not first then Roll() end                    -- the first one waits for the game's reset times (LOGIN)
    Stamp()
end

ns.OnEvent("PLAYER_LEVEL_UP", function(level) LevelUp(level) end)
ns.OnEvent("PLAYER_XP_UPDATE", function(unit) if unit == nil or not ns.IsSecret(unit) and unit == "player" then lastActive = GetTime() end end)
ns.OnEvent("PLAYER_DEAD", function()
    if not Mine() or deadNow or not me.lv then return end
    if UnitIsFeignDeath and ns.IsTrue(UnitIsFeignDeath("player")) then return end
    deadNow = true
    me.d = me.d + 1
    me.life.cur = 0
    CountOne("dead")
    ns.Fire("LADDER")
end)
ns.OnEvent("TIME_PLAYED_MSG", function(total, level)
    total, level = Num(ns.Public(total, "number")), Num(ns.Public(level, "number"))
    if not Mine() or not total or not level then return end
    me.total, me.level, playedAt = total, level, GetTime()
    To60()
    DateOf60()
end)
ns.OnEvent("PLAYER_LOGOUT", function() if me and me.lv then Stamp() end end)

ns.Listen("LOGIN", function()
    if not Mine() then return end
    local level, xp = MyLevel(), MyXP()
    -- Saved time played still fits: same level, same XP. Otherwise I played without the addon (or it's new here).
    if me.total and me.level and me.lv == level and me.xp == xp then playedAt = GetTime() end
    if me.lv ~= level then ResetLevel(level, not (level == 1 and xp == 0)) elseif not playedAt then me.part = true end
    lastTick = GetTime()
    if UnitIsDeadOrGhost and ns.IsTrue(UnitIsDeadOrGhost("player")) then deadNow = true end     -- a /reload while dead
    -- Another addon may ask for time played at log-in: then we don't have to.
    C_Timer.After(10, function()
        ns.Safe(function()
            Roll()
            ReadStats()
            ReadMeter()
            if not playedAt and type(RequestTimePlayed) == "function" then RequestTimePlayed() end
            To60()
            DateOf60()
            ns.Fire("LADDER")
        end)
    end)
    C_Timer.NewTicker(1, function() ns.Safe(Tick) end)
    C_Timer.NewTicker(10, function() if not first then ns.Safe(ReadStats); if meterDue then ns.Safe(ReadMeter) end end end)
end)

-- The level I'm on, so far: level, time playing, AFK, deaths (time nil until the game has told us).
function Ladder.Now()
    if not Mine() or not me.lv or me.lv >= Ladder.MaxLevel() then return nil end
    local _, level = Played()
    return { l = me.lv, t = level and math.max(0, math.floor(level - me.k)), k = math.floor(me.k), d = me.d }
end

---------------------------------------------------------------------------------------------------
-- Cards: what goes to the guild and what's kept of everyone.

-- Levels as text: "33,a1b,2c,0,tm3k2;..." = level, played, AFK, deaths, when (minutes), in base 36.
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function B36(n)
    local s = ""
    repeat
        local r = n % 36
        s = DIGITS:sub(r + 1, r + 1) .. s
        n = (n - r) / 36
    until n == 0
    return s
end
local function Pack(levels, newest)
    local list = {}
    for l in pairs(levels) do list[#list + 1] = l end
    table.sort(list, function(a, b) return a > b end)
    local out = {}
    for i = 1, math.min(#list, newest or #list) do
        local x = levels[list[i]]
        out[i] = table.concat({ B36(list[i]), B36(x.t), B36(x.k), B36(x.d), B36(math.floor(x.at / 60)) }, ",")
    end
    return table.concat(out, ";")
end
Ladder.Pack = Pack
local function Unpack(text)
    local levels = {}
    if type(text) ~= "string" or #text > 6000 then return levels end
    local max, newest = Ladder.MaxLevel(), GetServerTime() + 600
    for l, t, k, d, m in text:gmatch("(%w+),(%w+),(%w+),(%w+),(%w+)") do
        l, t, k, d, m = tonumber(l, 36), tonumber(t, 36), tonumber(k, 36), tonumber(d, 36), tonumber(m, 36)
        if l and l >= 1 and l < max and Num(t, 1e8) and t >= 1 and Num(k, 1e8) and Num(d, 1e5) and m and m * 60 <= newest then
            levels[l] = { t = t, k = k, d = d, at = m * 60 }
        end
    end
    return levels
end
Ladder.Unpack = Unpack
-- How many levels, and a checksum of them.
local function Sum(levels)
    local n, h = 0, 0
    for l, x in pairs(levels) do
        n = n + 1
        h = (h + l * 7919 + x.t * 31 + x.k * 17 + x.d * 13 + math.floor(x.at / 60)) % SUM_MOD
    end
    return n, h
end

-- The scores: all time, today (d) and this week (w) of each counted thing, and the records.
local SCORES = { "foe", "foed", "foew", "dead", "deadd", "deadw", "fly", "flyd", "flyw", "dmg", "dmgd", "dmgw", "mend", "mendd", "mendw",
    "hurt", "hurtd", "hurtw", "life", "to", "toat" }
local function MyScores()
    local s = {}
    for _, k in ipairs(COUNTED) do
        local t = me.tot[k] or 0
        s[k], s[k .. "d"], s[k .. "w"] = math.floor(t), math.floor(math.max(0, t - (me.day[k] or 0))), math.floor(math.max(0, t - (me.week[k] or 0)))
    end
    s.life = math.floor(me.life.best)
    if me.to then s.to, s.toat = me.to.t, me.to.at end
    return s
end
local function CleanScores(raw)
    local s = {}
    if type(raw) ~= "table" then return s end
    for _, k in ipairs(SCORES) do s[k] = Num(raw[k], k == "toat" and GetServerTime() + 86400 or 1e12) end
    return s
end

local function Store()
    local g = ns.GuildData()
    if not g then return nil end
    if type(g.ladder) ~= "table" then g.ladder = {} end
    return g.ladder
end
Ladder.Store = Store

local function Message(card, newest)
    if card.x then return { t = "LAD", ev = card.v, x = true } end
    local n, h = Sum(card.L)
    return { t = "LAD", ev = card.v, c = card.c, l = card.l, dk = card.dk, wk = card.wk, s = card.s,
        L = Pack(card.L, newest), p = newest and n > newest or nil, n = n, h = h }
end

-- My card as it is now, with a new version.
local function Snapshot()
    local store = Store()
    if not store or not Mine() or not me.lv then return nil end
    local old = store[ns.me]
    local v = math.max(GetServerTime(), old and (old.v or 0) + 1 or 0)
    if not Ladder.Sharing() then
        if not old then return nil end
        store[ns.me] = { v = v, x = true, direct = true }
        return store[ns.me]
    end
    local _, class = UnitClass("player")
    store[ns.me] = { v = v, direct = true, c = ns.Public(class, "string"), l = me.lv, dk = me.dk, wk = me.wk, s = MyScores(),
        L = Unpack(Pack(me.levels)) }
    return store[ns.me]
end

local lastSent, ready, soonTimer = -1000, false, nil
local function Send()
    if not ready or not changed or not IsInGuild() or ns.Comm.OthersOnline() == 0 then return end
    local store = Store()
    if not store then return end
    if not Ladder.Sharing() and (not store[ns.me] or store[ns.me].x) then changed = false return end
    local card = Snapshot()
    if not card then return end
    changed, lastSent = false, GetTime()
    ns.Comm.Send(Message(card, RECENT), "GUILD", nil, "BULK")
end
sendSoon = function()
    if soonTimer then return end
    soonTimer = C_Timer.NewTimer(5, function() soonTimer = nil; ns.Safe(Send) end)
end
function Ladder.SetSharing(on)
    ns.settings.shareLadder = on and true or false
    changed = true
    sendSoon()
    ns.Fire("LADDER")
end

ns.Listen("LOGIN", function()
    C_Timer.After(30, function()
        ready = true
        -- Sharing was switched while I was on another character: this one's card follows.
        local card = (Store() or {})[ns.me]
        if card and (card.x == true) == Ladder.Sharing() then changed = true end
    end)
    C_Timer.NewTicker(30, function() if GetTime() - lastSent >= GAP then ns.Safe(Send) end end)
end)

-- Missing a level of theirs: ask the author for the whole card, after a random wait (Sync.lua answers
-- three or more askers with one guild message).
local checking = {}
local function Short(name)
    local card = (Store() or {})[name]
    if not card or card.x or not card.n then return false end
    local n, h = Sum(card.L)
    return n ~= card.n or h ~= card.h
end
local function CheckWhole(name)
    if checking[name] or not Short(name) then return end
    checking[name] = true
    C_Timer.After(5 + math.random() * 30, function()
        checking[name] = nil
        local m = ns.Guild.Get(name)
        if Short(name) and m and m.online then ns.Comm.Send({ t = "REQ", w = "SYNC", k = { "ladder" } }, "WHISPER", name) end
    end)
end

local asked, answered, knows = {}, {}, {}
ns.Comm.On("LAD", function(msg, from, channel, isSelf)
    local store = Store()
    if isSelf or not store then return end
    local author, direct = from, msg.o == nil
    if not direct then
        if channel ~= "WHISPER" or not asked[from] or GetTime() - asked[from] > ASK_WINDOW then
            ns.Log("dropped: a Ladder copy from " .. from .. " that we didn't ask for")
            return
        end
        asked[from] = GetTime()
        author = type(msg.o) == "string" and ns.Key(msg.o) or nil
    end
    if not author or author == ns.me or not ns.Guild.IsMember(author) or ns.Future(msg.ev, not direct) then return end
    local old = store[author]
    -- The whole of a card I hold only a part of.
    local same = old and old.v == msg.ev and not msg.p and not msg.x and (direct or Short(author))
    if not same and not ns.Newer(old and old.v, old and old.direct, msg.ev, direct) then return end
    if msg.x == true then
        store[author] = { v = msg.ev, x = true, direct = direct or nil }
    else
        local levels = Unpack(msg.L)
        if msg.p == true and old and old.L then
            for l, x in pairs(old.L) do if not levels[l] then levels[l] = x end end
        end
        store[author] = { v = msg.ev, direct = direct or nil, c = type(msg.c) == "string" and RAID_CLASS_COLORS[msg.c] and msg.c or nil,
            l = Num(msg.l, 200), dk = Num(msg.dk, 1e11), wk = Num(msg.wk, 1e11), s = CleanScores(msg.s), L = levels,
            n = Num(msg.n, 200), h = Num(msg.h, SUM_MOD) }
        if direct then CheckWhole(author) end
    end
    ns.Fire("LADDER")
end)

ns.Sync.Register("ladder", function(author)
    local card = (Store() or {})[author]
    return card and card.v and { card.v } or {}
end, function()
    local card = (Store() or {})[ns.me]
    return card and { Message(card) } or {}
end)

-- Copies: the cards of guildies who are offline come from whoever's online.
local function Group(name)
    local n = 0
    for i = 1, #name do n = (n * 31 + name:byte(i)) % 1000003 end
    return n % GROUPS + 1, n
end
local function Sums()
    local h = {}
    for i = 1, GROUPS do h[i] = 0 end
    for name, card in pairs(Store() or {}) do
        if type(card.v) == "number" and ns.Guild.IsMember(name) and not Short(name) then
            local g, n = Group(name)
            h[g] = (h[g] + (card.v % SUM_MOD) * (n % 1009 + 1)) % SUM_MOD
        end
    end
    return h
end
function Ladder.Ask(peer)
    asked[peer] = GetTime()
    ns.Comm.Send({ t = "REQ", w = "LAD", h = Sums() }, "WHISPER", peer)
end
ns.Comm.On("REQ", function(msg, from, channel, isSelf)
    if msg.w ~= "LAD" or isSelf or channel ~= "WHISPER" or type(msg.h) ~= "table" or not Store() then return end
    if answered[from] and GetTime() - answered[from] < 60 then return end
    answered[from] = GetTime()
    local sums, names = Sums(), {}
    for name, card in pairs(Store()) do
        if name ~= from and type(card.v) == "number" and ns.Guild.IsMember(name) and msg.h[Group(name)] ~= sums[Group(name)] and not Short(name) then
            names[#names + 1] = name
        end
    end
    -- A few at a time, picked at random: the next ask brings the rest.
    for i = 1, math.min(#names, MAX_CARDS) do
        local j = math.random(i, #names)
        names[i], names[j] = names[j], names[i]
        local m = Message(Store()[names[i]])
        if names[i] ~= ns.me then m.o = names[i] end
        ns.Comm.Send(m, "WHISPER", from, "BULK")
    end
end)
ns.Listen("HI_OUT", function(msg) msg.ld = 1 end)
ns.Listen("HI_IN", function(msg, from) knows[from] = msg.ld == 1 or nil end)
local function AskSomeone()
    local peers = {}
    for name in pairs(knows) do
        local m = ns.Guild.Get(name)
        if name ~= ns.me and m and m.online and not (ns.Sim and ns.Sim.IsFake(name)) then peers[#peers + 1] = name end
    end
    if #peers > 0 then Ladder.Ask(peers[math.random(#peers)]) end
end
-- Guildies who left: their cards go.
local function Tidy()
    if #ns.Guild.list == 0 then return end
    for name in pairs(Store() or {}) do
        if name ~= ns.me and not ns.Guild.IsMember(name) then Store()[name] = nil end
    end
end
ns.Listen("LOGIN", function()
    C_Timer.After(FIRST_ASK, function() ns.Safe(AskSomeone); ns.Safe(Tidy) end)
    C_Timer.After(SECOND_ASK, function() ns.Safe(AskSomeone) end)
    C_Timer.NewTicker(ASK_EVERY, function() ns.Safe(AskSomeone) end)
end)

---------------------------------------------------------------------------------------------------
-- Reading it all, for the page.

local everyone, byLevel         -- made when asked for, thrown away when something changes
ns.Listen("LADDER", function() everyone, byLevel = nil, nil end)
ns.Listen("ROSTER", function() everyone, byLevel = nil, nil end)

Ladder.fakes = {}               -- /ynm dev ladderfake: name -> card, in memory only

-- Everyone with a card: { name, c = class, l = level, L = levels, s = scores, dk, wk }. Me always, from
-- my own counting, shared or not.
function Ladder.Everyone()
    if everyone then return everyone end
    everyone = {}
    local function Add(name, card)
        local m = ns.Guild.Get(name)
        if card.x or (name ~= ns.me and not m) or (m and ns.Sim and ns.Sim.Hides and ns.Sim.Hides(m)) then return end
        everyone[#everyone + 1] = { name = name, c = card.c or m and m.class, l = card.l or m and m.level, L = card.L or {}, s = card.s or {},
            dk = card.dk, wk = card.wk }
    end
    if Mine() and me.lv then
        local _, class = UnitClass("player")
        Add(ns.me, { c = ns.Public(class, "string"), l = me.lv, L = me.levels, s = MyScores(), dk = me.dk, wk = me.wk })
    end
    for name, card in pairs(Store() or {}) do if name ~= ns.me then Add(name, card) end end
    for name, card in pairs(Ladder.fakes) do if ns.Sim and ns.Sim.IsFake(name) then Add(name, card) end end
    return everyone
end
function Ladder.Fresh() everyone, byLevel = nil, nil end        -- the page asks: my own scores move all the time
function Ladder.Get(name)
    for _, p in ipairs(Ladder.Everyone()) do if p.name == name then return p end end
end

-- Everyone who has finished a level, fastest first: { { p, t, k, d, at }, ... }.
function Ladder.Level(l)
    if not byLevel then
        byLevel = {}
        for _, p in ipairs(Ladder.Everyone()) do
            for lv, x in pairs(p.L) do
                byLevel[lv] = byLevel[lv] or {}
                table.insert(byLevel[lv], { p = p, t = x.t, k = x.k, d = x.d, at = x.at })
            end
        end
        for _, list in pairs(byLevel) do
            table.sort(list, function(a, b) if a.t ~= b.t then return a.t < b.t end return a.at < b.at end)
        end
    end
    return byLevel[l] or {}
end

-- A guildie's score: key = foe, dead, fly, dmg, mend, hurt (per = 1 today, 2 this week, 3 all time), life.
function Ladder.Score(p, key, per)
    if per == 1 and p.s[key .. "d"] then return SameEnd(p.dk, Ladder.DayEnds()) and p.s[key .. "d"] or 0 end
    if per == 2 and p.s[key .. "w"] then return SameEnd(p.wk, Ladder.WeekEnds()) and p.s[key .. "w"] or 0 end
    return p.s[key] or 0
end
-- A board, best first: { { p, n }, ... } without the zeros.
function Ladder.Board(key, per)
    local list = {}
    for _, p in ipairs(Ladder.Everyone()) do
        local n = Ladder.Score(p, key, per)
        if n > 0 then list[#list + 1] = { p = p, n = n } end
    end
    table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.p.name < b.p.name end)
    return list
end
-- Fastest to 60, least time first.
function Ladder.To60()
    local list = {}
    for _, p in ipairs(Ladder.Everyone()) do
        if (p.s.to or 0) > 0 then list[#list + 1] = { p = p, n = p.s.to, at = p.s.toat } end
    end
    table.sort(list, function(a, b) if a.n ~= b.n then return a.n < b.n end return a.p.name < b.p.name end)
    return list
end

--@do-not-package@
-- /ynm dev ladderfake: made-up scores for the fake guildies (sim), on this screen only. Again = gone.
ns.devCommands.ladderfake = function()
    if next(Ladder.fakes) then
        Ladder.fakes = {}
        ns.Fire("LADDER")
        ns.Print("Fake Ladder scores gone.")
        return
    end
    local n = 0
    for _, m in ipairs(ns.Guild.list) do
        if m.sim then
            n = n + 1
            local top = n <= 4 and Ladder.MaxLevel() or (m.level or 20)
            local speed, L, at, t, afk = 0.8 + math.random() * 0.4, {}, GetServerTime() - math.random(1, 9) * 3600, 0, 0
            for l = top - 1, 1, -1 do
                local x = { t = math.floor((6 + 2.1 * l ^ 1.32) * 60 * speed * (0.75 + math.random() * 0.5)),
                    k = math.random() < 0.45 and math.random(60, 2400) or 0, d = math.random() < 0.3 and math.random(1, 2) or 0, at = at }
                L[l], at, t, afk = x, at - (x.t + x.k) * 5, t + x.t, afk + x.k
            end
            local s = { life = math.random(5, 60) * 1800 }
            for k, top1 in pairs({ foe = 400, dead = 4, fly = 3000, dmg = 90000, mend = m.class == "PRIEST" and 80000 or 4000, hurt = 40000 }) do
                s[k .. "d"] = math.random(0, top1); s[k .. "w"] = s[k .. "d"] + math.random(0, top1 * 4); s[k] = s[k .. "w"] + math.random(0, top1 * 20)
            end
            if n <= 4 then
                s.to, s.toat = t + afk, GetServerTime() - n * 3 * DAY
            end
            Ladder.fakes[m.name] = { c = m.class, l = top, L = L, s = s, dk = Ladder.DayEnds(), wk = Ladder.WeekEnds() }
        end
    end
    ns.Fire("LADDER")
    ns.Print(n > 0 and ("Fake Ladder scores for " .. n .. " fake guildies (only on this screen).") or "Turn the fake guildies on first (/ynm dev sim on).")
end
--@end-do-not-package@
