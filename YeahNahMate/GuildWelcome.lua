-- The guild's welcome: one card the guild master and managers write on the GM tab. When someone joins
-- the guild, one online guildie with the addon, at or above a rank the managers pick, posts it to guild
-- chat and/or pops it up for guildies with the addon. (UI/Welcome.lua is something else: the page a
-- player sees the first time they run the addon.)
--
-- The card rides on the guild board's sync (Board.kinds): every client holds it (it needs it to know
-- what to post), only managers may write it (every reader checks), newest wins (several managers write
-- the same card).
--
--   BRD { k = "wel", m, on, gc, pu, wr, ev }   the card
--   MSF { m }                                  the pop-up, for guildies with the addon
--   MSW { n }                                  "I posted the welcome for n"
--
-- Versions before 0.41.0 also had milestone cards (BRD kind "ms"). Theirs are ignored here (a board
-- kind nobody handles), but an older version's milestone pop-up is still an MSF and still shows.
local ADDON, ns = ...
local L = ns.L

local W = {}
ns.GuildWelcome = W

W.MAX_MSG = 200
W.TAG = "[Yeah Nah Mate] "
local CHAT_MAX = 255

local Board = ns.Board

local function Clean(s, max) return type(s) == "string" and ns.CutBytes((s:gsub("|", ""):gsub("[\r\n]", " ")), max) or "" end

local function Changed() ns.Fire("BOARD") end

-- Can I change the card? The guild master and their managers (or /ynm dev gm on, which
-- changes this screen only).
function W.CanEdit() return Board.CanManage() end

-- Defaults until a manager saves it: off, guild chat on, officers (rank index 1) and above post it.
function W.Get()
    local b = Board.Store()
    local w = b and b.wel
    if w then return w end
    return { m = L.WEL_DEFAULT, on = nil, gc = true, pu = nil, wr = 1 }
end

function W.Set(t)
    local b = Board.Store()
    if not b or not W.CanEdit() then return false end
    local m = Clean(t.m, W.MAX_MSG)
    local wr = tonumber(t.wr)
    if m == "" or not wr or wr < 0 or wr > 9 then return false end
    b.wel = { m = m, on = t.on == true or nil, gc = t.gc == true or nil, pu = t.pu == true or nil, wr = math.floor(wr),
              by = ns.me, ev = Board.NextVersion(b.wel and b.wel.ev), direct = true }
    local w = b.wel
    Board.Send({ t = "BRD", k = "wel", m = w.m, on = w.on, gc = w.gc, pu = w.pu, wr = w.wr, ev = w.ev })
    Changed()
    return true
end

---------------------------------------------------------------------------------------------------
-- The message: the fill-in and the preview

-- Fill {name} from d (missing ones stay as written, so a mistake shows).
function W.Fill(msg, d)
    return (msg:gsub("{(%a+)}", function(k)
        local v = d[k]
        return v ~= nil and tostring(v) or nil
    end))
end

