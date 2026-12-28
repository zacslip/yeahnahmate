-- The Ladder: what's counted (levels, AFK, deaths, kills, flights, days and weeks), that a /reload loses
-- nothing, hidden values, what goes to the guild, catching up, the Settings switch, and the page.
YeahNahMateDB = nil
FAKE.roster = {
    { "Ned Jones", "Guild Master", 0, 22, "Shaman", "The Barrens", "", "", true, 0, "SHAMAN", 0, 0, false, false, 3, "Player-6797-0000NED1" },
    { "Bluey Heeler", "Member", 3, 20, "x", "Durotar", "", "", true, 0, "WARRIOR" },
    { "Bandit Heeler", "Member", 3, 20, "x", "Durotar", "", "", true, 0, "MAGE" },
    { "Muffin Heeler", "Member", 3, 60, "x", "Durotar", "", "", false, 0, "PRIEST" },
}
local level, xp, afk, taxi, asks = 10, 500, false, false, 0
local stats = { [1198] = "5521", [60] = "14", [193] = "--", [189] = "--" }
-- The meter: my row and a guildie's bigger one.
local meter = { [0] = 1000, [2] = 0, [7] = 200 }
C_DamageMeter = { GetCombatSessionFromType = function(what, kind)
    return { combatSources = what == 0 and { { totalAmount = 88888, classFilename = "MAGE" }, { totalAmount = meter[kind], isLocalPlayer = true } } or {} }
end }
local dayLeft, weekLeft = 36000, 200000
local day0 = GetServerTime()
UnitLevel = function() return level end
UnitXP = function() return xp end
UnitIsAFK = function() return afk end
UnitOnTaxi = function() return taxi end
UnitIsDeadOrGhost = function() return false end
UnitGUID = function(u) if u == "player" then return "Player-1-ME" elseif u == "pet" then return "Pet-0-1" end end
GetMaxPlayerLevel = function() return 60 end
GetStatistic = function(id) return stats[id] or "--" end
RequestTimePlayed = function() asks = asks + 1 end
C_DateAndTime = C_DateAndTime or {}
C_DateAndTime.GetSecondsUntilDailyReset = function() return (dayLeft - (GetServerTime() - day0)) % 86400 end
C_DateAndTime.GetSecondsUntilWeeklyReset = function() return (weekLeft - (GetServerTime() - day0)) % (7 * 86400) end

