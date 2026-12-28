-- /ynm dev probe: asks the game which functions and values later phases need, and writes the
-- answers to YeahNahMateDB.probe, readable in the saved-variables file after a /reload. It only reads;
-- the one thing it asks the server for is the guild calendar (which the calendar would do anyway).
-- Dev only, all of it: the CurseForge build leaves the whole file out (BigWigs packager's
-- do-not-package markers), including its event listeners. A copy installed from source keeps it.
local ADDON, ns = ...
local L = ns.L
--@do-not-package@

local out
local rawSenders = {}           -- the sender name exactly as the game gives it, for our own prefix

local Describe
function Describe(v, depth)
    depth = depth or 0
    if v == nil then return "nil" end
    if issecretvalue and issecretvalue(v) then return "<secret>" end
    local t = type(v)
    if t == "string" then return string.format("%q", v) end
    if t == "number" or t == "boolean" then return tostring(v) end
    if t == "table" then
        if depth > 1 then return "{...}" end
        local parts, n = {}, 0
        for k, x in pairs(v) do
            n = n + 1
            if n > 12 then parts[#parts + 1] = "..." break end
            parts[#parts + 1] = tostring(k) .. "=" .. Describe(x, depth + 1)
        end
        table.sort(parts)
        return "{" .. table.concat(parts, ", ") .. "}"
    end
    return "<" .. t .. ">"
end

ns.Describe = function(v) return Describe(v) end

-- Call fn(...) and record every return value (or the error).
local function Try(key, fn, ...)
    if type(fn) ~= "function" then out[key] = "missing"; return end
    local res = (function(...) return { n = select("#", ...), ... } end)(pcall(fn, ...))
    if not res[1] then out[key] = "error: " .. tostring(res[2]); return end
    local parts = {}
    for i = 2, math.max(2, res.n) do parts[#parts + 1] = Describe(res[i]) end
    out[key] = table.concat(parts, " | ")
end

local function Exists(path)
    local v = _G
    for part in path:gmatch("[^%.]+") do
        if type(v) ~= "table" then return "missing" end
        v = v[part]
    end
    if v == nil then return "missing" end
    return type(v)
end

local FUNCTIONS = {
    -- Professions
    "GetNumTradeSkills", "GetTradeSkillInfo", "GetTradeSkillLine", "GetTradeSkillItemLink",
    "GetTradeSkillRecipeLink", "GetNumCrafts", "GetCraftInfo", "GetCraftDisplaySkillLine",
    "GetCraftItemLink", "GetCraftRecipeLink", "GetNumSkillLines", "GetSkillLineInfo", "GetProfessions",
    "C_TradeSkillUI", "C_TradeSkillUI.GetAllRecipeIDs", "GetItemInfo", "C_Item.GetItemInfo",
    -- Calendar
    "C_Calendar", "C_Calendar.OpenCalendar", "C_Calendar.GetNumGuildEvents", "C_Calendar.GetGuildEventInfo",
    "C_Calendar.GetNumDayEvents", "C_Calendar.GetDayEvent", "C_Calendar.CanAddEvent",
    "C_GuildInfo.AreGuildEventsEnabled", "C_DateAndTime.GetCurrentCalendarTime", "C_DateAndTime.GetServerTimeLocal",
    -- Map
    "C_Map.GetBestMapForUnit", "C_Map.GetPlayerMapPosition", "C_Map.GetMapInfo", "UnitPosition",
    "C_Map.GetWorldPosFromMapPos", "C_Minimap", "C_Minimap.GetViewRadius", "WorldMapFrame",
    "WorldMapFrame.pinPools", "WorldMapFrame.AddDataProvider", "Minimap",
    -- Chat, invites, guild (all phases)
    "C_ChatInfo.SendChatMessage", "SendChatMessage", "C_ChatInfo.InChatMessagingLockdown",
    "C_PartyInfo.InviteUnit", "InviteUnit", "C_GuildInfo.GuildRoster", "GuildRoster",
    "GetGuildRosterShowOffline", "IsGuildLeader", "C_GuildInfo.CanEditOfficerNote", "C_GuildInfo.IsGuildOfficer",
    "IsTrialAccount", "IsVeteranTrialAccount", "GameLimitedMode_IsActive", "issecretvalue",
    "C_EventUtils.IsEventValid", "ChatFrameUtil", "ChatFrame_OpenChat",
    "C_GamePad", "C_GamePad.IsEnabled", "GetCVarBool",
}

local EVENTS = { "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_CLOSE", "CRAFT_SHOW", "CRAFT_UPDATE",
    "CRAFT_CLOSE", "SKILL_LINES_CHANGED", "NEW_RECIPE_LEARNED", "CALENDAR_UPDATE_GUILD_EVENTS",
    "CALENDAR_UPDATE_EVENT_LIST", "GUILD_ROSTER_UPDATE", "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE",
    "ZONE_CHANGED_NEW_AREA", "PLAYER_LEVEL_UP", "PLAYER_REGEN_ENABLED" }

local function Run()
    out = {}
    local db = ns.db
    db.probe = { at = date("%Y-%m-%d %H:%M:%S"), version = ns.VERSION, answers = out }

    Try("GetBuildInfo", GetBuildInfo)
    out.WOW_PROJECT_ID = Describe(WOW_PROJECT_ID)
    out.WOW_PROJECT_CAMELOT = Describe(WOW_PROJECT_CAMELOT)
    Try("GetExpansionLevel", GetExpansionLevel)

    for _, f in ipairs(FUNCTIONS) do out["has " .. f] = Exists(f) end
    if C_EventUtils and C_EventUtils.IsEventValid then
        for _, e in ipairs(EVENTS) do Try("event " .. e, C_EventUtils.IsEventValid, e) end
    end

    -- Names and realms
    Try("UnitFullName", UnitFullName, "player")
    Try("UnitName", UnitName, "player")
    Try("GetRealmName", GetRealmName)
    Try("GetNormalizedRealmName", GetNormalizedRealmName)
    out["ns.me"] = Describe(ns.me)
    out["raw senders of our messages"] = Describe(rawSenders)
    out["our HI came back"] = Describe(ns.Comm.selfEcho)

    -- Guild
    Try("IsInGuild", IsInGuild)
    Try("GetGuildInfo", GetGuildInfo, "player")
    Try("GetNumGuildMembers", GetNumGuildMembers)
    Try("GetGuildRosterShowOffline", GetGuildRosterShowOffline)
    Try("IsGuildLeader", IsGuildLeader)
    if C_GuildInfo then Try("C_GuildInfo.IsGuildOfficer", C_GuildInfo.IsGuildOfficer) end
    for i = 1, 3 do Try("GetGuildRosterInfo(" .. i .. ")", GetGuildRosterInfo, i) end
    out["guild key"] = Describe(ns.Guild.key)
    out["roster members read"] = #ns.Guild.list

    -- Account and chat
    Try("IsTrialAccount", IsTrialAccount)
    Try("IsVeteranTrialAccount", IsVeteranTrialAccount)
    if C_ChatInfo then Try("InChatMessagingLockdown", C_ChatInfo.InChatMessagingLockdown) end
    if C_GamePad and C_GamePad.IsEnabled then Try("C_GamePad.IsEnabled", C_GamePad.IsEnabled) end

    -- Time
    Try("GetServerTime", GetServerTime)
    Try("time()", time)
    Try("date(*t)", date, "*t")
    if C_DateAndTime then
        Try("GetCurrentCalendarTime", C_DateAndTime.GetCurrentCalendarTime)
        Try("GetServerTimeLocal", C_DateAndTime.GetServerTimeLocal)
    end

    -- Map position
    if C_Map then
        Try("GetBestMapForUnit", C_Map.GetBestMapForUnit, "player")
        local mapID = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        if mapID then
            Try("GetMapInfo(best)", C_Map.GetMapInfo, mapID)
            Try("GetPlayerMapPosition", function()
                local p = C_Map.GetPlayerMapPosition(mapID, "player")
                if p and p.GetXY then return p:GetXY() end
                return p
            end)
        end
    end
    Try("UnitPosition", UnitPosition, "player")
    local HBD = LibStub("HereBeDragons-2.0", true)
    if HBD then
        Try("HBD:GetPlayerZonePosition", function() return HBD:GetPlayerZonePosition() end)
        Try("HBD:GetPlayerWorldPosition", function() return HBD:GetPlayerWorldPosition() end)
    end
    Try("IsInInstance", IsInInstance)

    -- Own professions from the skill list (only this character's, nothing is sent)
    if GetNumSkillLines and GetSkillLineInfo then
        local skills = {}
        for i = 1, (GetNumSkillLines() or 0) do
            local ok, name, header, _, rank, _, _, max = pcall(GetSkillLineInfo, i)
            if ok and name and not header then skills[#skills + 1] = tostring(name) .. " " .. tostring(rank) .. "/" .. tostring(max) end
        end
        out["skill lines"] = table.concat(skills, ", ")
    end

    -- Guild calendar: ask for it, read it when it arrives (or after 5 s).
    if C_GuildInfo and C_GuildInfo.AreGuildEventsEnabled then Try("AreGuildEventsEnabled", C_GuildInfo.AreGuildEventsEnabled) end
    if C_Calendar and C_Calendar.OpenCalendar then
        Try("OpenCalendar", C_Calendar.OpenCalendar)
        C_Timer.After(5, function()
            ns.Safe(function()
                Try("GetNumGuildEvents (after 5 s)", C_Calendar.GetNumGuildEvents)
                local n = C_Calendar.GetNumGuildEvents and C_Calendar.GetNumGuildEvents() or 0
                for i = 1, math.min(tonumber(n) or 0, 3) do
                    Try("GetGuildEventInfo(" .. i .. ")", C_Calendar.GetGuildEventInfo, i)
                end
                ns.Print(L.PROBE_DONE)
            end)
        end)
    else
        ns.Print(L.PROBE_DONE)
    end
end

-- Record how the game names the sender of our own prefix (AceComm shortens it before we see it).
local f = CreateFrame("Frame")
f:RegisterEvent("CHAT_MSG_ADDON")
f:SetScript("OnEvent", function(_, _, prefix, _, channel, sender)
    if prefix ~= ns.PREFIX or #rawSenders >= 10 then return end
    local s = tostring(sender) .. " (" .. tostring(channel) .. ")"
    for _, x in ipairs(rawSenders) do if x == s then return end end
    rawSenders[#rawSenders + 1] = s
end)

ns.devCommands.probe = function()
    ns.Print(L.PROBE_START)
    ns.Safe(Run)
end

--@end-do-not-package@
