-- The Raids tab's early look (0.31.0, Zacslip 6 Dec): the tab ships before raids go live, filled with
-- example data so guildies can see how it works and give feedback on Discord.
--
-- Display only: the example raids, loot, raid records and "my" numbers are made here, in memory, the
-- first time the tab is drawn. They are never saved and never sent. Recording, sync, the Calendar and
-- the saved data all work as normal underneath (real raids from 9 Dec are still recorded, and show
-- once the early look is switched off).
--
-- To switch it off: RaidPreview.ON = false (the release after this one). The rest of the addon asks
-- RaidPreview.On() in a few places: UI/Raids.lua (example raids and loot, Post and Raid roll off, the
-- warning box, the You mark), UI/Calendar.lua (its Raid button), RaidStats.lua (Stats and You read
-- the examples).
local ADDON, ns = ...
local L = ns.L

local P = {}
ns.RaidPreview = P

-- Tests load the addon with ns.raidPreview = false (tests/wow_stub.lua) unless they test this.
P.ON = ns.raidPreview == true          -- off since 8 Dec (Zacslip: too confusing beside real changes)
function P.On() return P.ON == true end

local DAY = 86400
local function Now() return GetServerTime() end

---------------------------------------------------------------------------------------------------
-- Generators (shared with the dev console's Fake history / Fake old kills, RaidNight.lua)

-- 8 weeks of raid records for the three raids, with my own record of each.
-- nights / mine: tables to fill (keyed like the saved ones). fakes: { { name, class } }. dev: mark
-- them as dev records (the dev console's; the early look's aren't saved, so they don't need it).
-- Returns how many raids it made.
-- Every player's meter row on one fake pull (the stats pages' names, 12 Dec): healers heal, the rest hit.
local function FakeRows(n, secs)
    local rows = {}
    for i, name in ipairs(n.m) do
        local heals = n.ro[i] == "h"
        rows[#rows + 1] = { name = name, class = n.c[i],
            dd = secs * (heals and math.random(20, 80) or math.random(250, 520)),
            hd = secs * (heals and math.random(250, 450) or math.random(0, 12)),
            td = secs * (n.ro[i] == "t" and math.random(600, 900) or math.random(40, 160)),
            dn = (math.random() < 0.08) and 1 or 0 }
    end
    return ns.RaidNight.EncodeRows(n, rows)
end

