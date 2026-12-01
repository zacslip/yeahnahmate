-- Recipe levels read from profession trainers. The game's files don't say what skill a trainer asks
-- for, so those recipes start as estimates (Data/RecipeItems.lua). When a guildie opens a profession
-- trainer, the levels it shows are read and shared with the guild, and replace the estimates.
--
-- Only what the trainer window already lists is read: its filters aren't touched and nothing is
-- learned. Levels I read are always kept for me, and only sent if I share my professions
-- (settings.shareProfessions). With that off, my addon still compares checksums of the guild's levels
-- and passes those levels on; what I already sent can't be taken back. No names are kept: not in the
-- messages, the saved levels or the message log (Comm.lua, NoName). The game does tell the addons that
-- get a message who sent it, as with any addon message.
--
-- A reading is one number: the server time it was read x 1000 + the level. The bigger number is the
-- newer reading and always wins, so everyone ends up with the same levels whatever order they arrive
-- in. Reading the same level again only makes my own copy newer: it's sent only if the guild has
-- another level. Only recipes with an estimate are kept: levels from the game's files always win.
--
-- Messages
--   TRN { l = { [recipe ID] = reading } }   levels I read (GUILD); or copies of the guild's levels,
--                                           only by WHISPER, only from a guildie we asked
--   REQ { w = "TRN", h = { sums }, b }      send me the levels we differ on (WHISPER). h is a checksum
--                                           for each group of recipes, so only groups that differ are
--                                           sent. The guildie asked asks back once (b = true), and
--                                           passes on to the guild only what was new to them, so
--                                           everyone already online gets it too.
-- HI carries tl: 1 (I've just logged in and may be behind) or 2 (I've caught up). Those who have
-- caught up are asked first. Everyone compares again a few minutes after login, then now and then.
local ADDON, ns = ...

local T = {}
ns.Trainers = T

