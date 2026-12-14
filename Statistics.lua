-- The Statistics tab: how your mounts, pets and toys break down by where they come from, overall
-- totals, the zones with the most left to collect (click one for its checklist), and what you
-- collected most recently.
local _, ns = ...

local SOURCE_ROWS = {
	{ "v", "Vendor" }, { "d", "Drop" }, { "q", "Quest" }, { "o", "Found in objects" },
	{ "c", "Contained in" }, { "p", "Crafted" }, { "n", "Other (see the source)" }, { "?", "Source unknown" },
}
local COLUMNS = { "mounts", "pets", "toys" }
local COLUMN_NAMES = { mounts = MOUNTS, pets = PETS, toys = TOY_BOX }
local ZONES_SHOWN, RECENT_SHOWN = 8, 8

local cells, overall, zoneButtons, recentLines = {}, {}, {}, {}

-- Every mount, pet and toy counted in the totals: { kind, id, collected }
local function Entries()
	local out = {}
	local owned = ns.OwnedSpecies()
	for _, mountID in ipairs(C_MountJournal.GetMountIDs()) do
		local _, _, _, _, _, _, _, isFactionSpecific, faction, hideOnChar, isCollected = C_MountJournal.GetMountInfoByID(mountID)
		local hidden = hideOnChar == true
			or (CollectorDB.hideOtherFaction and not isCollected and ns.IsOtherFactionMount(isFactionSpecific, faction))
			or ns.HiddenAsUnobtainable("mounts", mountID, isCollected)
		if not hidden then out[#out + 1] = { kind = "mounts", id = mountID, collected = isCollected } end
	end
	for _, speciesID in ipairs(ns.petSpecies) do
		local info = C_PetJournal.GetPetInfoTableBySpeciesID(speciesID)
		if info and info.name and (info.obtainable or owned[speciesID]) and not ns.HiddenAsUnobtainable("pets", speciesID, owned[speciesID]) then
			out[#out + 1] = { kind = "pets", id = speciesID, collected = owned[speciesID] and true or false }
		end
	end
	for _, itemID in ipairs(ns.toys) do
		local has = PlayerHasToy(itemID)
		if has or (C_ToyBox.GetToyInfo(itemID) and ns.IsAvailable("toy", itemID)) then
			out[#out + 1] = { kind = "toys", id = itemID, collected = has and true or false }
		end
	end
	return out
end

local function SourceKinds(kind, id)
	local kinds = {}
	for _, itemID in ipairs(ns.ItemsOf(kind, id)) do
		for k in pairs(ns.sources[itemID] or {}) do kinds[k] = true end
	end
	if ns.NotesOf(kind, id) then kinds.n = true end
	if not next(kinds) then kinds["?"] = true end
	return kinds
end

local function Update()
	local counts = {}  -- [sourceKey][kind] = { have, total }
	local have, total = 0, 0
	for _, e in ipairs(Entries()) do
		total = total + 1
		if e.collected then have = have + 1 end
		for k in pairs(SourceKinds(e.kind, e.id)) do
			counts[k] = counts[k] or {}
			local c = counts[k][e.kind] or { 0, 0 }
			counts[k][e.kind] = c
			c[2] = c[2] + 1
			if e.collected then c[1] = c[1] + 1 end
		end
	end
	for r, row in ipairs(SOURCE_ROWS) do
		for col, kind in ipairs(COLUMNS) do
			local c = counts[row[1]] and counts[row[1]][kind]
			local cell = cells[r][col]
			if not c then
				cell:SetText("|cff666666-|r")
			elseif c[1] == c[2] then
				cell:SetText(format("|cff20ff20%d / %d|r", c[1], c[2]))
			else
				cell:SetText(format("%d / %d", c[1], c[2]))
			end
		end
	end

	local appHave, appTotal = ns.Totals("appearances")
	local wished = #ns.WishlistEntries()
	overall[1]:SetText(format("Mounts, pets and toys: |cffffffff%d / %d|r (%d%%)", have, total, total > 0 and math.floor(have / total * 100 + 0.5) or 0))
	overall[2]:SetText(format("Appearances: |cffffffff%d / %d|r (%d%%)", appHave, appTotal, appTotal > 0 and math.floor(appHave / appTotal * 100 + 0.5) or 0))
	overall[3]:SetText(format("On your wishlist: |cffffffff%d|r", wished))

	-- zones with the most left
	local index, zones = ns.ZoneIndex()
	local ranked = {}
	for _, z in ipairs(zones) do
		local missing, zoneTotal = ns.ZoneCounts(z.key)
		if missing > 0 then ranked[#ranked + 1] = { map = z.key, name = z.name, missing = missing, total = zoneTotal } end
	end
	table.sort(ranked, function(a, b) return a.missing > b.missing or (a.missing == b.missing and a.name < b.name) end)
	for i, b in ipairs(zoneButtons) do
		local z = ranked[i]
		b:SetShown(z ~= nil)
		if z then
			b.map = z.map
			b.text:SetText(format("%s  |cffaaaaaa%d of %d missing|r", z.name, z.missing, z.total))
		end
	end

	-- recently collected
	local history = CollectorDB.history or {}
	for i, line in ipairs(recentLines) do
		local h = history[i]
		if h then
			local name, icon = ns.EntryInfo(h.kind, h.id)
			line:SetText(format("|T%s:16|t %s  |cffaaaaaa%s|r", icon or 134400, name or "?", date("%b %d", h.t)))
		else
			-- two short lines: each line is one row wide
			local empty = #history == 0 and ({ "Nothing yet.", "New collections show up here." })[i]
			line:SetText(empty and ("|cff888888" .. empty .. "|r") or "")
		end
	end
end

local function Heading(parent, text, x, y)
	local h = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	h:SetPoint("TOPLEFT", x, y)
	h:SetText(text)
	return h
end

local function BuildStatistics(panel)
	local inset = panel.inset
	local title = inset:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
	title:SetPoint("TOPLEFT", 24, -18)
	title:SetText("Statistics")

	-- left: by source
	Heading(inset, "Collected, by where it comes from", 24, -62)
	local x0, y0, w, h = 24, -92, 82, 20
	for col, kind in ipairs(COLUMNS) do
		local head = inset:CreateFontString(nil, "ARTWORK", "GameFontNormal")
		head:SetPoint("TOPLEFT", x0 + 150 + (col - 1) * w, y0)
		head:SetWidth(w)
		head:SetJustifyH("CENTER")
		head:SetText(COLUMN_NAMES[kind])
	end
	for r, row in ipairs(SOURCE_ROWS) do
		local y = y0 - r * h
		local label = inset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		label:SetPoint("TOPLEFT", x0, y)
		label:SetText(row[2])
		cells[r] = {}
		for col = 1, #COLUMNS do
			local cell = inset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
			cell:SetPoint("TOPLEFT", x0 + 150 + (col - 1) * w, y)
			cell:SetWidth(w)
			cell:SetJustifyH("CENTER")
			cells[r][col] = cell
		end
	end
	local note = inset:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	note:SetPoint("TOPLEFT", x0, y0 - (#SOURCE_ROWS + 1) * h - 2)
	note:SetWidth(400)
	note:SetJustifyH("LEFT")
	note:SetText("Something sold and also dropped counts in both rows.")

	Heading(inset, "Overall", 24, y0 - (#SOURCE_ROWS + 2) * h - 20)
	for i = 1, 3 do
		local line = inset:CreateFontString(nil, "ARTWORK", "GameFontNormal")
		line:SetPoint("TOPLEFT", 24, y0 - (#SOURCE_ROWS + 2) * h - 24 - i * 22)
		overall[i] = line
	end

	-- right: zones and recent
	local rx = 440
	Heading(inset, "Most left to collect", rx, -62)
	for i = 1, ZONES_SHOWN do
		local b = CreateFrame("Button", nil, inset)
		b:SetSize(230, 20)
		b:SetPoint("TOPLEFT", rx, -70 - i * 22)
		b.text = b:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		b.text:SetPoint("LEFT", 4, 0)
		b.text:SetPoint("RIGHT", -4, 0)
		b.text:SetJustifyH("LEFT")
		b.text:SetWordWrap(false)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 0.82, 0, 0.12)
		b:SetScript("OnClick", function(self) ns.ShowZone(self.map) end)
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText("Click to open this zone's checklist.")
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", GameTooltip_Hide)
		zoneButtons[i] = b
	end

	Heading(inset, "Recently collected", rx, -70 - (ZONES_SHOWN + 1) * 22 - 8)
	for i = 1, RECENT_SHOWN do
		local line = inset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		line:SetPoint("TOPLEFT", rx + 4, -70 - (ZONES_SHOWN + 2) * 22 - 8 - (i - 1) * 20)
		line:SetWidth(230)
		line:SetJustifyH("LEFT")
		line:SetWordWrap(false)
		recentLines[i] = line
	end

	panel:SetScript("OnShow", function() ns.Try(Update) end)
end

ns.RegisterPanel("statistics", "Interface/Icons/INV_Misc_Book_09", "Statistics", "Collector Statistics", BuildStatistics)
