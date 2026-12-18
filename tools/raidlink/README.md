# YNM Raid Link

A small Windows app that brings your guild's **Raid-Helper** raids from Discord into the
**Yeah Nah Mate** addon, so raiders can see the teams in game on the **Raids** tab.

WoW addons can't go on the internet, so Raid Link does that part: it reads your guild's raids from
Raid-Helper and puts them in a tiny addon (YeahNahMateLink) inside WoW's folder. Yeah Nah Mate reads
them when you log in.

**Only one person in the guild needs it**, usually whoever runs the raids. Yeah Nah Mate shares the
raids with everyone else in the guild, in game. Everyone else just needs Yeah Nah Mate.

![The Raids page](../../docs/images/raidlink-raids.png)

**Download:** [the latest Raid Link on GitHub](https://github.com/zacslip/yeahnahmate/releases?q=raidlink)
(look for **YNM-Raid-Link-X.Y.Z.exe** under Assets).
Needs Windows 10 or 11, WoW Forever and [Yeah Nah Mate](https://www.curseforge.com/projects/1795554).

## Install

1. Download **YNM-Raid-Link-X.Y.Z.exe**. If your browser says it isn't commonly downloaded, choose
   **Keep**.
2. Open it. The app isn't code-signed yet, so Windows may show a blue box, "Windows protected your PC".
   Click **More info**, check the app is **YNM-Raid-Link-X.Y.Z.exe**, then **Run anyway**. Only download
   it from the GitHub page above.
3. Click **Install**. No admin needed: it goes in your own programs folder, with a Start menu shortcut
   (and a desktop one if you leave that ticked). Raid Link opens. You can delete the file you downloaded.

## Set up (once)

![The Set up page](../../docs/images/raidlink-setup.png)

1. **Find WoW Forever.** Raid Link usually finds it by itself and shows a ✓. If it doesn't, click
   **Choose folder** and pick the **_forever_** folder inside your World of Warcraft folder.
2. **Bring in your raids.** If someone who runs your Discord server gave you a Raid-Helper API key,
   paste it and click **Save key**. No key? Skip this.
3. Click **Finish**.

Then add one raid:

- In Discord, find one of your guild's raid posts made by Raid-Helper and click **Web View** on it. The
  raid opens in your browser: copy the address from the top.
- In Raid Link, paste it in the box on the **Raids** page and click **Add raid**.

With the key, that one raid tells the app which Discord server is yours, and from then on it finds every
coming raid by itself. Without the key, add each raid by its link the same way.

**The first time only:** quit WoW fully and start it again, so it finds the new addon. After that, new
raids show up whenever you log in or reload. In Yeah Nah Mate, open the **Raids** tab.

## Every day

- While Raid Link is open it reads Discord again every 30 minutes (Settings: every hour or every 2 hours
  instead). **Read now** reads straight away; a gold bar shows while it's reading.
- In WoW, the new raids show the next time you log in or reload. Your Yeah Nah Mate then shares them
  with the guild.
- **Send to WoW** on a raid's card leaves that raid out of WoW. Settings > **Raid channels** leaves out
  a whole Discord channel's raids (for example another region's).

![The Settings page](../../docs/images/raidlink-settings.png)

**Settings** also has:

- **Keep running in the system tray** (off at first): closing or minimising the window keeps Raid Link
  reading, as a crest by the clock. It never pops up by itself. Click the crest to open it; right-click
  it to quit.
- **Start when I sign in to Windows**.
- **WoW Forever folder**, if WoW moves.
- **Updates**: Raid Link checks GitHub every day (or every week, or never) and tells you on the Raids page
  when there's a new version. Click **Install now**. It never installs anything without your click.
- **Remove Raid Link**.

## Is it safe?

- **It only reads.** Raid Link never changes anything in Discord or Raid-Helper.
- **Where it connects:** Raid-Helper (raid-helper.xyz) to read your raids, and GitHub to
  check for a new version of the app. Nowhere else. It sends nothing about you or your PC, only the
  requests for your raids (with the API key, if you saved one) and for the latest version.
- **The API key** is kept locked in Windows Credential Manager on this PC, never in a file, and only ever
  sent to Raid-Helper. It's kept out of the app's log. Don't share it with anyone.
- **What's kept on your PC:** the raids (in WoW's YeahNahMateLink addon folder), the settings and a log
  (in your user's AppData\Local\YNMRaidLink, a week of log kept), and the key (Credential Manager).
- **What goes into WoW:** only the raids' titles, times, descriptions, leaders and who signed up, written as plain
  data. A name on Discord can never turn into code in the game.
- **Updates** come only from this project's GitHub releases. Each download must match the fingerprint
  (SHA-256) published with it and be a real Windows program, or it's thrown away.
- **It's open source** (MIT licence): every line is in this folder, and each download is built by GitHub
  from this code. About > **Licences** in the app lists the parts it's made with.

## Remove it

In Raid Link: **Settings**, **Remove Raid Link**. Or in Windows: **Settings**, **Apps**, **Installed
apps**, **YNM Raid Link**. It takes away the app, its shortcuts, the API key, its settings and logs, and
(ticked by default) the raids in WoW. Yeah Nah Mate itself stays. Nothing in Discord or Raid-Helper
changes.

## When something's wrong

- **The raids don't show in WoW.** The first time, WoW needs a full restart (quit it, start it again).
  After that, log in again or reload. Check Yeah Nah Mate is installed in the same WoW Raid Link
  shows on Settings > WoW Forever folder.
- **"Couldn't find WoW Forever."** Settings > **WoW Forever folder** > **Choose folder**, and pick the
  _forever_ folder inside World of Warcraft.
- **"Couldn't save the raids into WoW's folder."** Something is stopping Raid Link writing there: the
  folder may be read-only, or an antivirus may be blocking it. The message names the folder.
- **"Raid-Helper isn't answering."** Check the internet. If that's fine, Raid-Helper may be down for a
  while; the app keeps trying by itself.
- **"Raid-Helper didn't accept the key."** Ask whoever runs your Discord server for a new one.
- **Anything else:** About > **Open log folder** shows what happened (no key in it). Raise it in the
  Yeah Nah Mate thread on the guild Discord, or open an issue on GitHub.

## For developers

Python 3.12 or newer on Windows; nothing else to install for the app itself (Tk comes with Python).

    python tools/raidlink/raidlink.py               the window
    python tools/raidlink/raidlink.py add <link>    one raid, without the window (also refresh, find,
                                                    watch, list, remove <id>, key / key set / key clear)
    python tools/raidlink/test_raidlink.py          the tests (pip install lupa first; no internet used)

The WoW folder comes from Battle.net's records, or `WOW_FOREVER=<the _forever_ folder>`. The .exe is
built by `build.py` (PyInstaller, pinned by hash in `build-requirements.txt`) and released by
`.github/workflows/raidlink.yml` when a `raidlink-X.Y.Z` tag is pushed (X.Y.Z must match `VERSION` in
`raidlink.py`). How the parts fit: the top of each file says what it does and why.
