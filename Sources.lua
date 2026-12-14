-- Turns the generated source data (Data.lua) into the lines shown in the Collections window.
local _, ns = ...

local LABEL = "|cFFFFD200%s:|r %s"
local MAX_LISTED = 3  -- NPCs, vendors, objects or quests named before "and N more"

local zoneNames = {}
local function ZoneName(uiMapID)
	if not uiMapID or uiMapID == 0 then return nil end
	if zoneNames[uiMapID] == nil then
		local info = C_Map.GetMapInfo(uiMapID)
		zoneNames[uiMapID] = info and info.name or false
	end
	return zoneNames[uiMapID] or nil
end

-- The zone, or for Forever's new dungeons (no world map) the instance's name.
local function PlaceName(entry, instance)
	return ZoneName(entry[2]) or (instance and ns.instances[instance] and ns.instances[instance][1])
end
ns.PlaceName = PlaceName

local function Placed(entry, instance)
	local zone = PlaceName(entry, instance)
	return zone and format("%s (%s)", entry[1], zone) or entry[1]
end

local function PlacedNpc(id) return Placed(ns.npcs[id], ns.npcInstance[id]) end
local function PlacedObject(id) return Placed(ns.objects[id], ns.objectInstance[id]) end

-- "Exalted with Timbermaw Hold"
function ns.RepText(rep)
	local standing = _G["FACTION_STANDING_LABEL" .. (rep[2] + 1)] or ("standing " .. rep[2])
	return format("%s with %s", standing, ns.factions[rep[1]] or ("faction " .. rep[1]))
end

local function ItemName(itemID)
	return C_Item.GetItemNameByID(itemID) or ns.containers[itemID] or ("item " .. itemID)
end