local UNIT = 1000               -- reading = time * UNIT + level
local MAX_LEVEL = 400
local GROUPS = 16               -- checksum groups (recipe ID % GROUPS)
local SUM_MOD = 2147483647
local PER_MESSAGE = 200         -- readings in one message (under Comm's 8000 bytes)
local ASK_WINDOW = 300          -- seconds a guildie we asked may keep sending copies
local FIRST_ASK, SECOND_ASK, ASK_EVERY = 45, 150, 1800   -- seconds after login; then this often
local READ_WAIT = 0.5           -- the trainer's list can change several times as it opens
local MAX_MISSED = 40           -- rows we couldn't match, kept for /ynm dev trainer

---------------------------------------------------------------------------------------------------
-- Storage: what I read (for all my characters), and the guild's.

local function Mine()
    if not ns.db then return {} end
    if type(ns.db.trainerLevels) ~= "table" then ns.db.trainerLevels = {} end
    return ns.db.trainerLevels
end

local function Store()
    local g = ns.GuildData()
    if not g then return nil end
    if type(g.trainerLevels) ~= "table" then g.trainerLevels = {} end
    return g.trainerLevels
end

-- A whole-number reading, with a sensible level, for a recipe that only has an estimate?
local function Valid(id, v)
    if type(id) ~= "number" or type(v) ~= "number" or not (ns.RecipeSkillEst and ns.RecipeSkillEst[id]) then return false end
    if v ~= v or v <= UNIT or v >= 1e15 or v ~= math.floor(v) then return false end
    local level = v % UNIT
    return level >= 1 and level <= MAX_LEVEL
end

local function Best(id)
    local a, b = Mine()[id], (Store() or {})[id]
    a, b = Valid(id, a) and a or nil, Valid(id, b) and b or nil
    if a and b then return math.max(a, b) end
    return a or b
end

-- The level a trainer asks for, or nil if nobody has read it.
function T.Level(id)
    local v = Best(id)
    return v and v % UNIT or nil
end

-- How many recipes have a level from a trainer, and how many of those I read.
function T.Count()
    local all, mine = {}, 0
    for id, v in pairs(Mine()) do if Valid(id, v) then all[id] = true; mine = mine + 1 end end
    for id, v in pairs(Store() or {}) do if Valid(id, v) then all[id] = true end end
    local n = 0
    for _ in pairs(all) do n = n + 1 end
    return n, mine
end

---------------------------------------------------------------------------------------------------
-- Which recipe is a trainer's row? The row has a name and (for most) the item made. Some recipes
-- share a name: the item tells most of them apart, and any that are still unclear are left out.

local byName                    -- lower-case name -> { recipe IDs }

local function Names()
    if byName then return byName end
    local out, found = {}, false
    local getName = C_Spell and C_Spell.GetSpellName
    if not getName then return out end
    for _, data in ipairs({ ns.RecipeSkill or {}, ns.RecipeSkillEst or {} }) do
        for id in pairs(data) do
            local ok, name = pcall(getName, id)
            name = ok and ns.Public(name, "string") or nil
            if name and name ~= "" then
                found = true
                name = strlower(name)
                out[name] = out[name] or {}
                table.insert(out[name], id)
            end
        end
    end
    if found then byName = out end
    return out
end

local function Match(name, item)
    local list = Names()[strlower(name)]
    if not list then return nil end
    if item then
        local same, makes = {}, false
        for _, id in ipairs(list) do
            local made = ns.RecipeItem and ns.RecipeItem[id]
            if made then makes = true end
            if made == item then same[#same + 1] = id end
        end
        if #same == 1 then return same[1] end
        if makes then return nil end            -- another item, or several recipes make this one
    end
    return #list == 1 and list[1] or nil
end

local function RowItem(i)
    if not GetTrainerServiceItemLink then return nil end
    local ok, link = pcall(GetTrainerServiceItemLink, i)
    link = ok and ns.Public(link, "string") or nil
    return link and tonumber(link:match("item:(%d+)")) or nil
end

---------------------------------------------------------------------------------------------------
-- Sending

local function SendReadings(ids, from, channel, target)
    table.sort(ids)
    local sent = {}
    for i = 1, #ids, PER_MESSAGE do
        local l = {}
        for j = i, math.min(#ids, i + PER_MESSAGE - 1) do l[ids[j]] = from[ids[j]] end
        if ns.Comm.Send({ t = "TRN", l = l }, channel, target, "BULK") then
            for id, v in pairs(l) do sent[id] = v end
        end
    end
    return sent
end

-- What I read goes to the guild if it's newer than the guild's and another level.
local function Broadcast()
    local store = Store()
    if not store or not ns.Prof.Sharing() then return end
    local mine, ids = Mine(), {}
    for id, v in pairs(mine) do
        local held = Valid(id, store[id]) and store[id] or nil
        if Valid(id, v) and not (held and (held >= v or held % UNIT == v % UNIT)) then ids[#ids + 1] = id end
    end
    if #ids == 0 then return end
    for id, v in pairs(SendReadings(ids, mine, "GUILD")) do store[id] = v end
end

local sendTimer
local function BroadcastSoon(delay)
    if sendTimer then sendTimer:Cancel() end
    sendTimer = C_Timer.NewTimer(delay, function() sendTimer = nil; ns.Safe(Broadcast) end)
end

---------------------------------------------------------------------------------------------------
-- Reading an open trainer

function T.Read()
    if not (GetNumTrainerServices and GetTrainerServiceInfo and GetTrainerServiceSkillReq) then return false end
    if IsTradeskillTrainer and not IsTradeskillTrainer() then return false end
    local rows = ns.Public(GetNumTrainerServices(), "number") or 0
    if rows == 0 then return false end
    local mine, now = Mine(), GetServerTime()
    -- exactSame / exactOther: rows whose level is also in the game's files, as a check on the reading.
    local seen = { at = now, rows = rows, read = 0, new = 0, exactSame = 0, exactOther = 0, missed = {}, missedN = 0 }
    for i = 1, rows do
        -- Only the name is used: what the game returns after it isn't the same on every version.
        local okName, name = pcall(GetTrainerServiceInfo, i)
        local okReq, skill, level = pcall(GetTrainerServiceSkillReq, i)
        name = okName and ns.Public(name, "string") or nil
        skill = okReq and ns.Public(skill, "string") or nil
        level = okReq and ns.Public(level, "number") or nil
        if name and skill and level and level >= 1 and level <= MAX_LEVEL and level == math.floor(level) then
            local item = RowItem(i)
            local id = Match(name, item)
            local exact = id and ns.RecipeSkill[id]
            if exact then
                local key = exact == level and "exactSame" or "exactOther"
                seen[key] = seen[key] + 1
            elseif id then
                seen.read = seen.read + 1
                local old, at = Best(id), now
                if not old or old % UNIT ~= level then
                    -- Always above what it replaces, even if that came from a clock slightly ahead.
                    if old then at = math.max(now, math.floor(old / UNIT) + 1) end
                    seen.new = seen.new + 1
                end
                local v = at * UNIT + level
                mine[id] = Valid(id, mine[id]) and math.max(mine[id], v) or v
            else
                seen.missedN = seen.missedN + 1
                if #seen.missed < MAX_MISSED then
                    seen.missed[#seen.missed + 1] = string.format("%s (%s %d, item %s)", name, skill, level, tostring(item))
                end
            end
        end
    end
    ns.db.probe = ns.db.probe or {}
    ns.db.probe.trainer = seen
    if seen.new > 0 then
        ns.Log("read " .. seen.read .. " recipe levels from a trainer (" .. seen.new .. " new)")
        ns.Prof.MarkDirty()
    end
    if seen.read > 0 then BroadcastSoon(10) end
    return true
end

local readTimer
local function StopReading()
    if readTimer then readTimer:Cancel(); readTimer = nil end
end
local function ReadSoon()
    StopReading()
    readTimer = C_Timer.NewTimer(READ_WAIT, function() readTimer = nil; ns.Safe(T.Read) end)
end
ns.OnEvent("TRAINER_SHOW", ReadSoon)
ns.OnEvent("TRAINER_UPDATE", ReadSoon)          -- also when the player changes the trainer's filter
ns.OnEvent("TRAINER_CLOSED", StopReading)

---------------------------------------------------------------------------------------------------
-- Receiving and catching up

local asked = {}                -- peer -> { at = GetTime() we last asked them for copies, back }
local knows = {}                -- peer -> 1 or 2, their hello's tl (none: an older version)
local caughtUp = false          -- my own tl is 2
local answered = {}             -- peer -> { at, n }, to keep requests in check

local function Sums(store)
    local h = {}
    for i = 1, GROUPS do h[i] = 0 end
    for id, v in pairs(store) do
        if Valid(id, v) then
            local i = id % GROUPS + 1
            h[i] = (h[i] + (v % SUM_MOD) * (id % 1009 + 1)) % SUM_MOD
        end
    end
    return h
end

local function Ask(peer, back)
    local store = Store()
    if not store then return end
    asked[peer] = { at = GetTime(), back = back }
    ns.Comm.Send({ t = "REQ", w = "TRN", h = Sums(store), b = back or nil }, "WHISPER", peer)
end

-- New to me from a guildie who has just logged in: the others online don't have it either.
local relay, relayTimer = {}, nil
local function Relay()
    relayTimer = nil
    local store, ids = Store(), {}
    for id in pairs(relay) do if store and Valid(id, store[id]) then ids[#ids + 1] = id end end
    wipe(relay)
    if #ids > 0 then SendReadings(ids, store, "GUILD") end
end

ns.Comm.On("TRN", function(msg, from, channel, isSelf)
    if isSelf or type(msg.l) ~= "table" then return end
    local copy, back = channel == "WHISPER", false
    if copy then
        local a = asked[from]
        if not a or GetTime() - a.at > ASK_WINDOW then
            ns.Log("dropped: recipe levels from trainers that we didn't ask for")
            return
        end
        a.at, back = GetTime(), a.back          -- more may be on the way
    end
    local store = Store()
    if not store then return end
    local n, changed, mineNewer, mine = 0, false, false, Mine()
    for id, v in pairs(msg.l) do
        n = n + 1
        if n > PER_MESSAGE then break end
        if Valid(id, v) and not ns.Future(math.floor(v / UNIT), copy) then
            local held = store[id]
            if not Valid(id, held) or v > held then
                local before = T.Level(id)
                store[id] = v
                if back then relay[id] = true end
                if Valid(id, mine[id]) and mine[id] > v and mine[id] % UNIT ~= v % UNIT then mineNewer = true end
                if T.Level(id) ~= before then changed = true end
            end
        end
    end
    if changed then ns.Prof.MarkDirty() end
    if mineNewer then BroadcastSoon(10) end
    if next(relay) and not relayTimer then
        relayTimer = C_Timer.NewTimer(5, function() ns.Safe(Relay) end)
    end
end)

ns.Comm.On("REQ", function(msg, from, channel, isSelf)
    if msg.w ~= "TRN" or isSelf or channel ~= "WHISPER" or type(msg.h) ~= "table" then return end
    local store = Store()
    if not store then return end
    local now = GetTime()
    local a = answered[from]
    if not a or now - a.at > 60 then a = { at = now, n = 0 }; answered[from] = a end
    a.n = a.n + 1
    if a.n > 3 then return end
    local sums, differ, ids = Sums(store), false, {}
    for i = 1, GROUPS do if msg.h[i] ~= sums[i] then differ = true end end
    if not differ then return end
    for id, v in pairs(store) do
        local i = type(id) == "number" and id % GROUPS + 1
        if Valid(id, v) and msg.h[i] ~= sums[i] then ids[#ids + 1] = id end
    end
    if not msg.b then Ask(from, true) end
    if #ids > 0 then SendReadings(ids, store, "WHISPER", from) end
end)

ns.Listen("HI_OUT", function(msg) msg.tl = caughtUp and 2 or 1 end)
ns.Listen("HI_IN", function(msg, from) knows[from] = (msg.tl == 1 or msg.tl == 2) and msg.tl or nil end)

-- Compare with one online guildie (ready: only those who said they've caught up, if there are any).
local function AskSomeone(ready)
    local peers, readyPeers = {}, {}
    for name, tl in pairs(knows) do
        local m = ns.Guild.Get(name)
        if name ~= ns.me and m and m.online and not (ns.Sim and ns.Sim.IsFake(name)) then
            peers[#peers + 1] = name
            if tl == 2 then readyPeers[#readyPeers + 1] = name end
        end
    end
    if ready and #readyPeers > 0 then peers = readyPeers end
    if #peers > 0 then Ask(peers[math.random(#peers)]) end
end
ns.Listen("LOGIN", function()
    C_Timer.After(FIRST_ASK, function() ns.Safe(AskSomeone, true) end)
    C_Timer.After(SECOND_ASK, function()
        caughtUp = true
        ns.Safe(AskSomeone, true)
    end)
    C_Timer.NewTicker(ASK_EVERY, function() ns.Safe(AskSomeone) end)
    BroadcastSoon(60)                           -- anything of mine the guild doesn't have
end)

-- Sharing switched on: what I read while it was off can go out.
ns.Listen("SETTINGS", function()
    if ns.me and ns.Prof.Sharing() then BroadcastSoon(10) end
end)

-- The guild's levels can only be read once the guild is known: the list may have been built before.
local shownFor
ns.Listen("ROSTER", function()
    local key = ns.Guild.key
    if not key or key == shownFor then return end
    shownFor = key
    if next(Store() or {}) then ns.Prof.MarkDirty() end
end)

--@do-not-package@
-- /ynm dev trainer: what the last trainer gave us, and how many levels we have.
ns.devCommands.trainer = function()
    local n, mine = T.Count()
    ns.Print(string.format("Trainer levels: %d recipes (%d read by you). Sharing is %s.", n, mine,
        ns.Prof.Sharing() and "on" or "off"))
    local s = ns.db.probe and ns.db.probe.trainer
    if type(s) ~= "table" then
        ns.Print("No profession trainer read yet. Open one, wait a second, then try again.")
        return
    end
    ns.Print(string.format("Last trainer: %d rows, %d levels read (%d new), %d not matched. Levels also in the game's files: %d the same, %d different.",
        s.rows, s.read, s.new, s.missedN, s.exactSame, s.exactOther))
    for i = 1, math.min(5, #s.missed) do ns.Print("Not matched: " .. s.missed[i]) end
end
--@end-do-not-package@
