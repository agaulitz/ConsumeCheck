local _, ns = ...

local Items = ns.Items

-- A shopping list for the auction house, in the style of the tracker. Searching is free for
-- addons, but the game only lets a purchase start from a click. So one button does both in
-- turn: search the next item, then buy it at the price shown.
local Restock = {}
ns.Restock = Restock

local ROW_HEIGHT = 16
local ICON_SIZE = ROW_HEIGHT - 2
local PADDING = 4
local GAP = 4

-- Seconds to wait for the auction house before giving up on an answer.
local ANSWER_TIME = 10
-- A price has to be on screen this long before it can be bought, so a double click on
-- "Search" never buys.
local READ_TIME = 0.5
-- Seconds after which a purchase that never showed up in the mailbox is forgotten.
local DELIVERY_TIME = 600

local SORTS = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }

local RED = { 1, 0.3, 0.3 }
local GREY = { 0.7, 0.7, 0.7 }
local WHITE = { 1, 1, 1 }

local frame
local rows = {}
local atAuctionHouse = false

-- Each item on the list: { id, name, note, color, offer, done }.
-- note is what the last search or purchase led to. offer is { need, quantity, total } while
-- there is a price to accept. done means the button skips it.
local list = {}
local current  -- the item last searched
local currentIndex = 1 -- where it is on the list, or was before it was stocked
local state    -- nil, "search", "quote" (waiting for the final price) or "buy"
local searchSent = false
local offerTime = 0
local waitID = 0
local purchase -- { id, quantity, item }, the purchase the auction house has yet to confirm

-- What the player has: bags, bank, and bought items still waiting in the mailbox.
local function GetStock(itemID)
	local mail = ns.charDB.mail[itemID]
	return C_Item.GetItemCount(itemID, true) + (mail and mail.count or 0)
end

local function GetNeed(itemID)
	local entry = ns.charDB.items[itemID]
	return math.max(0, (entry and entry.keep or 0) - GetStock(itemID))
end

local function AddToMail(itemID, quantity)
	local mail = ns.charDB.mail[itemID]
	ns.charDB.mail[itemID] = {
		count = (mail and mail.count or 0) + quantity,
		time = GetServerTime(),
		arrived = false,
	}
end

local function ScanMail()
	local shown, total = GetInboxNumItems()
	if shown == 0 and HasNewMail() then
		return -- not loaded yet
	end

	local found = {}
	for index = 1, shown do
		local cashOnDelivery = select(6, GetInboxHeaderInfo(index))
		if (cashOnDelivery or 0) == 0 then
			for slot = 1, ATTACHMENTS_MAX_RECEIVE do
				local _, itemID, _, count = GetInboxItem(index, slot)
				if itemID then
					found[itemID] = (found[itemID] or 0) + (count or 1)
				end
			end
		end
	end

	for itemID, entry in pairs(ns.charDB.items) do
		local count, known = found[itemID] or 0, ns.charDB.mail[itemID]
		-- Still on its way, or in a part of a full mailbox that is not shown yet?
		local onItsWay = known and count < known.count and (shown < total
			or not known.arrived and GetServerTime() - known.time < DELIVERY_TIME)
		if not onItsWay then
			ns.charDB.mail[itemID] = count > 0 and (known or entry.keep)
				and { count = count, time = GetServerTime(), arrived = true } or nil
		end
	end
	Restock:Refresh()
end

local function SetNote(item, note, color)
	item.note, item.color = note, color
end

-- Starts a new state. If it has not changed after a while, onTimeout runs.
local function SetState(newState, onTimeout)
	state = newState
	waitID = waitID + 1
	if onTimeout then
		local id = waitID
		C_Timer.After(ANSWER_TIME, function()
			if waitID == id then
				SetState(nil)
				onTimeout()
				Restock:Refresh()
			end
		end)
	end
end

