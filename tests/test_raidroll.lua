-- The raid roll: the clan roll engine with the pseudo clan "RAID". Who may run it (group leader, the
-- game's master looter, the leader's pick in the addon; never an assistant alone or someone outside
-- the group), everyone in the group counts (no clan check, no skip-past-winners, no non-clan tick),
-- group members follow it, and nothing goes out during a boss fight: addon messages wait and go after.
math.randomseed(9)
YeahNahMateDB = nil
FAKE.myRank = 4                 -- a plain member (Ned Jones): raid rolls need no guild rank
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
local R, Raids, L = ns.ClanRoll, ns.Raids, ns.L
local RAID = Raids.ROLL
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
function UnitRace() return "Orc", "Orc", 2 end
Tick(15)
-- Bluey an Orc, Chilli a Troll: different clans, both in my party.
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION, ra = "Orc", ro = "t" }), "GUILD", "Bluey Heeler")
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION, ra = "Troll", ro = "d" }), "GUILD", "Chilli Heeler")
Tick(2)
local function Roll(name, n, lo, hi) FireEvent("CHAT_MSG_SYSTEM", string.format(RANDOM_ROLL_RESULT, name, n, lo or 1, hi or 100)) end

-- Not in a group: nobody runs a raid roll.
check(not Raids.CanRunRoll(ns.me) and not R.CanStart(RAID), "not in a group: no raid roll")

-- In a party, Bluey leads: only Bluey may.
FAKE.group, FAKE.party = 3, { "Bluey Heeler", "Chilli Heeler" }
FAKE.groupLeader, FAKE.leader = "Bluey Heeler", false
check(Raids.Leader() == "Bluey Heeler", "the group's leader is found")
check(Raids.CanRunRoll("Bluey Heeler") and not Raids.CanRunRoll("Chilli Heeler") and not Raids.CanRunRoll(ns.me),
    "the leader may run it, other members may not")
check(not Raids.CanRunRoll("Bandit Heeler"), "someone outside my group may not")
check(not R.CanStart(RAID), "my screen can't start it as a member")

-- Master loot with Chilli (party2) as master looter: Chilli may too.
FAKE.loot = { 2, 2, nil }
check(Raids.GameLootMaster() == "Chilli Heeler" and Raids.CanRunRoll("Chilli Heeler"), "the game's master looter may run it")
FAKE.loot = nil
check(not Raids.CanRunRoll("Chilli Heeler"), "group loot: the old master looter may not")

-- Bluey (leader) picks me as loot master in the addon.
INJECT("YNM", Msg({ t = "RLM", w = "Ned Jones" }), "GUILD", "Chilli Heeler"); Tick(1)
check(not Raids.CanRunRoll(ns.me), "a pick from someone who isn't the leader is dropped")
INJECT("YNM", Msg({ t = "RLM", w = "Ned Jones" }), "GUILD", "Bluey Heeler"); Tick(1)
check(Raids.CanRunRoll(ns.me) and R.CanStart(RAID) and Raids.MyRollRole() == "picked", "the leader's pick may run it")

