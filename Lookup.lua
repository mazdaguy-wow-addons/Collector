-- Shared lookups for round 2: what an entry is (name, icon, collected), where it can be found (map
-- points and zones), whether it matches a search (by name or by source), whether it's obtainable,
-- and the wishlist. An entry is a kind ("mounts", "pets", "toys") and an ID (mountID, speciesID,
-- toy itemID).
local _, ns = ...

-- Runs fn(...); an error goes to the error handler (BugGrabber/BugSack) instead of stopping the
-- caller, so a bug in Collector never breaks Blizzard's window.
function ns.Try(fn, ...)
	local n, args = select("#", ...), { ... }
	return xpcall(function() return fn(unpack(args, 1, n)) end, geterrorhandler())
end

-- In combat WoW protects the mount and toy buttons. If Collector changes Blizzard's lists or buttons
-- then, Blizzard's own code counts as Collector's and gets blocked (ADDON_ACTION_BLOCKED). So in
-- combat Collector leaves the Collections window as Blizzard drew it, and catches up when combat ends.
-- ns.AfterCombat(key, fn): in combat, queues fn (once per key) and returns true; else returns false.
local queued = {}
local waiter
function ns.CombatEnded()
	local todo = queued
	queued = {}
	for _, fn in pairs(todo) do ns.Try(fn) end
end
function ns.AfterCombat(key, fn)
	if not (InCombatLockdown and InCombatLockdown()) then return false end
	queued[key] = fn
	if not waiter then
		waiter = CreateFrame("Frame")
		waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
		waiter:SetScript("OnEvent", ns.CombatEnded)
	end
	return true
end

-- Appearances collected / total in one category, for the class picked in the Appearances class menu.
-- Forever's own counts ignore that menu for armor (a hunter gets every chest, cloth to plate), and the
-- "filtered" counts only refresh for the slot on screen. So: the game's full count, minus the
-- appearances of armor types the class can't wear (Data.lua's armorVisuals). Weapon types the class
-- can't use (no name from GetCategoryInfo, e.g. maces for a hunter) return nil: not counted.
local ARMOR_TYPES = {  -- classID -> armor types it can wear (1 cloth, 2 leather, 3 mail, 4 plate)
	[1] = 4, [2] = 4, [6] = 4,           -- Warrior, Paladin, Death Knight: up to plate
	[3] = 3, [7] = 3, [13] = 3,          -- Hunter, Shaman, Evoker: up to mail
	[4] = 2, [10] = 2, [11] = 2, [12] = 2, -- Rogue, Monk, Druid, Demon Hunter: up to leather
	[5] = 1, [8] = 1, [9] = 1,           -- Priest, Mage, Warlock: cloth
}

-- The highest armor type (1 cloth .. 4 plate) the class picked in the Appearances class menu can wear.
function ns.ClassMaxArmorType()
	local T = C_TransmogCollection
	local class = (T.GetClassFilter and T.GetClassFilter()) or select(3, UnitClass("player"))
	return ARMOR_TYPES[class] or 4
end

local function ClassFilter()
	local T = C_TransmogCollection
	return (T.GetClassFilter and T.GetClassFilter()) or select(3, UnitClass("player"))
end

local visualCollected = {}   -- [appearanceID] = true / false, cleared when the collection changes
local excluded = {}          -- ["category:maxType"] = { have, total } of what that class can't wear

local function VisualCollected(visual, flat, i, n)
	local known = visualCollected[visual]
	if known == nil then
		known = false
		for k = i, i + n - 1 do
			local ok, has = pcall(C_TransmogCollection.PlayerHasTransmogItemModifiedAppearance, flat[k])
			if ok and has then known = true break end
		end
		visualCollected[visual] = known
	end
	return known
end

local function Excluded(category, maxType)
	local key = category .. ":" .. maxType
	local cached = excluded[key]
	if cached then return cached[1], cached[2] end
	local have, total = 0, 0
	local flat = ns.armorVisuals and ns.armorVisuals[category]
	if flat and maxType < 4 then
		local i = 1
		while i <= #flat do
			local visual, armorType, n = flat[i], flat[i + 1], flat[i + 2]
			if armorType > maxType then
				total = total + 1
				if VisualCollected(visual, flat, i + 3, n) then have = have + 1 end
			end
			i = i + 3 + n
		end
	end
	excluded[key] = { have, total }
	return have, total
end

