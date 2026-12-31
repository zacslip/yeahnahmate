-- The Raids tab, driven by clicks: Post a raid (raid, day, time, note), All raids / My raids, open a
-- raid, Sign up / Bench / Take me off with a role, the lineup (click to put In / take out), Cancel
-- (two clicks), someone else's raid (read-only lineup), the Calendar card that opens it, the Raid
-- roll view (my group, loot master pick, Start greyed during a boss fight), and the Loot list
-- (a raid roll's winner, shared; taking mine out with two right-clicks).
math.randomseed(13)
YeahNahMateDB = nil
FAKE.myRank = 4
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
-- The fake clock is in 2025 and fake guildies announce this build: no 10 Dec clear, any version records.
ns.RaidNight.FRESH_AT, ns.RaidNight.MIN_VER = 0, "0"
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
local function Msg(t) t.v = 1; return Ser:Serialize(t) end
local function Sent(t, from)
    local list = {}
    for i = (from or 1), #SENT do
        local ok, m = Ser:Deserialize(SENT[i].text)
        if ok and type(m) == "table" and m.t == t then list[#list + 1] = m end
    end
    return list
end
local R, Raids, L, UI, Cal = ns.ClanRoll, ns.Raids, ns.L, ns.UI, ns.Calendar
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
function UnitRace() return "Orc", "Orc", 2 end
Tick(15)
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION, ra = "Orc", ro = "t" }), "GUILD", "Bluey Heeler")
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION, ra = "Troll", ro = "h" }), "GUILD", "Bingo Heeler")
Tick(2)

UI.Open("raids")
Tick(1)
local p = UI.raidsPage
check(p and p.list:IsShown() and p.list.empty:IsShown(), "All raids shows, empty at first")

-- Post a raid.
p.post:Click(); Tick(1)
local f = p.formBox
check(f:IsShown() and p.formHelp:IsShown() and not p.list:IsShown(), "Post a raid opens the form")
f.save:Click(); Tick(1)
check(f.why:GetText():find(L.RAIDS_FORM_PICK, 1, true), "no raid picked: says so")
f.raidBtns[3]:Click(); Tick(1)
check(f.rd == "on" and f.size:GetText():find("40", 1, true), "Onyxia picked: 40 players")
f.dayUp:Click(); f.hourUp:Click(); Tick(1)
f.note:SetText("Fire resist please")
local before = #SENT
f.save:Click(); Tick(1)
local key = p.sel
local e = key and Cal.Store()[key]
check(e and e.k == "r" and e.rd == "on" and e.note == "Fire resist please", "Post raid makes the raid")
check(p.detail:IsShown() and p.lineup:IsShown() and not f:IsShown(), "and opens it")
check(p.detail.title:GetText():find("Onyxia's Lair", 1, true), "its title")
check(p.detail.gather:IsShown() and p.detail.handover:IsShown() and p.detail.cancel:IsShown(), "the poster's buttons")

-- Sign up as a healer.
p.detail.roleBtns[2]:Click(); Tick(1)
p.detail.signup:Click(); Tick(1)
check(Raids.StatusOf(e, ns.me) == "signed" and e.rs[ns.me].r == "h", "Sign up with the picked role")
check(not p.detail.signup:IsEnabled() and p.detail.bench:IsEnabled() and p.detail.off:IsEnabled(), "Sign up greyed once signed up")
check(p.detail.me:GetText():find(L.RAIDS_ME_SIGNED, 1, true), "says signed up")

-- Bluey signs up; I put Bluey In by clicking the name.
INJECT("YNM", Msg({ t = "RSVP", o = ns.me, id = e.id, at = Cal.NextAt(e), a = "y", r = "t", rv = GetServerTime() }), "GUILD", "Bluey Heeler")
Tick(1)
local row
for _, r in ipairs(p.lineup.rows) do if r.person and r.person.name == "Bluey Heeler" then row = r end end
check(row ~= nil, "Bluey shows in the lineup")
row:Click(); Tick(1)
check(Raids.StatusOf(e, "Bluey Heeler") == "in", "a click puts Bluey In")
check(p.lineup.title:GetText():find("1 / 40", 1, true), "lineup count")
local first = p.lineup.rows[1].left:GetText()
check(first:find(L.RAIDS_GROUP_IN, 1, true), "the In heading first")
for _, r in ipairs(p.lineup.rows) do if r.person and r.person.name == "Bluey Heeler" then row = r end end
row:Click(); Tick(1)
check(Raids.StatusOf(e, "Bluey Heeler") == "signed", "a second click takes Bluey out")

