-- Copies can't prove who wrote them (reported 15 Dec): a guildie running a modified addon could pass on
-- a made-up copy "from the guild master". Whatever carries a right (managers, guild info, milestone and
-- welcome cards, an Important event, a moderator's removal) must only count from a guildie who holds
-- that right; ordinary guildies' own things still pass through anyone.
YeahNahMateDB = nil
FAKE.myRank = 4
FAKE.roster = {
    { "Ned Jones",     "Member",       4, 22, "Shaman",  "The Barrens", "", "", true,  0, "SHAMAN", 0, 0, false, false, 3, "Player-6797-0000NED1" },
    { "Boss Hogg",     "Guild Master", 0, 60, "Warrior", "Orgrimmar",   "", "", false, 0, "WARRIOR", 0, 0, false, false, 3, "Player-6797-00000009" },
    { "Bluey Heeler",  "Officer",      1, 23, "Warrior", "The Barrens", "", "", false, 0, "WARRIOR", 0, 0, false, false, 3, "Player-6797-00000001" },
    { "Bingo Heeler",  "Member",       3, 20, "Priest",  "Durotar",     "", "", true,  0, "PRIEST", 0, 0, false, false, 3, "Player-6925-00000002" },
    { "Chilli Heeler", "Member",       3, 40, "Mage",    "Orgrimmar",   "", "", false, 0, "MAGE", 0, 0, false, false, 3, "Player-6797-00000003" },
}
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
local function Msg(t) return Ser:Serialize(t) end
local B, Cal, MS, R = ns.Board, ns.Calendar, ns.Milestones, ns.Requests
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
-- Bingo (an ordinary member) is the only one online: whoever I ask for copies, it's Bingo.
INJECT("YNM", Msg({ v = 1, t = "HI", ver = "0.39.1" }), "GUILD", "Bingo Heeler")
-- Bluey (an officer) has the addon too, on a version that checks its copies (heard while offline: a
-- hello from an alt-tab, say); a relayer's rights only count from such a version.
INJECT("YNM", Msg({ v = 1, t = "HI", ver = "0.39.1" }), "GUILD", "Bluey Heeler")
Tick(70)
B.Ask("Bingo Heeler")
Tick(1)
local now = GetServerTime()

-- 1. A forged managers list "from the guild master", naming the sender.
INJECT("YNM", Msg({ v = 1, t = "BRD", o = "Boss Hogg", k = "mgr", mg = { "Bingo Heeler" }, ev = now }), "WHISPER", "Bingo Heeler")
Tick(1)
check(not B.IsManager("Bingo Heeler"), "a forged managers list from an ordinary guildie doesn't make them a manager")

-- 2. A forged milestone card and welcome card (they post in guild chat from MY character).
INJECT("YNM", Msg({ v = 1, t = "BRD", o = "Boss Hogg", k = "ms", id = "x1", ty = "lvl", n = 23, m = "I smell", gc = true, ev = now }),
    "WHISPER", "Bingo Heeler")
INJECT("YNM", Msg({ v = 1, t = "BRD", o = "Boss Hogg", k = "wel", m = "go away", wr = 4, gc = true, on = true, ev = now }),
    "WHISPER", "Bingo Heeler")
INJECT("YNM", Msg({ v = 1, t = "BRD", o = "Bluey Heeler", k = "info", motd = "fake", text = "", ev = now }), "WHISPER", "Bingo Heeler")
Tick(1)
check(#MS.List() == 0, "a forged milestone card is refused")
check(MS.Store().wel == nil, "a forged welcome card is refused")
check(not B.Info() or B.Info().motd ~= "fake", "forged guild info (in an officer's name) is refused")

-- 3. Ordinary guildies' own things still pass through anyone: a streamer card.
INJECT("YNM", Msg({ v = 1, t = "BRD", o = "Chilli Heeler", k = "strm", tw = "chilli_live", ev = now }), "WHISPER", "Bingo Heeler")
Tick(1)
check(B.Store().streamers["Chilli Heeler"] ~= nil, "a streamer card copy still comes through an ordinary guildie")

-- 4. The real thing: the guild master names Bluey a manager (their own message), and Bluey passes on
-- the guild master's welcome card: a manager may, so it counts.
INJECT("YNM", Msg({ v = 1, t = "BRD", k = "mgr", mg = { "Bluey Heeler" }, ev = now }), "GUILD", "Boss Hogg")
Tick(1)
check(B.IsManager("Bluey Heeler"), "the guild master's own managers list counts")
B.Ask("Bluey Heeler")
Tick(1)
INJECT("YNM", Msg({ v = 1, t = "BRD", o = "Boss Hogg", k = "wel", m = "Welcome!", wr = 4, ev = now }), "WHISPER", "Bluey Heeler")
Tick(1)
check(MS.Store().wel and MS.Store().wel.m == "Welcome!", "a manager passing on the guild master's card: counts")

-- 5. Calendar: an Important event "from an officer", and a "removed by a moderator" mark, from Bingo.
local store = Cal.Store()
local asked = false
for _, s in ipairs(SENT) do
    local ok, m = Ser:Deserialize(s.text)
    if ok and type(m) == "table" and m.t == "REQ" and m.w == "CAL" and s.target == "Bingo Heeler" then asked = true end
end
check(asked, "the calendar was asked of Bingo")
local at = now + 3 * 3600
INJECT("YNM", Msg({ v = 1, t = "EVT", o = "Bluey Heeler", id = 5, ti = "Mandatory raid", at = at, k = "o", im = 1, an = true,
    ev = now }), "WHISPER", "Bingo Heeler")
INJECT("YNM", Msg({ v = 1, t = "EVT", o = "Chilli Heeler", id = 6, ti = "Chilli's run", at = at, k = "d", ev = now }),
    "WHISPER", "Bingo Heeler")
INJECT("YNM", Msg({ v = 1, t = "EVT", o = "Chilli Heeler", id = 6, x = true, rm = "Bluey Heeler", ev = now + 1 }),
    "WHISPER", "Bingo Heeler")
Tick(1)
local e5 = store["Bluey Heeler:5"]
check(e5 and not Cal.IsImportant(e5), "an officer's event from an ordinary guildie's copy isn't Important (no pop-ups)")
local e6 = store["Chilli Heeler:6"]
check(e6 and e6.x and not e6.rm, "a forged moderator removal in a copy is only a cancel, not for good")
-- Chilli's own message brings it back (the author's own word beats a copy).
INJECT("YNM", Msg({ v = 1, t = "EVT", id = 6, ti = "Chilli's run", at = at, k = "d", ev = now }), "GUILD", "Chilli Heeler")
Tick(1)
check(not store["Chilli Heeler:6"].x, "the owner's own message undoes a forged cancel")

-- 6. Requests: a forged moderator removal in a copy doesn't stick.
local rasked = false
for _, s in ipairs(SENT) do
    local ok, m = Ser:Deserialize(s.text)
    if ok and type(m) == "table" and m.t == "REQ" and m.w == "RQS" then rasked = true end
end
check(rasked, "the requests were asked for")
INJECT("YNM", Msg({ v = 1, t = "RQ", o = "Chilli Heeler", id = 7, it = "Linen Cloth", n = 1, x = "cancel", rm = "Bluey Heeler",
    ev = now }), "WHISPER", "Bingo Heeler")
Tick(1)
local r = R.Store()["Chilli Heeler:7"]
check(r and r.x == "cancel" and not r.rm, "a forged moderator removal of a request in a copy isn't kept")

-- 7. An officer's question removal, a manager's hidden recruiter claim and a challenge result, each in a
-- copy passed on by Bingo (who holds none of those rights): none of them count.
local function AskedOf(w)
    for _, s in ipairs(SENT) do
        local ok, m = Ser:Deserialize(s.text)
        if ok and type(m) == "table" and m.t == "REQ" and m.w == w and s.target == "Bingo Heeler" then return true end
    end
    return false
end
check(AskedOf("QS") and AskedOf("RCT") and AskedOf("CHG"), "questions, recruiters and challenges were asked of Bingo")
INJECT("YNM", Msg({ v = 1, t = "QM", o = "Chilli Heeler", id = 3, by = "Bluey Heeler", ev = now }), "WHISPER", "Bingo Heeler")
INJECT("YNM", Msg({ v = 1, t = "RHD", o = "Boss Hogg", who = "Chilli Heeler", at = now }), "WHISPER", "Bingo Heeler")
INJECT("YNM", Msg({ v = 1, t = "CHG", o = "Chilli Heeler", id = 4, at = now, r = "Troll", st = "won", sb = "Bluey Heeler",
    ev = now }), "WHISPER", "Bingo Heeler")
Tick(1)
check(next(ns.Questions.Removed()) == nil, "a forged question removal in a copy isn't kept")
check(next(ns.Recruit.Store().hidden) == nil, "a forged hidden recruiter claim in a copy isn't kept")
check(ns.ClanChallenge.Store()["Chilli Heeler:4"] == nil, "a forged challenge result in a copy isn't kept")

-- 8. Review of the fix (15 Dec).
-- A Streamers moderator's removal stands against a copy from an ordinary guildie.
INJECT("YNM", Msg({ v = 1, t = "BRD", k = "strm", mo = "Chilli Heeler", x = true, ev = now + 10 }), "GUILD", "Bluey Heeler")
Tick(1)
B.Ask("Bingo Heeler")
Tick(1)
INJECT("YNM", Msg({ v = 1, t = "BRD", o = "Chilli Heeler", k = "strm", tw = "spam_here", ev = now + 20 }), "WHISPER", "Bingo Heeler")
Tick(1)
check(B.Store().streamers["Chilli Heeler"].x == true, "a copy can't undo a moderator's removal of a streamer card")
-- Kinds without a right (the raid list and links) still pass through anyone; ones with a right don't.
check(B.CanRelay("rdc", "Bingo Heeler") and B.CanRelay("rdl", "Bingo Heeler") and not B.CanRelay("mgr", "Bingo Heeler")
    and not B.CanRelay("wel", "Bingo Heeler") and B.CanRelay("wel", "Bluey Heeler"), "which board kinds need a right to pass on")

-- A raid copy can't name its sender the raid's leader.
INJECT("YNM", Msg({ v = 1, t = "EVT", o = "Bluey Heeler", id = 8, ti = "Raid", at = at, k = "r", ld = "Bingo Heeler", ev = now }),
    "WHISPER", "Bingo Heeler")
Tick(1)
local e8 = store["Bluey Heeler:8"]
check(e8 and (e8.ld ~= "Bingo Heeler" or e8.ldCopy) and not ns.Gather.CanGather("Bingo Heeler", e8),
    "a raid copy naming its sender the leader doesn't let them start gatherings")

-- An officer's Important event, cancelled: a member's copy can't bring it back Important.
INJECT("YNM", Msg({ v = 1, t = "EVT", id = 9, ti = "Big raid", at = at, k = "o", im = 1, ev = now }), "GUILD", "Bluey Heeler")
INJECT("YNM", Msg({ v = 1, t = "EVT", id = 9, x = true, ev = now + 1 }), "GUILD", "Bluey Heeler")
Tick(1)
INJECT("YNM", Msg({ v = 1, t = "EVT", o = "Bluey Heeler", id = 9, ti = "Big raid", at = now + 14 * 60, k = "o", ev = now + 2 }),
    "WHISPER", "Bingo Heeler")
Tick(1)
check(not Cal.IsImportant(store["Bluey Heeler:9"]), "a member's copy can't bring back a cancelled Important event as Important")
-- A real cancel passed on by a member does go through (no reminders for a cancelled event).
INJECT("YNM", Msg({ v = 1, t = "EVT", id = 10, ti = "Raid night", at = at, k = "o", im = 1, ev = now }), "GUILD", "Bluey Heeler")
Tick(1)
check(Cal.IsImportant(store["Bluey Heeler:10"]), "the officer's own Important event is Important")
INJECT("YNM", Msg({ v = 1, t = "EVT", o = "Bluey Heeler", id = 10, x = true, ev = now + 1 }), "WHISPER", "Bingo Heeler")
Tick(1)
check(store["Bluey Heeler:10"].x == true and not Cal.IsImportant(store["Bluey Heeler:10"]), "a cancel passed on by a member goes through")

-- Titles: done requests naming me as maker, from copies, don't earn the title for firing its card
-- (it can post in guild chat from my character); the posters' own messages do.
for i, owner in ipairs({ "Chilli Heeler", "Bluey Heeler", "Boss Hogg" }) do
    INJECT("YNM", Msg({ v = 1, t = "RQ", o = owner, id = 20 + i, it = "Bolt of Silk", n = 1, x = "done", mk = { "Ned Jones" },
        ev = now }), "WHISPER", "Bingo Heeler")
end
Tick(1)
check(R.Store()["Chilli Heeler:21"] and not R.EarnedByMe(), "made-up done requests in copies don't earn me the title's card")
for i, owner in ipairs({ "Chilli Heeler", "Bluey Heeler", "Boss Hogg" }) do
    INJECT("YNM", Msg({ v = 1, t = "RQ", id = 30 + i, it = "Bolt of Silk", n = 1, x = "done", mk = { "Ned Jones" }, ev = now }),
        "GUILD", owner)
end
Tick(1)
check(R.EarnedByMe(), "the posters' own done requests do")

-- With a manager online, asking an ordinary guildie for the board also asks the manager, for just the
-- kinds that carry a right (rt): the rest stays spread over everyone.
FAKE.roster[3][9] = true
FireEvent("GUILD_ROSTER_UPDATE")
INJECT("YNM", Msg({ v = 1, t = "HI", ver = "0.39.1" }), "GUILD", "Bluey Heeler")
Tick(2)
local before = #SENT
B.Ask("Bingo Heeler")
local full, rt
for i = before + 1, #SENT do
    local ok, m = Ser:Deserialize(SENT[i].text)
    if ok and type(m) == "table" and m.t == "REQ" and m.w == "BRD" then
        if m.rt then rt = SENT[i].target else full = SENT[i].target end
    end
end
check(full == "Bingo Heeler" and rt == "Bluey Heeler", "board: everything from Bingo, the cards with rights from the manager ("
    .. tostring(full) .. ", " .. tostring(rt) .. ")")
check(not B.CanRelay("some_new_kind", "Bingo Heeler"), "a board kind nobody listed needs a manager to pass on (fails closed)")

-- Important flags from a member's copy are shown but not trusted; a moderator's own copy of the same
-- version confirms them, and the answers riding along still come in.
INJECT("YNM", Msg({ v = 1, t = "EVT", o = "Boss Hogg", id = 11, ti = "Guild meeting", at = at, k = "o", im = 1, an = true,
    ev = now }), "WHISPER", "Bingo Heeler")
Tick(1)
local e11 = store["Boss Hogg:11"]
check(e11 and e11.im == 1 and e11.imCopy and not Cal.IsImportant(e11), "a member's copy: flags shown, marked as from a copy")
-- A moderator's copy that itself came from a copy (ic) confirms nothing.
Cal.AskModerator("Bluey Heeler")
INJECT("YNM", Msg({ v = 1, t = "EVT", o = "Boss Hogg", id = 11, ti = "Guild meeting", at = at, k = "o", im = 1, an = true, ic = true,
    ev = now }), "WHISPER", "Bluey Heeler")
Tick(1)
check(not Cal.IsImportant(store["Boss Hogg:11"]), "a moderator passing on flags they got from a copy doesn't confirm them")
INJECT("YNM", Msg({ v = 1, t = "EVT", o = "Boss Hogg", id = 11, ti = "Guild meeting", at = at, k = "o", im = 1, an = true,
    rs = { ["Chilli Heeler"] = "y||" .. at .. "|" .. now }, ev = now }), "WHISPER", "Bluey Heeler")
Tick(1)
e11 = store["Boss Hogg:11"]
check(Cal.IsImportant(e11), "a moderator's own copy of the same version confirms them")
check(e11.rs and e11.rs["Chilli Heeler"] ~= nil, "and the answers with it are kept")

-- Titles: a forged boost can't push me past a rival who leads on first-hand records.
for i = 1, 6 do
    local owner = ({ "Chilli Heeler", "Bluey Heeler", "Boss Hogg" })[(i - 1) % 3 + 1]
    INJECT("YNM", Msg({ v = 1, t = "RQ", id = 40 + i, it = "Bolt of Silk", n = 1, x = "done", mk = { "Bingo Heeler" }, ev = now }),
        "GUILD", owner)
end
B.Ask("Bingo Heeler")
INJECT("YNM", Msg({ v = 1, t = "RQ", o = "Chilli Heeler", id = 24, it = "Bolt of Silk", n = 1, x = "done", mk = { "Ned Jones" },
    ev = now }), "WHISPER", "Bingo Heeler")
Tick(61)
check(R.CraftyBugger() == "Ned Jones" and not R.EarnedByMe(),
    "forged copies make me top on everything held, but not on first-hand records: no card (" .. tostring(R.CraftyBugger()) .. ")")

-- 9. Third review (15 Dec).
-- A leader named only in a member's copy can't send the lineup.
local e8b = store["Bluey Heeler:8"]
local lvBefore = e8b.lv
INJECT("YNM", Msg({ v = 1, t = "RLU", o = "Bluey Heeler", id = 8, ln = { "Bingo Heeler" }, lv = GetServerTime() }), "GUILD", "Bingo Heeler")
Tick(1)
check(store["Bluey Heeler:8"].lv == lvBefore, "a leader named only in a copy can't change the raid's lineup")
-- A member's copy of an Important event at version V with a made-up time; the moderator's real copy of V
-- replaces it whole, not just its flags.
local real = now + 5 * 3600
INJECT("YNM", Msg({ v = 1, t = "EVT", o = "Boss Hogg", id = 12, ti = "FAKE TIME", at = now + 600, k = "o", im = 1, ev = now }),
    "WHISPER", "Bingo Heeler")
Tick(1)
Cal.AskModerator("Bluey Heeler")
INJECT("YNM", Msg({ v = 1, t = "EVT", o = "Boss Hogg", id = 12, ti = "Officer meeting", at = real, k = "o", im = 1, ev = now }),
    "WHISPER", "Bluey Heeler")
Tick(1)
local e12 = store["Boss Hogg:12"]
check(e12.title == "Officer meeting" and e12.at == real and Cal.IsImportant(e12),
    "a moderator's copy of the same version replaces a member's made-up one whole")
-- A moderator's edit confirms flags that came from a copy.
INJECT("YNM", Msg({ v = 1, t = "EVT", o = "Chilli Heeler", id = 13, ti = "Chilli's thing", at = at, k = "o", im = 1, ev = now }),
    "WHISPER", "Bingo Heeler")
Tick(1)
check(store["Chilli Heeler:13"].imCopy, "flags from a member's copy are marked")
INJECT("YNM", Msg({ v = 1, t = "EVM", o = "Chilli Heeler", id = 13, ti = "Chilli's thing", at = at, k = "o", im = 1, ev = now + 5 }),
    "GUILD", "Bluey Heeler")
Tick(1)
check(Cal.IsImportant(store["Chilli Heeler:13"]), "a moderator's edit confirms them")
-- A forged copy can't take a rival's first-hand points away (it can only add a later version).
B.Ask("Bingo Heeler")
INJECT("YNM", Msg({ v = 1, t = "RQ", o = "Chilli Heeler", id = 41, it = "Bolt of Silk", n = 1, x = "cancel", ev = now + 50 }),
    "WHISPER", "Bingo Heeler")
Tick(61)
check(R.Store()["Chilli Heeler:41"].x == "cancel" and R.Store()["Chilli Heeler:41"].fhMk ~= nil and not R.EarnedByMe(),
    "a forged later copy doesn't erase the poster's first-hand makers")
-- A Streamers moderator's change, from a moderator's copy, stands against the owner's old card.
B.Ask("Bluey Heeler")
INJECT("YNM", Msg({ v = 1, t = "BRD", o = "Chilli Heeler", k = "strm", x = true, mb = "Bluey Heeler", ev = now + 30 }),
    "WHISPER", "Bluey Heeler")
Tick(1)
INJECT("YNM", Msg({ v = 1, t = "BRD", k = "strm", tw = "old_card", ev = now + 5 }), "GUILD", "Chilli Heeler")
Tick(1)
check(B.Store().streamers["Chilli Heeler"].x == true, "a moderator's removal from a moderator's copy stands against the owner's old card")

-- 10. Fourth review (15 Dec).
-- A moderator on a version that doesn't check its copies isn't trusted to pass on Important flags.
INJECT("YNM", Msg({ v = 1, t = "HI", ver = "0.39.0" }), "GUILD", "Bluey Heeler")
Tick(1)
check(not ns.ChecksCopies("Bluey Heeler") and ns.ChecksCopies("Bingo Heeler"), "who checks their copies, by the version in their hello")
INJECT("YNM", Msg({ v = 1, t = "EVT", o = "Chilli Heeler", id = 14, ti = "Old mod's copy", at = at, k = "o", im = 1, ev = now }),
    "WHISPER", "Bluey Heeler")
Tick(1)
local e14 = store["Chilli Heeler:14"]
check(e14 and e14.imCopy and not Cal.IsImportant(e14), "a moderator on an older version: their copy's flags stay unconfirmed")
check(not B.CanRelay("mgr", "Bluey Heeler"), "and a manager on an older version can't pass on the managers list")
INJECT("YNM", Msg({ v = 1, t = "HI", ver = "0.39.1" }), "GUILD", "Bluey Heeler")
Tick(1)
-- A raid's lineup in a member's copy isn't taken (the lineup is the leader's).
INJECT("YNM", Msg({ v = 1, t = "EVT", o = "Boss Hogg", id = 15, ti = "Raid", at = at, k = "r", ln = { "Bingo Heeler" }, lv = now + 100,
    ev = now }), "WHISPER", "Bingo Heeler")
