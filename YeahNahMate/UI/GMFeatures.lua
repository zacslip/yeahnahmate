-- GM tab: the Features page (GM.lua builds the tab and calls these): a switch for each part of the addon
-- and where the guild organises its raids (Features.lua). Also puts a change into effect in the places
-- that don't redraw by themselves: our tabs on the game's windows, nameplates, windows left open.
local ADDON, ns = ...
local L = ns.L
local UI = ns.UI
local Text, Button = UI.Text, UI.Button
local RX, RW = UI.RX, UI.RW

local ROW_H = 26
local function Tip(self, title, text)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title)
    GameTooltip:AddLine(text, 1, 1, 1, true)
    GameTooltip:Show()
end
local function NoTip() if GameTooltip then GameTooltip:Hide() end end

function UI.GMBuildFeatures(p, v)
    local F = ns.Features
    local f = { rows = {} }
    p.featE = f
    f.setup = Button(v, L.SETUP_BTN, 110, RX + RW - 114, 0, function() ns.Setup.Show() end, 22)
    local intro = Text(v, L.FEAT_INTRO, "GameFontDisableSmall", RX + 4, -28, RW - 8)
    intro:SetWordWrap(true)
    intro:SetHeight(30)
    intro:SetJustifyV("TOP")
    for i, key in ipairs(F.LIST) do
        local r = UI.Row(v, RX, -62 - (i - 1) * ROW_H, RW, ROW_H - 2)
        r.key = key
        r.check = UI.Check(r, L.FEAT_NAME[key], 6, 0, true, function(on) F.Set(key, on); UI.Dirty() end)
        r.what = Text(r, L.FEAT_WHAT[key], "GameFontDisableSmall", 130, -7, RW - 136)
        r.stripe:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0)
        f.rows[key] = r
    end
    local y = -62 - #F.LIST * ROW_H - 12
    f.raidHead = Text(v, L.FEAT_RAIDS_WHERE, "GameFontHighlight", RX + 10, y - 5)
    local pick
    pick, f.raidBtns = UI.Choice(v, { L.FEAT_RAIDS_ADDON, L.FEAT_RAIDS_DISCORD }, RX + 130, y, { 110, 110 }, function(i)
        if f.drawing then return end
        F.SetRaidMode(i == 2 and "d" or "a")
        UI.Dirty()
    end)
    -- Showing what's picked isn't picking it.
    function f.ShowMode(i) f.drawing = true; pick(i); f.drawing = false end
    for i, b in ipairs(f.raidBtns) do
        b:SetScript("OnEnter", function(self) Tip(self, i == 2 and L.FEAT_RAIDS_DISCORD or L.FEAT_RAIDS_ADDON, i == 2 and L.FEAT_RAIDS_DISCORD_TIP or L.FEAT_RAIDS_ADDON_TIP) end)
        b:SetScript("OnLeave", NoTip)
    end
    f.raidNote = Text(v, "", "GameFontDisableSmall", RX + 366, y - 6, RW - 370)
    f.by = Text(v, "", "GameFontDisableSmall", RX + 10, y - 32, RW - 14)
end

function UI.GMRefreshFeatures(p)
    local F, f = ns.Features, p.featE
    local can = F.CanEdit()
    for key, r in pairs(f.rows) do
        r.check:SetChecked(F.On(key))
        r.check:SetEnabled(can)
    end
    local mode, picked = F.RaidMode()
    local raids = F.On("raids")
    f.ShowMode(mode == "d" and 2 or 1)
    for _, b in ipairs(f.raidBtns) do b:SetEnabled(can and raids) end
    f.raidNote:SetText((not raids and L.FEAT_RAIDS_OFF) or (not picked and L.FEAT_RAIDS_AUTO) or "")
    local s = F.Saved()
    -- ev 1: written by itself for a guild that had the addon before (Features.KeepOld).
    f.by:SetText(s and s.by and s.ev ~= 1 and string.format(L.FEAT_BY, s.by) or L.FEAT_BY_NOBODY)
end

---------------------------------------------------------------------------------------------------
-- Putting a change into effect

local last, waiting
local function Now()
    local t = {}
    for i, k in ipairs(ns.Features.LIST) do t[i] = ns.Features.On(k) and "1" or "0" end
    return table.concat(t)
end

local function Apply()
    local now = Now()
    if now == last then return end
    if InCombatLockdown and InCombatLockdown() then waiting = true return end   -- frames on the game's windows
    last, waiting = now, false
    local F = ns.Features
    ns.Safe(ns.LFGTab.Apply)
    ns.Safe(ns.LFGMarks.Draw)
    ns.Safe(ns.ProfTab.Apply)
    ns.Safe(ns.Plates.Refresh)
    if not F.On("professions") and ns.ShopUI.IsShown() then ns.Safe(ns.ShopUI.Close) end
    if not F.On("ask") then ns.Safe(ns.QAlert.Next) end
    ns.Safe(ns.ClanRollUI.CloseOff)
    UI.Dirty()
end
ns.Listen("FEATURES", Apply)
-- The saved switches can only be read once the guild is known, a moment after logging in.
ns.Listen("ROSTER", Apply)
ns.OnEvent("PLAYER_REGEN_ENABLED", function() if waiting then ns.Safe(Apply) end end)
