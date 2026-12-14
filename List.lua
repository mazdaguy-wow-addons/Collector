-- Scrolling lists for Collector's own tabs (Zones, Wishlist), built on Blizzard's ScrollBox, and the
-- entry row they share: icon, name, a detail line, a waypoint pin and a wishlist star.
local _, ns = ...

-- A scrolling list filling `parent` between the given insets. init(row, data) draws one row.
function ns.CreateScrollList(parent, extent, init, left, top, right, bottom)
	local box = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
	box:SetPoint("TOPLEFT", left or 8, -(top or 8))
	box:SetPoint("BOTTOMRIGHT", -((right or 8) + 16), bottom or 8)
	local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
	bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 6, 0)
	bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 6, 0)
	local view = CreateScrollBoxListLinearView()
	view:SetElementExtent(extent)
	view:SetElementInitializer("CollectorListRowTemplate", function(row, data)
		row:SetHeight(extent)
		init(row, data)
	end)
	ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
	function box:SetList(list, keepPosition)
		self:SetDataProvider(CreateDataProvider(list), keepPosition and ScrollBoxConstants.RetainScrollPosition or nil)
	end
	return box
end

---------------------------------------------------------------------------------------------------
-- Opening an entry in its Blizzard tab

function ns.ShowEntry(kind, id)
	if kind == "mounts" then
		ns.OpenTab(ns.TAB.mounts)
		pcall(MountJournal_SelectByMountID, id)
	elseif kind == "pets" then
		ns.OpenTab(ns.TAB.pets)
		pcall(PetJournal_ShowPetCardBySpeciesID, id)
	elseif kind == "toys" then
		ns.OpenTab(ns.TAB.toys)
		local name = ns.EntryInfo("toys", id)
		if name and ToyBox.searchBox then ToyBox.searchBox:SetText(name) end
	end
end

---------------------------------------------------------------------------------------------------
-- Entry rows. data: { header = text } or { kind, id, places = optional, item = appearance itemID }

local KIND_LABEL = { mounts = "Mount", pets = "Pet", toys = "Toy", appearances = "Appearance" }

local function AppearanceInfo(itemID)
	local name = ns.ItemName(itemID)
	local icon = C_Item.GetItemIconByID(itemID)
	local look, item = ns.HasAppearance(itemID)
	-- 4th: the look is collected, but from another item
	return name or ("item " .. itemID), icon, look, look and not item
end
ns.AppearanceInfo = AppearanceInfo

-- "Collected", and for a look collected from another item, says so.
function ns.CollectedText(data)
	if data.fromOther then return "|cff20ff20Collected|r |cffaaaaaa(the look, from another item)|r" end
	return "|cff20ff20Collected|r"
end

local function Row_OnEnter(row)
	local data = row.data
	if not data or data.header then return end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	if data.kind == "appearances" then
		GameTooltip:SetItemByID(data.id)
	else
		local name, _, collected = ns.EntryInfo(data.kind, data.id)
		GameTooltip:SetText(name or "?")
		GameTooltip:AddLine(KIND_LABEL[data.kind] .. (collected and ": collected" or ": not collected"), collected and 0.2 or 0.6, collected and 1 or 0.6, collected and 0.2 or 0.6)
		local lines = ns.SourceLines(ns.ItemsOf(data.kind, data.id), ns.NotesOf(data.kind, data.id))
		if lines then
			GameTooltip:AddLine(" ")
			for _, line in ipairs(lines) do GameTooltip:AddLine(line, 1, 1, 1, true) end
		end
		if ns.IsUnobtainable(data.kind, data.id) then GameTooltip:AddLine("Not obtainable in Forever yet.", 1, 0.3, 0.3) end
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("Click: show it in its tab", 0.5, 0.8, 1)
	end
	GameTooltip:Show()
end

