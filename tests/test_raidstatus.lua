-- Ready for the raid (Raids.lua): my amulet and lockouts, sent only while I'm signed up for a raid,
-- when they change (throttled), carried in my hello; guildies' statuses kept and shown on the lineup
-- ("Saved 3/8", "No amulet", "?" when unknown), a lockout past its reset ignored.
math.randomseed(31)
YeahNahMateDB = nil
FAKE.myRank = 4
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
local function Msg(t) t.v = 1; return Ser:Serialize(t) end
local OUT = {}
ns.Listen("SENT", function(m) OUT[#OUT + 1] = m end)
local function Sent(t, from)
    local list = {}
    for i = (from or 1), #OUT do if OUT[i].t == t then list[#list + 1] = OUT[i] end end
    return list
end
local Raids, UI, L = ns.Raids, ns.UI, ns.L
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION }), "GUILD", "Bluey Heeler")
Tick(15)

-- My character: the amulet in the bags; saved to Barrow Deeps, 3 of 8 down.
local BAG = { [16309] = 1 }
C_Item.GetItemCount = function(id) return BAG[id] or 0 end
local SAVED = { { "Barrow Deeps", 1, 3 * 86400, 0, true, false, 0, true, 10, "10 Player", 8, 3 } }
function GetNumSavedInstances() return #SAVED end
function GetSavedInstanceInfo(i) return unpack(SAVED[i]) end
local st = Raids.MyStatus()
check(st.am == 1 and st.lk.bd and st.lk.bd.k == 3 and st.lk.bd.n == 8, "my status: amulet, saved Barrow 3/8")

-- Not signed up for anything: nothing sent, nor in my hello.
local before = #OUT
check(Raids.SendStatus(true) == false and #Sent("RST", before + 1) == 0, "not signed up: my status isn't sent")
local hi = { t = "HI" }
ns.Fire("HI_OUT", hi)
check(hi.rst == nil, "nor carried in my hello")

-- Signed up for an Onyxia raid: it goes (once), and my hello carries it.
local now = GetServerTime()
local key = Raids.Post({ rd = "on", at = now + 7200 })
Raids.Join(key, "in", "t")
Tick(5)
local rst = Sent("RST", before + 1)
check(#rst == 1 and rst[1].am == 1 and rst[1].lk.bd.k == 3, "signed up: my status goes to the guild")
ns.Fire("HI_OUT", hi)
check(hi.rst and hi.rst.am == 1, "and my hello carries it")
Raids.SendStatus(); Tick(1)
check(#Sent("RST", before + 1) == 1, "the same status isn't sent again")
-- A change: held back until 30 s after the last, then sent.
BAG[16309] = 0
FireEvent("BAG_UPDATE_DELAYED"); Tick(5)
check(#Sent("RST", before + 1) == 1, "a change within 30 s waits")
Tick(30)
rst = Sent("RST", before + 1)
check(#rst == 2 and rst[2].am == 0, "then goes: no amulet now")

-- Guildies' statuses: from RST and from hellos; junk cleaned; unknown = nil.
INJECT("YNM", Msg({ t = "RST", am = 1, lk = { on = { k = 1, n = 1, r = now + 86400 }, zz = { k = 1, n = 1, r = 1 } } }), "GUILD", "Bluey Heeler")
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION, rst = { am = 0, lk = { bd = { k = 9, n = 8, r = now + 10 } } } }), "GUILD", "Bingo Heeler")
Tick(2)
local b = Raids.StatusFor("Bluey Heeler", "on")
check(b and b.has and b.lock and b.lock.k == 1 and Raids.Statuses()["Bluey Heeler"].lk.zz == nil, "Bluey: amulet, saved Onyxia (an unknown raid dropped)")
local g = Raids.StatusFor("Bingo Heeler", "bd")
check(g and not g.has and g.lock == nil, "Bingo: no amulet; a lockout with more kills than bosses is dropped")
check(Raids.StatusFor("Chilli Heeler", "on") == nil, "Chilli: unknown")
Raids.Statuses()["Bluey Heeler"].lk.on.r = now - 1
check(Raids.StatusFor("Bluey Heeler", "on").lock == nil, "a lockout past its reset doesn't count")
Raids.Statuses()["Bluey Heeler"].lk.on.r = now + 86400

-- The lineup shows it.
INJECT("YNM", Msg({ t = "RSVP", o = ns.me, id = ns.Calendar.Store()[key].id, at = ns.Calendar.NextAt(ns.Calendar.Store()[key]),
    a = "y", r = "d", rv = now }), "GUILD", "Bluey Heeler")
INJECT("YNM", Msg({ t = "RSVP", o = ns.me, id = ns.Calendar.Store()[key].id, at = ns.Calendar.NextAt(ns.Calendar.Store()[key]),
    a = "y", r = "h", rv = now }), "GUILD", "Chilli Heeler")
Tick(2)
Raids.SetIn(key, "Bluey Heeler", true)
UI.Open("raids"); Tick(1)
local p = UI.raidsPage
p.viewBtns[1]:Click(); Tick(1)
p.sel = key; UI.Dirty(); Tick(1)
local u = p.lineup
local function RowOf(name)
    for _, r in ipairs(u.rows) do if r:IsShown() and r.person and r.person.name == name then return r end end
end
check(RowOf("Bluey Heeler") and RowOf("Bluey Heeler").right:GetText():find(L.RAIDS_SAVED:format(1, 1), 1, true), "Bluey's row: Saved 1/1")
check(RowOf(ns.me).right:GetText():find(L.RAIDS_NO_AMULET, 1, true), "my row: No amulet")
check(RowOf("Chilli Heeler").right:GetText():find("?", 1, true), "Chilli's row: ? (not known)")
check(u.title:GetText():find(L.RAIDS_AMULET_COUNT:format(1, 1), 1, true), "title: Amulet: 1 of 1 In")
local lines = p.ReadyLines("Bluey Heeler")
check(lines[1] == L.RAIDS_AMULET_YES and lines[2]:find("1 of 1 bosses", 1, true), "tooltip: amulet and lockout")
check(#ERRORS == 0, "no errors (" .. tostring(ERRORS[1]) .. ")")
