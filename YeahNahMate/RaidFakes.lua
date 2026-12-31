-- Dev only: made-up raid records and old kills for the Stats and You pages, for the dev console's Fake
-- history and Fake old kills (RaidNight.lua). The CurseForge build leaves all of it out.
local ADDON, ns = ...

--@do-not-package@
local P = {}
ns.RaidFakes = P

local DAY = 86400
local function Now() return GetServerTime() end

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

-- 8 weeks of raid records for the three raids, with my own record of each. nights, mine: tables to fill
-- (keyed like the saved ones). fakes: { { name, class } }. All marked as dev records, so they are never
-- sent. Returns how many raids it made.
function P.MakeHistory(nights, mine, fakes)
    local now, made = Now(), 0
    for w = 0, 7 do
        for _, code in ipairs({ "bd", "hy", "on" }) do
            local r = ns.RaidData.BY_CODE[code]
            local at = now - w * 7 * DAY - ({ bd = 1, hy = 3, on = 5 })[code] * DAY
            local myClass = select(2, UnitClass("player")) or "SHAMAN"
            local n = { k = "dev:" .. code .. ":" .. w, r = code, at = at, lt = at, by = ns.me, m = { ns.me }, c = { myClass },
                ro = { "h" }, x = {}, e = {}, l = {}, g = math.random(50, 400) * 10000, nv = at, dev = true,
                p = "dev-post", pa = at - math.random(-10, 25) * 60, pi = r.size, ps = r.size + math.random(0, 6) }
            local me = { r = code, at = at, dev = true, p = {}, l = {} }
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
                local bossName = code == "on" and "Onyxia" or ("Fake boss " .. b)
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
function P.MakeOldKills(hist)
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
                    n = code == "on" and "Onyxia" or ("Fake boss " .. b),
                    dev = true, w = math.random(0, 2),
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

-- /ynm dev raidoldkills   fake kills older than the full records (the kept history), so the You
-- page's boss graphs and All time reach further back. Fake ones only; Clear fakes removes them.
ns.devCommands.raidoldkills = function()
    local made = P.MakeOldKills(ns.RaidNight.MineHist())
    ns.Fire("RAID_NIGHT")
    ns.Print("(dev) " .. made .. " fake old kills (27-52 weeks ago) in your kept history (this screen only).")
    return made
end
--@end-do-not-package@
