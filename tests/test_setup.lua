-- The first steps card (UI/Setup.lua): only for the guild master of a guild new to the addon.
math.randomseed(42)
YeahNahMateDB = nil
FAKE.myRank = 0
NEW_GUILD = true
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
NEW_GUILD = nil
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
Tick(15)
local S, UI, L = ns.Setup, ns.UI, ns.L
check(ns.Board.IsGuildMaster(ns.me), "I'm the guild master")
UI.Open("home"); Tick(1)
check(not S.IsShown(), "not while the first-run questions wait")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
ns.UI.Open("home"); Tick(1)
local win
for _, o in ipairs(CREATED) do if o._name == "YeahNahMateWindow" or o._name == "YeahNahMateFrame" then win = o end end
if win then win:Hide(); win:Show() else S.WindowOpened() end
check(S.IsShown(), "it shows when the window opens")
local b = S.Box()
check(#b.steps == 4 and not b.steps[1].tick:IsShown() and not b.steps[4].tick:IsShown(), "four steps, none done")
b.steps[1].open:Click(); Tick(1)
check(not S.IsShown() and UI.Showing("gm"), "Open goes to the page")
if win then
    win:Hide(); win:Show()
    check(S.IsShown(), "back with the window")
    win:Hide()
    check(not S.IsShown(), "it goes when the window closes")
    S.Show()
    b.steps[1].open:Click(); Tick(1)
    check(win:IsShown() and not S.IsShown(), "Open with the window closed: the page, without the card on top")
end
check(win ~= nil, "(the main window was found)")
ns.Features.Set("ladder", false)
S.WindowOpened()
check(S.IsShown() and b.steps[1].tick:IsShown() and not b.steps[2].tick:IsShown(), "back next time, with that step ticked")
b.steps[4].open:Click(); Tick(1)
check(UI.Showing("info"), "the info step opens Info")
S.WindowOpened()
b.done:Click()
S.WindowOpened()
check(not S.IsShown() and ns.GuildData().setupDone, "Done: it doesn't come back")
S.Show()
check(S.IsShown(), "GM > Features > First steps opens it again")
b.CloseButton = b.CloseButton
b:Hide()
ns.GuildData().setupDone, ns.GuildData().born = nil, nil
check(not S.Wanted(), "not in a guild that had the addon before")
ns.GuildData().born = "0.42.0"
FAKE.myRank = 3; FAKE.roster[1][3] = 3; ns.Guild.Scan()
check(ns.Board.IsGuildMaster(ns.me) or not S.Wanted(), "not for anyone but the guild master")
check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
