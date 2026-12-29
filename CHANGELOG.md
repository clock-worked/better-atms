# Changelog

## 1.2.3 - 2026-12-29

- An ATM no longer shows the original screen the first time you use it when a
  script had just asked the game about something that does not exist, or when
  another mod has hooked the same game function.
- `vise.log` tells why an original ATM screen opened, and what our page is drawn with.

## 1.2.2 - 2026-12-27

- New pictures of the Deposit page and the keypad. The mod itself works the same
  as 1.2.0. There is no 1.2.1.

## 1.2.0 - 2026-12-27

- LB and RB, or Q and E on the keyboard, are shown at both ends of the digits.
  They already picked the digit without leaving the amount; now you can see it
  where you look. The "Digit -" and "Digit +" hints at the bottom, which said the
  same, are gone.
- The amount can be typed: with the number keys (Backspace takes the last digit
  back), or on a keypad on the ATM's screen (Y on the controller, F on the keyboard)
  that also has the most you can move.
- The texts follow the game's language: French, German, Italian, Spanish,
  Portuguese (Brazil), Polish, Russian, Korean, Japanese and Chinese (simplified
  and traditional), besides English. All but French need a VISE that can draw
  their letters, such as 1.0.0; with an older one they stay in English.
- A settings page in the pause menu, with [Mod Settings](https://github.com/clock-worked/mod-settings)
  installed: Better ATMs on or off, the starting digit, and whether deposits start at
  everything or $0. It is optional: without it these are on, 100 and everything.
- Page Down is remembered after a restart. Before, the mod was always on again.

The buttons at the digits, typing the amount and the French texts are by
[JGtm](https://github.com/JGtm).

## 1.1.1 - 2026-12-24

- One press of a button no longer counts twice. When the game passed a press on
  only after the button was let go, left on the Deposit page moved two steps.

## 1.1.0 - 2026-12-24

- Knows 15 kinds of ATM from the start instead of 4. Before, a
  new kind (Fleeca, Maze Bank, Lombank, Leonida and the ones inside banks among
  them) showed the original screen the first time you used it.
- An ATM the mod cannot draw on keeps the original screen instead of not opening.

## 1.0.2 - 2026-12-23

- The Transactions page no longer fills with "Unknown $0". The game keeps a
  separate list for the Chapter 1 family fund, and the mod could show that one,
  empty places included, instead of your account. It now picks the list whose
  last balance is what is in your bank.

## 1.0.1 - 2026-12-22

- The camera is where the original ATM has it from the first visit. In 1.0.0 it
  was a little off until the original ATM had been used once.
- The Deposit page now says why nothing can be deposited: the bank account is
  full, there is no cash, or the account cannot be read. Before, the amount just
  stayed at $0.
- The mod is now one folder, `packages/atm_mod`. If the files of 1.0.0 are still
  there, VISE uses the new folder and leaves them out.

## 1.0.0 - 2026-12-22

First public release.

- New deposit and withdraw pages: pick a digit (1, 10, 100, 1K, 10K, 100K) and
  count the amount up or down by it.
- Shows what will be left in your bank or wallet before you confirm.
- Deposits start at the most you can deposit.
- Transactions page with the game's own list, names and pictures.
- Uses the game's own ATM prompt, walk-up, animation, sounds and closing page.
- Controller and keyboard support. Other controls are blocked while you are at the ATM.
- Page Down switches between Better ATMs and the original ATM.

### Known issues

- After about 8 seconds at the ATM the character plays the leaving animation
  early, behind the screen. The screen stays open and works; there is just no
  leaving animation when you close it.
