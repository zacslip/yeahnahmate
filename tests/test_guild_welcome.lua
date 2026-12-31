-- The guild's welcome (GuildWelcome.lua): the card the guild master and managers write, who may write it,
-- its page on the GM tab, one online guildie posting it when someone joins, the pop-up, and getting on
-- with versions before 0.41.0 (which had milestone cards too).
math.randomseed(31)
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
local function Msg(t) t.v = 1; return Ser:Serialize(t) end
local function Sent(t, from)
    local list = {}
    for i = (from or 1), #SENT do
        local ok, m = Ser:Deserialize(SENT[i].text)
        if ok and type(m) == "table" and m.t == t then m._target = SENT[i].target; m._channel = SENT[i].channel; list[#list + 1] = m end
    end
    return list
end
local B, W, UI, L = ns.Board, ns.GuildWelcome, ns.UI, ns.L
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
INJECT("YNM", Msg({ t = "HI", ver = "0.13.0" }), "GUILD", "Bluey Heeler")
INJECT("YNM", Msg({ t = "HI", ver = "0.13.0" }), "GUILD", "Chilli Heeler")
Tick(15)
local now = GetServerTime()

-- A member can't change it.
check(not W.CanEdit() and not W.Set({ m = "Hi {name}", on = true, gc = true, wr = 1 }), "a member can't change the welcome")

-- Chilli is guild master and names Bingo and me as managers.
FAKE.roster[4][3] = 0
ns.Guild.Scan()
INJECT("YNM", Msg({ t = "BRD", k = "mgr", mg = { "Bingo Heeler", "Ned Jones" }, ev = now + 1 }), "GUILD", "Chilli Heeler")
Tick(1)
check(W.CanEdit(), "a manager can")

-- The welcome card: defaults, a manager's save, a non-manager's dropped.
local w = W.Get()
check(not w.on and w.gc and w.wr == 1 and w.m:find("{name}", 1, true), "welcome defaults: off, guild chat, officers and up")
local before = #SENT + 1
check(W.Set({ m = "Welcome {name}!", on = true, gc = true, wr = 2 }), "I save the welcome")
Tick(5)
local out = Sent("BRD", before)
local wels = {}
for _, m in ipairs(out) do if m.k == "wel" then wels[#wels + 1] = m end end
check(#wels == 1 and wels[1].wr == 2 and wels[1].on == true and wels[1]._channel == "GUILD", "the welcome goes to the guild")
INJECT("YNM", Msg({ t = "BRD", k = "wel", m = "Bluey's welcome", on = true, gc = true, wr = 0, ev = now + 999 }), "GUILD", "Bluey Heeler")
Tick(1)
check(W.Get().m == "Welcome {name}!", "a non-manager's welcome is dropped")

-- A guildie who asks for the board gets the welcome I wrote.
before = #SENT + 1
INJECT("YNM", Msg({ t = "REQ", w = "BRD" }), "WHISPER", "Bandit Heeler")
Tick(30)
local wels2 = 0
for _, m in ipairs(Sent("BRD", before)) do if m._target == "Bandit Heeler" and m.k == "wel" then wels2 = wels2 + 1 end end
check(wels2 == 1, "asked for the board: the welcome goes with it")

---------------------------------------------------------------------------------------------------
-- The page on the GM tab
UI.Open("gm")
Tick(1)
local gm
for _, o in ipairs(CREATED) do if o.viewCards and o.welcomeView then gm = o end end
check(gm and #gm.viewCards == 4, "GM tab: Managers, Moderators, Welcome, Features cards")
check(gm.viewCards[3].green:IsShown() and gm.viewCards[3].text:GetText():find(L.WEL_CARD_ON, 1, true), "Welcome card green while it's on")
-- Welcome page: loads what's saved, rank stepper, Save.
gm.viewCards[3]:Click()
Tick(1)
check(gm.welcomeView:IsShown() and gm.welE.msg:GetText() == "Welcome {name}!" and gm.welE.on:GetChecked(), "Welcome page loads the saved card")
check(gm.welE.preview:GetText() == "[Yeah Nah Mate] Welcome Ned!", "welcome preview: " .. gm.welE.preview:GetText())
gm.welE.less:Click()
Tick(1)
gm.welE.save:Click()
Tick(1)
check(W.Get().wr < 2, "the rank stepper changes who posts it (" .. W.Get().wr .. ")")

gm.viewCards[1]:Click(); Tick(1)
gm.viewCards[3]:Click(); Tick(1)
gm.welE.msg:SetText("  ")
gm.welE.msg:SetText("")
gm.welE.save:Click()
Tick(1)
check(W.Get().m == "Welcome {name}!", "an empty message isn't saved")

---------------------------------------------------------------------------------------------------
-- The pop-up (chat sends land in WHISPERS, the stub's SendChatMessage)
local function Chats(from) local n = {} for i = from, #WHISPERS do n[#n + 1] = WHISPERS[i] end return n end
local w0, s0, ch
INJECT("YNM", Msg({ t = "MSF", m = "Welcome Newbie!" }), "GUILD", "Bluey Heeler")
Tick(1)
check(ns.Toast.IsShown(), "a guildie's welcome pops up")
ns.settings.pop.milestone = false
check(not ns.Toast.Allowed("milestone"), "and the Settings switch turns it off")
ns.settings.pop.milestone = true

---------------------------------------------------------------------------------------------------
-- The welcome (step 3): one online addon user at or above the rank posts it; backups wait.
check(W.Set({ m = "Welcome {name}! Say g'day", on = true, gc = true, wr = 1 }), "welcome on, officers and up")
Tick(20)
local function Join(name) FireEvent("CHAT_MSG_SYSTEM", name .. " has joined the guild.") end

-- I'm rank 4: not one of the posters (Chilli the GM, Bluey the officer are).
local posters = W.Posters(1)
check(#posters == 2 and posters[1] == "Chilli Heeler" and posters[2] == "Bluey Heeler", "posters: GM then officer (" .. table.concat(posters, ",") .. ")")
w0 = #WHISPERS + 1
Join("Newbie Person")
Tick(60)
check(#Chats(w0) == 0, "not my rank: I don't post it")

-- Now I'm an officer too: third in line (Chilli 0, Bluey 1, Ned 1). Chilli posts first: I stand down.
FAKE.myRank = 1
ns.Guild.Scan()
check(W.Posters(1)[3] == "Ned Jones", "I'm third in line")
w0 = #WHISPERS + 1
Join("Second Newbie")
Tick(5)
INJECT("YNM", Msg({ t = "MSW", n = "Second Newbie" }), "GUILD", "Chilli Heeler")
Tick(60)
check(#Chats(w0) == 0, "the first in line posted it: I don't")

-- Nobody ahead of me posts: after my turn (3 + 2 x 15 s) I do, and tell the guild's addons.
w0, s0 = #WHISPERS + 1, #SENT + 1
Join("Third Newbie")
Tick(20)
check(#Chats(w0) == 0, "still waiting my turn at 20 s")
Tick(20)
ch = Chats(w0)
check(#ch == 1 and ch[1].kind == "GUILD" and ch[1].text == "[Yeah Nah Mate] Welcome Third! Say g'day", "backup: I post it (" .. tostring(ch[1] and ch[1].text) .. ")")
local msw = Sent("MSW", s0)
check(#msw == 1 and msw[1].n == "Third Newbie" and msw[1]._channel == "GUILD", "and tell the guild's addons it's done")
w0 = #WHISPERS + 1
FireEvent("CHAT_MSG_SYSTEM", "Third Newbie has left the guild.")
Join("Third Newbie")
Tick(60)
check(#Chats(w0) == 0, "a quick leave and rejoin isn't welcomed twice")

-- Welcome switched off, or my posting switched off: nothing from me.
ns.settings.msNoPost = true
w0 = #WHISPERS + 1
Join("Fourth Newbie")
Tick(60)
check(#Chats(w0) == 0, "my posting switched off: I step aside")
ns.settings.msNoPost = nil
check(W.Set({ m = "Hi {name}", on = false, gc = true, wr = 1 }), "welcome off")
Tick(20)
w0 = #WHISPERS + 1
Join("Fifth Newbie")
Tick(60)
check(#Chats(w0) == 0, "welcome off: nothing")

-- Other system lines don't count; the dev test posts nothing without live.
w0 = #WHISPERS + 1
FireEvent("CHAT_MSG_SYSTEM", "You have learned a new spell.")
W.PostFor("Testy", "dry")
Tick(60)
check(#Chats(w0) == 0, "a dry welcome and other system lines send nothing")
W.PostFor("Testy", "live")
Tick(1)
ch = Chats(w0)
check(#ch == 1 and ch[1].text == "[Yeah Nah Mate] Hi Testy", "a live welcome posts now " .. #ch .. " " .. tostring(ch[1] and ch[1].text))
FAKE.myRank = nil
ns.Guild.Scan()


---------------------------------------------------------------------------------------------------
-- Versions before 0.41.0
INJECT("YNM", Msg({ t = "BRD", k = "mgr", mg = { "Bingo Heeler", "Ned Jones" }, ev = GetServerTime() }), "GUILD", "Chilli Heeler")
Tick(700)
-- Their milestone cards are ignored: not kept, nothing posted when I level up.
INJECT("YNM", Msg({ t = "BRD", k = "ms", id = "Bingo Heeler:5", ty = "lvl", n = 34, m = "{name} hit {level}!", gc = true, pu = true,
    on = true, ev = GetServerTime() }), "GUILD", "Bingo Heeler")
Tick(1)
check(B.Store().ms == nil, "an older version's milestone card isn't kept")
w0, s0 = #WHISPERS + 1, #SENT + 1
FireEvent("PLAYER_LEVEL_UP", 34)
Tick(5)
check(#Chats(w0) == 0 and #Sent("MSF", s0) == 0, "levelling up posts nothing")
-- Their checksum (msh) covers cards we don't hold: it never sends anyone asking.
s0 = #SENT + 1
INJECT("YNM", Msg({ t = "HI", ver = "0.40.2", ask = true, msh = 12345 }), "GUILD", "Bingo Heeler")
Tick(60)
local asks = 0
for _, m in ipairs(Sent("REQ", s0)) do if m.w == "BRD" then asks = asks + 1 end end
check(asks == 0, "an older version's checksum doesn't make a manager ask for its board (" .. asks .. ")")
-- A newer version whose welcome differs from mine: a manager does ask. The same welcome: nobody does.
s0 = #SENT + 1
INJECT("YNM", Msg({ t = "HI", ver = "0.41.0", ask = true, wlh = W.Hash() }), "GUILD", "Bluey Heeler")
Tick(60)
for _, m in ipairs(Sent("REQ", s0)) do if m.w == "BRD" then asks = asks + 1 end end
check(asks == 0, "the same welcome: nobody asks")
INJECT("YNM", Msg({ t = "HI", ver = "0.41.0", ask = true, wlh = W.Hash() + 1 }), "GUILD", "Bluey Heeler")
Tick(60)
for _, m in ipairs(Sent("REQ", s0)) do if m.w == "BRD" and m._target == "Bluey Heeler" then asks = asks + 1 end end
check(asks == 1, "a different welcome: a manager asks for their board")
-- My own hello carries the new checksum, not the old one.
local hello = {}
ns.Fire("HI_OUT", hello)
local hi = hello
check(hi and hi.wlh == W.Hash() and hi.msh == nil, "my hello carries the welcome's checksum under its new name")

check(#ERRORS == 0, "no errors (" .. tostring(ERRORS[1]) .. ")")
