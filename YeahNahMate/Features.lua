-- The guild's switches (GM tab > Features): which parts of the addon this guild uses, and where it
-- organises its raids. Set by the guild master and managers, for every guildie with the addon.
--
-- A part that's off: its tab, buttons and pop-ups are gone, its messages aren't sent and aren't taken in.
-- Nothing saved is deleted, so switching it on again brings it back. A player's own sharing choices
-- (Settings) still count: a switch here can't share anything they said no to.
--
-- It rides on the guild board's sync, like the welcome card: only managers may write it (every reader
-- checks), newest wins. Versions before 0.42.0 ignore it and keep showing everything.
--
--   BRD { k = "feat", off = { "clans", ... }, rm = "d" | "a" | nil, ev }
--     off: the parts switched off. rm: raids on Discord ("d") or in the addon ("a"); nil: not picked.
--
-- Until a manager saves it (many guilds never will: the guild master may not have the addon) everything
-- is on, except Clans in a guild that's new to the addon: clans split a guild by race and need a guild
-- rank for each clan's leader, which suits few guilds. A guild that had the addon before 0.42.0 keeps Clans,
-- also for somebody who installs it now: they hear it from the others' hellos (g.older, below).
local ADDON, ns = ...

local F = {}
ns.Features = F
local Board = ns.Board

-- The parts, in the order the GM tab lists them. The keys are the tabs' keys (UI/Window.lua) and travel
-- in messages, so they never change.
F.LIST = { "calendar", "raids", "dungeons", "professions", "ask", "ladder", "streamers", "leveling", "clans" }
local IS = {}
for _, k in ipairs(F.LIST) do IS[k] = true end
local MAX_OFF = 30              -- names kept from a message (a newer version may have parts we don't know)

-- Off in a guild that's new to the addon, until a manager says otherwise. (Tests of the clans start with
-- them on: tests/wow_stub.lua.)
F.NEW_OFF = ns.newGuildOff or { clans = true }

---------------------------------------------------------------------------------------------------
-- Reading

-- F.trial: switches tried out with /ynm dev editor or rank by someone who isn't a manager. Never saved or sent.
local function Saved()
    if F.trial and Board.Testing() then return F.trial end
    local b = Board.Store()
    return b and type(b.feat) == "table" and b.feat or nil
end
F.Saved = Saved
-- What's really saved for the guild, for the sync.
local function Held()
    local b = Board.Store()
    return b and type(b.feat) == "table" and b.feat or nil
end

-- Did the guild have the addon before 0.42.0? born: my data for this guild was made by 0.42.0 or later.
-- older: a guildie's hello said so.
local function HadBefore(g) return g.born == nil or g.older == true end

-- Is this part on? Anything that isn't one of the parts (Home, Roster, ...) always is.
function F.On(key)
    if not IS[key] then return true end
    local f = Saved()
    if f then return not (type(f.off) == "table" and f.off[key]) end
    if not F.NEW_OFF[key] then return true end
    local g = ns.GuildData()
    return g == nil or HadBefore(g)
end

-- Raids are Calendar events too, so an event shows while the tab it belongs to is on.
function F.EventOn(e)
    return F.On((e.k == "r" or e.rd ~= nil) and "raids" or "calendar")
end
local function AnyEvents() return F.On("calendar") or F.On("raids") end

