-- What the fake guildies do (Sim.lua, the dev console's "What fakes do"): each kind can be switched
-- off (what they made of it goes, and they stop) and on again (they do it at once); kept in saved
-- data; switched-off kinds don't happen at the next Sim on; nothing about it is sent.
math.randomseed(41)
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
local Sim = ns.Sim

local function FakeEvents()
    local n = 0
    for _, e in pairs(ns.Calendar.Store()) do if Sim.IsFake(e.owner) and not e.x then n = n + 1 end end
    return n
end
local function FakeQuestions()
    local n = 0
    for _, q in ipairs(ns.Questions.List("open")) do if Sim.IsFake(q.owner) then n = n + 1 end end
    return n
end
local function FakeGroups()
    local n = 0
    for _, g in pairs(ns.Dungeons.groups) do if Sim.IsFake(g.owner) then n = n + 1 end end
    return n
end
local function BoardInfo() local b = ns.Board.Store(); return b and b.info and Sim.IsFake(b.info.by) end

check(#Sim.KINDS == 8 and Sim.Wants("events"), "8 kinds, all on to start")
ns.devCommands.sim("on")
Tick(70)
check(FakeEvents() == 3 and FakeQuestions() > 0 and FakeGroups() == 2 and BoardInfo(), "sim on: events, questions, groups, guild info")
local sentBefore = #SENT

-- Off: what they made goes.
ns.devCommands.simdo("events off"); Tick(1)
check(not Sim.Wants("events") and FakeEvents() == 0, "events off: the fake events are gone")
ns.devCommands.simdo("groups off"); Tick(1)
check(FakeGroups() == 0, "groups off: their groups are gone")
ns.devCommands.simdo("board off"); Tick(1)
check(not BoardInfo(), "board off: the fake guild info is gone")
ns.devCommands.simdo("questions off"); Tick(1)
check(FakeQuestions() == 0, "questions off: their questions are gone")
ns.devCommands.simdo("profs off"); Tick(1)
check(next(Sim.Profs()) == nil, "recipe lists off: no fake professions")

-- A reaction that's off doesn't happen: I post an event, nobody fake answers.
local key = ns.Calendar.Save(nil, { title = "Test night", at = GetServerTime() + 7200, k = "s" })
Tick(15)
local e = ns.Calendar.Store()[key]
local fakeAns = 0
for name in pairs(e and e.rs or {}) do if Sim.IsFake(name) then fakeAns = fakeAns + 1 end end
check(e and fakeAns == 0, "events off: fakes don't sign up for my event")

-- On again: they do it straight away.
ns.devCommands.simdo("events on"); Tick(1)
check(Sim.Wants("events") and FakeEvents() == 3, "events on: the fake events are back")
ns.devCommands.simdo("groups on"); Tick(1)
check(FakeGroups() == 2, "groups on: their groups are back")

-- Kept in saved data; the next Sim on skips what's off.
check(YeahNahMateDB.dev.simDo.board == false and YeahNahMateDB.dev.simDo.events == nil, "kept in saved data (off = false, on = not stored)")
ns.devCommands.sim("off"); Tick(1)
ns.devCommands.sim("on"); Tick(70)
check(not BoardInfo() and FakeQuestions() == 0 and FakeEvents() == 3, "next Sim on: board and questions stay off, events on")

-- Reset: everything they did goes, a real guildie's event stays, and they start fresh.
ns.devCommands.simdo("questions on"); ns.devCommands.simdo("board on"); Tick(1)
ns.devCommands.challenge(); Tick(2)
local chal = 0
for _, c in pairs(ns.ClanChallenge.Store()) do if Sim.IsFake(c.owner) then chal = chal + 1 end end
check(chal > 0 and FakeQuestions() > 0, "before the reset: fake challenges and questions")
ns.devCommands.simreset(); Tick(1)
chal = 0
for _, c in pairs(ns.ClanChallenge.Store()) do if Sim.IsFake(c.owner) then chal = chal + 1 end end
check(chal == 0 and FakeQuestions() == 0 and FakeEvents() == 0 and FakeGroups() == 0 and not BoardInfo(), "reset: all of it gone")
check(ns.Calendar.Store()[key] ~= nil, "my own event stays")
check(Sim.IsOn(), "they were on: still on")
Tick(70)
check(FakeEvents() == 3 and FakeQuestions() > 0 and BoardInfo(), "and they start fresh")
ns.devCommands.sim("off"); Tick(1)
ns.devCommands.simreset(); Tick(1)
check(not Sim.IsOn() and FakeEvents() == 0, "reset while off: stays off, nothing fake left")

-- Junk is refused; nothing about fakes was sent.
check(Sim.SetWants("nonsense", false) == false, "an unknown kind is refused")
local leaked = 0
local Ser = LibStub("AceSerializer-3.0")
for i = sentBefore + 1, #SENT do
    local ok, m = Ser:Deserialize(SENT[i].text)
    if ok and type(m) == "table" and (Sim.IsFake(m.o) or Sim.IsFake(m.by)) then leaked = leaked + 1 end
end
check(leaked == 0, "nothing about fakes went out")
check(#ERRORS == 0, "no errors (" .. tostring(ERRORS[1]) .. ")")
