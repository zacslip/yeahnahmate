-- Guild.UnitMember: a group member's key matched to the roster (10 Dec: two raid records counted only
-- the recorder as a guildie, everyone else "not in the guild"). Full name on the roster; a first name
-- only, matched to the one guildie with it (or that class); the game's UnitIsInMyGuild = false wins.
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
Tick(15)
local G = ns.Guild
check(G.IsMember("Bluey Heeler"), "(the roster is read)")

local names, classes, inGuild = {}, {}, {}
local realName, realClass = UnitName, UnitClass
UnitName = function(u) if names[u] then return names[u][1], names[u][2] end return realName(u) end
UnitClass = function(u) if classes[u] then return classes[u], classes[u] end return realClass(u) end
UnitIsInMyGuild = function(u) return inGuild[u] end

names.raid1 = { "Bluey Heeler" }
local k, ig, how = G.UnitMember("raid1")
check(k == "Bluey Heeler" and ig and how == "roster", "the whole name: on the roster")

names.raid2 = { "Bluey" }
k, ig, how = G.UnitMember("raid2")
check(k == "Bluey Heeler" and ig and how == "first", "only the first name: the one guildie with it")

names.raid3 = { "Bluey" }
inGuild.raid3 = false
k, ig, how = G.UnitMember("raid3")
check(k == "Bluey" and ig == false and how == nil, "the game says not in my guild: not matched")

names.raid4 = { "Stranger" }
k, ig, how = G.UnitMember("raid4")
check(k == "Stranger" and ig == nil and how == nil, "no guildie of that name, the game won't say: unknown")
inGuild.raid4 = true
k, ig, how = G.UnitMember("raid4")
check(k == "Stranger" and ig == true and how == "game", "the game says in my guild: counted, name as given")

-- Two guildies share a first name: the class picks.
FAKE.roster[#FAKE.roster + 1] = { "Bluey Smith", "Member", 3, 30, "Mage", "Orgrimmar", "", "", true, 0, "MAGE", 0, 0, false, false, 3, "Player-6797-00000009" }
FireEvent("GUILD_ROSTER_UPDATE"); Tick(15)
check(G.IsMember("Bluey Smith"), "(a second Bluey joined)")
names.raid5, classes.raid5 = { "Bluey" }, "MAGE"
k, ig, how = G.UnitMember("raid5")
check(k == "Bluey Smith" and how == "first", "two Blueys: the mage one")
names.raid6 = { "Bluey" }
k, ig, how = G.UnitMember("raid6")
check(k == "Bluey" and how == nil, "two Blueys, class unknown: not guessed")

UnitName, UnitClass, UnitIsInMyGuild = realName, realClass, nil
check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
