# TinyConsumeCheck

A tiny consumable tracker for WoW Forever.

![The TinyConsumeCheck tracker listing flasks, elixirs, food and main hand as missing](images/tracker-full-names.png)

## Features

- **Buffs:** finds elixirs, flasks, buff food and weapon oils/stones in your bags, and shows the time left or "missing"
- **Supplies:** counts items without a buff, like bombs and potions. You add these manually, so they don't clutter your list
- **Shopping list:** shows what to restock when you open the auction house. One click searches an item, a second click buys it
- **Click to use:** click a row to use the item, out of combat only. Blocked while more than 50% of the buff is left (adjustable), Shift-click to use it anyway
- **Small:** collapses to a "-" that's red when a buff is missing and green when all are on
- **Only there when you need it:** show it solo, in a party, in a raid, or only in instances

The shopping list and click to use are off by default.

## How to use it

- **Auto scan (buffs only):** whenever your bags change, new elixirs, flasks, buff food and weapon oils/stones are added to your list. They stay on it when you run out. Too many? Turn auto scan off in the settings and add only what you want
- **Add supplies and anything else yourself:** drop the item from your bags on the tracker, or add it by item ID in the settings
- **Change your list:** in the settings under **Consumables**, tick what to track, drag to change the order, click a type to change it, and fill in how many to keep for the shopping list

## Commands

- `/tcc` opens the settings (not in combat)
- `/tcc restock` opens the shopping list at the auction house
- `/tcc resetpos` moves the tracker back to the middle of the screen
- `/tcc resetfood` clears the food buffs it has learned

## Notes

- Food that stacks with your normal food buff, like Dragonbreath Chili, gets its own row
- Other food shares one row, and so do oils and stones. The highest one on your list that you have is used first
- Your bank and mail count as stock
- In combat the game can hide buffs from addons, so you may see the last known state until the fight ends
- Created by AI (Claude)

Found a bug or have an idea? Open an issue on [GitHub](https://github.com/agaulitz/TinyConsumeCheck/issues).

## Install

1. Download the `TinyConsumeCheck` zip (not "Source code") from the [latest release](https://github.com/agaulitz/TinyConsumeCheck/releases/latest).
2. Extract it into `World of Warcraft\_forever_\Interface\AddOns`.
3. Type `/reload` in the game, or restart it if the addon doesn't show up.

Coming from ConsumeCheck 1.2.0 or older? Delete the old `ConsumeCheck` folder from `AddOns`.

## License

[MIT](LICENSE)
