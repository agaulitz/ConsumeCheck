local _, ns = ...

local Data = ns.Data
local Items = {}
ns.Items = Items

-- Each entry in ns.charDB.items is keyed by item ID:
--   kind      "flask", "elixir", "food", "weapon", "other" (any other buff) or "supply"
--             (no buff, only counted)
--   name      last known item name
--   manual    true when the player added it by ID or by dropping it on the tracker
--   buff      buff spell ID entered by the player
--   spellID, spellName   the spell the item casts
--   buffFood  true when the food gives a buff
--   enabled   true/false once the player ticks or unticks it, otherwise nil
--   keep      how many to keep in stock, nil when not set
--   order     place among the buffs or among the supplies, nil until the player drags one of them

Items.KIND_LABELS = {
	flask = "Flask",
	elixir = "Elixir",
	food = "Food",
	weapon = "Weapon",
	other = "Buff",
	supply = "Supply",
}
Items.KIND_ORDER = { flask = 1, elixir = 2, food = 3, weapon = 4, other = 5, supply = 6 }

Items.foodSpells = {} -- spells cast by eating or drinking, filled by Scan
Items.useSpells = {}  -- spells cast by any known consumable
local requested = {}  -- item IDs whose data this addon asked the server for
local inBags = {}

local LAST_BAG = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4

local function RequestItem(itemID)
	if not requested[itemID] then
		requested[itemID] = true
		C_Item.RequestLoadItemDataByID(itemID)
	end
end

function Items:OnItemLoaded(itemID)
	-- Left as requested, so an item without a spell is not asked for again and again.
	if requested[itemID] == true then
		requested[itemID] = "done"
		return true
	end
	return false
end

local function ContainsWord(name, words)
	if not name then
		return false
	end
	name = name:lower()
	for _, word in ipairs(words) do
		if name:find(word, 1, true) then
			return true
		end
	end
	return false
end

function ns.GetWellFedName()
	for _, spellID in ipairs(Data.WELL_FED_SPELLS) do
		local name = C_Spell.GetSpellName(spellID)
		if name and name ~= "" then
			return name
		end
	end
	return "Well Fed"
end

-- Returns the kind of a consumable, or nil when it is not one that is tracked automatically.
local function Classify(itemID, itemName)
	if Data.weapons[itemID] then
		return "weapon"
	elseif Data.sideFoods[itemID] then
		return "food"
	end

	local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
	if classID ~= Enum.ItemClass.Consumable then
		return nil
	end

	local sub = Enum.ItemConsumableSubclass
	if Data.flasks[itemID] or subClassID == sub.Flasksphials then
		return "flask"
	elseif Data.elixirs[itemID] or subClassID == sub.Elixir then
		return "elixir"
	elseif Data.buffFoods[itemID] or subClassID == sub.Fooddrink then
		return "food"
	elseif subClassID == sub.ItemenhancementTemporary then
		return "weapon"
	end

	if subClassID == sub.Generic or subClassID == sub.Other then
		local spellName = C_Item.GetItemSpell(itemID)
		if not spellName then
			return nil
		end
		if ContainsWord(itemName, Data.flaskWords) then
			return "flask"
		elseif ContainsWord(itemName, Data.elixirWords) then
			return "elixir"
		elseif spellName == C_Spell.GetSpellName(Data.FOOD_SPELL) then
			return "food"
		end
	end
	return nil
end

-- For items added by ID the kind may have to be guessed a little more freely.
local function ClassifyManual(itemID, itemName)
	local kind = Classify(itemID, itemName)
	if kind then
		return kind
	end
	local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
	if classID == Enum.ItemClass.ItemEnhancement
		or (classID == Enum.ItemClass.Consumable and subClassID == Enum.ItemConsumableSubclass.Itemenhancement) then
		return "weapon"
	end

	-- Bombs, potions, bandages, ammo, reagents: things to have enough of, without a buff to track.
	local sub = Enum.ItemConsumableSubclass
	if classID ~= Enum.ItemClass.Consumable or subClassID == sub.Potion or subClassID == sub.Bandage
		or Data.explosives[itemID] or C_Item.IsHarmfulItem(itemID) then
		return "supply"
	end
	return "other"
end

