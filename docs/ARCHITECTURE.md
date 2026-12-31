# How Yeah Nah Mate works

A guild addon for WoW Forever. Everything is shared only between guildmates who run it, through the
game's own addon messages. There is no server: each player's addon keeps its own copy of the guild's
shared things and passes copies on to guildmates who log in later.

## Files

Load order is the `.toc`. Each feature is one module (logic) plus one UI file.

| File | What it does |
|---|---|
| `Strings.lua` | Every piece of text the player reads (`ns.L`). |
| `Core.lua` | Namespace, saved data and defaults, our own events (`ns.Listen` / `ns.Fire`), game events (`ns.OnEvent`), the error catcher (`ns.Safe`), the message log, names (`ns.Key`), version rules (`ns.Newer`, `ns.Future`), slash commands. |
| `Guild.lua` | Reads the game's guild roster. Fires `ROSTER`. |
| `Comm.lua` | The only file that sends or receives addon messages. `HI` (who has the addon). |
| `Sync.lua` | Catching up on changes an author made while you were online but missed. |
| `Alts.lua` | Linking one player's characters (both characters must say so). |
| `Roster.lua`, `Status.lua` | The roster tab's data; level, zone and what a guildie is doing (`ST`). |
| `Map.lua` | Guildies' dots on the world map and minimap (`POS`, HereBeDragons). |
| `Professions.lua`, `Data/RecipeItems.lua` | Everyone's recipes and the guild's search index (`PROF`, `IDX`). `RecipeItems.lua` is generated from the game's files: the item each recipe makes and the skill it needs (exact or estimated). |
| `Trainers.lua` | Recipe levels read from profession trainers when a guildie opens one, shared with the guild (`TRN`); they replace the estimates. Newest reading wins. No names in the messages, the saved levels or the message log (receiving addons still see who sent a message, as with any other). |
| `Requests.lua` | Craft requests and who made them (`RQ`, `CL`, `RQX`). |
| `Questions.lua` | Ask the Guild (`QQ`, `QA`, `QM`). |
| `Dungeons.lua` | Group posts, sign-ups and "I'm available" (`GRP`, `SIGN`, `ANS`, `AVL`, `DMX`). |
| `Data/LevelGuide.lua` | The leveling guide: zones and dungeons for my level and faction, dungeon quests and their chains. Local only, sends nothing. Quest lists come from `Data/LiveQuests.lua`, which reads the optional QuestieDB addon's public API and stores none of its data. |
| `Calendar.lua`, `Gather.lua` | Guild events and answers (`EVT`, `RSVP`, `EVR`, `EVM`); gathering for an event (`GTH`, `GAK`). |
| `Board.lua` | Guild info, managers, which ranks moderate each tab, streamer cards (`BRD`). |
| `Clans.lua`, `ClanMeet.lua` | Clans by race: guildies' race and roles (in `HI`, `ME`), each clan's leader rank (`BRD` kind `clr`); clan meetings (`CMT`, `CAK`, and "inv" whispers read on the organiser's side). |
| `ClanRoll.lua`, `UI/ClanRoll.lua`, `UI/ClanRollAll.lua` | The clan roll on the Clans tab's My Clan view: only the game's own roll lines (1-100, first roll, my group, the clan), ties and rerolls, past winners, history; Start / Announce lines and the one no-click "Roll over" line to party or raid chat; `CRS` / `CRE` so group members follow; the all-clans roll (its own view for the guild master and managers, laid out like My Clan: the ticked clans on the left, the roll on the right; the setup goes to each leader and locks theirs; `CRA`, `CRK`, `CRP`, `CRW`, `CRX` (cancel, or handed on to someone in a group) by whisper between the starter and each clan's leader; its own history; group members follow only their own clan's roll). |
| `ClanChallenge.lua` | Leadership challenges (`CHG`; results only from those who settle them) and second in command (`DEP`). |
| `GuildWelcome.lua` | The welcome card (`BRD` kind `wel`), posting it (`MSF`, `MSW`). |
| `Features.lua`, `UI/GMFeatures.lua` | The guild's switches (`BRD` kind `feat`): which parts are on, and whether raids are on Discord or posted in the addon. `Features.On(part)` is asked by the tabs, pop-ups and `Comm.lua`, which neither sends nor takes in messages of a part that's off. A new message type belongs in its table (`BY_TYPE`). |
| `UI/Setup.lua` | The first steps card for the guild master of a guild new to the addon. |
| `Comm.lua` whispers | Skips offline guildies, sends bulk whispers one at a time per person, and stops (and hides the game's line) when the server says they've gone. |
| `Report.lua` | `/ynm errors` (version on each error, old ones marked, `clear`) and the copyable error report in the About panel. |
| `VoiceCleanup.lua` | Proximity voice was removed in 0.22.0: puts back volumes it left turned down and deletes its old settings. |
| `Ladder.lua`, `UI/Ladder.lua` | The Ladder tab (`LAD`): each character's level times (the game's time played without AFK), kills worth XP, deaths, damage / healing / taken (damage meter), flights, longest life and time to 60, counted here and shared as one card per character unless switched off. |
| `Breakdown.lua` | The guild breakdown page's numbers. |
| `RaidFakes.lua` | Developer tool: made-up raid records for the dev console, left out of the CurseForge build. |
| `RaidTeams.lua`, `UI/RaidTeams.lua`, `tools/raidlink/` | Raids from the guild Discord's Raid-Helper bot (on for everyone, `RaidTeams.ON`): rows in the Raids list (through `RaidPlan.lua`), tagged Discord; a click opens that raid's teams page, < Back returns. Addons can't go on the internet, so the YNM Raid Link Windows app (`tools/raidlink/`, guide in its README; a PyInstaller .exe released on `raidlink-X.Y.Z` tags) on one guildie's PC reads Raid-Helper (a raid's Web View link with no key, or every coming raid with the server's API key, kept in Windows Credential Manager) and writes the tiny `YeahNahMateLink` addon's `Data.lua` (every value an escaped string or whole number, so a Discord name can't become code; `v` = its data version, which the addon checks: `LINK_MIN`/`LINK_MAX`); the addon reads its `YeahNahMateLinkData` global at log-in or /reload and checks every value. Teams = the comp's groups, split by `RaidPlan.SplitsAt` (the one rule for the list, Calendar, stats and this page: more placed than the raid holds = teams of its size). Discord names are matched to guildies by a link (by Discord id) or a guess from the name. The app holder's addon (the guild master or a manager) shares the raids with the guild, one raid per message, and the links, on the guild board's sync (`BRD` kinds `rdc`, `rdl`); only a manager's are taken, and only the guild master and managers change links. Invite (one click each) only for someone listed in that raid. |
| `RaidPlan.lua` | One raid model for the Raids tab, whatever the raid came from: the addon's own (In = placed, signed up and bench = the bench) or Discord's Raid-Helper (only while Teams is on). Teams by raid size: more placed than the raid holds = teams of size/5 groups, breaking where a group is skipped (two Barrow Deeps 10s from one sign-up); the gap rule when the raid can't be told from the title. |
| `Sim.lua`, `Probe.lua`, `ClanProbe.lua`, `IdeaProbe.lua`, `RollProbe.lua`, `LadderProbe.lua` | Developer tools (`/ynm dev ...`), left out of the CurseForge build. |
| `UI/*.lua` | The window, one file per tab, the minimap button, pop-ups (`Toast`), the whisper box. |
| `libs/` | Third-party libraries, unchanged (`libs/LIBRARIES.md`). |