-- The next item to search, starting after the current one.
local function GetNextItem()
	-- Once the current item is stocked and gone, the next one has taken its place.
	local start = list[currentIndex] == current and currentIndex or currentIndex - 1
	for step = 1, #list do
		local item = list[(start + step - 1) % #list + 1]
		if not item.done and GetNeed(item.id) > 0 then
			return item
		end
	end
end

local function SendSearch()
	local item = current
	local itemKey = C_AuctionHouse.MakeItemKey(item.id)
	local info = C_AuctionHouse.GetItemKeyInfo(itemKey)
	-- A search is ignored while the game does not know the item or is busy. The events
	-- for both call this again.
	if not info then
		return
	end
	if not info.isCommodity then
		-- Sold as separate auctions, which this list can't buy. Show them in the normal window.
		SetState(nil)
		item.done = true
		SetNote(item, "buy it by hand", GREY)
		if AuctionHouseFrame and AuctionHouseFrame:SetSearchText(item.name) then
			AuctionHouseFrame.SearchBar:StartSearch()
		end
		Restock:Refresh()
		return
	end
	if C_AuctionHouse.IsThrottledMessageSystemReady() then
		searchSent = true
		C_AuctionHouse.SendSearchQuery(itemKey, SORTS, false)
	end
end

function Restock:Search(item)
	-- A purchase that has started is finished first.
	if not atAuctionHouse or state == "quote" or state == "buy" then
		return
	end

	item.offer = nil
	SetNote(item, nil)
	if GetNeed(item.id) > 0 then
		current = item
		item.done = false
		SetNote(item, "searching", GREY)
		searchSent = false
		SetState("search", function()
			SetNote(item, "no answer", RED)
		end)
		SendSearch()
	end
	self:Refresh()
end

-- The cheapest way to get this many: the number available and what they cost.
local function GetCheapest(itemID, need)
	local quantity, total = 0, 0
	for index = 1, C_AuctionHouse.GetNumCommoditySearchResults(itemID) do
		local result = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, index)
		if result then
			local take = math.min(result.quantity - result.numOwnerItems, need - quantity)
			quantity = quantity + take
			total = total + take * result.unitPrice
		end
		if quantity >= need then
			break
		end
	end
	return quantity, total
end

local function SetOffer(item, need, quantity, total)
	SetState(nil)
	local price = GetMoneyString(total, true)
	if total > GetMoney() then
		item.done = true
		SetNote(item, price .. ", not enough gold", RED)
		return
	end
	item.offer = { need = need, quantity = quantity, total = total }
	offerTime = GetTime()
	SetNote(item, quantity < need and ("only %d for %s"):format(quantity, price) or price, WHITE)
end

local function OnResults(itemID)
	if state ~= "search" or not searchSent or current.id ~= itemID then
		return
	end
	local hasAll = C_AuctionHouse.HasFullCommoditySearchResults(itemID)
	if not hasAll and C_AuctionHouse.GetNumCommoditySearchResults(itemID) == 0 then
		-- The game sometimes answers before it has any results.
		searchSent = false
		SendSearch()
		return
	end

	local need = GetNeed(itemID)
	local quantity, total = GetCheapest(itemID, need)
	if quantity < need and not hasAll then
		C_AuctionHouse.RequestMoreCommoditySearchResults(itemID)
		return
	end
	if quantity > 0 then
		SetOffer(current, need, quantity, total)
	else
		SetState(nil)
		current.done = true
		SetNote(current, need > 0 and "none for sale" or nil, GREY)
	end
	Restock:Refresh()
end

-- Has to run from a click, or the game refuses it.
local function Buy(item)
	if GetTime() - offerTime < READ_TIME then
		return
	end
	if GetNeed(item.id) ~= item.offer.need then
		-- The bags or the amount to keep changed since the search.
		Restock:Search(item)
		return
	end
	SetNote(item, "buying", GREY)
	SetState("quote", function()
		C_AuctionHouse.CancelCommoditiesPurchase()
		item.offer = nil
		SetNote(item, "no answer", RED)
	end)
	C_AuctionHouse.StartCommoditiesPurchase(item.id, item.offer.quantity)
	Restock:Refresh()
end

local function OnFinalPrice(total)
	if state ~= "quote" then
		return
	end
	local item = current
	local offer = item.offer
	if total > offer.total then
		-- Never pay more than was on the button. Show the new price and wait for another click.
		C_AuctionHouse.CancelCommoditiesPurchase()
		ns.Print(("The price of %s went up, so nothing was bought. Check the new price."):format(item.name))
		item.offer = nil
		SetOffer(item, offer.need, offer.quantity, total)
	else
		purchase = { id = item.id, quantity = offer.quantity, item = item }
		SetState("buy", function()
			-- It may still have gone through, so don't offer to buy it again.
			item.offer = nil
			item.done = true
			SetNote(item, "no answer, check your mail", RED)
		end)
		C_AuctionHouse.ConfirmCommoditiesPurchase(item.id, offer.quantity)
	end
	Restock:Refresh()
end

local function OnBought()
	if not purchase then
		return
	end
	local item = purchase.item
	AddToMail(purchase.id, purchase.quantity)
	purchase = nil
	item.offer = nil
	-- Bought all there was, but it was not enough? Then there is nothing more to search.
	item.done = GetNeed(item.id) > 0
	SetNote(item, item.done and "none for sale" or nil, GREY)
	if state == "buy" then
		SetState(nil)
	end
	Restock:Refresh()
	if atAuctionHouse and #list == 0 then
		ns.Print("Everything is restocked.")
	end
end

