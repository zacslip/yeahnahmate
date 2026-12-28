-- GM tab: the Welcome page (GM.lua builds the tab and calls these): one message for new members and
-- which ranks post it (GuildWelcome.lua).
local ADDON, ns = ...
local L = ns.L
local UI = ns.UI
local Text, Button = UI.Text, UI.Button
local RX, RW = UI.RX, UI.RW

local function EditBox(parent, x, y, w, max)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(w, 22)
    box:SetPoint("TOPLEFT", x + 6, y)
    box:SetAutoFocus(false)
    box:SetMaxLetters(max or 200)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnTextChanged", function(_, user) if user then UI.Dirty() end end)
    return box
end

local function BuildWelcome(p, v)
    local W = ns.GuildWelcome
    local w = {}
    p.welE = w
    local intro = Text(v, L.WEL_INTRO, "GameFontDisableSmall", RX + 4, -28, RW - 8)
    intro:SetWordWrap(true)
    intro:SetHeight(28)
    intro:SetJustifyV("TOP")
    Text(v, L.WEL_MESSAGE, "GameFontHighlight", RX + 4, -68)
    w.msg = EditBox(v, RX + 70, -64, RW - 80, W.MAX_MSG)
    Text(v, L.WEL_FILLINS, "GameFontDisableSmall", RX + 4, -96)
    Button(v, "{name}", 64, RX + 140, -92, function() w.msg:Insert("{name}"); UI.Dirty() end, 20)
    Text(v, L.WEL_PREVIEW, "GameFontHighlight", RX + 4, -124)
    -- room for 4 lines (a 200-letter message ran off the edge).
    w.preview = Text(v, "", "GameFontHighlight", RX + 70, -124, RW - 76)
    w.preview:SetWordWrap(true)
    w.preview:SetHeight(58)
    w.preview:SetJustifyV("TOP")
    Text(v, L.WEL_TAG_NOTE, "GameFontDisableSmall", RX + 70, -184, RW - 76)
    -- Where it goes: the two ticks together under "Send it to"; then the switch, said plainly.
    Text(v, L.WEL_SENDS, "GameFontHighlight", RX + 4, -212)
    w.gc = UI.Check(v, L.WEL_TO_GUILD, RX + 90, -206, true, function(on) if p.welT then p.welT.gc = on end end)
    w.pu = UI.Check(v, L.WEL_TO_POPUP, RX + 90, -228, false, function(on) if p.welT then p.welT.pu = on end end)
    w.on = UI.Check(v, L.WEL_ON, RX + 4, -258, false, function(on) if p.welT then p.welT.on = on end end)

    Text(v, L.WEL_WHO, "GameFontHighlight", RX + 4, -296)
    local function Step(d)
        local ranks = ns.Board.Ranks()
        local pos = p.welRankPos or 1
        local r = ranks[math.max(1, math.min(#ranks, pos + d))]
        if r and p.welT then p.welT.wr = r.index; UI.Dirty() end
    end
    w.less = Button(v, "<", 24, RX + 100, -292, function() Step(-1) end, 22)
    w.rank = Text(v, "", "GameFontHighlight", RX + 128, -296, 240, "CENTER")
    w.more = Button(v, ">", 24, RX + 372, -292, function() Step(1) end, 22)
    local who = Text(v, L.WEL_WHO_NOTE, "GameFontDisableSmall", RX + 4, -322, RW - 8)
    who:SetWordWrap(true)
    who:SetHeight(28)
    who:SetJustifyV("TOP")
    w.save = Button(v, L.WEL_SAVE, 100, RX + 4, -356, function()
        if not p.welT then return end
        p.welT.m = w.msg:GetText()
        if W.Set(p.welT) then
            ns.Print(L.WEL_SAVED)
            p.welT = nil
            UI.Dirty()
        else
            ns.Print(W.CanEdit() and L.WEL_BAD or L.WEL_NOT_MANAGER)
        end
    end, 24)
end

-- The page holds a working copy (p.welT) until Save; switching cards away and back reloads it.
local function RefreshWelcome(p)
    local W = ns.GuildWelcome
    local w = p.welE
    if not p.welT then
        local cur = W.Get()
        p.welT = { m = cur.m, on = cur.on, gc = cur.gc, pu = cur.pu, wr = cur.wr }
        w.msg:SetText(cur.m or "")
        w.gc:SetChecked(cur.gc and true or false)
        w.pu:SetChecked(cur.pu and true or false)
        w.on:SetChecked(cur.on and true or false)
    end
    w.preview:SetText(W.Preview(w.msg:GetText()))
    local ranks = ns.Board.Ranks()
    local pos = 1
    for i, r in ipairs(ranks) do if r.index <= p.welT.wr then pos = i end end
    p.welRankPos = pos
    local r = ranks[pos]
    local name = r and (r.name ~= "" and r.name or ("#" .. r.index)) or ("#" .. p.welT.wr)
    w.rank:SetText(string.format(pos == 1 and L.RANK_ONLY or L.RANK_AND_ABOVE, name))
    w.less:SetEnabled(pos > 1)
    w.more:SetEnabled(pos < #ranks)
end

UI.GMBuildWelcome = BuildWelcome
UI.GMRefreshWelcome = RefreshWelcome
