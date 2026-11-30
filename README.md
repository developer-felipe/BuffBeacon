# Buff Beacon

![WoW Forever](https://img.shields.io/badge/WoW-Forever-c79c6e)
![Interface](https://img.shields.io/badge/interface-16001-blue)
![Version](https://img.shields.io/badge/version-0.1.0-brightgreen)
[![Author](https://img.shields.io/badge/author-developer--felipe-c79c6e)](https://github.com/developer-felipe)

Buff Beacon reminds you of missing or expiring class buffs in WoW Forever, with icons, countdowns and optional sound alerts. It also tracks spells, racials and items in rows you place anywhere on the screen.

## Language version
- [English](README.md)
- [Español](README_ES.md)

The addon picks its language automatically from your WoW client language: Spanish clients (esES, esMX) get Spanish, every other client gets English. You can also choose a language in the options; changing it reloads the UI.

## Download
Get the [latest release](../../releases/latest) (`BuffBeacon-x.y.z.zip`) and follow the installation guide below.

## Install
**Requirements:** WoW Forever (Interface 16001). Compatibility with other clients has not been validated.

1. Unzip the file.
2. Copy the `BuffBeacon` folder to:

```
World of Warcraft/_forever_/Interface/AddOns/BuffBeacon/
```

3. The folder must be named exactly `BuffBeacon`, the same as the `.toc` file. Keep the included `Libs/` and `Art/` folders.
4. Log in, or type `/reload` if the game is already running.

## Features

- Tracks **class buffs, spells, racials and items**.
- Warns about missing or expiring buffs and shows when tracked abilities or items become ready.
- Displays active-effect duration and cooldown progress.
- Organizes tracked entries in independent rows with drag-and-drop editing.
- Integrates row positioning with native Edit Mode.
- Provides visual and sound alerts with contextual visibility.
- Saves settings per character and supports personal, shared and preset profiles.
- English and Spanish interface.

## Slash Commands

| Command | Description |
|---------|-------------|
| `/bb` or `/buffbeacon` | Open the options panel |
| `/bb test` | Toggle the reminder preview |
| `/bb sound` | Preview the selected alert |
| `/bb reset` | Restore the current character's defaults outside combat |
| `/bb help` | Show the available commands |

The panel is also available under Options > AddOns > Buff Beacon.

## Information

- Buff reminders follow aura duration; tracked abilities and items use their cooldown to indicate readiness.
- Profiles from another class restore the layout, items and settings while omitting that class's spells and buffs.
- Profile loading and restoring defaults are unavailable in combat.
- To report a problem, open an [issue](../../issues) with reproduction steps and the affected spell or item.

## Contribution

Contributions are welcome: open a Pull Request on GitHub.

**Want to add your language?** See [CONTRIBUTING.md](CONTRIBUTING.md) for the step-by-step guide.
