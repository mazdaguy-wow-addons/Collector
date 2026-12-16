-- How many of each kind you have collected, out of how many Forever has.
local _, ns = ...

-- Blizzard's tab IDs in the Collections window (Blizzard_Collections TABS_DATA).
ns.TAB = { mounts = 1, pets = 2, toys = 3, heirlooms = 4, appearances = 5 }
ns.KINDS = { "mounts", "pets", "toys", "appearances" }
ns.KIND_NAMES = { mounts = MOUNTS, pets = PETS, toys = TOY_BOX, appearances = WARDROBE }
ns.KIND_ICONS = {
	mounts = "Interface/ICONS/INV_Horse3Saddle008_Chestnut.blp",
	pets = "Interface/ICONS/INV_ArfusPet_Classic.blp",
	toys = "Interface/ICONS/INV_SideTab_ToyBox_c60.blp",
	appearances = "Interface/ICONS/UI_Transmog_ShowEquippedGear.BLP",
}

-- Mount faction values (MOUNT_FACTION_TEXTURES): 0 Horde, 1 Alliance.
function ns.IsOtherFactionMount(isFactionSpecific, faction)
	if not isFactionSpecific or faction == nil then return false end
	local mine = UnitFactionGroup("player") == "Horde" and 0 or 1
	return faction ~= mine
end

local function MountTotals()
	local owned, total = 0, 0
	local hideOther = CollectorDB and CollectorDB.hideOtherFaction
	local counted = {}
	for _, mountID in ipairs(C_MountJournal.GetMountIDs()) do
		local _, _, _, _, _, _, _, isFactionSpecific, faction, hideOnChar, isCollected = C_MountJournal.GetMountInfoByID(mountID)
		local hidden = (hideOther and not isCollected and ns.IsOtherFactionMount(isFactionSpecific, faction))
			or ns.HiddenAsUnobtainable("mounts", mountID, isCollected)
		if hideOnChar ~= true and not hidden then
			total = total + 1
			if isCollected then owned = owned + 1 end
			counted[mountID] = true
		end
	end
	-- Missing mounts the journal leaves out until learned, that are in the game (Search.lua)
	if ns.JournalHiddenMissing then
		for _, m in ipairs(ns.JournalHiddenMissing()) do
			if not counted[m.id] and not (hideOther and ns.IsOtherFactionMount(m.isFactionSpecific, m.faction)) then
				total = total + 1
			end
		end
	end
	return owned, total
end

-- Species you own at least one of.
function ns.OwnedSpecies()
	local owned = {}
	for _, petID in ipairs(C_PetJournal.GetOwnedPetIDs() or {}) do
		local speciesID = C_PetJournal.GetPetInfoByPetID(petID)
		if speciesID then owned[speciesID] = true end
	end
	return owned
end

local function PetTotals()
	local ownedSpecies = ns.OwnedSpecies()
	local owned, total = 0, 0
	for _, speciesID in ipairs(ns.petSpecies) do
		local info = C_PetJournal.GetPetInfoTableBySpeciesID(speciesID)
		if info and info.name and (info.obtainable or ownedSpecies[speciesID])
				and not ns.HiddenAsUnobtainable("pets", speciesID, ownedSpecies[speciesID]) then
			total = total + 1
			if ownedSpecies[speciesID] then owned = owned + 1 end
		end
	end
	return owned, total
end

local function ToyTotals()
	local owned, total = 0, 0
	for _, itemID in ipairs(ns.toys) do
		local has = PlayerHasToy(itemID)
		if has or (C_ToyBox.GetToyInfo(itemID) and ns.IsAvailable("toy", itemID)) then
			total = total + 1
			if has then owned = owned + 1 end
		end
	end
	return owned, total
end

local function AppearanceTotals()
	local owned, total = 0, 0
	-- every category the game accepts (armor ones have no name, only weapon types do)
	for _, category in pairs(Enum.TransmogCollectionType) do
		local o, t = ns.AppearanceCategoryCounts(category)
		if o then
			total = total + t
			owned = owned + o
		end
	end
	return owned, total
end

local COUNTERS = { mounts = MountTotals, pets = PetTotals, toys = ToyTotals, appearances = AppearanceTotals }

-- collected, total for "mounts", "pets", "toys" or "appearances" (0, 0 if the game can't say yet).
function ns.Totals(kind)
	local ok, owned, total = pcall(COUNTERS[kind])
	if not ok then return 0, 0 end
	return owned or 0, total or 0
end
