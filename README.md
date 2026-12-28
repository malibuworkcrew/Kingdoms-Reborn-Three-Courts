# Three Courts

**Kingdoms Reborn** · v2.0.0-beta.1 · Steam 21894337 • save format 253.260211

[**Download this release**](../../releases/tag/v2.0.0-beta.1) · [Latest downloads](../../releases) · [Change history](CHANGELOG.md) · [Report an issue](../../issues/new/choose)

**Experimental prerelease**

Play Sogdians, Karelians and Nanyue using three extra lobby choices, a standalone picker and optional boosted founding bonuses.

## First steps in the game

Sogdians use Emirates rules and get 350 coins plus a Trading Post. Karelians use Norsemen rules with a Forester, Wood Crate and Industry Wild Card. Nanyue use Shogunate rules with two Food Wild Cards and a Sustainability Book. Found one town, leave three card slots free and make a manual save. Exit and run Founding.cmd once on the host. Load the new copy.

Open the included guides locally after extracting the ZIP. [Court guide](assets/Court-guide.txt)

## Before installing

- **Target build** — Steam 21894337 • save format 253.260211
- **Requirements** — [UE4SS 4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases) separately for lobby integration. Windows PowerShell 5.1 for the standalone picker. Setup uses [Python 3.10 or newer](https://www.python.org/downloads/). No Python packages are needed.
- **Saves** — Use a fresh campaign. Keep the original save. Reapplying bonuses to a later descendant can duplicate rewards. Make a separate manual save before changing mods.
- **Multiplayer** — Match both PCs. Only the host creates the bonus save. Rejoin the new copy.
- **Conflicts** — Use only one edition. Remove the v1 overlay before v2. Avoid competing localization or faction picker mods. Automatic checks cannot detect every gameplay conflict.

## Windows

1. Close the game. Under Releases → Assets download **Three-Courts-v2.0.0-beta.1.zip** and choose Extract All. Keep the entire extracted folder together outside the game.
2. Double-click `Install.cmd`. If Python is missing, the launcher can offer a per-user installation through Windows Package Manager.
3. Check that setup reports success. If asked to choose an installation, select the game folder containing `KingdomsReborn.exe`. Drag that folder onto the installer to specify it directly.

To check the download in PowerShell use `Get-FileHash ".\Three-Courts-v2.0.0-beta.1.zip" -Algorithm SHA256`. Compare the full digest with the accompanying .sha256 file.

### Linux and macOS

This build requires Windows for the game hooks or PowerShell tools. Linux, Proton and macOS are unsupported. The shell entry points report that limitation without changing the game.

## Customize

Edit `config/settings.json` before the first installation. On subsequent runs the saved copy at `~/.game-mod-settings/courts/settings.json` takes priority. The tilde means your user folder. Edit that file while the game is closed and run setup again. To apply a new configuration explicitly, run `.\Install.cmd --config ".\config\settings.json"` from PowerShell. Use JSON values and double quotes for text. Invalid values cancel setup. Switch a feature off with `false` where offered. Guides show default values.

| Setting | Default | Allowed | Effect |
|---|---|---|---|
| `hotkeys` | `true` | true, false | Enable 7, 8 and 9 in the faction panel. Mouse selection remains. |

## Upgrade or remove

Extract a new release to a fresh folder. Close the game and run the new installer. Backups of replaced versions go in `.mod-backups` under the selected folder. Removal moves the verified mod there. Existing untracked copies and edited files block replacement. If migrating from a personal build with no receipt, move that mod outside the game first and transfer settings manually. Keep unknown files and other mods intact.

Close the game and double-click `Uninstall.cmd` or run `.\Uninstall.cmd`. To remove personal settings too, run `.\Uninstall.cmd --purge-config`. Any separate loaders, backups and saved progress stay in place. Use a pre-mod save for rollback.

## Known issues and testing

The courts inherit parent buildings, models and rules. Three-Courts.cmd can update your local lobby profile with a backup. Live a Little defaults on in Founding.cmd and raises coins to 455 or adds a card. Uncheck it for standard grants.

Offline checks include source and configuration validation, ZIP verification, and installation and removal in an isolated Windows test folder. No live game or multiplayer test was performed for this repack.

**Next test** — Verify lobby selection, save loading and multiplayer rejoin.

## Troubleshooting

- If setup cannot find the game, run it once and close it. Select the game folder containing `KingdomsReborn.exe`.
- If verification fails, extract a fresh matching release. Check for duplicates, competing mods and a changed game build.
- If the feature is missing, check that the game loaded the mod and its dependencies. Use a temporary save to isolate conflicts.
- [Submit a bug report](../../issues/new/choose) with version, load order, expected behavior and steps to reproduce. Redact personal paths and account details.

## Credits and source

Created with AI assistance. Original code is MIT licensed. The code license excludes artwork, audio, game content, trademarks and third-party tools. Included original media is supplied for use with this mod. Assets referenced by game ID come from the player’s installation. Thanks to the UE4SS contributors. [Game community](https://steamcommunity.com/app/1307890/discussions/) · [License](LICENSE)

From a source checkout run `python -B -m unittest discover -s tests` and `python scripts/pack.py v2.0.0-beta.1`. The ZIP and checksum appear in `dist`. Install from the player ZIP for generated content. See [maintenance notes](MAINTAINING.md).
