-- Raid posts (Raids.lua on top of the Calendar): posting one (any guildie), the raid's fields riding on
-- the event (raid, leader, lineup), Sign up / Bench / Take me off, the lineup (poster or leader only,
-- newer version wins, copies carry it), handing the raid over, and who may gather for it.
math.randomseed(11)
YeahNahMateDB = nil
FAKE.myRank = 4                 -- a plain member: anyone may post a raid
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
local Raids, Cal = ns.Raids, ns.Calendar
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION }), "GUILD", "Bluey Heeler")
Tick(15)
local now = GetServerTime()
local store = Cal.Store()

-- Posting.
check(Raids.Post({ rd = "zz", at = now + 7200 }) == nil, "an unknown raid can't be posted")
local key = Raids.Post({ rd = "on", at = now + 7200, note = "Bring fire resist" })
local e = key and store[key]
check(e and e.k == "r" and e.rd == "on" and e.title == "Onyxia's Lair" and Raids.Size(e) == 40, "a member posts an Onyxia raid (size 40)")
check(e.note == "Bring fire resist" and e.owner == ns.me and Raids.CanLead(e), "the poster leads it")
check(#Raids.List() == 1 and #Raids.Mine() == 1, "it's in All raids and My raids")
check(e.mute, "a raid starts with no \"X is going\" pop-ups (the Raids tab shows them)")
ns.Calendar.ToggleMute(key)
Raids.Post({ rd = "on", at = now + 7200, note = "Bring fire resist" }, key)
check(not e.mute, "turned back on, an edit keeps it on")
ns.Calendar.ToggleMute(key)

-- Sign up / bench / off, with roles.
check(Raids.Join(key, "in", "t") and Raids.StatusOf(e, ns.me) == "signed", "I sign up as a tank: signed up, not picked yet")
local at = Cal.NextAt(e)
INJECT("YNM", Msg({ t = "RSVP", o = ns.me, id = e.id, at = at, a = "y", r = "h", rv = now }), "GUILD", "Bluey Heeler")
INJECT("YNM", Msg({ t = "RSVP", o = ns.me, id = e.id, at = at, a = "m", r = "d", rv = now }), "GUILD", "Bingo Heeler")
INJECT("YNM", Msg({ t = "RSVP", o = ns.me, id = e.id, at = at, a = "n", rv = now }), "GUILD", "Chilli Heeler")
Tick(1)
local people = Raids.People(e)
check(#people == 3, "sign-ups and bench listed, Can't left out (" .. #people .. ")")
check(Raids.StatusOf(e, "Bingo Heeler") == "bench" and Raids.StatusOf(e, "Chilli Heeler") == nil, "bench and off")

-- The lineup.
local before = #SENT
check(Raids.SetIn(key, "Bluey Heeler", true) and Raids.SetIn(key, "Bingo Heeler", true), "the poster picks Bluey and benched Bingo")
check(Raids.StatusOf(e, "Bluey Heeler") == "in" and Raids.StatusOf(e, "Bingo Heeler") == "in", "both In")
local c = Raids.Counts(e)
check(c.total == 2 and c.h == 1 and c.d == 1 and c.signed == 1 and c.bench == 0, "counts: 2 In (healer, dps), me still signed up")
local rlu = Sent("RLU", before + 1)
check(#rlu == 2 and rlu[2].lv > rlu[1].lv and #rlu[2].ln == 2, "each change goes to the guild with a newer version")
check(people[1] ~= nil and Raids.People(e)[1].isIn, "In listed first")
check(not Raids.SetIn(key, "Bluey Heeler", true), "picking someone already In does nothing")
Raids.SetIn(key, "Bingo Heeler", false)
check(Raids.StatusOf(e, "Bingo Heeler") == "bench", "taken out: back on the bench")

-- Someone else's raid: I follow its lineup; only its poster or leader may change it.
local their = { t = "EVT", id = 555, ti = "Hyjal Summit", at = now + 9000, k = "r", rd = "hy", note = "", ev = now, ld = "" }
INJECT("YNM", Msg(their), "GUILD", "Bluey Heeler"); Tick(1)
local tkey = "Bluey Heeler:555"
local te = store[tkey]
check(te and te.rd == "hy" and te.ld == nil and Raids.Size(te) == 20, "Bluey's Hyjal post arrives (size 20)")
check(not Raids.CanLead(te) and not Raids.SetIn(tkey, ns.me, true), "I can't change someone else's lineup")
INJECT("YNM", Msg({ t = "RLU", o = "Bluey Heeler", id = 555, ln = { "Ned Jones" }, lv = now }), "GUILD", "Bingo Heeler"); Tick(1)
check(te.ln == nil, "a lineup from someone who doesn't lead it is dropped")
INJECT("YNM", Msg({ t = "RLU", o = "Bluey Heeler", id = 555, ln = { "Ned Jones" }, lv = now }), "GUILD", "Bluey Heeler"); Tick(1)
check(te.ln and te.ln[1] == "Ned Jones", "the poster's lineup is taken")
INJECT("YNM", Msg({ t = "RLU", o = "Bluey Heeler", id = 555, ln = {}, lv = now - 10 }), "GUILD", "Bluey Heeler"); Tick(1)
check(#te.ln == 1, "an older lineup doesn't replace a newer one")

-- Bluey hands it to Bingo: Bingo may now change the lineup and gather; Chilli still may not.
local handed = {}
for k, v in pairs(their) do handed[k] = v end
handed.ev, handed.ld = now + 1, "Bingo Heeler"
INJECT("YNM", Msg(handed), "GUILD", "Bluey Heeler"); Tick(1)
check(te.ld == "Bingo Heeler" and Raids.LeaderOf(te) == "Bingo Heeler", "the raid is handed to Bingo")
check(#te.ln == 1, "the hand-over message without a lineup keeps the lineup")
INJECT("YNM", Msg({ t = "RLU", o = "Bluey Heeler", id = 555, ln = { "Ned Jones", "Chilli Heeler" }, lv = now + 2 }), "GUILD", "Bingo Heeler"); Tick(1)
check(#te.ln == 2, "the leader's lineup is taken")
check(ns.Gather.CanGather("Bingo Heeler", te) and not ns.Gather.CanGather("Chilli Heeler", te), "the leader may gather for it, others not")

-- I hand my own raid over and take it back.
before = #SENT
check(Raids.HandOver(key, "Bluey Heeler") and e.ld == "Bluey Heeler", "I hand my raid to Bluey")
check(Raids.CanLead(e, "Bluey Heeler") and Raids.CanLead(e, ns.me), "both of us may lead it now")
check(Raids.HandOver(key, nil) and e.ld == nil, "and take it back")
check(not Raids.HandOver(tkey, ns.me), "I can't hand over someone else's raid")

-- A copy of the event carries the lineup (a late log-in sees it).
local m = {}
Raids.Pack(e, m)
check(m.rd == "on" and m.ld == "" and type(m.ln) == "table" and m.lv == e.lv, "the event's message carries raid, leader and lineup")

-- My raids: Bluey's Hyjal after I sign up for it.
check(#Raids.Mine() == 1, "not mine until I join it")
Raids.Join(tkey, "bench", "t")
check(#Raids.Mine() == 2 and Raids.StatusOf(te, ns.me) == "in", "benched, but already picked: In; now in My raids")
Raids.Join(tkey, "off")
check(#Raids.Mine() == 1 and Raids.StatusOf(te, ns.me) == nil, "taken off again")

-- Cancel.
Raids.Cancel(key)
check(e.x and #Raids.List() == 1, "a cancelled raid leaves the list")

-- Older-version event kinds still work; raids count toward the calendar limit like any event.
check(Cal.KINDS.r and Cal.MAKE.r, "raid is a known event kind")
