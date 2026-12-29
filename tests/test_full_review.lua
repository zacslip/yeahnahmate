-- The full code review of 29 Dec: ten fixes. Claims reach a poster who was offline; every applicant and
-- every clan can be seen; a meeting or gathering lives through the organiser's /reload; group members are
-- matched to the roster; a raid counts once in the all-time totals; a copy can't rewrite who recruited
-- someone; a typed amount stays with its recipe; a status stays up; the take-off menu fits its panel.
math.randomseed(29)
YeahNahMateDB = nil
FAKE.myRank = 0
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
local function Msg(t) t.v = 1; return Ser:Serialize(t) end
local function Sent(t, from)
    local list = {}
    for i = (from or 1), #SENT do
        local ok, m = Ser:Deserialize(SENT[i].text)
        if ok and type(m) == "table" and m.t == t then m._target, m._channel = SENT[i].target, SENT[i].channel; list[#list + 1] = m end
    end
    return list
end
local UI, L = ns.UI, ns.L
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
local function Hello(who, ask) INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION, ask = ask }), ask and "GUILD" or "WHISPER", who) end
for _, who in ipairs({ "Bluey Heeler", "Bingo Heeler", "Chilli Heeler" }) do Hello(who) end
Tick(70)
local now = GetServerTime()

---------------------------------------------------------------------------------------------------
-- 1. "I'll make it" while the poster is offline.
local R = ns.Requests
INJECT("YNM", Msg({ t = "RQ", id = 5, ev = now, it = "Linen Bag", n = 1, u = now + 86400 }), "GUILD", "Bluey Heeler")
Tick(1)
R.Claim("Bluey Heeler:5", true)
Tick(2)
local before = #SENT
Hello("Bluey Heeler", true)
Tick(15)
local cl = Sent("CL", before + 1)
check(#cl == 1 and cl[1]._target == "Bluey Heeler" and cl[1]._channel == "WHISPER" and cl[1].id == 5 and cl[1].x == nil,
    "the poster logs in: my claim is whispered to them")
