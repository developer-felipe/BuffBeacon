# Contributing to Buff Beacon

Thanks for helping! The easiest way to contribute is **adding a translation**. The interface texts are grouped in one file, with English as the reference.

## Add a new language

Every language has a table in [`Locales.lua`](Locales.lua). English (`EN`) is the reference, and anything you do not translate falls back to English, so a partial translation is fine.

### 1. Find your locale code

Use the code of the WoW client language you want to translate:

| Code | Language | Code | Language |
|------|----------|------|----------|
| `deDE` | German | `ptBR` | Portuguese (Brazil) |
| `frFR` | French | `ruRU` | Russian |
| `itIT` | Italian | `koKR` | Korean |
| `esES` / `esMX` | Spanish (already done) | `zhCN` / `zhTW` | Chinese |

You can check your own client's code in game with `/dump GetLocale()`.

### 2. Create the file

1. Make a working copy of [`Locales.lua`](Locales.lua). The translation is added to this existing file.
2. Copy the `EN` table into a new local table with a clear name for your language.
3. Translate the text between the quotes. Do not change the names on the left of the `=` sign or placeholders such as `%s`, `%d` and `%g`.
4. Delete any entries in the new table you do not want to translate. Save the file in UTF-8.

### 3. Register the file

The existing `Locales.lua` entry in [`BuffBeacon.toc`](BuffBeacon.toc) already loads the translations. Register the new table inside `Locales.lua`:

1. Add your locale code and table to `ns.LOCALES`. Multiple codes may use the same table.
2. Add the language name and code to `ns.LANGS` so it appears in the options.
3. Update `ns.SetLocale` to recognize the new client locale automatically. Keep the English fallback.

Optionally add a translated description line, for example `## Notes-ptBR: ...`, next to the other `Notes-` lines in the manifest.

### 4. Test it in game

1. Copy the `BuffBeacon` folder to `World of Warcraft/_forever_/Interface/AddOns/`.
2. Open `/bb` and select your language. The UI reloads; use `/reload` if it does not.
3. Open Options > AddOns > Buff Beacon and the `/bb` window. Check that texts, tooltips, dropdowns and search results fit.
4. Select Automatic to go back to the game language.

The language selector lists the languages registered in `ns.LANGS`.

### 5. Send it

- **With GitHub:** fork the repo, edit `Locales.lua`, and open a Pull Request.
- **Without GitHub knowledge:** open an [issue](../../issues) and paste your translated table with its locale code. We will add it for you.

## Aura names

Buff, debuff and spell names come from the game client. Translate the interface keys in `Locales.lua`; keep spell IDs and aura-filter identifiers unchanged.

## Other contributions

- **A reminder is missing, a sound alert is wrong, or a row behaves incorrectly:** open an [issue](../../issues) with reproduction steps, addon and client versions, character class, relevant settings, and whether it happened in combat, after a reload or in Edit Mode. Include a Lua error or a screenshot if available.
- **Code:** `BuffBeacon.lua` holds buff and cooldown tracking, rows, sounds and commands; `UI.lua` defines options using `Libs/VPBUI/`. Reuse existing helpers, use Latin American Spanish names for new identifiers, preserve saved-data compatibility and remove obsolete code. Keep UTF-8 text, check Lua syntax and test the affected behavior in WoW Forever before submitting. Profile handling lives in `Perfiles.lua`; file-based presets are in `PerfilesPredefinidos.lua`.
