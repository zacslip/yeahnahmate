-- Dungeons: guild groups (post, sign up, the leader invites) and "I'm available" (roles, dungeons,
-- for how long). Nothing here invites, joins or whispers by itself: the leader clicks Invite, the
-- player clicks Sign up (no automation: CONTRIBUTING.md, Rules).
--
-- Messages
--   GRP  { id, d, me, nt, nh, nd, ht, hh, hd, ps, wt, wh, wd, note, u }  my group: dungeon, my role,
--                                                        tanks/healers/DPS in it (h*: me + applicants
--                                                        who joined), still looking for (w*, 0.35+),
--                                                        h* + w* within older versions' caps (n*),
--                                                        party size (ps, 0.35+), note, expiry (server
--                                                        time). GUILD, or WHISPER to a guildie who
--                                                        just logged in. Older versions: open = n* - h*.
--   GRP  { id, x = true }                                my group is closed
--   SIGN { id, r }  /  { id, x = true }                  sign up as t/h/d, or cancel (WHISPER to leader)
--   ANS  { id, a = "x" }                                 the leader said not this time (WHISPER)
--   AVL  { r, ds, u, note }  /  { x = true }             I'm available: roles "thd", dungeon keys,
--                                                        until (server time), note; or not any more
--   DMX  { o = owner, g = id } / { o = owner, a = true }  a Dungeons moderator closes someone's group
--                                                        or takes down their "I'm available" (GUILD)
-- Only the owner's own messages change their group or availability (sender from the game), and a
-- Dungeons moderator (Board.lua) can close a group or take a listing down. Both end
-- when the time runs out or the roster says the owner went offline.
local ADDON, ns = ...
local L = ns.L

local D = {}
ns.Dungeons = D

-- WoW Forever's dungeons: key, name, level range, boss level, and the only faction that can use it
-- (nil = both). Forever launched (4 Nov 2026) with 35 dungeons, the Classic ones plus 9 new ones
-- (marked "Forever"). Ranges are the game's Group Finder with Show All Level Ranges; The Stockade
-- isn't offered to Horde, so its range is from the guides. Boss level = the last boss, or the
-- highest-level boss in the new dungeons, where the order isn't certain. Ragefire Chasm as Horde
-- only is unconfirmed: it needs a look on an Alliance character. Keys never change: they travel in
-- messages, and BY_KEY keeps every dungeon so a hidden one still reads properly.
D.LIST = {
    { "rfc", "Ragefire Chasm", 13, 18, 16, "Horde" },
    { "hot", "Hall of Thanes", 13, 20, 16, "Alliance" }, -- Forever: beneath Ironforge; hidden from Horde
    { "rol", "Ruins of Lordaeron", 15, 22, 20 },        -- Forever: above the Undercity
    { "wc", "Wailing Caverns", 15, 24, 22 }, { "dm", "The Deadmines", 17, 26, 21 },
    { "sfk", "Shadowfang Keep", 20, 30, 26 }, { "bfd", "Blackfathom Deeps", 24, 32, 28 },
    { "stocks", "The Stockade", 24, 32, 29, "Alliance" },
    { "exc", "Excavation Site: Wetlands", 26, 33, 31 }, -- Forever: above Whelgar's Excavation
    { "dal", "City of Dalaran", 28, 35, 33 },           -- Forever: Alterac Mountains (attunement quest)
    { "gnomer", "Gnomeregan", 29, 38, 34 }, { "rfk", "Razorfen Kraul", 29, 38, 33 },
    { "smgy", "SM: Graveyard", 30, 38, 34 }, { "smlib", "SM: Library", 33, 41, 37 },
    { "drown", "The Drowned City", 35, 42, 40 },        -- Forever: off the Stranglethorn coast
    { "smarm", "SM: Armory", 36, 44, 40 }, { "rfd", "Razorfen Downs", 37, 46, 41 },
    { "smcath", "SM: Cathedral", 38, 46, 42 },
    { "krol", "Krol'dok Stronghold", 40, 47, 45 },      -- Forever: Riverglades
    { "ulda", "Uldaman", 41, 51, 47 }, { "zf", "Zul'Farrak", 44, 54, 48 },
    { "mara", "Maraudon", 46, 55, 51 },
    { "alcaz", "Alcaz Prison", 48, 55, 53 },            -- Forever: Alcaz Island, Dustwallow Marsh
    { "st", "Sunken Temple", 50, 60, 55 }, { "brd", "Blackrock Depths", 52, 60, 59 },
    { "dme", "Dire Maul East", 54, 60, 58 }, { "lbrs", "Lower Blackrock Spire", 55, 60, 60 },
    { "blackmaw", "Blackmaw Hold", 55, 60, 60 },        -- Forever: behind the gate in Azshara
    { "dmw", "Dire Maul West", 56, 60, 61 }, { "dmn", "Dire Maul North", 56, 60, 62 },
    { "scholo", "Scholomance", 58, 60, 61 },
    { "strat", "Stratholme: Main Gate", 58, 60, 62 }, { "stratsg", "Stratholme: Service Gate", 58, 60, 62 },
    { "shaper", "Shaper's Terrace", 58, 60, 62 },       -- Forever: Un'Goro Crater
    { "ubrs", "Upper Blackrock Spire", 59, 60, 62 },
}
-- Group size: 5, except Upper Blackrock Spire (10), from Forever's own Group Finder list
-- (GroupFinderActivity MaxPlayers, read 11 Dec 2026; Zacslip: "upper black rock spire is 10 man").
D.SIZE = { ubrs = 10 }
D.BY_KEY = {}
for _, d in ipairs(D.LIST) do
    D.BY_KEY[d[1]] = { key = d[1], name = d[2], min = d[3], max = d[4], boss = d[5],
                       best = math.min(d[5] - 2, 60), side = d[6], size = D.SIZE[d[1]] or 5 }   -- best: 2 under the boss, so hits still land
