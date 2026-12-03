-- The Raids tab with fake guildies (sim): fake sign-ups, group, rolls and loot stay on this screen (no
-- fake name goes out in a lineup, a loot master pick or a win), and Clear fakes takes them all out again.
math.randomseed(17)
YeahNahMateDB = nil
FAKE.myRank = 4
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
Tick(15)
local Raids, R, Sim = ns.Raids, ns.ClanRoll, ns.Sim
ns.devCommands.sim("on")
Tick(70)
local function Leaked(from)
    for i = from, #SENT do
        local ok, m = Ser:Deserialize(SENT[i].text)
        if ok and type(m) == "table" then
            if Sim.IsFake(m.w) then return m.t .. " w" end
            for _, n in ipairs(type(m.ln) == "table" and m.ln or {}) do if Sim.IsFake(n) then return m.t .. " ln" end end
        end
    end
end

local key = Raids.Post({ rd = "on", at = GetServerTime() + 7200 })
local e = ns.Calendar.Store()[key]
local first = #SENT + 1
ns.devCommands.raidfakes()
local fake
for name in pairs(e.rs) do if Sim.IsFake(name) then fake = name end end
check(fake ~= nil, "fake sign-ups")
check(Raids.SetIn(key, fake, true) and Raids.StatusOf(e, fake) == "in", "a fake put In")

ns.devCommands.raidgroup()
local member = next(Sim.Joined())
check(member ~= nil, "a fake group")
FAKE.leader = true
Raids.PickLootMaster(member)
ns.devCommands.editor("on")
local r = R.Start({ race = Raids.ROLL, msg = "MS", item = "Ring", timer = 0 })
check(r ~= nil, "a raid roll started (test editor)")
FireEvent("CHAT_MSG_SYSTEM", string.format(RANDOM_ROLL_RESULT, member, 99, 1, 100))
R.Stop(); Tick(1)
check(r.winner == member and #Raids.Loot() == 1, "a fake wins; it's in Loot")
ns.devCommands.raidloot()
check(#Raids.Loot() == 5, "and Fake loot")
local leak = Leaked(first)
check(leak == nil, "no fake name went out (" .. (leak or "none") .. ")")

ns.devCommands.raidclear(); Tick(1)
local left = 0
for name in pairs(e.rs) do if Sim.IsFake(name) then left = left + 1 end end
check(left == 0 and #(e.ln or {}) == 0, "Clear fakes: sign-ups and lineup gone")
check(#Raids.Loot() == 0, "loot gone")
local rolls = 0
for _, h in ipairs(R.History()) do if R.IsRaid(h.race) then rolls = rolls + 1 end end
check(rolls == 0, "raid roll history gone")
check(next(Sim.Joined()) == nil and Raids.picked == nil, "the fake group and loot master pick gone")
check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
