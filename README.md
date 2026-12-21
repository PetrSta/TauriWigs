# TauriWigs

**TauriWigs** is a version of [LittleWigs](https://github.com/BigWigsMods/LittleWigs) customized for TauriWoW.

> **Disclaimer:** This is an unofficial, community-made project. It is not affiliated with or endorsed by the BigWigs team, TauriWoW or Blizzard Entertainment.

---

## What is this?

LittleWigs is a collection of boss mods for 5-player dungeons that runs as a plugin for [BigWigs](https://github.com/BigWigsMods/BigWigs). It shows timers, alerts and warnings for boss abilities.

The original LittleWigs is built for official Blizzard servers, so some modules do not work properly on private servers like TauriWoW. Spell IDs, combat log events and encounter behaviour can differ. TauriWigs aims to fix that.

## What's different from LittleWigs?

- **Adjusted timers:** Boss ability timers were tuned using Transcriptor logs recorded during fights on TauriWoW.
- **New tracked abilities:** Abilities that the original modules don't track were added, for example:
  - **Thunderstrike** from the Valarjar Thundercaller (Halls of Valor)
  - **Defeaning Screech** from the Felsworn Myrmidon (Vault of the Wardens)
  - **Grievous Rip** from the Frenzied Nightclaw in (Darkheart Thicket)
  - ...and more

## Installation

1. Download the project: click **Code → Download ZIP** on the repository page (or use a file from the [Releases](../../releases) page, if one is available).
2. Extract the archive.
3. Back up and delete all old BigWigs and LittleWigs folders.
4. Copy-paste all new BigsWigs and LittleWigs folders into:

   ```
   World of Warcraft\Interface\AddOns\
   ```

   > **Note:** If you already have BigWigs or LittleWigs installed, back them up first. The files from this project may overwrite them, and you should not run the original LittleWigs alongside TauriWigs.

4. Restart the game.
5. On the character selection screen, open **AddOns** and check that BigWigs and LittleWigs are enabled.

## Usage

Once installed, the modules load automatically when you enter a supported dungeon. Open the BigWigs options with:

```
/bigwigs
```

From there you can configure alerts, sounds, bars and messages for each boss.

To test the alerts outside a dungeon, use BigWigs' test mode:

```
/bwtest
```

## Reporting bugs

Found a module that doesn't work correctly, such as a wrong timer or a missing alert? Please [open an issue](../../issues) and include:

- The dungeon and boss (or mob) involved
- What went wrong and what you expected to happen
- A Transcriptor log of the fight, if you have one

## License

TauriWigs is based on BigWigs and LittleWigs and is distributed under the same license as the upstream projects. See the `LICENSE` file in this repository, or the [upstream repository](https://github.com/BigWigsMods/LittleWigs) for the full terms.
