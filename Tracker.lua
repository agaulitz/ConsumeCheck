local _, ns = ...

local Tracker = {}
ns.Tracker = Tracker

local ROW_HEIGHT = 16
local ICON_SIZE = ROW_HEIGHT - 2
local PADDING = 4
local GAP = 4
local BUTTON_SIZE = 16

local GREEN = { 0.35, 0.9, 0.35 }
local RED = { 1, 0.3, 0.3 }
local YELLOW = { 1, 0.82, 0 }
local GREY = { 0.7, 0.7, 0.7 }
local WHITE = { 1, 1, 1 }

local frame
local rows = {}
local titles = {} -- the section titles by section name
local dropZones = {}
-- Room for "missing", so the window does not change size when a buff turns on or off.
local minStatusWidth = 0

local function FormatTime(seconds)
	if seconds >= 3600 then
		return ("%dh %dm"):format(math.floor(seconds / 3600), math.floor(seconds % 3600 / 60))
	elseif seconds >= 60 then
		return ("%dm"):format(math.floor(seconds / 60))
	end
	return ("%ds"):format(math.max(0, math.floor(seconds)))
end
ns.FormatTime = FormatTime

-- The position is saved in UIParent units, so it stays put when the scale changes.
local function ApplyPosition()
	local position = ns.db.position
	local scale = ns.db.scale
	frame:SetScale(scale)
	frame:ClearAllPoints()
	if position then
		frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", position.x / scale, position.y / scale)
	else
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	end
end

local function StartDrag()
	ns.Use:OnDragStart()
	if not ns.db.locked then
		frame:StartMoving()
	end
end

local function StopDrag()
	frame:StopMovingOrSizing()
	local scale = frame:GetScale()
	ns.db.position = {
		x = frame:GetLeft() * scale,
		y = frame:GetTop() * scale - UIParent:GetHeight(),
	}
	ApplyPosition()
end

local function ShowRowTooltip(row)
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:SetItemByID(row.itemID)
	if row.stale then
		GameTooltip:AddLine("Buffs are hidden from addons right now. This is the last known state.", 1, 0.82, 0, true)
	end
	if ns.Use:IsOn() and not row.supply then
		GameTooltip:AddLine(("Click to use. Blocked while more than %d%% of the buff is left, Shift-click to use it anyway."):format(
			math.floor(ns.db.refreshLimit * 100 + 0.5)), 0.35, 0.9, 0.35, true)
	end
	GameTooltip:Show()
end

-- Puts a row or title on a line of the list, the first line being 1.
local function PlaceOnLine(row, line)
	if row.line ~= line then
		row.line = line
		local top = -PADDING - (line - 1) * ROW_HEIGHT
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", PADDING, top)
		row:SetPoint("TOPRIGHT", -PADDING, top)
	end
end

local function CreateRow(index)
	local row = CreateFrame("Button", nil, frame.body, "InsecureActionButtonTemplate")
	row:SetHeight(ROW_HEIGHT)

	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(ICON_SIZE, ICON_SIZE)
	row.icon:SetPoint("LEFT")
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	row.status = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	row.status:SetPoint("RIGHT")
	row.status:SetJustifyH("RIGHT")
	row.status:SetText("missing")
	minStatusWidth = math.max(minStatusWidth, row.status:GetUnboundedStringWidth())

	row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	row.label:SetPoint("LEFT", row.icon, "RIGHT", GAP, 0)
	row.label:SetPoint("RIGHT", row.status, "LEFT", -GAP, 0)
	row.label:SetJustifyH("LEFT")
	row.label:SetWordWrap(false)

	row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
	row.highlight:SetAllPoints()
	row.highlight:SetColorTexture(1, 1, 1, 0.12)

	row:SetScript("OnEnter", ShowRowTooltip)
	row:SetScript("OnLeave", GameTooltip_Hide)
	row:RegisterForDrag("LeftButton")
	row:SetScript("OnDragStart", StartDrag)
	row:SetScript("OnDragStop", StopDrag)
	ns.Use:SetupRow(row)
	row:SetMouseMotionEnabled(true)

	rows[index] = row
	return row
end

-- Clicking a title folds its section. foldKey is where that is saved.
local function CreateTitle(name, foldKey)
	local title = CreateFrame("Button", nil, frame.body)
	title:SetHeight(ROW_HEIGHT)

	title.text = title:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	title.text:SetPoint("LEFT")

	title.highlight = title:CreateTexture(nil, "HIGHLIGHT")
	title.highlight:SetAllPoints()
	title.highlight:SetColorTexture(1, 1, 1, 0.12)

	-- The end of a drag must not count as a click.
	local dragged = false
	title:RegisterForDrag("LeftButton")
	title:SetScript("OnMouseDown", function()
		dragged = false
	end)
	title:SetScript("OnDragStart", function()
		dragged = true
		StartDrag()
	end)
	title:SetScript("OnDragStop", StopDrag)
	title:SetScript("OnClick", function()
		if not dragged then
			ns.db[foldKey] = not ns.db[foldKey]
			Tracker:Refresh()
		end
	end)

	titles[name] = title
	return title
