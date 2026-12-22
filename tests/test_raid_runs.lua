-- Raid runs (RaidStats.lua, 10 Dec): a raid lockout cleared over several raids is one run. Records with
-- the same lockout ID join; one without (no boss down yet) joins its week's run; the raid card's best
-- clear is the fewest raids, then the least raid time; Progress shows a bar a reset week; a record's
-- "run so far"; pulls until a boss's first kill; the lockout ID travels with the record.
math.randomseed(7)
YeahNahMateDB = nil
FAKE.myRank = 4
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
ns.RaidNight.FRESH_AT, ns.RaidNight.MIN_VER = 0, "0"
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
local RN, RS = ns.RaidNight, ns.RaidStats
local DAY = 86400
local now = GetServerTime()
local me = ns.me
-- The start of this reset week (RS.Week counts from Thursday 00:00 UTC) plus some hours.
local wk0 = RS.WeekStart(RS.Week(now))

local function Rec(k, at, li, team, bosses)
    local n = { k = k, r = "hy", at = at, nv = 1, p = "d:" .. k .. "/" .. team, li = li, rf = 2,
        m = { me, "Bluey Heeler" }, c = { "SHAMAN", "WARRIOR" }, ro = { "h", "t" }, x = {}, g = 0, l = {}, e = {} }
    local t = at + 60
    for _, b in ipairs(bosses) do
        n.e[#n.e + 1] = { i = b[1], n = "Boss " .. b[1], s = t, f = t + b[3], o = b[2] }
        t = t + b[3] + 600
    end
    return n
end
local nights = RN.Nights()
RN.NoteBossTotal("hy", 3)

-- Last week: night 1 (no kills, no lockout yet), night 2 kills boss 1 (lockout 77), night 3 kills 2 and 3.
local w1 = wk0 - 7 * DAY + 3600
local N1 = Rec("n1", w1, nil, 1, { { 1, 0, 100 }, { 1, 0, 120 } })
local N2 = Rec("n2", w1 + DAY, 77, 1, { { 1, 1, 200 } })
local N3 = Rec("n3", w1 + 3 * DAY, 77, 1, { { 2, 0, 90 }, { 2, 1, 150 }, { 3, 1, 300 } })
-- This week: one raid (lockout 88) kills 1 and 2.
local N4 = Rec("n4", wk0 + 3600, 88, 1, { { 1, 1, 180 }, { 2, 1, 140 } })
for _, n in ipairs({ N1, N2, N3, N4 }) do nights[n.k] = n end

local runs = RS.Runs("hy")
check(#runs == 2, "two runs: last week's lockout and this week's (" .. #runs .. ")")
local r1, r2 = runs[1], runs[2]
check(#r1.nights == 3 and r1.nights[1] == N1 and r1.down == 3 and r1.of == 3 and r1.full and r1.wipes == 3,
    "last week: 3 raids (the no-lockout one joined), 3 / 3 bosses, cleared, 3 wipes")
check(r1.fullAt == N3.e[3].f, "cleared when the last boss died")
check(#r1.new == 3 and #r2.new == 0, "first kills: all 3 last week, none new this week")
check(#r2.nights == 1 and r2.down == 2 and not r2.full, "this week: 1 raid, 2 / 3")

local card = RS.Card("hy", "all")
check(card.best == r1.secs and card.bestNights == 3 and card.furthest == 3, "card: best clear over 3 raids, furthest 3")

local so = RS.RunOf(N2)
check(so and so.run.key == r1.key and so.down == 1 and so.nights == 2, "run so far at night 2: 1 / 3 over 2 raids")

local tr = RS.Trend("hy", 8)
check(tr[8].run and tr[8].run.key == r2.key and tr[7].run and tr[7].run.key == r1.key and tr[6].run == nil, "progress: this week's and last week's runs, nothing before")

-- Two teams the same week without lockout IDs stay apart; a lockout-less record joins its own team's run.
local N5 = Rec("n5", wk0 + 7200, nil, 2, { { 1, 0, 50 } })
nights[N5.k] = N5
local N6 = Rec("n6", wk0 + 8000, 99, 2, { { 1, 1, 60 } })
nights[N6.k] = N6
runs = RS.Runs("hy")
local team2
for _, r in ipairs(runs) do if r.key == "li:99" then team2 = r end end
check(team2 and #team2.nights == 2 and team2.nights[1] == N5, "team 2's first raid joins team 2's lockout, not team 1's")

-- Another group (other people) with a wipe-only raid this week: a run of its own, not added to a
-- lockout run it shares nobody with (11 Dec gap).
local N7 = Rec("Other Lead@7", wk0 + 9000, nil, 2, { { 1, 0, 70 } })
N7.m, N7.c, N7.ro = { "Stranger One", "Stranger Two" }, { "MAGE", "PRIEST" }, { "d", "h" }
nights[N7.k] = N7
runs = RS.Runs("hy")
local own
for _, r in ipairs(runs) do for _, x in ipairs(r.nights) do if x == N7 then own = r end end end
check(own and #own.nights == 1 and own.key:sub(1, 3) == "wk:" and own.lead == "Other Lead",
    "another group's wipe-only raid is its own run, named for its recorder")
-- The group's leader in game names the run when a record knows it; the recorder otherwise.
N7.gl = "Real Leader"
runs = RS.Runs("hy")
for _, r in ipairs(runs) do for _, x in ipairs(r.nights) do if x == N7 then own = r end end end
check(own.lead == "Real Leader", "the in-game leader names the group (" .. tostring(own.lead) .. ")")
-- The card: the furthest group, not every group's kills added together.
local cardNow = RS.Card("hy", "all")
check(cardNow.down == 2 and #cardNow.groups == 3, "card: best group 2 / 3 this reset, 3 groups ("
    .. cardNow.down .. ", " .. #cardNow.groups .. ")")
-- Group 1 kills boss 1, group 2 kills boss 3 only: the card says 1, not 2.
local G1 = Rec("g1", wk0 + 3600, 501, 1, { { 3, 1, 100 } })
G1.r = "on"
local G2 = Rec("g2", wk0 + 3700, 502, 1, { { 4, 1, 100 } })
G2.r, G2.m = "on", { "Stranger One" }
nights[G1.k], nights[G2.k] = G1, G2
local con = RS.Card("on", "all")
check(con.down == 1 and #con.groups == 2, "two groups each kill a different boss: 1 down, not 2 (" .. con.down .. ")")
-- Progress lists every group's run that week, furthest first.
local tw = RS.Trend("hy", 8)
check(tw[8].runs and #tw[8].runs == 3 and tw[8].run == tw[8].runs[1] and tw[8].run.key == "li:88",
    "progress: this week's three runs, the furthest first")

-- Biggest walls: pulls until the first kill.
local walls = RS.Walls("all")
local b1, b2
for _, w in ipairs(walls) do if w.name == "Boss 1" then b1 = w elseif w.name == "Boss 2" then b2 = w end end
check(b1 and b1.toFirst == 3 and b2 and b2.toFirst == 2, "Boss 1 first died on pull 3, Boss 2 on pull 2")

-- Weeks follow the game's reset: with the reset on Thursday 09:00 Brisbane (Wednesday 23:00 UTC),
-- a Sunday and a Monday night are one week, and the week turns at the reset.
local realNow = GetServerTime
local wed = 1797462000            -- Wed 16 Dec 2026 23:00 UTC, a reset
GetServerTime = function() return wed - 3600 end
C_DateAndTime = { GetSecondsUntilWeeklyReset = function() return 3600 end }
local sun, mon = wed - 3 * DAY - 14 * 3600, wed - 2 * DAY - 14 * 3600     -- Sun/Mon 09:00 UTC (7 PM Brisbane)
check(RS.Week(sun) == RS.Week(mon), "Sunday and Monday night raids are the same week")
check(RS.Week(wed - 60) ~= RS.Week(wed + 60) and RS.WeekStart(RS.Week(wed + 60)) == wed, "the week turns at the reset")
-- A Monday wipe-only raid (no lockout) joins that group's weekend run.
GetServerTime = function() return wed + 3 * DAY end
local S1 = Rec("s1", sun, 4242, 1, { { 1, 1, 100 } })
local S2 = Rec("s2", mon, nil, 1, { { 2, 0, 100 } })
S1.r, S2.r = "bd", "bd"
nights[S1.k], nights[S2.k] = S1, S2
local bdRuns = RS.Runs("bd")
local sr
for _, r in ipairs(bdRuns) do if r.key == "li:4242" then sr = r end end
check(sr and #sr.nights == 2, "the Monday wipe night joins the Sunday lockout run")
C_DateAndTime, GetServerTime = nil, realNow
nights[S1.k], nights[S2.k] = nil, nil

-- The group's leader travels with the record.
local gl = RN.Clean({ n = "x@3", r = "hy", at = now - 60, nv = now - 60, gl = "Some Leader|cff", m = {}, e = {}, l = {} })
check(gl and gl.gl == "Some Leadercff", "gl survives Clean, pipes taken out (" .. tostring(gl and gl.gl) .. ")")

-- The lockout ID travels with the record and comes back clean.
local back = RN.Clean({ n = "x@1", r = "hy", at = now - 60, nv = now - 60, li = 12345, m = {}, e = {}, l = {} })
check(back and back.li == 12345, "li survives Clean")
back = RN.Clean({ n = "x@2", r = "hy", at = now - 60, nv = now - 60, li = "junk", m = {}, e = {}, l = {} })
check(back and back.li == nil, "a bad li is dropped")

-- The saved list gives the record its lockout ID.
RN.cur = N4.k
N4.li, N4.lt = nil, now
GetNumSavedInstances = function() return 1 end
GetSavedInstanceInfo = function() return "Hyjal Summit", 4242, 86400, 0, true, false, 0, true, 20, "Normal", 3, 2 end
GetSavedInstanceEncounterInfo = function(_, j) if j <= 3 then return "Boss " .. j, nil, j <= 2 end end
RN.CheckSaved()
check(N4.li == 4242, "the saved list sets the lockout ID")
RN.cur = nil

-- A newer copy from a recorder on 0.33.0 (no lockout ID) keeps the ID my copy already has.
nights["n4"] = N4
local copy = Rec("n4", N4.at, nil, 1, { { 1, 1, 180 }, { 2, 1, 140 }, { 3, 0, 90 } })
copy.nv = N4.nv + 5
check(RN.Take(copy, "Bluey Heeler") and nights["n4"].li == 4242, "a copy without a lockout ID keeps mine")

-- Short wipes (11 Dec): a wipe under MIN_WIPE kept by an older version comes out, loot moves with the pulls.
local S = Rec("short", now - 3600, nil, 1, { { 1, 0, 200 }, { 1, 0, 1 }, { 1, 1, 300 } })
S.l = { { i = 5, e = 3, c = "WARRIOR", q = 4 }, { i = 6, e = 2, c = "SHAMAN", q = 2 }, { i = 7, e = 0, c = "?", q = 1 } }
check(RN.DropShortWipes(S) == 1 and #S.e == 2 and S.e[2].o == 1, "the 1 s wipe is dropped, the kill stays")
check(S.l[1].e == 2 and S.l[2].e == 0 and S.l[3].e == 0, "loot follows its pull; loot on the dropped wipe is trash loot")
local K = Rec("kills", now - 3600, nil, 1, { { 1, 1, 5 } })
check(RN.DropShortWipes(K) == 0 and #K.e == 1, "a short kill is kept")
-- Heard over the wire: dropped on taking.
local W = Rec("wire", now - 7200, nil, 1, { { 2, 0, 3 }, { 2, 0, 120 } })
W.nv = now
check(RN.Take(W, "Bluey Heeler") and #nights["wire"].e == 1, "a short wipe in a heard record is dropped")
-- Already saved: the one-time sweep takes them out, my own copy too.
local g = ns.GuildData()
nights["old"] = Rec("old", now - 9000, nil, 1, { { 3, 0, 2 }, { 3, 1, 200 } })
RN.Mine()["old"] = { r = "hy", at = now - 9000, p = { { i = 3, n = "Boss 3", o = 0, s = 1, f = 2 }, { i = 3, n = "Boss 3", o = 1, s = 10, f = 210 } }, l = {} }
g.rnShortSweep = nil
RN.Nights()
check(#nights["old"].e == 1 and #RN.Mine()["old"].p == 1 and g.rnShortSweep == RN.SHORT_SWEEP, "the sweep cleans saved records once")

-- Review fixes: a wipe whose start wasn't seen (s = f) is kept unless the meter says it was short.
local U = Rec("unseen", now - 3600, nil, 1, { { 1, 0, 0 }, { 1, 0, 0 } })
U.e[1].md = 240
U.e[2].md = 4
check(RN.DropShortWipes(U) == 1 and #U.e == 1 and U.e[1].md == 240, "unseen start: meter length decides; none: kept")
local U2 = Rec("unseen2", now - 3600, nil, 1, { { 1, 0, 0 } })
check(RN.DropShortWipes(U2) == 0, "no start, no meter: kept")
-- A malformed loot entry doesn't stop the sweep.
local B = Rec("badloot", now - 3600, nil, 1, { { 1, 0, 2 } })
B.l = { "junk" }
check(RN.DropShortWipes(B) == 1, "bad loot entry skipped")

-- 17 Dec Hyjal: a 0 s backup kill inside a wipe of the same boss is that wipe, not a kill.
local FK = Rec("falsekill", now - 3600, nil, 1, { { 5, 0, 72 }, { 5, 0, 360 }, { 5, 0, 343 } })
FK.e[2].i = nil
table.insert(FK.e, 2, { i = 1628350, n = "Boss 5", s = FK.e[2].f - 31, f = FK.e[2].f - 31, o = 1, b = 1 })
FK.e[3].i = 5
FK.l = { { i = 9, e = 4, c = "MAGE", q = 4 } }
check(RN.DropShortWipes(FK) == 1 and #FK.e == 3 and FK.e[2].o == 0 and FK.l[1].e == 3, "the false kill goes, loot follows")
local RK = Rec("realkill", now - 3600, nil, 1, { { 5, 0, 300 } })
RK.e[2] = { i = 5, n = "Boss 5", s = RK.e[1].f + 400, f = RK.e[1].f + 400, o = 1, b = 1 }
check(RN.DropShortWipes(RK) == 0 and #RK.e == 2, "a backup kill after the wipe is kept")
local mineFK = { p = { { i = 5, n = "Boss 5", o = 0, s = 100, f = 460 }, { i = 77, n = "Boss 5", o = 1, s = 430, f = 430 } } }
check(RN.DropShortWipesMine(mineFK) == 1 and #mineFK.p == 1, "my own copy loses it too")
check(RN.SHORT_SWEEP >= 2, "the sweep runs again for saved false kills")

-- Step 4 (18 Dec): copies of one raid fill each other's gaps; numbers taken are marked fl.
local GA = Rec("gapA", now - 5000, nil, 1, { { 6, 0, 300 }, { 6, 1, 200 } })
GA.p = "d:gap/1"
GA.e[2].dd, GA.e[2].hd, GA.e[2].td, GA.e[2].dn, GA.e[2].md = 9000, 4000, 3000, 2, 201
local GB = Rec("gapB", now - 5000, nil, 1, { { 6, 0, 300 }, { 6, 1, 200 } })
GB.p, GB.k = "d:gap/1", "gapB"
GB.e[1].dd, GB.e[1].hd, GB.e[1].td, GB.e[1].dn, GB.e[1].md = 5000, 2000, 1000, 9, 299
GB.e[1].s = GB.e[1].s + 3
nights["gapA"] = GA
GB.nv = 5
check(RN.Take(GB, "Bluey Heeler"), "the other copy is taken")
check(GA.e[1].dd == 5000 and GA.e[1].dn == 9 and GA.e[1].fl == 1, "my gap filled from the other copy, marked")
check(nights["gapB"].e[2].dd == 9000 and nights["gapB"].e[2].fl == 1, "and its gap from mine")
check(not GA.e[2].fl and GA.e[2].dd == 9000, "a pull with its own numbers keeps them")
local GC = Rec("gapC", now - 5000, nil, 1, { { 6, 1, 200 } })
GC.p = "d:other/1"
nights["gapC"] = GC
RN.FillGaps(GC)
check(not GC.e[1].dd, "another raid's copy fills nothing")
local GD = Rec("gapD", now - 5000, nil, 1, { { 6, 1, 0 } })
GD.p = "d:gap/1"
GD.e[1].s, GD.e[1].f = GA.e[2].f + 2, GA.e[2].f + 2
nights["gapD"] = GD
RN.FillGaps(GD)
check(GD.e[1].dd == 9000 and GD.e[1].s == GA.e[2].s, "a kill whose start was missed matches by its end and takes the start")
local cl = RN.Clean({ n = "gapA", r = "hy", at = GA.at, nv = 2, m = GA.m, c = GA.c, ro = GA.ro, x = {}, e = GA.e, l = {}, p = GA.p })
check(cl and cl.e[1].fl == 1, "the mark survives the trip")
