-- Sort order for the Mounts and Pets lists (Settings > Sorting), applied by Collector's list filter
-- (Search.lua), so the grid view follows too; and for the Appearances tab (ns.SortAppearances, from
-- the wardrobe's SortVisuals hook in Collector.lua):
--   order: name A to Z (the game's), Z to A, most recently collected first, or by family (mount
--     family from Data.lua mountFamily, pet family from petFamily), then by name
--   group: collected first (the game's), missing first, or both mixed
-- Favorites stay first, as the game keeps them. A to Z with collected first leaves the game's own
-- order alone. Collection dates are Collector's own record (CollectorDB.collectedAt): the game
-- keeps none, so what you owned before Collector started recording sorts as the oldest.
local _, ns = ...

ns.SORT_ORDERS = {
	{ "az", "Name, A to Z" },
	{ "za", "Name, Z to A" },
	{ "recent", "Most recently collected first" },
	{ "family", "By family (rams, sabers, raptors...)" },
}
ns.SORT_GROUPS = {
	{ "collected", "Collected first" },
	{ "missing", "Missing first" },
	{ "mixed", "Collected and missing mixed" },
}

-- Called when a mount, pet (species) or toy is collected (Wishlist.lua).
function ns.RecordCollected(kind, id)
	if not id then return end
	local seen = CollectorDB.collectedSeen and CollectorDB.collectedSeen[kind]
	if seen then seen[id] = true end
	CollectorDB.collectedAt = CollectorDB.collectedAt or {}
	local dates = CollectorDB.collectedAt[kind] or {}
	CollectorDB.collectedAt[kind] = dates
	dates[id] = dates[id] or time()
end

local function FamilyName(kind, id)
	if kind == "mounts" then return ns.mountFamily and ns.mountFamily[id] or "Other" end
	if kind ~= "pets" then return "" end  -- toys and appearances have no families: by name
	local family = ns.petFamily and ns.petFamily[id]
	if not family then return "~" end
	return family == 3 and "Birds" or _G["BATTLE_PET_NAME_" .. family] or tostring(family)
end

-- entries: { { index = Blizzard's list index, id = mountID / speciesID, name, collected, favorite,
-- dateID = the ID collection dates use, when not id }, ... }. Sorts them in place. Returns false when
-- the game's own order is wanted (nothing changed), unless always. No name (not loaded yet): last.
function ns.SortEntries(kind, entries, always)
	local order, group = CollectorDB.sortOrder or "az", CollectorDB.sortGroup or "collected"
	if order == "az" and group == "collected" and not always then return false end
	local dates = CollectorDB.collectedAt and CollectorDB.collectedAt[kind] or {}
	for _, e in ipairs(entries) do
		e.lname = (e.name or ""):lower()
		e.noname = not e.name
		e.when = e.collected and dates[e.dateID or e.id] or 0
		if order == "family" then e.family = FamilyName(kind, e.id):lower() end
	end
	table.sort(entries, function(a, b)
		if a.favorite ~= b.favorite then return a.favorite end
		if group ~= "mixed" and a.collected ~= b.collected then
			if group == "collected" then return a.collected end
			return b.collected
		end
		if order == "recent" and a.when ~= b.when then return a.when > b.when end
		if order == "family" and a.family ~= b.family then return a.family < b.family end
		if a.noname ~= b.noname then return b.noname end
		if a.lname ~= b.lname then
			if order == "za" then return a.lname > b.lname end
			return a.lname < b.lname
		end
		return a.index < b.index
	end)
	return true
end

-- What you own now, per kind ({ [id] = true }), or nil when the game hasn't loaded it yet.
local function OwnedNow(kind)
	local owned, any = {}, false
	if kind == "mounts" then
		for _, id in ipairs(C_MountJournal.GetMountIDs() or {}) do
			if select(11, C_MountJournal.GetMountInfoByID(id)) then owned[id], any = true, true end
		end
	elseif kind == "pets" then
		for id in pairs(ns.OwnedSpecies()) do owned[id], any = true, true end
	elseif kind == "toys" then
		for _, id in ipairs(ns.toys or {}) do
			if PlayerHasToy(id) then owned[id], any = true, true end
		end
	elseif kind == "appearances" then
		-- the lists follow the Collected filter (shown for this) and the class menu (see below)
		local T = C_TransmogCollection
		local collectedShown = not T.GetCollectedShown or T.GetCollectedShown()
		if not collectedShown then T.SetCollectedShown(true) end
		for _, category in pairs(Enum and Enum.TransmogCollectionType or {}) do
			local ok, visuals = pcall(T.GetCategoryAppearances, category)
			for _, v in ipairs(ok and visuals or {}) do
				if v.isCollected then owned[v.visualID], any = true, true end
			end
		end
		if not collectedShown then T.SetCollectedShown(false) end
	end
	return any and owned or nil
end

-- Catch-up for what was collected without Collector seeing it happen: while it was off, before
-- this version, or on another computer (collections are account-wide; CollectorDB is shared by
-- every character of this account, on this computer). CollectorDB.collectedSeen holds what you
-- owned last time; anything owned now that isn't in it gets now as its date: late, but in the
-- right order. The first time, what you own is only noted (no dates: it sorts as the oldest).
-- kinds: which to look at (default all). Appearances are thousands of looks: once a session is
-- enough, since new ones are recorded as they come (TRANSMOG_COLLECTION_SOURCE_ADDED, below).
-- The game lists only the weapon types the class picked in the Appearances class menu can use, so
-- what was seen is kept per class: another class's first look is only noted, not dated today.
function ns.CatchUpCollected(kinds)
	CollectorDB.collectedSeen = CollectorDB.collectedSeen or {}
	CollectorDB.collectedSeen.appearances = nil  -- before the per-class lists
	for _, kind in ipairs(kinds or { "mounts", "pets", "toys", "appearances" }) do
		local owned = OwnedNow(kind)
		local key = kind
		if kind == "appearances" then
			local T = C_TransmogCollection
			key = "appearances:" .. tostring((T.GetClassFilter and T.GetClassFilter()) or select(3, UnitClass("player")))
		end
		if owned then
			local seen = CollectorDB.collectedSeen[key]
			if not seen then
				CollectorDB.collectedSeen[key] = owned
			else
				for id in pairs(owned) do
					if not seen[id] then
						seen[id] = true
						ns.RecordCollected(kind, id)
					end
				end
			end
		end
	end
end

local appearancesCaughtUp = false
local function CatchUpOnOpen()
	if appearancesCaughtUp then
		ns.CatchUpCollected({ "mounts", "pets", "toys" })
	else
		appearancesCaughtUp = true
		ns.CatchUpCollected()
	end
end

function ns.HookCollectedDates()
	CollectionsJournal:HookScript("OnShow", function() ns.Try(CatchUpOnOpen) end)
	ns.Try(CatchUpOnOpen)
end

---------------------------------------------------------------------------------------------------
-- Appearances

-- An appearance's name: the one the Appearances tab shows for it (lower case), or nil while the
-- game is still loading it (asked for; the list re-sorts once it arrives). A look several items
-- share is named after one of them, picked as Blizzard's tooltip picks it: collected first, then
-- usable by the class shown, then the best quality, then the newest.
-- visualNames[visualID][classFilter] = name, or false: none yet (its item is loading or unknown)
-- waiting[itemID] = visualID (0 for a checklist item): asked for once a session
local visualNames, waiting, asked, resortQueued, stale = {}, {}, {}, false, false

local function Ask(itemID, visualID)
	if asked[itemID] then
		if waiting[itemID] == 0 and visualID then waiting[itemID] = visualID end
		return
	end
	asked[itemID] = true
	waiting[itemID] = visualID or 0
	C_Item.RequestLoadItemDataByID(itemID)
end
local checklistRefresh  -- set by Zones.lua (ns.SetChecklistRefresh)
function ns.SetChecklistRefresh(f) checklistRefresh = f end

-- Re-sorts the Appearances tab now, or the next time it's shown (stale).
local function ResortAppearances()
	resortQueued = false
	if checklistRefresh then ns.Try(checklistRefresh) end
	local items = WardrobeCollectionFrame and WardrobeCollectionFrame.ItemsCollectionFrame
	if items and items:IsVisible() and items.RefreshVisualsList and items.activeCategory then
		stale = false
		items:RefreshVisualsList()
		items:UpdateItems()
	else
		stale = true
	end
end

function ns.HookAppearanceSort()
	local items = WardrobeCollectionFrame and WardrobeCollectionFrame.ItemsCollectionFrame
	if items then
		items:HookScript("OnShow", function()
			if stale then ns.Try(ResortAppearances) end
		end)
	end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ITEM_DATA_LOAD_RESULT")
loader:SetScript("OnEvent", function(_, _, itemID, success)
	local visualID = waiting[itemID]
	if visualID then
		waiting[itemID] = nil
		if not success then return end  -- the server doesn't know it: asked once, left unnamed
		visualNames[visualID] = nil
		if not resortQueued then
			resortQueued = true
			C_Timer.After(0.5, ResortAppearances)
		end
	end
end)

local function SourceName(source, visualID)
	local n = source.name
	if (not n or n == "" or n == RETRIEVING_ITEM_INFO) and source.itemID then
		n = ns.ItemName(source.itemID)
		if not n then Ask(source.itemID, visualID) end
	end
	if n and n ~= "" and n ~= RETRIEVING_ITEM_INFO then return n:lower() end
end

-- location: the wardrobe's transmogLocation (its object; Blizzard's helpers take it).
local function VisualName(visualID, category, location)
	local classFilter = C_TransmogCollection.GetClassFilter and C_TransmogCollection.GetClassFilter() or 0
	local names = visualNames[visualID]
	if not names then
		names = {}
		visualNames[visualID] = names
	end
	local name = names[classFilter]
	if name ~= nil then return name or nil end
	local U = CollectionWardrobeUtil
	if U and U.GetSortedAppearanceSourcesForClass and U.GetDefaultSourceIndex and location and location.GetData then
		local ok, sources = pcall(U.GetSortedAppearanceSourcesForClass, visualID, classFilter, category, location)
		if ok and sources and #sources > 0 then
			local index = U.GetDefaultSourceIndex(sources, Constants.Transmog.NoTransmogID)
			name = SourceName(sources[index] or sources[1], visualID)
		end
	else
		-- no Blizzard helpers (tests): the first name alphabetically
		local ok, sources = pcall(C_TransmogCollection.GetAppearanceSources, visualID, category, location)
		for _, source in ipairs(ok and sources or {}) do
			local n = SourceName(source, visualID)
			if n and (not name or n < name) then name = n end
		end
	end
	names[classFilter] = name or false
	return name
end

-- Collecting an item can change which item names its look: that look's name is worked out again.
local renamer = CreateFrame("Frame")
renamer:RegisterEvent("TRANSMOG_COLLECTION_SOURCE_ADDED")
renamer:RegisterEvent("TRANSMOG_COLLECTION_SOURCE_REMOVED")
renamer:SetScript("OnEvent", function(_, _, sourceID)
	local info = sourceID and C_TransmogCollection.GetSourceInfo(sourceID)
	if info and info.visualID then visualNames[info.visualID] = nil end
end)

---------------------------------------------------------------------------------------------------
-- Checklists: ids of one kind (mountID, speciesID, toy or appearance itemID), sorted in place.
-- Always sorted, A to Z included: their own order is just the data's.
function ns.SortChecklist(kind, ids)
	local entries = {}
	for i, id in ipairs(ids) do
		local e = { index = i, id = id, favorite = false }
		if kind == "appearances" then
			e.name = ns.ItemName(id)
			if not e.name then Ask(id) end
			local _, _, collected = ns.AppearanceInfo(id)
			e.collected = collected and true or false
			local ok, visualID = pcall(C_TransmogCollection.GetItemInfo, id)
			e.dateID = ok and visualID or nil
		else
			local name, _, collected = ns.EntryInfo(kind, id)
			e.name, e.collected = name, collected and true or false
		end
		entries[i] = e
	end
	ns.SortEntries(kind, entries, true)
	for i, e in ipairs(entries) do ids[i] = e.id end
end

-- visuals: the wardrobe's filteredVisualsList, sorted in place. Blizzard's own order isn't by name
-- (newest appearances first, roughly), so A to Z sorts too. "By family" sorts appearances by name.
function ns.SortAppearances(visuals, category, location)
	local order, group = CollectorDB.sortOrder or "az", CollectorDB.sortGroup or "collected"
	local dates = CollectorDB.collectedAt and CollectorDB.collectedAt.appearances or {}
	local keys = {}
	for _, v in ipairs(visuals) do
		-- nil: not loaded yet, last (a look the tab leaves out: its item's name, HiddenLooks.lua)
		local name
		if v.collectorSourceID then name = v.collectorName else name = VisualName(v.visualID, category, location) end
		keys[v] = {
			name = name,
			when = v.isCollected and dates[v.visualID] or 0,
		}
	end
	table.sort(visuals, function(a, b)
		-- the hidden look, then favorites, stay first whatever the group
		if (a.isHideVisual and true or false) ~= (b.isHideVisual and true or false) then return a.isHideVisual and true or false end
		if (a.isFavorite and true or false) ~= (b.isFavorite and true or false) then return a.isFavorite and true or false end
		local ca, cb = a.isCollected and true or false, b.isCollected and true or false
		if group ~= "mixed" and ca ~= cb then
			if group == "collected" then return ca end
			return cb
		end
		local ka, kb = keys[a], keys[b]
		if order == "recent" and ka.when ~= kb.when then return ka.when > kb.when end
		if (ka.name == nil) ~= (kb.name == nil) then return kb.name == nil end
		if ka.name ~= kb.name then
			if order == "za" then return ka.name > kb.name end
			return ka.name < kb.name
		end
		return (a.visualID or 0) > (b.visualID or 0)
	end)
	return true
end

-- A new appearance (sourceID) collected: its date, for "most recently collected".
local transmog = CreateFrame("Frame")
transmog:RegisterEvent("TRANSMOG_COLLECTION_SOURCE_ADDED")
transmog:SetScript("OnEvent", function(_, _, sourceID)
	if not CollectorDB then return end
	local info = sourceID and C_TransmogCollection.GetSourceInfo(sourceID)
	if info and info.visualID then ns.RecordCollected("appearances", info.visualID) end
end)

-- Re-sorts the open lists after a change in Settings.
function ns.ApplySort()
	if ns.RefreshLists then ns.RefreshLists() end
	ResortAppearances()
	if checklistRefresh then checklistRefresh() end
end