Modules talk through `ns` (`ns.Calendar`, `ns.Board`, ...) and internal events: a module changes its
data, fires an event (`CALENDAR`, `BOARD`, `DUNGEONS`, ...), and the UI redraws on it.

## Messages

Prefix `YNM`. Each message is a small table, serialised with AceSerializer and sent with AceComm,
which splits long ones into pieces and throttles everything through ChatThrottleLib:

```lua
{ v = ns.PROTOCOL, t = "EVT", ... }
```

`v` is the protocol version on every message (never reuse the name). `t` is the type. Receivers drop
unknown types, newer protocols, oversized or unreadable messages, and whispers from anyone not on
their guild roster, without errors. Each module's header lists its message types and fields.

`REQ { w = ... }` asks one guildie by whisper for something big: `CAL` events, `RQS` requests, `QS`
questions, `BRD` the board, `ALT` alt links, `IDX` / `PROF` / `PROFS` recipe lists, `TRN` trainer levels, `LAD` Ladder scores, `SYNC` catch-up.

## Sharing without a server

Each guildie's addon holds a copy of the shared things per guild (`YeahNahMateDB.guilds[<guild>]`).

- **Authors.** Everything shared has an author: the player whose addon sent it (the game says who).
  Only the author changes or ends it, except where a moderator may (below).
- **Versions.** Everything carries a version: the server time it last changed. `ns.Newer` decides
  whether a message replaces what we hold: the author's own message always wins over a copy, and
  otherwise the newer version wins. `ns.Future` refuses versions from the future (an author's own get
  10 minutes of slack, copies one minute).
