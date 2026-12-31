-- Guildies marked in public chat (13 Dec): our owl in front of a guildie's line in public channels, through
-- the game's chat filter, added at load; names untouched, others' lines untouched, Settings switch turns it off.
local filter
ChatFrame_AddMessageEventFilter = function(ev, fn) if ev == "CHAT_MSG_CHANNEL" then filter = fn end end
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(5)
local CM = ns.ChatMark
check(filter == CM.Filter and CM.added, "the filter is added at load")

local function Line(text, sender, guid)
    return filter(nil, "CHAT_MSG_CHANNEL", text, sender, "", "2. Trade", "", "", 0, 2, "Trade", 0, 1, guid)
end
local stop, text, sender, _, chan = Line("wts bags", "Bluey-Heeler", "Player-6797-00000001")
check(stop == false and text == CM.Mark() .. "wts bags" and text:find("Horde-Logo", 1, true), "a guildie's line gets the guild's mark (no tabard here: the Horde's symbol)")
check(sender == "Bluey-Heeler" and chan == "2. Trade", "their name and the rest of the line are untouched")
check(select(2, Line("lfg", "Stranger-Someone", "Player-6797-99999999")) == nil, "someone outside the guild: untouched")
check(select(2, Line(text, "Bluey-Heeler", "Player-6797-00000001")) == nil, "never marked twice (several chat windows)")
check(select(2, Line("hi", "Bandit Heeler", nil)) ~= nil, "an offline guildie in the roster is found by name")
-- A name the roster doesn't have, but the game says is a guildie (by GUID).
IsGuildMember = function(guid) return guid == "Player-6797-0000NEW1" end
check(select(2, Line("hi", "Newbie Mate", "Player-6797-0000NEW1")) ~= nil, "or by the game's own check on their GUID")
IsGuildMember = nil
-- Hidden name or text: untouched.
issecretvalue = function(v) return v == "SECRET" end
check(select(2, Line("SECRET", "Bluey-Heeler", "Player-6797-00000001")) == nil and select(2, Line("hi", "SECRET", nil)) == nil,
    "a hidden line or name is left alone")
issecretvalue = nil
-- The Settings switch.
ns.settings.chatMark = false
check(select(2, Line("wts bags", "Bluey-Heeler", "Player-6797-00000001")) == nil, "switched off: nothing changes")
ns.settings.chatMark = nil
check(select(2, Line("wts bags", "Bluey-Heeler", "Player-6797-00000001")) ~= nil, "on by default")
ChatFrame_AddMessageEventFilter = nil
check(#ERRORS == 0, "no errors (" .. tostring(ERRORS[1]) .. ")")
