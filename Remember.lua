-- Settings > "Return to what I was last viewing".
--   On:  the last mount, pet and toy page you looked at are selected again when their tab opens.
--   Off: every time the Collections window opens, each tab starts fresh: first mount, first pet,
--        first toy page (Blizzard itself remembers them while you're logged in). The window opens
--        on the Overview tab (Panels.lua).
local _, ns = ...

-- Tabs not yet shown since the window last opened.
local fresh = { mounts = true, pets = true, toys = true }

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

local restoringToys
local function OnToysShown()
	local isFresh = TakeFresh("toys")
	local page
	if CollectorDB.rememberLast then
		page = CollectorDB.lastToyPage
	elseif isFresh then
		page = 1
	end
	if page and page ~= ToyBox.PagingFrame:GetCurrentPage() and not restoringToys then
		restoringToys = true
		local maxPages = ToyBox.PagingFrame.GetMaxPages and ToyBox.PagingFrame:GetMaxPages() or page
		ToyBox.PagingFrame:SetCurrentPage(math.min(page, maxPages))
		ToyBox_UpdateButtons()
		restoringToys = nil
	end
end

function ns.HookRemember()
	CollectionsJournal:HookScript("OnHide", function()
		fresh.mounts, fresh.pets, fresh.toys = true, true, true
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
	if ToyBox then
		hooksecurefunc("ToyBox_UpdateButtons", function()
			if ToyBox:IsShown() and not restoringToys then CollectorDB.lastToyPage = ToyBox.PagingFrame:GetCurrentPage() end
		end)
		ToyBox:HookScript("OnShow", OnToysShown)
	end
end