-- I start a raid roll: everyone in the group counts, whatever their clan; no skip / non-clan ticks.
local r = R.Start({ race = RAID, msg = "MS", item = "Onyxia Hide Backpack", timer = 0, skip = true, others = true })
check(r and r.race == RAID and not r.skip and not r.others, "a raid roll has no skip-past-winners or non-clan setting")
check(#Sent("CRS") == 1 and Sent("CRS")[1].r == RAID, "group members' addons are told (CRS, r = RAID)")
Roll("Chilli Heeler", 70)
Roll("Bluey Heeler", 55)
Roll("Ned Jones", 12)
check(r.n == 3 and not r.rolls["Chilli Heeler"].outsider, "every group member's roll counts, the Troll too")
Roll("Bandit Heeler", 100)
check(r.rolls["Bandit Heeler"] == nil, "someone outside the group doesn't count")
R.Stop()
check(r.winner == "Chilli Heeler" and r.winRoll == 70, "highest roll wins")
check(R.WhisperLine(r) == string.format(L.RAIDROLL_WHISPER, "MS Onyxia Hide Backpack", 70), "the winner whisper says raid roll")

-- The leader takes the pick back (or leaves the lead): I can't run it any more.
INJECT("YNM", Msg({ t = "RLM" }), "GUILD", "Bluey Heeler"); Tick(1)
check(not Raids.CanRunRoll(ns.me), "the pick taken back")
INJECT("YNM", Msg({ t = "RLM", w = "Ned Jones" }), "GUILD", "Bluey Heeler"); Tick(1)
FAKE.groupLeader = "Chilli Heeler"; FireEvent("GROUP_ROSTER_UPDATE")
check(not Raids.CanRunRoll(ns.me) and Raids.picked == nil, "a new leader: the old leader's pick is gone")

-- Following: Chilli (now leader) starts a raid roll; I follow it. Bluey (not leader) can't.
R.cur = nil
INJECT("YNM", Msg({ t = "CRS", r = RAID, id = "200-1", m = "OS", i = "Cloak", tm = 0, rd = 1 }), "GUILD", "Bluey Heeler"); Tick(1)
check(R.cur == nil, "a raid roll from someone who isn't leader or loot master is dropped")
INJECT("YNM", Msg({ t = "CRS", r = RAID, id = "200-2", m = "OS", i = "Cloak", tm = 0, rd = 1 }), "GUILD", "Chilli Heeler"); Tick(1)
check(R.cur and R.cur.follower and R.cur.race == RAID, "a group member follows the leader's raid roll (any clan)")
INJECT("YNM", Msg({ t = "CRE", r = RAID, id = "200-2", w = "Bluey Heeler", n = 88 }), "GUILD", "Chilli Heeler"); Tick(1)
check(R.cur.winner == "Bluey Heeler" and not R.cur.open, "the starter's result is shown")

-- Assistants alone may not (the stub has no assistants; the rule is checked by name: not leader,
-- not master looter, not picked -> no).
FAKE.groupLeader = "Bluey Heeler"
check(not Raids.CanRunRoll("Chilli Heeler"), "a member who isn't leader or loot master may not")

-- Boss fight: addon messages wait and go once the fight is over, in order.
FAKE.leader, FAKE.groupLeader = true, nil
local before = #SENT
FAKE.chatLocked = true
check(ns.Comm.Send({ t = "RLM", w = "Bluey Heeler" }, "GUILD") == true, "a message during a boss fight is accepted")
ns.Comm.Send({ t = "RLM" }, "GUILD")
Tick(1)
check(#SENT == before and #ns.Comm.held == 2, "nothing goes during the fight; both wait")
Tick(5)
check(#SENT == before, "still locked: still waiting")
FAKE.chatLocked = false
Tick(3)
local after = Sent("RLM", before + 1)
check(#after == 2 and after[1].w == "Bluey Heeler" and after[2].w == nil and #ns.Comm.held == 0, "after the fight both go, in order")
-- Positions aren't held (only worth sending now).
FAKE.chatLocked = true
check(ns.Comm.Send({ t = "POS" }, "GUILD", nil, nil, true) == false and #ns.Comm.held == 0, "a position during a fight is dropped, not held")
FAKE.chatLocked = false
-- A held queue never grows past its cap.
FAKE.chatLocked = true
for i = 1, ns.Comm.HOLD_MAX + 10 do ns.Comm.Send({ t = "RLM" }, "GUILD") end
check(#ns.Comm.held == ns.Comm.HOLD_MAX, "the held queue is capped")
FAKE.chatLocked = false
Tick(3)
check(#ns.Comm.held == 0, "and empties after")

-- The raid roll's Start line can't go during a fight (chat is locked too): it says so.
FAKE.group, FAKE.party = 3, { "Bluey Heeler", "Chilli Heeler" }
FAKE.chatLocked = true
local r2 = R.Start({ race = RAID, msg = "MS", item = "Ring", timer = 0 })
check(r2 ~= nil and R.PostStart(r2) == false, "Start's chat line doesn't go during a boss fight")
FAKE.chatLocked = false
R.Stop()