-- Adds one "Label: a, b, c and N more" line per kind.
local function AddList(lines, label, ids, describe)
	local shown = {}
	for i = 1, math.min(#ids, MAX_LISTED) do
		shown[i] = describe(ids[i])
	end
	local text = table.concat(shown, ", ")
	if #ids > MAX_LISTED then
		text = format("%s and %d more", text, #ids - MAX_LISTED)
	end
	lines[#lines + 1] = format(LABEL, label, text)
end

-- Many droppers: name the zones instead, busiest first.
local function AddDrops(lines, npcIDs)
	if #npcIDs <= MAX_LISTED then
		AddList(lines, "Drop", npcIDs, PlacedNpc)
		return
	end
	local count, zones = {}, {}
	for _, id in ipairs(npcIDs) do
		local zone = PlaceName(ns.npcs[id], ns.npcInstance[id])
		if zone then
			if not count[zone] then zones[#zones + 1] = zone end
			count[zone] = (count[zone] or 0) + 1
		end
	end
	table.sort(zones, function(a, b) return count[a] > count[b] or (count[a] == count[b] and a < b) end)
	lines[#lines + 1] = format(LABEL, "Drop", format("%d creatures", #npcIDs))
	if #zones > 0 then
		AddList(lines, "Zones", zones, function(zone) return zone end)
	end
end

-- Dungeon and raid bosses that drop an item, from AtlasLoot's tables (Data.lua's instanceLoot):
-- { { instance = mapID, boss = name, npc = npcID or 0 }, ... }
local bossDrops
function ns.InstanceDropsOf(itemID)
	if not bossDrops then
		bossDrops = {}
		for instance, bosses in pairs(ns.instanceLoot or {}) do
			for _, b in ipairs(bosses) do
				for i = 3, #b do
					local list = bossDrops[b[i]] or {}
					bossDrops[b[i]] = list
					list[#list + 1] = { instance = instance, boss = b[1], npc = b[2] }
				end
			end
		end
	end
	return bossDrops[itemID]
end

local function TrashText(instance)
	return format("Trash mobs (%s)", ns.instances[instance][1])
end
ns.TrashText = TrashText

-- [npcID] = true for every boss AtlasLoot names
local bossNpcs
local function BossNpcs()
	if not bossNpcs then
		bossNpcs = {}
		for _, bosses in pairs(ns.instanceLoot or {}) do
			for _, b in ipairs(bosses) do
				if b[2] > 0 then bossNpcs[b[2]] = true end
			end
		end
	end
	return bossNpcs
end

-- AtlasLoot's "Trash" tables: { [instance] = true } for the instances whose trash drops one of itemIDs.
function ns.AtlasTrashIn(itemIDs)
	local trashIn = {}
	for _, itemID in ipairs(itemIDs) do
		for _, drop in ipairs(ns.InstanceDropsOf(itemID) or {}) do
			if drop.npc == 0 and drop.boss:lower():find("^trash") then trashIn[drop.instance] = true end
		end
	end
	return trashIn
end

-- Dungeon trash: most of it drops from any trash mob there, whichever few Questie saw drop it.
-- Returns { [npcID] = instance } for the droppers to show as "Trash mobs (Instance)": non-boss
-- creatures in an instance where AtlasLoot lists the item as trash, or where 2+ of them drop it.
function ns.TrashDroppers(npcIDs, trashIn)
	local inside, out = {}, {}
	for _, id in ipairs(npcIDs) do
		local instance = ns.npcInstance[id]
		if instance and ns.instances[instance] and not BossNpcs()[id] then
			inside[instance] = (inside[instance] or 0) + 1
		end
	end
	for _, id in ipairs(npcIDs) do
		local instance = ns.npcInstance[id]
		if instance and inside[instance] and (trashIn[instance] or inside[instance] >= 2) then out[id] = instance end
	end
	return out
end

-- Lines saying where the items come from, merged over all the given items, or nil if unknown.
-- notes: extra hand-written lines (Data.lua's mountNotes), shown first.
-- [itemID] = { "PvP: Warsong Gulch", "World Event: Hallow's End" }, from the Checklists' lists
local listedIn
local function ListedIn(itemID)
	if not listedIn then
		listedIn = {}
		for key, label in pairs({ pvp = "PvP", events = "World Event" }) do
			for _, list in ipairs(ns.checklists and ns.checklists[key] or {}) do
				local text = format("%s: %s", label, list[1])
				for g = 2, #list do
					for i = 3, #list[g] do
						local id = list[g][i]
						listedIn[id] = listedIn[id] or {}
						if not tContains(listedIn[id], text) then table.insert(listedIn[id], text) end
					end
				end
			end
		end
	end
	return listedIn[itemID]
end

function ns.SourceLines(itemIDs, notes)
	local merged = {}
	if notes then merged.n = { unpack(notes) } end
	for _, itemID in ipairs(itemIDs) do
		local src = ns.sources[itemID]
		if src then
			for kind, ids in pairs(src) do
				local into = merged[kind] or {}
				merged[kind] = into
				for _, id in ipairs(ids) do
					if not tContains(into, id) then into[#into + 1] = id end
				end
			end
		end
	end
	-- dungeon and raid bosses: "Boss (Instance)"; the NPCs they name aren't listed again
	local trashIn = {}
	for _, itemID in ipairs(itemIDs) do
		for _, drop in ipairs(ns.InstanceDropsOf(itemID) or {}) do
			merged.b = merged.b or {}
			local text
			if drop.npc == 0 and drop.boss:lower():find("^trash") then
				text = TrashText(drop.instance)
				trashIn[drop.instance] = true
			else
				text = format("%s (%s)", drop.boss, ns.instances[drop.instance][1])
			end
			if not tContains(merged.b, text) then merged.b[#merged.b + 1] = text end
			if merged.d and drop.npc > 0 then
				for i = #merged.d, 1, -1 do
					if merged.d[i] == drop.npc then table.remove(merged.d, i) end
				end
				if #merged.d == 0 then merged.d = nil end
			end
		end
	end
	-- dungeon trash (ns.TrashDroppers)
	if merged.d then
		local trash = ns.TrashDroppers(merged.d, trashIn)
		for i = #merged.d, 1, -1 do
			local instance = trash[merged.d[i]]
			if instance then
				merged.b = merged.b or {}
				local text = TrashText(instance)
				if not tContains(merged.b, text) then merged.b[#merged.b + 1] = text end
				table.remove(merged.d, i)
			end
		end
		if #merged.d == 0 then merged.d = nil end
	end
	for _, itemID in ipairs(itemIDs) do
		local rep = ns.repItems[itemID]
		if rep then
			merged.r = merged.r or {}
			local text = ns.RepText(rep)
			if not tContains(merged.r, text) then merged.r[#merged.r + 1] = text end
		end
	end
	-- PvP rewards and world event items (no vendor or drop of their own, often)
	for _, itemID in ipairs(itemIDs) do
		for _, text in ipairs(ListedIn(itemID) or {}) do
			merged.l = merged.l or {}
			if not tContains(merged.l, text) then merged.l[#merged.l + 1] = text end
		end
	end
	if not next(merged) then return nil end

	local lines = {}
	for _, note in ipairs(merged.n or {}) do
		lines[#lines + 1] = format(LABEL, "Source", note)
	end
	if merged.v then AddList(lines, "Vendor", merged.v, PlacedNpc) end
	if merged.r then AddList(lines, "Requires", merged.r, function(rep) return rep end) end
	if merged.q then AddList(lines, "Quest", merged.q, function(id) return ns.quests[id] end) end
	if merged.b then AddList(lines, "Drop", merged.b, function(text) return text end) end
	if merged.d then AddDrops(lines, merged.d) end
	if merged.o then AddList(lines, "Found in", merged.o, PlacedObject) end
	if merged.c then AddList(lines, "Contained in", merged.c, ItemName) end
	if merged.p then AddList(lines, "Crafted", merged.p, function(id) return ns.professions[id] or ("skill " .. id) end) end
	for _, text in ipairs(merged.l or {}) do
		local label, name = text:match("^(.-): (.*)$")
		lines[#lines + 1] = format(LABEL, label, name)
	end
	return lines
end

function ns.SourceText(itemIDs, notes)
	local lines = ns.SourceLines(itemIDs, notes)
	return lines and table.concat(lines, "|n") or nil
end

function ns.AddSourceLinesToTooltip(tooltip, itemIDs)
	local lines = ns.SourceLines(itemIDs)
	if not lines then return false end
	tooltip:AddLine(" ")
	for _, line in ipairs(lines) do
		tooltip:AddLine(line, 1, 1, 1, true)
	end
	return true
end

-- Whether Forever has this item at all. kind is "toy", "mount" or "pet"; for now only unreleased
-- items are left out.
function ns.IsAvailable(kind, itemID)
	if ns.unreleased[itemID] then return false end
	return not (CollectorDB.hideUnobtainable and ns.unobtainable[itemID])
end

-- CollectionWardrobeUtil.CompareAppearance's order, with the visual ID as a final tie-breaker.
local ORDER = { "isCollected", "isUsable", "isFavorite", "canDisplayOnPlayer", "isHideVisual", "hasActiveRequiredHoliday" }
function ns.CompareAppearance(a, b)
	for _, key in ipairs(ORDER) do
		if (a[key] and true or false) ~= (b[key] and true or false) then
			return a[key] and true or false
		end
	end
	local ua, ub = a.uiOrder or 0, b.uiOrder or 0
	if ua ~= ub then return ua > ub end
	return (a.visualID or 0) > (b.visualID or 0)
end