local function OnNotBought()
	if state ~= "quote" and state ~= "buy" then
		return
	end
	purchase = nil
	C_AuctionHouse.CancelCommoditiesPurchase()
	SetState(nil)
	ns.Print(("%s could not be bought at that price, searching again."):format(current.name))
	Restock:Search(current)
end

local function OnButtonClick()
	if state then
		return
	end
	if current and current.offer then
		Buy(current)
		return
	end
	local item = GetNextItem()
	if item then
		Restock:Search(item)
	end
end

-- Every item there is too little of. Items already on the list keep what is known about them.
local function UpdateList()
	local known = {}
	for _, item in ipairs(list) do
		known[item.id] = item
	end
	list = {}
	for _, sorted in ipairs(Items:GetSorted()) do
		if GetNeed(sorted.id) > 0 then
			local item = known[sorted.id] or { id = sorted.id }
			item.name = sorted.entry.name or ("Item " .. sorted.id)
			list[#list + 1] = item
			if item == current then
				currentIndex = #list
			end
		end
	end
end

local function ShowRowTooltip(row)
	local itemID = row.item.id
	local mail = ns.charDB.mail[itemID]
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:SetItemByID(itemID)
	GameTooltip:AddLine(("%d in bags and bank, %d in the mail."):format(
		C_Item.GetItemCount(itemID, true), mail and mail.count or 0), 1, 0.82, 0, true)
	GameTooltip:AddLine("Click to search.", 0.35, 0.9, 0.35, true)
	GameTooltip:Show()
end

local function CreateRow(index)
	local row = CreateFrame("Button", nil, frame)
	local top = -PADDING - GAP - index * ROW_HEIGHT
	row:SetHeight(ROW_HEIGHT)
	row:SetPoint("TOPLEFT", PADDING, top)
	row:SetPoint("TOPRIGHT", -PADDING, top)

	row.selected = row:CreateTexture(nil, "BACKGROUND")
	row.selected:SetAllPoints()
	row.selected:SetColorTexture(1, 1, 1, 0.08)

	row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
	row.highlight:SetAllPoints()
	row.highlight:SetColorTexture(1, 1, 1, 0.12)

	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(ICON_SIZE, ICON_SIZE)
	row.icon:SetPoint("LEFT")
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	row.price = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	row.price:SetPoint("RIGHT")
	row.price:SetJustifyH("RIGHT")

	row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	row.label:SetPoint("LEFT", row.icon, "RIGHT", GAP, 0)
	row.label:SetPoint("RIGHT", row.price, "LEFT", -GAP, 0)
	row.label:SetJustifyH("LEFT")
	row.label:SetWordWrap(false)

	row:RegisterForDrag("LeftButton")
	row:SetScript("OnDragStart", function()
		frame:StartMoving()
	end)
	row:SetScript("OnDragStop", function()
		frame:StopMovingOrSizing()
	end)
	row:SetScript("OnClick", function()
		Restock:Search(row.item)
	end)
	row:SetScript("OnEnter", ShowRowTooltip)
	row:SetScript("OnLeave", GameTooltip_Hide)

	rows[index] = row
	return row
end

local function UpdateRow(row, item)
	local need = GetNeed(item.id)
	row.item = item
	row.icon:SetTexture(C_Item.GetItemIconByID(item.id))
	row.label:SetText(("%s |cff999999%d/%d|r"):format(item.name, GetStock(item.id), ns.charDB.items[item.id].keep))
	if item.note then
		row.price:SetText(("buy %d: %s"):format(need, item.note))
		row.price:SetTextColor(unpack(item.color))
	else
		row.price:SetText(("buy %d"):format(need))
		row.price:SetTextColor(unpack(RED))
	end
	row.selected:SetShown(item == current)
	row:Show()
end

-- Returns the text for the button and whether it can be clicked.
local function GetButtonText()
	if state == "search" then
		return "Searching...", false
	elseif state then
		return "Buying...", false
	elseif current and current.offer then
		return ("Buy %d for %s"):format(current.offer.quantity, GetMoneyString(current.offer.total, true)), true
	end
	local item = GetNextItem()
	if item then
		return "Search " .. item.name, true
	end
	return "Nothing left to search", false
end

function Restock:Refresh()
	if not frame:IsShown() then
		return
	end
	UpdateList()
	if #list == 0 then
		frame:Hide()
		return
	end

	-- The window grows when a text needs the room, but does not jump back and forth.
	local width = frame.contentWidth
	for index, item in ipairs(list) do
		local row = rows[index] or CreateRow(index)
		UpdateRow(row, item)
		width = math.max(width, ICON_SIZE + GAP * 4
			+ row.label:GetUnboundedStringWidth() + row.price:GetUnboundedStringWidth())
	end
	for index = #list + 1, #rows do
		rows[index]:Hide()
	end

	local text, enabled = GetButtonText()
	frame.button.text:SetText(text)
	frame.button.text:SetTextColor(unpack(enabled and WHITE or GREY))
	frame.button:SetEnabled(enabled)
	width = math.max(width, frame.button.text:GetUnboundedStringWidth() + ROW_HEIGHT + GAP * 4)

	frame.contentWidth = width
	frame:SetWidth(math.ceil(width) + PADDING * 2)
	frame:SetHeight((#list + 1) * ROW_HEIGHT + GAP + PADDING * 2)
end

-- Starts a fresh list. Returns false when there is nothing to buy.
function Restock:Open()
	list = {}
	current, purchase = nil, nil
	currentIndex = 1
	SetState(nil)

	frame.contentWidth = 0
	frame:SetScale(ns.db.scale)
	frame:ClearAllPoints()
	if AuctionHouseFrame then
		frame:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 8, 0)
	else
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	end
	frame:Show()
	self:Refresh()
	return #list > 0
end

-- /tcc restock, also for when the list does not open by itself.
function Restock:OnCommand()
	if not atAuctionHouse then
		ns.Print("Open the auction house first.")
	elseif state == "quote" or state == "buy" then
		frame:Show()
		self:Refresh()
	elseif not self:Open() then
		ns.Print("Nothing to restock. Set how many to keep of each item under Consumables in the settings.")
	end
end

local handlers = {}

function handlers.AUCTION_HOUSE_SHOW()
	atAuctionHouse = true
	-- One frame later, so the auction house window is there to stand next to.
	C_Timer.After(0, function()
		if atAuctionHouse and ns.db.shoppingList then
			Restock:Open()
		end
	end)
end

function handlers.AUCTION_HOUSE_CLOSED()
	atAuctionHouse = false
	if state == "quote" then
		C_AuctionHouse.CancelCommoditiesPurchase()
	end
	-- A purchase that was already confirmed can still be answered, see OnBought.
	SetState(nil)
	frame:Hide()
end

function handlers.ITEM_KEY_ITEM_INFO_RECEIVED(itemID)
	if state == "search" and not searchSent and current.id == itemID then
		SendSearch()
	end
end

function handlers.AUCTION_HOUSE_THROTTLED_SYSTEM_READY()
	if state == "search" and not searchSent then
		SendSearch()
	end
end

handlers.COMMODITY_SEARCH_RESULTS_UPDATED = OnResults
handlers.COMMODITY_SEARCH_RESULTS_ADDED = OnResults

function handlers.COMMODITY_PRICE_UPDATED(_, total)
	OnFinalPrice(total)
end

handlers.COMMODITY_PRICE_UNAVAILABLE = OnNotBought
handlers.COMMODITY_PURCHASE_FAILED = OnNotBought
handlers.COMMODITY_PURCHASE_SUCCEEDED = OnBought
handlers.MAIL_INBOX_UPDATE = ScanMail

-- A flat text button, like the "-" of the tracker.
local function CreateTextButton(onClick)
	local button = CreateFrame("Button", nil, frame)
	button:SetHeight(ROW_HEIGHT)
	button.background = button:CreateTexture(nil, "BACKGROUND")
	button.background:SetAllPoints()
	button.background:SetColorTexture(1, 1, 1, 0.08)
	button.highlight = button:CreateTexture(nil, "HIGHLIGHT")
	button.highlight:SetAllPoints()
	button.highlight:SetColorTexture(1, 1, 1, 0.12)
	button.text = button:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	button.text:SetPoint("CENTER")
	button:SetScript("OnClick", onClick)
	return button
end

function Restock:Create()
	frame = CreateFrame("Frame", nil, UIParent)
	frame:Hide()
	frame:SetFrameStrata("HIGH")
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	frame:SetDontSavePosition(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame.contentWidth = 0

	frame.background = frame:CreateTexture(nil, "BACKGROUND")
	frame.background:SetAllPoints()
	frame.background:SetColorTexture(0, 0, 0, 0.45)

	local close = CreateTextButton(function()
		frame:Hide()
	end)
	close:SetWidth(ROW_HEIGHT)
	close:SetPoint("TOPRIGHT", -PADDING, -PADDING)
	close.text:SetText("x")

	-- On top, so it stays under the mouse while the list gets shorter.
	frame.button = CreateTextButton(OnButtonClick)
	frame.button:SetPoint("TOPLEFT", PADDING, -PADDING)
	frame.button:SetPoint("RIGHT", close, "LEFT", -GAP, 0)

	local events = CreateFrame("Frame")
	for event in pairs(handlers) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", function(_, event, ...)
		handlers[event](...)
	end)
end
