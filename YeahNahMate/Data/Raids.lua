-- Forever's raids, opening Wed 9 Dec 2026. Barrow Deeps and Hyjal Summit aren't in the game's public
-- tables yet (encrypted until launch), so their bosses aren't listed: they're learned on the night.
-- Onyxia's Lair needs the Drakefire Amulet (item 16309) in the bags or worn (probe 3 Dec: worn items count).
-- code: what travels in messages (short, never changes). size: players. word: a word the game's own
-- instance name surely has, in case the name on the night isn't quite ours ("The Battle for Mount Hyjal").
local _, ns = ...

ns.RaidData = {
    LIST = {
        { code = "bd", name = "Barrow Deeps", size = 10, word = "barrow" },
        { code = "hy", name = "Hyjal Summit", size = 20, word = "hyjal" },
        { code = "on", name = "Onyxia's Lair", size = 40, needs = 16309, word = "onyxia" },
    },
}
ns.RaidData.BY_CODE = {}
for _, r in ipairs(ns.RaidData.LIST) do ns.RaidData.BY_CODE[r.code] = r end
