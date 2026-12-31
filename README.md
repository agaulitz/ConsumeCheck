# TinyConsumeCheck

A tiny consumable tracker for WoW Forever.

![The TinyConsumeCheck tracker listing flasks, elixirs, food and main hand as missing](images/tracker-full-names.png)

- Scans your bags for elixirs, flasks, buff food and weapon oils/stones
- Shows which buffs are on, time left and what's missing
- Food and drink that stack with your normal food buff, like Dragonbreath Chili and alcohol, get their own row
- Choose when it shows: solo, party and/or raid
- Add anything it misses by dropping it on the tracker, or by item ID
- Carrying a lot of consumables? Turn off auto scan for that character and track only what you pick
- Optional: click a row to use the item, out of combat only. A click is blocked while more than half of the buff is left (adjustable), and Shift-click overrides that
- Counts supplies without a buff, such as bombs and potions, in a section of their own
- Collapses to a small "-": red = something missing, green = all good
- Type `/tcc` for settings

## Supplies

Bombs, potions, bandages and anything else without a buff can be tracked as supplies. Drop them on the tracker from your bags, or add them by item ID in the settings. The tracker then shows how many you have in your bags, red when that's less than the amount you want to keep.

When you track both, the tracker lists **Buffs** and **Supplies** under their own titles. Click a title to fold that section. Supplies never turn the "-" red. Untick a supply to hide it from the tracker and still have it on the shopping list.

The type of an item is picked automatically. If it's wrong, click the type in the settings, under **Consumables**, to change it.

## Order

Drag an item up or down in the settings, under **Consumables**, to change its place in the tracker and on the shopping list. Buffs and supplies each have their own order. All normal food shares one row, and so do weapon oils and stones, so the one highest on the list decides where that row goes. It's also the one that gets used first when you have it in your bags.

## Shopping list

Fill in how many you want to keep of each item in the settings, under **Consumables**, and turn on **Shopping list at the auction house**. It's off by default.

When you open the auction house and something needs restocking, you see how many to buy of each item. Items leave the list once you have enough. The button searches the next item and shows the price, and a second click buys it. You can also click an item in the list to search it. You never pay more than the price on the button. Items in your bank and mailbox count as stock.

## Install

1. Download the `TinyConsumeCheck` zip (not "Source code") from the [latest release](https://github.com/agaulitz/TinyConsumeCheck/releases/latest).
2. Extract it into `World of Warcraft\_forever_\Interface\AddOns`.
3. If you're already in game, type `/reload` (this works for most addons). If TinyConsumeCheck doesn't show up, restart the game.

You should end up with `AddOns\TinyConsumeCheck\TinyConsumeCheck.toc`. If you use GitHub's **Code > Download ZIP** button instead, rename the folder from `TinyConsumeCheck-main` to `TinyConsumeCheck`, or the game won't load it.

**Coming from ConsumeCheck 1.2.0 or older?** That was this addon's old name. Delete the `ConsumeCheck` folder from `AddOns`, or you'll have two trackers. Your settings and list start fresh. (There is also an unrelated addon called ConsumeCheck. This one no longer shares anything with it.)

## Commands

- `/tcc` opens the settings (not available in combat)
- `/tcc resetpos` moves the tracker back to its default position
- `/tcc resetfood` clears the food buffs it has learned
- `/tcc restock` opens the shopping list at the auction house, also when it's turned off in the settings

## Notes

- Created by AI (Claude)
- In combat the game can hide buff info, so it may show the last known state until the fight ends