local function IsBuffFood(itemID)
	if Data.buffFoods[itemID] or Data.sideFoods[itemID] then
		return true
	end
	local tooltip = C_TooltipInfo.GetItemByID(itemID)
	if not tooltip or not tooltip.lines then
		return false
	end
	local wellFed = ns.GetWellFedName():lower()
	for _, line in ipairs(tooltip.lines) do
		if line.leftText and line.leftText:lower():find(wellFed, 1, true) then
			return true
		end
	end
	return false
end

local function UpdateDetails(itemID, entry)
	local name = C_Item.GetItemInfo(itemID)
	if name then
		entry.name = name
	end

	local spellName, spellID = C_Item.GetItemSpell(itemID)
	if spellID then
		entry.spellName, entry.spellID = spellName, spellID
	end

	if not name or not spellID then
		RequestItem(itemID)
	end

	if entry.kind == "food" and not entry.buffFood then
		entry.buffFood = IsBuffFood(itemID)
	end
end

function Items:IsEnabled(entry)
	if entry.enabled ~= nil then
		return entry.enabled
	end
	-- Plain food and water only restore health or mana, so they start unticked.
	if entry.kind == "food" then
		return entry.buffFood or entry.manual or false
	end
	return true
end

function Items:SetEnabled(itemID, enabled)
	local entry = ns.charDB.items[itemID]
	if entry then
		entry.enabled = enabled
		ns.QueueUpdate(false, true)
	end
end

-- Normal food shares one row, so its buff goes into the shared list of food buffs.
local function ShareFoodBuff(itemID, entry)
	if entry.kind == "food" and entry.buff and not Data.sideFoods[itemID] then
		ns.db.foodAuras[entry.buff] = true
	end
end

local function ChangeKind(entry, kind)
	-- Buffs and supplies each have their own order, so a place in one means nothing in the other.
	if (entry.kind == "supply") ~= (kind == "supply") then
		entry.order = nil
	end
	entry.kind = kind
end

function Items:SetKind(itemID, kind)
	local entry = ns.charDB.items[itemID]
	if entry and entry.kind ~= kind then
		-- Another type can be unticked by default, so hold on to what it is now.
		entry.enabled = self:IsEnabled(entry)
		ChangeKind(entry, kind)
		ShareFoodBuff(itemID, entry)
		ns.QueueUpdate(true, true)
	end
end

-- How many to keep in stock. 0 turns it off.
function Items:SetKeep(itemID, amount)
	local entry = ns.charDB.items[itemID]
	if entry then
		entry.keep = amount > 0 and amount or nil
		ns.Tracker:Refresh()
		ns.Restock:Refresh()
	end
end

function Items:IsInBags(itemID)
	return inBags[itemID] or false
end

-- With auto scan off this still looks through the bags, but adds nothing to the list.
function Items:Scan()
	local items = ns.charDB.items
	local autoScan = ns.charDB.autoScan
	wipe(inBags)

	for bag = 0, LAST_BAG do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID and not inBags[info.itemID] then
				local itemID = info.itemID
				inBags[itemID] = true
				if autoScan and not items[itemID] then
					local kind = Classify(itemID, info.itemName)
					if kind then
						items[itemID] = { kind = kind, name = info.itemName }
					end
				end
			end
		end
	end

	wipe(self.foodSpells)
	wipe(self.useSpells)
	for itemID, entry in pairs(items) do
		UpdateDetails(itemID, entry)

		if not inBags[itemID] and not entry.manual and not entry.keep and entry.enabled == nil and not self:IsEnabled(entry) then
			-- Plain food that was eaten or sold: nothing worth remembering.
			items[itemID] = nil
		elseif entry.spellID then
			self.useSpells[entry.spellID] = true
			if entry.kind == "food" and not Data.sideFoods[itemID] then
				self.foodSpells[entry.spellID] = true
			end
		end
	end
end