function P.MakeHistory(nights, mine, fakes, dev)
    local now, made = Now(), 0
    local tag = dev and "dev" or "ex"
    for w = 0, 7 do
        for _, code in ipairs({ "bd", "hy", "on" }) do
            local r = ns.RaidData.BY_CODE[code]
            local at = now - w * 7 * DAY - ({ bd = 1, hy = 3, on = 5 })[code] * DAY
            local myClass = select(2, UnitClass("player")) or "SHAMAN"
            local n = { k = tag .. ":" .. code .. ":" .. w, r = code, at = at, lt = at, by = ns.me, m = { ns.me }, c = { myClass },
                ro = { "h" }, x = {}, e = {}, l = {}, g = math.random(50, 400) * 10000, nv = at, dev = dev or nil,
                p = tag .. "-post", pa = at - math.random(-10, 25) * 60, pi = r.size, ps = r.size + math.random(0, 6) }
            local me = { r = code, at = at, dev = dev or nil, p = {}, l = {} }
            mine[n.k] = me
            for i = 1, math.min(r.size, #fakes) - 1 do
                local f = fakes[(i + w * 3) % #fakes + 1]
                local dupe = false
                for _, k in ipairs(n.m) do if k == f.name then dupe = true end end
                if not dupe and math.random() < 0.85 then
                    n.m[#n.m + 1] = f.name; n.c[#n.m] = f.class or "WARRIOR"; n.ro[#n.m] = ({ "t", "h", "d", "d" })[math.random(4)]
                end
            end
            local t = at
            local bosses = ({ bd = 8, hy = 13, on = 1 })[code]
            local reached = math.min(bosses, math.random(math.max(1, bosses - 3), bosses))
            for b = 1, reached do
                local bossName = code == "on" and "Onyxia" or (dev and ("Fake boss " .. b) or string.format(L.RAIDS_PREVIEW_BOSS, b))
                t = t + math.random(300, 900)
                for _ = 1, (math.random() < 0.3) and 1 or 0 do
                    local ws = math.random(40, 150)
                    n.e[#n.e + 1] = { i = 90000 + b, n = bossName, s = t, f = t + ws, o = 0, md = ws,
                        dd = ws * #n.m * 300, hd = ws * #n.m * 90, td = ws * #n.m * 150, dn = math.random(2, #n.m) }
                    n.e[#n.e].pm = FakeRows(n, ws)
                    me.p[#me.p + 1] = { i = 90000 + b, n = bossName, o = 0, s = t, f = t + ws, dd = ws * math.random(200, 400),
                        hd = ws * math.random(20, 60), td = ws * math.random(100, 300), dead = math.random(0, 1) }
                    t = t + 400
                end
                local secs = math.random(70, 300)
                local k
                if math.random() < 0.3 then k = {}; for i = 1, #n.m - 1 do k[i] = i end end
                -- The meter by class: each class's players and their damage / healing.
                local per, cm = {}, {}
                for _, cls in ipairs(n.c) do per[cls] = (per[cls] or 0) + 1 end
                for cls, np in pairs(per) do
                    local heals = cls == "PRIEST" or cls == "DRUID" or cls == "PALADIN" or cls == "SHAMAN"
                    cm[#cm + 1] = { cls, np, secs * np * math.random(heals and 80 or 300, heals and 200 or 500),
                        heals and secs * np * math.random(250, 450) or secs * np * math.random(0, 10) }
                end
                n.e[#n.e + 1] = { i = 90000 + b, n = bossName, s = t, f = t + secs, o = 1, k = k, md = secs,
                    dd = secs * #n.m * math.random(250, 450), hd = secs * #n.m * math.random(60, 120),
                    td = secs * #n.m * math.random(80, 160), dn = math.random(0, 3), cm = cm }
                n.e[#n.e].pm = FakeRows(n, secs)
                -- My numbers get better week by week (with some noise), so the boss graphs show a trend.
                local better = 1 + (7 - w) * 0.06
                me.p[#me.p + 1] = { i = 90000 + b, n = bossName, o = 1, s = t, f = t + secs,
                    dd = math.floor(secs * 300 * better * (0.85 + math.random() * 0.3)),
                    hd = math.floor(secs * 120 * better * (0.7 + math.random() * 0.6)),
                    td = math.floor(secs * 150 / better * (0.8 + math.random() * 0.4)), dead = (math.random() < 0.15) and 1 or 0 }
                local mp = me.p[#me.p]
                mp.gd, mp.gh = math.max(mp.dd, n.e[#n.e].dd), math.max(mp.hd, n.e[#n.e].hd)
                mp.ab, mp.ic, mp.dp = math.floor(secs * math.random(0, 40)), math.random(0, 6), math.random(0, 4)
                mp.av = math.floor(secs * math.random(5, 40) / better)
                if mp.dead > 0 then mp.dt = math.random(10, secs - 5) end
                t = t + secs
                for _ = 1, math.random(1, 3) do
                    local item, q = 17000 + math.random(1, 200), math.random(3, 4)
                    local who = math.random(#n.c)
                    n.l[#n.l + 1] = { i = item, e = #n.e, c = n.c[who], q = q }
                    if who == 1 then me.l[#me.l + 1] = { i = item, q = q, b = bossName } end
                end
            end
            n.lt = t
            nights[n.k] = n
            made = made + 1
        end
    end
    return made
end

-- Kills older than the full records (27-52 weeks ago) into a kept history (boss key -> kills), so the
-- You page's boss graphs and All time reach further back. Returns how many.
function P.MakeOldKills(hist, dev)
    local now, made = Now(), 0
    for w = 27, 52 do
        for _, code in ipairs({ "bd", "hy", "on" }) do
            local bosses = ({ bd = 8, hy = 13, on = 1 })[code]
            local at = now - w * 7 * DAY - ({ bd = 1, hy = 3, on = 5 })[code] * DAY
            for b = 1, bosses do
                local key = code .. ":" .. (90000 + b)
                local list = hist[key] or {}
                hist[key] = list
                local secs = math.random(90, 360)
                local worse = 1 - (w - 26) * 0.012
                list[#list + 1] = { at = at + b * 600, secs = secs, dd = math.floor(secs * 260 * worse * (0.85 + math.random() * 0.3)),
                    hd = math.floor(secs * 100 * worse), td = math.floor(secs * 170), dead = (math.random() < 0.2) and 1 or 0,
                    n = code == "on" and "Onyxia" or (dev and ("Fake boss " .. b) or string.format(L.RAIDS_PREVIEW_BOSS, b)),
                    dev = dev or nil, w = math.random(0, 2),
                    gd = secs * 260 * 20, gh = secs * 100 * 20, ic = math.random(0, 5), dp = math.random(0, 3),
                    ab = math.floor(secs * math.random(0, 30)), av = math.floor(secs * math.random(10, 45)) }
                if list[#list].dead > 0 then list[#list].dt = math.random(10, secs - 5) end
                made = made + 1
            end
        end
    end
    for _, list in pairs(hist) do table.sort(list, function(a, b) return a.at < b.at end) end
    return made
end

---------------------------------------------------------------------------------------------------
-- The early look's example data (made once, in memory)

local data

-- An evening some days from now, in server time (7:30 pm local).
local function Evening(days, hour, minute)
    local t = date("*t", Now() + days * DAY)
    t.hour, t.min, t.sec = hour or 19, minute or 30, 0
    local ok, at = pcall(time, t)
    return (ok and type(at) == "number") and at or (Now() + days * DAY)
end

-- Example posted raids, the Calendar's raid event shape (Raids.lua reads them unchanged).
local function MakeRaids(people)
    local out = {}
    local roles = { "t", "h", "d", "d", "h", "d", "t", "d", "d", "h", "d", "d", "d", "t" }
    local plan = {
        { rd = "bd", days = 1, owner = 1, signed = 11, inN = 8, me = "y" },
        { rd = "hy", days = 3, owner = 2, signed = 14, inN = 10, w = true },
        { rd = "on", days = 5, owner = 6, signed = 12, inN = 0 },
        { rd = "bd", days = 8, owner = 4, signed = 5, inN = 0, w = true },
    }
    local now = Now()
    for i, x in ipairs(plan) do
        local at = Evening(x.days, i == 3 and 20 or 19, i == 3 and 0 or 30)
        local e = { k = "r", rd = x.rd, at = at, owner = people[x.owner].name, note = L.RAIDS_PREVIEW_NOTE,
            w = x.w or nil, rs = {}, ln = {}, preview = true }
        for j = 1, math.min(x.signed, #people) do
            local who = people[(j + i * 2) % #people + 1].name
            e.rs[who] = { a = (j % 5 == 0) and "m" or "y", r = roles[(j - 1) % #roles + 1], at = at, v = now - j }
            if j <= x.inN and j % 5 ~= 0 then e.ln[#e.ln + 1] = who end
        end
        if x.me and ns.me then e.rs[ns.me] = { a = x.me, r = "h", at = at, v = now } end
        out[#out + 1] = { e = e, key = "preview:" .. i, at = at }
    end
    return out
end

-- Example raid roll winners for the Loot list (Raids.Loot's shape).
local function MakeLoot(people)
    local out = {}
    local ids = { 17078, 18205, 17068, 16914, 16922, 17064, 16900, 18814, 16865, 17105 }
    local zones = { ns.RaidData.BY_CODE.bd and ns.RaidData.BY_CODE.bd.name, ns.RaidData.BY_CODE.hy and ns.RaidData.BY_CODE.hy.name,
        ns.RaidData.BY_CODE.on and ns.RaidData.BY_CODE.on.name }
    local now = Now()
    for i, id in ipairs(ids) do
        local ok, v = pcall(function() return C_Item.GetItemNameByID(id) end)
        local nm = ok and ns.Public(v, "string") or nil
        local item = nm and ("|cffa335ee|Hitem:" .. id .. "::::::::::::::::|h[" .. nm .. "]|h|r") or ("item:" .. id)
        out[#out + 1] = { id = "preview-" .. i, at = now - i * 2 * DAY - i * 600, by = people[1].name, item = item,
            msg = (i % 3 == 0) and "OS" or "MS", winner = people[(i * 3) % #people + 1].name, roll = 40 + (i * 7) % 60,
            zone = zones[(i - 1) % #zones + 1] or "" }
    end
    table.sort(out, function(a, b) return a.at < b.at end)    -- oldest first, like Raids.Loot()
    return out
end

-- The example data: { raids, loot, nights, mine, hist, totals, mineTotals }, made the first time.
function P.Data()
    if data then return data end
    local people = ns.Sim and ns.Sim.FakePeople and ns.Sim.FakePeople() or {}
    if #people == 0 then people = { { name = "Example Person", class = "WARRIOR" } } end
    data = { nights = {}, mine = {}, hist = {}, totals = {}, mineTotals = {} }
    P.MakeHistory(data.nights, data.mine, people, false)
    P.MakeOldKills(data.hist, false)
    data.raids = MakeRaids(people)
    data.loot = MakeLoot(people)
    return data
end

function P.Raids() return P.Data().raids end
-- An example group for the Raid roll page's group list: the leader first, then the rest by name.
function P.Group()
    local out = {}
    for _, it in ipairs(P.Raids()) do
        if #out == 0 then
            out[1] = it.e.owner
            local rest = {}
            for _, name in ipairs(it.e.ln) do if name ~= it.e.owner then rest[#rest + 1] = name end end
            table.sort(rest)
            for _, name in ipairs(rest) do out[#out + 1] = name end
        end
    end
    return out
end
function P.Loot() return P.Data().loot end
function P.Raid(key)
    for _, it in ipairs(P.Raids()) do if it.key == key then return it.e end end
    return nil
end

-- What the Stats and You pages read while the early look is on (RaidStats.lua): the example records;
-- anything else is the real RaidNight.
P.RN = setmetatable({
    Nights = function() return P.Data().nights end,
    List = function(since, code) return ns.RaidNight.List(since, code, P.Data().nights) end,
    Attendance = function(since) return ns.RaidNight.Attendance(since, P.Data().nights) end,
    Totals = function() return P.Data().totals end,
    Mine = function() return P.Data().mine end,
    MineHist = function() return P.Data().hist end,
    MineTotals = function() return P.Data().mineTotals end,
}, { __index = function(_, k) return ns.RaidNight[k] end })

---------------------------------------------------------------------------------------------------
-- The release pop-up: after logging in, until the Raids tab has been opened (Zacslip: "until they
-- open the raid tab. put a button there to open it"). Nothing is sent.

local waiting = false
local function MaybePopUp()
    if not P.On() or ns.settings.raidPreviewSeen or not IsInGuild() then return end
    if InCombatLockdown() then waiting = true return end
    waiting = false
    ns.Toast.Show(L.RAIDS_PREVIEW_POP_TITLE, L.RAIDS_PREVIEW_POP_TEXT, nil,
        { L.RAIDS_PREVIEW_OPEN, function() ns.UI.Open("raids") end })
end
ns.Listen("LOGIN", function() C_Timer.After(15, function() ns.Safe(MaybePopUp) end) end)
ns.OnEvent("PLAYER_REGEN_ENABLED", function() if waiting then ns.Safe(MaybePopUp) end end)

-- The Raids tab drew (UI/Raids.lua calls this): no more pop-ups.
function P.Seen()
    if P.On() then ns.settings.raidPreviewSeen = true end
end