end

-- Covers part of the tracker while there is an item on the cursor, so dropping it adds the
-- item. It also keeps that click from using the row below.
local function CreateDropZone(parent)
	local zone = CreateFrame("Button", nil, parent)
	zone:SetAllPoints()
	zone:SetFrameLevel(parent:GetFrameLevel() + 10)
	zone:Hide()

	zone.highlight = zone:CreateTexture(nil, "HIGHLIGHT")
	zone.highlight:SetAllPoints()
	zone.highlight:SetColorTexture(0.35, 0.9, 0.35, 0.25)

	-- An item can be dragged here, or picked up with a click and dropped with another.
	local function OnDrop()
		ns.Items:AddFromCursor()
		Tracker:UpdateDropZones()
	end
	zone:SetScript("OnReceiveDrag", OnDrop)
	zone:SetScript("OnClick", OnDrop)
	zone:SetScript("OnEnter", function()
		GameTooltip:SetOwner(zone, "ANCHOR_RIGHT")
		GameTooltip:SetText("Drop to track this item")
		GameTooltip:Show()
	end)
	zone:SetScript("OnLeave", GameTooltip_Hide)

	dropZones[#dropZones + 1] = zone
end

function Tracker:UpdateDropZones()
	local hasItem = GetCursorInfo() == "item"
	for _, zone in ipairs(dropZones) do
		zone:SetShown(hasItem)
	end
end

function Tracker:Create()
	frame = CreateFrame("Frame", "TinyConsumeCheckTracker", UIParent)
	frame:SetSize(BUTTON_SIZE, BUTTON_SIZE)
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	-- The addon saves the position itself.
	frame:SetDontSavePosition(true)
	frame:Hide()

	local button = CreateFrame("Button", nil, frame)
	button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
	button:SetPoint("TOPLEFT")
	button.background = button:CreateTexture(nil, "BACKGROUND")
	button.background:SetAllPoints()
	button.background:SetColorTexture(0, 0, 0, 0.45)
	button.text = button:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	button.text:SetPoint("CENTER", 0, 1)
	button.text:SetText("-")
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetScript("OnDragStart", StartDrag)
	button:SetScript("OnDragStop", StopDrag)
	button:SetScript("OnClick", function(_, mouseButton)
		if mouseButton == "RightButton" then
			ns.OpenSettings()
		else
			ns.db.collapsed = not ns.db.collapsed
			Tracker:Refresh()
		end
	end)
	frame.button = button

	local body = CreateFrame("Frame", nil, frame)
	body:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -1)
	body.background = body:CreateTexture(nil, "BACKGROUND")
	body.background:SetAllPoints()
	body.background:SetColorTexture(0, 0, 0, 0.45)
	body.empty = body:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	body.empty:SetPoint("CENTER")
	body.empty:SetText("No consumables tracked")
	body:RegisterForDrag("LeftButton")
	body:SetScript("OnDragStart", StartDrag)
	body:SetScript("OnDragStop", StopDrag)
	frame.body = body

	CreateDropZone(button)
	CreateDropZone(body)

	self:ApplySettings()
	C_Timer.NewTicker(1, function()
		if frame:IsShown() then
			Tracker:Refresh()
		end
	end)
end

function Tracker:ApplySettings()
	ApplyPosition()
	frame.body:EnableMouse(not ns.db.locked)
	self:Refresh()
end

function Tracker:ResetPosition()
	ns.db.position = nil
	ApplyPosition()
end

local function UpdateRow(row, data)
	row.itemID = data.itemID
	row.slot = data.slot
	row.stale = data.stale
	row.supply = data.supply
	row.icon:SetTexture(data.icon)
	if data.supply then
		row.label:SetText(data.label)
	else
		row.label:SetText(("%s |cff999999%d|r"):format(data.label, data.count))
	end

	if data.supply then
		row.status:SetText(data.keep and ("%d/%d"):format(data.count, data.keep) or ("%d"):format(data.count))
		row.status:SetTextColor(unpack(data.count == 0 and RED or data.low and YELLOW or data.keep and GREEN or WHITE))
	elseif not data.active then
		row.status:SetText("missing")
		row.status:SetTextColor(unpack(RED))
	else
		row.status:SetText(data.expires > 0 and FormatTime(data.expires - GetTime()) or "on")
		row.status:SetTextColor(unpack(GREEN))
	end
	row:SetAlpha(data.stale and 0.6 or 1)

	-- Without click to use, clicks go through to the tracker so it can be dragged by its rows.
	local clickable = ns.Use:IsOn() and not data.supply
	row:SetMouseClickEnabled(clickable)
	row.highlight:SetShown(clickable)
	row:Show()
