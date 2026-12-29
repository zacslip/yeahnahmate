-- Raids: who runs the raid roll (this part), raid posts, sign-ups and the lineup (below, as they're built).
--
-- The raid roll is the clan roll (ClanRoll.lua) with the pseudo clan "RAID": everyone in my group may
-- roll, and it's run by the group's leader or the loot master the leader picked:
--   * the game's master looter (master loot on, C_PartyInfo.GetLootMethod), when the game says who, or
--   * a guildie the leader picked as loot master in the addon:
--       RLM { w }   the leader's pick (w = key, or nil to take it back). GUILD. Only counts from the
--                   reader's current group leader, and only while they still lead.
-- Assistants alone can't (decided 3 Dec: the raid leader, or the loot master they appoint).
local ADDON, ns = ...

local Raids = {}
ns.Raids = Raids

Raids.ROLL = "RAID"              -- the pseudo clan the raid roll runs under in ClanRoll.lua
Raids.picked = nil               -- the loot master my group's leader picked in the addon: { by, who }

local function Yes(v) return ns.Public(v, "boolean") == true end

-- Sim mode: fake guildies who "joined" my group (Sim.Join) count as in it, like Gather.GroupKeys.
local function SimJoined() return ns.Sim and ns.Sim.IsOn() and ns.Sim.Joined and ns.Sim.Joined() or nil end

-- Every unit in my group with its key: { [key] = unit }, me as "player".
function Raids.Units()
    local out = {}
    if ns.me then out[ns.me] = "player" end
    local raid = IsInRaid and IsInRaid()
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    for i = 1, raid and n or math.max(n - 1, 4) do
        local u = (raid and "raid" or "party") .. i
        local k = ns.Guild.UnitMember(u)          -- matched to the roster (a raid's names, 10 Dec)
        if k and not out[k] then out[k] = u end
    end
    for k in pairs(SimJoined() or {}) do out[k] = out[k] or "sim" end
    return out
end

function Raids.InGroup()
    if IsInGroup and IsInGroup() then return true end
    local j = SimJoined()
    return j ~= nil and next(j) ~= nil
end

-- My group's leader (a key), or nil.
function Raids.Leader()
    if not Raids.InGroup() then return nil end
    for k, u in pairs(Raids.Units()) do
        if u ~= "sim" and UnitIsGroupLeader and Yes(UnitIsGroupLeader(u)) then return k end
    end
    return nil
end

-- The game's master looter (a key), or nil: master loot off, or the game won't say.
function Raids.GameLootMaster()
    if not (C_PartyInfo and C_PartyInfo.GetLootMethod) or not Raids.InGroup() then return nil end
    local ok, method, partyIndex, raidIndex = pcall(C_PartyInfo.GetLootMethod)
    if not ok then return nil end
    method, partyIndex, raidIndex = ns.Public(method, "number"), ns.Public(partyIndex, "number"), ns.Public(raidIndex, "number")
    local master = (Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter) or 2
    if method ~= master then return nil end
    if IsInRaid and IsInRaid() then
        if raidIndex and GetRaidRosterInfo then
            local ok2, name = pcall(GetRaidRosterInfo, raidIndex)
            name = ok2 and ns.Public(name, "string")
            local key = name and ns.Key(name)
            if key and not ns.Guild.IsMember(key) then key = ns.Guild.UnitMember("raid" .. raidIndex) or key end
            if key then return key end
        end
        return nil
    end
    if partyIndex == 0 then return ns.me end
    if partyIndex then return (ns.Guild.UnitMember("party" .. partyIndex)) end
    return nil
end

-- The loot master the leader picked in the addon (only while that leader still leads my group).
function Raids.PickedLootMaster()
    local p = Raids.picked
    if not p or p.by ~= Raids.Leader() then return nil end
    return p.who
end

-- May key run the raid roll? Group leader, the game's master looter or the leader's pick; never
-- someone outside my group. Not in a group: nobody.
function Raids.CanRunRoll(key)
    if not key or not Raids.InGroup() then return false end
    if not Raids.Units()[key] then return false end
    return key == Raids.Leader() or key == Raids.GameLootMaster() or key == Raids.PickedLootMaster()
end

-- On this screen (test mode, /ynm dev: the roll stays on this screen unless I really may run it).
function Raids.ICanRunRoll()
    if Raids.CanRunRoll(ns.me) then return true end
    return ns.Board and ns.Board.Testing and ns.Board.Testing() or false
end

-- Who runs it now, for the screen: "leader", "master" (the game's), "picked", or nil.
function Raids.MyRollRole()
    if not Raids.InGroup() then return nil end
    if ns.me == Raids.Leader() then return "leader" end
    if ns.me == Raids.GameLootMaster() then return "master" end
    if ns.me == Raids.PickedLootMaster() then return "picked" end
    return nil
end

-- The pick again, for a guildie who joined the group, logged in or reloaded since (leader only).
local toldPick = {}
local function TellPick(name)
    toldPick[name] = true
    C_Timer.After(3 + math.random() * 3, function()
        local p = Raids.picked
        if p and p.by == ns.me and Raids.Leader() == ns.me and Raids.Units()[name] and not (ns.Sim and ns.Sim.IsFake(name)) then
            ns.Comm.Send({ t = "RLM", w = p.who }, "WHISPER", name)
        end
    end)
end
local function PickKnown()
    toldPick = {}
    for k in pairs(Raids.Units()) do toldPick[k] = true end
end

-- The leader picks (or, with nil, takes back) a loot master. Only my click, only as leader.
function Raids.PickLootMaster(key)
    if ns.me ~= Raids.Leader() then return false end
    if key and not Raids.Units()[key] then return false end
    Raids.picked = key and { by = ns.me, who = key } or nil
    PickKnown()
    ns.Comm.Send({ t = "RLM", w = key }, "GUILD")
    ns.Fire("RAIDS_LOOTMASTER")
    return true
end

ns.Comm.On("RLM", function(msg, from, channel, isSelf)
    if isSelf or (channel ~= "GUILD" and channel ~= "WHISPER") then return end
    if from ~= Raids.Leader() then return end           -- not my group's leader: not for me
    local who = type(msg.w) == "string" and ns.Key(msg.w) or nil
    Raids.picked = who and { by = from, who = who } or nil
    ns.Fire("RAIDS_LOOTMASTER")
end)

-- A new group, or leaving one, forgets the old pick when its leader no longer leads.
ns.OnEvent("GROUP_ROSTER_UPDATE", function()
    if Raids.picked and Raids.picked.by ~= Raids.Leader() then
        Raids.picked = nil
        ns.Fire("RAIDS_LOOTMASTER")
    end
    if Raids.picked and Raids.picked.by == ns.me then
        local units = Raids.Units()
        for k in pairs(toldPick) do if not units[k] then toldPick[k] = nil end end     -- left: told again if they're back
        for k in pairs(units) do
            if not toldPick[k] and ns.Comm.users[k] then TellPick(k) end
        end
    end
end)
ns.Listen("HI_IN", function(msg, from)
    if msg.ask == true and Raids.picked and Raids.picked.by == ns.me and Raids.Units()[from] then TellPick(from) end
end)

-- The pick lives through a /reload, while the same leader still leads my group.
ns.OnEvent("PLAYER_LOGOUT", function()
    if ns.me then
        ns.Dungeons.Mine().picked = Raids.picked and { by = Raids.picked.by, who = Raids.picked.who, out = GetServerTime() } or nil
    end
end)
ns.Listen("LOGIN", function()
    local c = ns.Dungeons.Mine()
    local was = c.picked
    c.picked = nil
    if type(was) ~= "table" or type(was.out) ~= "number" or GetServerTime() - was.out > 300 then return end
    C_Timer.After(5, function()                 -- the group is known by then
        if Raids.picked or type(was.who) ~= "string" or was.by ~= Raids.Leader() then return end
        Raids.picked = { by = was.by, who = was.who }
        PickKnown()
        ns.Fire("RAIDS_LOOTMASTER")
    end)
end)

---------------------------------------------------------------------------------------------------
-- Raid posts. A raid is a Calendar event of kind "r" (decided 3 Dec): Calendar.lua shares it,
-- keeps copies for late log-ins, cancels, moderator removal and the 15-event limit. On top of that:
--   on the event:  rd  the raid (Data/Raids.lua code)
--                  ld  the leader the poster handed it to ("" = the poster leads)
--                  ln  the lineup: who's In (keys, at most 40), lv its version
--   answers:       Sign up = Going (y), Bench = Maybe (m), Take me off = Can't (n), with a role.
--   RLU { o, id, ln, lv }  a new lineup, from the poster or the raid's leader (GUILD). Copies of the
--                          event carry it too, so a late log-in sees it; a newer lv wins.
-- Anyone not picked stays on the bench (decided 2 Dec). There's no lineup lock (3 Dec).

local MAX_IN = 40
local Cal = function() return ns.Calendar end

local function CleanCode(c) return type(c) == "string" and ns.RaidData.BY_CODE[c] and c or nil end

local function CleanList(t)
    if type(t) ~= "table" then return {} end
    local out, seen = {}, {}
    for i = 1, math.min(#t, MAX_IN) do
        local k = type(t[i]) == "string" and ns.Key(t[i]) or nil
        if k and not seen[k] then seen[k] = true; out[#out + 1] = k end
    end
    table.sort(out)
    return out
end

-- The raid's fields into an event message (Calendar.lua calls this for kind "r").
function Raids.Pack(e, m)
    m.rd = e.rd
    m.ld = e.ld or ""
    if e.lv then m.ln, m.lv = e.ln or {}, e.lv end
end

-- The raid's fields from a message or the post form. A field left out keeps what we have.
function Raids.Take(e, src)
    local rd = CleanCode(src.rd)
    if rd then e.rd = rd end
    if src.ld ~= nil then
        e.ld = (type(src.ld) == "string" and src.ld ~= "") and ns.Key(src.ld) or nil
    end
    if type(src.lv) == "number" and src.lv > (e.lv or 0) and not ns.Future(src.lv, true) then
        e.ln, e.lv = CleanList(src.ln), src.lv
    end
end

function Raids.Info(e) return e and ns.RaidData.BY_CODE[e.rd or ""] or nil end
function Raids.Name(e) local r = Raids.Info(e); return r and r.name or (e and e.title) or "?" end
function Raids.Size(e) local r = Raids.Info(e); return r and r.size or MAX_IN end

-- The poster, or the leader they handed it to, runs the lineup and the night.
function Raids.LeaderOf(e) return e and (e.ld or e.owner) or nil end
function Raids.CanLead(e, name)
    name = name or ns.me
    -- A leader named only in a member's copy (ldCopy, Calendar.lua) isn't trusted to lead.
    return e ~= nil and not e.x and (e.owner == name or (e.ld ~= nil and e.ld == name and not e.ldCopy))
end

local function Store() return Cal().Store() end

-- Every raid that's on or still to come, soonest first: { { e, key, at }, ... }.
function Raids.List()
    local out = {}
    local now = GetServerTime()
    for key, e in pairs(Store() or {}) do
        if e.k == "r" and not e.x and type(e.at) == "number" then
            local at = Cal().NextAt(e, now)
            if at >= now - 3 * 3600 then out[#out + 1] = { e = e, key = key, at = at } end
        end
    end
    table.sort(out, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.key < b.key end)
    return out
end

-- Raids that are mine: posted, leading, signed up or benched.
-- Mine: I posted it, lead it, or signed up / benched for it (the Raids list highlights these).
function Raids.IsMine(it)
    local a = Cal().MyAnswer(it.e, it.at)
    return it.e.owner == ns.me or it.e.ld == ns.me or a == "y" or a == "m"
end
function Raids.Mine()
    local out = {}
    for _, it in ipairs(Raids.List()) do
        if Raids.IsMine(it) then out[#out + 1] = it end
    end
    return out
end

-- fields: rd, at (server time), note, w (weekly). Returns the event key, or nil and why (Calendar's).
function Raids.Post(fields, key)
    local r = ns.RaidData.BY_CODE[fields.rd or ""]
    if not r then return nil, "kind" end
    -- No "X is going" pop-ups for a raid: every sign-up would be one, and the Raids tab shows them all
    -- (feedback 3 Dec). Starts muted; the Calendar card's Notify switch still turns them on, and an edit
    -- keeps whatever it's set to.
    local old = key and Store() and Store()[key]
    local mute = (not old) or old.mute
    return Cal().Save(key, { title = r.name, at = fields.at, k = "r", rd = r.code, note = fields.note, w = fields.w,
        mute = mute })
end

function Raids.Cancel(key) return Cal().Cancel(key) end

-- Hand the raid to someone else to lead (nil: I lead it again). Only the poster.
function Raids.HandOver(key, name)
    local e = Store() and Store()[key]
    if not e or e.owner ~= ns.me or e.x then return false end
    e.ld = (name and name ~= ns.me) and name or nil
    return Cal().Resend(key)
end

-- Join: how = "in" (Sign up), "bench" or "off"; role t/h/d.
local HOW = { ["in"] = "y", bench = "m", off = "n" }
function Raids.Join(key, how, role)
    local e = Store() and Store()[key]
    if not e or e.x or not HOW[how] then return false end
    Cal().Answer(key, Cal().NextAt(e), HOW[how], role)
    return true
end

-- A weekly raid's lineup is for the raid that was next when it was made (its version is that time), so last
-- week's doesn't carry over.
local function InSet(e, at)
    local set = {}
    if e.w and e.lv and Cal().NextAt(e, e.lv) ~= (at or Cal().NextAt(e)) then return set end
    for _, k in ipairs(e.ln or {}) do set[k] = true end
    return set
end

-- Everyone who signed up or benched for the next occurrence, with where they are:
-- { { name, a = y/m, r = role, isIn }, ... }: In first, then Signed up, then Bench; names in order.
function Raids.People(e, at)
    at = at or Cal().NextAt(e)
    local inSet, out = InSet(e, at), {}
    for name, a in pairs(e.rs or {}) do
        if a.at == at and (a.a == "y" or a.a == "m") then
            out[#out + 1] = { name = name, a = a.a, r = a.r, isIn = inSet[name] or false }
        end
    end
    local rank = function(p) return p.isIn and 1 or (p.a == "y" and 2 or 3) end
    table.sort(out, function(x, y)
        if rank(x) ~= rank(y) then return rank(x) < rank(y) end
        return x.name < y.name
    end)
    return out
end

-- Where someone stands: "in", "signed" (signed up, not picked yet), "bench", or nil (not on it).
function Raids.StatusOf(e, name, at)
    at = at or Cal().NextAt(e)
    local a = e.rs and e.rs[name]
    if not a or a.at ~= at or (a.a ~= "y" and a.a ~= "m") then return nil end
    if InSet(e, at)[name] then return "in" end
    return a.a == "y" and "signed" or "bench"
end

-- The lineup's counts: total In, and In by role.
function Raids.Counts(e, at)
    local c = { total = 0, t = 0, h = 0, d = 0, signed = 0, bench = 0 }
    for _, p in ipairs(Raids.People(e, at)) do
        if p.isIn then
            c.total = c.total + 1
            if p.r and c[p.r] then c[p.r] = c[p.r] + 1 end
        elseif p.a == "y" then c.signed = c.signed + 1
        else c.bench = c.bench + 1 end
    end
    return c
end

-- Put someone In, or take them out (back on the bench). The poster or leader only.
function Raids.SetIn(key, name, on)
    local e = Store() and Store()[key]
    if not e or not Raids.CanLead(e) or type(name) ~= "string" then return false end
    local set = InSet(e)
    if (set[name] or false) == (on and true or false) then return false end
    local list = {}
    for k in pairs(set) do list[#list + 1] = k end
    if on and #list >= MAX_IN then return false end
    set[name] = on and true or nil
    list = {}
    for k in pairs(set) do list[#list + 1] = k end
    e.ln = CleanList(list)
    e.lv = math.max(GetServerTime(), (e.lv or 0) + 1)
    ns.Comm.Send({ t = "RLU", o = e.owner, id = e.id, ln = e.ln, lv = e.lv }, "GUILD")
    ns.Fire("CALENDAR")
    return true
end

ns.Comm.On("RLU", function(msg, from, channel, isSelf)
    if isSelf or (channel ~= "GUILD" and channel ~= "WHISPER") then return end
    local owner = type(msg.o) == "string" and ns.Key(msg.o) or nil
    local e = owner and type(msg.id) == "number" and Store() and Store()[owner .. ":" .. msg.id]
    if not e or e.x or e.k ~= "r" then return end
    if from ~= e.owner and (from ~= e.ld or e.ldCopy) then
        ns.Log("dropped: a raid lineup from " .. from .. ", who doesn't lead that raid")
        return
    end
    if type(msg.lv) ~= "number" or msg.lv <= (e.lv or 0) or ns.Future(msg.lv, false) then return end
    e.ln, e.lv = CleanList(msg.ln), msg.lv
    ns.Fire("CALENDAR")
end)

-- A guildie who logs in (the poster too) hears the lineups of raids I lead for someone else: the poster's
-- own copy can be older than my last change.
ns.Listen("HI_IN", function(msg, from)
    if msg.ask ~= true or (ns.Sim and ns.Sim.IsFake(from)) then return end
    C_Timer.After(9 + math.random() * 4, function()
        for _, it in ipairs(Raids.List()) do
            local e = it.e
            if e.ld == ns.me and e.owner ~= ns.me and not e.ldCopy and e.lv then
                ns.Comm.Send({ t = "RLU", o = e.owner, id = e.id, ln = e.ln or {}, lv = e.lv }, "WHISPER", from, "BULK")
            end
        end
    end)
end)

---------------------------------------------------------------------------------------------------
-- Loot history: every raid roll's winner, shared with the guild.
--   RLH { id, i, m, w, n, z }   a raid roll I ran was won: item (link or name), message, winner, roll,
--                               zone. Sent once when it closes (an addon message, not chat). GUILD.
--   RLX { id }                  I take one of mine out (a mistake). Only counts from whoever ran it.
-- Kept per guild, newest last, at most LOOT_MAX. Guildies who were offline miss it (Phase 1).
Raids.LOOT_MAX = 300
local ITEM_MAX, MSG_MAX = 255, 40

function Raids.Loot()
    local g = ns.GuildData()
    if not g then return {} end
    if type(g.raidLoot) ~= "table" then g.raidLoot = {} end
    return g.raidLoot
end

local function FindLoot(by, id)
    for i, e in ipairs(Raids.Loot()) do if e.by == by and e.id == id then return i, e end end
end

local function AddLoot(e)
    local list = Raids.Loot()
    if FindLoot(e.by, e.id) then return false end
    list[#list + 1] = e
    table.sort(list, function(a, b) return (a.at or 0) < (b.at or 0) end)
    while #list > Raids.LOOT_MAX do table.remove(list, 1) end
    ns.Fire("RAIDS_LOOT")
    return true
end

local function Zone()
    return ns.Public(GetRealZoneText and GetRealZoneText(), "string") or ""
end

-- A raid roll of mine closed with a winner: keep it and tell the guild (only if I really ran it).
function Raids.RecordLoot(r)
    if not r or not ns.ClanRoll.IsRaid(r.race) or r.follower or r.by ~= ns.me or r.cancelled or not r.winner then return false end
    local e = { id = r.id, at = GetServerTime(), by = ns.me, item = r.item, msg = r.msg ~= "" and r.msg or nil,
        winner = r.winner, roll = r.winRoll, zone = Zone() }
    if not AddLoot(e) then return false end
    if Raids.CanRunRoll(ns.me) then
        ns.Comm.Send({ t = "RLH", id = e.id, i = e.item, m = e.msg, w = e.winner, n = e.roll, z = e.zone }, "GUILD")
    else
        ns.Log("(dev) raid loot kept on this screen")
    end
    return true
end
ns.Listen("CLANROLL_OVER", function(r) Raids.RecordLoot(r) end)

-- Take one of mine out (a winner recorded by mistake).
function Raids.RemoveLoot(id)
    local i = FindLoot(ns.me, id)
    if not i then return false end
    table.remove(Raids.Loot(), i)
    ns.Comm.Send({ t = "RLX", id = id }, "GUILD")
    ns.Fire("RAIDS_LOOT")
    return true
end

ns.Comm.On("RLH", function(msg, from, channel, isSelf)
    if isSelf or channel ~= "GUILD" or not ns.Guild.IsMember(from) then return end
    if type(msg.id) ~= "string" or #msg.id > 40 then return end
    local w = type(msg.w) == "string" and ns.Key(msg.w) or nil
    if not w then return end
    AddLoot({ id = msg.id, at = GetServerTime(), by = from, item = ns.ClanRoll.Item(type(msg.i) == "string" and msg.i:sub(1, ITEM_MAX) or nil),
        msg = type(msg.m) == "string" and ns.ClanRoll.Plain(msg.m, MSG_MAX) or nil, winner = w,
        roll = tonumber(msg.n), zone = type(msg.z) == "string" and ns.ClanRoll.Plain(msg.z, 40) or nil })
end)

ns.Comm.On("RLX", function(msg, from, channel, isSelf)
    if isSelf or channel ~= "GUILD" or type(msg.id) ~= "string" then return end
    local i = FindLoot(from, msg.id)
    if i then table.remove(Raids.Loot(), i); ns.Fire("RAIDS_LOOT") end
end)

---------------------------------------------------------------------------------------------------
-- Ready for the raid: the Drakefire Amulet (Onyxia) and raid lockouts, each addon about its own
-- character, shown on sign-ups and the lineup.
--   RST { am, lk }   my status, GUILD: am = 1/0 (the amulet, in the bags or worn), lk = { [raid code]
--                    = { k = bosses down, n = bosses, r = reset (server time) } } for the raids I'm saved
--                    to. Sent when it changes (at most every STATUS_GAP s), only while I'm signed up for
--                    a raid to come (posted in the addon, or a Discord raid I'm listed in: a team or Not
--                    placed). My hello carries it too (rst), so guildies who log in later see it.
-- Kept per guild (raidStatus), by sender. A lockout past its reset time is ignored.
Raids.AMULET = 16309
Raids.STATUS_GAP = 30

function Raids.Statuses()
    local g = ns.GuildData()
    if not g then return {} end
    if type(g.raidStatus) ~= "table" then g.raidStatus = {} end
    return g.raidStatus
end

-- My own status now.
function Raids.MyStatus()
    local st = { am = 0, lk = {} }
    local count = (C_Item and C_Item.GetItemCount) or GetItemCount
    if count then
        local ok, n = pcall(count, Raids.AMULET)
        n = ok and ns.Public(n, "number") or 0
        st.am = n > 0 and 1 or 0
    end
    local num = GetNumSavedInstances and select(2, pcall(GetNumSavedInstances))
    num = ns.Public(num, "number") or 0
    local now = GetServerTime()
    for i = 1, num do
        local ok, name, _, reset, _, locked, _, _, isRaid, _, _, numEnc, progress = pcall(GetSavedInstanceInfo, i)
        name, reset = ok and ns.Public(name, "string"), ok and ns.Public(reset, "number")
        local code = name and ns.RaidNight and ns.RaidNight.CodeFor(name)
        if code and ns.Public(locked, "boolean") and ns.Public(isRaid, "boolean") ~= false and reset and reset > 0 then
            st.lk[code] = { k = ns.Public(progress, "number") or 0, n = ns.Public(numEnc, "number") or 0, r = now + reset }
            if ns.RaidNight.NoteBossTotal then ns.RaidNight.NoteBossTotal(code, st.lk[code].n) end
        end
    end
    return st
end

local function SameStatus(a, b)
    if not a or not b or a.am ~= b.am then return false end
    for code, x in pairs(a.lk or {}) do
        local y = b.lk and b.lk[code]
        if not y or y.k ~= x.k or y.n ~= x.n then return false end
    end
    for code in pairs(b.lk or {}) do if not (a.lk and a.lk[code]) then return false end end
    return true
end

-- Am I signed up (or benched, or In) for a raid to come? Discord raids count when I'm listed in one.
function Raids.SignedUpAny()
    for _, it in ipairs(Raids.List()) do
        if Raids.StatusOf(it.e, ns.me, it.at) then return true end
    end
    local T = ns.RaidTeams
    if T and T.On() then
        local now = GetServerTime()
        for _, r in ipairs(T.Raids()) do
            if r.start + 3 * 3600 >= now and T.Listed(r) then return true end
        end
    end
    return false
end
-- Discord raids arriving (or my link changing) can make me listed: send my status then.
local pendingSendSoon = false
ns.Listen("RAID_TEAMS", function()
    if not pendingSendSoon then
        pendingSendSoon = true
        C_Timer.After(5, function() pendingSendSoon = false; ns.Safe(Raids.SendStatus) end)
    end
end)

local function Clean(st)
    if type(st) ~= "table" then return nil end
    local out = { am = st.am == 1 and 1 or 0, lk = {}, t = GetServerTime() }
    if type(st.lk) == "table" then
        for code, x in pairs(st.lk) do
            if ns.RaidData.BY_CODE[code] and type(x) == "table" then
                local k, n, r = tonumber(x.k), tonumber(x.n), tonumber(x.r)
                if k and n and r and k >= 0 and n >= k and n <= 40 and r > 0 then
                    out.lk[code] = { k = math.floor(k), n = math.floor(n), r = r }
                end
            end
        end
    end
    return out
end

-- A guildie's lockout tells how many bosses the raid has (Stats shows "kills / bosses").
function Raids.NoteTotals(st)
    if not (ns.RaidNight and ns.RaidNight.NoteBossTotal) then return end
    for code, x in pairs(st.lk or {}) do ns.RaidNight.NoteBossTotal(code, x.n) end
end

local lastSent, lastAt, pendingSend = nil, 0, false
-- Send my status if it changed (or force), throttled, only while I'm signed up for a raid.
function Raids.SendStatus(force)
    local mine = Raids.MyStatus()
    Raids.Statuses()[ns.me] = Clean(mine)
    if not Raids.SignedUpAny() then return false end
    if not force and SameStatus(mine, lastSent) then return false end
    local wait = Raids.STATUS_GAP - (GetTime() - lastAt)
    if wait > 0 then
        if not pendingSend then
            pendingSend = true
            C_Timer.After(wait, function() pendingSend = false; ns.Safe(Raids.SendStatus, force) end)
        end
        return false
    end
    lastSent, lastAt = mine, GetTime()
    ns.Comm.Send({ t = "RST", am = mine.am, lk = mine.lk }, "GUILD")
    ns.Fire("RAIDS_STATUS")
    return true
end

ns.Comm.On("RST", function(msg, from, channel, isSelf)
    if isSelf or channel ~= "GUILD" or not ns.Guild.IsMember(from) then return end
    local st = Clean(msg)
    if st then Raids.Statuses()[from] = st; Raids.NoteTotals(st); ns.Fire("RAIDS_STATUS") end
end)

ns.Listen("HI_OUT", function(msg)
    if Raids.SignedUpAny() then
        local mine = Raids.MyStatus()
        msg.rst = { am = mine.am, lk = mine.lk }
    end
end)
ns.Listen("HI_IN", function(msg, from)
    if ns.Sim and ns.Sim.IsFake(from) then return end
    local st = Clean(msg.rst)
    if st then Raids.Statuses()[from] = st; Raids.NoteTotals(st); ns.Fire("RAIDS_STATUS") end
end)

-- What I know of a guildie: has = amulet true/false/nil (unknown), lock = { k, n, r } for this raid or nil.
function Raids.StatusFor(name, code)
    local st = Raids.Statuses()[name]
    if name == ns.me then st = Clean(Raids.MyStatus()) end
    if not st then return nil end
    local lock = code and st.lk and st.lk[code]
    if lock and lock.r <= GetServerTime() then lock = nil end
    return { has = st.am == 1, lock = lock }
end

-- Sign up / bench sends my status straight after (the leader sees it with my answer).
ns.Listen("CALENDAR", function()
    if not pendingSend and Raids.SignedUpAny() and not SameStatus(Raids.MyStatus(), lastSent) then
        C_Timer.After(2, function() ns.Safe(Raids.SendStatus) end)
    end
end)
for _, ev in ipairs({ "BAG_UPDATE_DELAYED", "UPDATE_INSTANCE_INFO", "PLAYER_EQUIPMENT_CHANGED" }) do
    pcall(ns.OnEvent, ev, function() ns.Safe(Raids.SendStatus) end)
end
ns.Listen("LOGIN", function()
    if RequestRaidInfo then pcall(RequestRaidInfo) end
end)

-- Dev only: the CurseForge build leaves this out (BigWigs packager's do-not-package markers).
--@do-not-package@
local function Fakes(n)
    local out = {}
    for _, m in ipairs(ns.Guild.list or {}) do
        if m.sim and m.online and #out < n then out[#out + 1] = m.name end
    end
    return out
end
local function NeedSim()
    if ns.Sim and ns.Sim.IsOn() then return true end
    ns.Print("(dev) This needs fake guildies: /ynm dev sim on")
    return false
end

-- /ynm dev raidfakes   fake guildies sign up (and some bench) for my next raid, with roles.
ns.devCommands.raidfakes = function()
    if not NeedSim() then return end
    -- The raid open on the Raids tab, else my soonest one.
    local mine
    local open = ns.UI and ns.UI.raidsPage and ns.UI.raidsPage.sel
    for _, it in ipairs(Raids.List()) do if it.key == open then mine = it end end
    if not mine then
        for _, it in ipairs(Raids.List()) do if it.e.owner == ns.me and not mine then mine = it end end
    end
    if not mine then ns.Print("(dev) Post a raid first (Raids > Post a raid), or open one on the Raids tab.") return end
    local roles = { "t", "h", "h", "d", "d", "d", "d", "d", "t", "d", "h", "d" }
    local now = GetServerTime()
    mine.e.rs = mine.e.rs or {}
    for i, name in ipairs(Fakes(12)) do
        mine.e.rs[name] = { a = (i % 4 == 0) and "m" or "y", r = roles[i], at = mine.at, v = now + i }
    end
    -- Their amulets and lockouts (this screen only): most have the amulet, a few are saved, one unknown.
    local st = Raids.Statuses()
    for i, name in ipairs(Fakes(12)) do
        if i % 6 ~= 0 then
            local lk = {}
            if i % 5 == 0 then        -- a believable lockout for this raid (Onyxia's Lair has one boss)
                local n = ({ on = 1, bd = 8, hy = 12 })[mine.e.rd] or 8
                lk[mine.e.rd] = { k = math.max(1, math.floor(n / 2)), n = n, r = now + 3 * 86400 }
            end
            st[name] = { am = (i % 4 == 3) and 0 or 1, lk = lk, t = now }
        else
            st[name] = nil
        end
    end
    ns.Fire("CALENDAR")
    ns.Print("(dev) " .. #Fakes(12) .. " fake guildies signed up (every 4th on the bench) for " .. Raids.Name(mine.e) .. ", "
        .. date("%a %d %b %H:%M", mine.at) .. ", with amulets and lockouts. Nothing was sent.")
end

-- /ynm dev raidgroup   fake guildies "join" my group (for the Raid roll view and fake rolls).
ns.devCommands.raidgroup = function()
    if not NeedSim() then return end
    local list = Fakes(6)
    for _, name in ipairs(list) do ns.Sim.Join(name) end
    ns.Fire("RAIDS_LOOTMASTER")
    ns.Print("(dev) " .. #list .. " fake guildies joined your group. To start a roll alone, tick Test editor (/ynmdev, Fakes page).")
end

-- /ynm dev raidrolls   the fake group members /roll for my open raid roll over a few seconds (one twice).
ns.devCommands.raidrolls = function()
    local r = ns.ClanRoll.cur
    if not (r and r.open and ns.ClanRoll.IsRaid(r.race)) then ns.Print("(dev) Start a raid roll first (Raids > Raid roll > Start roll).") return end
    local names = {}
    for k in pairs(SimJoined() or {}) do names[#names + 1] = k end
    if #names == 0 then ns.Print("(dev) No fake group: /ynm dev raidgroup first.") return end
    local fmt = ns.Public(RANDOM_ROLL_RESULT, "string") or "%s rolls %d (%d-%d)"
    for i, n in ipairs(names) do
        C_Timer.After(0.7 * i, function() ns.Safe(ns.ClanRoll.OnRollLine, string.format(fmt, n, math.random(1, 100), 1, 100)) end)
    end
    C_Timer.After(0.7 * (#names + 1), function() ns.Safe(ns.ClanRoll.OnRollLine, string.format(fmt, names[1], 100, 1, 100)) end)
    ns.Print("(dev) " .. #names .. " fake group members are rolling (the first one rolls twice: left out).")
end

-- /ynm dev raidlock on|off   pretend a boss fight: chat and addon messages "locked" (Comm.devLock).
ns.devCommands.raidlock = function(arg)
    ns.Comm.devLock = arg == "on" or nil
    ns.Fire("RAIDS_LOOTMASTER")
    ns.Print("(dev) Pretend boss fight " .. (ns.Comm.devLock and "ON: Start roll greys out, addon messages wait." or "OFF: held messages go now."))
end

-- /ynm dev raidloot   a few fake loot winners in the Loot list (this screen only).
ns.devCommands.raidloot = function()
    if not NeedSim() then return end
    -- Three real item links (icon + rarity colour) and one typed name the game may not know (question mark).
    local items = {}
    for _, id in ipairs({ 17078, 18205, 17068 }) do
        local ok, v = pcall(function() return C_Item.GetItemNameByID(id) end)
        local nm = ok and ns.Public(v, "string") or ("Item " .. id)
        items[#items + 1] = "|cffffffff|Hitem:" .. id .. "::::::::::::::::|h[" .. nm .. "]|h|r"
    end
    items[#items + 1] = "Made-up typed item"
    local names = Fakes(4)
    if #names == 0 then ns.Print("(dev) No fake guildies online.") return end
    for i, item in ipairs(items) do
        local w = names[(i - 1) % #names + 1]
        AddLoot({ id = "dev-" .. GetServerTime() .. "-" .. i, at = GetServerTime() - i * 300, by = names[1], item = item,
            msg = i % 2 == 0 and "OS" or "MS", winner = w, roll = math.random(50, 100), zone = "Onyxia's Lair" })
    end
    ns.Print("(dev) Four fake loot winners added to Raids > Loot (this screen only).")
end

-- /ynm dev raidclear   every fake thing the buttons above made goes: fake sign-ups and lineup picks on my
-- raids, the fake group (and a fake loot master pick), loot won by or run by fakes (and Fake loot), and
-- raid roll history with fakes in it. Real guildies' sign-ups, loot and rolls stay.
ns.devCommands.raidclear = function()
    local Sim = ns.Sim
    local function Fake(name) return type(name) == "string" and (Sim and Sim.IsFake(name)) or false end
    local n = { rs = 0, ln = 0, loot = 0, rolls = 0, group = 0 }
    for _, e in pairs(Store() or {}) do
        if e.k == "r" and (e.owner == ns.me or e.ld == ns.me) then
            for name in pairs(e.rs or {}) do
                if Fake(name) then e.rs[name] = nil; n.rs = n.rs + 1 end
            end
            if type(e.ln) == "table" then
                local keep = {}
                for _, name in ipairs(e.ln) do if Fake(name) then n.ln = n.ln + 1 else keep[#keep + 1] = name end end
                if #keep ~= #e.ln then e.ln = keep; e.lv = math.max(GetServerTime(), (e.lv or 0) + 1) end
            end
        end
    end
    local loot = Raids.Loot()
    for i = #loot, 1, -1 do
        local l = loot[i]
        if Fake(l.winner) or Fake(l.by) or (type(l.id) == "string" and l.id:sub(1, 4) == "dev-") then
            table.remove(loot, i); n.loot = n.loot + 1
        end
    end
    local h = ns.ClanRoll.History()
    for i = #h, 1, -1 do
        local r = h[i]
        local fake = Fake(r.winner) or Fake(r.by)
        for _, x in ipairs(r.results or {}) do if Fake(x[1]) then fake = true end end
        if ns.ClanRoll.IsRaid(r.race) and fake then table.remove(h, i); n.rolls = n.rolls + 1 end
    end
    local cur = ns.ClanRoll.cur
    if cur and ns.ClanRoll.IsRaid(cur.race) and not cur.open then ns.ClanRoll.cur = nil end
    for name in pairs(SimJoined() or {}) do Sim.Leave(name); n.group = n.group + 1 end
    if Raids.picked and Fake(Raids.picked.who) then Raids.picked = nil end
    n.nights = ns.RaidNight and ns.RaidNight.ClearDev and ns.RaidNight.ClearDev() or 0
    for name in pairs(Raids.Statuses()) do if Fake(name) then Raids.Statuses()[name] = nil end end
    ns.Fire("CALENDAR"); ns.Fire("RAIDS_LOOT"); ns.Fire("RAIDS_LOOTMASTER")
    if ns.UI and ns.UI.Dirty then ns.UI.Dirty() end
    ns.Print(string.format("(dev) Fakes cleared: %d sign-ups, %d lineup picks, %d loot, %d raid rolls, %d left your group, %d raid records.",
        n.rs, n.ln, n.loot, n.rolls, n.group, n.nights))
end
--@end-do-not-package@