- **Logging in.** A guildie who logs in says `HI` to the guild. Others whisper back their own things
  (and a hello). Over the next minute the newcomer asks one random online guildie for each kind of
  data (recipe lists, events, the board, alt links, requests, questions; not always the same
  guildie) for copies of everything they hold (`REQ`), so things whose authors are offline still arrive. Copies are only accepted by whisper,
  from a guildie we asked in the last few minutes.
- **Catching up (`Sync.lua`).** The log-in `HI` carries, for each kind, the newest version, how many
  changed in the last 30 days and a checksum of those versions. Anyone already online who is behind
  asks the author for them. From three askers up, the author sends once to the guild instead of
  whispering each.
- **Tidying.** Things end (groups after 2 hours, events a week after they're over, requests after 3
  days); finished things are kept a while for history; departed guildies' things go after a full
  roster read.

## Rights

The guild master, managers (named by the guild master or a manager) and each tab's moderator ranks
(ticked on the GM tab) can edit or remove other people's things on their tab. Every reader checks
the sender against **their own** copy of the guild roster and the board, never against anything the
message claims. A moderator's removal is final; their edit beats the author's older copy.

### Known limit: relayed copies

Copies passed on by another guildie name their author in the message (`o = author`), and the reader
can't prove the author really wrote it: there's no signing, and WoW's addon API doesn't make it
practical. So since 0.39.1 a copy is never trusted with a right, or with anything that sets off a
pop-up or a guild chat post:

- Board kinds that carry a right (managers, tab ranks, the welcome and clan rank cards, the guild's switches) count in
  a copy only from the guild master or a manager, the guild info only from someone who may edit it.
  Only the kinds listed in `Board.OPEN` (streamer cards, the raid list and links) pass through anyone;
  a new kind needs a manager until it's listed. When the guildie asked for the board isn't a manager,
  an online manager is also asked for just the kinds with a right.
- An event's Important flags from a copy by someone who doesn't moderate the calendar are kept but
  marked (`imCopy`): shown, no reminders or pop-ups, until the owner, a moderator's edit or a
  moderator's own copy confirms them (an online moderator is asked). Copies say when what they pass
  on came from a copy (`ic`, `lc`), so a moderator can't confirm what they only heard second-hand.
  A raid leader named only in such a copy (`ldCopy`) can't start gatherings.
- A moderator's removal of an event, request or question, a Streamers moderator's change to a card,
  a hidden recruiter claim and a clan challenge result count in a copy only from someone who holds
  that right.

A relayer's right only counts when their addon checks its own copies (0.39.1 on, from the version in
their hello, `ns.ChecksCopies`): an older one may hold something a forged copy gave it.

What's left: a modified addon can still pass on a made-up copy of an ordinary guildie's own things (an
event, including a cancel or a move, a request, a question, a streamer card, alt links, a recruiter
claim, Ladder scores) in that guildie's name. The author's own message always beats a copy, so it lasts until they're
next online; it carries no rights and sets off no pop-ups or chat posts. Copies are only taken by
whisper from a guildie we asked. One edge: records I only heard by copy can be made to vanish, which
in a narrow case could make my client post the managers' own title card text about me when I don't
really hold the title (the text is still theirs, never the forger's).

### Known limit: new event fields and older versions

Fields added later (an important event's reminders, `im` and `an`, and its meeting place, `pl`,
`pm`, `px`, `py`) are unknown to older versions,
which leave them out of the copies they pass on. A field missing from a message therefore means
"keep what I have", never "switched off" (an updated owner always sends it, `0` / `false` when off).
Older versions don't show important pop-ups at all.

The same goes for the moderator ranks: an older version's edit has no Clans entry, so a tab missing
from that message keeps the ticks we hold.

### Known limit: weekly events and daylight saving

A weekly event happens every 7 x 24 hours after its first start, so every guildie's addon agrees on
the exact moment of each week (answers are matched to that moment). Where clocks change for
daylight saving, it shows an hour earlier or later in local time until they change back. Keeping it
at the same local time instead would make players in different time zones disagree on the moment.

## Saved data

`YeahNahMateDB` (per account): `settings`, `window`, `chars` (per character: my group, my
availability, my recipes), `guilds[<guild name>]` (everything shared, and `raidLinks`: Discord id -> character for Raids > Teams, kept on this PC), `errors` and
`log` (the last 50 errors and 300 message log lines, for bug reports), `voice` (only until `VoiceCleanup.lua` has put old volumes back).
Positions are never saved.

## Testing

See [CONTRIBUTING.md](../CONTRIBUTING.md#tests). `tests/wow_stub.lua` is the fake game; `tests/run.py`
runs each `tests/test_*.lua` in a fresh Lua; `tests/multi.py` runs several copies of the addon
against each other.
