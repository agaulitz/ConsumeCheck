local _, ns = ...

local Items = ns.Items
local ROW_HEIGHT = 24

local mainCategory
local panel
local listRows = {}

-- Options for the type button. The first one lets the addon decide.
local KIND_CHOICES = { "auto", "elixir", "flask", "food", "weapon", "other" }

function ns.OpenSettings()
	if InCombatLockdown() then
		ns.Print("The settings can't be opened in combat.")
		return
	end
	Settings.OpenToCategory(mainCategory:GetID())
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

	row.info = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	row.info:SetPoint("RIGHT", row.remove, "LEFT", -10, 0)
	row.info:SetJustifyH("RIGHT")

	row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
	row.label:SetPoint("RIGHT", row.info, "LEFT", -10, 0)
	row.label:SetJustifyH("LEFT")
	row.label:SetWordWrap(false)

	row:SetScript("OnEnter", function()
		GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
		GameTooltip:SetItemByID(row.itemID)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", GameTooltip_Hide)

	listRows[index] = row
	return row
end

function ns.RefreshItemList()
	if not panel or not panel:IsVisible() then
		return
	end

	local list = Items:GetSorted()
	for index, item in ipairs(list) do
		local entry = item.entry
		local row = listRows[index] or CreateListRow(index)
		row.itemID = item.id
		row.check:SetChecked(Items:IsEnabled(entry))
		row.icon:SetTexture(C_Item.GetItemIconByID(item.id))
		row.label:SetText(entry.name or ("Item " .. item.id))

		local info = Items.KIND_LABELS[entry.kind] or ""
		if entry.kind == "food" and not entry.buffFood and not entry.manual then
			info = "Food, no buff"
		end
		row.info:SetText(("%s   x%d   ID %d"):format(info, C_Item.GetItemCount(item.id), item.id))

		-- With auto scan on, something in the bags would come straight back, so it can only be unticked.
		row.remove:SetShown(entry.manual or not ns.charDB.autoScan or not Items:IsInBags(item.id))
		row:Show()
	end
	for index = #list + 1, #listRows do
		listRows[index]:Hide()
	end

	panel.empty:SetText(ns.charDB.autoScan and "No consumables found in your bags yet."
		or "Nothing here yet. Auto scan is off, so add consumables by item ID.")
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
	help:SetText("Tick what you want to track. Something missing? Add it by item ID. The buff ID is only needed when the buff doesn't match the item.")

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
		local itemID = itemBox:GetNumber()
		local added, reason = Items:AddManual(itemID, buffBox:GetNumber(), kind)
		if added then
			message:SetText("Added.")
			message:SetTextColor(0.35, 0.9, 0.35)
			itemBox:SetText("")
			buffBox:SetText("")
			itemBox:ClearFocus()
			buffBox:ClearFocus()
			kindIndex = 1
			UpdateKindButton()
		else
			message:SetText(reason)
			message:SetTextColor(1, 0.3, 0.3)
		end
	end
	addButton:SetScript("OnClick", Add)
	itemBox:SetScript("OnEnterPressed", Add)
	buffBox:SetScript("OnEnterPressed", Add)

	local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", message, "BOTTOMLEFT", 0, -22)
	scroll:SetPoint("BOTTOMRIGHT", -30, 10)
	panel.content = CreateFrame("Frame", nil, scroll)
	panel.content:SetSize(1, 1)
	scroll:SetScrollChild(panel.content)
	scroll:HookScript("OnSizeChanged", function(_, width)
		panel.content:SetWidth(width)
	end)

	panel.empty = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	panel.empty:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, -4)

	panel:SetScript("OnShow", function()
		message:SetText("")
		panel.content:SetWidth(scroll:GetWidth())
		ns.RefreshItemList()
	end)
end

function ns.CreateSettings()
	mainCategory = Settings.RegisterVerticalLayoutCategory("TinyConsumeChecker")

	local function OnChanged()
		ns.Tracker:ApplySettings()
	end

	local function AddCheckbox(key, name, tooltip, db, defaults, callback)
		local setting = Settings.RegisterAddOnSetting(mainCategory, "TINYCONSUMECHECKER_" .. key:upper(), key,
			db or ns.db, Settings.VarType.Boolean, name, (defaults or ns.defaults)[key])
		setting:SetValueChangedCallback(callback or OnChanged)
		Settings.CreateCheckbox(mainCategory, setting, tooltip)
	end

	AddCheckbox("autoScan", "Auto scan bags",
		"Add consumables from your bags to the list automatically. Turn this off if you carry many you don't want to track, for example as an alchemist. What is already on the list stays, and you can add more by item ID. Saved per character.",
		ns.charDB, ns.charDefaults, function()
			ns.QueueUpdate(true, true)
		end)
	AddCheckbox("showSolo", "Show when solo", "Show the tracker when you are not in a group.")
	AddCheckbox("showParty", "Show in a party", "Show the tracker when you are in a party.")
	AddCheckbox("showRaid", "Show in a raid", "Show the tracker when you are in a raid group.")
	AddCheckbox("onlyInstance", "Only inside instances",
		"Hide the tracker outside dungeons, raids and battlegrounds. The options above still apply.")
	AddCheckbox("onlyMissing", "Only list missing buffs", "Hide consumables whose buff is active.")
	AddCheckbox("locked", "Lock position", "Stop the tracker from being dragged.")

	local function AddPercentSlider(key, name, tooltip, low, high)
		local setting = Settings.RegisterAddOnSetting(mainCategory, "TINYCONSUMECHECKER_" .. key:upper(), key,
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

	CreateItemPanel()
	Settings.RegisterCanvasLayoutSubcategory(mainCategory, panel, "Consumables")
	Settings.RegisterAddOnCategory(mainCategory)
end
