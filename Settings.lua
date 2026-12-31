local _, ns = ...

local Items = ns.Items
local ROW_HEIGHT = 24
local KEEP_WIDTH = 36
local KIND_WIDTH = 80
local INFO_WIDTH = 110
local SCROLL_SPEED = 200 -- while dragging past the edge of the list, per second

local mainCategory
local panel
local listRows = {}
local shownItems = {} -- what the rows show, from Items:GetSorted
local draggedID -- the item being dragged to another place

-- Options for the type button. The first one lets the addon decide.
local KIND_CHOICES = { "auto", "elixir", "flask", "food", "weapon", "other", "supply" }

function ns.OpenSettings()
	if InCombatLockdown() then
		ns.Print("The settings can't be opened in combat.")
		return
	end
	Settings.OpenToCategory(mainCategory:GetID())
end

-- Where the dragged item would go: below this many rows of the list, and its own row number.
-- Buffs stay among the buffs and supplies among the supplies.
local function GetDropPlace()
	local own, first, last
	for index, item in ipairs(shownItems) do
		if item.id == draggedID then
			own = index
		end
	end
	if not own then
		return
	end
	local isSupply = shownItems[own].entry.kind == "supply"
	for index, item in ipairs(shownItems) do
		if (item.entry.kind == "supply") == isSupply then
			first = first or index
			last = index
		end
	end

	local _, cursorY = GetCursorPosition()
	local distance = panel.content:GetTop() - cursorY / panel.content:GetEffectiveScale()
	local place = math.floor(distance / ROW_HEIGHT + 0.5)
	return math.max(first - 1, math.min(last, place)), own
end

local function UpdateDrag(_, elapsed)
	-- Scroll along when the mouse is above or below the visible part of the list.
	local scroll = panel.scroll
	local _, cursorY = GetCursorPosition()
	cursorY = cursorY / scroll:GetEffectiveScale()
	local direction = cursorY > scroll:GetTop() and -1 or cursorY < scroll:GetBottom() and 1 or 0
	if direction ~= 0 then
		local target = scroll:GetVerticalScroll() + direction * SCROLL_SPEED * elapsed
		scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScrollRange(), target)))
	end

	local place = GetDropPlace()
	panel.marker:SetShown(place ~= nil)
	if place then
		panel.marker:ClearAllPoints()
		panel.marker:SetPoint("TOPLEFT", 0, 1 - place * ROW_HEIGHT)
		panel.marker:SetPoint("RIGHT")
	end
end

local function StopRowDrag()
	draggedID = nil
	panel.marker:Hide()
	panel:SetScript("OnUpdate", nil)
	ns.RefreshItemList()
end

local function StartRowDrag(row)
	draggedID = row.itemID
	GameTooltip_Hide()
	panel:SetScript("OnUpdate", UpdateDrag)
	ns.RefreshItemList()
end

local function DropRow()
	if not draggedID then
		return
	end
	local place, own = GetDropPlace()
	-- Just above or just below itself is where it is already.
	if place and place ~= own and place ~= own - 1 then
		local before = shownItems[place + 1]
		local sameSection = before and (before.entry.kind == "supply") == (shownItems[own].entry.kind == "supply")
		Items:Move(draggedID, sameSection and before.id or nil)
	end
	StopRowDrag()
end

local function OpenKindMenu(button, itemID)
	MenuUtil.CreateContextMenu(button, function(_, menu)
		menu:CreateTitle("Type")
		for _, kind in ipairs(KIND_CHOICES) do
			if kind ~= "auto" then
				menu:CreateRadio(Items.KIND_LABELS[kind], function()
					local entry = ns.charDB.items[itemID]
					return entry ~= nil and entry.kind == kind
				end, function()
					Items:SetKind(itemID, kind)
				end)
			end
		end
	end)
end

