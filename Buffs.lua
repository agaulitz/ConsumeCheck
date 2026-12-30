local _, ns = ...

local Data = ns.Data
local Items = ns.Items
local Buffs = {}
ns.Buffs = Buffs

-- Last known buffs on the player: [spellID] = { name, expires, duration }. expires is 0 for no time limit.
local known = {}

-- True while the game hides buff data from addons (combat, boss encounters). What is in
-- "known" is then the state from just before, minus anything that has run out since.
Buffs.stale = false

-- Food buffs appear about ten seconds into eating. This window is used to learn food
-- buffs that are not called "Well Fed".
local LEARN_FROM, LEARN_UNTIL = 4, 15
local LEARN_MIN_DURATION = 300
local MAX_EATING_TIME = 60
local eating -- { time, before = set of spell IDs present when the player started eating }

local function IsRestricted()
	return C_Secrets.HasSecretRestrictions() and C_Secrets.ShouldAurasBeSecret()
end

local function Store(aura)
	known[aura.spellId] = {
		name = aura.name,
		expires = aura.expirationTime or 0,
		duration = aura.duration or 0,
	}
end

local function IsFoodBuff(spellID, name)
	if Data.sideBuffs[spellID] then
		return false
	end
	return name == ns.GetWellFedName()
		or Data.foodAuras[spellID]
		or ns.db.foodAuras[spellID]
		or false
end

local function TryLearnFood(aura)
	if not eating or eating.before[aura.spellId] then
		return
	end
	local elapsed = GetTime() - eating.time
	if elapsed < LEARN_FROM or elapsed > LEARN_UNTIL then
		return
	end
	if aura.sourceUnit ~= "player" or (aura.duration or 0) < LEARN_MIN_DURATION then
		return
	end
	if Items.useSpells[aura.spellId] or Data.sideBuffs[aura.spellId] or C_SpellBook.IsSpellKnown(aura.spellId) then
		return
	end
	if not IsFoodBuff(aura.spellId, aura.name) then
		ns.db.foodAuras[aura.spellId] = true
		ns.Print("Learned a new food buff: " .. aura.name .. ".")
	end
	eating = nil
end

function Buffs:OnSpellCast(spellID)
	if issecretvalue(spellID) or not Items.foodSpells[spellID] then
		return
	end
	local before = {}
	for id in pairs(known) do
		before[id] = true
	end
	eating = { time = GetTime(), before = before }
end

-- Every buff spell ID worth asking about one by one while restricted.
local function GetTrackedSpells()
	local spells = {}
	for spellID in pairs(known) do
		spells[spellID] = true
	end
	for _, entry in pairs(ns.charDB.items) do
		local spellID = entry.buff or entry.spellID
		if spellID and entry.kind ~= "food" and entry.kind ~= "weapon" then
			spells[spellID] = true
		end
	end
	for spellID in pairs(Data.foodAuras) do
		spells[spellID] = true
	end
	for spellID in pairs(ns.db.foodAuras) do
		spells[spellID] = true
	end
	for spellID in pairs(Data.sideBuffs) do
		spells[spellID] = true
	end
	return spells
end

function Buffs:Update()
	self.stale = IsRestricted()

	if self.stale then
		-- Some buffs may stay readable. Update those and leave the rest as they were.
		for spellID in pairs(GetTrackedSpells()) do
			if not C_Secrets.ShouldSpellAuraBeSecret(spellID) then
				known[spellID] = nil
				local aura = C_UnitAuras.GetPlayerAuraBySpellID(spellID)
				if aura and not issecretvalue(aura.spellId) then
					Store(aura)
				end
			end
		end
		return
	end

	wipe(known)
	local index = 1
	local aura = C_UnitAuras.GetBuffDataByIndex("player", index)
	while aura do
		if not issecretvalue(aura.spellId) then
			Store(aura)
			TryLearnFood(aura)
		end
		index = index + 1
		aura = C_UnitAuras.GetBuffDataByIndex("player", index)
	end
end

local function IsActive(buff)
	return buff.expires == 0 or buff.expires > GetTime()
end

local function FindBuff(spellID, spellName)
	local buff = known[spellID]
	if buff and IsActive(buff) then
		return buff
	end
	-- Some items cast one spell and apply another with the same name.
	if spellName then
		for _, other in pairs(known) do
			if other.name == spellName and IsActive(other) then
				return other
			end
		end
	end
end

-- These three return: active, expiration time (0 for no time limit), full duration (0 if unknown).
function Buffs:GetItemBuff(entry)
	local buff = FindBuff(entry.buff or entry.spellID, not entry.buff and entry.spellName)
	if buff then
		return true, buff.expires, buff.duration
	end
	return false, 0, 0
end

function Buffs:GetFoodBuff()
	for spellID, buff in pairs(known) do
		if IsFoodBuff(spellID, buff.name) and IsActive(buff) then
			return true, buff.expires, buff.duration
		end
	end
	return false, 0, 0
