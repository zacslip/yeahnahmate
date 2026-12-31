-- First steps for a guild master whose guild is new to the addon: what to set up, each step with a button
-- that opens its page. It shows with the main window until it's closed (Done or the X), and the Features
-- page on the GM tab opens it again. Only on this screen: nothing is sent by it.
local ADDON, ns = ...
local L = ns.L
local UI = ns.UI

local S = {}
ns.Setup = S

local W, H = 470, 330
local box
local opening                  -- a step is opening its page: the card stays away

local STEPS = {
    { L.SETUP_FEATURES, L.SETUP_FEATURES_WHAT, function() UI.OpenGM("features") end,
        function() local f = ns.Features.Saved(); return f ~= nil and f.ev ~= 1 end },
    { L.SETUP_MANAGERS, L.SETUP_MANAGERS_WHAT, function() UI.OpenGM("managers") end,
        function() return #ns.Board.Managers() > 0 end },
    { L.SETUP_WELCOME, L.SETUP_WELCOME_WHAT, function() UI.OpenGM("welcome") end,
        function() return ns.GuildWelcome.Get().on == true end },
    { L.SETUP_INFO, L.SETUP_INFO_WHAT, function() UI.EditInfo() end,
        function() return ns.Board.Discord() ~= nil end },
}

local function Refresh()
    if not (box and box:IsShown()) then return end
    for i, s in ipairs(STEPS) do box.steps[i].tick:SetShown(s[4]() and true or false) end
end

local function Close()
    local g = ns.GuildData()
    if g then g.setupDone = true end
    box:Hide()
end

local function Build()
    box = CreateFrame("Frame", "YeahNahMateSetup", UIParent, "BasicFrameTemplateWithInset")
    box:SetSize(W, H)
    box:SetPoint("CENTER", 0, 40)
    box:SetFrameStrata("FULLSCREEN_DIALOG")
    box:SetToplevel(true)
    box:SetClampedToScreen(true)
    box:SetMovable(true)
    box:EnableMouse(true)
    box:RegisterForDrag("LeftButton")
    box:SetScript("OnDragStart", box.StartMoving)
    box:SetScript("OnDragStop", box.StopMovingOrSizing)
    if box.CloseButton then box.CloseButton:SetScript("OnClick", Close) end
    box:Hide()
    local title = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    title:SetPoint("TOP", 0, -6)
    title:SetText(ns.GREY .. L.ADDON .. "|r")
    UI.Text(box, L.SETUP_HEAD, "GameFontNormalLarge", 18, -36, W - 36)
    local intro = UI.Text(box, L.SETUP_INTRO, "GameFontHighlightSmall", 18, -60, W - 36)
    intro:SetWordWrap(true)
    intro:SetHeight(28)
    intro:SetJustifyV("TOP")
    box.steps = {}
    for i, s in ipairs(STEPS) do
        local y = -98 - (i - 1) * 44
        local r = UI.Row(box, 12, y, W - 24, 40)
        r.tick = r:CreateTexture(nil, "ARTWORK")
        r.tick:SetSize(18, 18)
        r.tick:SetPoint("TOPLEFT", 6, -10)
        r.tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
        UI.Text(r, s[1], "GameFontNormal", 32, -5, 300)
        UI.Text(r, s[2], "GameFontHighlightSmall", 32, -22, W - 24 - 120)
        r.open = UI.Button(r, L.SETUP_OPEN, 70, W - 24 - 78, -9, function()
            box:Hide()
            opening = true
            ns.Safe(s[3])
            opening = nil
        end, 22)
        box.steps[i] = r
    end
    UI.Text(box, L.SETUP_AGAIN, "GameFontDisableSmall", 18, -H + 36, W - 140)
    box.done = UI.Button(box, L.SETUP_DONE, 90, W - 108, -H + 42, Close, 26)
end

function S.Show()
    if not box then Build() end
    box:Show()
    box:Raise()
    Refresh()
end
function S.IsShown() return box ~= nil and box:IsShown() end
function S.Box() return box end         -- tests

-- A real guild master, in a guild that's new to the addon, who hasn't closed it, and has answered the
-- first-run page (UI/Welcome.lua), so the two never sit on top of each other.
function S.Wanted()
    local g = ns.GuildData()
    return g ~= nil and g.born ~= nil and not g.setupDone and ns.Board.IsGuildMaster(ns.me)
        and ns.settings.sharePosition ~= nil and ns.settings.shareProfessions ~= nil
end
-- The main window opened (UI/Window.lua).
function S.WindowOpened()
    if not opening and S.Wanted() and not S.IsShown() and not InCombatLockdown() then S.Show() end
end

-- It goes with the main window (Escape closes only that one), and comes back with it.
function S.WindowClosed() if box then box:Hide() end end

ns.Listen("BOARD", Refresh)

--@do-not-package@
-- /ynm dev setup: show it, whoever you are.
ns.devCommands.setup = function() S.Show() end
--@end-do-not-package@
