# Better ATMs

GTA VI single-player mod (runs through [VISE](https://github.com/letilav0/VISE)).

![Better ATMs](docs/images/thumbnail.jpg)

**Download:** see [Releases](../../releases) or gta6-mods.fr. &nbsp;•&nbsp; [Install](#install) &nbsp;•&nbsp; [Controls](#controls) &nbsp;•&nbsp; [Changelog](CHANGELOG.md)

**Author:** clock-worked, on LibertyCity as [Clock_work](https://libertycity.net/user/Clock_work/). ViceMods verification: `VM-UHA35Z`

The ATMs in GTA VI make you hold a button and hope you stop at the right number.
Better ATMs lets you pick the exact amount in a few presses. Same machine, same look,
same animation, much less hassle.

| The original | Better ATMs |
| :---: | :---: |
| ![The original withdraw screen](docs/images/before.jpg) | ![The Better ATMs deposit screen](docs/images/after.jpg) |

![The keypad on the ATM's screen](docs/images/keypad.jpg)

## What it does

- **Exact amounts, fast:** pick a digit (1, 10, 100, 1K, 10K or 100K) and count the amount up or down by it.
- **Or type it:** with the number keys, or on a keypad on the ATM's screen.
- **See what is left:** your remaining balance or cash updates before you confirm.
- **Deposit it all:** deposits start at the most you can deposit.
- **Says what is wrong:** the Deposit page tells you when your account is full or you have no cash.
- **Your real transactions:** the game's own list, with its names and pictures.
- **Knows its ATMs:** 15 kinds from the start, from street corners to bank lobbies.
- **11 languages:** English, French, German, Italian, Spanish, Portuguese (Brazil), Polish, Russian, Korean, Japanese and Chinese. It follows the language of the game.
- **Feels original:** the game's own prompt, walk-up, animation and sounds, drawn on the ATM's own screen.
- **Switch any time:** Page Down brings the original ATM back. The mod remembers it.

## Settings (optional)

With [Mod Settings](https://github.com/clock-worked/mod-settings) installed, this mod gets a page in the pause menu:
- **Use Better ATMs:** on or off, also from a controller
- **Starting digit:** 1, 10, 100, 1K, 10K or 100K
- **Deposits start at:** everything or $0

Without it, you start at 100 and deposits start at everything.

![The settings page](docs/images/settings.jpg)

## Requirements

- GTA VI build **1.0.2.1** on PC. On another build the plugin does nothing.
- [**VISE**](https://github.com/letilav0/VISE/releases/latest) **0.9.7 or newer**, with its Luau scripts.
- ViceHook is not needed.

Tested on Windows with VODKA and VISE 0.9.7 and 0.9.9. Other runners that VISE supports may
work but have not been tested. The game, the runner and VISE are not included.

## Install

> **Back up your save first.** This mod moves in-game money between your wallet and bank.

1. Install VISE 0.9.7 or newer and start the game once to check that it works.
2. Close the game.
3. Extract the zip into the folder with your launcher's `.exe` (VODKA: the folder with
   `vodka.exe`; LMB: the `bin` folder). You should now have `packages/atm_mod/vise.mod.json` there.
4. Start the game and use any ATM.

Do not put it in the `mods` folder: that one is not for VISE mods.

**Optional:** install [Mod Settings](https://github.com/clock-worked/mod-settings) to change this mod's settings in the pause menu. The mod works without it.

**Update:** close the game, delete `packages/atm_mod` and extract the new version.

**Update from 1.0.0:** first delete its files: `plugins/atm-mod.asi`, `scripts/atm_mod.luau`,
all `scripts/lib/atm_*.luau` files and the `Better ATMs` folder.

**Turn off:** move the `atm_mod` folder to `packages/.disabled`.

**Uninstall:** close the game and delete `packages/atm_mod`.

## Controls

| | Controller | Keyboard |
| --- | :---: | :---: |
| Move / change the amount | D-pad | Arrow keys |
| Previous / next digit | LB / RB | Q / E |
| Type the amount | Y opens a keypad | 0-9, Backspace erases, F opens a keypad |
| Select | A | Enter |
| Back | B | Backspace |
| Better ATMs on / off | - | Page Down |

## Not working?

- **The original ATM shows up:** the mod may be off. Press Page Down to turn it on; it remembers this, also after a restart.
- **Nothing changed at all:** open `vise.log`, next to your runner. It should have the lines
  `atm-mod: ready` and `ATM: custom ATM script loaded`. If not, check your VISE version and
  the folder from step 3.
- **Still stuck:** open an issue with your runner, your VISE version and the lines in `vise.log`
  that contain `atm-mod` or `ATM:`.

## Known issues

- After about 8 seconds at the ATM the character plays the leaving animation early, behind
  the screen. The screen stays open and works.
- Languages other than English and French need a VISE that can draw their letters, such as 1.0.0. With an older one the texts are in English. Native speakers have not checked the translations; corrections are welcome in `scripts/lib/atm_words.luau`.

## How it works

1. A small plugin (`src/atm_mod.cpp`) holds back the original ATM screen, and leaves the
   prompt, walk-up and animation to the game.
2. Luau scripts (`scripts/`) draw the new screen on the ATM itself and read the buttons.
3. Bank money only moves through the game's own bank transactions, so the account limit still counts.

Everything happens while the game runs. No game file is changed.

## Build it yourself

Needs Visual Studio with C++ (its path is in `build.cmd` and `tests/package.cmd`), Python and:

- the VISE source in `../vise-src`, or anywhere else with `VISE_SRC` set to it
- `luau.exe` and `luau-compile.exe` from [Luau's releases](https://github.com/luau-lang/luau/releases) in `tools/`
- this repository two folders below the runner's (`<runner>/dev/atm-mod`): the checks use
  VISE's shared scripts and validator from there

```
.\check.cmd          every check: scripts, plugin and package, without the game
.\check.cmd quick    only the scripts
python package.py out   puts the release zip in dist
```

To run the quick checks on every commit: `git config core.hooksPath hooks`

## License

[MIT](LICENSE) for the code. Unofficial, free fan project for single-player. Not affiliated
with or endorsed by Rockstar Games or Take-Two Interactive.
