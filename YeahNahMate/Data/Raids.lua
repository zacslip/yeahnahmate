-- Forever's raids, opening Wed 9 Dec 2026. Barrow Deeps and Hyjal Summit aren't in the game's public
-- tables yet (encrypted until launch), so their bosses aren't listed: they're learned on the night.
-- Onyxia's Lair needs the Drakefire Amulet (item 16309) in the bags or worn (probe 3 Dec: worn items count).
-- code: what travels in messages (short, never changes). size: players.
local _, ns = ...

ns.RaidData = {
    LIST = {
        { code = "bd", name = "Barrow Deeps", size = 10 },
        { code = "hy", name = "Hyjal Summit", size = 20 },
        { code = "on", name = "Onyxia's Lair", size = 40, needs = 16309 },
    },
}
ns.RaidData.BY_CODE = {}
for _, r in ipairs(ns.RaidData.LIST) do ns.RaidData.BY_CODE[r.code] = r end
