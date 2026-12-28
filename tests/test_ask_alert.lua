-- Ask the Guild: the Ask button on the left, who helped on a finished card, the small opt-in alert for new
-- questions (combat, instances, +N more, fade, click, right-click, drag) and the Home line.
math.randomseed(21)
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
local function Msg(t) return Ser:Serialize(t) end
local Q = ns.Questions
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
for _, name in ipairs({ "Bluey Heeler", "Chilli Heeler", "Bingo Heeler", "Bandit Heeler" }) do
    INJECT("YNM", Msg({ v = 1, t = "HI", ver = "0.10.1" }), "GUILD", name)
end
Tick(15)
local now = GetServerTime()

-- A finished card: asker, id, days ago it was marked, helpers.
local function Done(asker, id, daysAgo, helpers)
    local at = now - daysAgo * 86400 - 3600
    INJECT("YNM", Msg({ v = 1, t = "QQ", id = id, tx = "Question " .. id, tp = "other", u = at + Q.OPEN, at = at,
        ev = now - daysAgo * 86400, x = "done", hp = helpers }), "GUILD", asker)
end

Done("Bluey Heeler", 1, 20, { "Chilli Heeler" })
INJECT("YNM", Msg({ v = 1, t = "QQ", id = 7, tx = "still open", tp = "other", u = now + 3600, at = now, ev = now }), "GUILD", "Bluey Heeler")
Tick(1)
check(Q.Helpers(Q.Get("Bluey Heeler:1"))[1] == "Chilli Heeler", "a finished card says whose answer helped")

-- The Ask tab: Ask a question on the left, the cards on the right.
ns.UI.Open("ask")
Tick(1)
local page
for _, o in ipairs(CREATED) do if o.listView and o.viewCards and o.browse then page = o end end
check(page ~= nil and page.browse:IsShown() and page.askBtn:IsShown(), "the Ask tab opens on the cards; Ask a question is there")

-- 8c: the alert. Off until ticked.
check(ns.settings.qAlert == false and page.alertMe.text:GetText():find("Off", 1, true), "the alert card says off until clicked")
INJECT("YNM", Msg({ v = 1, t = "QQ", id = 20, tx = "Where's the Undercity flight master?", tp = "other", u = now + 3600 * 48, at = now, ev = now }), "GUILD", "Chilli Heeler")
Tick(1)
check(not ns.QAlert.IsShown(), "no alert while it's off")
page.alertMe:Click()
Tick(1)
check(ns.settings.qAlert == true and page.alertMe.text:GetText():find("On", 1, true) and page.alertMe.green:IsShown(), "clicking the card turns it on (green)")
INJECT("YNM", Msg({ v = 1, t = "QQ", id = 21, tx = "What drops the Robe of the Moccasin?", tp = "gear", u = now + 3600 * 48, at = now, ev = now }), "GUILD", "Bingo Heeler")
Tick(1)
check(ns.QAlert.IsShown() and ns.QAlert.Key() == "Bingo Heeler:21", "a new question: the small alert")
-- Another while it shows: "+1 more".
INJECT("YNM", Msg({ v = 1, t = "QQ", id = 22, tx = "Best mining spot at 40?", tp = "professions", u = now + 3600 * 48, at = now, ev = now }), "GUILD", "Bandit Heeler")
Tick(1)
local alert
for _, o in ipairs(CREATED) do if o.btn and o.more then alert = o end end
check(alert and alert.more:GetText():find("+1", 1, true), "+1 more while one shows")
-- It fades and goes after 15 s, then the next one shows.
Tick(17)
check(ns.QAlert.IsShown() and ns.QAlert.Key() == "Bandit Heeler:22", "after 15 s it goes and the next one shows")
-- The mouse on it holds it.
alert.btn:GetScript("OnEnter")(alert.btn)
Tick(30)
check(ns.QAlert.IsShown(), "it stays while the mouse is on it")
alert.btn:GetScript("OnLeave")(alert.btn)
-- Click opens the card.
ns.QAlert.Click("LeftButton")
Tick(1)
check(not ns.QAlert.IsShown() and page.openKey == "Bandit Heeler:22" and page.cardView:IsShown(), "click opens the card")

-- In combat it waits; in a dungeon it waits.
FAKE.combat = true
INJECT("YNM", Msg({ v = 1, t = "QQ", id = 23, tx = "Anyone got a spare Swiftthistle?", tp = "other", u = now + 3600 * 48, at = now, ev = now }), "GUILD", "Bluey Heeler")
Tick(3)
check(not ns.QAlert.IsShown(), "not in combat")
FAKE.combat = nil
FAKE.instance = true
Tick(8)
check(not ns.QAlert.IsShown(), "not in a dungeon")
FAKE.instance = nil
Tick(8)
check(ns.QAlert.IsShown() and ns.QAlert.Key() == "Bluey Heeler:23", "shows once out of combat and out of the dungeon")

-- Right-click closes it and any waiting.
INJECT("YNM", Msg({ v = 1, t = "QQ", id = 24, tx = "q24", tp = "other", u = now + 3600 * 48, at = now, ev = now }), "GUILD", "Chilli Heeler")
Tick(1)
check(ns.QAlert.Queued() == 1, "one waiting")
ns.QAlert.Click("RightButton")
Tick(5)
check(not ns.QAlert.IsShown() and ns.QAlert.Queued() == 0, "right-click closes it and the waiting ones")