-- kind is nil for automatic. Returns true and the kind, or false and the reason.
function Items:AddManual(itemID, buffID, kind)
	if not itemID or itemID <= 0 or not C_Item.DoesItemExistByID(itemID) then
		return false, "There is no item with that ID."
	end
	if buffID and buffID > 0 then
		if not C_Spell.GetSpellName(buffID) then
			return false, "There is no spell with that buff ID."
		end
	else
		buffID = nil
	end

	local items = ns.charDB.items
	local name = C_Item.GetItemInfo(itemID)
	local entry = items[itemID] or {}
	entry.manual = true
	entry.enabled = true
	if not kind and buffID and (not entry.kind or entry.kind == "supply") then
		-- Something with a buff to look for is not just a supply.
		kind = ClassifyManual(itemID, name)
		kind = kind == "supply" and "other" or kind
	end
	ChangeKind(entry, kind or entry.kind or ClassifyManual(itemID, name))
	entry.name = name or entry.name
	entry.buff = buffID or entry.buff
	items[itemID] = entry

	ShareFoodBuff(itemID, entry)
	UpdateDetails(itemID, entry)
	ns.QueueUpdate(true, true)
	return true, entry.kind
end

-- Adds the item on the cursor, if there is one. An item that is on the list keeps its type.
function Items:AddFromCursor()
	local cursorType, itemID = GetCursorInfo()
	if cursorType ~= "item" then
		return
	end
	ClearCursor()

	local added, result = self:AddManual(itemID)
	if added then
		ns.Print(("%s is tracked as %s. You can change the type in the settings, under Consumables."):format(
			ns.charDB.items[itemID].name or ("Item " .. itemID), self.KIND_LABELS[result]))
	else
		ns.Print(result)
	end
end

function Items:Remove(itemID)
	ns.charDB.items[itemID] = nil
	ns.QueueUpdate(true, true)
end

-- Puts an item in front of another one, or last when beforeID is nil. Both have to be buffs,
-- or both supplies.
function Items:Move(itemID, beforeID)
	local moved = ns.charDB.items[itemID]
	if not moved or beforeID == itemID then
		return
	end

	local section = {}
	for _, item in ipairs(self:GetSorted()) do
		if item.id ~= itemID and (item.entry.kind == "supply") == (moved.kind == "supply") then
			if item.id == beforeID then
				section[#section + 1] = moved
			end
			section[#section + 1] = item.entry
		end
	end
	if not beforeID then
		section[#section + 1] = moved
	end

	for place, entry in ipairs(section) do
		entry.order = place
	end
	ns.QueueUpdate(false, false)
end

-- Where an entry goes when the player has not dragged anything.
local function GetKindOrder(itemID, entry)
	-- Food with a row of its own comes after the normal food.
	if entry.kind == "food" and Data.sideFoods[itemID] then
		return Items.KIND_ORDER.food + 0.5
	end
	return Items.KIND_ORDER[entry.kind] or 9
end

-- Sorted list of { id, entry }: first the buffs, then the supplies. Within those the order of
-- the player comes first, and items that are new since then go last.
function Items:GetSorted()
	local list = {}
	for itemID, entry in pairs(ns.charDB.items) do
		list[#list + 1] = { id = itemID, entry = entry }
	end
	table.sort(list, function(a, b)
		local supplyA, supplyB = a.entry.kind == "supply", b.entry.kind == "supply"
		if supplyA ~= supplyB then
			return supplyB
		end
		local placeA, placeB = a.entry.order or math.huge, b.entry.order or math.huge
		if placeA ~= placeB then
			return placeA < placeB
		end
		local orderA, orderB = GetKindOrder(a.id, a.entry), GetKindOrder(b.id, b.entry)
		if orderA ~= orderB then
			return orderA < orderB
		end
		local nameA, nameB = a.entry.name or "", b.entry.name or ""
		if nameA ~= nameB then
			return nameA < nameB
		end
		return a.id < b.id
	end)
	return list
end

-- The tracker rows for supplies: { supply, label, icon, itemID, count, keep, low }.
-- Without an amount to keep, only having none at all is low.
function Items:GetSupplyRows()
	local rows = {}
	for _, item in ipairs(self:GetSorted()) do
		local entry = item.entry
		if entry.kind == "supply" and self:IsEnabled(entry) then
			local count = C_Item.GetItemCount(item.id)
			rows[#rows + 1] = {
				supply = true,
				label = entry.name or ("Item " .. item.id),
				icon = C_Item.GetItemIconByID(item.id),
				itemID = item.id,
				count = count,
				keep = entry.keep,
				low = count < (entry.keep or 1),
			}
		end
	end
	return rows
end
