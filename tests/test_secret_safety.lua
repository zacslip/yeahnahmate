-- Secret values and error spam (16 Dec, Makronar's report: "attempt to compare field 'isDelisted' (a secret
-- boolean value)" in UI/LFGTab.lua during a boss fight, x3, with the game's error sound each time).
--  * The group finder's answers can be secret in a fight: reading them never errors, a secret
--    delisted / mine leaves the listing out, and the finder isn't read in a fight at all (read after).
--  * Every secret field the code reads is asked about first (issecretvalue / ns.Public / ns.IsTrue).
--  * The raid meter's "is this my row" is read the same way.
--  * Whatever bug comes next: the game is shown each error once a session, at most 3 in all; every
--    repeat is still saved and counted for the report. A burst of pop-ups plays the sound once.
--  * No direct "== true" on a game yes/no field anywhere in the addon (the line that broke).
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
FAKE.level = 25
local LT, LM = ns.LFGTab, ns.LFGMarks

-- The fakes: their window and finder.
local win = CreateFrame("Frame", "LFGParentFrame", UIParent)
FireEvent("ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
local ACT = { [1] = { fullName = "Shadowfang Keep", maxNumPlayers = 5 } }
local BASE = { leaderName = "Bluey Heeler", numMembers = 1, numGuildMates = 0, activityIDs = { 1 } }
local RES, searched = {}, 0
C_LFGList = {
    GetSearchResults = function() searched = searched + 1 local ids = {} for id in pairs(RES) do ids[#ids + 1] = id end return #ids, ids end,
    GetSearchResultInfo = function(id) return RES[id] end,
    GetSearchResultPlayerInfo = function() return nil end,
    GetSearchResultLeaderInfo = function() return nil end,
    GetActivityInfoTable = function(id) return ACT[id] end,
}
local function Plain() local t = {} for k, v in pairs(BASE) do t[k] = v end return t end

-- 1. The fields that broke: delisted / mine secret -> left out, no error, asked first.
local api = C_LFGList
for _, f in ipairs({ "isDelisted", "hasSelf" }) do
    RES[1] = SecretInfo(Plain(), { f })
    local ok, r = pcall(LT.ReadResult, api, 1)
    check(ok, "secret " .. f .. ": reading it is no error (" .. tostring(r) .. ")")
    check(ok and r == nil, "secret " .. f .. ": the listing is left out (it may be delisted or mine)")
    check(#SecretUnasked(RES[1]) == 0, "secret " .. f .. ": asked about before use (" .. table.concat(SecretUnasked(RES[1]), ",") .. ")")
    RES[1] = SecretInfo(Plain(), { f })
    ok, r = pcall(LM.Result, 1)
    check(ok and r == nil and #SecretUnasked(RES[1]) == 0, "marks: secret " .. f .. " is left unmarked, no error")
end

-- 2. Every other field secret: still no error, and nothing read without asking.
local all = { "isDelisted", "hasSelf", "leaderName", "numMembers", "numGuildMates", "activityIDs", "activityID" }
RES[1] = SecretInfo(Plain(), all)
local ok, err = pcall(LT.ReadResult, api, 1)
check(ok, "every field secret: no error (" .. tostring(err) .. ")")
check(ok and err == nil, "every field secret: left out (delisted / mine unknown)")
RES[1] = SecretInfo(Plain(), all)
ok, err = pcall(LM.Result, 1)
check(ok and err == nil, "marks, every field secret: no error, unmarked (" .. tostring(err) .. ")")
-- Delisted / mine readable as false, the rest secret: a guildie leader still counts, by name only.
RES[1] = SecretInfo(Plain(), { "numMembers", "numGuildMates" })
ok, err = pcall(LT.ReadResult, api, 1)
check(ok and err and err.leader == "Bluey Heeler" and err.members == 1 and err.mates == 0,
    "the readable parts still count: guildie leader, numbers taken as unknown (" .. tostring(err) .. ")")
check(#SecretUnasked(RES[1]) == 0, "a listing that counts: every secret it used was asked about first ("
    .. table.concat(SecretUnasked(RES[1]), ",") .. ")")

-- 3. A fight: the finder isn't read at all; it's read once the fight ends.
RES[1] = Plain()
FireEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
check(searched == 1 and LT.Counts().count == 1, "out of a fight: read, Bluey counts")
FAKE.combat = true
RES[2] = { leaderName = "Bandit Heeler", numMembers = 1, numGuildMates = 0, activityIDs = { 1 } }
FireEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
FireEvent("LFG_LIST_SEARCH_RESULT_UPDATED", 2)
Tick(2)
check(searched == 1, "in a fight: the finder isn't read (" .. searched .. ")")
check(LT.Counts().count == 1, "in a fight: the last count stays")
check(LT.ReadAfterFight(), "in a fight: a read is waiting")
FAKE.combat = nil
FireEvent("PLAYER_REGEN_ENABLED")
check(searched == 2 and LT.Counts().count == 2 and not LT.ReadAfterFight(), "after the fight: read once, Bandit counts too")
FireEvent("PLAYER_REGEN_ENABLED")
check(searched == 2, "and not again at the next fight's end")
-- The marks don't redraw in a fight either.
FAKE.combat = true
check(LM.Draw() == LM.Count(), "marks: nothing redrawn in a fight")
FAKE.combat = nil
RES[1], RES[2] = nil, nil

-- 4. The raid meter: my row known only when the game says so readably.
local SESS = { { sessionID = 7, durationSeconds = 88 } }
local mine = SecretInfo({ name = "Ned Jones", classFilename = "MAGE", totalAmount = 5000, deathTimeSeconds = 30 }, { "isLocalPlayer" })
local other = SecretInfo({ name = "Bluey Heeler", classFilename = "WARRIOR", totalAmount = 3000 }, { "isLocalPlayer" })
local dead = SecretInfo({ name = "Ned Jones", deathTimeSeconds = 30 }, { "isLocalPlayer" })
local READ = { [0] = { totalAmount = 8000, combatSources = { mine, other } }, [9] = { totalAmount = 0, combatSources = { dead } } }
C_DamageMeter = { GetAvailableCombatSessions = function() return SESS end,
    GetCombatSessionFromID = function(id, kind) return id == 7 and READ[kind] or nil end }
ok, err = pcall(ns.RaidNight.ReadMeter)
check(ok, "meter with a secret 'my row': no error (" .. tostring(err) .. ")")
check(#SecretUnasked(mine) == 0 and #SecretUnasked(other) == 0 and #SecretUnasked(dead) == 0, "meter: asked before use")
check(ok and err and err.dd == 8000, "meter: the group totals still read")
-- 23 Dec: pieces and the Overall difference read the same rows; secret ones must not break them either.
C_DamageMeter.GetCombatSessionFromType = function(t, kind) return t == 0 and READ[kind] or nil end
ok, err = pcall(ns.RaidNight.ReadOverall)
check(ok and err and err.dd == 8000, "Overall with a secret 'my row': no error, totals read (" .. tostring(err) .. ")")
SESS = { { sessionID = 6, durationSeconds = 10 }, { sessionID = 7, durationSeconds = 88 } }
ns.RaidNight.probe.at, ns.RaidNight.probe.base, ns.RaidNight.probe.reset = 1000, 5, false
ok, err = pcall(ns.RaidNight.ReadPull, { s = 1000, f = 1300 })
check(ok, "a pull read from pieces / difference with secret rows: no error (" .. tostring(err) .. ")")
check(#SecretUnasked(mine) == 0 and #SecretUnasked(other) == 0 and #SecretUnasked(dead) == 0, "pieces: asked before use")
C_DamageMeter = nil

-- 5. Errors: shown once each, at most 3 a session; all saved and counted.
local before, saved = #ERRORS, #ns.db.errors
for i = 1, 5 do ns.Safe(function() error("Boom.lua:" .. i .. ": index " .. i, 0) end) end
check(#ERRORS == before + 1, "the same error 5 times (numbers aside): shown once (" .. (#ERRORS - before) .. ")")
local counted = 0
for _, e in ipairs(ns.db.errors) do if e.msg:find("Boom.lua", 1, true) then counted = counted + (e.count or 1) end end
check(counted == 5 and #ns.db.errors > saved, "all 5 are saved for the report (" .. counted .. ")")
ns.Safe(function() error("Two.lua:1: two", 0) end)
ns.Safe(function() error("Three.lua:1: three", 0) end)
ns.Safe(function() error("Four.lua:1: four", 0) end)
check(#ERRORS == before + 3, "no more than 3 different errors shown a session (" .. (#ERRORS - before) .. ")")
local four = false
for _, e in ipairs(ns.db.errors) do if e.msg == "Four.lua:1: four" then four = true end end
check(four, "the 4th is still saved")
ns.Safe(function() error("Two.lua:1: two", 0) end)
check(#ERRORS == before + 3, "a shown one isn't shown again")
for i = #ERRORS, before + 1, -1 do table.remove(ERRORS, i) end   -- those were on purpose

-- 6. Pop-ups: a burst plays the sound once.
ns.settings.popupSound = true
local s0 = #SOUNDS
for i = 1, 4 do ns.Toast.Show("Group " .. i, "", nil) end
check(#SOUNDS == s0 + 1, "4 pop-ups at once: one sound (" .. (#SOUNDS - s0) .. ")")
Tick(ns.Toast.SOUND_GAP + 1)
ns.Toast.Show("Later", "", nil)
check(#SOUNDS == s0 + 2, "after the gap, the next one plays it again")

-- 7. The line that broke, anywhere: no "== true"/"~= false" straight on a game yes/no field (isX, hasX).
-- Our own tables' fields are allowed here by name (they're never secret).
local OURS = { hasComp = true }
local found = {}
for _, path in ipairs(LIST_LUA("YeahNahMate")) do
    if not path:find("/libs/", 1, true) and not path:find("Probe%.lua$") then
        local f = io.open(path, "r")
        local n = 0
        for line in f:lines() do
            n = n + 1
            local code = line:gsub("%-%-.*$", "")
            for field in code:gmatch("%.([ih][sa]%u?%w*)%s*[=~]=%s*[tf][ra][ul]s?e?") do
                if (field:match("^is%u") or field:match("^has%u")) and not OURS[field] then
                    found[#found + 1] = path .. ":" .. n .. " " .. field
                end
            end
        end
        f:close()
    end
end
check(#found == 0, "no direct == true/false on a game yes/no field: " .. table.concat(found, "; "))

check(#ERRORS == 0, "no stray errors: " .. table.concat(ERRORS, " | "))
