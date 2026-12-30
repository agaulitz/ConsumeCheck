local addonName, ns = ...

ns.defaults = {
	showSolo = true,
	showParty = true,
	showRaid = true,
	onlyInstance = false,
	onlyMissing = false,
	locked = false,
	scale = 1,
	collapsed = false,
	clickToUse = false,
	refreshLimit = 0.5,
}

-- Saved per character, like the item list.
ns.charDefaults = {
	autoScan = true,
}

function ns.Print(message)
	print("|cff66ccffTinyConsumeChecker:|r " .. message)
end

-- The addon used to be called ConsumeCheck. The saved variables keep that name, so settings
-- can be carried over by renaming the saved file.
local function InitSavedVariables()
	ConsumeCheckDB = ConsumeCheckDB or {}
	ConsumeCheckCharDB = ConsumeCheckCharDB or {}

	for key, value in pairs(ns.defaults) do
		if ConsumeCheckDB[key] == nil then
			ConsumeCheckDB[key] = value
		end
	end
	for key, value in pairs(ns.charDefaults) do
		if ConsumeCheckCharDB[key] == nil then
			ConsumeCheckCharDB[key] = value
		end
	end
	ConsumeCheckDB.foodAuras = ConsumeCheckDB.foodAuras or {}
	ConsumeCheckDB.enchantDurations = ConsumeCheckDB.enchantDurations or {}
	ConsumeCheckCharDB.items = ConsumeCheckCharDB.items or {}

	ns.db = ConsumeCheckDB
	ns.charDB = ConsumeCheckCharDB
end

-- Should the tracker be on screen in the current group and zone?
function ns.ShouldShow()
	local db = ns.db
	if db.onlyInstance and not IsInInstance() then
		return false
	end
	if IsInRaid() then
		return db.showRaid
	elseif IsInGroup() then
		return db.showParty
	end
	return db.showSolo
end

-- Events arrive in bursts, so work is collected and done once shortly after.
local pending, needScan, needBuffs = false, false, false

local function RunUpdate()
	pending = false
	if needScan then
		needScan = false
		ns.Items:Scan()
	end
	if needBuffs then
		needBuffs = false
		ns.Buffs:Update()
	end
	ns.Tracker:Refresh()
	ns.RefreshItemList()
end

function ns.QueueUpdate(scan, buffs)
	needScan = needScan or scan
	needBuffs = needBuffs or buffs
	if not pending then
		pending = true
		C_Timer.After(0.1, RunUpdate)
	end
end

local frame = CreateFrame("Frame")
local handlers = {}

function handlers.PLAYER_LOGIN()
	InitSavedVariables()
	ns.Tracker:Create()
	ns.CreateSettings()

	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:RegisterEvent("BAG_UPDATE_DELAYED")
	frame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
	frame:RegisterEvent("GROUP_ROSTER_UPDATE")
	frame:RegisterEvent("PLAYER_REGEN_ENABLED")
	frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
	frame:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
	frame:RegisterUnitEvent("UNIT_AURA", "player")
	frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")

	ns.QueueUpdate(true, true)
end

function handlers.PLAYER_ENTERING_WORLD()
	ns.QueueUpdate(true, true)
end

function handlers.BAG_UPDATE_DELAYED()
	ns.QueueUpdate(true, false)
end

-- Other addons request item data too, so only react to items asked for here.
function handlers.ITEM_DATA_LOAD_RESULT(itemID)
	if ns.Items:OnItemLoaded(itemID) then
		ns.QueueUpdate(true, true)
	end
end

function handlers.GROUP_ROSTER_UPDATE()
	ns.QueueUpdate(false, false)
end

function handlers.PLAYER_EQUIPMENT_CHANGED()
	ns.QueueUpdate(false, false)
end

function handlers.PLAYER_REGEN_ENABLED()
	ns.QueueUpdate(false, true)
end

function handlers.ADDON_RESTRICTION_STATE_CHANGED()
	ns.QueueUpdate(false, true)
end

function handlers.UNIT_AURA()
	ns.QueueUpdate(false, true)
end

function handlers.UNIT_SPELLCAST_SUCCEEDED(_, _, spellID)
	ns.Buffs:OnSpellCast(spellID)
end

frame:SetScript("OnEvent", function(_, event, ...)
	handlers[event](...)
end)
frame:RegisterEvent("PLAYER_LOGIN")

SLASH_CONSUMECHECK1 = "/cc"
SLASH_CONSUMECHECK2 = "/consumecheck"
SlashCmdList.CONSUMECHECK = function(input)
	local command = strtrim(input or ""):lower()
	if command == "resetpos" then
		ns.Tracker:ResetPosition()
	elseif command == "resetfood" then
		wipe(ns.db.foodAuras)
		ns.QueueUpdate(false, true)
		ns.Print("Learned food buffs cleared.")
	elseif command == "" then
		ns.OpenSettings()
	else
		ns.Print("/cc opens the settings. /cc resetpos moves the tracker back to the middle. /cc resetfood forgets learned food buffs.")
	end
end
