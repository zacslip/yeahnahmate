-- The Raids tab's early look (RaidPreview.lua, 0.31.0): example raids, loot, stats and You numbers,
-- made in memory, never saved or sent; Post a raid and Raid roll off; the warning box, the You mark,
-- the Calendar's Raid button greyed; and the release pop-up until the Raids tab is opened.
math.randomseed(21)
YeahNahMateDB = nil
FAKE.myRank = 4
RAID_PREVIEW = true
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
-- The fake clock is in 2025 and fake guildies announce this build: no 10 Dec clear, any version records.
ns.RaidNight.FRESH_AT, ns.RaidNight.MIN_VER = 0, "0"
RAID_PREVIEW = nil
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
local L, UI, P, RN, RS = ns.L, ns.UI, ns.RaidPreview, ns.RaidNight, ns.RaidStats
check(P and P.On(), "the early look is on")

-- The pop-up: a little after login, with a button that opens the Raids tab.
Tick(16)
check(ns.Toast.IsShown() and ns.Toast.Title() == L.RAIDS_PREVIEW_POP_TITLE, "the release pop-up shows after login")
local sentBefore = #SENT

-- Every text under a frame that's showing.
local function Texts(root)
    local out = {}
    for _, o in ipairs(CREATED) do
        if o._kind == "FontString" and type(o._text) == "string" and o._text ~= "" then
            local f, shown, inside = o, true, false
            while f do
                if f._shown == false then shown = false end
                if f == root then inside = true; break end
                f = f._parent
            end
            if inside and shown then out[#out + 1] = o._text end
        end
    end
    return table.concat(out, "\n")
end

UI.Open("raids"); Tick(1)
local p = UI.raidsPage
check(ns.settings.raidPreviewSeen == true, "opening the Raids tab marks the pop-up as seen")
-- Raids: the example raids and the warning box.
check(p.list:IsShown() and p.list.rows[1]:IsShown() and p.list.rows[4]:IsShown() and not p.list.rows[5]:IsShown(),
    "four example raids listed")
check(p.list.preview:IsShown() and p.list.preview.heading:GetText() == L.RAIDS_PREVIEW_HEAD, "the warning box shows")
check(p.list.preview.ask:GetText() == L.RAIDS_PREVIEW_ASK_NO_LINK and not p.list.preview.discord:IsShown(),
    "no Discord invite set: it just says the guild Discord")
check(p.youMark:IsShown(), "the warning mark beside You")
-- Post a raid: greyed, and nothing opens.
check(not p.post:IsEnabled(), "Post a raid is greyed out")
p.OpenForm(nil); Tick(1)
check(not p.formBox:IsShown() and p.form == nil, "and the form never opens")
UI.PostRaid(); Tick(1)
check(not p.formBox:IsShown(), "nor from the Calendar's Raid button")
-- An example raid: its lineup, join buttons greyed, nothing sent.
p.list.rows[1]:Click(); Tick(1)
check(p.detail:IsShown() and p.lineup:IsShown() and p.lineup.rows[1]:IsShown(), "an example raid opens with its lineup")
check(not p.detail.signup:IsEnabled() and not p.detail.bench:IsEnabled() and not p.detail.off:IsEnabled(), "its join buttons are greyed")
p.Join("in"); p.detail.roleBtns[1]:Click(); Tick(2)
p.detail.back:Click(); Tick(1)
-- Raid roll: the notice instead.
p.viewBtns[2]:Click(); Tick(1)
check(p.rollNote:IsShown() and not p.roll:IsShown() and p.group:IsShown() and p.group.rows[1]:IsShown(),
    "Raid roll: the notice where the roll would be, an example group beside it")
-- Loot: the example raids' loot (from their records, 11 Dec).
p.viewBtns[3]:Click(); Tick(1)
check(p.loot:IsShown() and #ERRORS == 0, "the Loot view opens (" .. tostring(ERRORS[1]) .. ")")
-- Stats and You: example numbers.
p.viewBtns[4]:Click(); Tick(1)
check(p.stats.ov.tiles[1].value:GetText() ~= "0", "Stats: example raids counted (" .. tostring(p.stats.ov.tiles[1].value:GetText()) .. ")")
p.viewBtns[5]:Click(); Tick(1)
local y = p.you
y.range[4]:Click(); Tick(1)
check(tonumber(y.tiles[2].value:GetText()) and tonumber(y.tiles[2].value:GetText()) > 0, "You: example boss kills")
y.tabBtns[2]:Click(); Tick(1)
y.bosses.rows[2]:Click(); Tick(1)
check(y.detail:IsShown() and y.detail.kills.rows[1]:IsShown(), "You: a boss's history from the examples")
check(#ERRORS == 0, "no errors on any page (" .. tostring(ERRORS[1]) .. ")")

-- Nothing saved, nothing sent.
local saved = 0
for _ in pairs(RN.Nights()) do saved = saved + 1 end
for _ in pairs(RN.Mine()) do saved = saved + 1 end
for _ in pairs(RN.MineHist()) do saved = saved + 1 end
for _, e in pairs(ns.Calendar.Store() or {}) do if e.preview then saved = saved + 1 end end
check(saved == 0, "no example data in the saved raid records, my numbers or the Calendar (" .. saved .. ")")
check(#SENT == sentBefore, "nothing was sent (" .. (#SENT - sentBefore) .. ")")
check(#RN.List() == 0 and #RS.RN().List() > 0, "the real records are untouched; the pages read the examples")

-- No real guildie in it: the example names are the made-up ones.
local real = false
for _, it in ipairs(P.Raids()) do
    for name in pairs(it.e.rs) do
        local m = ns.Guild.Get(name)
        if m and not m.sim and name ~= ns.me then real = true end
    end
end
check(not real, "example raids hold only made-up names (and me)")

-- Next login: no pop-up (the tab has been opened).
ns.Toast.Show("x", "y")
UI.Toggle(); Tick(1)
ns.Fire("LOGIN"); Tick(16)
check(ns.Toast.Title() ~= L.RAIDS_PREVIEW_POP_TITLE, "after opening the tab once, no more pop-up")

-- Switched off: back to the real tab.
P.ON = false
UI.Open("raids"); Tick(1)
p.viewBtns[1]:Click(); Tick(1)
check(not p.list.preview:IsShown() and not p.post:IsEnabled() and not p.youMark:IsShown(),
    "off: no warning, no mark, Post a raid still off (raids are organised on Discord)")
p.viewBtns[2]:Click(); Tick(1)
check(p.roll:IsShown() and not p.rollNote:IsShown(), "off: Raid roll is back")
check(#ERRORS == 0, "no errors (" .. tostring(ERRORS[1]) .. ")")
