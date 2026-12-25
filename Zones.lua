-- The Checklists tab: what's left to collect, eight ways, picked from a dropdown at the top:
--   Zones:             everything sold, found, given by a quest or dropped in a zone (outdoors)
--   Dungeons & Raids:  what each boss drops in the dungeons and raids open in game
--   Reputation:        what each faction offers, by standing
--   Crafted:           what each profession makes
--   World Events:      holiday and event rewards
--   PvP:               honor and battleground rewards, Forever's PvP gear and mounts
--   World Drops:       world epics, and items dropped by many creatures (left out of Zones)
--   Sets:              armor sets, each with its pieces
-- Dungeons & Raids, Reputation, World Events, PvP, Sets and world epics come from AtlasLoot Forever's
-- tables (Data.lua's instanceLoot and checklists). On the left the entries with your progress in each;
-- on the right that one's mounts, pets, toys and (optionally) appearance items, collected or not, each
-- with a waypoint pin when there's a spot to go to.
local _, ns = ...

local MODES = {
	{ key = "zones", label = "Zones" },
	{ key = "instances", label = "Dungeons & Raids" },
	{ key = "reputation", label = "Reputation" },
	{ key = "crafted", label = "Crafted" },
	{ key = "events", label = "World Events" },
	{ key = "pvp", label = "PvP" },
	{ key = "worldDrops", label = "World Drops" },
	{ key = "sets", label = "Sets" },
}
-- views listed in their own order (the others are sorted by name)
local KEEP_ORDER = { events = true, pvp = true, worldDrops = true, sets = true }
local KINDS = { "mounts", "pets", "toys", "appearances" }
local HEADERS = { mounts = MOUNTS, pets = PETS, toys = TOY_BOX, appearances = "Appearances" }

local indexes   -- [mode][key] = { mounts = {ids}, pets = {ids}, toys = {ids}, appearances = {itemIDs} }
local lists     -- [mode] = sorted { key, name } (with { header } rows for instances)
local selected = {}  -- [mode] = key
local mode = "zones"
local keyList, entryList, title, hereButton, modeDropdown
local names, groups, sectionOf = {}, {}, {}  -- [mode][key]: AtlasLoot entries' names, headings, and [key][kind .. id] = section

---------------------------------------------------------------------------------------------------
-- Indexes

-- The keys an item belongs under, per mode.
local function KeysOf(itemIDs, into)
	for _, p in ipairs(ns.PlacesOf(itemIDs)) do
		if p.instance then
			into.instances[p.instance] = true
		elseif p.map > 0 then
			into.zones[p.map] = true
		end
	end
	for _, itemID in ipairs(itemIDs) do
		local rep = ns.repItems[itemID]
		if rep then into.reputation[rep[1]] = true end
		local src = ns.sources[itemID]
		for _, skill in ipairs(src and src.p or {}) do into.crafted[skill] = true end
	end
end

local function Add(m, key, kind, id)
	local index = indexes[m]
	local entry = index[key]
	if not entry then
		entry = { mounts = {}, pets = {}, toys = {}, appearances = {}, has = {} }
		index[key] = entry
	end
	if entry.has[kind .. id] then return end
	entry.has[kind .. id] = true
	local t = entry[kind]
	t[#t + 1] = id
end

-- What an item gives: "mounts", mountID / "pets", speciesID / "toys", itemID / "appearances", itemID.
local itemKind
local function KindOf(itemID)
	if not itemKind then
		itemKind = {}
		for mountID, items in pairs(ns.mountItems) do
			for _, i in ipairs(items) do itemKind[i] = { "mounts", mountID } end
		end
		for speciesID, items in pairs(ns.petItems) do
			for _, i in ipairs(items) do itemKind[i] = { "pets", speciesID } end
		end
		for _, i in ipairs(ns.toys) do itemKind[i] = { "toys", i } end
	end
	local k = itemKind[itemID]
	if k then return k[1], k[2] end
	return "appearances", itemID
end

local function PlayerSide()
	local faction = UnitFactionGroup("player")
	return faction == "Alliance" and 1 or faction == "Horde" and 2 or 0
end

-- AtlasLoot's lists (Data.lua's checklists): one key per entry (the faction ID for reputation).
local function AddLists()
	local side = PlayerSide()
	for m, entries in pairs(ns.checklists or {}) do
		names[m], groups[m], sectionOf[m] = names[m] or {}, groups[m] or {}, sectionOf[m] or {}
		for i, e in ipairs(entries) do
			local key = (m == "reputation" and e.faction) or (m == "worldDrops" and "epics") or i
			names[m][key] = e[1]
			groups[m][key] = e.group
			sectionOf[m][key] = sectionOf[m][key] or {}
			for _, section in ipairs(e) do
				if type(section) == "table" and (section[2] == 0 or section[2] == side) then
					for j = 3, #section do
						local kind, id = KindOf(section[j])
						Add(m, key, kind, id)
						if section[1] then sectionOf[m][key][kind .. id] = sectionOf[m][key][kind .. id] or section[1] end
					end
				end
			end
		end
	end
end

-- World drops, grouped by what they are.
local DROP_GROUPS = {
	{ "epics", "World Epics" }, { "collect", "Mounts, pets & toys" }, { "cloth", "Cloth" }, { "leather", "Leather" },
	{ "mail", "Mail" }, { "plate", "Plate" }, { "cloak", "Cloaks" }, { "shield", "Shields & off-hands" },
	{ "weapon", "Weapons" }, { "other", "Other" },
}
local function DropGroup(itemID)
	local _, _, _, equipLoc, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
	if equipLoc == "INVTYPE_CLOAK" then return "cloak" end
	if equipLoc == "INVTYPE_HOLDABLE" or equipLoc == "INVTYPE_SHIELD" then return "shield" end
	if classID == 2 then return "weapon" end
	if classID == 4 then return ({ "cloth", "leather", "mail", "plate" })[subclassID] or "other" end
	return "other"
end
-- Data.lua's worldDrops: bind-on-equip items with no specific source, dropped all over
local function AddWorldDrops()
	for _, itemID in ipairs(ns.worldDrops or {}) do
		local kind, id = KindOf(itemID)
		Add("worldDrops", kind == "appearances" and DropGroup(itemID) or "collect", kind, id)
	end
end

local function AddEntry(kind, id, itemIDs)
	local keys = { zones = {}, instances = {}, reputation = {}, crafted = {} }
	KeysOf(itemIDs, keys)
	for m, set in pairs(keys) do
		for key in pairs(set) do Add(m, key, kind, id) end
	end
end

local function KeyName(m, key)
	if m == "zones" then
		local info = C_Map.GetMapInfo(key)
		return info and info.name ~= "" and info.name or nil
	elseif m == "instances" then
		return ns.instances[key] and ns.instances[key][1]
	elseif m == "crafted" then
		return ns.professions[key]
	elseif m == "reputation" then
		return (names.reputation and names.reputation[key]) or ns.factions[key]
	elseif m == "worldDrops" then
		for _, g in ipairs(DROP_GROUPS) do if g[1] == key then return g[2] end end
	end
	return names[m] and names[m][key]
end

local function BuildIndexes()
	indexes = {}
	for _, m in ipairs(MODES) do indexes[m.key] = {} end
	AddLists()
	AddWorldDrops()
	local claimed = {}  -- items that give a mount, pet or toy: not appearances
	for _, mountID in ipairs(ns.mounts) do
		AddEntry("mounts", mountID, ns.ItemsOf("mounts", mountID))
		for _, item in ipairs(ns.ItemsOf("mounts", mountID)) do claimed[item] = true end
	end
	for _, speciesID in ipairs(ns.petSpecies) do
		AddEntry("pets", speciesID, ns.ItemsOf("pets", speciesID))
		for _, item in ipairs(ns.ItemsOf("pets", speciesID)) do claimed[item] = true end
	end
	for _, itemID in ipairs(ns.toys) do
		if not ns.unreleased[itemID] then AddEntry("toys", itemID, { itemID }) end
		claimed[itemID] = true
	end
	local seen = {}
	local lootItems = {}  -- dungeon and raid drops, many known only from AtlasLoot
	for _, bosses in pairs(ns.instanceLoot or {}) do
		for _, b in ipairs(bosses) do
			for i = 3, #b do lootItems[b[i]] = true end
		end
	end
	for _, entries in pairs(ns.checklists or {}) do  -- events, PvP, sets...: also known only from AtlasLoot
		for _, e in ipairs(entries) do
			for _, section in ipairs(e) do
				if type(section) == "table" then
					for j = 3, #section do lootItems[section[j]] = true end
				end
			end
		end
	end
	for _, set in ipairs({ ns.sources, ns.repItems, lootItems }) do
		for itemID in pairs(set) do
			if not claimed[itemID] and not seen[itemID] and not ns.unreleased[itemID] then
				seen[itemID] = true
				AddEntry("appearances", itemID, { itemID })
			end
		end
	end

	lists = {}
	for m, index in pairs(indexes) do
		local list = {}
		for key in pairs(index) do
			local name = KeyName(m, key)
			if name then
				list[#list + 1] = { key = key, name = name, raid = m == "instances" and ns.instances[key][2] == 2,
					group = groups[m] and groups[m][key] }
			end
		end
		if m == "worldDrops" then
			local order = {}
			for i, g in ipairs(DROP_GROUPS) do order[g[1]] = i end
			table.sort(list, function(a, b) return order[a.key] < order[b.key] end)
		elseif KEEP_ORDER[m] then
			table.sort(list, function(a, b) return a.key < b.key end)
		else
			table.sort(list, function(a, b) return a.name < b.name end)
		end
		if m == "sets" or m == "pvp" then
			-- a heading over each group (sets: Tier 1 Sets, Dungeon Set 1...)
			local grouped, last = {}, nil
			for _, e in ipairs(list) do
				if e.group and e.group ~= last then grouped[#grouped + 1] = { header = e.group } end
				last = e.group
				grouped[#grouped + 1] = e
			end
			list = grouped
		end
		if m == "instances" then
			-- dungeons, then raids, each under a header
			-- dungeons, then raids, each under a header (none when it has nothing)
			local grouped = {}
			for _, raid in ipairs({ false, true }) do
				local header = { header = raid and "Raids" or "Dungeons" }
				for _, e in ipairs(list) do
					if e.raid == raid then
						if header then grouped[#grouped + 1] = header header = nil end
						grouped[#grouped + 1] = e
					end
				end
			end
			list = grouped
		end
		lists[m] = list
	end
end

local function Ensure()
	if not indexes then BuildIndexes() end
end

-- index, list of one mode ("zones" for the Statistics tab)
function ns.ChecklistIndex(m)
	Ensure()
	return indexes[m], lists[m]
end
function ns.ZoneIndex() return ns.ChecklistIndex("zones") end
-- (dev: /collector timing builds them again to time it)
function ns.RebuildChecklists() indexes = nil; Ensure() end

local function IsCollected(kind, id)
	if kind == "appearances" then
		local _, _, collected = ns.AppearanceInfo(id)
		return collected
	end
	local _, _, collected = ns.EntryInfo(kind, id)
	return collected
end

local function Shown(kind, id, collected)
	if kind ~= "appearances" and ns.HiddenAsUnobtainable(kind, id, collected) then return false end
	if kind == "mounts" and CollectorDB.hideOtherFaction and not collected then
		local _, _, _, _, _, _, _, isFactionSpecific, faction = C_MountJournal.GetMountInfoByID(id)
		if ns.IsOtherFactionMount(isFactionSpecific, faction) then return false end
	end
	return true
end

-- missing, total under one key: mounts, pets and toys, plus appearance items when asked
local function Counts(m, key, withAppearances)
	local entry = indexes and indexes[m][key]
	if not entry then return 0, 0 end
	local missing, total = 0, 0
	for _, kind in ipairs({ "mounts", "pets", "toys" }) do
		for _, id in ipairs(entry[kind]) do
			local collected = IsCollected(kind, id)
			if Shown(kind, id, collected) then
				total = total + 1
				if not collected then missing = missing + 1 end
			end
		end
	end
	if withAppearances then
		for _, itemID in ipairs(entry.appearances) do
			total = total + 1
			if not ns.HasAppearance(itemID) then missing = missing + 1 end
		end
	end
	return missing, total
end

-- for the Statistics tab: mounts, pets and toys only
function ns.ZoneCounts(map)
	return Counts("zones", map, false)
end

---------------------------------------------------------------------------------------------------
-- Lists

local function KeyRow(row, data)
	if not row.text then
		row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		row.text:SetPoint("LEFT", 6, 0)
		row.text:SetPoint("RIGHT", -50, 0)
		row.text:SetJustifyH("LEFT")
		row.text:SetWordWrap(false)
		row.count = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
		row.count:SetPoint("RIGHT", -6, 0)
		row.sel = row:CreateTexture(nil, "BACKGROUND")
		row.sel:SetAllPoints()
		row.sel:SetColorTexture(1, 0.82, 0, 0.18)
		row.hl = row:CreateTexture(nil, "HIGHLIGHT")
		row.hl:SetAllPoints()
		row.hl:SetColorTexture(1, 1, 1, 0.08)
		row:SetScript("OnClick", function(self) if self.key then ns.ShowChecklist(mode, self.key) end end)
	end
	if data.header then
		row.key = nil
		row.text:SetFontObject("GameFontNormal")
		row.text:SetText(data.header)
		row.count:SetText("")
		row.sel:Hide()
		row.hl:Hide()
		return
	end
	row.key = data.key
	row.text:SetFontObject("GameFontHighlight")
	row.text:SetText(data.name)
	row.hl:Show()
	local missing, total = Counts(mode, data.key, CollectorDB.zoneAppearances)
	if total == 0 then
		row.count:SetText("")
	elseif missing == 0 then
		row.count:SetText("|cff20ff20done|r")
	else
		row.count:SetText(format("%d / %d", total - missing, total))
	end
	row.sel:SetShown(data.key == selected[mode])
end

-- The second line of an entry: what ties it to the selected zone / instance / faction / profession.
local function EntryDetail(data, collected)
	if collected then return ns.CollectedText(data) end
	local items = data.kind == "appearances" and { data.id } or ns.ItemsOf(data.kind, data.id)
	local key, parts = selected[mode], {}
	data.places = {}
	if mode == "zones" or mode == "instances" then
		for _, p in ipairs(ns.PlacesOf(items)) do
			if (mode == "zones" and not p.instance and p.map == key) or (mode == "instances" and p.instance == key) then
				parts[#parts + 1] = p.what .. ": " .. p.label
				data.places[#data.places + 1] = p
			end
		end
	elseif mode == "reputation" then
		for _, itemID in ipairs(items) do
			local rep = ns.repItems[itemID]
			if rep and rep[1] == key then parts[1] = ns.RepText(rep) break end
		end
		data.places = ns.PlacesOf(items)
		local section = sectionOf.reputation and sectionOf.reputation[key] and sectionOf.reputation[key][data.kind .. data.id]
		if not parts[1] and section then parts[1] = section end
		local lines = ns.SourceLines(items)
		for _, line in ipairs(lines or {}) do
			if not line:find("Requires") then parts[#parts + 1] = line break end
		end
	elseif mode == "crafted" then
		parts[1] = "Crafted: " .. (ns.professions[key] or "")
	else
		-- events, PvP, world drops, sets: the AtlasLoot section it's under, then where it comes from
		local section = sectionOf[mode] and sectionOf[mode][key] and sectionOf[mode][key][data.kind .. data.id]
		if section then parts[1] = section end
		data.places = ns.PlacesOf(items)
		local lines = ns.SourceLines(items)
		if lines and lines[1] then parts[#parts + 1] = lines[1] end
	end
	-- in the game, but Forever's Appearances tab doesn't list its look (Data.lua notInWardrobe)
	if data.kind == "appearances" and ns.notInWardrobe and ns.notInWardrobe[data.id] then
		parts[#parts + 1] = "|cff999999Not in the Appearances tab|r"
	end
	return #parts > 0 and table.concat(parts, "   ") or nil
end

local function UpdateEntries()
	if not entryList then return end
	local key = selected[mode]
	local entry = key and indexes[mode][key]
	local rows = {}
	if entry then
		for _, kind in ipairs(KINDS) do
			if kind ~= "appearances" or CollectorDB.zoneAppearances then
				local kept, have, total = {}, 0, 0
				for _, id in ipairs(entry[kind]) do
					local collected = IsCollected(kind, id)
					if Shown(kind, id, collected) then
						total = total + 1
						if collected then have = have + 1 end
						if not (CollectorDB.zoneMissingOnly and collected) then kept[#kept + 1] = id end
					end
				end
				if #kept > 0 then
					if ns.SortChecklist then ns.SortChecklist(kind, kept) end
					rows[#rows + 1] = { header = format("%s  |cffffffff%d / %d|r", HEADERS[kind], have, total) }
					for _, id in ipairs(kept) do rows[#rows + 1] = { kind = kind, id = id } end
				end
			end
		end
	end
	if #rows == 0 then
		rows[1] = { header = key and (CollectorDB.zoneMissingOnly and "Nothing left to collect here." or "Nothing known from here.") or "Pick one on the left." }
	end
	entryList:SetList(rows)
end

local function UpdateModeButtons()
	if modeDropdown then modeDropdown:GenerateMenu() end
	hereButton:SetShown(mode == "zones")
end

-- Opens the tab on one mode and key (key nil: keep that mode's last one, or the first).
function ns.ShowChecklist(newMode, key)
	Ensure()
	if title and not title:IsVisible() then ns.ShowPanel("zones") end
	mode = newMode or mode
	CollectorDB.checklistMode = mode
	if key then selected[mode] = key end
	if not selected[mode] then
		for _, e in ipairs(lists[mode]) do
			if e.key then selected[mode] = e.key break end
		end
	end
	key = selected[mode]
	title:SetText(key and KeyName(mode, key) or "")
	UpdateModeButtons()
	keyList:SetList(lists[mode])
	UpdateEntries()
	for i, e in ipairs(lists[mode]) do
		if e.key == key then
			keyList:ScrollToElementDataIndex(i, ScrollBoxConstants.AlignCenter)
			break
		end
	end
end

function ns.ShowZone(map)
	ns.ShowChecklist("zones", map)
end

-- The zone you're in, or the nearest zone above it on the map that has anything.
local function CurrentZone()
	local map = C_Map.GetBestMapForUnit("player")
	while map and map > 0 do
		if indexes.zones[map] then return map end
		local info = C_Map.GetMapInfo(map)
		map = info and info.parentMapID
	end
end

local function Checkbox(parent, text, key, onChange)
	local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	cb:SetSize(24, 24)
	cb.Text:SetText(text)
	cb.Text:SetFontObject("GameFontHighlightSmall")
	cb:SetScript("OnShow", function(self) self:SetChecked(CollectorDB[key]) end)
	cb:SetScript("OnClick", function(self)
		CollectorDB[key] = self:GetChecked()
		onChange()
	end)
	return cb
end

local function BuildChecklists(panel)
	local inset = panel.inset

	-- the view picker
	modeDropdown = CreateFrame("DropdownButton", nil, inset, "WowStyle1DropdownTemplate")
	modeDropdown:SetPoint("TOPLEFT", inset, "TOPLEFT", 10, -10)
	modeDropdown:SetWidth(222)
	modeDropdown:SetupMenu(function(_, root)
		root:SetTag("MENU_COLLECTOR_CHECKLISTS")
		for _, m in ipairs(MODES) do
			root:CreateRadio(m.label, function() return mode == m.key end, function() ns.ShowChecklist(m.key) end)
		end
	end)

	local left = CreateFrame("Frame", nil, inset)
	left:SetPoint("TOPLEFT", 8, -40)
	left:SetPoint("BOTTOMLEFT", 8, 8)
	left:SetWidth(230)
	hereButton = CreateFrame("Button", nil, inset, "UIPanelButtonTemplate")
	hereButton:SetSize(90, 22)
	hereButton:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -12, -10)
	hereButton:SetText("My zone")
	hereButton:SetScript("OnClick", function()
		local map = CurrentZone()
		if map then ns.ShowChecklist("zones", map) else print("|cff33ff99Collector|r Nothing known from this zone.") end
	end)
	keyList = ns.CreateScrollList(left, 22, KeyRow, 0, 0, 0, 0)

	local divider = inset:CreateTexture(nil, "ARTWORK")
	divider:SetColorTexture(1, 0.82, 0, 0.25)
	divider:SetWidth(1)
	divider:SetPoint("TOPLEFT", left, "TOPRIGHT", 4, 0)
	divider:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", 4, 0)

	local right = CreateFrame("Frame", nil, inset)
	right:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, 0)
	right:SetPoint("BOTTOMRIGHT", -8, 8)
	title = right:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 4, -4)
	title:SetPoint("RIGHT", -200, 0)
	title:SetJustifyH("LEFT")
	title:SetWordWrap(false)
	local appearancesBox = Checkbox(right, "Appearances", "zoneAppearances", function()
		UpdateEntries()
		keyList:SetList(lists[mode])  -- the counts on the left follow the box too
	end)
	appearancesBox:SetPoint("TOPRIGHT", -90, 0)
	local missingBox = Checkbox(right, "Missing only", "zoneMissingOnly", UpdateEntries)
	missingBox:SetPoint("RIGHT", appearancesBox, "LEFT", -90, 0)
	entryList = ns.CreateScrollList(right, 40, function(row, data) ns.InitEntryRow(row, data, EntryDetail) end, 0, 30, 0, 0)

	panel:SetScript("OnShow", function()
		Ensure()
		mode = CollectorDB.checklistMode or "zones"
		if mode == "zones" and not selected.zones then selected.zones = CurrentZone() end
		ns.ShowChecklist(mode)
	end)
end

ns.RegisterPanel("zones", "Interface/Icons/INV_Misc_Map02", "Checklists", "Collector Checklists", BuildChecklists)

if ns.SetChecklistRefresh then
	ns.SetChecklistRefresh(function()
		if entryList and entryList:IsVisible() then UpdateEntries() end
	end)
end

ns.OnWishlistChanged(function()
	if entryList and entryList:IsVisible() then UpdateEntries() end
end)
