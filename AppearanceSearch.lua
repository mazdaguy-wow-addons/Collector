-- The Appearances tab and the items the game's client has no data for (Data.lua itemNames: no row
-- in its item table, so no name). The game's search can't find them and its tooltip leaves them out
-- or shows "Retrieving item information". Here:
--   ns.ExtendAppearanceSearch: while searching, adds the looks of such items whose name (Collector's)
--     matches, from the slot's full list as last shown unsearched (the search filters the game's)
--   ns.OtherSources: every other item with a look, collected or not, nameless ones included
local _, ns = ...

-- [category:slot] = the wardrobe's visualsList as last shown with an empty search
local fullLists = {}
local function ListKey(items)
	local location = items.transmogLocation
	return tostring(items.activeCategory) .. ":" .. tostring(location and location.slotID or "")
end

local function SearchText()
	local box = WardrobeCollectionFrame and WardrobeCollectionFrame.SearchBox
	return box and strtrim(box:GetText() or "") or ""
end

-- [category] = every look of that category, read once a session when the tab opens unsearched
-- (any slot, so the search works on slots not opened yet); a look you collect is marked in place
local byCategory

-- Reads every category's looks, collected and missing (the filters are set to show both for it).
local function ReadAllCategories()
	local T = C_TransmogCollection
	local collected, uncollected = T.GetCollectedShown(), T.GetUncollectedShown()
	if not (collected and uncollected) then
		T.SetCollectedShown(true)
		T.SetUncollectedShown(true)
	end
	byCategory = {}
	for _, category in pairs(Enum and Enum.TransmogCollectionType or {}) do
		local ok, visuals = pcall(T.GetCategoryAppearances, category)
		if ok and visuals and #visuals > 0 then byCategory[category] = visuals end
	end
	if not (collected and uncollected) then
		T.SetCollectedShown(collected)
		T.SetUncollectedShown(uncollected)
	end
end

-- A look the tab lists in a category (HiddenLooks.lua borrows one for Blizzard's code), or nil.
function ns.ListedVisual(category)
	for _, v in ipairs(byCategory and byCategory[category] or {}) do
		if v.visualID and not v.isHideVisual then return v.visualID end
	end
end

function ns.HookAppearanceSearch()
	local items = WardrobeCollectionFrame and WardrobeCollectionFrame.ItemsCollectionFrame
	if not items then return end
	items:HookScript("OnShow", function()
		if not byCategory and SearchText() == "" then ns.Try(ReadAllCategories) end
	end)
	-- (not TRANSMOG_COLLECTION_UPDATED: switching the filters to read the lists fires it too)
	local events = CreateFrame("Frame")
	events:RegisterEvent("TRANSMOG_COLLECTION_SOURCE_ADDED")
	events:RegisterEvent("TRANSMOG_COLLECTION_SOURCE_REMOVED")
	events:SetScript("OnEvent", function(_, event, sourceID)
		if not byCategory then return end
		local ok, info = pcall(C_TransmogCollection.GetSourceInfo, sourceID)
		local list = ok and info and info.categoryID and byCategory[info.categoryID]
		if event == "TRANSMOG_COLLECTION_SOURCE_ADDED" and list then
			for _, v in ipairs(list) do
				if v.visualID == info.visualID then v.isCollected = true end
			end
		else
			byCategory = nil  -- read again at the next unsearched opening
		end
	end)
end
-- itemID -> appearanceID (visualID) for Data.lua itemNames, worked out once
local visualOf


local function VisualOf(itemID)
	if not visualOf then visualOf = {} end
	local visual = visualOf[itemID]
	if visual == nil then
		local ok, appearanceID = pcall(C_TransmogCollection.GetItemInfo, itemID)
		visual = ok and appearanceID or false
		visualOf[itemID] = visual
	end
	return visual or nil
end

-- items: the wardrobe's ItemsCollectionFrame, between its filter and its sort.
function ns.ExtendAppearanceSearch(items)
	if not (items.activeCategory and items.visualsList and items.filteredVisualsList) then return end
	local key, text = ListKey(items), SearchText()
	if text == "" then
		fullLists[key] = items.visualsList
		return
	end
	local full = fullLists[key] or (byCategory and byCategory[items.activeCategory])
	if not (full and ns.itemNames) then return end
	text = text:lower()
	local byVisual = {}
	for _, v in ipairs(full) do byVisual[v.visualID] = v end
	local listed = {}
	for _, v in ipairs(items.filteredVisualsList) do listed[v.visualID] = true end
	local showCollected = C_TransmogCollection.GetCollectedShown()
	local showMissing = C_TransmogCollection.GetUncollectedShown()
	for itemID, own in pairs(ns.itemNames) do
		if own[1]:lower():find(text, 1, true) then
			local v = byVisual[VisualOf(itemID)]
			if v and not listed[v.visualID] and not v.isHideVisual
					and ((v.isCollected and showCollected) or (not v.isCollected and showMissing)) then
				listed[v.visualID] = true
				table.insert(items.filteredVisualsList, v)
			end
		end
	end
end

-- Names still loading for the tooltip: once one arrives, the tooltip is drawn again.
local loading, asked, redrawQueued = {}, {}, false  -- asked: once a session, so a failed one isn't asked again
local loader = CreateFrame("Frame")
loader:RegisterEvent("ITEM_DATA_LOAD_RESULT")
loader:SetScript("OnEvent", function(_, _, itemID)
	if loading[itemID] then
		loading[itemID] = nil
		if not redrawQueued then
			redrawQueued = true
			C_Timer.After(0.2, function()
				redrawQueued = false
				local items = WardrobeCollectionFrame and WardrobeCollectionFrame.ItemsCollectionFrame
				if items and items.tooltipVisualID and items.RefreshAppearanceTooltip and GameTooltip:IsShown() then
					ns.Try(items.RefreshAppearanceTooltip, items)
				end
			end)
		end
	end
end)

-- The other items with header's look: { { name, quality, collected, itemID }, ... }, all of them
-- (the game's own list in the tooltip skips some, like items its client has no data for), but
-- those the server doesn't know (Data.lua notOnServer). A name not known yet is asked for.
function ns.OtherSources(header)
	local out = {}
	local visual = header.visualID
	local ok, ids = pcall(C_TransmogCollection.GetAllAppearanceSources, visual)
	for _, sourceID in ipairs(ok and ids or {}) do
		if sourceID ~= header.sourceID then
			local info = C_TransmogCollection.GetSourceInfo(sourceID)
			if info and info.itemID ~= header.itemID and not (ns.notOnServer and ns.notOnServer[info.itemID]) then
				local name, quality = info.name, info.quality
				if not name or name == "" then
					local own = ns.itemNames and ns.itemNames[info.itemID]
					name, quality = own and own[1], own and own[2] or quality
				end
				if not name and info.itemID then
					name = C_Item.GetItemNameByID(info.itemID)
					quality = quality or C_Item.GetItemQualityByID(info.itemID)
					if not name and not asked[info.itemID] then
						asked[info.itemID], loading[info.itemID] = true, true
						C_Item.RequestLoadItemDataByID(info.itemID)
					end
				end
				out[#out + 1] = { name = name or ("item " .. tostring(info.itemID)), quality = quality,
					collected = info.isCollected and true or false, itemID = info.itemID }
			end
		end
	end
	table.sort(out, function(a, b) return a.name < b.name end)
	return out
end
