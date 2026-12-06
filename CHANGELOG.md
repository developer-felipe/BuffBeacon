# Changelog

All notable changes to this project are documented in this file.

## [0.1.3] - 12-05-2026

### Changed

- Edit Mode opened during combat now shows the rows and the options panel as soon as combat ends, without reopening it.
- A buff lost during combat shows as missing right when combat ends, about 2 seconds sooner than before.
- `/bb perf` breaks the addon's time down by part.

## [0.1.2] - 12-05-2026

### Added

- New class buffs: Thorns, paladin auras, Shadowform, Shadowguard, Touch of Weakness and Soul Link.
- Situational buffs that only warn where they matter: Unending Breath and Water Breathing underwater, Water Walking while swimming.
- Optional class buffs that only warn once placed in a row: Dampen and Amplify Magic, Shadow Protection, Fear Ward, Detect Invisibility, Demonic Sacrifice, Righteous Fury and Nature's Grasp.
- `/bb perf [sec]` measures the addon's CPU and memory with the game's own addon profiler.

### Changed

- "Minimum opacity" is replaced by "Bar opacity", per row and in Appearance.
- Row sound repeat goes up to 30 seconds, in 1-second steps.
- The Edit Mode options panel moved to a new position, right under other panels placed beside the Edit Mode window.

## [0.1.1] - 11-30-2026

### Added

- Optional movement diagnostics to help investigate row and icon behavior.

### Changed

- Unified Edit Mode controls, compatible with Vanilla Party Buffs.
- Improved icon animation performance and row editor layout.
- Clarified default sound settings and individual row overrides.
- Removed the legacy `/br` and `/buffreminder` commands. Use `/bb` or `/buffbeacon`.

### Fixed

- Invisible or faded icons no longer cast their spell or item when clicked, in or out of combat, and show no tooltip until they render again.
- Each row now plays a single sound for all its warnings, instead of one per buff.
- Row sound repetition now updates correctly when its interval changes.
- Sound previews respect single playback and stop when navigating away from their settings.
- Selecting a sound no longer starts playback automatically.

## [0.1.0] - 11-30-2026

### Added

- Buff reminders and cooldown tracking for spells, racials and items.
- Visual and sound alerts for expiring buffs and ability readiness.
- Independent tracking rows with drag-and-drop editing and native Edit Mode integration.
- Contextual visibility for reminders.
- Character-specific settings with personal, shared and preset profiles.
- Cross-class profile loading that preserves compatible layout and settings.
- Options window with preview and native AddOns panel access.
- English and Spanish interface.
- Project documentation and contribution guide.
