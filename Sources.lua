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

local function Placed(entry)
	local zone = ZoneName(entry[2])
	return zone and format("%s (%s)", entry[1], zone) or entry[1]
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
		AddList(lines, "Drop", npcIDs, function(id) return Placed(ns.npcs[id]) end)
		return
	end
	local count, zones = {}, {}
	for _, id in ipairs(npcIDs) do
		local zone = ZoneName(ns.npcs[id][2])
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

-- Lines saying where the items come from, merged over all the given items, or nil if unknown.
-- notes: extra hand-written lines (Data.lua's mountNotes), shown first.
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
	if not next(merged) then return nil end

	local lines = {}
	for _, note in ipairs(merged.n or {}) do
		lines[#lines + 1] = format(LABEL, "Source", note)
	end
	if merged.v then AddList(lines, "Vendor", merged.v, function(id) return Placed(ns.npcs[id]) end) end
	if merged.q then AddList(lines, "Quest", merged.q, function(id) return ns.quests[id] end) end
	if merged.d then AddDrops(lines, merged.d) end
	if merged.o then AddList(lines, "Found in", merged.o, function(id) return Placed(ns.objects[id]) end) end
	if merged.c then AddList(lines, "Contained in", merged.c, ItemName) end
	if merged.p then AddList(lines, "Crafted", merged.p, function(id) return ns.professions[id] or ("skill " .. id) end) end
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
	return not ns.unreleased[itemID]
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
