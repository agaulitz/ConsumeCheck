# ConsumeCheck

A tiny consumable tracker for WoW Forever.

![The ConsumeCheck tracker listing flasks, elixirs, food and main hand as missing](images/tracker-full-names.png)

- Scans your bags for elixirs, flasks, buff food and weapon oils/stones
- Shows which buffs are on, time left and what's missing
- Food and drink that stack with your normal food buff, like Dragonbreath Chili and alcohol, get their own row
- Choose when it shows: solo, party and/or raid
- Add anything it misses by item ID
- Carrying a lot of consumables? Turn off auto scan for that character and track only what you pick
- Optional: click a row to use the item, out of combat only. A click is blocked while more than half of the buff is left (adjustable), and Shift-click overrides that
- Collapses to a small "-": red = something missing, green = all good
- Type `/cc` for settings

## Install

1. Download the `ConsumeCheck` zip (not "Source code") from the [latest release](https://github.com/agaulitz/ConsumeCheck/releases/latest).
2. Extract it into `World of Warcraft\_forever_\Interface\AddOns`.
3. If you're already in game, type `/reload` (this works for most addons). If ConsumeCheck doesn't show up, restart the game.

You should end up with `AddOns\ConsumeCheck\ConsumeCheck.toc`. If you use GitHub's **Code > Download ZIP** button instead, rename the folder from `ConsumeCheck-main` to `ConsumeCheck`, or the game won't load it.

## Commands

- `/cc` opens the settings (not available in combat)
- `/cc resetpos` moves the tracker back to its default position
- `/cc resetfood` clears the food buffs it has learned

## Notes

- Created by AI (Claude)
- In combat the game can hide buff info, so it may show the last known state until the fight ends