end
function D.Size(key) local d = D.BY_KEY[key]; return d and d.size or 5 end

-- Can my faction use this dungeon? Unknown faction: show it. pretendFaction is for the dev console.
local function MyFaction()
    return D.pretendFaction or (UnitFactionGroup and UnitFactionGroup("player"))
end
D.Faction = MyFaction
local function ForMe(side)
    local mine = MyFaction()
    return not side or not mine or side == mine
end

-- The dungeons my faction can use, lowest level first: what every picker lists.
function D.MyList()
    local list = {}
    for _, d in ipairs(D.LIST) do
        if ForMe(d[6]) then list[#list + 1] = d end
    end
    return list
end

D.ROLES = { t = true, h = true, d = true }
D.GROUP_TIME = 7200             -- a group lasts 2 hours
D.FOR = { 3600, 7200, 14400 }   -- available for 1 hour, 2 hours, tonight (4 hours)
local MAX_NOTE = 60
local MAX_DS = 10

D.groups = {}                   -- "owner:id" -> group (others' and mine)
D.avail = {}                    -- owner -> { r = { t, h, d }, ds = { keys }, u, note }

function D.Name(key) local d = D.BY_KEY[key]; return d and d.name or tostring(key) end

-- Dungeons sorted by how close they are to a level (fits first, then nearest).
function D.ForLevel(level)
    local list = {}
    for _, d in ipairs(D.MyList()) do
        local dist = (level < d[3]) and (d[3] - level) or (level > d[4]) and (level - d[4]) or 0
        list[#list + 1] = { key = d[1], name = d[2], min = d[3], max = d[4], dist = dist }
    end
    table.sort(list, function(a, b)
        if a.dist ~= b.dist then return a.dist < b.dist end
        return a.min < b.min
    end)
    return list
end

-- Every dungeon in level order (the picker must read lowest to highest), each with its
-- distance from my level (0 = fits). Also the index of the first one that fits, to scroll to.
function D.ByLevel(level)
    local list, first = {}, nil
    for i, d in ipairs(D.MyList()) do
        local dist = (level < d[3]) and (d[3] - level) or (level > d[4]) and (level - d[4]) or 0
        list[i] = { key = d[1], name = d[2], min = d[3], max = d[4], dist = dist }
        if dist == 0 and not first then first = i end
    end
    return list, first
end

-- Is this dungeon right for my level? (Inside its range, or a couple of levels under.)
function D.AtMyLevel(key)
    local d = D.BY_KEY[key]
    if not d or not ForMe(d.side) then return false end
    local me = UnitLevel("player") or 1
    return me >= d.min - 2 and me <= d.max
end

local function Clean(s, max) return type(s) == "string" and ns.CutBytes((s:gsub("[|\n\r]", "")), max) or "" end
local function Count(n, max) n = tonumber(n); if not n then return 0 end return math.max(0, math.min(max, math.floor(n))) end
local function RoleSet(s)
    local r = {}
    if type(s) == "string" then for c in s:gmatch("[thd]") do r[c] = true end end
    return r
end
local function RoleString(r) return (r.t and "t" or "") .. (r.h and "h" or "") .. (r.d and "d" or "") end
D.RoleSet, D.RoleString = RoleSet, RoleString

---------------------------------------------------------------------------------------------------
-- My own group and availability (kept per character, so a /reload doesn't drop them).

local function Mine()
    -- Before log-in (GROUP_ROSTER_UPDATE after a /reload in a group) I don't know who I am yet:
    -- nothing to read, and nothing saved under a made-up name.
    if not ns.me then return {} end
    local chars = ns.db.chars
    if type(chars) ~= "table" then chars = {}; ns.db.chars = chars end
    local c = chars[ns.me]
    if type(c) ~= "table" then c = {}; chars[ns.me] = c end
    return c
end
D.Mine = Mine

function D.MyGroup()
    local g = Mine().group
    if g and g.u and g.u <= GetServerTime() then Mine().group = nil; return nil end
    return g
end

function D.MyAvail()
    local a = Mine().avail
    if a and a.u and a.u <= GetServerTime() then Mine().avail = nil; return nil end
    return a
end

-- Party (or raid, for a 10-player dungeon) members by key, not me, plus fake guildies who "joined"
-- in sim mode.
local function PartyKeys()
    local keys = {}
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and 40 or 4 do
        local k = ns.Guild.UnitMember((raid and "raid" or "party") .. i)    -- matched to the roster
        if k and k ~= ns.me then keys[k] = true end
    end
    if ns.Sim and ns.Sim.Joined then for k in pairs(ns.Sim.Joined()) do keys[k] = true end end
    return keys
end

D.PARTY_MAX = 10                -- the biggest group (Upper Blackrock Spire); most are 5
D.WANT_MAX = { t = 2, h = 2, d = 4 }
local WANT_MAX_10 = { t = 3, h = 4, d = 8 }
-- The most of a role one group can look for, by its dungeon's size.
function D.WantMax(role, size) return ((size or 5) > 5 and WANT_MAX_10 or D.WANT_MAX)[role] end

-- How many are in my party (me included), from the game: also people who were in it before I posted.
local function PartySize()
    local n = 1
    for _ in pairs(PartyKeys()) do n = n + 1 end
    return math.min(D.PARTY_MAX, n)
end

-- Places the leader wants filled beyond themselves (w*: wt, wh, wd), set when posting and by -/+.
-- Applicants who joined fill them; what's still open is worked out each time, never counted up or
-- down, so a join, a leave or a second sign-up can't count twice (review, 11 Dec).
-- A group posted before 0.35 kept n* = the whole group, counting the leader.
local function Places(g)
    if g.wt == nil then
        g.wt = math.max(0, (g.nt or 0) - (g.me == "t" and 1 or 0))
        g.wh = math.max(0, (g.nh or 0) - (g.me == "h" and 1 or 0))
        g.wd = math.max(0, (g.nd or 0) - (g.me == "d" and 1 or 0))
    end
    return { t = g.wt, h = g.wh, d = g.wd }
end

-- Who's in my group (me plus applicants who joined my party), counted by role.
local function Have(g)
    local h = { t = 0, h = 0, d = 0 }
    h[g.me] = h[g.me] + 1
    local party = PartyKeys()
    for name, a in pairs(g.apps or {}) do
        a.joined = party[name] or nil
        if a.joined and D.ROLES[a.r] then h[a.r] = h[a.r] + 1 end
    end
    return h
end

-- What's still open: places wanted less the applicants who joined in that role, and no more in all
-- than the party has room for (friends who joined without the addon take room too). DPS give way
-- first, then healers.
local function Open(g, h, party)
    h = h or Have(g)
    party = math.max(party or PartySize(), h.t + h.h + h.d)
    local size = D.Size(g.d)
    local w = Places(g)
    local open = { t = 0, h = 0, d = 0 }
    for r in pairs(open) do open[r] = math.max(0, w[r] - (h[r] - (g.me == r and 1 or 0))) end
    local over = open.t + open.h + open.d - math.max(0, size - party)
    for _, r in ipairs({ "d", "h", "t" }) do
        if over <= 0 then break end
        local cut = math.min(over, open[r])
        open[r], over = open[r] - cut, over - cut
    end
    return open, party
end

-- Older versions read n* capped at 2 tanks, 2 healers, 4 DPS: kept inside that, so they never see
-- more open than there is (they may see fewer when someone wants 2 tanks as a tank).
local OLD_CAP = { t = 2, h = 2, d = 4 }
local function GroupMessage(g)
    local h = Have(g)
    local open, party = Open(g, h)
    local n = {}
    for r in pairs(open) do n[r] = math.min(OLD_CAP[r], h[r] + open[r]) end
    return { t = "GRP", id = g.id, d = g.d, me = g.me, nt = n.t, nh = n.h, nd = n.d,
             ht = h.t, hh = h.h, hd = h.d, ps = party, wt = open.t, wh = open.h, wd = open.d, note = g.note, u = g.u }
end

local function AvailMessage(a)
    return { t = "AVL", r = RoleString(a.r), ds = a.ds, u = a.u, note = a.note }
end

-- Put my own group / availability into the shared tables too, so the lists show them.
local function ShowMine()
    for k, g in pairs(D.groups) do if g.owner == ns.me then D.groups[k] = nil end end
    local g = D.MyGroup()
    if g then
        local m = GroupMessage(g)
        D.groups[ns.me .. ":" .. g.id] = { owner = ns.me, id = g.id, d = g.d, me = g.me, nt = m.nt, nh = m.nh, nd = m.nd,
            ht = m.ht, hh = m.hh, hd = m.hd, wt = m.wt, wh = m.wh, wd = m.wd, ps = m.ps,
            note = g.note, u = g.u, at = g.at, mine = true }
    end
    local a = D.MyAvail()
    D.avail[ns.me or "?"] = a and { r = a.r, ds = a.ds, u = a.u, note = a.note, mine = true } or nil
end

local function Changed()
    ShowMine()
    ns.Fire("DUNGEONS")
end

local sendTimer = nil
local function SendGroupSoon()
    if sendTimer then return end
    sendTimer = C_Timer.NewTimer(3, function()
        sendTimer = nil
        local g = D.MyGroup()
        if g then ns.Comm.Send(GroupMessage(g), "GUILD") end
    end)
end

-- The most of one role I can look for: its cap, and no more than the group has room for.
-- want = the open counts so far (nil: my posted group's), party = how many are in the party,
-- size = the dungeon's group size (nil: my posted group's dungeon, else 5).
function D.WantRoom(role, want, party, size)
    local g = D.MyGroup()
    if not want then
        if g then want, party = Open(g) else want = { t = 0, h = 0, d = 0 } end
    end
    size = size or (g and D.Size(g.d)) or 5
    party = party or PartySize()
    local others = 0
    for r in pairs(D.ROLES) do if r ~= role then others = others + (want[r] or 0) end end
    return math.max(0, math.min(D.WantMax(role, size), size - party - others))
end
function D.PartySize() return PartySize() end

-- Post a group. want = { t, h, d }: who I'm looking for (0 = not needed); me = my role (already in it).
-- Nothing wanted: not posted.
function D.Post(key, me, want, note)
    if not D.BY_KEY[key] or not D.ROLES[me] then return false end
    local w = { t = 0, h = 0, d = 0 }
    local size = D.Size(key)
    for _, r in ipairs({ "t", "h", "d" }) do w[r] = math.min(Count(want[r], D.WantMax(r, size)), D.WantRoom(r, w, PartySize(), size)) end
    if w.t + w.h + w.d == 0 then return false end
    local now = GetServerTime()
    Mine().group = { id = now, d = key, me = me, wt = w.t, wh = w.h, wd = w.d,
                     note = Clean(note, MAX_NOTE), u = now + D.GROUP_TIME, at = now, apps = {} }
    ns.Comm.Send(GroupMessage(Mine().group), "GUILD")
    Changed()
    return true
end

-- Set how many of a role I'm still looking for (the leader's -/+ buttons): n open on top of the
-- applicants in that role who already joined.
function D.SetWant(role, n)
    local g = D.MyGroup()
    if not g or not D.ROLES[role] then return end
    local h = Have(g)
    n = math.min(Count(n, D.WantMax(role, D.Size(g.d))), D.WantRoom(role))
    g["w" .. role] = n + (h[role] - (g.me == role and 1 or 0))
    SendGroupSoon()
    Changed()
end
-- What I'm still looking for (open places).
function D.Wanted()
    local g = D.MyGroup()
    return g and (Open(g)) or { t = 0, h = 0, d = 0 }
end

function D.Close()
    local g = D.MyGroup()
    if not g then return end
    Mine().group = nil
    ns.Comm.Send({ t = "GRP", id = g.id, x = true }, "GUILD")
    Changed()
end

-- The leader says no to an applicant: they're told, and dropped from my list.
function D.Decline(name)
    local g = D.MyGroup()
    if not g or not g.apps or not g.apps[name] then return end
    g.apps[name] = nil
    ns.Comm.Send({ t = "ANS", id = g.id, a = "x" }, "WHISPER", name)
    Changed()
end

-- Applicants for my group: those still waiting, then those who joined; oldest first.
function D.Applicants()
    local g = D.MyGroup()
    local list = {}
    if not g then return list end
    Have(g)
    for name, a in pairs(g.apps or {}) do list[#list + 1] = { name = name, r = a.r, at = a.at, joined = a.joined } end
    table.sort(list, function(a, b)
        if (a.joined or false) ~= (b.joined or false) then return not a.joined end
        if a.at ~= b.at then return a.at < b.at end
        return a.name < b.name
    end)
    return list
end

-- Sign up for someone's group (whisper to the leader), or cancel.
D.signed = {}                   -- "owner:id" -> role I signed up as; or "x" if the leader said no
function D.SignUp(key, role)
    local g = D.groups[key]
    if not g or g.mine or not D.ROLES[role] then return end
    D.signed[key] = role
    ns.Comm.Send({ t = "SIGN", id = g.id, r = role }, "WHISPER", g.owner)
    ns.Fire("DUNGEONS")
end
function D.CancelSign(key)
    local g = D.groups[key]
    if not g or not D.signed[key] then return end
    D.signed[key] = nil
    ns.Comm.Send({ t = "SIGN", id = g.id, x = true }, "WHISPER", g.owner)
    ns.Fire("DUNGEONS")
end

-- Mark myself available: roles { t, h, d }, dungeon keys, seconds, note.
function D.SetAvailable(roles, ds, seconds, note)
    local r = { t = roles.t or nil, h = roles.h or nil, d = roles.d or nil }
    local list = {}
    for _, k in ipairs(ds) do if D.BY_KEY[k] and #list < MAX_DS then list[#list + 1] = k end end
    if not next(r) or #list == 0 then return false end
    Mine().avail = { r = r, ds = list, u = GetServerTime() + seconds, note = Clean(note, MAX_NOTE) }
    ns.Comm.Send(AvailMessage(Mine().avail), "GUILD")
    Changed()
    return true
end

function D.StopAvailable()
    if not Mine().avail then return end
    Mine().avail = nil
    ns.Comm.Send({ t = "AVL", x = true }, "GUILD")
    Changed()
end

---------------------------------------------------------------------------------------------------
-- Moderators: close someone's group, take down someone's "I'm available".

D.modGone = {}                  -- "owner:id" -> true: a group a moderator closed (its updates ignored)
D.modAvail = {}                 -- owner -> the until-time of the listing a moderator took down

function D.CanRemove() return ns.Board and ns.Board.Moderates("dun") or false end
local function RealMod() return ns.Board.CanModerate(ns.me, "dun") end

function D.ModClose(key)
    local g = D.groups[key]
    if not g or g.mine or not D.CanRemove() then return false end
    D.groups[key], D.signed[key], D.modGone[key] = nil, nil, true
    if RealMod() then ns.Comm.Send({ t = "DMX", o = g.owner, g = g.id }, "GUILD") end
    ns.Fire("DUNGEONS")
    return true
end

function D.ModUnavail(name)
    local a = D.avail[name]
    if not a or a.mine or not D.CanRemove() then return false end
    D.avail[name], D.modAvail[name] = nil, a.su or a.u
    if RealMod() then ns.Comm.Send({ t = "DMX", o = name, a = true }, "GUILD") end
    ns.Fire("DUNGEONS")
    return true
end

---------------------------------------------------------------------------------------------------
-- Lists for the tab

-- Open groups: mine first, then ones at my level, then newest.
function D.Groups()
    local list = {}
    local now = GetServerTime()
    for key, g in pairs(D.groups) do
        if g.u > now then g.key = key; list[#list + 1] = g end
    end
    table.sort(list, function(a, b)
        if (a.mine or false) ~= (b.mine or false) then return a.mine or false end
        local am, bm = D.AtMyLevel(a.d), D.AtMyLevel(b.d)
        if am ~= bm then return am end
        return (a.at or 0) > (b.at or 0)
    end)
    return list
end

-- Available guildies: me first, then by how close their dungeons are to my level, then name.
function D.Available()
    local list = {}
    local now = GetServerTime()
    for name, a in pairs(D.avail) do
        if a.u > now then list[#list + 1] = { name = name, a = a } end
    end
    table.sort(list, function(x, y)
        if (x.a.mine or false) ~= (y.a.mine or false) then return x.a.mine or false end
        return x.name < y.name
    end)
    return list
end

function D.CountAtMyLevel()
    local n = 0
    for _, g in ipairs(D.Groups()) do if not g.mine and D.AtMyLevel(g.d) then n = n + 1 end end
    return n
end

---------------------------------------------------------------------------------------------------
-- Receiving

ns.Comm.On("GRP", function(msg, from, channel, isSelf)
    if isSelf then return end
    if type(msg.id) ~= "number" then return end
    local key = from .. ":" .. msg.id
    if msg.x == true then
        if D.groups[key] then D.groups[key] = nil; D.signed[key] = nil; ns.Fire("DUNGEONS") end
        return
    end
    if D.modGone[key] then return end       -- a moderator closed it
    if not D.BY_KEY[msg.d] or not D.ROLES[msg.me] or type(msg.u) ~= "number" then
        ns.Log("dropped: bad group from " .. from)
        return
    end
    -- One open group per leader: a new one replaces the old.
    for k, g in pairs(D.groups) do if g.owner == from and k ~= key then D.groups[k] = nil end end
    local now = GetServerTime()
    local u = math.min(msg.u, now + D.GROUP_TIME)          -- nobody posts for longer than 2 hours
    local isNew = D.groups[key] == nil
    local g = { owner = from, id = msg.id, d = msg.d, me = msg.me,
        nt = Count(msg.nt, 10), nh = Count(msg.nh, 10), nd = Count(msg.nd, 10),
        ht = Count(msg.ht, 10), hh = Count(msg.hh, 10), hd = Count(msg.hd, 10),
        note = Clean(msg.note, MAX_NOTE), u = u, at = D.groups[key] and D.groups[key].at or now }
    -- Open places: sent as w* since 0.35 (n* is kept inside older versions' caps); older ones: n* - h*.
    -- Who's in it: ps since 0.35, else the ones we know of.
    if msg.wt ~= nil or msg.wh ~= nil or msg.wd ~= nil then
        local size = D.Size(msg.d)
        g.wt, g.wh, g.wd = Count(msg.wt, D.WantMax("t", size)), Count(msg.wh, D.WantMax("h", size)), Count(msg.wd, D.WantMax("d", size))
    else
        g.wt, g.wh, g.wd = math.max(0, g.nt - g.ht), math.max(0, g.nh - g.hh), math.max(0, g.nd - g.hd)
    end
    local size = D.Size(msg.d)
    g.ps = math.max(Count(msg.ps, size), math.min(size, g.ht + g.hh + g.hd))
    D.groups[key] = g
    ns.Fire("DUNGEONS")
    if isNew then ns.Fire("GROUP_POSTED", D.groups[key]) end
end)

ns.Comm.On("SIGN", function(msg, from, channel, isSelf)
    if isSelf or channel ~= "WHISPER" then return end
    local g = D.MyGroup()
    if not g or msg.id ~= g.id then return end
    g.apps = g.apps or {}
    if msg.x == true then
        g.apps[from] = nil
    elseif D.ROLES[msg.r] then
        local count = 0
        for _ in pairs(g.apps) do count = count + 1 end
        if count >= 20 and not g.apps[from] then return end
        local isNew = g.apps[from] == nil
        g.apps[from] = { r = msg.r, at = GetServerTime() }
        if isNew then ns.Fire("SIGNED_UP", from, msg.r, g) end
    end
    Changed()
end)

ns.Comm.On("ANS", function(msg, from, channel, isSelf)
    if isSelf or channel ~= "WHISPER" or type(msg.id) ~= "number" then return end
    local key = from .. ":" .. msg.id
    if msg.a == "x" and D.signed[key] then
        D.signed[key] = "x"
        ns.Fire("DUNGEONS")
    end
end)

ns.Comm.On("AVL", function(msg, from, channel, isSelf)
    if isSelf then return end
    if msg.x == true then
        if D.avail[from] then D.avail[from] = nil; ns.Fire("DUNGEONS") end
        return
    end
    local r = RoleSet(msg.r)
    local ds = {}
    if type(msg.ds) == "table" then
        for i = 1, math.min(#msg.ds, MAX_DS) do if D.BY_KEY[msg.ds[i]] then ds[#ds + 1] = msg.ds[i] end end
    end
    if not next(r) or #ds == 0 or type(msg.u) ~= "number" then
        ns.Log("dropped: bad availability from " .. from)
        return
    end
    if D.modAvail[from] and D.modAvail[from] == msg.u then return end   -- the listing a moderator took down
    local now = GetServerTime()
    D.avail[from] = { r = r, ds = ds, u = math.min(msg.u, now + 14400), su = msg.u, note = Clean(msg.note, MAX_NOTE) }
    ns.Fire("DUNGEONS")
end)

-- A Dungeons moderator closed a group or took a listing down. It can be mine: then it ends for me.
ns.Comm.On("DMX", function(msg, from, channel, isSelf)
    if isSelf or channel ~= "GUILD" then return end
    if not ns.Board.CanModerate(from, "dun") then
        ns.Log("dropped: a dungeon removal from " .. from .. ", who doesn't moderate Dungeons")
        return
    end
    local owner = type(msg.o) == "string" and ns.Key(msg.o) or nil
    if not owner or owner == from then return end
    if owner == ns.me then
        local g = D.MyGroup()
        if type(msg.g) == "number" and g and g.id == msg.g then
            Mine().group = nil
            ns.Print(string.format(L.DUN_CLOSED_MINE, from))
        elseif msg.a == true and D.MyAvail() then
            Mine().avail = nil
            ns.Print(string.format(L.DUN_UNLISTED_MINE, from))
        else
            return
        end
        Changed()
        return
    end
    if type(msg.g) == "number" then
        local key = owner .. ":" .. msg.g
        D.modGone[key] = true
        if D.groups[key] then D.groups[key] = nil; D.signed[key] = nil end
    elseif msg.a == true then
        local a = D.avail[owner]
        if a then D.modAvail[owner] = a.su or a.u; D.avail[owner] = nil end
    end
    ns.Fire("DUNGEONS")
end)

---------------------------------------------------------------------------------------------------
-- Upkeep: expiry, owners going offline, guildies logging in, my party changing.

local function Expire()
    local now = GetServerTime()
    local changed = false
    for key, g in pairs(D.groups) do
        local m = ns.Guild.Get(g.owner)
        if not g.mine and (g.u <= now or not m or not m.online) then
            D.groups[key] = nil; D.signed[key] = nil; changed = true
        end
    end
    for name, a in pairs(D.avail) do
        local m = ns.Guild.Get(name)
        if not a.mine and (a.u <= now or not m or not m.online) then D.avail[name] = nil; changed = true end
    end
    -- My own ran out.
    if Mine().group and not D.MyGroup() then changed = true end
    if Mine().avail and not D.MyAvail() then changed = true end
    if changed then Changed() end
end
ns.Listen("ROSTER", function() ns.Safe(Expire) end)

-- A guildie just logged in (their hello asks who has the addon): whisper them my group and availability.
ns.Listen("HI_IN", function(msg, from)
    if msg.ask ~= true or (ns.Sim and ns.Sim.IsFake(from)) then return end
    C_Timer.After(2 + math.random() * 4, function()
        local g = D.MyGroup()
        if g then ns.Comm.Send(GroupMessage(g), "WHISPER", from) end
        local a = D.MyAvail()
        if a then ns.Comm.Send(AvailMessage(a), "WHISPER", from) end
    end)
end)

-- My party changed: applicants who joined count as filled, and the guild hears the new numbers.
function D.Recount()
    local g = D.MyGroup()
    if not g then return end
    -- Roles in it, and the party's size (a friend joining without the addon takes a place too).
    local h = Have(g)
    local now = h.t .. h.h .. h.d .. ":" .. PartySize()
    if g._sig ~= now then g._sig = now; SendGroupSoon(); Changed() end
end
ns.OnEvent("GROUP_ROSTER_UPDATE", D.Recount)

ns.Listen("LOGIN", function()
    -- After our hello: my group and availability from before a /reload go out again.
    C_Timer.After(12, function()
        ns.Safe(function()
            local g, a = D.MyGroup(), D.MyAvail()
            if g then ns.Comm.Send(GroupMessage(g), "GUILD") end
            if a then ns.Comm.Send(AvailMessage(a), "GUILD") end
            Changed()
        end)
    end)
    C_Timer.NewTicker(15, function() ns.Safe(Expire) end)
end)
