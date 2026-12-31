-- Calendar: guild events with Going / Maybe / Can't, a reminder 15 minutes before, and the next
-- events on Home. Times are kept as server time (GetServerTime, the same moment for everyone) and
-- shown in each player's local time.
--
-- Limit: at most MAX_OWN (15) upcoming events per guildie, mine and others' (a weekly one counts once).
--
-- Messages
--   EVT  { id, ti, at, k, nt, nh, nd, note, w, im, an, pl, pm, px, py, ev }  my event: title, start (server time),
--                                                    kind (s social, d dungeon; l levelling and o other
--                                                    from older versions show as social), roles wanted,
--                                                    note, weekly, important (below), meeting place
--                                                    (pl text; pm map, px/py 0-1000 on it; "" / 0 = none),
--                                                    version (edit
--                                                    time; not "v", which every message uses for the
--                                                    protocol)
--   EVT  { id, ev, x = true }                        I cancelled it
--   EVT  { o = owner, ..., rs = { [name] = "a|r|at|v" } }  a copy with its answers: only by WHISPER,
--                                                    only from a guildie we asked (like recipe copies)
--   RSVP { o, id, at, a, r, rv }                     my answer (y/m/n, role t/h/d) for one occurrence
--   REQ  { w = "CAL" }                               send me the events you know (WHISPER)
--   EVR  { o = owner, id, ev }                       a Calendar moderator removes someone else's event
--                                                    (GUILD; WHISPER to an owner who comes back with it)
--   EVM  { o = owner, id, ti, at, k, nt, nh, nd, note, w, im, an, pl, pm, px, py, ev }   a Calendar moderator edits it (same)
--   EVT  { ..., x = true, rm = moderator }           a removed event, in copies and the owner's own
-- Only the owner (the game's sender name) creates or cancels an event. Calendar moderators (Board.lua:
-- the Calendar rank and above, managers, the guild master) can edit or remove anyone's
-- event and gather for it. A removal is final: the owner's old copy can't bring it back. After a
-- moderator's edit the owner's old copy doesn't win either (older version); the owner's own later
-- edits still do. Everyone keeps a copy
-- per guild so events show for guildies who weren't online when they were made. A newer version
-- wins; the owner's own message beats a copy; versions from the future are refused.
--
-- Important events (only Calendar moderators set them): im = which "remind everyone" times are ticked
-- (1 = 15 min, 2 = 30, 4 = 60 before), an = "tell everyone now" (a pop-up once, also at a later login
-- while it hasn't started). Every guildie gets these pop-ups whatever their settings. Each reader
-- checks the owner, or the moderator who last edited it, moderates the calendar on their own roster;
-- a non-moderator owner's message never changes them. Older versions don't know these fields and
-- leave them out of their copies, so a field missing from a message means "keep what I have" (the
-- meeting place too).
local ADDON, ns = ...
local L = ns.L

local Cal = {}
ns.Calendar = Cal

local WEEK = 7 * 86400
local DAY = 86400
local LIVE = 3 * 3600           -- an event still counts as "on" until 3 hours after it starts
local KEEP = 7 * DAY            -- past events are kept a week, then forgotten
local KEEP_CANCELLED = 30 * DAY -- a cancel is remembered this long (from when it was cancelled), so
                                -- a guildie still holding the event can't bring it back
local MAX_TITLE, MAX_NOTE = 40, 150    -- a note fills three lines (older versions cut it at 100)
local MAX_PLACE = 30
local MAX_COPIES = 40
local MAX_OWN = 15              -- upcoming events one guildie can have at once (a weekly one counts once)
local ASK_WINDOW = 300
Cal.KINDS = { d = true, l = true, s = true, o = true, r = true }    -- accepted from others (older versions too; r = a raid, Raids.lua)
Cal.MAX_NOTE = MAX_NOTE
Cal.MAX_PLACE = MAX_PLACE
Cal.MAX_OWN = MAX_OWN
Cal.MAKE = { s = true, d = true, r = true }               -- kinds an event can be made as (r: from the Raids tab only)
Cal.IM_TIMES = { { 1, 15 }, { 2, 30 }, { 4, 60 } }        -- im bit, minutes before
local IM_MAX = 7
Cal.ANSWERS = { y = true, m = true, n = true }

local function Clean(s, max) return type(s) == "string" and ns.CutBytes((s:gsub("[|\n\r]", "")), max) or "" end
local function Count(n, max) n = tonumber(n); if not n then return 0 end return math.max(0, math.min(max, math.floor(n))) end
local Future = ns.Future
local function CleanIm(n) n = tonumber(n); if not n or n ~= math.floor(n) or n < 0 or n > IM_MAX then return nil end return n end

-- A meeting place's spot: a map id and x, y as 0-1000 on it; nil if any of it is wrong.
local function CleanSpot(pm, px, py)
    pm, px, py = tonumber(pm), tonumber(px), tonumber(py)
    if not (pm and px and py) or pm ~= math.floor(pm) or pm < 1 or pm > 999999 then return nil end
    if px ~= math.floor(px) or py ~= math.floor(py) or px < 0 or px > 1000 or py < 0 or py > 1000 then return nil end
    return pm, px, py
end

-- The meeting place from a form or a message (pl, pm, px, py). A field left out keeps what we have;
-- pm = 0 clears the spot, pl = "" the text.
local function TakePlace(e, src)
    if src.pl ~= nil then
        local pl = Clean(src.pl, MAX_PLACE)
        e.pl = pl ~= "" and pl or nil
    end
    if src.pm ~= nil then
        local pm, px, py = CleanSpot(src.pm, src.px, src.py)
        e.pm, e.px, e.py = pm, px, py                    -- 0 or anything wrong: no spot
    end
end

-- The meeting place: text (or nil), and the spot (map id, x and y 0-1) or nil.
function Cal.Place(e)
    if not e then return nil end
    if e.pm then return e.pl, e.pm, e.px / 1000, e.py / 1000 end
    return e.pl
end

-- The kind an event shows as: levelling and other (older versions) show as social.
function Cal.ShownKind(k) return (k == "d" or k == "r") and k or "s" end

function Cal.Store()
    local g = ns.GuildData()
    if not g then return nil end
    if type(g.events) ~= "table" then g.events = {} end
    return g.events
end

local function Changed() ns.Fire("CALENDAR") end
-- Do I really moderate the calendar (my guild rank, not /ynm dev editor)? Only then is a change sent.
local function RealMod() return ns.Board.CanModerate(ns.me, "cal") end

---------------------------------------------------------------------------------------------------
-- Occurrences. A weekly event happens at e.at + n weeks.

-- The occurrence that is on now or next (still "on" until 3 hours after it starts).
function Cal.NextAt(e, now)
    now = now or GetServerTime()
    if not e.w or e.at >= now - LIVE then return e.at end
    local n = math.ceil((now - LIVE - e.at) / WEEK)
    return e.at + n * WEEK
end

-- Is it on now or still to come (not cancelled)? A weekly event always is.
local function IsUpcoming(e, now)
    return e ~= nil and not e.x and type(e.at) == "number" and Cal.NextAt(e, now) >= now - LIVE
end

-- How many upcoming events an owner has in my store (a weekly one counts once).
function Cal.OwnCount(owner)
    local store = Cal.Store()
    if not store then return 0 end
    local now, n = GetServerTime(), 0
    for _, e in pairs(store) do
        if e.owner == owner and IsUpcoming(e, now) then n = n + 1 end
    end
    return n
end

-- Has an owner reached the limit? Changes to events they already have still go through.
function Cal.Full(owner) return Cal.OwnCount(owner or ns.me) >= MAX_OWN end

-- Events happening on a local calendar day: { { e, key, at }, ... } sorted by time.
function Cal.OnDay(y, m, d)
    local store = Cal.Store()
    local list = {}
    if not store then return list end
    local dayStart = time({ year = y, month = m, day = d, hour = 0, min = 0, sec = 0 })
    local dayEnd = time({ year = y, month = m, day = d + 1, hour = 0, min = 0, sec = 0 })
    for key, e in pairs(store) do
        if not e.x and e.at then
            local at
            if e.w then
                if dayEnd > e.at then
                    local n = math.max(0, math.ceil((dayStart - e.at) / WEEK))
                    local occ = e.at + n * WEEK
                    if occ < dayEnd then at = occ end
                end
            elseif e.at >= dayStart and e.at < dayEnd then
                at = e.at
            end
            if at and ns.Features.EventOn(e) then list[#list + 1] = { e = e, key = key, at = at } end
        end
    end
    table.sort(list, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.key < b.key end)
    return list
end

-- The next few events from now: { { e, key, at }, ... }.
function Cal.Upcoming(n)
    local store = Cal.Store()
    local list = {}
    if not store then return list end
    local now = GetServerTime()
    for key, e in pairs(store) do
        if not e.x and e.at and ns.Features.EventOn(e) then
            local at = Cal.NextAt(e, now)
            if at >= now - LIVE then list[#list + 1] = { e = e, key = key, at = at } end
        end
    end
    table.sort(list, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.key < b.key end)
    while #list > (n or 3) do table.remove(list) end
    return list
end

-- Answers for one occurrence: going / maybe / can't (names), and going counted by role.
function Cal.Answers(e, at)
    local r = { y = {}, m = {}, n = {}, roles = { t = 0, h = 0, d = 0 } }
    for name, a in pairs(e.rs or {}) do
        if a.at == at and Cal.ANSWERS[a.a] then
            r[a.a][#r[a.a] + 1] = name
            if a.a == "y" and a.r and r.roles[a.r] then r.roles[a.r] = r.roles[a.r] + 1 end
        end
    end
    for _, k in ipairs({ "y", "m", "n" }) do table.sort(r[k]) end
    return r
end

function Cal.MyAnswer(e, at)
    local a = e.rs and e.rs[ns.me]
    if a and a.at == at then return a.a, a.r end
end

---------------------------------------------------------------------------------------------------
-- My events

local function EventMessage(e)
    return { t = "EVT", id = e.id, ti = e.title, at = e.at, k = e.k, nt = e.nt, nh = e.nh, nd = e.nd,
             note = e.note, w = e.w or nil, im = e.im or 0, an = e.an and true or false,
             pl = e.pl or "", pm = e.pm or 0, px = e.pm and e.px or nil, py = e.pm and e.py or nil, ev = e.v }
end

-- An event as its message, raid fields included (Raids.lua: raid, leader, lineup).
local function FullMessage(e)
    local m = EventMessage(e)
    if e.k == "r" then ns.Raids.Pack(e, m) end
    return m
end

-- Send my own event again after Raids.lua changed one of its raid fields (a new leader).
function Cal.Resend(key)
    local store = Cal.Store()
    local e = store and store[key]
    if not e or e.owner ~= ns.me or e.x then return false end
    e.v = math.max(GetServerTime(), (e.v or 0) + 1)
    ns.Comm.Send(FullMessage(e), "GUILD")
    Changed()
    return true
end

-- Is this event important, as I see it? Its owner, or the moderator who last edited it, must moderate
-- the calendar on my own roster (anyone could send the flag; only their rank makes it count).
function Cal.IsImportant(e)
    if not e or e.x or not ((e.im or 0) > 0 or e.an) then return false end
    -- Flags that came in a copy from someone who doesn't moderate the calendar aren't trusted (a copy
    -- can't prove who wrote it): shown, but no pop-ups until the owner or a moderator confirms them.
    if e.imCopy then return false end
    return ns.Board.CanModerate(e.owner, "cal") or (e.md ~= nil and ns.Board.CanModerate(e.md, "cal"))
end

-- The important settings from the form, if I may set them (a Calendar moderator); else what it had.
local function TakeImportant(e, fields)
    if fields.im ~= nil and Cal.CanRemove() then
        e.im = CleanIm(fields.im) or 0
        e.an = fields.an and true or nil
    end
    e.im = e.im or 0
end

-- Answers for a copy: only those for the occurrence that's on or next (old weeks' answers are no use),
-- at most 40, newest first.
local function PackAnswers(e)
    local at = Cal.NextAt(e)
    local list = {}
    for name, a in pairs(e.rs or {}) do
        if a.at == at then list[#list + 1] = { name, a } end
    end
    table.sort(list, function(x, y) return x[2].v > y[2].v end)
    local rs = {}
    for i = 1, math.min(#list, 40) do
        local name, a = list[i][1], list[i][2]
        rs[name] = a.a .. "|" .. (a.r or "") .. "|" .. a.at .. "|" .. a.v
    end
    return rs
end

-- An event moved to a new time: its answers move with it (they belong to the occurrence).
local function MoveAnswers(e, oldAt, newAt)
    if not oldAt or oldAt == newAt then return end
    local delta = newAt - oldAt
    for _, a in pairs(e.rs or {}) do a.at = a.at + delta end
end
-- Would a weekly event moved from its first date to newAt have its current week moved by as much?
local function SameMove(e, newAt)
    return Cal.NextAt({ at = newAt, w = true }) == Cal.NextAt(e) + newAt - e.at
end
-- Before an event changes to newAt (newW: still weekly?): the answers go along. When a weekly event becomes a
-- one-off, or starts again from a later date, they are the current week's.
local function MoveTo(e, newAt, newW)
    local from = e.at
    if e.w and e.at and not (newW and SameMove(e, newAt)) then from = Cal.NextAt(e) end
    MoveAnswers(e, from, newAt)
end
-- The form shows a weekly event's current week. Still weekly: the first date moves by as much as that week
-- was moved, so every addon (older ones too) works out the same weeks and keeps the answers. Moved so far that
-- an earlier week would come first: it starts again from the date picked.
local function SavedAt(e, fields)
    local at = math.floor(fields.at)
    if e and e.w and fields.w and e.at then
        local first = e.at + at - Cal.NextAt(e)
        if SameMove(e, first) then return first end
    end
    return at
end
-- A raid's lineup counts for the week of its version (Raids.lua): when the raid moves, a lineup that was for
-- this week gets a new version, so it still is.
local function LineupStays(e, move)
    local now = e.k == "r" and e.w and e.lv and Cal.NextAt(e, e.lv) == Cal.NextAt(e)
    local was = e.at
    move()
    if now and e.at ~= was then e.lv = math.max(GetServerTime(), e.lv + 1) end
end

-- fields: title, at (server time), k, nt, nh, nd, note, w, mute, im, an, pl, pm, px, py (px/py 0-1000).
-- Returns the key, or nil and
-- why ("title", "kind", "gone": removed or cancelled, "denied": not mine to change, "full": I already
-- have MAX_OWN upcoming events).
function Cal.Save(key, fields)
    local store = Cal.Store()
    if not store or not ns.me then return nil, "denied" end
    local title = Clean(fields.title, MAX_TITLE)
    if title == "" then return nil, "title" end
    if type(fields.at) ~= "number" or not Cal.MAKE[fields.k] then return nil, "kind" end
    -- A raid is made on the Raids tab, with one of the raids (Raids.Post).
    if fields.k == "r" and not ns.RaidData.BY_CODE[fields.rd or ""] then return nil, "kind" end
    local now = GetServerTime()
    local e = key and store[key]
    if e and e.rm then return nil, "gone" end              -- removed by a moderator: final
    if e and e.owner ~= ns.me then                          -- a Calendar moderator edits it
        if e.x then return nil, "gone" end
        if not Cal.CanRemove() then return nil, "denied" end
        local at = SavedAt(e, fields)
        MoveTo(e, at, fields.w)
        LineupStays(e, function() e.title, e.at, e.k = title, at, fields.k end)
        local roles = fields.k == "d"
        e.nt, e.nh, e.nd = roles and Count(fields.nt, 2) or 0, roles and Count(fields.nh, 2) or 0, roles and Count(fields.nd, 4) or 0
        e.note, e.w = Clean(fields.note, MAX_NOTE), fields.w and true or nil
        TakeImportant(e, fields)
        TakePlace(e, fields)
        if e.k == "r" then ns.Raids.Take(e, fields, true) end
        e.v, e.direct, e.md = math.max(now, (e.v or 0) + 1), true, ns.me
        -- A moderator's own edit: what they set is theirs; what they didn't set keeps its marker.
        if fields.im ~= nil or fields.an ~= nil then e.imCopy = nil end
        if fields.ld ~= nil then e.ldCopy = nil end
        if RealMod() then
            local m = FullMessage(e)
            m.t, m.o = "EVM", e.owner
            m.ic, m.lc = e.imCopy or nil, e.ldCopy or nil
            ns.Comm.Send(m, "GUILD")
        end
        Changed()
        return key
    end
    if not IsUpcoming(e, now) and Cal.Full(ns.me) then return nil, "full" end
    if not e then
        local id = now
        while store[ns.me .. ":" .. id] do id = id + 1 end
        key = ns.me .. ":" .. id
        e = { owner = ns.me, id = id, rs = {}, direct = true }
        store[key] = e
    end
    local at = SavedAt(e, fields)
    MoveTo(e, at, fields.w)
    LineupStays(e, function() e.title, e.at, e.k = title, at, fields.k end)
    local roles = fields.k == "d"
    e.nt = roles and Count(fields.nt, 2) or 0
    e.nh = roles and Count(fields.nh, 2) or 0
    e.nd = roles and Count(fields.nd, 4) or 0
    e.note = Clean(fields.note, MAX_NOTE)
    e.w = fields.w and true or nil
    e.mute = fields.mute and true or nil           -- my own switch, never sent (see ToggleMute)
    TakeImportant(e, fields)
    TakePlace(e, fields)
    if e.k == "r" then ns.Raids.Take(e, fields, true) end
    e.anSeen = true                                -- my own "tell everyone": no pop-up for me
    e.v = math.max(now, (e.v or 0) + 1)
    e.x = nil
    ns.Comm.Send(FullMessage(e), "GUILD")
    Changed()
    return key
end

-- The owner's own switch: no "X is going" pop-ups for this event (a big event would be a lot of them).
-- Kept on this client only; nothing is sent.
function Cal.ToggleMute(key)
    local store = Cal.Store()
    local e = store and store[key]
    if not e or e.owner ~= ns.me then return end
    e.mute = not e.mute or nil
    Changed()
end

-- Do I moderate the calendar (edit and remove other people's events)? /ynm dev editor on tries it on
-- this screen only.
function Cal.CanRemove()
    return ns.Board and ns.Board.Moderates("cal") or false
end


-- Remove someone else's event (an editor rank only). My own I cancel instead.
function Cal.Remove(key)
    local store = Cal.Store()
    local e = store and store[key]
    if not e or e.x or e.owner == ns.me or not Cal.CanRemove() then return false end
    e.x, e.rm, e.direct = true, ns.me, nil
    e.v = math.max(GetServerTime(), (e.v or 0) + 1)
    if RealMod() then
        ns.Comm.Send({ t = "EVR", o = e.owner, id = e.id, ev = e.v }, "GUILD")
    end
    ns.Log("removed " .. e.owner .. "'s event " .. tostring(e.title))
    Changed()
    return true
end

function Cal.Cancel(key)
    local store = Cal.Store()
    local e = store and store[key]
    if not e or e.owner ~= ns.me then return end
    e.x = true
    e.v = math.max(GetServerTime(), (e.v or 0) + 1)
    ns.Comm.Send({ t = "EVT", id = e.id, ev = e.v, x = true }, "GUILD")
    Changed()
end

-- My answer for one occurrence: a = y/m/n, r = t/h/d or nil.
function Cal.Answer(key, at, a, r)
    local store = Cal.Store()
    local e = store and store[key]
    if not e or e.x or not Cal.ANSWERS[a] then return end
    if r and not ns.Dungeons.ROLES[r] then r = nil end
    local v = GetServerTime()
    e.rs = e.rs or {}
    local old = e.rs[ns.me]
    if old and old.v >= v then v = old.v + 1 end
    e.rs[ns.me] = { a = a, r = r, at = at, v = v }
    ns.Comm.Send({ t = "RSVP", o = e.owner, id = e.id, at = at, a = a, r = r, rv = v }, "GUILD")
    Changed()
end

---------------------------------------------------------------------------------------------------
-- Receiving

local asked = {}                -- peer -> GetTime() we asked them for the calendar
local confirmSoon = false       -- a moderator ask is already on its way (copies brought things to confirm)

-- An answer: from the guildie themselves (their RSVP), or passed on inside an event message (relayed).
-- A relayed answer never replaces one we heard from the guildie; theirs always replaces a relayed one.
local function TakeAnswer(e, name, a, r, at, v, relayed)
    if not Cal.ANSWERS[a] or type(at) ~= "number" or Future(v, relayed) then return false end
    if r ~= nil and not ns.Dungeons.ROLES[r] then r = nil end
    e.rs = e.rs or {}
    local old = e.rs[name]
    -- Their own answer always wins; a relayed one only when it's newer (they changed it while we
    -- weren't around to hear).
    if old and not ns.Newer(old.v, not old.relayed, v, not relayed) then return false end
    e.rs[name] = { a = a, r = r, at = math.floor(at), v = v, relayed = relayed or nil }
    return true
end

-- An event from its owner (direct) or a copy (relayer: the guildie who passed it on). Returns true if kept.
-- A copy can't prove who wrote it (reported 15 Dec), so from a relayer who doesn't moderate the
-- calendar a copy still brings the event's changes (a cancel or a move made while I was offline), but:
--   * its Important flags are marked as from a copy (imCopy): shown, no pop-ups, until the owner, a
--     moderator's edit or a moderator's own copy confirms them (also at the same version);
--   * a moderator's removal in it is only a cancel (a removal is for good);
--   * a raid leader it names (ldCopy) can't start gatherings until confirmed the same way.
-- A moderator's copy passes on what it holds: ic / lc say its flags or leader came from a copy.
local function TakeEvent(owner, msg, direct, relayer)
    local store = Cal.Store()
    if not store or owner == ns.me or not ns.Guild.IsMember(owner) then return false end
    if type(msg.id) ~= "number" or Future(msg.ev, not direct) then return false end
    local key = owner .. ":" .. msg.id
    local old = store[key]
    if old and old.rm then return false end
    -- The owner's own message always wins; a copy wins when it's newer (a move or cancel the owner
    -- made while we were offline).
    local newer = not old or ns.Newer(old.v, old.direct, msg.ev, direct)
    local modCopy = not direct and ns.Board.CanModerate(relayer, "cal") and ns.ChecksCopies(relayer)
    local trustIm = (direct and ns.Board.CanModerate(owner, "cal")) or (modCopy and msg.ic ~= true)
    local trustLd = direct or (modCopy and msg.lc ~= true)
    -- The same version from someone trusted, after a member's copy: take it whole (not just its flags:
    -- the member's copy of that version could have had a made-up time or title), which confirms it.
    if not newer and old and not old.x and msg.x ~= true and msg.ev == old.v and (
        (trustIm and (old.imCopy or (msg.im ~= nil and CleanIm(msg.im) ~= (old.im or 0)) or (msg.an ~= nil and (msg.an == true) ~= (old.an == true))))
        or (trustLd and old.ldCopy)) then
        newer = true
    end
    local kept = false
    if newer then
        if msg.x == true then
            old = old or { owner = owner, id = msg.id, rs = {} }
            old.x, old.v, old.direct = true, msg.ev, direct or nil
            -- Removed by an editor rank (checked against my roster).
            local rm = type(msg.rm) == "string" and ns.Key(msg.rm) or nil
            if rm and ns.Board.CanModerate(rm, "cal") and (direct or modCopy) then old.rm = rm end
            store[key] = old
            kept = true
        else
            local title = Clean(msg.ti, MAX_TITLE)
            if title == "" or type(msg.at) ~= "number" or not Cal.KINDS[msg.k] then
                ns.Log("dropped: bad event from " .. owner)
                return false
            end
            -- One more upcoming event from an owner who already has MAX_OWN: not kept, but only for a copy.
            -- The owner's own word always is: their addon already keeps the limit, an older one may have
            -- more, and my count can be stale (a cancel not heard yet); dropping it would leave calendars
            -- disagreeing.
            local now = GetServerTime()
            if not direct and not IsUpcoming(old, now) and IsUpcoming({ at = math.floor(msg.at), w = msg.w == true or nil }, now)
                and Cal.Full(owner) then
                ns.Log("dropped: " .. owner .. " already has " .. MAX_OWN .. " upcoming events")
                return false
            end
            local e = old or { owner = owner, id = msg.id, rs = {} }
            MoveTo(e, math.floor(msg.at), msg.w == true)
            e.title, e.at, e.k = title, math.floor(msg.at), msg.k
            e.nt, e.nh, e.nd = Count(msg.nt, 2), Count(msg.nh, 2), Count(msg.nd, 4)
            e.note, e.w, e.v, e.x = Clean(msg.note, MAX_NOTE), msg.w == true or nil, msg.ev, nil
            e.direct = direct or nil
            -- Important: missing = keep (older versions); an owner who doesn't moderate the calendar
            -- can't change it (only a moderator's edit can have set it).
            local hasFlags = msg.im ~= nil or msg.an ~= nil
            if trustIm and hasFlags then
                if msg.im ~= nil then e.im = CleanIm(msg.im) or e.im end
                if msg.an ~= nil then e.an = msg.an == true or nil end
                e.imCopy = nil
            elseif not direct and not trustIm then
                if msg.im ~= nil then e.im = CleanIm(msg.im) or e.im end
                if msg.an ~= nil then e.an = msg.an == true or nil end
                e.imCopy = ((e.im or 0) > 0 or e.an) and true or nil
            end
            -- (trusted but no flags, an older version: missing = keep, the marker too)
            e.im = e.im or 0
            TakePlace(e, msg)
            if e.k == "r" then
                local ldBefore = e.ld
                -- The lineup is the leader's: from a member's copy only when the leader it names is the one I
                -- already hold as confirmed (or the poster), not when it brings a new leader.
                local msgLd = type(msg.ld) == "string" and msg.ld ~= "" and ns.Key(msg.ld) or nil
                local sameLeader = msg.ld ~= nil and msgLd == e.ld and not e.ldCopy
                ns.Raids.Take(e, (trustLd or sameLeader) and msg or { rd = msg.rd, ld = msg.ld }, true)
                if trustLd then e.ldCopy = nil elseif e.ld ~= ldBefore then e.ldCopy = e.ld and true or nil end
            end
            store[key] = e
            kept = true
        end
    end
    -- A lineup has its own version: a newer one counts on the same event too (the leader changed it while I
    -- was offline), from the poster or a copy naming the leader I already hold as confirmed.
    local raid = store[key]
    if not newer and raid and raid.k == "r" and not raid.x and msg.x ~= true and type(msg.lv) == "number" and msg.lv > (raid.lv or 0) then
        local ld = type(msg.ld) == "string" and msg.ld ~= "" and ns.Key(msg.ld) or nil
        if trustLd or (msg.ld ~= nil and ld == raid.ld and not raid.ldCopy) then
            ns.Raids.Take(raid, { ln = msg.ln, lv = msg.lv })
            kept = true
        end
    end
    -- Answers riding along (a copy, or the owner's whisper to someone who just logged in).
    local e = store[key]
    if e and type(msg.rs) == "table" then
        local n = 0
        for name, packed in pairs(msg.rs) do
            n = n + 1
            if n > 40 then break end
            name = type(name) == "string" and ns.Key(name) or nil
            if name and type(packed) == "string" and ns.Guild.IsMember(name) then
                local a, r, at, v = packed:match("^(%a)|(%a?)|(%d+)|(%d+)$")
                if a and TakeAnswer(e, name, a, r ~= "" and r or nil, tonumber(at), tonumber(v), true) then kept = true end
            end
        end
    end
    return kept
end

local toldOwner = {}
local function TellOwner(owner, e)
    if not RealMod() or (ns.Sim and ns.Sim.IsFake(owner)) then return end
    local k = owner .. ":" .. e.id
    if toldOwner[k] and GetTime() - toldOwner[k] < 60 then return end
    toldOwner[k] = GetTime()
    local m
    if e.rm then
        m = { t = "EVR", o = owner, id = e.id, ev = e.v }
    else
        m = FullMessage(e)
        m.t, m.o = "EVM", owner
        m.ic, m.lc = e.imCopy or nil, e.ldCopy or nil      -- what I only heard by copy isn't my word
    end
    ns.Comm.Send(m, "WHISPER", owner, "BULK")
end

ns.Comm.On("EVT", function(msg, from, channel, isSelf)
    if isSelf then return end
    if msg.o == nil then
        local store = Cal.Store()
        local held = store and type(msg.id) == "number" and store[from .. ":" .. msg.id]
        if held and held.rm and not (msg.x and msg.rm) then TellOwner(from, held)
        elseif held and held.md and not held.x and type(msg.ev) == "number" and msg.ev < (held.v or 0) then TellOwner(from, held) end
        if TakeEvent(from, msg, true) then Changed() end
        return
    end
    if channel ~= "WHISPER" or not asked[from] or GetTime() - asked[from] > ASK_WINDOW then
        ns.Log("dropped: an event copy from " .. from .. " that we didn't ask for")
        return
    end
    asked[from] = GetTime()
    local owner = ns.Key(msg.o)
    if owner and owner ~= from and TakeEvent(owner, msg, false, from) then
        Changed()
        -- It brought flags or a leader to confirm: ask a moderator once the copies have come in.
        local e = Cal.Store()[owner .. ":" .. msg.id]
        if e and (e.imCopy or e.ldCopy) and not confirmSoon then
            confirmSoon = true
            C_Timer.After(15, function() confirmSoon = false; ns.Safe(Cal.AskModerator) end)
        end
    end
end)

-- An editor rank removed an event. Only an editor's own message counts (sender from the game, rank
-- from my roster). It can be my own event: then it's gone for me too, and I'm told who removed it.
ns.Comm.On("EVR", function(msg, from, channel, isSelf)
    if isSelf or (channel ~= "GUILD" and channel ~= "WHISPER") then return end
    if not ns.Board.CanModerate(from, "cal") then
        ns.Log("dropped: an event removal from " .. from .. ", who doesn't moderate the calendar")
        return
    end
    local store = Cal.Store()
    local owner = type(msg.o) == "string" and ns.Key(msg.o) or nil
    if not store or not owner or owner == from or type(msg.id) ~= "number" or type(msg.ev) ~= "number"
        or Future(msg.ev, false) then return end
    if owner ~= ns.me and not ns.Guild.IsMember(owner) then return end
    local key = owner .. ":" .. msg.id
    local e = store[key]
    if e and e.rm then return end
    local was = e and not e.x and e.title
    e = e or { owner = owner, id = msg.id, rs = {} }
    e.x, e.rm, e.direct = true, from, nil
    e.v = math.max(msg.ev, (e.v or 0) + (owner == ns.me and 1 or 0))
    store[key] = e
    if owner == ns.me and was then ns.Print(string.format(L.CAL_REMOVED_MINE, from, was)) end
    Changed()
end)

-- A Calendar moderator edited someone's event. It can be mine: then I take it too, and I'm told.
ns.Comm.On("EVM", function(msg, from, channel, isSelf)
    if isSelf or (channel ~= "GUILD" and channel ~= "WHISPER") then return end
    if not ns.Board.CanModerate(from, "cal") then
        ns.Log("dropped: an event edit from " .. from .. ", who doesn't moderate the calendar")
        return
    end
    local store = Cal.Store()
    local owner = type(msg.o) == "string" and ns.Key(msg.o) or nil
    if not store or not owner or owner == from or type(msg.id) ~= "number" or type(msg.ev) ~= "number"
        or Future(msg.ev, false) then return end
    if owner ~= ns.me and not ns.Guild.IsMember(owner) then return end
    local title = Clean(msg.ti, MAX_TITLE)
    if title == "" or type(msg.at) ~= "number" or not Cal.KINDS[msg.k] then return end
    local key = owner .. ":" .. msg.id
    local e = store[key]
    if e and (e.rm or e.x or (e.v or 0) >= msg.ev) then return end
    e = e or { owner = owner, id = msg.id, rs = {} }
    -- What I held as confirmed before, to tell what an older moderator's edit changed (below).
    local was = { im = e.im or 0, an = e.an, ld = e.ld, imOk = not e.imCopy, ldOk = not e.ldCopy }
    MoveTo(e, math.floor(msg.at), msg.w == true)
    e.title, e.at, e.k = title, math.floor(msg.at), msg.k
    e.nt, e.nh, e.nd = Count(msg.nt, 2), Count(msg.nh, 2), Count(msg.nd, 4)
    e.note, e.w = Clean(msg.note, MAX_NOTE), msg.w == true or nil
    if msg.im ~= nil then e.im = CleanIm(msg.im) or e.im end
    if msg.an ~= nil then e.an = msg.an == true or nil end
    e.im = e.im or 0
    TakePlace(e, msg)
    if e.k == "r" then ns.Raids.Take(e, msg, true) end
    e.v, e.direct, e.md, e.x = msg.ev, true, from, nil
    -- A moderator's own edit confirms what it sets; what it only passed on keeps its marker (ic, lc).
    e.imCopy, e.ldCopy = msg.ic == true or nil, msg.lc == true or nil
    -- An older moderator's addon (before 0.39.1) sends no markers and may hold a forged copy's flags or
    -- leader: those count as from a copy, unless they're what I already held as confirmed.
    if not ns.ChecksCopies(from) then
        local flags = (e.im or 0) > 0 or e.an
        if flags and not (was.imOk and was.im == (e.im or 0) and was.an == e.an) then e.imCopy = true end
        if e.ld and not (was.ldOk and was.ld == e.ld) then e.ldCopy = true end
    end
    store[key] = e
    if owner == ns.me then ns.Print(string.format(L.CAL_EDITED_MINE, from, title)) end
    Changed()
end)

ns.Comm.On("RSVP", function(msg, from, channel, isSelf)
    -- GUILD when answering; a WHISPER when re-sending my answers to an owner who comes online.
    if isSelf or (channel ~= "GUILD" and channel ~= "WHISPER") then return end
    local store = Cal.Store()
    local owner = type(msg.o) == "string" and ns.Key(msg.o) or nil
    local e = store and owner and type(msg.id) == "number" and store[owner .. ":" .. msg.id]
    if not e or e.x then return end
    if TakeAnswer(e, from, msg.a, msg.r, msg.at, msg.rv) then
        Changed()
        if owner == ns.me and not e.mute then ns.Fire("ANSWERED", from, msg.a, e, math.floor(msg.at)) end
    end
end)

-- Someone asks for the calendar: whisper them a copy of each event I know (with its answers).
local answered = {}
ns.Comm.On("REQ", function(msg, from, channel, isSelf)
    if isSelf or channel ~= "WHISPER" or msg.w ~= "CAL" then return end
    local now = GetTime()
    -- rt: only the Important events whose flags I hold first-hand (asked of a moderator, after a member).
    local rt = msg.rt == true
    if rt and not RealMod() then return end
    local tag = rt and (from .. ":rt") or from
    if answered[tag] and now - answered[tag] < 60 then return end
    answered[tag] = now
    local store = Cal.Store()
    if not store then return end
    local list = {}
    for _, e in pairs(store) do
        if e.owner ~= from and ns.Guild.IsMember(e.owner)
            and (not rt or (not e.x and (Cal.IsImportant(e) or (e.k == "r" and e.ld and not e.ldCopy)))) then list[#list + 1] = e end
    end
    -- Live events first (newest first), then cancel markers with what room is left: kept 30 days,
    -- the markers would otherwise push long-running weekly events out of the limit.
    table.sort(list, function(a, b)
        if (a.x and true or false) ~= (b.x and true or false) then return not a.x end
        return (a.v or 0) > (b.v or 0)
    end)
    for i = 1, math.min(#list, MAX_COPIES) do
        local e = list[i]
        local m = e.x and { t = "EVT", id = e.id, ev = e.v, x = true, rm = e.rm } or FullMessage(e)
        m.rs = not e.x and PackAnswers(e) or nil
        m.ic, m.lc = e.imCopy or nil, e.ldCopy or nil
        if e.owner ~= ns.me then m.o = e.owner end         -- my own go as the owner's message
        ns.Comm.Send(m, "WHISPER", from, "BULK")
    end
end)

-- A guildie comes online (their log-in hello, or their reply to mine): whisper them my answers to
-- their events. Without this, answers given while an owner was offline never reached them (copies
-- leave out an owner's own events), so their headcount stayed wrong. Found by tests/multi.py.
local answersSent = {}
ns.Listen("HI_IN", function(msg, from)
    if ns.Sim and ns.Sim.IsFake(from) then return end
    local now = GetTime()
    if answersSent[from] and now - answersSent[from] < 60 then return end     -- their hello and reply
    answersSent[from] = now
    C_Timer.After(2 + math.random() * 6, function()
        local store = Cal.Store()
        if not store then return end
        for _, e in pairs(store) do
            local a = e.owner == from and not e.x and e.rs and e.rs[ns.me]
            if a then
                ns.Comm.Send({ t = "RSVP", o = e.owner, id = e.id, at = a.at, a = a.a, r = a.r, rv = a.v }, "WHISPER", from, "BULK")
            end
        end
    end)
end)

-- My own events as messages (cancels too), with their answers.
local function MyEventMessages()
    local out = {}
    local store = Cal.Store()
    if not store then return out end
    for _, e in pairs(store) do
        if e.owner == ns.me then
            local m = e.x and { t = "EVT", id = e.id, ev = e.v, x = true, rm = e.rm } or FullMessage(e)
            m.rs = not e.x and PackAnswers(e) or nil
            out[#out + 1] = m
        end
    end
    return out
end

-- A guildie who just logged in gets my own events (with answers) straight from me.
ns.Listen("HI_IN", function(msg, from)
    if msg.ask ~= true or (ns.Sim and ns.Sim.IsFake(from)) then return end
    C_Timer.After(3 + math.random() * 4, function()
        for _, m in ipairs(MyEventMessages()) do ns.Comm.Send(m, "WHISPER", from, "BULK") end
    end)
end)

-- And when I log in, guildies already online who missed my changes catch up (Sync.lua).
ns.Sync.Register("events", function(author)
    local list = {}
    for _, e in pairs(Cal.Store() or {}) do if e.owner == author then list[#list + 1] = e.v end end
    return list
end, MyEventMessages)

-- After login, ask one online guildie for the events they know (fills in owners who are offline).
local function AskCalendar()
    local peers = {}
    for name, u in pairs(ns.Comm.users) do
        local m = ns.Guild.Get(name)
        if name ~= ns.me and not u.sim and m and m.online then peers[#peers + 1] = name end
    end
    if #peers == 0 then return end
    local peer = peers[math.random(#peers)]
    asked[peer] = GetTime()
    ns.Comm.Send({ t = "REQ", w = "CAL" }, "WHISPER", peer)
    -- Important flags only count from a moderator: ask one online for just those too.
    if not (ns.Board.CanModerate(peer, "cal") and ns.ChecksCopies(peer)) then Cal.AskModerator() end
end

-- Ask an online calendar moderator for the Important events (their flags confirm mine).
local askedMod = -math.huge
function Cal.AskModerator(mod)
    if GetTime() - askedMod < 60 then return end
    if not mod then
        local mods = {}
        for name, u in pairs(ns.Comm.users) do
            local m = ns.Guild.Get(name)
            if name ~= ns.me and not u.sim and m and m.online and ns.Board.CanModerate(name, "cal") and ns.ChecksCopies(name) then
                mods[#mods + 1] = name
            end
        end
        mod = #mods > 0 and mods[math.random(#mods)] or nil
    end
    if not mod then return end
    askedMod = GetTime()
    asked[mod] = GetTime()
    ns.Comm.Send({ t = "REQ", w = "CAL", rt = true }, "WHISPER", mod)
end

-- A moderator comes online while I hold flags from a copy: ask them to confirm.
ns.Listen("HI_IN", function(_, from)
    if (ns.Sim and ns.Sim.IsFake(from)) or not ns.Board.CanModerate(from, "cal") or not ns.ChecksCopies(from) then return end
    for _, e in pairs(Cal.Store() or {}) do
        if (e.imCopy or e.ldCopy) and not e.x then
            C_Timer.After(5 + math.random() * 5, function() ns.Safe(Cal.AskModerator, from) end)
            return
        end
    end
end)
ns.Listen("LOGIN", function() C_Timer.After(40, function() ns.Safe(AskCalendar) end) end)

---------------------------------------------------------------------------------------------------
-- Upkeep and reminders

local function Tidy()
    local store = Cal.Store()
    if not store then return end
    local now = GetServerTime()
    local changed = false
    for key, e in pairs(store) do
        local gone
        if e.x then
            gone = (e.v or 0) < now - KEEP_CANCELLED
        else
            gone = not e.w and e.at and e.at < now - KEEP
        end
        gone = gone or (ns.Guild.complete and not ns.Guild.IsMember(e.owner) and e.owner ~= ns.me)
        if gone then
            store[key] = nil; changed = true
        elseif e.w and e.rs then
            -- Old weeks' answers of a weekly event go after a week.
            for name, a in pairs(e.rs) do if a.at < now - KEEP then e.rs[name] = nil end end
        end
    end
    if changed then Changed() end
end

-- Important events: each ticked time once per occurrence. Logging in (or the event moving) inside a
-- window fires only the nearest ticked time, never a late 60 or 30. What's fired is kept on the event
-- (imAt, imT: never sent) so a /reload doesn't fire it again.
local function RemindImportant(now)
    local store = Cal.Store()
    if not store then return end
    for _, e in pairs(store) do
        if (e.im or 0) > 0 and Cal.IsImportant(e) and e.at and ns.Features.EventOn(e) then
            local at = Cal.NextAt(e, now)
            local left = at - now
            if left > 0 then
                local due
                for _, bt in ipairs(Cal.IM_TIMES) do
                    if math.floor(e.im / bt[1]) % 2 == 1 and left <= bt[2] * 60 then due = due or bt[2] end
                end
                local done = e.imAt == at and e.imT or nil
                if due and (not done or due < done) then
                    e.imAt, e.imT = at, due
                    ns.Fire("IMPORTANT", e, at, math.ceil(left / 60))
                end
            end
        end
    end
end

-- "Tell everyone now": once, while the event hasn't started (not my own; anSeen is never sent).
local function AnnounceImportant(now)
    local store = Cal.Store()
    if not store then return end
    for key, e in pairs(store) do
        if e.an and not e.anSeen and e.owner ~= ns.me and e.at and Cal.IsImportant(e) and ns.Features.EventOn(e) then
            e.anSeen = true
            local at = Cal.NextAt(e, now)
            if at > now then ns.Fire("IMPORTANT_NEW", e, at, key) end
        end
    end
end

-- Does an important reminder at 15 minutes cover this event (so the normal one doesn't fire too)?
local function Covered(e) return Cal.IsImportant(e) and (e.im or 0) % 2 == 1 end

local reminded = {}
local function Remind()
    local now = GetServerTime()
    RemindImportant(now)
    AnnounceImportant(now)
    if not ns.settings.remind then return end
    for _, u in ipairs(Cal.Upcoming(10)) do
        local mine = Cal.MyAnswer(u.e, u.at)
        local going = mine == "y" or mine == "m" or u.e.owner == ns.me
        local left = u.at - now
        local id = u.key .. "@" .. u.at
        if going and left > 0 and left <= 15 * 60 and not reminded[id] and not Covered(u.e) then
            reminded[id] = true
            ns.Fire("REMIND", u.e, u.at)
        end
    end
end
Cal.CheckReminders = Remind

ns.Listen("LOGIN", function()
    C_Timer.After(5, function() ns.Safe(Tidy) end)
    C_Timer.NewTicker(30, function() ns.Safe(Remind) end)
    C_Timer.NewTicker(600, function() ns.Safe(Tidy) end)
end)
ns.Listen("ROSTER", function() if ns.Guild.complete then ns.Safe(Tidy) end end)