end

-- For food with a row of its own. entry is the item shown on the row.
local function GetSideFoodBuff(group, entry)
	local buff = FindBuff(entry.buff or entry.spellID)
	if not buff then
		for _, spellID in pairs(group.buffs) do
			buff = buff or FindBuff(spellID)
		end
	end
	if buff then
		return true, buff.expires, buff.duration
	end
	return false, 0, 0
end

-- Is the player eating this food right now, with its buff still to come?
local function IsEating(entry)
	local buff = FindBuff(entry.spellID, entry.spellName)
	return buff ~= nil and buff.duration > 0 and buff.duration <= MAX_EATING_TIME
end

-- Shaman imbues, rogue poisons and permanent enchants are reported next to oils and
-- stones, so those are skipped.
function Buffs:GetWeaponBuff(weaponSlot)
	for _, enchant in ipairs(C_Item.GetWeaponEnchantInfo(weaponSlot) or {}) do
		if enchant.hasEnchant
			and enchant.enchantType ~= Enum.ItemEnchantType.Imbue
			and enchant.enchantType ~= Enum.ItemEnchantType.Permanent then
			local timeLeft = (enchant.timeLeft or 0) / 1000
			-- The game does not tell the full duration, so the longest time seen is kept.
			local durations = ns.db.enchantDurations
			local duration = math.max(durations[enchant.enchantID] or 0, timeLeft)
			durations[enchant.enchantID] = duration
			return true, timeLeft > 0 and GetTime() + timeLeft or 0, duration
		end
	end
	return false, 0, 0
end

-- The rows for the tracker: { label, icon, itemID, count, stale, active, expires, duration }.
-- Weapon rows also have slot, the food row has eating.
function Buffs:GetRows()
	local rows = {}
	local food, weapon

	local function AddToGroup(group, id, count)
		group = group or { count = 0 }
		-- Show the icon of an item the player still has, if there is one.
		if not group.itemID or (group.count == 0 and count > 0) then
			group.itemID = id
		end
		group.count = group.count + count
		return group
	end

	local function AddRow(label, itemID, count, stale, active, expires, duration)
		local row = {
			label = label,
			itemID = itemID,
			icon = C_Item.GetItemIconByID(itemID),
			count = count,
			stale = stale,
			active = active,
			expires = expires,
			duration = duration,
		}
		rows[#rows + 1] = row
		return row
	end

	local others = {}
	local sideFoods, sideOrder = {}, {}
	for _, item in ipairs(Items:GetSorted()) do
		local entry = item.entry
		if Items:IsEnabled(entry) then
			local count = C_Item.GetItemCount(item.id)
			local sideFood = entry.kind == "food" and Data.sideFoods[item.id]
			if sideFood then
				if not sideFoods[sideFood] then
					sideOrder[#sideOrder + 1] = sideFood
				end
				sideFoods[sideFood] = AddToGroup(sideFoods[sideFood], item.id, count)
			elseif entry.kind == "food" then
				food = AddToGroup(food, item.id, count)
			elseif entry.kind == "weapon" then
				weapon = AddToGroup(weapon, item.id, count)
			elseif entry.kind == "other" then
				others[#others + 1] = { item = item, count = count }
			else
				AddRow(entry.name or ("Item " .. item.id), item.id, count, self.stale, self:GetItemBuff(entry))
			end
		end
	end

	if food then
		local row = AddRow("Food", food.itemID, food.count, self.stale, self:GetFoodBuff())
		row.eating = IsEating(ns.charDB.items[food.itemID])
	end

	for _, group in ipairs(sideOrder) do
		local shown = sideFoods[group]
		local entry = ns.charDB.items[shown.itemID]
		AddRow(group.label or entry.name or ("Item " .. shown.itemID), shown.itemID, shown.count, self.stale,
			GetSideFoodBuff(group, entry))
	end

	if weapon then
		if GetInventoryItemID("player", INVSLOT_MAINHAND) then
			local row = AddRow("Main hand", weapon.itemID, weapon.count, false, self:GetWeaponBuff(Enum.WeaponSlot.MainHand))
			row.slot = INVSLOT_MAINHAND
		end
		local offHand = GetInventoryItemID("player", INVSLOT_OFFHAND)
		if offHand and select(6, C_Item.GetItemInfoInstant(offHand)) == Enum.ItemClass.Weapon then
			local row = AddRow("Off hand", weapon.itemID, weapon.count, false, self:GetWeaponBuff(Enum.WeaponSlot.OffHand))
			row.slot = INVSLOT_OFFHAND
		end
	end

	for _, other in ipairs(others) do
		local entry = other.item.entry
		AddRow(entry.name or ("Item " .. other.item.id), other.item.id, other.count, self.stale, self:GetItemBuff(entry))
	end

	return rows
end
