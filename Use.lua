local _, ns = ...

-- Click a row to use its item. The rows use Blizzard's InsecureActionButtonTemplate, which
-- can use items but does nothing in combat. PreClick decides for each click whether the
-- button gets an action at all, so a refused click can't use anything.
local Use = {}
ns.Use = Use

-- Seconds in which another click is ignored. The buff needs a moment to appear, and with
-- "only list missing buffs" on the next row moves up under the mouse.
local ANY_ROW_DELAY = 1
local SAME_ROW_DELAY = 3

local lastTime, lastKey
local dragged = false

function Use:IsOn()
	return ns.db.clickToUse and not InCombatLockdown()
end

-- The end of a drag must not count as a click.
function Use:OnDragStart()
	dragged = true
end

local function FindRow(itemID, slot)
	for _, data in ipairs(ns.Buffs:GetRows()) do
		if data.itemID == itemID and data.slot == slot then
			return data
		end
	end
end

-- Returns why the item should not be used, or nil when it is fine.
local function GetBlockReason(data)
	if data.count == 0 then
		local entry = ns.charDB.items[data.itemID]
		return ("You have no %s in your bags."):format(entry and entry.name or data.label)
	end
	if IsShiftKeyDown() then
		return nil
	end

	local reason
	if data.stale then
		reason = "Buffs are hidden from addons right now, so " .. data.label .. " may still be active."
	elseif data.eating then
		reason = "You are already eating."
	elseif data.active then
		if data.expires == 0 then
			reason = data.label .. " is still active."
		else
			local left = data.expires - GetTime()
			if data.duration <= 0 or left / data.duration > ns.db.refreshLimit then
				reason = ("%s still has %s left."):format(data.label, ns.FormatTime(left))
			end
		end
	end
	return reason and reason .. " Shift-click to use it anyway."
end

local function PreClick(row)
	row:SetAttribute("type", nil)
	if dragged or not Use:IsOn() then
		return
	end

	local now = GetTime()
	local key = row.itemID .. ":" .. (row.slot or "")
	if lastTime and now - lastTime < (key == lastKey and SAME_ROW_DELAY or ANY_ROW_DELAY) then
		return
	end

	-- Decide on the buffs as they are now, not as they were at the last refresh.
	ns.Buffs:Update()
	local data = FindRow(row.itemID, row.slot)
	if not data then
		return
	end
	local reason = GetBlockReason(data)
	if reason then
		ns.Print(reason)
		return
	end

	lastTime, lastKey = now, key
	row:SetAttribute("item", "item:" .. row.itemID)
	-- Oils and stones go on a weapon slot. Everything else is used on the player, so a
	-- scroll never ends up on a friendly target.
	row:SetAttribute("target-slot", row.slot)
	row:SetAttribute("unit", not row.slot and "player" or nil)
	row:SetAttribute("type", "item")
end

function Use:SetupRow(row)
	row:RegisterForClicks("LeftButtonUp")
	row:SetAttribute("useOnKeyDown", false)
	row:SetScript("OnMouseDown", function()
		dragged = false
	end)
	row:SetScript("PreClick", PreClick)
	row:SetScript("PostClick", function()
		row:SetAttribute("type", nil)
	end)
end
