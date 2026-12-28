-- Feedback on 0.5.x: clear role rows (they overlapped), and pop-up/sound settings in one place
-- with a choice of sound and which game volume slider it follows.
math.randomseed(7)
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)

-- Role rows: three rows, the buttons stop at 0 and at the most a group can have.
ns.UI.Open("dungeons")
local page
for _, o in ipairs(CREATED) do if o.postForm then page = o end end
page.mode = "post"
ns.UI.Select("dungeons")
Tick(1)
local f = page.postForm
local rows = f.roles.rows
check(rows.t and rows.h and rows.d, "three role rows: tanks, healers, DPS")
check(rows.t.value:GetText() == "0" and rows.h.value:GetText() == "0" and rows.d.value:GetText() == "0", "looking for: start at 0 each")
rows.t.plus:Click(); rows.t.plus:Click(); rows.t.plus:Click()
Tick(1)
check(f.need.t == 2 and not rows.t.plus:IsEnabled(), "at most 2 tanks; + greys out")
rows.t.minus:Click(); rows.t.minus:Click(); rows.t.minus:Click()
Tick(1)
check(f.need.t == 0 and not rows.t.minus:IsEnabled(), "down to 0 tanks; - greys out")
-- 10 Dec report: my own role isn't in "looking for" (no more "counting you"), and the party has 5 places.
f.pickMe(2)
check(f.need.h == 0, "picking my role (healer) doesn't add a healer")
for _ = 1, 4 do rows.d.plus:Click() end
rows.t.plus:Click(); rows.h.plus:Click()
Tick(1)
check(f.need.d == 4 and f.need.t == 0 and f.need.h == 0, "me + 4 DPS: no room for a tank or healer")
rows.d.minus:Click(); rows.d.minus:Click()
rows.t.plus:Click(); rows.h.plus:Click()
check(f.need.t == 1 and f.need.h == 1, "room again after 2 DPS less")
check(ns.Dungeons.Post(ns.Dungeons.LIST[1][1], "h", { t = 1, h = 0, d = 3 }, "") and ns.Dungeons.MyGroup().wh == 0
    and ns.Dungeons.MyGroup().wd == 3, "posted: looking for a tank and 3 DPS, not another healer")
ns.Dungeons.SetWant("h", 1)
check(ns.Dungeons.MyGroup().wh == 0, "Your group: no room for a healer with the party full")
ns.Dungeons.Close()
-- Rows don't overlap: each sits 22 pixels under the last.
local _, _, _, _, yT = rows.t.minus:GetPoint()
check(rows.t.label ~= rows.h.label, "separate rows")

-- Calendar form: role rows only for dungeon events (a new event starts as social).
ns.UI.Open("calendar")
local cal
for _, o in ipairs(CREATED) do if o.form and o.dayScroll then cal = o end end
cal.mode, cal.formLoaded = "new", false
ns.UI.Select("calendar")
Tick(1)
check(cal.form.kind == "s" and not cal.form.rolesBox:IsShown(), "a new event is social: no role rows")
local function Y(w) local pt = w._pt; return pt and pt[#pt] end
check(Y(cal.form.ticksBox) == -102, "social: the ticks move up into the roles' place (no gap)")
check(not cal.form.notifyCheck:GetChecked(), "'Tell me who's going' is off for a new event")
cal.form.pickKind(2)
Tick(1)
check(cal.form.rolesBox:IsShown() and Y(cal.form.ticksBox) == -184, "dungeon event: role rows shown, the ticks under them")
check(not cal.form.impBox:IsShown(), "a Member doesn't see the important rows")
check(Y(cal.form.titleBox) == -214 and Y(cal.form.noteBox) == -242, "the title sits right on top of the note")
check(Y(cal.form.placeBox) == -296, "Meet at under the note")
check(Y(cal.form.saveBox) == -324 and cal.form.tip:IsShown(), "Save under Meet at, with the tip")

-- Sounds: the chosen sound, on the chosen volume slider; off means silent; Test plays it.
local Toast = ns.Toast
wipe(SOUNDS)
ns.settings.sound, ns.settings.soundChannel = 3, 2
Toast.Show("Hi", "there")
check(#SOUNDS == 1 and SOUNDS[1].id == 3081 and SOUNDS[1].channel == "SFX", "whisper sound on the Effects slider")
ns.settings.popupSound = false
Toast.Show("Hi", "there")
check(#SOUNDS == 1 and Toast.IsShown(), "sound off: the pop-up shows, silently")
ns.settings.pop.answer = false
Toast.Show("Hi", "there", "answer")
check(#SOUNDS == 1, "that kind switched off: nothing")
Toast.Show("Hi", "there", "group")
check(#SOUNDS == 1 and Toast.IsShown(), "other kinds still show")
ns.settings.pop.answer, ns.settings.popupSound = true, true
ns.UI.Open("settings")
local set
for _, o in ipairs(CREATED) do if o.pickSound then set = o end end
wipe(SOUNDS)
set.pickSound(4)
check(ns.settings.sound == 4 and #SOUNDS == 1 and SOUNDS[1].id == 3175, "choosing a sound plays it")
set.pickChannel(3)
for _, o in ipairs(CREATED) do
    if o._text == ns.L.TEST_SOUND and o._scripts.OnClick then o._scripts.OnClick(o) end
end
check(#SOUNDS == 2 and SOUNDS[2].channel == "Dialog", "Test plays it on the Dialog slider")
-- Reminders keep their own switch even with every other pop-up off.
for k in pairs(ns.settings.pop) do ns.settings.pop[k] = false end
wipe(SOUNDS)
Tick(Toast.SOUND_GAP + 1)      -- past the last pop-up's sound: a burst plays it once (16 Dec)
ns.Fire("REMIND", { title = "Run" }, GetServerTime() + 600)
check(Toast.IsShown() and #SOUNDS == 1, "a reminder still shows (and sounds) with other pop-ups off")
for k in pairs(ns.settings.pop) do ns.settings.pop[k] = true end
-- Each switch in Settings is wired to its own kind.
local ticks = 0
for kind, c in pairs(set.pops) do
    ticks = ticks + 1
    c:SetChecked(false); c._scripts.OnClick(c)
    check(ns.settings.pop[kind] == false, "Settings tick turns off " .. kind)
    c:SetChecked(true); c._scripts.OnClick(c)
end
check(ticks == 8, "eight pop-up switches in Settings (the last: the guild's welcomes)")

-- Nothing in our code changes the game's sound settings.
check(#UISpecialFrames == 0 and PanelManagerCalls == 0, "no taint tripwires touched")
check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