local function CreateListRow(index)
	local row = CreateFrame("Frame", nil, panel.content)
	row:SetHeight(ROW_HEIGHT)
	row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
	row:SetPoint("RIGHT")

	row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
	row.check:SetSize(24, 24)
	row.check:SetPoint("LEFT")
	row.check:SetScript("OnClick", function(check)
		Items:SetEnabled(row.itemID, check:GetChecked() and true or false)
	end)

	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(18, 18)
	row.icon:SetPoint("LEFT", row.check, "RIGHT", 4, 0)

	row.remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
	row.remove:SetSize(70, 20)
	row.remove:SetPoint("RIGHT", -4, 0)
	row.remove:SetText("Remove")
	row.remove:SetScript("OnClick", function()
		Items:Remove(row.itemID)
	end)

	row.keep = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
	row.keep:SetSize(KEEP_WIDTH, 20)
	row.keep:SetPoint("RIGHT", row.remove, "LEFT", -10, 0)
	row.keep:SetAutoFocus(false)
	row.keep:SetNumeric(true)
	row.keep:SetMaxLetters(4)
	row.keep:SetJustifyH("CENTER")
	row.keep:SetScript("OnEscapePressed", row.keep.ClearFocus)
	row.keep:SetScript("OnEnterPressed", row.keep.ClearFocus)
	-- Saved while typing. The box remembers its own item, as the list can move meanwhile.
	row.keep:SetScript("OnTextChanged", function(box, userInput)
		if userInput then
			Items:SetKeep(box.itemID, box:GetNumber())
		end
	end)
	row.keep:SetScript("OnEnter", function(box)
		GameTooltip:SetOwner(box, "ANCHOR_RIGHT")
		GameTooltip:SetText("Keep in stock")
		GameTooltip:AddLine("How many you want to have, for the shopping list at the auction house. Your bags, bank and mail all count.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	row.keep:SetScript("OnLeave", GameTooltip_Hide)

	row.info = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	row.info:SetPoint("RIGHT", row.keep, "LEFT", -14, 0)
	row.info:SetWidth(INFO_WIDTH)
	row.info:SetJustifyH("RIGHT")

	row.kind = CreateFrame("Button", nil, row)
	row.kind:SetSize(KIND_WIDTH, 20)
	row.kind:SetPoint("RIGHT", row.info, "LEFT", -4, 0)
	row.kind.text = row.kind:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	row.kind.text:SetPoint("LEFT", 4, 0)
	row.kind.highlight = row.kind:CreateTexture(nil, "HIGHLIGHT")
	row.kind.highlight:SetAllPoints()
	row.kind.highlight:SetColorTexture(1, 1, 1, 0.12)
	row.kind:SetScript("OnClick", function(button)
		OpenKindMenu(button, row.itemID)
	end)
	row.kind:SetScript("OnEnter", function(button)
		GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
		GameTooltip:SetText("Click to change the type")
		GameTooltip:AddLine("Supplies are only counted. All other types are tracked by their buff.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	row.kind:SetScript("OnLeave", GameTooltip_Hide)

	row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
	row.label:SetPoint("RIGHT", row.kind, "LEFT", -6, 0)
	row.label:SetJustifyH("LEFT")
	row.label:SetWordWrap(false)

	row:EnableMouse(true)
	row:SetScript("OnEnter", function()
		if not draggedID then
			GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
			GameTooltip:SetItemByID(row.itemID)
			GameTooltip:AddLine("Drag to change the order.", 0.35, 0.9, 0.35, true)
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", GameTooltip_Hide)
	row:RegisterForDrag("LeftButton")
	row:SetScript("OnDragStart", StartRowDrag)
	row:SetScript("OnDragStop", DropRow)

	listRows[index] = row
	return row
end

function ns.RefreshItemList()
	if not panel or not panel:IsVisible() then
		return
	end

	local list = Items:GetSorted()
	shownItems = list
	for index, item in ipairs(list) do
		local entry = item.entry
		local row = listRows[index] or CreateListRow(index)
		row.itemID = item.id
		row:SetAlpha(item.id == draggedID and 0.4 or 1)
		row.check:SetChecked(Items:IsEnabled(entry))
		row.icon:SetTexture(C_Item.GetItemIconByID(item.id))
		row.label:SetText(entry.name or ("Item " .. item.id))

		-- Leave a box alone while the player types in it.
		if row.keep.itemID ~= item.id or not row.keep:HasFocus() then
			row.keep:ClearFocus()
			row.keep.itemID = item.id
			row.keep:SetText(entry.keep and tostring(entry.keep) or "")
		end

		local kindText = Items.KIND_LABELS[entry.kind] or ""
		if entry.kind == "food" and not entry.buffFood and not entry.manual then
			kindText = "Food, no buff"
		end
		row.kind.text:SetText(kindText)
		row.info:SetText(("x%d   ID %d"):format(C_Item.GetItemCount(item.id), item.id))

		-- With auto scan on, something in the bags would come straight back, so it can only be unticked.
		row.remove:SetShown(entry.manual or not ns.charDB.autoScan or not Items:IsInBags(item.id))
		row:Show()
	end
	for index = #list + 1, #listRows do
		listRows[index]:Hide()
	end

	panel.empty:SetText(ns.charDB.autoScan and "No consumables found in your bags yet."
		or "Nothing here yet. Auto scan is off, so drop items on the tracker or add them by item ID.")
	panel.empty:SetShown(#list == 0)
	panel.content:SetHeight(math.max(1, #list * ROW_HEIGHT))
end

local function CreateNumberBox(parent, label, width)
	local text = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	text:SetText(label)

	local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
	box:SetSize(width, 22)
	box:SetAutoFocus(false)
	box:SetNumeric(true)
	box:SetMaxLetters(8)
	box:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 6, -4)
	box:SetScript("OnEscapePressed", box.ClearFocus)
	return box, text
end

local function CreateItemPanel()
	panel = CreateFrame("Frame")
	panel:Hide()

	local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 10, -10)
	title:SetText("Consumables")

	local help = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	help:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
	help:SetPoint("RIGHT", -20, 0)
	help:SetJustifyH("LEFT")
	help:SetText("Tick what you want to track. Something missing? Drop it on the tracker from your bags, or add it here by item ID. Items without a buff, such as bombs and potions, are supplies. Wrong type? Click it in the list to change it. Drag an item up or down to change its place in the tracker. The buff ID is only needed when the buff doesn't match the item. Under Keep, fill in how many you want in stock for the shopping list.")

	local itemBox, itemText = CreateNumberBox(panel, "Item ID", 90)
	itemText:SetPoint("TOPLEFT", help, "BOTTOMLEFT", 0, -14)
	local buffBox, buffText = CreateNumberBox(panel, "Buff ID (optional)", 110)
	buffText:SetPoint("TOPLEFT", itemText, "TOPLEFT", 115, 0)

	local kindIndex = 1
	local kindButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	kindButton:SetSize(120, 22)
	kindButton:SetPoint("LEFT", buffBox, "RIGHT", 12, 0)
	local function UpdateKindButton()
		kindButton:SetText("Type: " .. (Items.KIND_LABELS[KIND_CHOICES[kindIndex]] or "Auto"))
	end
	kindButton:SetScript("OnClick", function()
		kindIndex = kindIndex % #KIND_CHOICES + 1
		UpdateKindButton()
	end)
	UpdateKindButton()

	local addButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	addButton:SetSize(70, 22)
	addButton:SetPoint("LEFT", kindButton, "RIGHT", 8, 0)
	addButton:SetText("Add")

	local message = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	message:SetPoint("TOPLEFT", itemBox, "BOTTOMLEFT", -6, -6)

	local function Add()
		local kind = KIND_CHOICES[kindIndex]
		if kind == "auto" then
			kind = nil
		end
		local added, result = Items:AddManual(itemBox:GetNumber(), buffBox:GetNumber(), kind)
		if added then
			message:SetText(("Added as %s. Wrong type? Click it in the list to change it."):format(Items.KIND_LABELS[result]))
			message:SetTextColor(0.35, 0.9, 0.35)
			itemBox:SetText("")
			buffBox:SetText("")
			itemBox:ClearFocus()
			buffBox:ClearFocus()
			kindIndex = 1
			UpdateKindButton()
		else
			message:SetText(result)
			message:SetTextColor(1, 0.3, 0.3)
		end
	end
	addButton:SetScript("OnClick", Add)
	itemBox:SetScript("OnEnterPressed", Add)
	buffBox:SetScript("OnEnterPressed", Add)

	local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", message, "BOTTOMLEFT", 0, -22)
	scroll:SetPoint("BOTTOMRIGHT", -30, 10)
	local keepText = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	keepText:SetPoint("BOTTOM", scroll, "TOPRIGHT", -84 - KEEP_WIDTH / 2, 4)
	keepText:SetText("Keep")

	panel.content = CreateFrame("Frame", nil, scroll)
	panel.content:SetSize(1, 1)
	scroll:SetScrollChild(panel.content)
	panel.scroll = scroll

	-- The line that shows where a dragged item will go.
	panel.marker = CreateFrame("Frame", nil, panel.content)
	panel.marker:SetHeight(2)
	panel.marker:SetFrameLevel(panel.content:GetFrameLevel() + 10)
	panel.marker.line = panel.marker:CreateTexture(nil, "OVERLAY")
	panel.marker.line:SetAllPoints()
	panel.marker.line:SetColorTexture(0.35, 0.9, 0.35, 0.9)
	panel.marker:Hide()
	scroll:HookScript("OnSizeChanged", function(_, width)
		panel.content:SetWidth(width)
	end)

	panel.empty = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	panel.empty:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, -4)

	panel:SetScript("OnHide", StopRowDrag)
	panel:SetScript("OnShow", function()
		message:SetText("")
		panel.content:SetWidth(scroll:GetWidth())
		ns.RefreshItemList()
	end)
end

function ns.CreateSettings()
	mainCategory = Settings.RegisterVerticalLayoutCategory("TinyConsumeCheck")

	local function OnChanged()
		ns.Tracker:ApplySettings()
	end

	local function AddCheckbox(key, name, tooltip, db, defaults, callback)
		local setting = Settings.RegisterAddOnSetting(mainCategory, "TINYCONSUMECHECK_" .. key:upper(), key,
			db or ns.db, Settings.VarType.Boolean, name, (defaults or ns.defaults)[key])
		setting:SetValueChangedCallback(callback or OnChanged)
		Settings.CreateCheckbox(mainCategory, setting, tooltip)
	end

	AddCheckbox("autoScan", "Auto scan bags",
		"Add consumables from your bags to the list automatically. Turn this off if you carry many you don't want to track, for example as an alchemist. What is already on the list stays, and you can add more by dropping them on the tracker or by item ID. Saved per character.",
		ns.charDB, ns.charDefaults, function()
			ns.QueueUpdate(true, true)
		end)
	AddCheckbox("showSolo", "Show when solo", "Show the tracker when you are not in a group.")
	AddCheckbox("showParty", "Show in a party", "Show the tracker when you are in a party.")
	AddCheckbox("showRaid", "Show in a raid", "Show the tracker when you are in a raid group.")
	AddCheckbox("onlyInstance", "Only inside instances",
		"Hide the tracker outside dungeons, raids and battlegrounds. The options above still apply.")
	AddCheckbox("onlyMissing", "Only list missing buffs", "Hide consumables whose buff is active, and supplies you have enough of.")
	AddCheckbox("locked", "Lock position", "Stop the tracker from being dragged.")

	local function AddPercentSlider(key, name, tooltip, low, high)
		local setting = Settings.RegisterAddOnSetting(mainCategory, "TINYCONSUMECHECK_" .. key:upper(), key,
			ns.db, Settings.VarType.Number, name, ns.defaults[key])
		setting:SetValueChangedCallback(OnChanged)
		local options = Settings.CreateSliderOptions(low, high, 0.05)
		options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
			return ("%d%%"):format(math.floor(value * 100 + 0.5))
		end)
		Settings.CreateSlider(mainCategory, setting, options, tooltip)
	end

	AddPercentSlider("scale", "Tracker scale", "Size of the tracker.", 0.6, 2)
	AddCheckbox("clickToUse", "Click to use",
		"Click a row in the tracker to use that item from your bags. Works out of combat only. Clicks that would waste a buff are blocked, see the refresh limit below.")
	AddPercentSlider("refreshLimit", "Refresh limit",
		"A click does nothing while more of the buff than this is left. Shift-click uses the item anyway.", 0, 1)

	AddCheckbox("shoppingList", "Shopping list at the auction house",
		"Show a list of what to buy when you open the auction house and something needs restocking. One button searches the next item, a second click buys it. Fill in how many to keep of each item under Consumables.")

	CreateItemPanel()
	Settings.RegisterCanvasLayoutSubcategory(mainCategory, panel, "Consumables")
	Settings.RegisterAddOnCategory(mainCategory)
end
