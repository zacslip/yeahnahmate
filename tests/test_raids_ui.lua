-- The Raids tab, driven by clicks: Post a raid (raid, day, time, note), All raids / My raids, open a
-- raid, Sign up / Bench / Take me off with a role, the lineup (click to put In / take out), Cancel
-- (two clicks), someone else's raid (read-only lineup), the Calendar card that opens it, the Raid
-- roll view (my group, loot master pick, Start greyed during a boss fight), and the Loot list
-- (a raid roll's winner, shared; taking mine out with two right-clicks).
math.randomseed(13)
YeahNahMateDB = nil
FAKE.myRank = 4
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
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
check(p.list:IsShown() and p.list.rows[1]:IsShown() and p.list.rows[1].cells[3]:GetText():find("Onyxia", 1, true), "All raids lists it")
p.viewBtns[1]:Click(); Tick(1)
check(ns.settings.raidView == "mine" and p.list.rows[1]:IsShown(), "My raids lists it too")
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
p.viewBtns[3]:Click(); Tick(1)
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
p.viewBtns[4]:Click(); Tick(1)
check(p.loot:IsShown() and p.loot.rows[1]:IsShown() and p.loot.rows[1].cells[3]:GetText():find("Bingo", 1, true), "the Loot view lists it")

-- Someone else's win arrives; mine can be taken out (two right-clicks), theirs can't.
INJECT("YNM", Msg({ t = "RLH", id = "9-1", i = "Onyxia Hide Backpack", w = "Bluey Heeler", n = 77, z = "Onyxia's Lair" }), "GUILD", "Bingo Heeler")
Tick(1)
check(#Raids.Loot() == 2, "a guildie's raid loot arrives")
local mineRow, theirRow
for _, r in ipairs(p.loot.rows) do
    if r.entry and r.entry.by == ns.me then mineRow = r elseif r.entry then theirRow = r end
end
theirRow._scripts.OnClick(theirRow); theirRow._scripts.OnClick(theirRow); Tick(1)
check(#Raids.Loot() == 2, "someone else's can't be taken out")
before = #SENT
mineRow._scripts.OnClick(mineRow); Tick(1)
check(#Raids.Loot() == 2, "one right-click asks first")
mineRow._scripts.OnClick(mineRow); Tick(1)
check(#Raids.Loot() == 1 and #Sent("RLX", before + 1) == 1, "the second takes mine out, and tells the guild")
INJECT("YNM", Msg({ t = "RLX", id = "9-1" }), "GUILD", "Bluey Heeler"); Tick(1)
check(#Raids.Loot() == 1, "a removal from someone who didn't run it does nothing")
INJECT("YNM", Msg({ t = "RLX", id = "9-1" }), "GUILD", "Bingo Heeler"); Tick(1)
check(#Raids.Loot() == 0, "from whoever ran it, it goes")
check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
