# Yeah Nah Mate

A guild addon for **WoW Forever**: your guildmates on the map, a levelling roster, guild dungeon
groups, a guild calendar, who can craft what, and questions and answers. Made in the
WoW Forever guild *Loktar Yeah Nah*; it works for any guild.

Everything is shared only with your guildmates who also run the addon, through the game's own guild
messages. Nothing goes to other players or any website. You choose whether your position and
professions are shared, and can turn it off any time.

**Download:** [CurseForge](https://www.curseforge.com/projects/1795554) · Open in game with `/ynm`.

![The Home tab](docs/images/home.jpg)

## What it does

- **Map**: guildies as class-coloured dots on your world map and minimap.
- **Roster**: who's online, their level, zone and what they're doing; who's near your level.
- **Dungeons**: post a group or mark yourself available; guildies sign up by role; the leader invites with a click.
- **Calendar**: guild events with Going / Maybe / Can't, roles, reminders, and gathering the guild onto one layer.
- **Professions**: who in the guild can make what, even when they're offline; craft requests.
- **Ask**: questions to the guild with quest, item and dungeon links; the asker ticks the answers that helped.
- **Ladder**: how long each of your levels took next to the fastest guildies, and boards for fastest to 60, kills, damage, healing, deaths and more. Sharing can be switched off in Settings.
- **Streamers, Info**: guildies' Twitch cards, the officers' message and Discord invite.
- **GM tab**: turn the parts your guild doesn't use off, name managers, pick which ranks moderate each tab,
  and set a welcome in guild chat for new members.
- **Raids from Discord**: if your guild organises raids with Raid-Helper on Discord, the free
  [YNM Raid Link](tools/raidlink/README.md) app (Windows, on one person's PC) brings them into the
  Raids tab, teams and all, for the whole guild.

![The Dungeons tab](docs/images/dungeons.jpg)

## How it's made

Yeah Nah Mate is designed, tested and run by zacslip for a real guild. Most of the code was written
with Claude (Anthropic's AI) in [Claude Code](https://claude.com/claude-code); commits made that way
end with a `Co-Authored-By: Claude` line. Every change is checked by the offline tests and in game
before it's released.

## Contributing

Bug reports, ideas and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for setting
up (Python and `pip install lupa`; no WoW needed for the tests), the rules every change keeps, and how
changes get in. How it works inside: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). What changed in
each version: [CHANGELOG.md](CHANGELOG.md).

## Licence

MIT, see [LICENSE](LICENSE). Bundled libraries keep their own licences, see
[YeahNahMate/libs/LIBRARIES.md](YeahNahMate/libs/LIBRARIES.md). The leveling guide's dungeon quest
lists read from [QuestieDB](https://github.com/Questie/Questie), an optional dependency that isn't included
and keeps its own licence.
