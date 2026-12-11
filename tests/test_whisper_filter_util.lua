-- Forever's chat (Blizzard_ChatFrameBase) keeps the message filter on ChatFrameUtil, not as the old
-- global (11 Dec: "No player named" lines were never hidden). Comm.lua must find it there.
ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
ChatFrame_AddMessageEventFilter = nil
local filters = {}
ChatFrameUtil = nil                              -- not loaded yet at the first whisper

YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
Tick(20)
local Comm = ns.Comm
local realGet, realIs = ns.Guild.Get, ns.Guild.IsMember
ns.Guild.Get = function(n) if n == "Util Ula" then return { name = n, online = true } end return realGet(n) end
ns.Guild.IsMember = function(n) return n == "Util Ula" or realIs(n) end

Comm.Send({ t = "ZZ" }, "WHISPER", "Util Ula", "NORMAL")
check(filters.CHAT_MSG_SYSTEM == nil, "no filter function yet: nothing added")
ChatFrameUtil = { AddMessageEventFilter = function(event, fn) filters[event] = fn end }
Tick(6)
Comm.Send({ t = "ZZ" }, "WHISPER", "Util Ula", "NORMAL")
Tick(1)
local F = filters.CHAT_MSG_SYSTEM
check(type(F) == "function", "it goes on ChatFrameUtil once that loads")
check(F and F(nil, "CHAT_MSG_SYSTEM", string.format(ERR_CHAT_PLAYER_NOT_FOUND_S, "Util Ula")) == true, "and hides the line")
check(#ns.db.errors == 0, "no errors " .. tostring(ns.db.errors[1] and ns.db.errors[1].msg))
