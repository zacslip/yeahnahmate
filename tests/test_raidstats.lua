-- Raid stats (RaidStats.lua): periods, one raid's numbers, attendance against the raid post, on-time
-- starts, the overview tiles with the period before, raid cards (bosses learned, Farm / Progressing,
-- best clear), clear-time trend, guild health, biggest walls, loot by class, a raid's bosses and group,
-- players by name (whole raid, one pull, boss bests, a boss's page), loot filters, the You page's numbers, and folding old
-- records (mine too) into all-time totals.
math.randomseed(5)
YeahNahMateDB = nil
FAKE.myRank = 4
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
-- The fake clock is in 2025 and fake guildies announce this build: no 10 Dec clear, any version records.
ns.RaidNight.FRESH_AT, ns.RaidNight.MIN_VER = 0, "0"
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
local RN, RS = ns.RaidNight, ns.RaidStats
local DAY = 86400
local now = GetServerTime()
local function near(a, b) return a and b and math.abs(a - b) < 1e-6 end

-- Three raids: A (Barrow, 2 days ago, posted, on time), B (Barrow, 9 days ago, posted, late), C (Onyxia, 40 days ago).
local me = ns.me
local A = { k = "a@1", r = "bd", at = now - 2 * DAY, nv = 1, pa = now - 2 * DAY - 600, pi = 4, ps = 6, p = "post1",
    m = { me, "Bluey Heeler", "Bingo Heeler", "Chilli Heeler" }, c = { "SHAMAN", "WARRIOR", "PRIEST", "MAGE" },
    ro = { "h", "t", "h", "d" }, x = { "MAGE" }, g = 500000, l = {}, e = {} }
local at = A.at
A.e = {
    { i = 1, n = "Boss one", s = at + 100, f = at + 160, o = 0, dn = 4 },
    { i = 1, n = "Boss one", s = at + 300, f = at + 400, o = 1, k = { 1, 2, 3 }, md = 100, dd = 100000, dn = 2,
        cm = { { "MAGE", 2, 60000, 0 }, { "PRIEST", 1, 5000, 30000 }, { "SHAMAN", 1, 10000, 20000 }, { "WARRIOR", 1, 25000, 0 } } },
    { i = 2, n = "Boss two", s = at + 1000, f = at + 1200, o = 1, dn = 0 },
}
A.l = { { i = 100, e = 2, c = "WARRIOR", q = 4 }, { i = 101, e = 0, c = "MAGE", q = 3 }, { i = 102, e = 3, c = "PRIEST", q = 4 } }
local B = { k = "b@1", r = "bd", at = now - 9 * DAY, nv = 1, pa = now - 9 * DAY - 3600, pi = 5, p = "post2",
    m = { me, "Bluey Heeler" }, c = { "SHAMAN", "WARRIOR" }, ro = { "h", "t" }, x = {}, g = 0, l = {},
    e = { { i = 1, n = "Boss one", s = now - 9 * DAY + 100, f = now - 9 * DAY + 250, o = 1 } } }
local C = { k = "c@1", r = "on", at = now - 40 * DAY, nv = 1, p = "d:9", m = { "Bingo Heeler" }, c = { "PRIEST" }, ro = { "" }, x = {}, g = 0,
    e = { { i = 1084, n = "Onyxia", s = now - 40 * DAY + 60, f = now - 40 * DAY + 200, o = 0 } },
    l = { { i = 200, e = 0, c = "PRIEST", q = 4 } } }
local nights = RN.Nights()
nights[A.k], nights[B.k], nights[C.k] = A, B, C

-- Periods.
local s, pf, pt = RS.Range("reset")
check(near(s, now - 7 * DAY) and near(pf, now - 14 * DAY) and near(pt, s), "This reset: no reset time from the game -> the last 7 days, before = the 7 before")
s, pf, pt = RS.Range("4")
check(near(s, now - 28 * DAY) and near(pf, now - 56 * DAY), "4 weeks, and the 4 before")
check(RS.Range("all") == nil, "all time: no start")
C_DateAndTime = { GetSecondsUntilWeeklyReset = function() return 2 * DAY end }
check(near(RS.ResetStart(), now - 5 * DAY), "with the game's reset time: this raid week started 5 days ago")
C_DateAndTime = nil

-- One raid.
check(RS.NightAttendance(A) == 1 and near(RS.NightAttendance(B), 0.4) and RS.NightAttendance(C) == nil,
    "attendance: there at a kill against those put In (A 4/4, B 2/5, C no post)")
check(RS.OnTime(A) == true and RS.OnTime(B) == false and RS.OnTime(C) == nil, "on time: A yes, B an hour late, C no post")
local a = RS.Night(A)
check(a.kills == 2 and a.wipes == 1 and a.epics == 2 and a.deaths == 6 and a.length == 1100 and a.bossSecs == 360
    and near(a.dps, 1000) and a.players == 5, "A's numbers: 2 kills, 1 wipe, 2 epics, 6 deaths, 1100 s, 1000 dps, 5 players")
check(RS.Before(A) == B and RS.Before(B) == nil, "the raid before A is B")

-- The overview tiles.
local o = RS.Overview("reset")
check(o.cur.nights == 1 and o.cur.kills == 2 and o.cur.wipes == 1 and o.cur.epics == 2 and o.cur.gold == 500000 and o.cur.att == 1,
    "this reset: A only")
check(o.prev.nights == 1 and o.prev.kills == 1 and near(o.prev.att, 0.4), "the reset before: B")
o = RS.Overview("4")
check(o.cur.nights == 2 and o.prev.nights == 1 and o.prev.epics == 1, "4 weeks: A and B; the 4 before: C")
local T = RN.Totals()
T.nights, T.kills, T.quality, T.gold, T.attSum, T.attN = { bd = 3 }, { ["bd:1"] = 3 }, { [4] = 5, [3] = 2 }, { bd = 10000 }, 1.5, 2
o = RS.Overview("all")
check(o.cur.nights == 6 and o.cur.kills == 6 and o.cur.epics == 8 and o.cur.gold == 510000 and o.prev == nil,
    "all time adds the folded totals, no 'before'")
check(near(o.cur.att, (1 + 0.4 + 1.5) / 4), "all-time attendance includes the folded raids")
check(RS.Logged("4") == 2 and RS.Logged("all") == 6, "raids logged")

-- Raid cards.
local _, of = RS.Learned("bd")
check(of == 2, "Barrow: 2 bosses learned (from kills)")
local card = RS.Card("bd", "4")
check(card.down == 2 and card.of == 2 and card.best == 1100 and card.runs == 2 and card.latest == A,
    "card: 2/2 this reset, best clear 1100 s (B didn't clear), 2 raids")
check(card.status == "prog", "Boss two died for the first time this reset: Progressing")
T.firstKill = { ["bd:2"] = now - 30 * DAY }
check(RS.Card("bd", "4").status == "farm", "every known boss down and none new: Farm")
-- The boss total from a lockout (10 Dec: one Hyjal kill showed "1 / 1" and a full bar).
local RNx = ns.RaidNight
RNx.NoteBossTotal("bd", 8)
_, of = RS.Learned("bd")
check(of == 8 and RNx.BossTotal("bd") == 8, "a lockout's 8 bosses become the total")
card = RS.Card("bd", "4")
check(card.down == 2 and card.of == 8 and card.status == "prog", "card: 2 / 8, still progressing")
RNx.NoteBossTotal("bd", 5); RNx.NoteBossTotal("bd", 99); RNx.NoteBossTotal("zz", 4)
check(RNx.BossTotal("bd") == 8 and RNx.BossTotal("zz") == 0, "the total only grows; bad counts and unknown raids ignored")
check(RNx.BossTotal("on") == 1, "Onyxia's Lair: 1 boss from the game files")
ns.GuildData().raidBossN = nil
check(RS.Card("hy", "4").status == "none" and RS.Card("hy", "4").latest == nil, "Hyjal: not raided yet")

-- Lower panel.
local tr = RS.Trend("bd", 8)
local sawA, sawB
for _, w in ipairs(tr) do
    if w.run and w.run.secs == 1100 and w.run.full and w.run.down == 2 then sawA = true end
    if w.run and w.run.secs == 150 and not w.run.full and w.run.down == 1 then sawB = true end
end
check(#tr == 8 and sawA and sawB, "progress: a bar a reset week, full clears marked")
local h = RS.Health("4")
check(near(h.att, 0.7) and near(h.onTime, 0.5) and near(h.depth, 0.6) and near(h.players, 3.5),
    "guild health: attendance 70%, on time 50%, depth 60%, 3.5 players")
local walls = RS.Walls("4")
check(#walls == 1 and walls[1].name == "Boss one" and walls[1].wipes == 1 and walls[1].kills == 2, "biggest walls: Boss one, 1 wipe")
T.wipes = { ["on:1084"] = 4 }
T.boss = { ["on:1084"] = "Onyxia" }
walls = RS.Walls("all")
check(walls[1].name == "Onyxia" and walls[1].wipes == 5, "all time: Onyxia's folded wipes count too (4 + 1)")
local lc, total = RS.LootByClass("4")
local war
for _, c in ipairs(lc) do if c.class == "WARRIOR" then war = c end end
check(total == 2 and war and war.epics == 1 and near(war.epicShare, 0.5) and near(war.spotShare, 2 / 7),
    "loot by class: warriors got 1 of 2 epics, had 2 of 7 spots")

-- A raid's bosses and group.
local bosses = RS.NightBosses(A)
check(#bosses == 2 and bosses[1].kill == 100 and bosses[1].wipes == 1 and bosses[1].deaths == 6 and bosses[1].vsLast == -50
    and bosses[1].best == 100 and bosses[2].kill == 200 and bosses[2].vsLast == nil, "bosses: kill time, wipes, deaths, 50 s faster than B")
local g = RS.NightGroup(A)
check(g.total == 5 and g.outside == 1 and g.roles.t == 1 and g.roles.h == 2 and g.roles.d == 1 and g.credited == 4
    and g.postSigned == 2 and g.classes[1].class == "MAGE" and g.classes[1].n == 2, "group: roles, post numbers, classes (2 mages first)")

-- Players by name (12 Dec): the whole raid adds up every pull they were in; one pull is that pull alone.
A.e[1].pm = RN.EncodeRows(A, { { name = "Bluey Heeler", class = "WARRIOR", dd = 6000, hd = 0, td = 9000, dn = 1 },
    { name = "Bingo Heeler", class = "PRIEST", dd = 0, hd = 3000, td = 600, dn = 1 } })
A.e[2].pm = RN.EncodeRows(A, { { name = "Bluey Heeler", class = "WARRIOR", dd = 25000, hd = 0, td = 40000, dn = 0 },
    { name = "Bingo Heeler", class = "PRIEST", dd = 5000, hd = 30000, td = 2000, dn = 1 },
    { name = "Outside Mage", class = "MAGE", dd = 60000, hd = 0, td = 1000, dn = 0 } })
check(RS.HasRows(A) and not RS.HasRows(B), "A has players' rows, B (an older record) doesn't")
local pl = RS.Players(A)
local byP = {}
for _, p in ipairs(pl) do byP[p.name] = p end
check(#pl == 3 and pl[1].name == "Outside Mage" and byP["Bluey Heeler"].dd == 31000 and byP["Bluey Heeler"].secs == 160
    and near(byP["Bluey Heeler"].dps, 31000 / 160) and byP["Bluey Heeler"].fights == 2 and near(byP["Outside Mage"].dps, 600)
    and byP["Bingo Heeler"].dn == 2 and near(byP["Bingo Heeler"].hps, 33000 / 160),
    "whole raid: everyone by name (a non-guildie too), DPS over the fights they were in, most damage first")
local one = RS.Players(A, 1)
check(#one == 2 and one[1].name == "Bluey Heeler" and near(one[1].dps, 100) and one[1].secs == 60, "one pull: the wipe alone (60 s)")
check(RS.SortPlayers(RS.Players(A), "hps")[1].name == "Bingo Heeler" and RS.SortPlayers(RS.Players(A), "td")[1].name == "Bluey Heeler",
    "sorted by HPS: Bingo; by damage taken: Bluey")
check(#RS.Players(A, 3) == 0 and #RS.Players(B) == 0, "a pull without rows, an older record: nobody")
local pk = RS.Pull(A, 2)
check(pk.kill and pk.secs == 100 and near(pk.dps, 1000) and pk.deaths == 2 and pk.prev and pk.prev.e == A.e[1] and pk.prev.deaths == 4,
    "a pull's tiles: the kill, 100 s, 1000 dps, 2 deaths, against the wipe before it")
local pb = RS.Pull(A, 1)
check(pb and not pb.kill and pb.prev and pb.prev.e == B.e[1], "the first pull of a boss compares with the raid before's")
-- Boss bests and a boss's page.
local bests = RS.BossBests("4")
local b1
for _, b in ipairs(bests) do if b.key == "bd:1" then b1 = b end end
check(b1 and b1.kills == 2 and b1.best == 100 and b1.dps and b1.dps.name == "Outside Mage" and near(b1.dps.v, 600)
    and b1.hps.name == "Bingo Heeler" and near(b1.hps.v, 300), "Boss bests: 2 kills, best 100 s, top DPS and HPS by name")
local page = RS.BossPage("bd:1", "4")
check(page.name == "Boss one" and #page.kills == 2 and page.kills[1].n == A and page.kills[1].i == 2 and #page.players == 3
    and page.players[1].name == "Outside Mage" and near(page.players[1].bestDps, 600) and page.players[2].kills == 1,
    "a boss's page: its 2 kills newest first, the players on them, best DPS first")
-- Folded away: the best stays for All time.
local Tb = {}
RN.Fold(A, Tb)
check(Tb.pbestD["bd:1"][2] == "Outside Mage" and near(Tb.pbestD["bd:1"][1], 600) and Tb.pbestH["bd:1"][2] == "Bingo Heeler",
    "all-time totals keep each boss's best DPS and HPS with the name")
-- All time: a boss whose records were all folded away still has its row, with its kept bests.
do
    local T = RN.Totals()
    local saved = {}
    for _, k in ipairs({ "kills", "boss", "pbestD", "pbestH", "fightBest", "firstKill" }) do saved[k] = T[k]; T[k] = {} end
    T.kills["on:1084"], T.boss["on:1084"], T.fightBest["on:1084"], T.firstKill["on:1084"] = 3, "Onyxia", 240, now - 400 * DAY
    T.pbestD["on:1084"], T.pbestH["on:1084"] = { 900, "Old Timer", "ROGUE", now - 400 * DAY }, { 700, "Old Healer", "PRIEST", now - 400 * DAY }
    local ony
    for _, b in ipairs(RS.BossBests("all")) do if b.key == "on:1084" then ony = b end end
    check(ony and ony.name == "Onyxia" and ony.raid == "Onyxia's Lair" and ony.kills == 3 and ony.best == 240
        and ony.dps.name == "Old Timer" and ony.hps.name == "Old Healer", "All time: a folded boss keeps its row and bests")
    local onyNow
    for _, b in ipairs(RS.BossBests("4")) do if b.key == "on:1084" then onyNow = b end end
    check(onyNow == nil, "not in 4 weeks")
    for k, v in pairs(saved) do T[k] = v end
end
-- A picked fight's loot.
local lp = RS.Loot({ A }, "all", 2)
check(#lp == 1 and lp[1].i == 100, "a picked fight: its loot only")

-- Loot.
local rows, counts = RS.Loot({ A }, "boss")
check(#rows == 2 and rows[1].src == "Boss one" and counts.total == 3 and counts.epic == 2 and counts.gold == 500000, "loot: bosses filter, counts")
check(#RS.Loot({ A }, "trash") == 1 and #RS.Loot({ A }, "epic") == 2 and #RS.Loot({ A }, "all") == 3, "trash, epic, all")

-- The You page: my own records.
local mine = RN.Mine()
mine[A.k] = { r = "bd", at = A.at, p = {
    { i = 1, n = "Boss one", o = 0, s = at + 100, f = at + 160, dd = 100, dead = 1 },
    { i = 1, n = "Boss one", o = 1, s = at + 300, f = at + 400, dd = 20000, hd = 5000, td = 3000, dead = 0 },
    { i = 2, n = "Boss two", o = 1, s = at + 1000, f = at + 1200, dd = 60000, hd = 0, td = 0, dead = 1 } },
    l = { { i = 102, q = 4, b = "Boss two" } } }
mine[B.k] = { r = "bd", at = B.at, p = { { i = 1, n = "Boss one", o = 1, s = B.at + 100, f = B.at + 250, dd = 15000, hd = 0, td = 0 } }, l = {} }
local sm = RS.MeSummary("4")
check(sm.nights == 2 and sm.kills == 3 and sm.weeks == 2 and sm.weeksOf == RS.Week(now) - RS.Week(now - 28 * DAY) + 1 and sm.streak == 2 and sm.deaths == 2 and sm.items == 1,
    "my summary: 2 raids, 3 kills, 2 of 4 weeks, 2 in a row, 2 deaths, 1 item")
local mb = RS.MeBosses("4")
local b1
for _, b in ipairs(mb) do if b.name == "Boss one" then b1 = b end end
check(b1 and b1.kills == 2 and b1.wipes == 1 and near(b1.dps, 140) and near(b1.best, 200) and near(b1.vsAvg, 200 / 140),
    "my Boss one: 2 kills, 140 average, best 200, last kill 43% over my average")
local mg = RS.MeBossGroups("4")
local gb
for _, g in ipairs(mg) do if g.raid == b1.raid then gb = g end end
check(gb and #gb.bosses >= 1 and gb.kills >= b1.kills and gb.best and gb.best >= b1.best,
    "my bosses grouped by raid, with the raid's totals (kills, best)")
local mn = RS.MeNights("4")
check(#mn == 2 and mn[1].kills == 2 and mn[1].wipes == 1 and mn[1].deaths == 2 and mn[1].dd == 80100, "my raids, newest first")
local ml = RS.MeLoot("4")
check(#ml == 1 and ml[1].src == "Boss two" and ml[1].i == 102, "my loot")
check(RS.Streak({ [RS.Week(now) - 1] = true, [RS.Week(now) - 2] = true, [RS.Week(now) - 4] = true }) == 2,
    "streak: none yet this week counts from last week, stops at a gap")

-- Old records fold into all-time totals, mine too, before they go.
local old = { k = "old@1", r = "bd", p = "d:5", at = now - 200 * DAY, nv = 1, pa = now - 200 * DAY, pi = 2, m = { me, "Bluey Heeler" },
    c = { "SHAMAN", "WARRIOR" }, ro = { "h", "t" }, x = {}, g = 0, l = { { i = 9, e = 1, c = "WARRIOR", q = 4 } },
    e = { { i = 1, n = "Boss one", s = now - 200 * DAY + 10, f = now - 200 * DAY + 110, o = 1, md = 100,
        cm = { { "MAGE", 3, 30000, 0 } } } } }
nights[old.k] = old
mine[old.k] = { r = "bd", at = old.at, p = { { i = 1, n = "Boss one", o = 1, s = old.e[1].s, f = old.e[1].f, dd = 50000, dead = 1 } }, l = { { i = 9, q = 4 } } }
local attBefore, epicBefore = T.attN or 0, (T.epicClass or {}).WARRIOR or 0
RN.Prune()
check(nights[old.k] == nil and mine[old.k] == nil, "a raid over 26 weeks old goes, and my record of it")
check(T.attN == attBefore + 1 and T.onTimeN == 1 and T.epicClass.WARRIOR == epicBefore + 1 and T.cmN.MAGE == 3,
    "folded: attendance, on time, epics by class, class meter sums")
local MT = RN.MineTotals()
check(MT.nights == 1 and MT.kills["bd:1"] == 1 and MT.dead["bd:1"] == 1 and near(MT.bestDps["bd:1"], 500) and MT.items == 1,
    "my all-time totals: a kill, a death, best 500 dps, an item")
check(RS.MeSummary("all").deaths == 3 and RS.MeSummary("all").items == 2, "all time on the You page adds my folded numbers")

-- The kept kill history (5 Dec): every pruned kill stays, for the boss graphs.
local H = RN.MineHist()
check(H["bd:1"] and #H["bd:1"] == 1 and H["bd:1"][1].secs == 100 and H["bd:1"][1].dd == 50000, "the pruned kill is in my kept history")
check(MT.nightsR.bd == 1 and MT.itemsR.bd == 1, "and my totals know which raid it was")
local hist = RS.MeBossHistory("bd:1", nil)
local seen, dup = {}, false
for _, k in ipairs(hist) do if seen[k.at] then dup = true end; seen[k.at] = true end
check(#hist == 3 and not dup and hist[1].at < hist[3].at and near(hist[1].dps, 500), "Boss one's history: 2 recent kills and the old one, oldest first, no doubles")
check(#RS.MeBossHistory("bd:1", now - 28 * DAY) == 2, "the period limits it")

-- After-fight numbers (6 Dec): tries, share of the group, death time, alive, bests, last vs best.
local rec = mine[A.k]
rec.p[2].gd, rec.p[2].gh, rec.p[2].ic, rec.p[2].ab = 80000, 10000, 3, 1200
rec.p[3].dt, rec.p[3].gd = 50, 120000
local h4 = RS.MeBossHistory("bd:1", now - 28 * DAY)
local kA, kB
for _, k in ipairs(h4) do if k.at == at + 400 then kA = k elseif k.at == B.at + 250 then kB = k end end
check(kA and kA.try == 2 and near(kA.share, 0.25) and near(kA.hshare, 0.5) and kA.ic == 3 and kA.ab == 1200 and kA.alive == 1,
    "Boss one in raid A: killed on try 2 (a wipe first), 25% of the damage, 50% of the healing, 3 interrupts, alive all fight")
check(kB and kB.try == 1 and kB.share == nil and kB.ic == nil, "raid B: first try; no group totals = no share, no interrupts given")
local k2 = RS.MeBossHistory("bd:2", now - 28 * DAY)[1]
check(k2 and k2.dt == 50 and near(k2.alive, 0.25) and near(k2.share, 0.5), "Boss two: died 50 s into a 200 s kill = alive 25%")
local S1 = RS.MeBossSum(h4)
check(S1.kills == 2 and near(S1.bestDps, 200) and S1.fastest == 100 and S1.firstTry == 1 and S1.tried == 2 and S1.ic == 3
    and near(S1.share, 0.25) and S1.last == h4[#h4], "summed: best 200 dps, fastest 1:40, 1 of 2 on the first try, the newest kill last")
check(H["bd:1"][1].w == 0, "the kept history remembers the tries too")

-- One raid at a time (the drop-down).
mine["hy@1"] = { r = "hy", at = now - 2 * DAY, p = { { i = 7, n = "Hyjal boss", o = 1, s = now - 2 * DAY + 10, f = now - 2 * DAY + 110, dd = 9000 } },
    l = { { i = 300, q = 4, b = "Hyjal boss" } } }
local raids = RS.MeRaids()
check(raids[1].key == "bd" and raids[2].key == "hy" and raids[3].key == "on", "the drop-down: the three raids first")
local sh = RS.MeSummary("4", "hy")
check(sh.nights == 1 and sh.kills == 1 and sh.items == 1 and sh.deaths == 0, "Hyjal only: 1 raid, 1 kill, 1 item")
check(RS.MeSummary("4", "bd").kills == 3, "Barrow only: its 3 kills")
check(#RS.MeBosses("4", "hy") == 1 and RS.MeBosses("4", "hy")[1].name == "Hyjal boss", "Hyjal's bosses only")
check(#RS.MeNights("4", "hy") == 1 and #RS.MeLoot("4", "hy") == 1 and RS.MeLoot("4", "hy")[1].i == 300, "Hyjal's raids and loot only")
local rr = RS.MeRaidRows("4")
check(#rr == 2 and rr[1].key == "bd" and rr[2].key == "hy" and rr[2].kills == 1, "All raids: a row per raid I have numbers for")
check(RS.MeSummary("all", "bd").nights == 3, "all time for one raid adds its folded raids")

-- Back up and restore (5 Dec): a code, wipe, restore = the same; never over newer; not another character's.
local code = RN.MeBackup()
local saved = {}
for k in pairs(mine) do saved[#saved + 1] = k end
for k in pairs(mine) do mine[k] = nil end
for k in pairs(H) do H[k] = nil end
local ok, recs, kills = RN.MeRestore(code)
local back = 0
for _ in pairs(RN.Mine()) do back = back + 1 end
check(ok and recs == #saved and back == #saved and kills == 1 and #RN.MineHist()["bd:1"] == 1, "restore puts every record and the kept kill back")
local ok2, recs2, kills2 = RN.MeRestore(code)
check(ok2 and recs2 == 0 and kills2 == 0, "restoring again adds nothing (no doubles)")
RN.Mine()["hy@1"].p[1].dd = 12345
RN.MeRestore(code)
check(RN.Mine()["hy@1"].p[1].dd == 12345, "a restore never replaces what's already here")
check(RN.MeRestore("rubbish") == false and select(2, RN.MeRestore("YNMYOU1:^1^Tjunk")) == "bad", "a broken code changes nothing")
local realMe = ns.me
ns.me = "Someone Else"
local other = RN.MeBackup()
ns.me = realMe
local okO, why = RN.MeRestore(other)
check(not okO and why == "other", "another character's code is refused")

-- Text.
check(RS.Dur(65) == "1:05" and RS.Dur(3725) == "1:02:05" and RS.Dur(nil) == "-", "durations")
check(RS.Big(1234567) == "1.2M" and RS.Big(45678) == "46k" and RS.Big(1500) == "1.5k" and RS.Big(812) == "812", "big numbers")
check(RS.Gold(5000000) == "500g" and RS.Gold(29000000) == "2,900g" and RS.Gold(12345670000) == "1,234,567g", "gold, with commas")
check(#ERRORS == 0, "no errors (" .. tostring(ERRORS[1]) .. ")")
