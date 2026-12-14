-- Settings > "Return to what I was last viewing".
--   On:  the last mount and pet you looked at are selected again when their tab opens.
--   Off: every time the Collections window opens, each tab starts fresh: first mount, first pet
--        (Blizzard itself remembers them while you're logged in). The window opens on the Overview
--        tab (Panels.lua).
-- The Toy Box is left to Blizzard: setting its page from Collector's code would get using a toy
-- blocked (a protected action), so it keeps its page while you're logged in, as without Collector.
local _, ns = ...

-- Tabs not yet shown since the window last opened.
local fresh = { mounts = true, pets = true }

function ns.RememberPet(speciesID)
	if speciesID then CollectorDB.lastSpecies = speciesID end
end

local function TakeFresh(kind)
	local isFresh = fresh[kind]
	fresh[kind] = nil
	return isFresh
end

local function OnMountsShown()
	local isFresh = TakeFresh("mounts")
	if CollectorDB.rememberLast then
		local mountID = CollectorDB.lastMount
		if mountID and MountJournal.selectedMountID ~= mountID then
			pcall(MountJournal_SelectByMountID, mountID)
		end
	elseif isFresh then
		MountJournal.ScrollBox:ScrollToBegin()
		if C_MountJournal.GetNumDisplayedMounts() > 0 then pcall(MountJournal_Select, 1) end
	end
end

local function OnPetsShown()
	local isFresh = TakeFresh("pets")
	if CollectorDB.rememberLast then
		local speciesID = CollectorDB.lastSpecies
		if speciesID and PetJournalPetCard.speciesID ~= speciesID then
			pcall(PetJournal_ShowPetCardBySpeciesID, speciesID)
		end
	elseif isFresh then
		PetJournal.ScrollBox:ScrollToBegin()
		if C_PetJournal.GetNumPets() > 0 then pcall(PetJournal_ShowPetCard, 1) end
	end
end

function ns.HookRemember()
	CollectionsJournal:HookScript("OnHide", function()
		fresh.mounts, fresh.pets = true, true
	end)
	if MountJournal then
		hooksecurefunc("MountJournal_SetSelected", function(mountID)
			if mountID then CollectorDB.lastMount = mountID end
		end)
		MountJournal:HookScript("OnShow", OnMountsShown)
	end
	if PetJournal then
		PetJournal:HookScript("OnShow", OnPetsShown)
	end
end
