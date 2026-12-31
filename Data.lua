local _, ns = ...

-- Fallback lists. The addon first asks the game what an item is; these only matter
-- for items the game labels as a generic consumable.

local function Set(...)
	local set = {}
	for i = 1, select("#", ...) do
		set[(select(i, ...))] = true
	end
	return set
end

local Data = {}
ns.Data = Data

Data.flasks = Set(
	13506, -- Flask of Petrification
	13510, -- Flask of the Titans
	13511, -- Flask of Distilled Wisdom
	13512, -- Flask of Supreme Power
	13513  -- Flask of Chromatic Resistance
)

-- Most elixirs are also recognised by name. Listed here are the ones whose name may
-- not say so, plus the common raid elixirs.
Data.elixirs = Set(
	9155,  -- Arcane Elixir
	9187,  -- Elixir of Greater Agility
	9206,  -- Elixir of Giants
	9264,  -- Elixir of Shadow Power
	13445, -- Elixir of Superior Defense
	13447, -- Elixir of the Sages
	13452, -- Elixir of the Mongoose
	13453, -- Elixir of Brute Force
	13454, -- Greater Arcane Elixir
	17708, -- Elixir of Frost Power
	21546, -- Elixir of Greater Firepower
	3382,  -- Weak Troll's Blood
	3388,  -- Strong Troll's Blood
	3826,  -- Mighty Troll's Blood
	20004, -- Major Troll's Blood
	20007, -- Mageblood
	9088,  -- Gift of Arthas
	12820, -- Winterfall Firewater
	246948, -- Distilled Firewater
	12451, -- Juju Power
	12460, -- Juju Might
	8410,  -- R.O.I.D.S.
	8411,  -- Lung Juice Cocktail
	8412,  -- Ground Scorpok Assay
	8423,  -- Cerebral Cortex Compound
	8424   -- Gizzard Gum
)

Data.weapons = Set(
	-- Oils
	20744, 20745, 20746, 20747, 20748, 20749, 20750, 23123, 3824, 3829,
	-- Sharpening stones
	2862, 2863, 2871, 7964, 12404, 18262, 23122,
	-- Weightstones
	3239, 3240, 3241, 7965, 12643
)

-- Explosives, for items added by hand. The game may label them as a generic consumable,
-- just like items that do give a buff.
Data.explosives = Set(
	4358,  -- Rough Dynamite
	4360,  -- Rough Copper Bomb
	4365,  -- Coarse Dynamite
	4370,  -- Large Copper Bomb
	4374,  -- Small Bronze Bomb
	4378,  -- Heavy Dynamite
	4380,  -- Big Bronze Bomb
	4384,  -- Explosive Sheep
	4390,  -- Iron Grenade
	4394,  -- Big Iron Bomb
	4395,  -- Goblin Land Mine
	4398,  -- Large Seaforium Charge
	4852,  -- Flash Bomb
	6714,  -- Ez-Thro Dynamite
	8956,  -- Oil of Immolation
	10507, -- Solid Dynamite
	10514, -- Mithril Frag Bomb
	10562, -- Hi-Explosive Bomb
	10586, -- The Big One
	10646, -- Goblin Sapper Charge
	15993, -- Thorium Grenade
	16005, -- Dark Iron Bomb
	16040, -- Arcane Bomb
	18588, -- Ez-Thro Dynamite II
	18594, -- Powerful Seaforium Charge
	18641  -- Dense Dynamite
)

-- Food that gives a buff. Any other food is recognised by "well fed" in its tooltip.
Data.buffFoods = Set(
	724, 1017, 1082, 2680, 2683, 2684, 2687, 2888, 3220, 3662, 3663, 3664, 3665, 3666,
	3726, 3727, 3728, 3729, 4457, 5472, 5474, 5477, 5479, 5480, 6038, 6888, 12209, 12210,
	12212, 12213, 12214, 12215, 12216, 12218, 12224, 13810, 13851, 13927, 13928,
	13929, 13931, 13934, 17222, 18045, 18254, 20074, 20452, 21023, 21072, 21217
)

-- Food buffs that are not called "Well Fed".
Data.foodAuras = Set(
	18125, -- Blessed Sunfruit
	18141, -- Blessed Sunfruit Juice
	18191, -- Increased Stamina
	18192, -- Increased Agility
	18193, -- Increased Spirit
	18194, -- Mana Regeneration
	22730, -- Increased Intellect
	25661  -- Increased Stamina (Chimaerok Chops)
)

-- Food and drink whose buff stacks with the normal food buff, so it gets a row of its own.
-- Items in one group replace each other's buff and share a row.
-- Source: docs/consumables.md, R-0026 and the item data of github.com/wowsims/forever.
Data.sideFoods = {} -- [itemID] = { label, buffs = { [itemID] = spellID } }
Data.sideBuffs = {} -- [spellID] = true

local function AddSideFoods(label, buffs)
	local group = { label = label, buffs = buffs }
	for itemID, spellID in pairs(buffs) do
		Data.sideFoods[itemID] = group
		Data.sideBuffs[spellID] = true
	end
end

AddSideFoods(nil, { [12217] = 15852 }) -- Dragonbreath Chili
AddSideFoods("Alcohol", {
	[17048] = 20875, -- Rumsey Rum
	[18269] = 22789, -- Gordok Green Grog
	[18284] = 22790, -- Kreeg's Stout Beatdown
	[20709] = 25037, -- Rumsey Rum Light
	[21114] = 25722, -- Rumsey Rum Dark
	[21151] = 25804, -- Rumsey Rum Black Label
})
-- Holiday food. The first two both give hit chance.
AddSideFoods(nil, {
	[22237] = 27723, -- Dark Desire
	[23327] = 29332, -- Fire-toasted Bun
})
AddSideFoods(nil, { [22236] = 27720 }) -- Buttermilk Delight
AddSideFoods(nil, { [22238] = 27721 }) -- Very Berry Cream
AddSideFoods(nil, { [22239] = 27722 }) -- Sweet Surprise
AddSideFoods(nil, { [23211] = 29334 }) -- Toasted Smorc
AddSideFoods(nil, { [23326] = 29333 }) -- Midsummer Sausage

-- Used to look up the localized names of "Well Fed" and "Food".
Data.WELL_FED_SPELLS = { 19705, 19706, 24799 }
Data.FOOD_SPELL = 433

-- Name fragments, lower case, for generic consumables that are not listed above.
Data.elixirWords = { "lixi" } -- Elixir, Elixier, Élixir
Data.flaskWords = { "flask of", "fläschchen", "flacon" }
