-- The guild's switches (Features.lua, UI/GMFeatures.lua): what's on with nothing set, in a guild new to the
-- addon and in one that had it before; who may change them; what a part that's off stops; where raids are.
math.randomseed(41)
YeahNahMateDB = nil
FAKE.myRank = 4
NEW_GUILD = true
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
NEW_GUILD = nil
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
local function Msg(t) t.v = 1; return Ser:Serialize(t) end
local function Sent(from, want)
    local n = 0
    for i = from, #SENT do
        local ok, m = Ser:Deserialize(SENT[i].text)
        if ok and type(m) == "table" and want(m) then n = n + 1 end
    end
    return n
end
local F, B, UI, L, Cal = ns.Features, ns.Board, ns.UI, ns.L, ns.Calendar
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
for _, who in ipairs({ "Bluey Heeler", "Chilli Heeler", "Bingo Heeler" }) do
    INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION, ra = "Orc", fth = 0 }), "GUILD", who)
end
Tick(20)
local function TabShown(key)
    for _, o in ipairs(CREATED) do
        if o._kind == "Button" and o.sel and o._text == L["TAB_" .. key:upper()] and o._pt and o._pt[3] == -82 then return o:IsShown() end
    end
end

---------------------------------------------------------------------------------------------------
-- Nothing set, a guild new to the addon
check(ns.GuildData().born == ns.VERSION, "new guild data remembers the version that made it")
for _, k in ipairs(F.LIST) do check(F.On(k) == (k ~= "clans"), "new guild, nothing set: " .. k .. (k == "clans" and " is off" or " is on")) end
check(F.On("home") and F.On("roster") and F.On("gm") and F.On("settings"), "Home, Roster, GM and Settings are always on")
local mode, picked = F.RaidMode()
check(mode == "a" and not picked and not ns.RaidPlan.PostOff(), "no Discord raids: raids are posted in the addon")
UI.Open("home"); Tick(1)
UI.Select("clans"); Tick(1)
check(not UI.Showing("clans") and UI.Showing("home"), "a tab that's off can't be opened: Home instead")
UI.Select("raids"); Tick(1)
check(UI.Showing("raids"), "Raids opens")
local page
for _, o in ipairs(CREATED) do if o.viewBtns and o.list and o.list.warn then page = o end end
check(not page.list.warn:IsShown() and not page.list.refresh:IsShown() and page.post:IsEnabled()
    and page.list.empty:GetText() == L.RAIDS_ALL_EMPTY, "no word of Discord on the Raids tab; Post a raid works")

-- A member can't change them; nor can their message.
check(not F.CanEdit() and not F.Set("ask", false) and not F.SetRaidMode("d") and F.On("ask"), "a member can't change the switches")
local now = GetServerTime()
INJECT("YNM", Msg({ t = "BRD", k = "feat", off = { "ask" }, ev = now }), "GUILD", "Bluey Heeler")
Tick(1)
check(F.On("ask") and F.Saved() == nil, "a non-manager's switches are dropped")

-- The guild master's count.
FAKE.roster[4][3] = 0             -- Chilli
ns.Guild.Scan()
INJECT("YNM", Msg({ t = "BRD", k = "feat", off = { "ask", "somethingnew", 5, "BAD!" }, rm = "d", ev = now }), "GUILD", "Chilli Heeler")
Tick(1)
check(not F.On("ask") and F.On("clans"), "the guild master's switches: Ask off, Clans on")
check(F.Saved().off.somethingnew and not F.Saved().off["BAD!"], "a newer version's part is remembered, junk isn't")
check(select(1, F.RaidMode()) == "d" and select(2, F.RaidMode()) and ns.RaidPlan.PostOff(), "raids on Discord: no posting here")
INJECT("YNM", Msg({ t = "BRD", k = "feat", off = {}, ev = now - 50 }), "GUILD", "Chilli Heeler")
Tick(1)
check(not F.On("ask"), "an older version doesn't undo a newer one")
-- a copy through someone who couldn't have written it
INJECT("YNM", Msg({ t = "BRD", k = "feat", off = { "raids" }, ev = now + 5, o = "Chilli Heeler" }), "WHISPER", "Bluey Heeler")
Tick(1)
check(F.On("raids"), "a copy passed on by a member doesn't count")