R.Claim("Bluey Heeler:5", false)
Tick(61)
before = #SENT
Hello("Bluey Heeler")
Tick(15)
cl = Sent("CL", before + 1)
check(#cl == 1 and cl[1].x == true, "taken back meanwhile: they hear that")
-- Their own copy still lists me (they were offline): it doesn't put me back.
INJECT("YNM", Msg({ t = "RQ", id = 5, ev = now, it = "Linen Bag", n = 1, u = now + 86400, cl = { ns.me } }), "WHISPER", "Bluey Heeler")
Tick(61)
before = #SENT
Hello("Bluey Heeler")
Tick(15)
cl = Sent("CL", before + 1)
check(#cl == 1 and cl[1].x == true and not R.Store()["Bluey Heeler:5"].cl[ns.me], "their old list doesn't put me back on it")
before = #SENT
Hello("Bingo Heeler", true)
Tick(15)
check(#Sent("CL", before + 1) == 0, "someone else logs in: nothing")
local mineKey
R.Post(nil, "Copper Sword", 1, "")
for k, r in pairs(R.Store()) do if r.owner == ns.me then mineKey = k end end
local myReq = R.Store()[mineKey]
local claimed = 0
ns.Listen("REQUEST_CLAIMED", function() claimed = claimed + 1 end)
INJECT("YNM", Msg({ t = "CL", o = ns.me, id = myReq.id }), "WHISPER", "Bingo Heeler")
INJECT("YNM", Msg({ t = "CL", o = ns.me, id = myReq.id }), "WHISPER", "Bingo Heeler")
INJECT("YNM", Msg({ t = "CL", o = "Bluey Heeler", id = 5 }), "WHISPER", "Chilli Heeler")
Tick(1)
check(myReq.cl["Bingo Heeler"] and claimed == 1, "a whispered claim on my request counts, with one pop-up")
check(not (R.Store()["Bluey Heeler:5"].cl or {})["Chilli Heeler"], "a whisper about someone else's request doesn't")

---------------------------------------------------------------------------------------------------
-- 2 and 4. Seven sign-ups for my group, one of them in the party with only a first name.
local D = ns.Dungeons
for i = 1, 7 do
    FAKE.roster[#FAKE.roster + 1] = { "Mate" .. i .. " Heeler", "Member", 3, 60, "Mage", "Orgrimmar", "", "", true, 0, "MAGE", 0, 0, false, false, 3, "Player-6797-0000010" .. i }
end
FireEvent("GUILD_ROSTER_UPDATE"); Tick(15)
D.Post("rfc", "h", { t = 1, h = 0, d = 3 }, "")
for i = 1, 7 do
    INJECT("YNM", Msg({ t = "SIGN", id = D.MyGroup().id, r = i == 1 and "t" or "d" }), "WHISPER", "Mate" .. i .. " Heeler")
    Tick(2)
end
local realName = UnitName
UnitName = function(u) if u == "party1" then return "Mate1" end return realName(u) end
FAKE.group = 2
FireEvent("GROUP_ROSTER_UPDATE"); Tick(1)
local apps = D.Applicants()
check(#apps == 7 and apps[1].name == "Mate2 Heeler" and apps[7].name == "Mate1 Heeler" and apps[7].joined,
    "in the party by first name only: joined, and listed after those still waiting")
check(D.Wanted().t == 0, "their place is filled")
check(ns.Map.groupUnit["Mate1 Heeler"] == "party1", "the map knows them too")
UI.Open("dungeons"); Tick(1)
local function List(first)
    for _, o in ipairs(CREATED) do
        if o._kind == "ScrollFrame" and o:IsVisible() then
            local l = {}
            for _, r in ipairs(CREATED) do if r.who and r.decline and r:IsVisible() then l[#l + 1] = r.who end end
            if #l > 0 then return o, l end
        end
    end
end
local sf, shown = List()
check(shown and shown[1] == "Mate2 Heeler" and #shown == 6, "the group page: a screenful of them")
if sf then
    sf.GetVerticalScroll = function() return 999 end
    sf._scripts.OnVerticalScroll(sf, 999)
    local seen = {}
    for _, w in ipairs(select(2, List())) do seen[w] = true end
    check(seen["Mate7 Heeler"] and seen["Mate1 Heeler"], "scrolled down: the last ones, too")
end
UnitName = realName
FAKE.group = 0
FireEvent("GROUP_ROSTER_UPDATE"); Tick(1)
D.Close()

---------------------------------------------------------------------------------------------------
-- 5. Two guildies' copies of one raid, both past the keep time.
local RN = ns.RaidNight
local DAY = 86400
local function Night(k, by, age, pulls)
    local at = now - age * DAY
    local n = { k = k, r = "bd", p = "d:77", at = at, nv = 1, m = { by }, c = { "MAGE" }, ro = { "d" }, x = {}, g = 0, l = {}, e = {} }
    for i = 1, pulls do n.e[i] = { i = i, n = "Boss " .. i, s = at + i * 600, f = at + i * 600 + 100, o = 1 } end
    RN.Nights()[k] = n
end
local T = RN.Totals()
local was = (T.nights or {}).bd or 0
Night("a@1", "Bluey Heeler", RN.KEEP_DAYS + 0.2, 1)
Night("b@1", "Bingo Heeler", RN.KEEP_DAYS - 0.2, 2)
check(RN.Prune() == 0 and RN.Nights()["a@1"] and ((T.nights or {}).bd or 0) == was, "one copy still young: the raid waits")
RN.Nights()["b@1"].at = now - (RN.KEEP_DAYS + 0.1) * DAY
check(RN.Prune() == 2 and not next(RN.Nights()), "both old: both go")
check(T.nights.bd == was + 1 and T.kills["bd:1"] == 1 and T.kills["bd:2"] == 1, "counted once, from the fuller copy")

---------------------------------------------------------------------------------------------------
-- 6. Who recruited whom: a copy can't replace the recruit's own word, or speak for me.
local Rec = ns.Recruit
local claims = Rec.Store().claims
INJECT("YNM", Msg({ t = "RCL", by = "Bluey Heeler", at = now - 500 }), "GUILD", "Bingo Heeler")
Tick(1)
Rec.AskAll()
local asked = Sent("REQ")
local peer
for _, m in ipairs(asked) do if m.w == "RCT" then peer = m._target end end
local function AskedBy(msg) for _, who in ipairs({ "Bluey Heeler", "Bingo Heeler", "Chilli Heeler" }) do INJECT("YNM", Msg(msg), "WHISPER", who) end Tick(1) end
check(peer ~= nil or next(ns.Comm.users), "(I asked a guildie for what they hold)")
AskedBy({ t = "RCL", o = "Bingo Heeler", by = "Chilli Heeler", at = 1, fx = 1 })
check(claims["Bingo Heeler"].by == "Bluey Heeler", "a made-up copy doesn't replace Bingo's own answer")
AskedBy({ t = "RCL", o = ns.me, by = "Chilli Heeler", at = 1 })
check(claims[ns.me] and Rec.CanFix(), "a new PC: a copy brings my answer back, mine to change")
local passed = 0
for _, m in ipairs(Rec.Mine and Rec.Mine() or {}) do if m.t == "RCL" then passed = passed + 1 end end
check(passed == 0, "not sent on as my own word")
AskedBy({ t = "RCL", o = ns.me, by = "Bingo Heeler", at = 0, fx = 1 })
check(claims[ns.me].by == "Chilli Heeler", "another copy doesn't change it")
claims[ns.me] = nil
AskedBy({ t = "RCL", o = "Bandit Heeler", by = "Chilli Heeler", at = 5, fx = 1 })
check(claims["Bandit Heeler"] and claims["Bandit Heeler"].by == "Chilli Heeler", "a copy about someone I haven't heard from still counts")
INJECT("YNM", Msg({ t = "RCL", by = "Bluey Heeler", at = now - 400 }), "GUILD", "Bandit Heeler")
Tick(1)
check(claims["Bandit Heeler"].by == "Bluey Heeler", "until they say so themselves")

---------------------------------------------------------------------------------------------------
-- 7. An amount typed for one recipe, then the list moves under it.
local Shop, SU = ns.Shop, ns.ShopUI
for i = 1, 8 do Shop.Add(3000 + i) end
SU.Open()
Tick(1)
local win = SU.Win()
win.offset = 0; SU.Refresh()
local box, rid
for _, r in ipairs(win.rows) do if not box and r.line and r.line.kind == "amount" then box, rid = r.amount, r.line.e.rid end end
box:SetFocus()
if box._scripts.OnEditFocusGained then box._scripts.OnEditFocusGained(box) end
box:SetText("20")
SU.Scroll(3)
if FAKE.focus == box then box._scripts.OnEditFocusLost(box) end
local wrong = 0
for _, e in ipairs(Shop.List()) do if e.rid ~= rid and e.n ~= 1 then wrong = wrong + 1 end end
check(Shop.List()[Shop.Find(rid)].n == 20 and wrong == 0, "scrolled while typing: 20 of the recipe it was typed for")
SU.Close()

---------------------------------------------------------------------------------------------------
-- 8. Seven clans, five columns.
local Cl = ns.Clans
local realList = Cl.List
Cl.List = function()
    local l = {}
    for i, race in ipairs({ "Orc", "Troll", "Tauren", "Scourge", "Skyborne", "BloodElf", "Goblin" }) do l[i] = { race = race, n = 1, online = 0, leaders = {} } end
    return l
end
ns.settings.clanView = "all"
UI.Select("clans"); Tick(1)
local slide
for _, o in ipairs(CREATED) do if o._kind == "Slider" and o:IsVisible() and o._scripts.OnMouseWheel then slide = o end end
check(slide ~= nil, "more clans than columns: a bar under the lists")
local realMembers = Cl.Members
Cl.Members = function() local l = {} for i = 1, 20 do l[i] = ns.Guild.list[1] end return l end
UI.Dirty(); Tick(1)
local col, rowsShown = nil, 0
for _, o in ipairs(CREATED) do if o.heads and o.race == "Orc" and o:IsVisible() then col = o end end
if col then for _, r in ipairs(col.rows) do if r:IsShown() then rowsShown = rowsShown + 1 end end end
check(col and rowsShown == 15 and col.shown:GetText() == string.format(L.SHOWN, 1, 15, 20) and -col.shown._pt[3] + 12 <= col._h,
    "a long clan list: its count stays inside the shorter box")
Cl.Members = realMembers
local function Clans()
    local l = {}
    for _, o in ipairs(CREATED) do if o.heads and o.race and o:IsVisible() then l[#l + 1] = o.race end end
    return table.concat(l, ",")
end
check(Clans() == "Orc,Troll,Tauren,Scourge,Skyborne", "the first five (" .. Clans() .. ")")
if slide then
    slide._scripts.OnValueChanged(slide, 2); Tick(1)
    check(Clans() == "Tauren,Scourge,Skyborne,BloodElf,Goblin", "slid along: the last two (" .. Clans() .. ")")
end
Cl.List = realList
UI.Dirty(); Tick(1)
check(not slide or not slide:IsShown(), "they fit: no bar")

---------------------------------------------------------------------------------------------------
-- 9. A status that hasn't changed stays up; the zone goes back to the game's.
local St = ns.Status
INJECT("YNM", Msg({ t = "ST", l = 60, z = "Blackrock Depths", st = "i" }), "GUILD", "Bluey Heeler")
Tick(400)
ns.Guild.Scan()
check(St.Text(ns.Guild.Get("Bluey Heeler")) == L.ST_INSTANCE, "in a dungeon for over five minutes: still says so")
check(ns.Guild.Get("Bluey Heeler").zone ~= "Blackrock Depths", "the zone is the game's again")
local bl
for _, r in ipairs(FAKE.roster) do if r[1]:find("^Bluey Heeler") then bl = r end end
bl[9] = false; ns.Guild.Scan(); bl[9] = true; ns.Guild.Scan()
check(St.Text(ns.Guild.Get("Bluey Heeler")) == "", "logged off and on: gone until we hear again")
local others = ns.Comm.OthersOnline
IsResting = function() return false end
St.Changed(); Tick(31)
ns.Comm.OthersOnline = function() return 0 end
IsResting = function() return true end
St.Changed(); Tick(31)
ns.Comm.OthersOnline = others
IsResting = function() return false end
before = #SENT
St.Changed(); Tick(31)
check(#Sent("ST", before + 1) == 1, "back to how it was, after a change nobody was on to hear: sent again")

-- The roster can say nobody's on when someone just logged in: looked at again.
ns.Comm.OthersOnline = function() return 0 end
IsResting = function() return true end
St.Changed(); Tick(31)
before = #SENT
ns.Comm.OthersOnline = others
Tick(31)
check(#Sent("ST", before + 1) == 1, "a change nobody seemed on to hear goes out once someone is")

---------------------------------------------------------------------------------------------------
-- 10. Taking a wrong claim off a recruiter with many recruits.
for i = 1, 7 do claims["Mate" .. i .. " Heeler"] = { by = "Bluey Heeler", at = now - i } end
for i = 8, 20 do
    FAKE.roster[#FAKE.roster + 1] = { "Mate" .. i .. " Heeler", "Member", 3, 60, "Mage", "Orgrimmar", "", "", true, 0, "MAGE", 0, 0, false, false, 3, "Player-6797-000002" .. i }
    claims["Mate" .. i .. " Heeler"] = { by = "Bluey Heeler", at = now - i }
end
FireEvent("GUILD_ROSTER_UPDATE"); Tick(15)
if not UI.RecruitOpen() then UI.ToggleRecruit() end
Tick(1)
UI.RecruitRefresh()
local panel = UI.recruitPanel.addon
local row = panel.boardRows[1]
row._scripts.OnClick(row, "RightButton")
local menu = panel.hideMenu
check(menu._pt[1] == "BOTTOMLEFT" and menu._pt[2] == row and menu._h <= 34 + 12 * 18, "the menu opens upwards and stays small")
check(#row.e.recruits > 12, "(more names than fit)")
if menu.list then
    local ms = menu.list.scroll
    ms.GetVerticalScroll = function() return 9999 end
    ms._scripts.OnVerticalScroll(ms, 9999)
    local last = row.e.recruits[#row.e.recruits]
    local got
    for _, r in ipairs(menu.rows) do if r:IsShown() and r.who == last then got = r end end
    check(got ~= nil, "scrolled: the last name is there")
    if got then
        got:Click()
        check(menu:IsShown() and not Rec.Store().hidden[last], "one click asks")
        got:Click()
        check(Rec.Store().hidden[last] ~= nil, "a second takes that one off")
    end
end

---------------------------------------------------------------------------------------------------
-- 3. My clan meeting and my gathering, through a /reload.
UnitRace = function() return "Orc", "Orc", 2 end
-- As a guildie first: the organiser comes back, my ask goes again.
INJECT("YNM", Msg({ t = "CMT", r = "Troll", on = true }), "GUILD", "Bluey Heeler"); Tick(1)
ns.ClanMeet.AskInvite("Troll"); Tick(2)
before = #SENT
INJECT("YNM", Msg({ t = "CMT", r = "Troll", on = true }), "GUILD", "Bluey Heeler"); Tick(8)
check(#Sent("CAK", before + 1) == 1, "the same organiser starts again: my ask goes again")
-- A gathering that stops and starts again can be asked again.
INJECT("YNM", Msg({ t = "EVT", id = 9, ev = now, ti = "Dance", at = now + 1800, k = "s" }), "GUILD", "Bluey Heeler"); Tick(1)
local function Gth(on) INJECT("YNM", Msg({ t = "GTH", o = "Bluey Heeler", id = 9, at = now + 1800, on = on }), "GUILD", "Bluey Heeler"); Tick(1) end
Gth(true)
check(ns.Gather.AskInvite("Bluey Heeler:9", now + 1800), "(I ask for an invite)")
Gth(nil); Gth(true)
check(not ns.Gather.HaveAsked("Bluey Heeler:9", now + 1800), "stopped and started again: I can ask again")
check(ns.ClanMeet.Start("Orc"), "(I start a meeting)")
ns.ClanChallenge.deputies.Troll = { who = "Chilli Heeler", un = GetServerTime() + 3600, by = "Bluey Heeler" }
INJECT("YNM", Msg({ t = "CAK", r = "Orc" }), "WHISPER", "Bingo Heeler")
local key = ns.Calendar.Save(nil, { title = "Guild meeting", at = now + 1800, k = "s" })
local ev = ns.Calendar.Store()[key]
check(ns.Gather.Start(key, ev.at), "(and a gathering)")
INJECT("YNM", Msg({ t = "GAK", o = ns.me, id = ev.id, at = ev.at }), "WHISPER", "Bingo Heeler")
Tick(2)
local function Again(away)
    FireEvent("PLAYER_LOGOUT")
    LOGGED_IN = false
    local function Copy(t)
        if type(t) ~= "table" then return t end
        local c = {}
        for k2, v2 in pairs(t) do c[k2] = Copy(v2) end
        return c
    end
    YeahNahMateDB = Copy(YeahNahMateDB)
    ns.Comm.Send = function() return false end      -- the old copy still runs: it says nothing more
    if away then Tick(away) end
    local n2 = LoadAddon("YeahNahMate", "YeahNahMate")
    LOGGED_IN = true
    n2.me = ns.me
    n2.Fire("LOGIN")
    return n2
end
before = #SENT
local two = Again()
INJECT("YNM", Msg({ t = "CAK", r = "Orc" }), "WHISPER", "Chilli Heeler")
Tick(40)
local m = two.ClanMeet.Mine()
check(m and m.race == "Orc" and m.asks["Bingo Heeler"], "after /reload my meeting is still on, with who asked")
check(m and m.asks["Chilli Heeler"], "a new ask counts")
check(two.Clans.IsDeputy("Chilli Heeler", "Troll"), "a second in command is still one")
local g = two.Gather.Mine()
check(g and g.key == key and g.asks["Bingo Heeler"], "my gathering too")
check(#Sent("CMT", before + 1) >= 1 and #Sent("GTH", before + 1) >= 1, "the guild hears they're on again")
ns = two
local three = Again(400)
Tick(40)
check(three.ClanMeet.Mine() == nil and three.Gather.Mine() == nil, "away for longer: they're over")

check(#ns.db.errors == 0 and #three.db.errors == 0, "no errors " .. tostring((ns.db.errors[1] or three.db.errors[1] or {}).msg))