-- One I've answered already, or one taken down, doesn't show.
INJECT("YNM", Msg({ v = 1, t = "QQ", id = 25, tx = "q25", tp = "other", u = now + 3600 * 48, at = now, ev = now }), "GUILD", "Chilli Heeler")
INJECT("YNM", Msg({ v = 1, t = "QQ", id = 26, tx = "q26", tp = "other", u = now + 3600 * 48, at = now, ev = now }), "GUILD", "Bingo Heeler")
INJECT("YNM", Msg({ v = 1, t = "QQ", id = 26, ev = now + 5, x = "cancel" }), "GUILD", "Bingo Heeler")
Tick(20)
check(not ns.QAlert.IsShown() or ns.QAlert.Key() ~= "Bingo Heeler:26", "a taken-down question doesn't alert")
Tick(20)

-- My own questions don't alert me.
local before = ns.QAlert.Queued()
INJECT("YNM", Msg({ v = 1, t = "QQ", id = 27, tx = "mine", tp = "other", u = now + 3600 * 48, at = now, ev = now }), "GUILD", ns.me)
Tick(1)
check(not ns.QAlert.IsShown(), "my own question doesn't alert me")

-- Dragging saves where it was left.
INJECT("YNM", Msg({ v = 1, t = "QQ", id = 28, tx = "q28", tp = "other", u = now + 3600 * 48, at = now, ev = now }), "GUILD", "Bandit Heeler")
Tick(1)
check(ns.QAlert.IsShown(), "shown")
alert.btn:GetScript("OnDragStart")(alert.btn)
alert.btn:GetScript("OnDragStop")(alert.btn)
check(type(ns.settings.qAlertPos) == "table" and ns.settings.qAlertPos[3] == 10, "where it's dragged to is saved")
ns.QAlert.Click("LeftButton")       -- the click that ends a drag doesn't open anything
check(ns.QAlert.IsShown(), "the mouse-up after a drag doesn't count as a click")
Tick(1)
ns.QAlert.Click("LeftButton")       -- the next real click does
Tick(1)
check(not ns.QAlert.IsShown() and page.openKey == "Bandit Heeler:28", "the next click after a drag opens the card")

-- Ticked off: it goes.
page.alertMe:Click()
Tick(1)
check(not ns.QAlert.IsShown() and ns.settings.qAlert == false, "unticking hides it")

-- Home: open questions, click for the Ask tab.
ns.UI.Open("home")
Tick(1)
local home
for _, o in ipairs(CREATED) do if o.ask and o.live and o.near then home = o end end
check(home and home.ask:IsShown() and home.ask.text:GetText():find("Open questions", 1, true), "Home: open questions")
home.ask:Click()
Tick(1)
check(page.listView:IsShown() and page.view == "open", "the Home line opens the Ask tab at Open")

-- The layout (the row of buttons was a wall): Ask a question at the top of a sidebar, the views
-- as rows with counts, one Topic button with a menu.
ns.UI.Open("ask")
page.pickView(1)
Tick(1)
check(page.viewCards[1].text:GetText():find("open", 1, true) and page.viewCards[1].bar:IsShown() and not page.viewCards[2].bar:IsShown(),
    "the Open row is picked and shows how many")
check(page.viewTitle:GetText() == ns.L.Q_TITLE_OPEN, "the view's title over the cards")
check(page.alertMe:IsShown() and page.alertMe.pts:GetText() ~= "", "the alert card under the line")
check(not page.topicMenu:IsShown(), "the topic menu starts shut")
page.topicBtn:Click()
check(page.topicMenu:IsShown(), "Topic opens its menu")
page.topicMenu.rows[6]:Click()           -- Gear
Tick(1)
check(page.topic == "gear" and not page.topicMenu:IsShown() and page.topicBtn:GetText():find("Gear", 1, true), "picking a topic filters and shuts the menu")
page.pickTopicFilter(1)
page.viewCards[3]:Click()
Tick(1)
check(page.view == "answered" and page.viewTitle:GetText() == ns.L.Q_TITLE_ANSWERED, "clicking a view row picks it")
page.pickView(1)

-- Mark resolved with no answers: the asker sorted it themselves.
NOW = NOW + 120
local myKey = Q.Ask("Where's the Thousand Needles flight path?", "other")
check(myKey ~= nil, "I ask")
ns.UI.ShowQuestion(myKey)
Tick(1)
local cv = page.cardView
check(cv.mark:IsShown(), "Mark resolved shows on my question even with no answers")
-- The card: who and how long ago on top, the question under it; time left once, in the sidebar.
check(cv.info:GetText():find("ago", 1, true) and not cv.info:GetText():find("left", 1, true), "top line: who asked and how long ago")
check(cv.title:GetText():find("Thousand Needles", 1, true), "the question under it")
check(cv.left:GetText():find("left to answer", 1, true) and not cv.state:GetText():find("left", 1, true), "time left shows once, in the sidebar")
check(cv.cancel:IsShown() and cv.sideHint:GetText() == ns.L.Q_SIDE_ASKER, "Take it down and the asker's hint in the sidebar")
cv.mark:Click()
Tick(1)
check(cv.markDone:IsShown() and cv.markHint:GetText() == ns.L.Q_MARK_HINT_NONE, "no answers: just Done")
cv.markDone:Click()
Tick(1)
check(Q.State(Q.Get(myKey)) == "done" and #Q.Helpers(Q.Get(myKey)) == 0, "resolved, nobody to credit")
check(#Q.List("answered", nil, "Thousand Needles") == 1, "it's in Resolved")

-- Sim mode: a minute in, Macca asks (the alert, if ticked).
ns.settings.qAlert = true
ns.devCommands.sim("on")
Tick(70)
check(ns.QAlert.IsShown() and ns.QAlert.Key():find("Macca Ute", 1, true), "sim: Macca's new question alerts")
ns.devCommands.sim("off")
Tick(2)
check(Q.Get("Bluey Heeler:1") ~= nil, "sim off: the real questions are still there")

check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
