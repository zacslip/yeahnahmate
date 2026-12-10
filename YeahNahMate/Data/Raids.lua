-- Forever's raids, opening Wed 9 Dec 2026. Barrow Deeps and Hyjal Summit aren't in the game's public
-- tables yet (still encrypted 10 Dec, after launch), so their bosses aren't listed: the total comes from
-- a raid lockout (RN.BossTotal). bosses: the count when the game files have it.
-- Onyxia's Lair needs the Drakefire Amulet (item 16309) in the bags or worn (probe 3 Dec: worn items count).
-- code: what travels in messages (short, never changes). size: players. word: a word the game's own
-- instance name surely has, in case the name on the night isn't quite ours ("The Battle for Mount Hyjal").
-- icon: one of the game's own icons, shown beside the raid's name (Zacslip, 9 Dec: names alone were
-- bland). All three are in the game's file list (checked 9 Dec); a raid without one gets ICON_OTHER.
local _, ns = ...

ns.RaidData = {
    LIST = {
        { code = "bd", name = "Barrow Deeps", size = 10, word = "barrow",
          icon = "Interface\\Icons\\Spell_Nature_Sleep" },          -- the sleeping druids' barrows
        { code = "hy", name = "Hyjal Summit", size = 20, word = "hyjal",
          icon = "Interface\\Icons\\Spell_Shadow_SummonInfernal" },  -- the Legion's infernals at Hyjal
        { code = "on", name = "Onyxia's Lair", size = 40, needs = 16309, word = "onyxia", bosses = 1,
          icon = "Interface\\Icons\\INV_Misc_Head_Dragon_Black" },   -- Head of Onyxia
    },
}
ns.RaidData.BY_CODE = {}
for _, r in ipairs(ns.RaidData.LIST) do ns.RaidData.BY_CODE[r.code] = r end
ns.RaidData.ICON_OTHER = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01"   -- a raid we don't know

-- The icon for a raid (its RaidData entry, or nil for one we don't know).
function ns.RaidData.Icon(info) return info and info.icon or ns.RaidData.ICON_OTHER end

-- The icon as text, to put in front of a name: "|T...:14:14:0:0:64:64:5:59:5:59|t" (its border trimmed).
function ns.RaidData.IconText(info, size)
    size = size or 14
    return "|T" .. ns.RaidData.Icon(info) .. ":" .. size .. ":" .. size .. ":0:0:64:64:5:59:5:59|t"
end