end

-- Makes the window just wide enough for the longest name.
local function UpdateWidth(shown, nothingTracked)
	local width
	if nothingTracked then
		width = frame.body.empty:GetUnboundedStringWidth()
	else
		local labelWidth, statusWidth = 0, minStatusWidth
		for index = 1, shown do
			labelWidth = math.max(labelWidth, rows[index].label:GetUnboundedStringWidth())
			statusWidth = math.max(statusWidth, rows[index].status:GetUnboundedStringWidth())
		end
		for _, title in pairs(titles) do
			if title:IsShown() then
				labelWidth = math.max(labelWidth, title.text:GetUnboundedStringWidth())
			end
		end
		-- One gap more than the row uses, so rounding never cuts off a name.
		width = ICON_SIZE + labelWidth + statusWidth + GAP * 3
	end
	width = math.ceil(width) + PADDING * 2
	frame.body:SetWidth(width)
	return width
end

-- The frame itself is only as big as the button. This keeps the list on screen as well.
local function SetClampWidth(width)
	if frame.clampWidth ~= width then
		frame.clampWidth = width
		frame:SetClampRectInsets(0, width - BUTTON_SIZE, 0, 0)
	end
end

-- Is this row fine as it is, with nothing to do for the player?
local function IsFine(row)
	if row.supply then
		return not row.low
	end
	return row.active
end

-- Is there nothing of it at all: no buff, or none of the supply in the bags?
local function IsMissing(row)
	if row.supply then
		return row.count == 0
	end
	return not row.active
end

-- Lists one section below what is there already. Returns the new number of rows and lines.
local function ShowSection(name, foldKey, data, withTitle, shown, line)
	local title = titles[name] or CreateTitle(name, foldKey)
	local listed, allFine, anyMissing = {}, true, false
	for _, row in ipairs(data) do
		local fine = IsFine(row)
		allFine = allFine and fine
		anyMissing = anyMissing or IsMissing(row)
		if not (ns.db.onlyMissing and fine) then
			listed[#listed + 1] = row
		end
	end

	withTitle = withTitle and #listed > 0
	local folded = withTitle and ns.db[foldKey]
	title:SetShown(withTitle)
	if withTitle then
		line = line + 1
		PlaceOnLine(title, line)
		title.text:SetText(folded and name .. " +" or name)
		-- What is folded away can still need attention.
		title.text:SetTextColor(unpack(folded and (anyMissing and RED or not allFine and YELLOW) or GREY))
	end

	if not folded then
		for _, row in ipairs(listed) do
			shown, line = shown + 1, line + 1
			local rowFrame = rows[shown] or CreateRow(shown)
			PlaceOnLine(rowFrame, line)
			UpdateRow(rowFrame, row)
		end
	end
	return shown, line
end

function Tracker:Refresh()
	if not ns.ShouldShow() then
		frame:Hide()
		return
	end
	frame:Show()

	local buffs, supplies = ns.Buffs:GetRows(), ns.Items:GetSupplyRows()
	local missing = 0
	for _, row in ipairs(buffs) do
		if not row.active then
			missing = missing + 1
		end
	end

	-- The button alone tells whether any buff is missing, also when collapsed. Supplies don't count.
	local color = #buffs == 0 and GREY or missing > 0 and RED or GREEN
	frame.button.text:SetTextColor(unpack(color))

	if ns.db.collapsed then
		frame.body:Hide()
		SetClampWidth(BUTTON_SIZE)
		return
	end

	-- Titles only help to tell two sections apart.
	local withTitles = #buffs > 0 and #supplies > 0
	local shown, line = ShowSection("Buffs", "foldBuffs", buffs, withTitles, 0, 0)
	shown, line = ShowSection("Supplies", "foldSupplies", supplies, withTitles, shown, line)
	for index = shown + 1, #rows do
		rows[index]:Hide()
	end

	local nothingTracked = #buffs == 0 and #supplies == 0
	frame.body.empty:SetShown(nothingTracked)
	frame.body:SetHeight(math.max(line, 1) * ROW_HEIGHT + PADDING * 2)
	-- With "only missing" on and nothing missing there is nothing to list.
	local hasBody = line > 0 or nothingTracked
	frame.body:SetShown(hasBody)
	SetClampWidth(hasBody and UpdateWidth(shown, nothingTracked) or BUTTON_SIZE)
end
