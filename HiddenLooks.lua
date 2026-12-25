-- Looks Forever's Appearances tab leaves out: items that are in the game (they drop, they're sold)
-- whose look the game doesn't list as collectible (Data.lua hiddenLooks, from the in-game wardrobe
-- check). Collector shows them in the tab anyway, as missing tiles with the blue tint, so you can see
-- what's out there and where it comes from.
--
-- Forever's tab runs Blizzard's Mainline Blizzard_Wardrobe.lua. Its UpdateItems asks the game, for
-- each tile, the look's sources for the class (content tracking) and its camera; for these looks the
-- game has none, and asking raises "No appearance sources found" (found 2026-12-25, 328 of them). So:
--   - ns.AddHiddenLooks adds them to the tab's filteredVisualsList (the SortVisuals hook in
--     Collector.lua), before the armor type filter and the sort, so those apply to them too. Each
--     entry carries the ID of a look the tab does list in that slot (visualID: what Blizzard's code
--     reads), and its own in collectorVisualID; canDisplayOnPlayer, or the tile is drawn empty.
--   - After Blizzard's UpdateItems, Collector draws such a tile again with its own item: the model
--     (TryOn the item's source; weapons by look), the camera of the item's source, no "New" glow or
--     tracking checkmark (those were the borrowed look's).
--   - Blizzard's tooltip and right-click menu would show the borrowed look: a cover over each such
--     tile catches the mouse and shows Collector's own tooltip (name, where it comes from, "Not in the
--     Appearances tab"), the item link (shift-click), the dressing room (ctrl-click) and the wishlist
--     (right-click).
-- Not at the transmogrifier: there the tab picks looks to apply, and these can't be.
local _, ns = ...

local NOTE = "Not in the Appearances tab"

-- [category] = { [appearanceID] = { itemIDs } }, built once
local byCategory
local asked = {}  -- [category] = true once the names of its items were asked for (search, sort)
local function Looks(category)
	if not byCategory then
		byCategory = {}
		for itemID, h in pairs(ns.hiddenLooks or {}) do
			local looks = byCategory[h[3]] or {}
			byCategory[h[3]] = looks
			local items = looks[h[2]] or {}
			looks[h[2]] = items
			items[#items + 1] = itemID
		end
		for _, looks in pairs(byCategory) do
			for _, items in pairs(looks) do table.sort(items) end
		end
	end
	return byCategory[category]
end

local function Enabled()
	if CollectorDB and CollectorDB.hiddenLooks == false then return false end
	if C_Transmog and C_Transmog.IsAtTransmogNPC and C_Transmog.IsAtTransmogNPC() then return false end
	return true
end

local function SearchText()
	local box = WardrobeCollectionFrame and WardrobeCollectionFrame.SearchBox
	return box and strtrim(box:GetText() or ""):lower() or ""
end

local function NameMatches(itemIDs, text)
	for _, itemID in ipairs(itemIDs) do
		local name = ns.ItemName(itemID)
		if name and name:lower():find(text, 1, true) then return true end
	end
	return false
end

-- items: the wardrobe's ItemsCollectionFrame, between its filter and its sort.
function ns.AddHiddenLooks(items)
	if not (ns.hiddenLooks and items.filteredVisualsList and Enabled()) then return end
	local location = items.transmogLocation
	if not (location and location.IsAppearance and location:IsAppearance()) then return end
	local looks = Looks(items.activeCategory)
	if not looks then return end
	local list = items.filteredVisualsList
	-- a look the tab lists in this slot, for Blizzard's code to read (the slot's own list, unfiltered)
	local borrowed
	for _, v in ipairs(items.visualsList or {}) do
		if v.visualID and not v.isHideVisual and not v.collectorVisualID then borrowed = v.visualID break end
	end
	borrowed = borrowed or (ns.ListedVisual and ns.ListedVisual(items.activeCategory))
	if not borrowed then return end
	local listed = {}
	for _, v in ipairs(list) do listed[v.collectorVisualID or v.visualID] = true end
	local T = C_TransmogCollection
	local showCollected, showMissing = T.GetCollectedShown(), T.GetUncollectedShown()
	local text = SearchText()
	if not asked[items.activeCategory] then
		asked[items.activeCategory] = true
		for _, itemIDs in pairs(looks) do
			for _, itemID in ipairs(itemIDs) do
				if not ns.ItemName(itemID) then C_Item.RequestLoadItemDataByID(itemID) end
			end
		end
	end
	for visualID, itemIDs in pairs(looks) do
		if not listed[visualID] then
			local collected = false
			for _, itemID in ipairs(itemIDs) do
				if ns.HasAppearance(itemID) then collected = true break end
			end
			if ((collected and showCollected) or (not collected and showMissing))
					and (text == "" or NameMatches(itemIDs, text)) then
				list[#list + 1] = {
					visualID = borrowed, isCollected = collected, isUsable = true, isHideVisual = false,
					isFavorite = false, uiOrder = 0, canDisplayOnPlayer = true,
					collectorVisualID = visualID, collectorItems = itemIDs,
					collectorSourceID = ns.hiddenLooks[itemIDs[1]][1], collectorName = ns.ItemName(itemIDs[1]),
				}
			end
		end
	end
end

---------------------------------------------------------------------------------------------------
-- The tiles

local function QualityColor(itemID)
	local quality = C_Item.GetItemQualityByID(itemID)
	if quality == nil then
		local own = ns.itemNames and ns.itemNames[itemID]
		quality = own and own[2]
	end
	local data = quality and ColorManager and ColorManager.GetColorDataForItemQuality and ColorManager.GetColorDataForItemQuality(quality)
	return data and data.color or WHITE_FONT_COLOR
end

local function ShowTooltip(cover)
	local v = cover.visual
	if not v then return end
	GameTooltip:SetOwner(cover, "ANCHOR_RIGHT")
	local first = true
	for _, itemID in ipairs(v.collectorItems) do
		local name = ns.ItemName(itemID)
		if not name then C_Item.RequestLoadItemDataByID(itemID) end
		local color = QualityColor(itemID)
		if first then
			GameTooltip:SetText(name or RETRIEVING_ITEM_INFO, color.r, color.g, color.b)
			first = false
		else
			GameTooltip:AddLine(name or RETRIEVING_ITEM_INFO, color.r, color.g, color.b)
		end
	end
	GameTooltip:AddLine(NOTE, 0.6, 0.6, 0.6)
	for _, line in ipairs(ns.SourceLines(v.collectorItems) or {}) do
		GameTooltip:AddLine(line, 1, 1, 1, true)
	end
	GameTooltip:Show()
end

local function ItemLink(itemID)
	local _, link = C_Item.GetItemInfo(itemID)
	return link
end

local function OnClick(cover, button)
	local v = cover.visual
	if not v then return end
	local itemID = v.collectorItems[1]
	if button == "RightButton" then
		if not ns.SetWished then return end
		local wished = false
		for _, id in ipairs(v.collectorItems) do
			if ns.IsWished("appearances", id) then wished = true break end
		end
		MenuUtil.CreateContextMenu(cover, function(_, root)
			root:CreateTitle("Collector")
			root:CreateButton(wished and "Take off your wishlist" or "Add to your wishlist", function()
				if wished then
					for _, id in ipairs(v.collectorItems) do ns.SetWished("appearances", id, false) end
				else
					ns.SetWished("appearances", itemID, true)
				end
			end)
		end)
		return
	end
	local link = ItemLink(itemID)
	if link and (IsModifiedClick("CHATLINK") or IsModifiedClick("DRESSUP")) then
		HandleModifiedItemClick(link)
	end
end

local function Cover(model)
	local cover = model.collectorCover
	if not cover then
		cover = CreateFrame("Button", nil, model)
		cover:SetAllPoints()
		cover:SetFrameLevel(model:GetFrameLevel() + 10)
		cover:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		cover:SetScript("OnEnter", function(self) ns.Try(ShowTooltip, self) end)
		cover:SetScript("OnLeave", function() GameTooltip:Hide() end)
		cover:SetScript("OnClick", function(self, button) ns.Try(OnClick, self, button) end)
		model.collectorCover = cover
	end
	return cover
end

-- the tile's own item on its model, over what Blizzard drew from the borrowed look
local function Draw(items, model, v)
	local T = C_TransmogCollection
	local location = items.transmogLocation
	local variation = location and TransmogUtil and TransmogUtil.GetCameraVariation and TransmogUtil.GetCameraVariation(location)
	local ok, camera = pcall(T.GetAppearanceCameraIDBySource, v.collectorSourceID, variation)
	if ok and camera and camera ~= 0 then
		model.cameraID = camera  -- Blizzard applies it again once the model has loaded (OnModelLoaded)
		Model_ApplyUICamera(model, camera)
	end
	local _, isWeapon = T.GetCategoryInfo(items.activeCategory)
	if isWeapon then
		model:SetItemAppearance(v.collectorVisualID)
	else
		model:TryOn(v.collectorSourceID)
	end
	if model.NewString then model.NewString:Hide() end
	if model.NewGlow then model.NewGlow:Hide() end
	if model.ClearTrackables then
		model:ClearTrackables()
		if model.UpdateTrackingCheckmark then model:UpdateTrackingCheckmark() end
	end
end

local function UpdateTiles(items)
	for _, model in ipairs(items.Models or {}) do
		local v = model:IsShown() and model.visualInfo
		if v and v.collectorSourceID then
			Draw(items, model, v)
			local cover = Cover(model)
			cover.visual = v
			cover:Show()
			if GameTooltip:GetOwner() == cover then ShowTooltip(cover) end
		elseif model.collectorCover then
			model.collectorCover.visual = nil
			model.collectorCover:Hide()
		end
	end
end

function ns.HookHiddenLooks()
	local items = WardrobeCollectionFrame and WardrobeCollectionFrame.ItemsCollectionFrame
	if not (items and items.UpdateItems) then return end
	hooksecurefunc(items, "UpdateItems", function(self) ns.Try(UpdateTiles, self) end)
end