---------------------------------------------------------------------------------------------------
-- I'm a manager: the page, and each part off in turn
INJECT("YNM", Msg({ t = "BRD", k = "mgr", mg = { "Ned Jones" }, ev = now + 1 }), "GUILD", "Chilli Heeler")
Tick(1)
UI.OpenGM("features"); Tick(1)
local gm
for _, o in ipairs(CREATED) do if o.featE then gm = o end end
check(UI.Showing("gm") and gm.featuresView:IsShown() and gm.viewCards[4].bar:IsShown(), "GM > Features opens")
check(not gm.featE.rows.ask.check:GetChecked() and gm.featE.rows.clans.check:GetChecked() and gm.featE.raidBtns[2].sel:IsShown(),
    "the page shows what's picked")
check(gm.featE.by:GetText():find("Chilli", 1, true), "and who picked it")
local before = #SENT + 1
gm.featE.rows.ask.check:SetChecked(true)
gm.featE.rows.ask.check:GetScript("OnClick")(gm.featE.rows.ask.check)
Tick(5)
check(F.On("ask") and Sent(before, function(m) return m.k == "feat" and m.off[1] == "somethingnew" and #m.off == 1 and m.rm == "d" end) == 1,
    "ticking Ask sends the new switches once, with the rest as they were")
before = #SENT + 1
UI.Select("home"); Tick(1); UI.OpenGM("features"); Tick(5)
check(Sent(before, function(m) return m.k == "feat" end) == 0, "looking at the page sends nothing")
gm.featE.raidBtns[1]:Click(); Tick(5)
check(select(1, F.RaidMode()) == "a" and Sent(before, function(m) return m.k == "feat" and m.rm == "a" end) == 1, "raids on the addon")

-- What each part's messages are.
local PROBES = {
    dungeons = { { t = "GRP" }, { t = "SIGN" }, { t = "AVL" } },
    professions = { { t = "PROF" }, { t = "RQ" }, { t = "REQ", w = "PROF" }, { t = "TRN" } },
    ask = { { t = "QQ" }, { t = "QA" }, { t = "REQ", w = "QS" } },
    ladder = { { t = "LAD" }, { t = "REQ", w = "LAD" } },
    clans = { { t = "CMT" }, { t = "CHG" }, { t = "CRS", r = "Orc" }, { t = "CRA" } },
    raids = { { t = "RN" }, { t = "RLM" }, { t = "EVT", k = "r", rd = "bd" }, { t = "CRS", r = ns.Raids.ROLL }, { t = "BRD", k = "rdc" } },
    streamers = { { t = "BRD", k = "strm" } },
    calendar = { { t = "EVT", k = "s" } },
    leveling = {},
}
local ALWAYS = { { t = "HI" }, { t = "ST" }, { t = "POS" }, { t = "ALT" }, { t = "ME" }, { t = "BRD", k = "info" }, { t = "BRD", k = "rank" },
    { t = "BRD", k = "mgr" }, { t = "BRD", k = "feat" }, { t = "BRD", k = "wel" }, { t = "BRD", k = "clr" }, { t = "MSF" }, { t = "RCL" },
    { t = "REQ", w = "BRD" }, { t = "REQ", w = "ALT" }, { t = "REQ", w = "SYNC" } }
for _, off in ipairs(F.LIST) do
    F.Set(off, false); Tick(1)
    local ok, wrong = true, ""
    for part, list in pairs(PROBES) do
        for _, m in ipairs(list) do
            if F.Allows(m) ~= (part ~= off) then ok = false; wrong = wrong .. " " .. part .. ":" .. m.t end
        end
    end
    for _, m in ipairs(ALWAYS) do if not F.Allows(m) then ok = false; wrong = wrong .. " always:" .. m.t end end
    check(ok, off .. " off: only its own messages stop" .. wrong)
    for _, tab in ipairs({ "home", "roster", "calendar", "clans", "raids", "dungeons", "professions", "ask", "streamers", "ladder", "info", "gm", "leveling", "settings" }) do
        UI.Select(tab); Tick(1)
        if UI.Showing(tab) == (tab == off) then check(false, off .. " off: tab " .. tab .. " wrong") end
    end
    F.Set(off, true); Tick(1)
    check(F.On(off), off .. " on again")
end
-- Everything off at once.
for _, k in ipairs(F.LIST) do F.Set(k, false) end
Tick(1)
for _, tab in ipairs({ "home", "roster", "info", "gm", "settings", "breakdown" }) do UI.Select(tab); Tick(1); check(UI.Showing(tab), "everything off: " .. tab .. " still opens") end
UI.Select("home"); Tick(1)
local home
for _, o in ipairs(CREATED) do if o.nextHead and o.stats then home = o end end
check(home.stats[1]:IsShown() and home.stats[2]:IsShown() and not home.stats[3]:IsShown() and not home.stats[4]:IsShown()
    and not home.ask:IsShown() and home.nextHead:GetText() == "", "Home hides what's off")
before = #SENT + 1
check(ns.Comm.Send({ t = "GRP", d = "RFC" }, "GUILD") == false and #SENT == before - 1, "a part that's off sends nothing")
SlashCmdList.YEAHNAHMATE("roll"); SlashCmdList.YEAHNAHMATE("shop"); Tick(1)
check(not ns.ShopUI.IsShown() and not (ns.ClanRollUI.Pop() and ns.ClanRollUI.Pop():IsShown()), "/ynm roll and /ynm shop say it's off")
check(PRINTED[#PRINTED]:find(L.FEAT_OFF_CHAT, 1, true), "in chat")
check(not ns.LFGTab.Enabled() and not ns.LFGMarks.On() and not ns.ProfTab.Enabled(), "our tabs on the game's windows go")
for _, k in ipairs(F.LIST) do F.Set(k, true) end
Tick(1)

---------------------------------------------------------------------------------------------------
-- Nothing saved is lost; events follow the tab they belong to
local at = GetServerTime() + 3 * 3600
INJECT("YNM", Msg({ t = "EVT", id = 1, k = "s", ti = "Fishing", note = "", at = at, ev = GetServerTime() }), "GUILD", "Bluey Heeler")
INJECT("YNM", Msg({ t = "EVT", id = 2, k = "r", rd = "bd", ti = "Raid", note = "", ld = "", at = at, ev = GetServerTime() }), "GUILD", "Bluey Heeler")
Tick(1)
local n = #Cal.Upcoming(10)
check(n == 2 and #ns.Raids.List() == 1, "a social event and a raid (" .. n .. ")")
F.Set("calendar", false)
check(#Cal.Upcoming(10) == 1 and Cal.Upcoming(10)[1].e.rd == "bd", "Calendar off: the raid stays")
F.Set("calendar", true); F.Set("raids", false)
check(#Cal.Upcoming(10) == 1 and Cal.Upcoming(10)[1].e.k == "s", "Raids off: the social event stays")
F.Set("raids", true)
check(#Cal.Upcoming(10) == 2, "both back, nothing deleted")

-- A guildie on the same version who logs in with older switches gets asked / sent mine.
before = #SENT + 1
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION, fth = 0, ask = true }), "GUILD", "Bingo Heeler")
Tick(20)
check(Sent(before, function(m) return m.t == "BRD" and m.k == "feat" end) >= 1, "someone without the switches is sent them")
before = #SENT + 1
INJECT("YNM", Msg({ t = "HI", ver = "0.41.0", ask = true }), "GUILD", "Bluey Heeler")
Tick(40)
check(Sent(before, function(m) return m.k == "feat" end) == 0, "an older version isn't chased")

---------------------------------------------------------------------------------------------------
-- Testing as a manager without being one stays on this screen
INJECT("YNM", Msg({ t = "BRD", k = "mgr", mg = {}, ev = GetServerTime() + 5 }), "GUILD", "Chilli Heeler")
Tick(1)
SlashCmdList.YEAHNAHMATE("dev editor on")
local held = ns.GuildData().board.feat
before = #SENT + 1
F.Set("ladder", false); Tick(5)
check(not F.On("ladder") and ns.GuildData().board.feat == held and Sent(before, function(m) return m.k == "feat" end) == 0,
    "test editor: tried out here only, not saved or sent")
SlashCmdList.YEAHNAHMATE("dev editor off")
check(F.On("ladder"), "and gone when it's off")

---------------------------------------------------------------------------------------------------
-- A guild that had the addon before: Clans stays, and a manager's addon says so for new members
local g = ns.GuildData()
g.born, g.board.feat = nil, nil
check(F.On("clans"), "a guild that had the addon before keeps Clans")
check(not F.KeepOld() and g.board.feat == nil, "a member doesn't write that down")
INJECT("YNM", Msg({ t = "BRD", k = "mgr", mg = { "Ned Jones" }, ev = GetServerTime() + 9 }), "GUILD", "Chilli Heeler")
Tick(1)
before = #SENT + 1
g.board.rdc = {}
check(F.KeepOld() and g.board.feat.rm == "d", "a manager's addon does, once, with raids on Discord as they were")
g.board.rdc = nil
Tick(3)
check(Sent(before, function(m) return m.k == "feat" and #m.off == 0 and m.ev == 1 end) == 1 and not F.KeepOld(), "as the oldest version there can be")
INJECT("YNM", Msg({ t = "BRD", k = "feat", off = { "clans" }, ev = GetServerTime() }), "GUILD", "Chilli Heeler")
Tick(1)
check(not F.On("clans"), "so a real choice always beats it")
-- Discord raids seen, nobody picked: Discord.
g.board.rdc = { }
check(select(1, F.RaidMode()) == "d", "a guild with Discord raids: Discord by itself")
g.board.rdc = nil

---------------------------------------------------------------------------------------------------
-- Whoever saved the switches isn't a manager any more: a manager's addon saves the same ones again
g.board.feat = { off = { ask = true }, rm = "a", by = "Bluey Heeler", ev = 500 }
ns.Guild.complete = true
check(F.Adopt() and g.board.feat.by == ns.me and g.board.feat.ev == 501 and not F.On("ask") and F.RaidMode() == "a", "taken over, one version up")
check(not F.Adopt(), "once")
g.board.feat = { off = {}, by = "Chilli Heeler", ev = 500 }
check(not F.Adopt(), "not while a manager's name is on them")

-- New to the addon in a guild that isn't: Clans stays, and the first change doesn't switch it off
g.born, g.board.feat, g.older = "0.42.0", nil, nil
INJECT("YNM", Msg({ t = "HI", ver = "0.42.0", fth = 0 }), "GUILD", "Bingo Heeler"); Tick(1)
check(not F.On("clans"), "a hello from someone as new as me: still a new guild")
INJECT("YNM", Msg({ t = "HI", ver = "0.42.0", fth = 0, fo = 1 }), "GUILD", "Bingo Heeler"); Tick(1)
check(F.On("clans"), "a guildie had it before: Clans is on")
g.older = nil
INJECT("YNM", Msg({ t = "HI", ver = "0.41.0" }), "GUILD", "Bluey Heeler"); Tick(1)
F.Set("ask", false)
check(F.On("clans") and not F.On("ask"), "a guildie on an older version: the same, and Ask off leaves Clans on")

-- /ynm roll with one of the two rolls switched off opens the other
F.Set("clans", false)
ns.ClanRollUI.OpenPop(false)
check(ns.ClanRollUI.Pop():IsShown() and ns.ClanRollUI.Pop().race == ns.Raids.ROLL, "Clans off: the raid roll")
ns.ClanRollUI.ClosePop()
F.Set("clans", true); F.Set("raids", false)
ns.ClanRollUI.OpenPop(false)
check(ns.ClanRollUI.Pop().race ~= ns.Raids.ROLL, "Raids off: the clan roll")
ns.ClanRollUI.ClosePop()
F.Set("raids", true)

-- An important raid's pop-up with the Calendar off: Show goes to Raids
F.Set("calendar", false)
local at2, went = GetServerTime() + 1800, nil
local open = UI.Open
UI.Open = function(k) went = k end
ns.Fire("IMPORTANT", { title = "Big raid", rd = "bd", k = "r", at = at2 }, at2, 30)
for _, o in ipairs(CREATED) do if o.show and o.title and o.tab then o.show:Click() end end
UI.Open = open
check(went == "raids", "Show opens Raids (" .. tostring(went) .. ")")
check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
