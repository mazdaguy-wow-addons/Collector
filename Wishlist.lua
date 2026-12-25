-- Wishlist: mark mounts, pets and toys you're after.
--   Mounts and Pets: a star and a waypoint pin at the top right of the selected mount or pet; a
--     small star on wishlisted rows of the list.
--   Toys: right-click a missing toy (Toys.lua).
--   The Wishlist tab lists them all with where to get each and a waypoint pin.
-- Collecting one takes it off the list (with a line in chat). Every mount, pet and toy collected
-- also goes into CollectorDB.history, for the Statistics tab.
local _, ns = ...

local HISTORY_KEPT = 50

---------------------------------------------------------------------------------------------------
-- Stars on the Blizzard lists

local function RowStar(button, wished)
	if not button.collectorStar then
		if not wished then return end
		local star = button:CreateTexture(nil, "OVERLAY", nil, 7)
		star:SetTexture(ns.WISH_ICON)
		star:SetSize(14, 14)
		star:SetPoint("TOPRIGHT", -6, -4)
		button.collectorStar = star
	end
	button.collectorStar:SetShown(wished)
end

---------------------------------------------------------------------------------------------------
-- Star and pin on the selected mount / pet

local function DetailButtons(parent, getEntry)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(56, 26)
	holder:SetPoint("TOPRIGHT", -10, -10)
	holder:SetFrameLevel(parent:GetFrameLevel() + 20)

	local star = CreateFrame("Button", nil, holder)
	star:SetSize(24, 24)
	star:SetPoint("RIGHT")
	star:SetNormalTexture(ns.WISH_ICON)
	star:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")

	local pin = ns.CreatePinButton(holder, 24, function()
		local kind, id = getEntry()
		if id then ns.WaypointTo(kind, id) end
	end)
	pin:SetPoint("RIGHT", star, "LEFT", -6, 0)

	local function Update()
		local kind, id = getEntry()
		local _, _, collected = ns.EntryInfo(kind, id or 0)
		holder:SetShown(id ~= nil)
		if not id then return end
		local wished = ns.IsWished(kind, id)
		star:GetNormalTexture():SetDesaturated(not wished)
		star:GetNormalTexture():SetAlpha(wished and 1 or 0.4)
		star:SetShown(wished or not collected)
		pin:SetShown(not collected and ns.HasWaypoint(kind, id))
	end
	star:SetScript("OnClick", function()
		local kind, id = getEntry()
		if id then ns.ToggleWished(kind, id) end
		Update()
	end)
	star:SetScript("OnEnter", function(self)
		local kind, id = getEntry()
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(id and ns.IsWished(kind, id) and "Take off your wishlist" or "Add to your wishlist")
		GameTooltip:AddLine("Wishlisted mounts, pets and toys are listed on Collector's Wishlist tab, with where to get them.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	star:SetScript("OnLeave", GameTooltip_Hide)
	return Update
end

local updateMountDetail, updatePetDetail

local function SelectedMount()
	return "mounts", MountJournal and MountJournal.selectedMountID
end

local function SelectedPet()
	local card = PetJournalPetCard
	local speciesID = card and card.speciesID
	if not speciesID and card and card.petID then speciesID = C_PetJournal.GetPetInfoByPetID(card.petID) end
	return "pets", speciesID
end

---------------------------------------------------------------------------------------------------
-- Collecting

local function Remember(kind, id)
	CollectorDB.history = CollectorDB.history or {}
	table.insert(CollectorDB.history, 1, { t = time(), kind = kind, id = id })
	for i = #CollectorDB.history, HISTORY_KEPT + 1, -1 do CollectorDB.history[i] = nil end
end

local function Collected(kind, id)
	if not id then return end
	Remember(kind, id)
	ns.RecordCollected(kind, id)
	if ns.IsWished(kind, id) then
		ns.SetWished(kind, id, false)
		print(format("|cff33ff99Collector|r Wishlist: %s collected!", ns.EntryInfo(kind, id) or "one"))
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("TRANSMOG_COLLECTION_SOURCE_ADDED")
events:RegisterEvent("NEW_MOUNT_ADDED")
events:RegisterEvent("NEW_PET_ADDED")
events:RegisterEvent("NEW_TOY_ADDED")
events:SetScript("OnEvent", function(_, event, id)
	if not CollectorDB then return end
	if event == "TRANSMOG_COLLECTION_SOURCE_ADDED" then
		-- a wished look collected, from any item
		for itemID in pairs(CollectorDB.wishlist and CollectorDB.wishlist.appearances or {}) do
			if ns.HasAppearance(itemID) then
				ns.SetWished("appearances", itemID, false)
				print(format("|cff33ff99Collector|r Wishlist: %s collected!", ns.AppearanceInfo(itemID) or "an appearance"))
			end
		end
	elseif event == "NEW_MOUNT_ADDED" then
		Collected("mounts", id)
	elseif event == "NEW_PET_ADDED" then
		Collected("pets", id and C_PetJournal.GetPetInfoByPetID(id))
	elseif event == "NEW_TOY_ADDED" then
		Collected("toys", id)
	end
end)

-- Wishlisted entries collected while Collector wasn't watching (another addon set, an old save).
local function Prune()
	for _, e in ipairs(ns.WishlistEntries()) do
		local _, _, collected = ns.EntryInfo(e.kind, e.id)
		if collected then ns.SetWished(e.kind, e.id, false) end
	end
end

---------------------------------------------------------------------------------------------------
-- The Wishlist tab

local list, empty, countText

local function Detail(data, collected)
	if collected then return "|cff20ff20Collected|r" end
	local lines = ns.SourceLines(ns.ItemsOf(data.kind, data.id), ns.NotesOf(data.kind, data.id))
	if ns.NotObtainableNow(data.kind, data.id) then return "|cffff5050Not obtainable in Forever yet|r" end
	return lines and table.concat(lines, "   ") or "Source unknown"
end

local KIND_HEADER = { mounts = MOUNTS, pets = PETS, toys = TOY_BOX, appearances = "Appearances" }

local function UpdateWishlist()
	if not list then return end
	Prune()
	local entries = ns.WishlistEntries()
	local rows = {}
	for _, kind in ipairs({ "mounts", "pets", "toys", "appearances" }) do
		local first = true
		for _, e in ipairs(entries) do
			if e.kind == kind then
				if first then
					rows[#rows + 1] = { header = KIND_HEADER[kind] }
					first = false
				end
				rows[#rows + 1] = { kind = kind, id = e.id }
			end
		end
	end
	list:SetList(rows, true)
	empty:SetShown(#entries == 0)
	countText:SetText(#entries == 1 and "1 item" or format("%d items", #entries))
end

local function BuildWishlist(panel)
	local inset = panel.inset
	local title = inset:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
	title:SetPoint("TOPLEFT", 24, -18)
	title:SetText("Wishlist")
	countText = inset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	countText:SetPoint("LEFT", title, "RIGHT", 12, -2)
	local help = inset:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	help:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
	help:SetPoint("RIGHT", inset, "RIGHT", -24, 0)
	help:SetJustifyH("LEFT")
	help:SetText("Add mounts and pets with the star at the top right of the selected one, toys and missing appearances by right-clicking them, and anything with the star on a Checklists row. Collecting one takes it off the list (for an appearance: its look, from any item). The map icon sets a waypoint.")

	list = ns.CreateScrollList(inset, 40, function(row, data) ns.InitEntryRow(row, data, Detail) end, 16, 76, 12, 12)

	empty = inset:CreateFontString(nil, "ARTWORK", "GameFontDisableLarge")
	empty:SetPoint("CENTER", 0, 20)
	empty:SetText("Your wishlist is empty.")

	panel:SetScript("OnShow", UpdateWishlist)
end

ns.RegisterPanel("wishlist", "Interface/Icons/INV_Misc_Note_02", "Wishlist", "Collector Wishlist", BuildWishlist)

---------------------------------------------------------------------------------------------------

ns.OnWishlistChanged(function(kind)
	if list and list:IsVisible() then UpdateWishlist() end
	if kind == "mounts" then
		if updateMountDetail then pcall(updateMountDetail) end
		if MountJournal and MountJournal:IsShown() then MountJournal_UpdateMountList() end
	elseif kind == "pets" then
		if updatePetDetail then pcall(updatePetDetail) end
		if PetJournal and PetJournal:IsShown() then PetJournal_UpdatePetList() end
	elseif kind == "toys" then
		if ns.RefreshToys then ns.RefreshToys() end
	elseif kind == "appearances" then
		if ns.UpdateWardrobeStars then ns.Try(ns.UpdateWardrobeStars) end
	end
end)

---------------------------------------------------------------------------------------------------
-- Appearances: an entry is an item with the look; collecting the look from any item counts.

-- [visualID] = { itemIDs wished with that look }
local function WishedLooks()
	local looks = {}
	for itemID in pairs(CollectorDB.wishlist and CollectorDB.wishlist.appearances or {}) do
		local ok, visual = pcall(C_TransmogCollection.GetItemInfo, itemID)
		if ok and visual then
			looks[visual] = looks[visual] or {}
			table.insert(looks[visual], itemID)
		end
	end
	return looks
end

-- The item the Appearances tab names a look after (as its tooltip picks it).
local function LookItem(items, visualID)
	local U = CollectionWardrobeUtil
	local classFilter = C_TransmogCollection.GetClassFilter and C_TransmogCollection.GetClassFilter() or 0
	if U and U.GetSortedAppearanceSourcesForClass and items.transmogLocation then
		local ok, sources = pcall(U.GetSortedAppearanceSourcesForClass, visualID, classFilter, items.activeCategory, items.transmogLocation)
		if ok and sources and #sources > 0 then
			local source = sources[U.GetDefaultSourceIndex(sources, Constants.Transmog.NoTransmogID)] or sources[1]
			if source.itemID then return source.itemID end
		end
	end
	local first = (C_TransmogCollection.GetAllAppearanceSources(visualID) or {})[1]
	local info = first and C_TransmogCollection.GetSourceInfo(first)
	return info and info.itemID
end

local wardrobeItems
function ns.UpdateWardrobeStars()
	if not (wardrobeItems and wardrobeItems:IsVisible() and wardrobeItems.Models) then return end
	local looks = WishedLooks()
	for _, model in ipairs(wardrobeItems.Models) do
		local v = model.visualInfo
		local wished = v and not v.isCollected and looks[v.collectorVisualID or v.visualID]
		if wished and not model.collectorStar then
			model.collectorStar = model:CreateTexture(nil, "OVERLAY", nil, 7)
			model.collectorStar:SetTexture(ns.WISH_ICON)
			model.collectorStar:SetSize(16, 16)
			model.collectorStar:SetPoint("TOPRIGHT", -4, -4)
		end
		if model.collectorStar then model.collectorStar:SetShown(wished and true or false) end
	end
end

function ns.HookAppearanceWishlist()
	local items = WardrobeCollectionFrame and WardrobeCollectionFrame.ItemsCollectionFrame
	if not (items and items.Models) then return end
	wardrobeItems = items
	-- Blizzard's right-click menu is only for collected looks: missing ones get Collector's
	for _, model in ipairs(items.Models) do
		model:HookScript("OnMouseDown", function(self, button)
			local v = self.visualInfo
			if button ~= "RightButton" or not v or v.isCollected or v.isHideVisual then return end
			local looks = WishedLooks()
			local wishedItems = looks[v.visualID]
			MenuUtil.CreateContextMenu(self, function(_, root)
				root:CreateTitle("Collector")
				root:CreateButton(wishedItems and "Take off your wishlist" or "Add to your wishlist", function()
					if wishedItems then
						for _, itemID in ipairs(wishedItems) do ns.SetWished("appearances", itemID, false) end
					else
						local itemID = LookItem(items, v.visualID)
						if itemID then ns.SetWished("appearances", itemID, true) end
					end
				end)
			end)
		end)
	end
	if items.UpdateItems then
		hooksecurefunc(items, "UpdateItems", function() ns.Try(ns.UpdateWardrobeStars) end)
	end
end

function ns.HookWishlist()
	if MountJournal then
		hooksecurefunc("MountJournal_InitMountButton", function(button, elementData)
			if elementData then RowStar(button, ns.IsWished("mounts", elementData.mountID)) end
		end)
		updateMountDetail = DetailButtons(MountJournal.MountDisplay, SelectedMount)
		hooksecurefunc("MountJournal_UpdateMountDisplay", function() ns.Try(updateMountDetail) end)
	end
	if PetJournal then
		hooksecurefunc("PetJournal_InitPetButton", function(button, elementData)
			if elementData then
				local _, speciesID = C_PetJournal.GetPetInfoByIndex(elementData.index)
				RowStar(button, speciesID and ns.IsWished("pets", speciesID) or false)
			end
		end)
		updatePetDetail = DetailButtons(PetJournalPetCard, SelectedPet)
		hooksecurefunc("PetJournal_UpdatePetCard", function() ns.Try(updatePetDetail) end)
	end
end
