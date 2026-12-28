-- Saved data from before 0.41.0: the milestone cards' and titles' leftovers go once, at log-in; the
-- questions, requests, welcome and other settings stay. The tab that's gone can't be opened.
local now = GetServerTime()
YeahNahMateDB = {
    schema = 2,
    settings = { msprobe = true, msNoPost = true, pop = { milestone = false } },
    titleHeld = { lore = now }, msprobe = { seen = {} },
    chars = { ["Ned Jones"] = { msDone = { a = 1 }, msPosts = { now }, titleWaiting = { lore = true }, welPosts = { now }, inv = { bags = {} } } },
    guilds = {},
}
local function Guild(name)
    YeahNahMateDB.guilds[name] = {
        fhMigrated = true, fhMigratedQ = true,
        board = { streamers = {}, ms = { x = { id = "x", x = true, by = "Bluey Heeler", ev = now } },
                  wel = { m = "Hi {name}", on = true, gc = true, wr = 1, by = "Bluey Heeler", ev = now } },
        requests = { ["Bluey Heeler:1"] = { owner = "Bluey Heeler", id = 1, it = "Linen Bag", n = 1, note = "", at = now - 60, u = now + 60,
            ev = now, endAt = now, x = "done", cl = {}, mk = { ["Bingo Heeler"] = true }, fhMk = { ["Bingo Heeler"] = true }, fhAt = now } },
        questions = { ["Bluey Heeler:2"] = { owner = "Bluey Heeler", id = 2, tx = "Where?", tp = "other", at = now - 60, u = now + 60,
            ev = now, endAt = now, x = "done", posts = {}, hp = { ["Bingo Heeler"] = true }, fhHp = { ["Bingo Heeler"] = true }, fhAt = now } },
    }
end
Guild(FAKE.guild); Guild("Another Guild")
YeahNahMateDB.questionsCleared1 = true
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
Tick(10)
local db = YeahNahMateDB
local n = 0
for name, g in pairs(db.guilds) do
    local b, r, q = g.board, (g.requests or {})["Bluey Heeler:1"], (g.questions or {})["Bluey Heeler:2"]
    if b and r and q then
        n = n + 1
        check(b.ms == nil and r.fhMk == nil and r.fhAt == nil and q.fhHp == nil and q.fhAt == nil and g.fhMigrated == nil
            and g.fhMigratedQ == nil, name .. ": the leftovers are gone")
        check(b.wel and b.wel.m == "Hi {name}" and r.mk["Bingo Heeler"] and q.hp["Bingo Heeler"],
            name .. ": the welcome, who made it and who helped stay")
    end
end
check(n == 2, "both guilds on this account were checked (" .. n .. ")")
local c = db.chars["Ned Jones"]
check(c.msDone == nil and c.msPosts == nil and c.titleWaiting == nil and c.inv and #c.welPosts == 1, "the character's leftovers go, the rest stays")
check(db.titleHeld == nil and db.msprobe == nil and ns.settings.msprobe == nil, "the title and probe leftovers go")
check(ns.settings.msNoPost == true and ns.settings.pop.milestone == false, "the player's welcome choices are kept")
check(db.milestonesCleared == true, "done once")
ns.UI.Open("legends")
Tick(1)
check(#ERRORS == 0, "opening a tab that's gone just opens Home; no errors (" .. tostring(ERRORS[1]) .. ")")