local function Build(row)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(26, 26)
	row.icon:SetPoint("LEFT", 4, 0)
	row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 1)
	row.name:SetPoint("RIGHT", -60, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.detail = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	row.detail:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
	row.detail:SetPoint("RIGHT", -60, 0)
	row.detail:SetJustifyH("LEFT")
	row.detail:SetWordWrap(false)
	row.header = row:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	row.header:SetPoint("BOTTOMLEFT", 4, 4)
	row.line = row:CreateTexture(nil, "ARTWORK")
	row.line:SetColorTexture(1, 0.82, 0, 0.3)
	row.line:SetHeight(1)
	row.line:SetPoint("BOTTOMLEFT", 2, 2)
	row.line:SetPoint("BOTTOMRIGHT", -2, 2)
	local hl = row:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 0.82, 0, 0.08)
	row.hl = hl

	row.star = CreateFrame("Button", nil, row)
	row.star:SetSize(18, 18)
	row.star:SetPoint("RIGHT", -6, 0)
	row.star:SetNormalTexture(ns.WISH_ICON)
	row.star:SetScript("OnClick", function(self)
		local data = self:GetParent().data
		ns.ToggleWished(data.kind, data.id)
	end)
	row.star:SetScript("OnEnter", function(self)
		local data = self:GetParent().data
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(ns.IsWished(data.kind, data.id) and "Take off your wishlist" or "Add to your wishlist")
		GameTooltip:Show()
	end)
	row.star:SetScript("OnLeave", GameTooltip_Hide)

	row.pin = ns.CreatePinButton(row, 18, function(self)
		local data = self:GetParent().data
		if data.kind == "appearances" then
			local points = ns.PointsOf(data.places or ns.PlacesOf({ data.id }))
			if points[1] then ns.SetWaypoint(points[1], (AppearanceInfo(data.id))) end
		else
			ns.WaypointTo(data.kind, data.id, data.places)
		end
	end)
	row.pin:SetPoint("RIGHT", row.star, "LEFT", -6, 0)

	row:SetScript("OnEnter", Row_OnEnter)
	row:SetScript("OnLeave", GameTooltip_Hide)
	row:SetScript("OnClick", function(self)
		local data = self.data
		if data and not data.header and data.kind ~= "appearances" then ns.ShowEntry(data.kind, data.id) end
	end)
	row.built = true
end

-- detail(data, collected) can supply the second line; otherwise the first source line.
function ns.InitEntryRow(row, data, detail)
	if not row.built then Build(row) end
	row.data = data
	local isHeader = data.header ~= nil
	row.header:SetShown(isHeader)
	row.line:SetShown(isHeader)
	for _, r in ipairs({ row.icon, row.name, row.detail, row.star, row.pin, row.hl }) do r:SetShown(not isHeader) end
	if isHeader then
		row.header:SetText(data.header)
		return
	end

	local name, icon, collected
	if data.kind == "appearances" then
		name, icon, collected, data.fromOther = AppearanceInfo(data.id)
		-- not cached yet: draw "item 1234" now, and this row again once the game has the item
		-- (if the row still shows it by then)
		if not C_Item.GetItemNameByID(data.id) and not data.requested then
			data.requested = true  -- once: an item that loads without a name isn't asked for again
			Item:CreateFromItemID(data.id):ContinueOnItemLoad(function()
				if row.data == data then ns.InitEntryRow(row, data, detail) end
			end)
		end
		row.star:Hide()
	else
		name, icon, collected = ns.EntryInfo(data.kind, data.id)
		row.star:GetNormalTexture():SetDesaturated(not ns.IsWished(data.kind, data.id))
		row.star:GetNormalTexture():SetAlpha(ns.IsWished(data.kind, data.id) and 1 or 0.35)
	end
	row.icon:SetTexture(icon or 134400)
	row.icon:SetDesaturated(not collected)
	row.name:SetText(name or "?")
	if collected then row.name:SetTextColor(1, 1, 1) else row.name:SetTextColor(0.6, 0.6, 0.6) end

	local text = detail and detail(data, collected)
	if not text then
		if collected then
			text = ns.CollectedText(data)
		else
			local lines = data.kind == "appearances" and ns.SourceLines({ data.id }) or ns.SourceLines(ns.ItemsOf(data.kind, data.id), ns.NotesOf(data.kind, data.id))
			text = lines and lines[1] or "Source unknown"
		end
	end
	row.detail:SetText(text)

	local hasPoint
	for _, p in ipairs(data.places or (data.kind == "appearances" and ns.PlacesOf({ data.id })) or ns.EntryPlaces(data.kind, data.id)) do
		if p.x then hasPoint = true break end
	end
	row.pin:SetShown(hasPoint and not collected)
end