Tick(1)
local e15 = store["Boss Hogg:15"]
check(e15 and not (e15.lv and e15.lv >= now + 100), "a member's copy can't set a raid's lineup")

-- 11. Fifth review (15 Dec).
-- An edit (EVM) from a moderator on an older addon can't confirm flags or a leader for everyone.
INJECT("YNM", Msg({ v = 1, t = "HI", ver = "0.39.0" }), "GUILD", "Bluey Heeler")
Tick(1)
INJECT("YNM", Msg({ v = 1, t = "EVM", o = "Chilli Heeler", id = 16, ti = "Edited", at = at, k = "r", im = 1, ld = "Bingo Heeler",
    ev = now + 5 }), "GUILD", "Bluey Heeler")
Tick(1)
local e16 = store["Chilli Heeler:16"]
check(e16 and e16.imCopy and e16.ldCopy and not Cal.IsImportant(e16) and not ns.Gather.CanGather("Bingo Heeler", e16),
    "an older moderator's edit: its flags and leader stay unconfirmed")
INJECT("YNM", Msg({ v = 1, t = "HI", ver = "0.39.1" }), "GUILD", "Bluey Heeler")
Tick(1)
-- A member's copy brings a lineup change when the leader it names is the one already held.
INJECT("YNM", Msg({ v = 1, t = "EVT", id = 17, ti = "Raid", at = at, k = "r", ld = "", ev = now }), "GUILD", "Chilli Heeler")
Tick(1)
INJECT("YNM", Msg({ v = 1, t = "EVT", o = "Chilli Heeler", id = 17, ti = "Raid", at = at, k = "r", ld = "", ln = { "Ned Jones" },
    lv = now + 1, ev = now + 1 }), "WHISPER", "Bingo Heeler")
Tick(1)
check(store["Chilli Heeler:17"].lv == now + 1, "a member's copy brings the lineup when the leader isn't in doubt")