local ns = LoadAddon("YeahNahMate", "YeahNahMate")
local Ser = LibStub("AceSerializer-3.0")
local LD = ns.Ladder
local sent = {}
ns.Listen("SENT", function(msg, channel, target)
    if msg.t == "LAD" or (msg.t == "REQ" and (msg.w == "LAD" or msg.w == "SYNC")) then sent[#sent + 1] = { msg, channel, target } end
end)
local function From(who, msg, channel)
    msg.v = 1
    INJECT("YNM", Ser:Serialize(msg), channel or "GUILD", who)
    Tick(0.5)
end
local function LastTo(channel) for i = #sent, 1, -1 do if sent[i][2] == channel and sent[i][1].t == "LAD" then return sent[i][1] end end end
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
Tick(12)
local me = LD.Mine()
local SECRET = SecretInfo({ x = "hidden" }, { "x" }).x

-- Time played, asked once.
check(asks == 1, "asks the game for time played once at log-in")
check(LD.Now().t == nil, "time on this level isn't known until the game answers")
FireEvent("TIME_PLAYED_MSG", 100000, 3000)
check(LD.Now().t == 3000, "then it is")
check(me.tot.foe == 5521 and me.tot.dead == 14, "kills and deaths from before the addon count for all time")
local mine = LD.Get(ns.me)
check(LD.Score(mine, "foe", 3) == 5521 and LD.Score(mine, "foe", 1) == 0 and LD.Score(mine, "foe", 2) == 0, "but not for today or this week")

-- AFK, not while fighting or gaining XP.
afk = true
FireEvent("PLAYER_XP_UPDATE", "player")
Tick(50)
check(LD.Now().k == 0, "just gained XP: not AFK, whatever the flag says")
Tick(110)
local k = LD.Now().k
check(k >= 95 and k <= 101, "after a minute without, it counts (" .. k .. " s)")
FAKE.combat = true; Tick(10); FAKE.combat = false
check(LD.Now().k - k <= 1, "not in a fight")
afk = SECRET; Tick(5)
check(LD.Now().k - k <= 1, "a hidden AFK flag counts as here")
afk = false
FireEvent("PLAYER_XP_UPDATE", SECRET)

-- Kills (the statistic: only those worth XP or honor) and deaths.
stats[1198] = "5523"; Tick(11)
LD.Fresh()
check(me.tot.foe == 5523 and LD.Score(LD.Get(ns.me), "foe", 1) == 2, "two more kills count for today")
FireEvent("PARTY_KILL", "Player-1-ME", "Creature-1"); Tick(11)
check(me.tot.foe == 5523, "a grey kill (the statistic doesn't move) doesn't count")
stats[1198] = "5,530"; Tick(11)
check(me.tot.foe == 5530, "a number with a comma")
stats[1198] = SECRET; Tick(11)
check(me.tot.foe == 5530, "a hidden statistic is left alone")
stats[1198] = "5530"

-- Damage, healing, taken: what the meter's Overall list grew by.
local function Fight(d, h, t) meter[0], meter[2], meter[7] = d, h, t; FireEvent("PLAYER_REGEN_ENABLED"); Tick(4) end
check(not me.tot.dmg, "what the meter held before the addon isn't counted")
Fight(1500, 40, 300)
check(me.tot.dmg == 500 and me.tot.mend == 40 and me.tot.hurt == 100, "a fight: only what it added")
FAKE.combat = true; Fight(9999, 40, 300); FAKE.combat = false
check(me.tot.dmg == 500, "never read in a fight")
Fight(SECRET, 40, 300)
check(me.tot.dmg == 500, "a hidden number is left alone")
Fight(2000, 90, 300)
check(me.tot.dmg == 1000 and me.tot.mend == 90, "and caught up after")
Fight(700, 0, 50)
check(me.tot.dmg == 1700 and me.tot.mend == 90 and me.tot.hurt == 150, "a meter reset starts again from nothing, the total stays")
Tick(20)
check(me.tot.dmg == 1700, "nothing counted twice")
local plain, hidden = C_DamageMeter.GetCombatSessionFromType, SecretInfo({ m = true }, { "m" }).m
C_DamageMeter.GetCombatSessionFromType = function() return { combatSources = { { totalAmount = 700, isLocalPlayer = hidden } } } end
Fight(700, 0, 50)
C_DamageMeter.GetCombatSessionFromType = plain
Fight(700, 0, 50)
check(me.tot.dmg == 1700 and me.tot.hurt == 150, "whose row it is hidden: not a reset, nothing counted twice")
Tick(100)
local run = me.life.cur
check(run > 200, "time without dying runs")
FireEvent("PLAYER_DEAD")
check(me.d == 1 and me.tot.dead == 15 and me.life.cur < 1 and me.life.best >= run, "a death: counted, the run starts again, the best stays")
stats[60] = "15"; Tick(11)
check(me.tot.dead == 15, "one death, not two")

-- A flight.
taxi = true; Tick(60); taxi = false; Tick(2)
check(math.abs(me.tot.fly - 60) <= 1.5, "a minute in the air")

-- A level.
local _, t0 = nil, LD.Now()
level, xp = 11, 0
FireEvent("PLAYER_LEVEL_UP", 11)
local x = me.levels[10]
check(x and math.abs(x.t - t0.t) <= 1 and x.k == t0.k and x.d == 1 and x.p, "level 10 done: time without AFK, AFK, one death, partly seen")
check(LD.Now().l == 11 and LD.Now().t <= 1 and LD.Now().k == 0 and LD.Now().d == 0, "level 11 starts from nothing")
Tick(1)
level = 12; FireEvent("PLAYER_LEVEL_UP", 12)
check(me.levels[11] == nil, "a level done in a second (two at once) isn't a record")
FireEvent("PLAYER_LEVEL_UP", SECRET)
check(me.lv == 12, "a hidden level changes nothing")

-- Sent to the guild: the new level soon, the rest at most every 15 minutes.
From("Bluey Heeler", { t = "HI", ver = "0.41.0", ld = 1 })
Tick(40)
local m = LastTo("GUILD")
check(m and m.n == 1 and LD.Unpack(m.L)[10].t == x.t and m.s.foe == 5530 and m.s.dmg == 1700 and m.s.dead == 15 and m.l == 12, "my scores went to the guild")
local allowed = { t = 1, v = 1, ev = 1, c = 1, l = 1, dk = 1, wk = 1, s = 1, L = 1, p = 1, n = 1, h = 1 }
local extra
for key in pairs(m or {}) do if not allowed[key] then extra = key end end
for _, key in ipairs({ "foe", "foed", "foew", "dmg", "dmgd", "dmgw", "mend", "mendd", "mendw", "hurt", "hurtd", "hurtw", "dead", "deadd", "deadw", "fly", "flyd", "flyw", "life", "to", "toat" }) do allowed["s." .. key] = true end
for key, v in pairs(m and m.s or {}) do if not allowed["s." .. key] or type(v) == "table" or type(v) == "string" then extra = "s." .. key end end
check(not extra, "nothing else in it (" .. tostring(extra) .. ")")
local function Out() local c = 0; for _, e in ipairs(sent) do if e[1].t == "LAD" and e[2] == "GUILD" then c = c + 1 end end return c end
local n = Out()
for i = 1, 5 do stats[1198] = tostring(5530 + i); Tick(60, 1) end
check(Out() == n, "more kills wait")
Tick(900, 1)
check(Out() == n + 1, "and go out once, later")

-- Receiving. Bluey has 3 levels; the message holds the newest of them.
local now = GetServerTime()
local L3 = { [10] = { t = 600, k = 60, d = 0, at = now - 200 }, [11] = { t = 700, k = 0, d = 2, at = now - 100 }, [12] = { t = 800, k = 0, d = 0, at = now - 60 } }
local function Card(ev, levels, newest)
    local c, h = 0, 0
    for l, y in pairs(levels) do c = c + 1; h = (h + l * 7919 + y.t * 31 + y.k * 17 + y.d * 13 + math.floor(y.at / 60)) % 2147483647 end
    return { t = "LAD", ev = ev, c = "WARRIOR", l = 20, dk = LD.DayEnds(), wk = LD.WeekEnds(), s = { foe = 90, foed = 9, foew = 50, dead = 3, life = 7200 },
        L = LD.Pack(levels, newest), p = newest and true or nil, n = c, h = h }
end
From("Bluey Heeler", Card(now, L3, 1))
check(LD.Level(12)[1].p.name == "Bluey Heeler" and #LD.Level(11) == 0, "a guildie's newest level")
Tick(40)
local ask = sent[#sent]
check(ask[1].t == "REQ" and ask[1].w == "SYNC" and ask[3] == "Bluey Heeler", "the others are missing: ask them")
From("Bluey Heeler", Card(now, L3), "WHISPER")
check(#LD.Level(11) == 1 and LD.Level(10)[1].p.name == "Bluey Heeler" and LD.Level(10)[2].p.name == ns.me, "all of them, fastest first")
n = #sent; Tick(60)
check(#sent == n, "no more asking")
local bl = LD.Get("Bluey Heeler")
check(LD.Score(bl, "foe", 1) == 9 and LD.Score(bl, "foe", 2) == 50 and LD.Board("foe", 3)[1].p.name == ns.me, "today, this week and all time")
-- Copies.
local muff = Card(now - 5000, L3); muff.o = "Muffin Heeler"
From("Bandit Heeler", muff, "WHISPER")
check(not LD.Get("Muffin Heeler"), "a copy nobody asked for is dropped")
LD.Ask("Bandit Heeler")
From("Bandit Heeler", muff, "WHISPER")
check(LD.Get("Muffin Heeler") ~= nil, "an offline guildie's card from the one we asked")
local fake = Card(now + 5, {}); fake.o = "Bluey Heeler"; fake.ev = now - 10
From("Bandit Heeler", fake, "WHISPER")
check(#LD.Level(11) == 2, "an older copy doesn't replace a card")
local forged = Card(now, {}); forged.o = ns.me
From("Bandit Heeler", forged, "WHISPER")
check(me.levels[10] ~= nil and LD.Get(ns.me).L[10] ~= nil, "nobody writes my scores")
From("Someone Else", Card(now, L3), "GUILD")
check(not LD.Get("Someone Else"), "not in the guild: dropped")
-- Junk.
for _, junk in ipairs({ { t = "LAD" }, { t = "LAD", ev = "x" }, { t = "LAD", ev = now + 1, L = 5, s = 7, dk = "a", c = 3, l = {} },
    { t = "LAD", ev = now + 2, L = "zz,zz,zz,zz,zz;1,0,0,0,0;;,,", s = { foe = -5, dead = 1 / 0, fly = "x", to = 0 / 0 }, n = "q" } }) do
    From("Bandit Heeler", junk)
end
check(#ERRORS == 0 and next(LD.Get("Bandit Heeler").L) == nil and LD.Score(LD.Get("Bandit Heeler"), "foe", 3) == 0, "junk does nothing")
-- Someone asks for what we hold.
n = #sent
local zero = {}
for i = 1, 32 do zero[i] = 0 end
From("Bandit Heeler", { t = "REQ", w = "LAD", h = zero }, "WHISPER")
Tick(20)
local owners = {}
for i = n + 1, #sent do if sent[i][1].t == "LAD" then owners[sent[i][1].o or "me"] = sent[i][3] end end
check(owners.me == "Bandit Heeler" and owners["Bluey Heeler"] and owners["Muffin Heeler"], "we send our cards, each with its owner")

-- A new day.
Tick(36100, 30)                              -- (the reset times above follow the clock)
LD.Fresh()
check(LD.Score(LD.Get(ns.me), "foe", 1) == 0 and LD.Score(LD.Get(ns.me), "foe", 2) == 14, "a new day starts from nothing, the week goes on ("
    .. LD.Score(LD.Get(ns.me), "foe", 1) .. ", " .. LD.Score(LD.Get(ns.me), "foe", 2) .. ")")
check(LD.Score(LD.Get("Bluey Heeler"), "foe", 1) == 0 and LD.Score(LD.Get("Bluey Heeler"), "foe", 2) == 50, "yesterday's score isn't today's")

-- Switched off.
LD.SetSharing(false); Tick(10)
m = LastTo("GUILD")
check(m and m.x == true and not m.s and not m.L, "off: the guild is told, and gets no scores")
n = #sent
stats[1198] = "5536"; Tick(1000, 1)
for i = n + 1, #sent do check(not sent[i][1].s, "and none after") end
check(LD.Get(ns.me) ~= nil, "I still see my own")
From("Bluey Heeler", { t = "LAD", ev = GetServerTime(), x = true })
check(not LD.Get("Bluey Heeler") and #LD.Level(11) == 1, "a guildie who switches off is gone from the boards")
LD.SetSharing(true); Tick(10)
check(LastTo("GUILD").s ~= nil, "on again: back")

-- The page.
From("Bluey Heeler", Card(GetServerTime(), L3))
From("Bandit Heeler", Card(GetServerTime(), { [59] = { t = 9000, k = 0, d = 0, at = now } }))
local function Shown(find)
    for _, o in ipairs(CREATED) do
        if o.IsVisible and o:IsVisible() and o.GetText and type(o:GetText()) == "string" and o:GetText():find(find, 1, true) then return o end
    end
end
local function Click(b) b._scripts.OnClick(b); Tick(0.6) end
local function Card2(title) for _, o in ipairs(CREATED) do if o.lead and o.title and o.title:GetText():find(title, 1, true) then return o end end end
ns.UI.Open("ladder"); Tick(1)
check(Shown("still going") and Shown("Level 12") and Shown("Level 10") and Shown("Bluey Heeler"), "my levels: now on top, done ones with the fastest")
check(Shown("before you had the Ladder"), "my levels: a tip that older ones can't be added")
Click(Card2("Enemies killed"))
check(not Shown("before you had the Ladder"), "the tip is only on my levels")
check(Shown("Greys don't count") and Shown("You: "), "a board and my place")
Click(Card2("Fastest to 60"))
check(Shown("You: level 12, 48 to go"), "below 60: how far to go")
Click(Card2("My levels"))
local row
for _, o in ipairs(CREATED) do if o.took and o.l == 10 and o:IsVisible() then row = o end end
Click(row)
check(Shown("Least time played wins") and Shown("< Back"), "everyone on one level")
Click(Shown("< Back"))
local nb
for _, o in ipairs(CREATED) do if o.go == "Bluey Heeler" and o:IsVisible() then nb = o; break end end
Click(nb)
check(Shown("< My levels") and Shown("Bluey Heeler"), "a click on a name: their levels")
Click(Shown("< My levels"))
SlashCmdList.YEAHNAHMATE("dev sim on"); Tick(2)
SlashCmdList.YEAHNAHMATE("dev ladderfake"); Tick(1)
check(#LD.To60() == 4 and LD.To60()[1].n > 0, "fake scores for the fake guildies")
for _, c in ipairs(CREATED) do if c.lead and c.title and c:IsShown() then Click(c) end end
local stored
for name in pairs(LD.Store()) do if ns.Sim.IsFake(name) then stored = name end end
check(not stored, "fake scores are never kept")
SlashCmdList.YEAHNAHMATE("dev sim off"); Tick(1)
check(#LD.To60() == 0, "and go with the fake guildies")

-- Longer than the window: a scroll bar's list, with everyone in it.
do
    local all = {}
    for i = 1, 40 do all[i] = { p = { name = "Mate " .. i, s = {} }, n = 1000 - i } end
    all[33] = { p = { name = ns.me, s = {} }, n = 967 }
    local board = LD.Board
    LD.Board = function() return all end
    Click(Card2("Enemies killed"))
    local sf
    for _, o in ipairs(CREATED) do if o._kind == "ScrollFrame" and o:IsVisible() then sf = o end end
    local function Places()
        local lo, hi, c = 99, 0, 0
        for _, o in ipairs(CREATED) do
            if o.place and o.wide and o:IsVisible() then local k = tonumber(o.place:GetText()); lo, hi, c = math.min(lo, k), math.max(hi, k), c + 1 end
        end
        return lo, hi, c
    end
    local lo, hi, c = Places()
    check(lo == 1 and hi == c and c < 16, "a long board: only the rows in view are made (" .. c .. ")")
    check(Shown("You: 33 of 40"), "my place shows without scrolling")
    local at = 0
    sf.GetVerticalScroll = function() return at end
    at = 26 * 10 + 5; sf._scripts.OnVerticalScroll(sf, at)
    check(Places() == 11, "scrolled ten rows down: starts at the 11th")
    at = 99999; sf._scripts.OnVerticalScroll(sf, at)
    lo, hi = Places()
    check(hi == 40 and lo > 20, "scrolled to the end: the last guildie, no further")
    local top
    sf.SetVerticalScroll = function(_, v) at = v; top = true end
    ns.UI.Dirty(); Tick(1)
    check(not top, "new scores don't move the list")
    Click(Card2("Total damage"))
    check(top and Places() == 1, "another board starts from the top")
    LD.Board = board
    ns.UI.Dirty(); Tick(1)
end

-- 60: time played up to then, AFK counted in, and the day.
level, xp = 59, 10; FireEvent("PLAYER_LEVEL_UP", 59)
FireEvent("TIME_PLAYED_MSG", 500000, 4000)
level, xp = 60, 0; FireEvent("PLAYER_LEVEL_UP", 60)
local kn = 0
for _, y in pairs(me.levels) do kn = kn + y.k end
check(kn > 0, "(some AFK seen on the way)")
check(me.to and math.abs(me.to.t - 500000) <= 1 and me.to.at, "60: all the time played, AFK too, the same for everyone")
ns.UI.Open("ladder"); Click(Card2("My levels"))
for _, o in ipairs(CREATED) do if o.GetText and o:GetText() == "Today" and o:IsVisible() and o._scripts and o._scripts.OnClick then Click(o); break end end
check(Shown("before you had the Ladder"), "60: the tip shows")
check(LD.Now() == nil, "no level still going at 60")

for _, e in ipairs(ERRORS) do print("  ERROR " .. tostring(e)) end
check(#ERRORS == 0, "no errors")

---------------------------------------------------------------------------------------------------
-- A /reload: the same saved data in a new copy of the addon.
FireEvent("PLAYER_LOGOUT")
local before = { total = me.total, level = me.level, kill = me.tot.foe, fly = me.tot.fly, best = me.life.best }
local function Again()
    LOGGED_IN = false
    -- Its own copy of the saved data, as the game would load it (the first copy still runs here).
    local function Copy(t)
        if type(t) ~= "table" then return t end
        local c = {}
        for k2, v2 in pairs(t) do c[k2] = Copy(v2) end
        return c
    end
    YeahNahMateDB = Copy(YeahNahMateDB)
    YeahNahMateDB.log = {}
    local n2 = LoadAddon("YeahNahMate", "YeahNahMate")
    LOGGED_IN = true
    n2.me = ns.me
    n2.Fire("LOGIN")
    return n2
end
asks = 0
stats[1198] = "5550"             -- fourteen more kills the first copy never saw, still today
local two = Again()
Tick(12)
local m2 = two.Ladder.Mine()
check(asks == 0, "after a /reload the saved time still fits: no asking, no lines in chat")
check(m2.levels[10].t == x.t and m2.tot.foe == 5550 and m2.tot.fly == before.fly and m2.life.best >= before.best, "nothing lost")
check(math.abs(m2.total - before.total - 12) <= 1.5, "the clock carries on (" .. (m2.total - before.total) .. ")")
two.Ladder.Fresh()
check(two.Ladder.Score(two.Ladder.Get(ns.me), "foe", 1) == 15, "kills since I last played, still the same day: today's (" .. two.Ladder.Score(two.Ladder.Get(ns.me), "foe", 1) .. ")")
check(m2.tot.dmg == me.tot.dmg, "the meter isn't counted again after a /reload")

-- Log-in before the game knows its reset times: today's scores stay.
local realDay, realWeek = C_DateAndTime.GetSecondsUntilDailyReset, C_DateAndTime.GetSecondsUntilWeeklyReset
C_DateAndTime.GetSecondsUntilDailyReset, C_DateAndTime.GetSecondsUntilWeeklyReset = function() return 0 end, function() return 0 end
local three = Again()
Tick(5)
C_DateAndTime.GetSecondsUntilDailyReset, C_DateAndTime.GetSecondsUntilWeeklyReset = realDay, realWeek
Tick(8)
three.Ladder.Fresh()
check(three.Ladder.Score(three.Ladder.Get(ns.me), "foe", 1) == 15, "reset times not known yet at log-in: today's score isn't lost")

-- A /reload while dead: the time as a ghost isn't time without dying.
UnitIsDeadOrGhost = function() return true end
local four = Again()
local cur = four.Ladder.Mine().life.cur
Tick(30)
check(four.Ladder.Mine().life.cur == cur, "dead at log-in: the run waits")
UnitIsDeadOrGhost = function() return false end
Tick(10)
check(four.Ladder.Mine().life.cur > cur, "alive again: it goes on")

-- Sharing switched off on another character: this one's card comes off the boards too when it logs in.
YeahNahMateDB.settings.shareLadder = false
YeahNahMateDB.chars[ns.me].ladder.life.best = 1e9        -- (nothing else to send)
YeahNahMateDB.guilds[ns.Guild.key].ladder[ns.me].x = nil
for _, old in ipairs({ ns, two, three, four }) do old.Comm.OthersOnline = function() return 0 end end     -- (they still run, on the same saved data)
local five = Again()
local off
five.Listen("SENT", function(msg, channel) if msg.t == "LAD" and channel == "GUILD" then off = msg end end)
five.Comm.OthersOnline = function() return 1 end
Tick(70)
check(off and off.x == true, "sharing off on another character: this one says so at log-in")
