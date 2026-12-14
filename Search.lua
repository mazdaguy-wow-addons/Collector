-- The Mounts and Pets lists, as Collector filters them on top of Blizzard's own filters:
--   search by name or by source (Settings > "Search sources too"): "vendor", "Stormwind",
--     "Bloodlord Mandokir", "Tailoring"... Blizzard's search only knows names, so with this on the
--     game's own search is left empty and Collector does the matching.
--   the other faction's mounts (Settings / "My faction" chip)
--   only wishlisted mounts ("Wishlist" chip)
--   unobtainable entries you haven't collected (Settings > "Hide unobtainable")
-- The rows keep Blizzard's indexes, so selecting, summoning and dragging work as before.
local _, ns = ...

local queries = { mounts = "", pets = "" }

---------------------------------------------------------------------------------------------------
-- Mounts

function ns.FilterMountList()
	local kept, dropped = {}, false
	local query, wishOnly = queries.mounts, CollectorDB.mountWishOnly
	for index = 1, C_MountJournal.GetNumDisplayedMounts() do
		local name, _, _, _, _, _, isFavorite, isFactionSpecific, faction, _, isCollected, mountID = C_MountJournal.GetDisplayedMountInfo(index)
		local keep = true
		if CollectorDB.hideOtherFaction and not isCollected and ns.IsOtherFactionMount(isFactionSpecific, faction) then
			keep = false
		elseif wishOnly and not ns.IsWished("mounts", mountID) then
			keep = false
		elseif ns.HiddenAsUnobtainable("mounts", mountID, isCollected) then
			keep = false
		elseif not ns.MatchesSearch(query, name, "mounts", mountID) then
			keep = false
		end
		if keep then
			kept[#kept + 1] = { index = index, id = mountID, name = name, collected = isCollected and true or false, favorite = isFavorite and true or false }
		else
			dropped = true
		end
	end
	if ns.SortEntries("mounts", kept) or dropped then
		local provider = CreateDataProvider()
		for _, e in ipairs(kept) do provider:Insert({ index = e.index, mountID = e.id }) end
		MountJournal.ScrollBox:SetDataProvider(provider, ScrollBoxConstants.RetainScrollPosition)
	end
end

---------------------------------------------------------------------------------------------------
-- Pets

-- [family] = pets listed with every filter but the family chip (the chips' counts)
ns.petFamilyListed = {}

function ns.FilterPetList()
	local kept, dropped = {}, false
	local query = queries.pets
	local listed = wipe(ns.petFamilyListed)
	for index = 1, C_PetJournal.GetNumPets() do
		local petID, speciesID, isOwned, customName, _, favorite, _, name = C_PetJournal.GetPetInfoByIndex(index)
		local keep = true
		if ns.HiddenAsUnobtainable("pets", speciesID, isOwned) then
			keep = false
		elseif not (ns.MatchesSearch(query, name, "pets", speciesID)
				or (customName and query ~= "" and customName:lower():find(query, 1, true))) then
			keep = false
		end
		local family = keep and ns.petFamily and ns.petFamily[speciesID]
		if family then listed[family] = (listed[family] or 0) + 1 end
		if keep and CollectorDB.petFamily and family ~= CollectorDB.petFamily then
			keep = false
		end
		if keep then
			kept[#kept + 1] = { index = index, id = speciesID, petID = petID, name = customName or name,
				collected = isOwned and true or false, favorite = favorite and true or false }
		else
			dropped = true
		end
	end
	if ns.SortEntries("pets", kept) or dropped then
		local provider = CreateDataProvider()
		for _, e in ipairs(kept) do provider:Insert({ index = e.index, petID = e.petID, speciesID = e.id }) end
		PetJournal.ScrollBox:SetDataProvider(provider, ScrollBoxConstants.RetainScrollPosition)
	end
	if ns.UpdatePetChips then ns.UpdatePetChips() end
end

---------------------------------------------------------------------------------------------------
-- Search boxes

local function OnSearch(kind, box, setGameSearch, refresh)
	if CollectorDB.searchSources then
		queries[kind] = ns.NormalizeQuery(box:GetText())
		setGameSearch("")  -- Collector matches names itself
	else
		queries[kind] = ""
	end
	refresh()
end

local function MountSearch(box)
	OnSearch("mounts", box, C_MountJournal.SetSearch, MountJournal_UpdateMountList)
end

local function PetSearch(box)
	OnSearch("pets", box, C_PetJournal.SetSearchFilter, PetJournal_UpdatePetList)
end

-- Settings > "Search sources too" was switched: search again with what's typed.
function ns.ReapplySearch()
	if MountJournal and MountJournal.searchBox then
		if not CollectorDB.searchSources then C_MountJournal.SetSearch(MountJournal.searchBox:GetText()) end
		MountSearch(MountJournal.searchBox)
	end
	if PetJournal and PetJournal.searchBox then
		if not CollectorDB.searchSources then C_PetJournal.SetSearchFilter(PetJournal.searchBox:GetText()) end
		PetSearch(PetJournal.searchBox)
	end
	if ns.RefreshToys then ns.RefreshToys() end
end

function ns.RefreshLists()
	if MountJournal and MountJournal:IsShown() then MountJournal_UpdateMountList() end
	if PetJournal and PetJournal:IsShown() then PetJournal_UpdatePetList() end
	if ns.RefreshToys then ns.RefreshToys() end
	if ns.UpdateCounts then ns.UpdateCounts() end
end

local function SearchTip(box, what)
	box:HookScript("OnEnter", function(self)
		if not CollectorDB.searchSources then return end
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText("Search")
		GameTooltip:AddLine("Searches " .. what .. " names and where they come from: a vendor, creature, zone or quest name, a profession, or Vendor, Drop, Quest, Crafted.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	box:HookScript("OnLeave", GameTooltip_Hide)
end

function ns.HookSearch()
	if MountJournal then
		hooksecurefunc("MountJournal_UpdateMountList", function() ns.Try(ns.FilterMountList) end)
		MountJournal.searchBox:HookScript("OnTextChanged", function(box) ns.Try(MountSearch, box) end)
		SearchTip(MountJournal.searchBox, "mount")
	end
	if PetJournal then
		hooksecurefunc("PetJournal_UpdatePetList", function() ns.Try(ns.FilterPetList) end)
		PetJournal.searchBox:HookScript("OnTextChanged", function(box) ns.Try(PetSearch, box) end)
		SearchTip(PetJournal.searchBox, "pet")
	end
	if ToyBox and ToyBox.searchBox then SearchTip(ToyBox.searchBox, "toy") end
end