-- Where the guild organises its raids: "d" (Discord, through the Raid Link app) or "a" (posted in the
-- addon), and whether a manager picked it. Not picked: Discord once the guild has had Discord raids.
function F.RaidMode()
    local f = Saved()
    if f and f.rm then return f.rm, true end
    local b = Board.Store()
    local discord = (b and type(b.rdc) == "table") or type(_G.YeahNahMateLinkData) == "table"
        or (ns.RaidTeams ~= nil and #ns.RaidTeams.Raids() > 0)
    return discord and "d" or "a", false
end

---------------------------------------------------------------------------------------------------
-- Messages (Comm.lua asks before sending one, and before handing one it got to its handlers)

local BY_TYPE = {
    GRP = "dungeons", SIGN = "dungeons", ANS = "dungeons", AVL = "dungeons", DMX = "dungeons",
    PROF = "professions", IDX = "professions", TRN = "professions", RQ = "professions", RQX = "professions", CL = "professions",
    QQ = "ask", QA = "ask", QM = "ask", LAD = "ladder",
    CMT = "clans", CAK = "clans", CHG = "clans", DEP = "clans",
    CRA = "clans", CRK = "clans", CRP = "clans", CRW = "clans", CRX = "clans",
    RLM = "raids", RLU = "raids", RLH = "raids", RLX = "raids", RST = "raids",
    RN = "raids", RNP = "raids", RNQ = "raids",
}
local BY_ASK = { PROF = "professions", IDX = "professions", PROFS = "professions", TRN = "professions", RQS = "professions",
    QS = "ask", LAD = "ladder", CHG = "clans", RDQ = "raids" }
local BY_CARD = { strm = "streamers", rdc = "raids", rdl = "raids" }
local EVENTS = { EVR = true, EVM = true, RSVP = true, GTH = true, GAK = true }

-- May this message go out (or come in)? Settings that carry a right (tab ranks, managers, clan ranks,
-- these switches) always may, whatever's off.
function F.Allows(msg)
    local t = msg.t
    if BY_TYPE[t] then return F.On(BY_TYPE[t]) end
    if t == "EVT" then
        if msg.x then return AnyEvents() end       -- a cancel doesn't say what kind of event it was
        return F.EventOn(msg)
    end
    if EVENTS[t] then return AnyEvents() end
    if t == "CRS" or t == "CRE" then               -- a raid roll and a clan roll are the same messages
        return F.On((ns.ClanRoll and ns.ClanRoll.IsRaid(msg.r)) and "raids" or "clans")
    end
    if t == "BRD" and BY_CARD[msg.k] then return F.On(BY_CARD[msg.k]) end
    if t == "REQ" then
        if msg.w == "CAL" then return AnyEvents() end
        if BY_ASK[msg.w] then return F.On(BY_ASK[msg.w]) end
    end
    return true
end

-- The catch-up kinds (Sync.lua) of a part that's off aren't offered or asked for.
local BY_SYNC = { challenges = "clans", ladder = "ladder", questions = "ask", requests = "professions" }
function F.SyncOn(kind)
    if kind == "events" then return AnyEvents() end
    return BY_SYNC[kind] == nil or F.On(BY_SYNC[kind])
end

---------------------------------------------------------------------------------------------------
-- Changing

local function Changed()
    ns.Fire("BOARD")
    ns.Fire("FEATURES")
end

function F.CanEdit() return Board.CanManage() end

local function Message(f)
    local off = {}
    for k in pairs(f.off) do off[#off + 1] = k end
    table.sort(off)
    return { t = "BRD", k = "feat", off = off, rm = f.rm, ev = f.ev }
end

local function Save(off, rm)
    local b = Board.Store()
    if Board.Testing() and not Board.IsManager(ns.me) then
        F.trial = { off = off, rm = rm, by = ns.me, ev = 0 }
        Changed()
        return true
    end
    local old = Held()
    b.feat = { off = off, rm = rm, by = ns.me, ev = Board.NextVersion(old and old.ev), direct = true }
    Board.Send(Message(b.feat))
    Changed()
    return true
end

-- What's off now, as a new set to change (parts a newer version knows are kept).
local function OffNow()
    local off, f = {}, Saved()
    if f then for k in pairs(f.off) do off[k] = true end end
    for _, k in ipairs(F.LIST) do off[k] = not F.On(k) or nil end
    return off
end

function F.Set(key, on)
    if not IS[key] or not Board.Store() or not F.CanEdit() then return false end
    local off = OffNow()
    off[key] = (not on) or nil
    local f = Saved()
    return Save(off, f and f.rm)
end

-- mode: "d", "a", or nil (back to working it out).
function F.SetRaidMode(mode)
    if (mode ~= nil and mode ~= "d" and mode ~= "a") or not Board.Store() or not F.CanEdit() then return false end
    return Save(OffNow(), mode)
end

---------------------------------------------------------------------------------------------------
-- Sync (on the guild board)

Board.kinds.feat = {
    take = function(author, msg, direct)
        local b = Board.Store()
        if not b then return false end
        if not Board.IsManager(author) then
            ns.Log("dropped: the guild's switches from " .. author .. ", who isn't a manager")
            return false
        end
        if type(msg.off) ~= "table" or type(msg.ev) ~= "number" then return false end
        local old = Held()
        if old and not ns.Newer(old.ev, old.direct, msg.ev, direct, true) then return false end
        local off, n = {}, 0
        for _, k in ipairs(msg.off) do
            if type(k) == "string" and #k <= 20 and k:match("^%l+$") and n < MAX_OFF and not off[k] then off[k] = true; n = n + 1 end
        end
        b.feat = { off = off, rm = (msg.rm == "d" or msg.rm == "a") and msg.rm or nil, by = author, ev = msg.ev, direct = direct or nil }
        ns.Fire("FEATURES")
        return true
    end,
    all = function(add)
        local f = Held()
        if f and f.by then add(Message(f), f.by) end
    end,
    evs = function(author, list)
        local f = Held()
        if f and f.by == author then list[#list + 1] = f.ev end
    end,
}

-- Who's behind finds out from the hellos (Board.CatchUp). 0: none held.
local SUM_MOD = 2147483647
function F.Hash()
    local f = Held()
    return f and type(f.ev) == "number" and f.ev * 17 % SUM_MOD or 0
end
Board.CatchUp("fth", F.Hash)

-- Someone new to the addon in a guild that isn't: a hello from a version before 0.42.0 has no fth, and a
-- newer one says fo = 1 while there are no saved switches. So a new guild master's first change doesn't
-- switch off Clans in a guild that uses it.
ns.Listen("HI_OUT", function(msg)
    local g = ns.GuildData()
    if g and HadBefore(g) and not Held() then msg.fo = 1 end
end)
ns.Listen("HI_IN", function(msg, from)
    local g = ns.GuildData()
    if not g or HadBefore(g) or (ns.Sim and ns.Sim.IsFake(from)) then return end
    if msg.fth ~= nil and msg.fo ~= 1 then return end
    g.older = true
    Changed()
end)

-- A guild that had the addon before 0.42.0 and has never saved its switches: a manager's addon saves
-- "everything on" (and raids on Discord, if it has had any) for it once, so guildies who join later get the same. Its version is 1, the oldest
-- there can be, so it never beats anything a manager really picked.
function F.KeepOld()
    local g, b = ns.GuildData(), Board.Store()
    if not g or not b or not HadBefore(g) or Held() or not Board.IsManager(ns.me) then return false end
    b.feat = { off = {}, rm = F.RaidMode() == "d" and "d" or nil, by = ns.me, ev = 1, direct = true }
    ns.Log("this guild had the addon before: every part stays on")
    Board.Send(Message(b.feat))
    Changed()
    return true
end

-- Whoever saved the switches left the guild or isn't a manager any more: nobody would take copies of them,
-- so a guildie who joins later would never get them. A manager's addon saves the same ones as its own, one
-- version up, so it still loses to anything a manager really picked since.
function F.Adopt()
    local f, b = Held(), Board.Store()
    if not f or type(f.ev) ~= "number" or not ns.Guild.complete or not Board.IsManager(ns.me)
        or Board.IsManager(f.by) then return false end
    b.feat = { off = f.off, rm = f.rm, by = ns.me, ev = f.ev + 1, direct = true }
    ns.Log("the guild's switches were saved by " .. tostring(f.by) .. ", who isn't a manager now: saved again as mine")
    Board.Send(Message(b.feat))
    Changed()
    return true
end
ns.Listen("LOGIN", function() C_Timer.After(150, function() ns.Safe(F.KeepOld); ns.Safe(F.Adopt) end) end)