local byType = {}  -- [category] = { [armor type] = { have, total } }

-- Collected / total of each armor type (1 cloth .. 4 plate) in a category, from Data.lua.
function ns.ArmorTypeCounts(category)
	local cached = byType[category]
	if cached then return cached end
	local counts = {}
	local flat = ns.armorVisuals and ns.armorVisuals[category]
	if flat then
		local i = 1
		while i <= #flat do
			local visual, armorType, n = flat[i], flat[i + 1], flat[i + 2]
			local c = counts[armorType] or { 0, 0 }
			counts[armorType] = c
			c[2] = c[2] + 1
			if VisualCollected(visual, flat, i + 3, n) then c[1] = c[1] + 1 end
			i = i + 3 + n
		end
	end
	byType[category] = counts
	return counts
end

-- visualID: only that look changed (the totals are summed again, from the other looks' answers)
function ns.ForgetAppearanceCounts(visualID)
	if visualID then visualCollected[visualID] = nil else wipe(visualCollected) end
	wipe(excluded)
	wipe(byType)
end

function ns.AppearanceCategoryCounts(category)
	local T = C_TransmogCollection
	local okInfo, name, isWeapon = pcall(T.GetCategoryInfo, category)
	if category >= FIRST_TRANSMOG_COLLECTION_WEAPON_TYPE and not (okInfo and name and isWeapon) then
		return nil  -- a weapon type this class can't use
	end
	local ok, have, total = pcall(function() return T.GetCategoryCollectedCount(category) or 0, T.GetCategoryTotal(category) or 0 end)
	if not ok then return nil end
	local maxType = ARMOR_TYPES[ClassFilter()]
	if maxType and ns.armorVisuals and ns.armorVisuals[category] then
		local xHave, xTotal = Excluded(category, maxType)
		have, total = math.max(have - xHave, 0), math.max(total - xTotal, 0)
	end
	return have, total
end

do
	local f = CreateFrame("Frame")
	f:RegisterEvent("TRANSMOG_COLLECTION_SOURCE_ADDED")
	f:RegisterEvent("TRANSMOG_COLLECTION_SOURCE_REMOVED")
	f:SetScript("OnEvent", function(_, _, sourceID)
		local ok, info = pcall(C_TransmogCollection.GetSourceInfo, sourceID)
		ns.ForgetAppearanceCounts(ok and info and info.visualID or nil)
	end)
end

-- More droppers than this is a world drop: no waypoint, and not counted as coming from each zone.
ns.WORLD_DROP = 25

-- Found in more containers than this: the random treasure chests, placed only where most of them are.
ns.RANDOM_CHEST = 3
-- A container holding more items than this is a random treasure chest (Solid Chest, Armor Crate...):
-- what's in it is world loot, not that spot's.
ns.RANDOM_CHEST_ITEMS = 15

local containerItems  -- [objectID] = how many items are found in it (and in at most 2 others)
local function FixedContainers(objects)
	if not containerItems then
		containerItems = {}
		for _, src in pairs(ns.sources) do
			if src.o and #src.o <= ns.RANDOM_CHEST then
				for _, id in ipairs(src.o) do containerItems[id] = (containerItems[id] or 0) + 1 end
			end
		end
	end
	local fixed = {}
	for _, id in ipairs(objects) do
		if (containerItems[id] or 0) <= ns.RANDOM_CHEST_ITEMS then fixed[#fixed + 1] = id end
	end
	return fixed
end

function ns.ItemsOf(kind, id)
	if kind == "mounts" then return ns.mountItems[id] or {} end
	if kind == "pets" then return ns.petItems[id] or {} end
	if kind == "toys" or kind == "appearances" then return { id } end
	return {}
end

function ns.NotesOf(kind, id)
	if kind == "mounts" then return ns.mountNotes[id] end
	if kind == "pets" then return ns.petNotes and ns.petNotes[id] end
end

-- The pets you own, read once per frame: the Zones and Statistics tabs ask for every pet of every zone.
local ownedCache, ownedAt
function ns.OwnedSpeciesNow()
	local now = GetTime()
	if ownedAt ~= now then
		ownedCache, ownedAt = ns.OwnedSpecies(), now
	end
	return ownedCache
end

-- name, icon, collected (names can be nil until the client has the item cached)
-- Whether you have an item's look, as the Appearances tab counts it: from this item or from any
-- other with the same look. Returns lookCollected, thisItemCollected.
function ns.HasAppearance(itemID)
	local T = C_TransmogCollection
	local ok, _, sourceID = pcall(T.GetItemInfo, itemID)
	if ok and sourceID and T.GetAppearanceInfoBySource then
		local ok2, info = pcall(T.GetAppearanceInfoBySource, sourceID)
		if ok2 and info then
			return info.appearanceIsCollected and true or false, info.sourceIsCollected and true or false
		end
	end
	local ok3, has = pcall(T.PlayerHasTransmog, itemID)
	has = ok3 and has and true or false
	return has, has
end

-- An item's name: the game's, or for items its client has no row for, Collector's own (Data.lua
-- itemNames, from Classic Era). nil when neither has it (or the game is still loading it).
function ns.ItemName(itemID)
	local name = C_Item.GetItemNameByID(itemID)
	if name and name ~= "" and name ~= RETRIEVING_ITEM_INFO then return name end
	local own = ns.itemNames and ns.itemNames[itemID]
	return own and own[1]
end

function ns.EntryInfo(kind, id)
	if kind == "appearances" then  -- id: an item with the look
		local name, icon, collected = ns.AppearanceInfo(id)
		return name, icon, collected
	elseif kind == "mounts" then
		local name, _, icon, _, _, _, _, _, _, _, isCollected = C_MountJournal.GetMountInfoByID(id)
		return name, icon, isCollected and true or false
	elseif kind == "pets" then
		local name, icon = C_PetJournal.GetPetInfoBySpeciesID(id)
		return name, icon, ns.OwnedSpeciesNow()[id] and true or false
	elseif kind == "toys" then
		local _, name, icon = C_ToyBox.GetToyInfo(id)
		name = name or C_Item.GetItemNameByID(id)
		icon = icon or C_Item.GetItemIconByID(id)
		return name, icon, PlayerHasToy(id) and true or false
	end
end

---------------------------------------------------------------------------------------------------
-- Unobtainable: every item that gives it is unreleased or on the hand-kept unobtainable list, or
-- (pets) the game says the species can't be obtained. Unknown sources don't count as unobtainable.

local function ItemGone(itemID)
	return ns.unreleased[itemID] or ns.unobtainable[itemID]
end

function ns.IsUnobtainable(kind, id)
	local listed = ns.unobtainableEntries and ns.unobtainableEntries[kind]
	if listed and listed[id] then return true end
	if kind == "pets" then
		local info = C_PetJournal.GetPetInfoTableBySpeciesID and C_PetJournal.GetPetInfoTableBySpeciesID(id)
		if info and info.obtainable == false then return true end
	end
	local items = ns.ItemsOf(kind, id)
	if #items == 0 then return false end
	for _, itemID in ipairs(items) do
		if not ItemGone(itemID) then return false end
	end
	return true
end

-- Obtainable now, in content Forever has released: some item that gives it has a source that's
-- open (a vendor, quest, object, container, recipe, reputation, a drop outside a closed instance, a
-- boss in an open one, or a written source other than "no known source"). Used where the game's
-- own listing can't be trusted: the mounts the journal hides until learned (Search.lua).
-- "No known source", or a bare "Not confirmed in Forever yet"; a source marked "(not confirmed ...)" still counts
local function Unknown(note) local n = note:lower(); return n:find("no known source", 1, true) or n:find("^not confirmed") end

-- Returns open (a source that's out now), known (any source at all, open or not).
local function Sources(kind, id)
	local known = false
	for _, note in ipairs(ns.NotesOf(kind, id) or {}) do
		if not Unknown(note) then return true, true end
		known = true
	end
	for _, itemID in ipairs(ns.ItemsOf(kind, id)) do
		if not ItemGone(itemID) then
			local src = ns.sources[itemID]
			if src then
				if src.v or src.q or src.o or src.c or src.p then return true, true end
				for _, note in ipairs(src.n or {}) do
					if not Unknown(note) then return true, true end
					known = true
				end
				for _, npc in ipairs(src.d or {}) do
					local instance = ns.npcInstance[npc]
					if not instance or ns.instances[instance] then return true, true end
					known = true
				end
			end
			if ns.repItems[itemID] then return true, true end
			for _, drop in ipairs(ns.InstanceDropsOf(itemID) or {}) do
				if ns.instances[drop.instance] then return true, true end
				known = true
			end
		end
	end
	return false, known
end

function ns.ObtainableNow(kind, id)
	if ns.IsUnobtainable(kind, id) then return false end
	return (Sources(kind, id))
end

-- Not obtainable now: unobtainable, or every known source is closed content (Ahn'Qiraj's tanks,
-- Zul'Gurub's mounts) or "no known source". Entries Collector knows no source for at all still count
-- as obtainable: unknown isn't closed.
function ns.NotObtainableNow(kind, id)
	if ns.IsUnobtainable(kind, id) then return true end
	if kind == "appearances" then return false end
	local open, known = Sources(kind, id)
	return known and not open
end

-- Hidden from the lists and counts: unobtainable, not collected, and Settings says hide them.
function ns.HiddenAsUnobtainable(kind, id, collected)
	return CollectorDB.hideUnobtainable and not collected and ns.NotObtainableNow(kind, id)
end

---------------------------------------------------------------------------------------------------
-- Places: { map, x, y, what, label } for each vendor, object, quest giver and (not world) dropper.
-- x and y are nil when only the zone is known.

-- instance: the dungeon or raid (mapID) it's in, if any. Instances not open in game yet (Molten Core,
-- Zul'Gurub, Karazhan Crypts...) aren't in ns.instances: what's in them has no place to go.
local function AddPlace(places, entry, what, label, instance)
	if instance and not ns.instances[instance] then return end
	if entry and ((entry[2] and entry[2] > 0) or instance) then
		places[#places + 1] = { map = entry[2] or 0, x = entry[3], y = entry[4], what = what, label = label or entry[1], instance = instance }
	end
end

function ns.PlacesOf(itemIDs)
	local places, seen = {}, {}
	local function once(key) if seen[key] then return false end seen[key] = true return true end
	for _, itemID in ipairs(itemIDs) do
		-- dungeon and raid bosses (AtlasLoot's tables): the boss's own spot when known
		for _, drop in ipairs(ns.InstanceDropsOf(itemID) or {}) do
			local trash = drop.npc == 0 and drop.boss:lower():find("^trash")
			local key = drop.npc > 0 and ("n" .. drop.npc) or trash and ("trash" .. drop.instance) or ("b" .. drop.instance .. drop.boss)
			if once(key) then
				local entry = drop.npc > 0 and ns.npcs[drop.npc]
				AddPlace(places, entry or { drop.boss, 0 }, "Drop", trash and ns.TrashText(drop.instance) or drop.boss, drop.instance)
			end
		end
		local src = ns.sources[itemID]
		if src then
			for _, id in ipairs(src.v or {}) do
				if once("n" .. id) then AddPlace(places, ns.npcs[id], "Vendor", nil, ns.npcInstance[id]) end
			end
			local objects = src.o and FixedContainers(src.o)
			if objects and #src.o <= ns.RANDOM_CHEST then
				for _, id in ipairs(objects) do
					if once("o" .. id) then AddPlace(places, ns.objects[id], "Found in", nil, ns.objectInstance[id]) end
				end
			elseif objects and #objects > 0 then
				-- the random treasure chests found all over (Large Iron Bound Chest...): a place only
				-- when most of them are in one dungeon or zone
				local count, best, bestCount = {}, nil, 0
				for _, id in ipairs(objects) do
					local object = ns.objects[id]
					local where = ns.objectInstance[id] and ("i" .. ns.objectInstance[id]) or (object and object[2] and object[2] > 0 and ("z" .. object[2]))
					if where then
						count[where] = (count[where] or 0) + 1
						if count[where] > bestCount then best, bestCount = id, count[where] end
					end
				end
				if best and bestCount >= #objects * 0.8 and once("chests" .. itemID) then
					AddPlace(places, ns.objects[best], "Found in", nil, ns.objectInstance[best])
				end
			end
			for _, q in ipairs(src.q or {}) do
				local start = ns.questStarts[q]
				if start and once("q" .. q) then
					local entry = start > 0 and ns.npcs[start] or ns.objects[-start]
					local instance = start > 0 and ns.npcInstance[start] or ns.objectInstance[-start]
					if entry then AddPlace(places, entry, "Quest", format("%s (%s)", ns.quests[q] or "quest", entry[1]), instance) end
				end
			end
			-- dungeon trash is one place, the dungeon: not the spot of whichever trash mob also
			-- roams outside (Son of Arugal in Silverpine, for Shadowfang Keep's trash drops)
			local droppers = {}
			if src.d then
				local trash = ns.TrashDroppers(src.d, ns.AtlasTrashIn({ itemID }))
				for _, id in ipairs(src.d) do
					local instance = trash[id]
					if not instance then
						droppers[#droppers + 1] = id
					elseif once("trash" .. instance) then
						AddPlace(places, { ns.TrashText(instance), 0 }, "Drop", nil, instance)
					end
				end
			end
			if #droppers > 0 and #src.d <= ns.WORLD_DROP then
				for _, id in ipairs(droppers) do
					if once("n" .. id) then AddPlace(places, ns.npcs[id], "Drop", nil, ns.npcInstance[id]) end
				end
			elseif #droppers > 0 then
				-- many droppers: when most are in one dungeon or zone, it's from there
				local count, best, bestCount = {}, nil, 0
				for _, id in ipairs(droppers) do
					local npc = ns.npcs[id]
					local where = ns.npcInstance[id] and ("i" .. ns.npcInstance[id]) or (npc and npc[2] and npc[2] > 0 and ("z" .. npc[2]))
					if where then
						count[where] = (count[where] or 0) + 1
						if count[where] > bestCount then best, bestCount = id, count[where] end
					end
				end
				if best and bestCount >= #droppers * 0.8 and once("many" .. itemID) then
					local npc = ns.npcs[best]
					AddPlace(places, { npc[1], npc[2] }, "Drop", format("%d creatures", #src.d), ns.npcInstance[best])
				end
			end
		end
	end
	return places
end

function ns.EntryPlaces(kind, id)
	return ns.PlacesOf(ns.ItemsOf(kind, id))
end

---------------------------------------------------------------------------------------------------
-- Search by source: the text of the source lines (vendor, NPC, zone, quest, profession names and
-- labels like "Vendor" or "Drop"), searched as plain lowercase text.

local haystacks = {}

local function Haystack(kind, id)
	local key = kind .. id
	local text = haystacks[key]
	if not text then
		local lines = ns.SourceLines(ns.ItemsOf(kind, id), ns.NotesOf(kind, id)) or {}
		text = table.concat(lines, " "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
		if ns.NotObtainableNow(kind, id) then text = text .. " unobtainable" end
		haystacks[key] = text
	end
	return text
end

-- query: already lowercased and trimmed; "" matches everything.
function ns.MatchesSearch(query, name, kind, id)
	if not query or query == "" then return true end
	if name and name:lower():find(query, 1, true) then return true end
	return CollectorDB.searchSources and Haystack(kind, id):find(query, 1, true) ~= nil
end

function ns.NormalizeQuery(text)
	return strtrim(text or ""):lower()
end

---------------------------------------------------------------------------------------------------
-- Wishlist: CollectorDB.wishlist[kind][id] = time added.

local listeners = {}

function ns.OnWishlistChanged(fn)
	listeners[#listeners + 1] = fn
end

local function List(kind)
	CollectorDB.wishlist = CollectorDB.wishlist or {}
	CollectorDB.wishlist[kind] = CollectorDB.wishlist[kind] or {}
	return CollectorDB.wishlist[kind]
end

function ns.IsWished(kind, id)
	return CollectorDB.wishlist and CollectorDB.wishlist[kind] and CollectorDB.wishlist[kind][id] ~= nil
end

function ns.SetWished(kind, id, wished)
	if not id then return end
	List(kind)[id] = wished and time() or nil
	for _, fn in ipairs(listeners) do pcall(fn, kind, id, wished) end
end

function ns.ToggleWished(kind, id)
	ns.SetWished(kind, id, not ns.IsWished(kind, id))
	PlaySound(ns.IsWished(kind, id) and SOUNDKIT.IG_CHAT_EMOTE_BUTTON or SOUNDKIT.U_CHAT_SCROLL_BUTTON)
end

-- { { kind, id, added }, ... }, oldest first
function ns.WishlistEntries()
	local out = {}
	for _, kind in ipairs({ "mounts", "pets", "toys", "appearances" }) do
		for id, added in pairs(List(kind)) do
			out[#out + 1] = { kind = kind, id = id, added = added }
		end
	end
	table.sort(out, function(a, b) return a.added < b.added end)
	return out
end

-- The raid-marker star: not Blizzard's favourite star, so the two never get mixed up.
ns.WISH_ICON = "Interface/TargetingFrame/UI-RaidTargetingIcon_1"