-- Back to the list: the raid row.
p.detail.back:Click(); Tick(1)
check(p.list:IsShown() and p.list.rows[1]:IsShown() and p.list.rows[1].name:GetText():find("Onyxia", 1, true), "Raids lists it")
check(p.list.rows[1].mine and p.list.rows[1].edge:IsShown(), "it's mine: a gold row with the gold edge")
check(#p.viewBtns == 5 and p.viewBtns[1]:GetText() == L.RAIDS_VIEW_ALL, "one Raids button (no My raids)")
p.list.rows[1]:Click(); Tick(1)
check(p.detail:IsShown() and p.sel == key, "clicking the row opens it")

-- Edit: the form comes back filled in.
p.detail.edit:Click(); Tick(1)
check(f:IsShown() and f.rd == "on" and f.note:GetText() == "Fire resist please", "Edit fills the form")
f.raidBtns[1]:Click(); Tick(1)
f.save:Click(); Tick(1)
check(e.rd == "bd" and e.title == "Barrow Deeps" and p.detail:IsShown(), "Save changes it to Barrow Deeps")

-- Someone else's raid: no lead buttons, no clicking names in.
INJECT("YNM", Msg({ t = "EVT", id = 777, ti = "Hyjal Summit", at = GetServerTime() + 5000, k = "r", rd = "hy", note = "", ev = GetServerTime() }), "GUILD", "Bluey Heeler")
Tick(1)
UI.OpenRaid("Bluey Heeler:777"); Tick(1)
check(p.sel == "Bluey Heeler:777" and p.detail:IsShown() and not p.detail.gather:IsShown(), "Bluey's raid: no lead buttons for me")
p.detail.bench:Click(); Tick(1)
local te = Cal.Store()["Bluey Heeler:777"]
check(Raids.StatusOf(te, ns.me) == "bench", "Bench")
for _, r in ipairs(p.lineup.rows) do if r.person and r.person.name == ns.me then row = r end end
row:Click(); Tick(1)
check(Raids.StatusOf(te, ns.me) == "bench", "clicking a name in someone else's raid does nothing")
p.detail.off:Click(); Tick(1)
check(Raids.StatusOf(te, ns.me) == nil, "Take me off")

-- The Calendar card opens it on the Raids tab.
UI.Open("calendar"); Tick(1)
local cp
for _, o in ipairs(CREATED) do if o.details and o.gatherFrame then cp = o end end
check(cp ~= nil, "the Calendar page")

-- Cancel: two clicks.
UI.OpenRaid(key); Tick(1)
p.detail.cancel:Click(); Tick(1)
check(not e.x and p.detail.cancel:GetText():find(L.RAIDS_CANCEL_SURE, 1, true), "one click asks Sure?")
p.detail.cancel:Click(); Tick(1)
check(e.x and p.list:IsShown(), "the second cancels it, back to the list")

-- Raid roll view: not in a group.
p.viewBtns[2]:Click(); Tick(1)
check(p.group:IsShown() and p.roll:IsShown() and p.group.empty:IsShown(), "Raid roll view: not in a group")
check(not p.roll.start:IsEnabled() and p.roll.title:GetText():find(L.RAIDS_VIEW_ROLL, 1, true), "Start greyed; titled Raid roll")
check(not p.roll.others:IsShown() and not p.roll.skip:IsShown(), "no clan ticks on the raid roll")

-- In a party I lead: my group shows; I pick Bluey as loot master.
FAKE.group, FAKE.party, FAKE.leader = 3, { "Bluey Heeler", "Bingo Heeler" }, true
FireEvent("GROUP_ROSTER_UPDATE"); Tick(1)
check(p.group.rows[1]:IsShown() and p.roll.start:IsEnabled(), "my group listed; I lead, so Start works")
for _, r in ipairs(p.group.rows) do if r.key == "Bluey Heeler" then row = r end end
row:Click(); Tick(1)
check(Raids.PickedLootMaster() == "Bluey Heeler" and row.name:GetText():find("MasterLooter", 1, true), "a click makes Bluey loot master")

-- A boss fight: Start greys out and says why.
FAKE.chatLocked = true
UI.Dirty(); Tick(1)
check(not p.roll.start:IsEnabled() and p.roll.status:GetText():find(L.ROLL_LOCKED, 1, true), "boss fight: Start waits")
FAKE.chatLocked = false
UI.Dirty(); Tick(1)
check(p.roll.start:IsEnabled(), "and comes back after")

-- Run a raid roll: the winner goes into Loot and to the guild.
p.roll.msg:SetText("MS")
local link = "|cffa335ee|Hitem:18205::::::::60:::::::|h[Eskhandar's Collar]|h|r"
p.roll.item:SetText(link)
before = #SENT
p.roll.start:Click(); Tick(1)
check(R.cur and R.cur.open and R.cur.race == Raids.ROLL, "Start runs a raid roll")
FireEvent("CHAT_MSG_SYSTEM", string.format(RANDOM_ROLL_RESULT, "Bingo Heeler", 91, 1, 100))
FireEvent("CHAT_MSG_SYSTEM", string.format(RANDOM_ROLL_RESULT, "Bluey Heeler", 40, 1, 100))
p.roll.stop:Click(); Tick(1)
check(R.cur.winner == "Bingo Heeler", "Bingo (a Troll) wins: no clan check")
local loot = Raids.Loot()
check(#loot == 1 and loot[1].winner == "Bingo Heeler" and loot[1].item == link and loot[1].roll == 91, "the win is in Loot")
local rlh = Sent("RLH", before + 1)
check(#rlh == 1 and rlh[1].w == "Bingo Heeler", "and sent to the guild")
-- Raids > Loot now lists the raid records' loot (11 Dec), not roll winners: the wins stay in the data.
p.viewBtns[3]:Click(); Tick(1)
check(p.loot:IsShown() and p.loot.table.empty:IsShown(), "the Loot view shows the records' loot (none yet)")

-- Someone else's win arrives; mine can be taken out, theirs can't.
INJECT("YNM", Msg({ t = "RLH", id = "9-1", i = "Onyxia Hide Backpack", w = "Bluey Heeler", n = 77, z = "Onyxia's Lair" }), "GUILD", "Bingo Heeler")
Tick(1)
check(#Raids.Loot() == 2, "a guildie's raid loot arrives")
local mine
for _, e in ipairs(Raids.Loot()) do if e.by == ns.me then mine = e end end
before = #SENT
Raids.RemoveLoot(mine.id); Tick(1)
check(#Raids.Loot() == 1 and #Sent("RLX", before + 1) == 1, "taking mine out tells the guild")
INJECT("YNM", Msg({ t = "RLX", id = "9-1" }), "GUILD", "Bluey Heeler"); Tick(1)
check(#Raids.Loot() == 1, "a removal from someone who didn't run it does nothing")
INJECT("YNM", Msg({ t = "RLX", id = "9-1" }), "GUILD", "Bingo Heeler"); Tick(1)
check(#Raids.Loot() == 0, "from whoever ran it, it goes")
-- Stats (the guild's raid stats, players by name since 12 Dec) and You (my own numbers): click through both.
do
    local RN = ns.RaidNight
    local now = GetServerTime()
    local nights = RN.Nights()
    -- Every text under a frame that's showing (to look for names).
    local function Texts(root)
        local out = {}
        for _, o in ipairs(CREATED) do
            if o._kind == "FontString" and type(o._text) == "string" and o._text ~= "" then
                local f, shown, inside = o, true, false
                while f do
                    if f._shown == false then shown = false end
                    if f == root then inside = true; break end
                    f = f._parent
                end
                if inside and shown then out[#out + 1] = o._text end
            end
        end
        return table.concat(out, "\n")
    end
    local at = now - 2 * 86400
    nights["a@1"] = { k = "a@1", r = "bd", at = at, nv = 1, m = { ns.me, "Bluey Heeler", "Bingo Heeler" },
        c = { "SHAMAN", "WARRIOR", "PRIEST" }, ro = { "h", "t", "h" }, x = {}, g = 300000, pa = at, pi = 3, ps = 4, p = "x",
        l = { { i = 5001, e = 2, c = "WARRIOR", q = 4 }, { i = 5002, e = 0, c = "PRIEST", q = 3 } },
        e = { { i = 1, n = "Boss one", s = at + 60, f = at + 120, o = 0, dn = 3 },
              { i = 1, n = "Boss one", s = at + 600, f = at + 700, o = 1, md = 100, dd = 90000, hd = 20000, dn = 1,
                cm = { { "WARRIOR", 3, 60000, 0 }, { "PRIEST", 1, 1000, 20000 } } } } }
    -- Every player's meter row on both pulls (12 Dec).
    local A1 = nights["a@1"]
    A1.e[1].pm = RN.EncodeRows(A1, { { name = "Bluey Heeler", class = "WARRIOR", dd = 6000, hd = 0, td = 30000, dn = 1 },
        { name = "Bingo Heeler", class = "PRIEST", dd = 600, hd = 12000, td = 3000, dn = 1 } })
    A1.e[2].pm = RN.EncodeRows(A1, { { name = "Bluey Heeler", class = "WARRIOR", dd = 40000, hd = 0, td = 50000, dn = 0 },
        { name = "Bingo Heeler", class = "PRIEST", dd = 1000, hd = 20000, td = 5000, dn = 1 },
        { name = "Chilli Outsider", class = "MAGE", dd = 49000, hd = 0, td = 2000, dn = 0 } })
    nights["b@1"] = { k = "b@1", r = "bd", p = "y", at = at - 7 * 86400, nv = 1, m = { "Bingo Heeler" }, c = { "PRIEST" }, ro = { "h" },
        x = {}, l = {}, g = 0, e = { { i = 1, n = "Boss one", s = at - 7 * 86400, f = at - 7 * 86400 + 150, o = 1 } } }
    RN.Mine()["a@1"] = { r = "bd", at = at, p = { { i = 1, n = "Boss one", o = 1, s = at + 600, f = at + 700, dd = 30000, hd = 100, td = 500, dead = 1 } },
        l = { { i = 5003, q = 4, b = "Boss one" } } }
    check(#p.viewBtns == 5 and p.viewBtns[4]:GetText() == L.RAIDS_VIEW_STATS and p.viewBtns[5]:GetText() == L.RAIDS_VIEW_YOU,
        "the bar: Raids, Raid roll, Loot, Stats, You")
    p.viewBtns[4]:Click(); Tick(1)
    local st = p.stats
    check(st:IsShown() and st.ov:IsShown() and not st.rp:IsShown() and not p.loot:IsShown() and not p.you:IsShown(), "Stats opens on the overview")
    local o = st.ov
    o.range[2]:Click(); Tick(1)
    check(o.tiles[1].value:GetText() == "2" and o.tiles[2].value:GetText() == "2" and o.tiles[4].value:GetText() == "1",
        "4 weeks: 2 raids, 2 kills, 1 wipe")
    check(o.tiles[3].value:GetText() == "100%" and o.tiles[5].value:GetText() == "1", "attendance 100%, 1 epic")
    o.range[1]:Click(); Tick(1)
    check(o.tiles[1].value:GetText() == "1" and o.tiles[1].delta:GetText():find(L.RSTATS_SAME, 1, true), "This reset: 1 raid, same as the reset before")
    check(o.cards[1].bosses:GetText():find("1 / 1", 1, true) and o.cards[2].status:GetText():find(L.RSTATS_NOT_YET, 1, true),
        "cards: Barrow 1/1 this reset, Hyjal not raided yet")
    -- Every lower panel.
    for i = 1, #o.tabBtns do
        o.tabBtns[i]:Click(); Tick(1)
        local name = o.TABS[i]
        local f = o[name].frame or o[name]
        check(f:IsShown(), "overview panel " .. name .. " shows")
    end
    o.tabBtns[1]:Click(); Tick(1)
    check(o.recent.rows[1]:IsShown() and o.recent.rows[1].cells[2]:GetText():find("Barrow Deeps", 1, true), "Recent raids lists Barrow")
    -- Boss bests: the top DPS and HPS by name; a click opens the boss's page.
    o.tabBtns[6]:Click(); Tick(1)
    local brow = o.bests.rows[1]
    check(o.bests.frame:IsShown() and brow:IsShown() and brow.cells[1]:GetText() == "Boss one"
        and brow.cells[5]:GetText():find("Chilli Outsider", 1, true) and brow.cells[6]:GetText():find("Bingo Heeler", 1, true),
        "Boss bests: Boss one, top DPS Chilli Outsider (not in the guild), top HPS Bingo")
    brow:Click(); Tick(1)
    local bp = st.bp
    check(bp:IsShown() and not o:IsShown() and bp.title:GetText():find("Boss one", 1, true), "a boss opens its page")
    check(bp.kills.rows[1]:IsShown() and not bp.kills.rows[2]:IsShown() and bp.players.rows[1]:IsShown()
        and bp.players.rows[1].cells[1]:GetText():find("Chilli Outsider", 1, true) and bp.players.rows[3]:IsShown(),
        "its kill this reset, and the three players, best DPS first")
    bp.players.heads[5].button:Click(); Tick(1)
    check(ns.settings.raidBossSort == "bestHps" and bp.players.rows[1].cells[1]:GetText():find("Bingo Heeler", 1, true),
        "a click on Best HPS sorts by it")
    bp.kills.rows[1]:Click(); Tick(1)
    check(st.rp:IsShown() and st.night == "a@1" and st.pull == 2 and st.rp.whole:IsShown(), "a kill opens its raid with that fight picked")
    st.rp.back:Click(); Tick(1)
    check(bp:IsShown() and st.night == nil, "< Boss goes back to the boss page")
    bp.back:Click(); Tick(1)
    check(o:IsShown() and not bp:IsShown() and st.boss == nil, "< Overview from the boss page")
    o.tabBtns[1]:Click(); Tick(1)
    local text
    -- Open the raid.
    o.recent.rows[1]:Click(); Tick(1)
    local r = st.rp
    check(r:IsShown() and not o:IsShown() and r.title:GetText():find("Barrow Deeps", 1, true), "a row opens that raid")
    check(r.tiles[3].value:GetText() == "1" and r.tiles[4].value:GetText() == "4" and r.tiles[6].value:GetText() == "1", "its tiles: 1 wipe, 4 deaths, 1 epic")
    check(r.tl.segs[1]:IsShown() and r.tl.segs[2]:IsShown(), "the timeline has the wipe and the kill")
    check(r.prev:IsEnabled() and not r.next:IsEnabled(), "an older raid to step back to, nothing newer")
    for i = 1, #r.tabBtns do
        r.tabBtns[i]:Click(); Tick(1)
        check(#ERRORS == 0, "report tab " .. r.TABS[i] .. " shows (" .. tostring(ERRORS[1]) .. ")")
    end
    r.tabBtns[3]:Click(); Tick(1)
    -- Whole raid: both pulls added up. Bluey 46000 over 160 s, Bingo 1600, Chilli 49000 over 100 s.
    local function Who(i) return r.meter.rows[i]:IsShown() and r.meter.rows[i].cells[1]:GetText() or "" end
    check(Who(1):find("Chilli Outsider", 1, true) and Who(2):find("Bluey Heeler", 1, true) and Who(3):find("Bingo Heeler", 1, true)
        and not r.meter.rows[4]:IsShown(), "damage & healing: everyone by name, best DPS first (490, then 287)")
    local function Plain(t) return ((t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local function Cell(i, j) return Plain(r.meter.rows[i].cells[j]:GetText()) end
    check(Cell(2, 4) == "46k" and Cell(2, 6) == "80k", "Bluey: 46k damage, 80k taken")
    -- 23 Dec (option D): every number has its own bar, the sorted column bright, the rest grey.
    local allBars = true
    for j = 2, 6 do allBars = allBars and r.meter.rows[1].bars[j]:IsShown() end
    check(allBars, "every number column has its own bar")
    check(r.meter.rows[1].cells[2]:GetText():find("|cffffffff", 1, true) and r.meter.rows[1].cells[3]:GetText():find("|cffb0b0b0", 1, true),
        "the sorted column (DPS) is bright, the others grey")
    check(#r.meter.seps == 5 and r.meter.seps[1]:IsShown(), "thin lines split the number columns")
    r.meter.heads[3].button:Click(); Tick(1)
    check(ns.settings.raidPlayerSort == "hps" and Who(1):find("Bingo Heeler", 1, true), "a click on HPS sorts by it")
    r.meter.heads[2].button:Click(); Tick(1)
    -- Pick the wipe on the timeline: the tiles and the players are that fight's.
    r.tl.segs[1]:Click(); Tick(1)
    check(st.pull == 1 and r.whole:IsShown() and r.showing:GetText():find("pull 1 of 2", 1, true)
        and r.tiles[2].value:GetText():find(L.RSTATS_WIPE, 1, true) and r.tiles[3].value:GetText() == "3",
        "a click on the wipe picks it: Wipe, 3 deaths")
    check(Who(1):find("Bluey Heeler", 1, true) and Who(2):find("Bingo Heeler", 1, true) and not r.meter.rows[3]:IsShown(),
        "the players in that fight only")
    r.tl.segs[1]:Click(); Tick(1)
    check(st.pull == nil and not r.whole:IsShown(), "a second click: the whole raid again")
    r.tl.segs[2]:Click(); Tick(1)
    check(st.pull == 2 and r.tiles[2].value:GetText():find(L.RSTATS_KILL, 1, true), "the kill picked")
    r.tabBtns[4]:Click(); Tick(1)
    check(r.loot.rows[1]:IsShown() and not r.loot.rows[2]:IsShown() and r.lootCounts:GetText():find("1 items from this fight", 1, true),
        "loot follows the picked fight: the kill's one item")
    local wasPeriod = ns.settings.raidStatsPeriod
    ns.settings.raidStatsPeriod = "4"                         -- two Barrow raids in range
    r.scope:SetChecked(true); r.scope:Click(); Tick(1)
    check(not r.lootCounts:GetText():find("from this fight", 1, true), "All raids ticked: every raid's loot, the pick doesn't apply")
    r.scope:SetChecked(false); r.scope:Click(); Tick(1)
    ns.settings.raidStatsPeriod = wasPeriod
    r.whole:Click(); Tick(1)
    check(st.pull == nil, "Whole raid goes back")
    -- A record whose only kill has no length (a backup kill): no timeline, but a picked fight still
    -- shows Whole raid, so there's a way back.
    nights["c@1"] = { k = "c@1", r = "bd", p = "z", at = at - 1000, nv = 1, m = { ns.me }, c = { "SHAMAN" }, ro = { "h" }, x = {}, l = {}, g = 0,
        e = { { i = 2, n = "Boss two", s = at - 900, f = at - 900, o = 1, b = 1 } } }
    st.OpenNight("c@1", 1); Tick(1)
    check(r.whole:IsShown() and r.showing:GetText():find("Boss two", 1, true) and not r.tl.pick:IsShown(),
        "no timeline: Showing and Whole raid still there")
    r.whole:Click(); Tick(1)
    check(st.pull == nil and not r.whole:IsShown(), "and Whole raid goes back")
    nights["c@1"] = nil
    st.OpenNight("a@1"); Tick(1)
    r.tabBtns[4]:Click(); Tick(1)
    check(r.loot.rows[1]:IsShown() and r.loot.rows[2]:IsShown() and r.lootCounts:GetText():find("2 items", 1, true), "loot: both items")
    r.filterBtns[3]:Click(); Tick(1)
    check(r.loot.rows[1]:IsShown() and not r.loot.rows[2]:IsShown(), "Trash filter: one")
    r.filterBtns[1]:Click(); Tick(1)
    nights["b@1"].l = { { i = 5009, e = 1, c = "PRIEST", q = 4 } }
    ns.settings.raidStatsPeriod = "4"
    r.scope:SetChecked(true); r.scope:Click(); Tick(1)
    check(ns.settings.raidLootAll and r.lootCounts:GetText():find("3 items", 1, true), "All raids ticked: the raid before's loot too")
    r.scope:SetChecked(false); r.scope:Click(); Tick(1)
    check(r.lootCounts:GetText():find("2 items", 1, true), "unticked: this raid only")
    r.prev:Click(); Tick(1)
    check(st.night == "b@1" and r.next:IsEnabled(), "< steps to the raid before")
    r.back:Click(); Tick(1)
    check(st.ov:IsShown() and st.night == nil, "< Overview goes back")
    -- You.
    p.viewBtns[5]:Click(); Tick(1)
    local y = p.you
    check(y:IsShown() and not st:IsShown(), "You shows")
    y.range[2]:Click(); Tick(1)
    check(y.tiles[1].value:GetText() == "1" and y.tiles[2].value:GetText() == "1" and y.tiles[4].value:GetText() == "1"
        and y.tiles[5].value:GetText() == "1", "my tiles: 1 raid, 1 kill, 1 death, 1 item")
    -- Bosses, All raids: the raid's gold row first (click folds it), its bosses under it.
    y.tabBtns[2]:Click(); Tick(1)
    check(y.bosses.frame:IsShown() and y.bosses.rows[1]:IsShown() and y.bosses.rows[1].data.mine and y.bosses.rows[2]:IsShown()
        and y.bosses.rows[2].cells[3]:GetText() == "300", "my raid row, then my Boss one under it: 300 damage a second")
    check(y.bosses.rows[2].cells[8]:GetText():find(L.RYOU_GRAPH_LINK, 1, true) and y.bosses.rows[1].cells[8]:GetText() == ""
        and y.bossHint:IsShown(), "a boss row ends in > (a raid row doesn't), and the hint line shows")
    y.bosses.rows[1]:Click(); Tick(1)
    check(not y.bosses.rows[2]:IsShown(), "clicking the raid row folds its bosses away")
    y.bosses.rows[1]:Click(); Tick(1)
    check(y.bosses.rows[2]:IsShown(), "and again unfolds them")
    -- A boss: its history (graph, kills, tiles), the line ticks, < Back.
    y.bosses.rows[2]:Click(); Tick(1)
    check(y.detail:IsShown() and not y.bosses.frame:IsShown() and y.detail.kills.rows[1]:IsShown()
        and y.detail.kills.rows[1].cells[4]:GetText() == "300" and y.detail.tiles[2].value:GetText() == "300"
        and not y.tiles[1]:IsShown(), "a boss opens its history: its kill, 300 dps, its own tiles")
    check(y.detail.tiles[4].value:GetText() == "300" and y.detail.tiles[1].delta:GetText():find("wipes", 1, true)
        and y.detail.kills.rows[1].cells[2]:GetText():find("1", 1, true), "best 300, the wipes line, first try")
    y.detail.checks[1]:SetChecked(false); y.detail.checks[1]:Click(); Tick(1)
    check(ns.settings.raidYouLines.dps == false and not y.detail.checks[1]:GetChecked(), "untick DPS: its line goes (and stays off)")
    y.detail.checks[1]:SetChecked(true); y.detail.checks[1]:Click(); Tick(1)
    check(ns.settings.raidYouLines.dps == nil, "tick it: back")
    check(#ERRORS == 0, "the graph draws (" .. tostring(ERRORS[1]) .. ")")
    text = Texts(y)
    check(not text:find("Heeler", 1, true), "no other player's name on a boss's history")
    y.tabBtns[1]:Click(); Tick(1)
    check(not y.detail:IsShown(), "another tab leaves the boss")
    -- Overview, All raids: a row per raid; click one = that raid in the drop-down.
    check(y.raidRows.frame:IsShown() and y.raidRows.rows[1]:IsShown() and y.raidRows.rows[1].cells[1]:GetText():find("Barrow Deeps", 1, true)
        and y.nightsAll.rows[1]:IsShown(), "Overview: my raid row and my raid dates")
    check(y.raidBtn:GetText():find(L.RYOU_ALL_RAIDS, 1, true), "the drop-down starts on All raids")
    y.raidRows.rows[1]:Click(); Tick(1)
    check(ns.settings.raidYouRaid == "bd" and y.raidBtn:GetText():find("Barrow Deeps", 1, true) and y.nights.frame:IsShown()
        and not y.raidRows.frame:IsShown(), "clicking it picks Barrow Deeps: its raid dates only")
    y.tabBtns[2]:Click(); Tick(1)
    check(y.bosses.rows[1]:IsShown() and not y.bosses.rows[1].data.mine, "one raid: its bosses, no raid rows")
    -- The drop-down itself: All raids again.
    y.raidBtn:Click(); Tick(1)
    check(y.raidMenu:IsShown() and y.raidMenu.rows[1].text:GetText() == L.RYOU_ALL_RAIDS, "the drop-down lists All raids first")
    y.raidMenu.rows[1]:Click(); Tick(1)
    check(ns.settings.raidYouRaid == nil and not y.raidMenu:IsShown(), "picking All raids")
    y.tabBtns[3]:Click(); Tick(1)
    check(y.loot.rows[1]:IsShown() and y.loot.rows[1].data.item == 5003, "my loot, with its item tooltip")
    -- Back up: the panel and a code.
    y.backupBtn:Click(); Tick(1)
    check(y.backup:IsShown() and not y.loot.frame:IsShown(), "Back up opens its panel")
    ns.settings.raidYouTab = "nights"; UI.Dirty(); Tick(1)
    y.backupBtn:Click(); Tick(1)
    check(not y.backup:IsShown() and y.raidRows.frame:IsShown(), "an old Raids tab setting opens Overview")
    text = Texts(y)
    check(not text:find("Heeler", 1, true), "no other player's name on the You page")
    -- An old Attendance setting opens You.
    ns.settings.raidView = "att"; UI.Dirty(); Tick(1)
    check(p.you:IsShown() and p.viewBtns[5].sel:IsShown(), "a saved Attendance view opens You")
    -- Stats again from a raid report: back to the overview.
    p.viewBtns[4]:Click(); Tick(1)
    st.OpenNight("a@1"); Tick(1)
    p.viewBtns[4]:Click(); Tick(1)
    check(st.ov:IsShown(), "Stats again: back to the overview")
    -- Boss drops (Zacslip 10 Dec): rare and better from bosses in guild raids, no looter (master loot).
    st.ov.tabBtns[5]:Click(); Tick(1)
    local dr = st.ov.drops
    check(dr.frame:IsShown() and dr.rows[1]:IsShown() and dr.rows[2]:IsShown() and not dr.rows[3]:IsShown()
        and dr.rows[1].data.item == 5001 and dr.rows[1].cells[2]:GetText() == "Boss one", "Boss drops: the two boss epics (newest first), not the trash rare")
    text = Texts(st)
    check(not text:find("Heeler", 1, true), "no names on Boss drops")
    -- Another raid of mine (a pug): not in the guild stats, on You > Other raids; it opens the same view.
    nights["c@1"] = { k = "c@1", r = "on", at = now - 86400, nv = 1, mine = true, m = { ns.me }, c = { "SHAMAN" }, ro = { "" },
        x = { "MAGE", "ROGUE" }, g = 123456, l = { { i = 5010, e = 0, c = "MAGE", q = 1, w = "Bluey Heeler" } },
        e = { { i = 1084, n = "Onyxia", s = now - 86400 + 60, f = now - 86400 + 300, o = 0 } } }
    local inGuild = false
    for _, x in ipairs(RN.List()) do if x.k == "c@1" then inGuild = true end end
    check(not inGuild, "a pug isn't in the guild's list")
    p.viewBtns[5]:Click(); Tick(1)
    y.tabBtns[4]:Click(); Tick(1)
    check(y.others.frame:IsShown() and y.others.rows[1]:IsShown() and y.others.rows[1].cells[2]:GetText():find("Onyxia", 1, true)
        and not y.others.rows[2]:IsShown() and y.others.rows[1].cells[6]:GetText() == "12g" and not y.raidBtn:IsShown(),
        "You > Other raids: my Onyxia pug only, its gold; no raid drop-down there")
    y.others.rows[1]:Click(); Tick(1)
    local r2 = st.rp
    check(st:IsShown() and r2:IsShown() and st.night == "c@1" and r2.back:GetText() == L.RYOU_BACK_YOU
        and not r2.prev:IsEnabled() and not r2.next:IsEnabled(), "clicking it opens the raid view: < You, no stepping")
    r2.tabBtns[4]:Click(); Tick(1)
    check(r2.loot.rows[1]:IsShown() and r2.loot.rows[1].data.item == 5010, "its loot: everything picked up (a white too)")
    r2.back:Click(); Tick(1)
    check(p.you:IsShown() and st.night == nil and y.others.frame:IsShown(), "< You goes back to Other raids")
    nights["c@1"] = nil
    ns.settings.raidYouTab = "overview"
    nights["a@1"], nights["b@1"], RN.Mine()["a@1"] = nil, nil, nil
    p.viewBtns[1]:Click(); Tick(1)
end

-- Raids while a raid is open: back to the list (even when that view is already picked).
do
    local k = ns.Raids.Post({ rd = "bd", at = GetServerTime() + 9000 })
    p.viewBtns[1]:Click(); Tick(1)
    p.sel = k; UI.Dirty(); Tick(1)
    check(p.detail:IsShown() and not p.list:IsShown(), "a raid is open")
    p.viewBtns[1]:Click(); Tick(1)
    check(p.sel == nil and p.list:IsShown() and not p.detail:IsShown(), "Raids again: back to the list")
    p.post:Click(); Tick(1)
    p.viewBtns[1]:Click(); Tick(1)
    check(not p.formBox:IsShown() and p.list:IsShown(), "and out of the post form")
    ns.Raids.Cancel(k)
    -- A saved "My raids" setting opens Raids.
    ns.settings.raidView = "mine"; UI.Dirty(); Tick(1)
    check(p.list:IsShown() and p.viewBtns[1].sel:IsShown(), "an old My raids setting opens Raids")
end

-- Raids > Teams is on (9 Dec) but with no Discord raids heard of: no Teams button, nothing about Discord,
-- Raid-Helper or the Raid Link app on any Raids view (but the list's warning to trust Discord), and a
-- saved Teams view opens Raids.
do
    check(ns.RaidTeams.On() and #ns.RaidTeams.Raids() == 0, "Teams is on, no Discord raids yet")
    for _, b in ipairs(p.viewBtns) do check(b:GetText() ~= L.RAIDS_VIEW_TEAMS, "no Teams button") end
    ns.settings.raidView = "teams"; UI.Dirty(); Tick(1)
    check(p.list:IsShown() and p.viewBtns[1].sel:IsShown(), "a saved Teams view opens Raids")
    local seen = {}
    for i = 1, #p.viewBtns do
        p.viewBtns[i]:Click(); Tick(1)
        for _, o in ipairs(CREATED) do
            local f, shown, inside = o, true, false
            while f do
                if f._shown == false then shown = false end
                if f == p then inside = true; break end
                f = f._parent
            end
            if inside and shown and o._kind == "FontString" and type(o._text) == "string"
                and not o._text:find(L.RAIDS_LIST_WARN, 1, true) then        -- (the list's warning: on purpose)
                local low = o._text:lower()
                for _, w in ipairs({ "discord", "raid-helper", "raid link" }) do
                    if low:find(w, 1, true) then seen[#seen + 1] = o._text end
                end
            end
        end
    end
    check(#seen == 0, "no Discord / Raid-Helper / Raid Link text on any Raids view (" .. tostring(seen[1]) .. ")")
    p.viewBtns[1]:Click(); Tick(1)
end

-- The warning (trust Discord) only shows in a guild with its raids on Discord.
check(UI.raidsPage.list.warn and not UI.raidsPage.list.warn:IsShown(), "raids posted here: no word of Discord on the list")
ns.RaidTeams.ON = true
ns.GuildData().board = ns.GuildData().board or {}
ns.GuildData().board.feat = { off = {}, rm = "d", by = "Chilli Heeler", ev = 5 }
UI.Open("raids"); Tick(1); UI.Dirty(); Tick(1)
check(UI.raidsPage.list.warn:IsShown() and UI.raidsPage.list.warn:GetText():find(L.RAIDS_LIST_WARN, 1, true)
    and not UI.raidsPage.post:IsEnabled(), "raids on Discord: the list warns that it may be wrong (trust Discord), no posting")
check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
