<img src="logo-400.png" width="200" align="right" alt="Winged slot machine with three hammers">

# Unsealed Wrath Sounds

A World of Warcraft: Forever addon for Retribution Paladins. It plays a different sound depending on how well **Unsealed Wrath** procs.

White hits store up to three Echoes of your active Seal. When you release Echoes of Command with another Seal, each one rolls for its own proc. The addon counts them:

| Tier | When | Default sound |
|---|---|---|
| 0 | no proc | jackpot fail |
| 1 | 1 proc | cash register |
| 2 | 2 procs | coins |
| 3 | 3 procs | jackpot bell and coins |
| 4 | 3 procs and Windfury | jackpot bell, coins and fanfare |

## Features

- Three sound packs: Casino (sounds from the game), Slot Machine and Bells
- Pick any sound for each tier, including sounds other addons share through LibSharedMedia
- Runs only while you know the talent

The options are available in English and German.

## Installation

Copy the files into `World of Warcraft/_forever_/Interface/AddOns/UnsealedWrathSounds` and restart the game. The folder must have exactly this name.

## Commands

| Command | Effect |
|---|---|
| `/uws` | opens the options |
| `/uws test 0` to `/uws test 4` | plays the sound of a tier |
| `/uws status` | shows how often each tier came up |
| `/uws debug` | prints every release to chat |

## How it works, and its limits

WoW: Forever does not give addons a combat log. The addon therefore uses your own Seal casts, your weapon swings, and the Holy hits on your target right after a swing.

- Replayed against five real combat logs (300 releases), it found the exact tier in about 90 % of cases.
- Holy damage from other players that lands at the same moment can raise the count by one.
- Windfury can only be detected when you switch to Seal of Righteousness or Seal of Fury.

## License

Everything in this project, including code, sounds and logo, is released into the public domain under [The Unlicense](LICENSE). You may use, change, share and sell it for any purpose, with no conditions.

---

**Deutsch:** Das Addon spielt je nach Anzahl der Procs von Unsealed Wrath einen anderen Sound, von „Verloren“ bis zum Jackpot mit Windfury. `/uws` öffnet die Einstellungen. Jeder darf mit dem Addon machen, was er will, ohne Bedingungen.
