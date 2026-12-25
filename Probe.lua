-- /collector probe: asks the server about every item Collector's data can't confirm (no row in the
-- client's item table), a few at a time, and saves what it says in CollectorDB.probe:
--   [itemID] = false (the server doesn't know it) or quality + 10 * bind type (1 pickup, 2 equip...)
-- tools/generate_data.py reads that back to tell which items Forever really has, and which are
-- bind-on-equip world drops. Takes a few minutes; it can be stopped (/collector probe stop) and resumed.
local _, ns = ...

local BATCH, INTERVAL, TIMEOUT = 25, 0.2, 10
local queue, pending, running, ticker, frame
local asked, answered = 0, 0

local function Record(itemID, success)
	if not pending[itemID] then return end
	pending[itemID] = nil
	answered = answered + 1
	if success then
		local _, _, quality, _, _, _, _, _, _, _, _, _, _, bindType = C_Item.GetItemInfo(itemID)
		CollectorDB.probe[itemID] = (quality or 0) + 10 * (bindType or 0)
	else
		CollectorDB.probe[itemID] = false
	end
end

local function Finish()
	running = false
	if ticker then ticker:Cancel() ticker = nil end
	local yes, no = 0, 0
	for _, v in pairs(CollectorDB.probe) do
		if v then yes = yes + 1 else no = no + 1 end
	end
	print(format("|cff33ff99Collector|r probe done: %d items exist, %d don't. /reload to save, then tell Claude.", yes, no))
end

local function Tick()
	local now = GetTime()
	-- the server never answered: count it as unknown to it
	for itemID, t in pairs(pending) do
		if now - t > TIMEOUT then Record(itemID, false) end
	end
	local sent = 0
	while sent < BATCH and #queue > 0 do
		local itemID = table.remove(queue)
		if CollectorDB.probe[itemID] == nil then
			pending[itemID] = now
			asked = asked + 1
			sent = sent + 1
			C_Item.RequestLoadItemDataByID(itemID)
			-- a cached item answers at once
			if C_Item.IsItemDataCachedByID(itemID) then Record(itemID, true) end
		end
	end
	if asked % 1000 < BATCH and sent > 0 then
		print(format("|cff33ff99Collector|r probe: %d asked, %d left", asked, #queue))
	end
	if #queue == 0 and not next(pending) then Finish() end
end

function ns.Probe(arg)
	CollectorDB.probe = CollectorDB.probe or {}
	if arg == "stop" then
		if running then Finish() end
		return
	end
	if arg == "reset" then wipe(CollectorDB.probe) end
	if running then print("|cff33ff99Collector|r probe is already running.") return end
	if not frame then
		frame = CreateFrame("Frame")
		frame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
		frame:SetScript("OnEvent", function(_, _, itemID, success) if running then Record(itemID, success) end end)
	end
	queue, pending, asked, answered = {}, {}, 0, 0
	for itemID in pairs(ns.unreleased) do
		if CollectorDB.probe[itemID] == nil then queue[#queue + 1] = itemID end
	end
	if #queue == 0 then print("|cff33ff99Collector|r probe: nothing left to ask (/collector probe reset to start over).") return end
	running = true
	print(format("|cff33ff99Collector|r probe: asking the server about %d items, about %d minutes...", #queue, math.ceil(#queue / BATCH * INTERVAL / 60)))
	ticker = C_Timer.NewTicker(INTERVAL, function() ns.Try(Tick) end)
end

---------------------------------------------------------------------------------------------------
-- /collector wardrobe: whether the Appearances tab shows each appearance item the Checklists list.
-- Asks the server for each item (as the probe does), then the wardrobe, and saves in
-- CollectorDB.wardrobe[itemID]:
--   "shown"   the look is in the Appearances tab, with this item among its sources
--   "other"   the look is there, but only under other items (this one isn't among its sources)
--   "hidden"  the game knows the item's look, but the Appearances tab doesn't list it
--   "none"    the game has no appearance for the item (or doesn't know the item)
-- tools/generate_data.py reads it back. /collector wardrobe <itemID> checks one item and says why.
-- Found 2026-12-14: an item missing from the client's item table has its look listed only after the
-- server has sent the item, so the answers come from a second pass once everything has loaded.

local MODES = { "zones", "instances", "reputation", "crafted", "events", "pvp", "worldDrops", "sets" }
local W = { queue = {}, pending = {}, lists = {}, running = false }

local function CategoryList(category)
	local list = W.lists[category]
	if not list then
		list = {}
		local ok, visuals = pcall(C_TransmogCollection.GetCategoryAppearances, category)
		for _, v in ipairs(ok and visuals or {}) do list[v.visualID] = true end
		W.lists[category] = list
	end
	return list
end

-- The Appearances tab's lists depend on the class picked in its class menu (a hunter gets no maces)
-- and on the slot (one-handed weapons are listed per hand): BuildLists asks for every class and every
-- slot, joins the answers in W.lists, and puts the class menu back. Found 2026-12-25: one scan per tab
-- missed whatever the tab wasn't showing.
local function SlotLocations()
	local out = {}
	local items = WardrobeCollectionFrame and WardrobeCollectionFrame.ItemsCollectionFrame
	for _, button in ipairs(items and items.SlotsFrame and items.SlotsFrame.Buttons or {}) do
		local loc = button.transmogLocation
		if loc and loc:IsAppearance() then out[#out + 1] = loc end
	end
	return out
end

local function CategoriesAt(loc)
	if loc:IsEitherHand() or loc:IsRangedSlot() then
		local list = {}
		for category = FIRST_TRANSMOG_COLLECTION_WEAPON_TYPE, LAST_TRANSMOG_COLLECTION_WEAPON_TYPE do
			local ok, name, isWeapon, _, canMainHand, canOffHand, canRanged = pcall(C_TransmogCollection.GetCategoryInfo, category)
			if ok and name and isWeapon and ((loc:IsMainHand() and canMainHand) or (loc:IsOffHand() and canOffHand) or (loc:IsRangedSlot() and canRanged)) then
				list[#list + 1] = category
			end
		end
		return list
	end
	local category = loc:GetArmorCategoryID()
	return category and { category } or {}
end

local function AddLists(lists)
	-- also each category without a slot, as the tab's own lists were first read: the head lists
	-- differ between the two (2026-12-25: race masks and some helms listed only that way)
	for _, category in pairs(Enum.TransmogCollectionType) do
		local ok, visuals = pcall(C_TransmogCollection.GetCategoryAppearances, category)
		if ok and visuals and #visuals > 0 then
			local list = lists[category] or {}
			lists[category] = list
			for _, v in ipairs(visuals) do list[v.visualID] = true end
		end
	end
	for _, loc in ipairs(SlotLocations()) do
		for _, category in ipairs(CategoriesAt(loc)) do
			local list = lists[category] or {}
			lists[category] = list
			local ok, visuals = pcall(C_TransmogCollection.GetCategoryAppearances, category, loc:GetData())
			for _, v in ipairs(ok and visuals or {}) do list[v.visualID] = true end
		end
	end
end

-- done(classesAsked) once W.lists holds every class's lists (one class every half second, so the
-- tab has caught up after each switch)
local function BuildLists(done)
	local T = C_TransmogCollection
	local lists, classes = {}, {}
	for i = 1, GetNumClasses() do
		local _, _, classID = GetClassInfo(i)
		if classID then classes[#classes + 1] = classID end
	end
	local original = T.GetClassFilter and T.GetClassFilter()
	CollectorDB.wardrobeClasses = { numClasses = GetNumClasses(), original = original, asked = classes }
	AddLists(lists)  -- the class picked now, before any switch
	if not (original and T.SetClassFilter and #classes > 0) then
		W.lists = lists
		return done(1)
	end
	local i = 0
	local function Step()
		if i > 0 then AddLists(lists) end
		i = i + 1
		if classes[i] then
			T.SetClassFilter(classes[i])
			C_Timer.After(0.5, function() ns.Try(Step) end)
		else
			T.SetClassFilter(original)
			W.lists = lists
			done(#classes)
		end
	end
	Step()
end

local function Check(itemID)
	local T = C_TransmogCollection
	local appearanceID, sourceID = T.GetItemInfo(itemID)
	if not appearanceID then return "none" end
	local info = sourceID and T.GetSourceInfo(sourceID)
	if not (info and info.categoryID and CategoryList(info.categoryID)[appearanceID]) then
		return "hidden", appearanceID, sourceID, info and info.categoryID
	end
	for _, id in ipairs(T.GetAllAppearanceSources(appearanceID) or {}) do
		if id == sourceID then return "shown", appearanceID, sourceID, info.categoryID end
	end
	return "other", appearanceID, sourceID, info.categoryID
end

local function ListedAppearanceItems()
	local items, seen = {}, {}
	for _, m in ipairs(MODES) do
		local index = ns.ChecklistIndex(m)
		for _, entry in pairs(index or {}) do
			for _, itemID in ipairs(entry.appearances or {}) do
				if not seen[itemID] then seen[itemID] = true items[#items + 1] = itemID end
			end
		end
	end
	-- the Checklists leave out what Data.lua says the tab doesn't list (Zones.lua): check those again too
	for itemID in pairs(ns.notInWardrobe or {}) do
		if not seen[itemID] then seen[itemID] = true items[#items + 1] = itemID end
	end
	return items
end

local function WardrobeRecord(itemID)
	if not W.pending[itemID] then return end
	W.pending[itemID] = nil
	CollectorDB.wardrobe[itemID] = (Check(itemID))
end

local function WardrobeFinish()
	W.running = false
	if W.ticker then W.ticker:Cancel() W.ticker = nil end
	-- the wardrobe adds a look once the server has sent its item: check again with fresh lists,
	-- now that every item has loaded; first answers kept apart, to compare
	BuildLists(function(classes)
		CollectorDB.wardrobeFirst = CollectorDB.wardrobe
		CollectorDB.wardrobe = {}
		for itemID in pairs(CollectorDB.wardrobeFirst) do CollectorDB.wardrobe[itemID] = (Check(itemID)) end
		C_TransmogCollection.SetCollectedShown(W.collected)
		C_TransmogCollection.SetUncollectedShown(W.uncollected)
		W.busy = false
		local counts = {}
		for _, v in pairs(CollectorDB.wardrobe) do counts[v] = (counts[v] or 0) + 1 end
		print(format("|cff33ff99Collector|r wardrobe check done (lists of %d classes): %d shown, %d under other items, %d hidden, %d unknown. /reload to save, then tell Claude.",
			classes, counts.shown or 0, counts.other or 0, counts.hidden or 0, counts.none or 0))
	end)
end

local function WardrobeTick()
	local now = GetTime()
	for itemID, t in pairs(W.pending) do
		if now - t > TIMEOUT then WardrobeRecord(itemID) end
	end
	for _ = 1, BATCH do
		local itemID = table.remove(W.queue)
		if not itemID then break end
		W.pending[itemID] = now
		C_Item.RequestLoadItemDataByID(itemID)
		if C_Item.IsItemDataCachedByID(itemID) then WardrobeRecord(itemID) end
	end
	if #W.queue == 0 and not next(W.pending) then WardrobeFinish() end
end

function ns.WardrobeCheck(arg, retried)
	local itemID = tonumber(arg or "")
	if itemID then
		-- the first time, the server hasn't sent the item yet: ask, and check again once it has
		if not C_Item.IsItemDataCachedByID(itemID) and not retried then
			C_Item.RequestLoadItemDataByID(itemID)
			print(format("|cff33ff99Collector|r asking the server about item %d...", itemID))
			C_Timer.After(1.5, function() ns.Try(ns.WardrobeCheck, arg, true) end)
			return
		end
		C_Item.RequestLoadItemDataByID(itemID)
		local result, appearanceID, sourceID, category = Check(itemID)
		print(format("|cff33ff99Collector|r %s (%d): %s; appearance %s, source %s, category %s. Item known: %s",
			C_Item.GetItemNameByID(itemID) or "?", itemID, result, tostring(appearanceID), tostring(sourceID),
			tostring(category), tostring(C_Item.IsItemDataCachedByID(itemID))))
		if appearanceID then
			-- what the Appearances tab asks the game for each tile, to see if a look it doesn't list
			-- could be drawn there
			local T = C_TransmogCollection
			local function Ask(f, ...)
				if not T[f] then return "no such function" end
				local ok, a, b = pcall(T[f], ...)
				if not ok then return "error: " .. tostring(a) end
				if type(a) == "table" then
					local n = 0
					for _ in pairs(a) do n = n + 1 end
					return format("table (%d)%s", n, type(a[1]) == "table" and a[1].name and (" first: " .. tostring(a[1].name)) or "")
				end
				return tostring(a) .. (b ~= nil and (", " .. tostring(b)) or "")
			end
			local info = sourceID and T.GetSourceInfo(sourceID)
			print("   tab: GetAppearanceSources " .. Ask("GetAppearanceSources", appearanceID, category))
			print("   tab: GetAppearanceCameraID " .. Ask("GetAppearanceCameraID", appearanceID))
			print("   tab: GetAppearanceCameraIDBySource " .. Ask("GetAppearanceCameraIDBySource", sourceID))
			print("   tab: GetAppearanceInfoBySource " .. Ask("GetAppearanceInfoBySource", sourceID))
			print("   tab: PlayerHasTransmogItemModifiedAppearance " .. Ask("PlayerHasTransmogItemModifiedAppearance", sourceID))
			print(format("   tab: source isCollected %s, isUsable/isValidSourceForPlayer %s, sourceType %s",
				tostring(info and info.isCollected), tostring(info and (info.isUsable or info.isValidSourceForPlayer)), tostring(info and info.sourceType)))
			CollectorDB.tabTest = CollectorDB.tabTest or {}
			CollectorDB.tabTest[itemID] = {
				result = result, appearanceID = appearanceID, sourceID = sourceID, category = category,
				sources = Ask("GetAppearanceSources", appearanceID, category),
				camera = Ask("GetAppearanceCameraID", appearanceID),
				cameraBySource = Ask("GetAppearanceCameraIDBySource", sourceID),
				infoBySource = Ask("GetAppearanceInfoBySource", sourceID),
				hasItemLook = Ask("PlayerHasTransmog", itemID),
				hasSource = Ask("PlayerHasTransmogItemModifiedAppearance", sourceID),
			}
			for _, id in ipairs(C_TransmogCollection.GetAllAppearanceSources(appearanceID) or {}) do
				local info = C_TransmogCollection.GetSourceInfo(id)
				print(format("   source %d: %s (item %s)", id, info and info.name or "?", info and tostring(info.itemID) or "?"))
			end
		end
		return
	end
	if W.running or W.busy then print("|cff33ff99Collector|r wardrobe check is already running.") return end
	if not (WardrobeCollectionFrame and WardrobeCollectionFrame:IsShown()) then
		print("|cff33ff99Collector|r open the Appearances tab first (with the search box empty).")
		return
	end
	if not W.frame then
		W.frame = CreateFrame("Frame")
		W.frame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
		W.frame:SetScript("OnEvent", function(_, _, id) if W.running then WardrobeRecord(id) end end)
	end
	-- the wardrobe lists only what its filters allow: everything, for the check
	W.collected, W.uncollected = C_TransmogCollection.GetCollectedShown(), C_TransmogCollection.GetUncollectedShown()
	C_TransmogCollection.SetCollectedShown(true)
	C_TransmogCollection.SetUncollectedShown(true)
	CollectorDB.wardrobe = {}
	W.queue, W.pending, W.lists, W.busy = ListedAppearanceItems(), {}, {}, true
	print(format("|cff33ff99Collector|r wardrobe check: %d appearance items, about %d minutes. It switches the class menu through every class (twice) and puts it back; leave the Appearances tab open.",
		#W.queue, math.ceil(#W.queue / BATCH * INTERVAL / 60) + 1))
	BuildLists(function()
		W.running = true
		W.ticker = C_Timer.NewTicker(INTERVAL, function() ns.Try(WardrobeTick) end)
	end)
end

---------------------------------------------------------------------------------------------------
-- /collector names: asks the server for the items that share a look in the Appearances tab but
-- that neither the game's client nor Collector (Data.lua itemNames) can name: Forever's own items,
-- mostly. Saves CollectorDB.namesSeen[itemID] = { name, quality }, or false when the server doesn't
-- know the item. tools/generate_data.py reads it back into itemNames (and notOnServer).

local N = { running = false }

local function NamesRecord(itemID, success)
	if not N.pending[itemID] then return end
	N.pending[itemID] = nil
	local name = success and C_Item.GetItemNameByID(itemID)
	CollectorDB.namesSeen[itemID] = name and { name, C_Item.GetItemQualityByID(itemID) or 1 } or false
end

local function NamesFinish()
	N.running = false
	if N.ticker then N.ticker:Cancel() N.ticker = nil end
	local named, unknown = 0, 0
	for _, v in pairs(CollectorDB.namesSeen) do
		if v then named = named + 1 else unknown = unknown + 1 end
	end
	print(format("|cff33ff99Collector|r names done: %d named, %d unknown to the server. /reload to save, then tell Claude.", named, unknown))
end

local function NamesTick()
	local now = GetTime()
	for itemID, t in pairs(N.pending) do
		if now - t > TIMEOUT then NamesRecord(itemID, false) end
	end
	for _ = 1, BATCH do
		local itemID = table.remove(N.queue)
		if not itemID then break end
		N.pending[itemID] = now
		C_Item.RequestLoadItemDataByID(itemID)
		if C_Item.IsItemDataCachedByID(itemID) then NamesRecord(itemID, true) end
	end
	if #N.queue == 0 and not next(N.pending) then NamesFinish() end
end

function ns.HarvestNames()
	if N.running then print("|cff33ff99Collector|r names: already running.") return end
	if not N.frame then
		N.frame = CreateFrame("Frame")
		N.frame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
		N.frame:SetScript("OnEvent", function(_, _, id, success) if N.running then NamesRecord(id, success) end end)
	end
	CollectorDB.namesSeen = CollectorDB.namesSeen or {}
	local T = C_TransmogCollection
	local collected, uncollected = T.GetCollectedShown(), T.GetUncollectedShown()
	T.SetCollectedShown(true)
	T.SetUncollectedShown(true)
	local queue, seen = {}, {}
	for _, category in pairs(Enum.TransmogCollectionType) do
		local ok, visuals = pcall(T.GetCategoryAppearances, category)
		for _, v in ipairs(ok and visuals or {}) do
			for _, sourceID in ipairs(T.GetAllAppearanceSources(v.visualID) or {}) do
				local info = T.GetSourceInfo(sourceID)
				local itemID = info and info.itemID
				if itemID and not seen[itemID] and (not info.name or info.name == "")
						and not (ns.itemNames and ns.itemNames[itemID]) and not (ns.notOnServer and ns.notOnServer[itemID])
						and CollectorDB.namesSeen[itemID] == nil then
					seen[itemID] = true
					queue[#queue + 1] = itemID
				end
			end
		end
	end
	T.SetCollectedShown(collected)
	T.SetUncollectedShown(uncollected)
	if #queue == 0 then print("|cff33ff99Collector|r names: nothing left to ask.") return end
	N.queue, N.pending, N.running = queue, {}, true
	print(format("|cff33ff99Collector|r names: asking the server about %d items...", #queue))
	N.ticker = C_Timer.NewTicker(INTERVAL, function() ns.Try(NamesTick) end)
end