-- What the card would post, with my own name in it (for the GM tab's preview).
function W.Preview(msg)
    return W.TAG .. W.Fill(msg or "", { name = (ns.me or "You"):match("^%S+") })
end

---------------------------------------------------------------------------------------------------
-- Sync (on the guild board)

local function Newer(old, ev, direct)
    if not old then return true end
    return ns.Newer(old.ev, old.direct, ev, direct, true)
end

Board.kinds.wel = {
    take = function(author, msg, direct)
        local b = Board.Store()
        if not b then return false end
        if not Board.IsManager(author) then
            ns.Log("dropped: the welcome card from " .. author .. ", who isn't a manager")
            return false
        end
        local m, wr = Clean(msg.m, W.MAX_MSG), tonumber(msg.wr)
        if m == "" or not wr or wr < 0 or wr > 9 or not Newer(b.wel, msg.ev, direct) then return false end
        b.wel = { m = m, on = msg.on == true or nil, gc = msg.gc == true or nil, pu = msg.pu == true or nil,
                  wr = math.floor(wr), by = author, ev = msg.ev, direct = direct or nil }
        return true
    end,
    all = function(add)
        local b = Board.Store()
        local w = b and b.wel
        if w and w.by then add({ t = "BRD", k = "wel", m = w.m, on = w.on, gc = w.gc, pu = w.pu, wr = w.wr, ev = w.ev }, w.by) end
    end,
    evs = function(author, list)
        local b = Board.Store()
        if b and b.wel and b.wel.by == author then list[#list + 1] = b.wel.ev end
    end,
}

-- Catching up (found by tests/multi.py): the card isn't pushed at log-in, and asking one random guildie
-- can miss it. So every hello carries a checksum of the card I hold (wlh). Someone who just logged in and
-- hears a different one asks that guildie for the board (twice at most). A manager who hears a newcomer
-- with a different one asks them (they may hold the newer card). Nothing extra is sent while everyone
-- holds the same.
-- Versions before 0.41.0 send msh instead, which covers their milestone cards too, so it could never match
-- ours: neither side reads the other's, or they'd ask each other for the board at every hello.
local SUM_MOD = 2147483647
function W.Hash()
    local b = Board.Store()
    local ev = b and b.wel and b.wel.ev
    return type(ev) == "number" and ev * 13 % SUM_MOD or 0
end

ns.Listen("HI_OUT", function(msg) msg.wlh = W.Hash() end)

local loginAt, askedAfterLogin, askedNewcomer = nil, 0, {}
ns.Listen("LOGIN", function() loginAt, askedAfterLogin = GetTime(), 0 end)

ns.Listen("HI_IN", function(msg, from)
    if type(msg.wlh) ~= "number" or (ns.Sim and ns.Sim.IsFake(from)) or msg.wlh == W.Hash() then return end
    local now = GetTime()
    if loginAt and now - loginAt < 180 and askedAfterLogin < 2 then
        askedAfterLogin = askedAfterLogin + 1
        C_Timer.After(askedAfterLogin * 8, function()
            if msg.wlh ~= W.Hash() then ns.Safe(Board.Ask, from) end
        end)
    elseif msg.ask == true and Board.IsManager(ns.me) and not (askedNewcomer[from] and now - askedNewcomer[from] < 600) then
        askedNewcomer[from] = now
        C_Timer.After(10 + math.random() * 20, function()
            if msg.wlh ~= W.Hash() then ns.Safe(Board.Ask, from) end
        end)
    end
    -- A manager sends what they wrote themselves (as their own messages, which always count).
    if Board.IsManager(ns.me) then
        C_Timer.After(3 + math.random() * 5, function() ns.Safe(Board.PushMine, from) end)
    end
end)

---------------------------------------------------------------------------------------------------
-- Guild chat. The welcome is the one thing this addon sends there without a click (a deliberate choice:
-- the guild's managers switch the card on): only from Post below, only GUILD, always with the
-- [Yeah Nah Mate] tag, and never from someone who switched posting off (settings.msNoPost).

-- The one place that sends guild chat. If the game has chat locked for a moment (Forever can, in
-- instances), try again every 15 s for up to 10 minutes.
local function Post(text, tries)
    tries = tries or 0
    local locked = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and ns.IsTrue(C_ChatInfo.InChatMessagingLockdown())
    if locked then
        if tries < 40 then C_Timer.After(15, function() ns.Safe(Post, text, tries + 1) end) end
        return
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    local ok, err = pcall(send, text, "GUILD")
    ns.Log(ok and ("welcome posted to guild chat: " .. text) or ("welcome post failed: " .. tostring(err)))
end

-- The pop-up, on my screen.
function W.ShowPop(from, text)
    if not (ns.Toast and ns.Toast.Show) then return end
    ns.Toast.Show(L.WEL_POP_TITLE, text, "milestone", { L.WEL_POP_NICE, function() end })
end

-- A guildie's pop-up. At most POP_PER_MIN from one guildie a minute (more than that is noise).
W.POP_PER_MIN = 3
local popsFrom = {}
ns.Comm.On("MSF", function(msg, from, channel, isSelf)
    if isSelf or channel ~= "GUILD" or not ns.Guild.IsMember(from) then return end
    local text = Clean(msg.m, W.MAX_MSG)
    if text == "" then return end
    local now, c = GetTime(), popsFrom[from]
    if not c or now - c.start > 60 then c = { start = now, n = 0 }; popsFrom[from] = c end
    c.n = c.n + 1
    if c.n > W.POP_PER_MIN then
        ns.Log("dropped: a guild pop-up from " .. from .. " (more than " .. W.POP_PER_MIN .. " a minute)")
        return
    end
    W.ShowPop(from, text)
end)

---------------------------------------------------------------------------------------------------
-- Posting it. The game tells everyone online "X has joined the guild." Of the
-- guildies online with the addon at or above the welcome rank, the first (highest rank, then name)
-- posts it after 3 s and tells the guild's addons (MSW { n }) so nobody else does. The next two in
-- line are the backup: they wait 15 s each in turn and post only if nobody has. One welcome per new
-- member per day (a quick leave and rejoin isn't welcomed twice); at most 10 welcomes an hour each.

W.MAX_WELCOMES_HOUR = 10
local WELCOME_AGAIN = 24 * 3600

local joinPat
local function JoinPattern()
    local s = type(ERR_GUILD_JOIN_S) == "string" and ERR_GUILD_JOIN_S or "%s has joined the guild."
    s = s:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    return "^" .. s:gsub("%%s", "(.+)") .. "$"
end

-- This character's saved table (nothing is saved under a made-up name before log-in).
local function Mine()
    if not ns.me then return {} end
    if type(ns.db.chars) ~= "table" then ns.db.chars = {} end
    if type(ns.db.chars[ns.me]) ~= "table" then ns.db.chars[ns.me] = {} end
    return ns.db.chars[ns.me]
end

local function WelcomeStore()
    local g = ns.GuildData()
    if not g then return nil end
    if type(g.welDone) ~= "table" then g.welDone = {} end
    return g.welDone
end

local function Welcomed(key)
    local done = WelcomeStore()
    local t = done and done[key]
    return type(t) == "number" and GetServerTime() - t < WELCOME_AGAIN
end

local function MarkWelcomed(key)
    local done = WelcomeStore()
    if not done then return end
    local now = GetServerTime()
    for k, t in pairs(done) do if type(t) ~= "number" or now - t > WELCOME_AGAIN then done[k] = nil end end
    done[key] = now
end

-- Who may post the welcome right now, in order: online with the addon, rank index <= wr.
function W.Posters(wr)
    local list = {}
    local function Add(name, rank)
        if type(rank) == "number" and rank <= wr then list[#list + 1] = { name = name, rank = rank } end
    end
    Add(ns.me, ns.Guild.myRank)
    for name, u in pairs(ns.Comm.users) do
        if name ~= ns.me and not u.sim then
            local m = ns.Guild.Get(name)
            if m and m.online then Add(name, m.rankIndex) end
        end
    end
    table.sort(list, function(a, z) if a.rank ~= z.rank then return a.rank < z.rank end return a.name < z.name end)
    local names = {}
    for i, e in ipairs(list) do names[i] = e.name end
    return names
end

-- My posts in the last hour (kept per character, through a /reload).
local function Posts()
    local c, now, keep = Mine(), GetServerTime(), {}
    for _, t in ipairs(type(c.welPosts) == "table" and c.welPosts or {}) do
        if type(t) == "number" and now - t < 3600 then keep[#keep + 1] = t end
    end
    c.welPosts = keep
    return keep
end

-- Post the welcome for a new member (I'm the one doing it). test = "dry" (show only on my
-- screen) or "live" (really send, but don't count it as done).
function W.PostFor(newName, test)
    local w = W.Get()
    local key = ns.Key(newName) or newName
    local filled = W.Fill(w.m, { name = newName:match("^%S+") or newName })
    local line = ns.CutBytes(W.TAG .. filled, CHAT_MAX)
    local did = {}
    if w.gc then
        local keep = Posts()
        if test == "dry" then
            print(L.WEL_TEST_LINE .. L.WEL_WOULD_POST .. " " .. line)
            did[#did + 1] = "guild (dry)"
        elseif #keep >= W.MAX_WELCOMES_HOUR then
            did[#did + 1] = "no post (10 this hour)"
        else
            keep[#keep + 1] = GetServerTime()
            Post(line)
            did[#did + 1] = "guild"
        end
    end
    if w.pu then
        if test ~= "dry" then ns.Comm.Send({ t = "MSF", m = ns.CutBytes(filled, W.MAX_MSG) }, "GUILD") end
        W.ShowPop(ns.me, filled)
        did[#did + 1] = "pop-up"
    end
    if not test then
        MarkWelcomed(key)
        ns.Comm.Send({ t = "MSW", n = key }, "GUILD")
    end
    local what = table.concat(did, " + ")
    ns.Log("welcome for " .. key .. ": " .. (what ~= "" and what or "nothing ticked"))
    return what
end

-- Someone joined: am I the one to welcome them (or a backup)?
function W.OnJoin(newName)
    local w = W.Get()
    if not w.on or type(newName) ~= "string" or newName == "" then return end
    local key = ns.Key(newName) or newName
    if key == ns.me or Welcomed(key) then return end
    local place
    for i, name in ipairs(W.Posters(w.wr)) do if name == ns.me then place = i end end
    if not place or place > 3 then return end
    -- Posting switched off: I step aside, and the backup after me takes it.
    if ns.settings.msNoPost and w.gc then return end
    C_Timer.After(3 + (place - 1) * 15, function()
        ns.Safe(function()
            if Welcomed(key) or not W.Get().on then return end
            -- I've posted my 10 this hour: the next in line takes it (the last one still shows the pop-up).
            if W.Get().gc and #Posts() >= W.MAX_WELCOMES_HOUR and place < math.min(3, #W.Posters(W.Get().wr)) then
                ns.Log("welcome for " .. key .. ": left to the next in line (10 this hour)")
                return
            end
            W.PostFor(newName)
        end)
    end)
end

-- Another addon posted it: nobody else does. Only from someone who may post the welcome (rank index
-- <= wr on my roster), so nobody else can stop it going out.
ns.Comm.On("MSW", function(msg, from, channel, isSelf)
    if isSelf or channel ~= "GUILD" or not ns.Guild.IsMember(from) or type(msg.n) ~= "string" then return end
    local m = ns.Guild.Get(from)
    local rank = m and m.rankIndex
    if type(rank) ~= "number" or rank > W.Get().wr then
        ns.Log("dropped: a welcome-done from " .. from .. ", who can't post the welcome")
        return
    end
    local key = ns.Key(msg.n)
    if key then MarkWelcomed(key) end
end)

local join = CreateFrame("Frame")
join:RegisterEvent("CHAT_MSG_SYSTEM")
join:SetScript("OnEvent", function(_, _, text)
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return end
    joinPat = joinPat or JoinPattern()      -- built once
    local name = text:match(joinPat)
    if name then ns.Safe(W.OnJoin, name) end
end)

---------------------------------------------------------------------------------------------------
-- Once per account: forget what the milestone cards and the guild titles saved (gone in 0.41.0). The
-- questions, requests and welcome themselves are left alone.
ns.Listen("LOGIN", function()
    if not ns.db or ns.db.milestonesCleared then return end
    for _, g in pairs(ns.db.guilds or {}) do
        if type(g) == "table" then
            if type(g.board) == "table" then g.board.ms = nil end
            for _, r in pairs(type(g.requests) == "table" and g.requests or {}) do
                if type(r) == "table" then r.fhMk, r.fhAt = nil, nil end
            end
            for _, q in pairs(type(g.questions) == "table" and g.questions or {}) do
                if type(q) == "table" then q.fhHp, q.fhAt = nil, nil end
            end
            g.fhMigrated, g.fhMigratedQ = nil, nil
        end
    end
    for _, c in pairs(type(ns.db.chars) == "table" and ns.db.chars or {}) do
        if type(c) == "table" then c.msDone, c.msPosts, c.titleWaiting = nil, nil, nil end
    end
    ns.db.titleHeld, ns.db.msprobe, ns.settings.msprobe = nil, nil, nil
    ns.db.milestonesCleared = true
end)
