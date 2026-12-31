-- Guildies marked in public chat (13 Dec; Meat DoesMurder's idea, 2 Dec): the guild's emblem in front of a
-- guildie's line in General, Trade and the other public channels, so you can see who's in the guild.
-- Only on this screen: a chat filter (the game's own way for addons to change a chat line) adds the
-- emblem to the line's text (UI/Tabard.lua; our owl for a guild without a tabard). Names are never changed and nothing is sent. The profession window probe
-- (ProfProbe.lua, 13 Dec) showed public lines and their senders are readable on Forever and the filter
-- works. Settings > General > "Mark guildies in chat" turns it off (on unless unticked).
local ADDON, ns = ...

local CM = {}
ns.ChatMark = CM

CM.ICON = "Interface\\AddOns\\YeahNahMate\\Media\\crestowl"   -- the owl alone, as beside recipes
CM.MARK = "|T" .. CM.ICON .. ":0|t "                           -- as tall as the chat text
function CM.Mark() return ns.UI.Tabard.TextMark(CM.ICON, 0) .. " " end

function CM.On() return ns.settings.chatMark ~= false end

-- Is this line's sender a guildie? By name (the roster), else the game's own check on their GUID.
-- A name or GUID the game hides: not marked.
function CM.IsGuildie(sender, guid)
    sender = ns.Public(sender, "string")
    if not sender then return false end
    local key = ns.Key(sender)
    if key and (key == ns.me or ns.Guild.IsMember(key)) then return true end
    guid = ns.Public(guid, "string")
    if guid and IsGuildMember then
        local ok, v = pcall(IsGuildMember, guid)
        if ok and v == true then return true end
    end
    return false
end

-- The filter: a guildie's line gets the emblem; every other line goes through untouched. (Arguments as the
-- game passes them to CHAT_MSG_CHANNEL: text, sender, ..., the sender's GUID 12th.)
function CM.Filter(_, _, text, sender, ...)
    if not CM.On() then return false end
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return false end
    local mark = CM.Mark()
    if text:sub(1, #mark) == mark then return false end      -- already marked
    if not CM.IsGuildie(sender, select(10, ...)) then return false end
    return false, mark .. text, sender, ...
end

-- Added once, at load. With the setting off it passes every line through.
CM.added = false
local add = ChatFrame_AddMessageEventFilter
if type(add) == "function" then
    CM.added = pcall(add, "CHAT_MSG_CHANNEL", CM.Filter) and true or false
end
