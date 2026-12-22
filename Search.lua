-- The Mounts and Pets lists, as Collector filters them on top of Blizzard's own filters:
--   search by name or by source (Settings > "Search sources too"): "vendor", "Stormwind",
--     "Bloodlord Mandokir", "Tailoring"... Blizzard's search only knows names, so with this on the
--     game's own search is left empty and Collector does the matching.
--   the other faction's mounts (Settings / "My faction" chip)
--   only wishlisted mounts ("Wishlist" chip)
--   unobtainable entries you haven't collected (Settings > "Hide unobtainable")
-- The rows keep Blizzard's indexes, so selecting, summoning and dragging work as before.
-- Mounts the journal leaves out until learned (Data.lua journalHidden: the Gray Warden Saber) are
-- added at the end while missing, when they can be had now: see "Journal-hidden mounts" below. So
-- are the other faction's mounts the journal leaves out (Data.lua journalFaction), with "My faction" off.
local _, ns = ...

local queries = { mounts = "", pets = "" }

-- The chips (Chips.lua), all Collector's own: Blizzard's Unusable filter is left showing everything,
-- since it also hides the other faction's mounts and "My faction" alone decides that.
--   "Usable only": other classes' mounts out (Data.lua mountClass: Felsteed, Warhorse...).
--   40 | 60: only normal-speed mounts (40, Apprentice Riding) or only fast ones (60, Journeyman),
--   owned or not (Data.lua mountRiding, from the mount's type; 0 = it scales, so it's in both).
--   Class mounts go by their speed: Felsteed and Warhorse 40, Dreadsteed and Charger 60.
local function MountFilteredOut(mountID, myClass)
	if CollectorDB.mountUsableOnly then
		local class = ns.mountClass and ns.mountClass[mountID]
		if class and class ~= myClass then return true end
	end
	local riding = CollectorDB.mountRiding or 0
	local speed = ns.mountRiding and ns.mountRiding[mountID]
	if riding > 0 and speed and speed > 0 and speed ~= riding then return true end
	return false
end
ns.MountFilteredOut = MountFilteredOut

local function MyClass() return select(2, UnitClass("player")) end

---------------------------------------------------------------------------------------------------
-- Mounts

function ns.FilterMountList()
	local kept, dropped = {}, false
	local query, wishOnly = queries.mounts, CollectorDB.mountWishOnly
	local myClass = MyClass()
	for index = 1, C_MountJournal.GetNumDisplayedMounts() do
		local name, _, _, _, _, _, isFavorite, isFactionSpecific, faction, _, isCollected, mountID = C_MountJournal.GetDisplayedMountInfo(index)
		local keep = true
		if CollectorDB.hideOtherFaction and not isCollected and ns.IsOtherFactionMount(isFactionSpecific, faction) then
			keep = false
		elseif wishOnly and not ns.IsWished("mounts", mountID) then
			keep = false
		elseif MountFilteredOut(mountID, myClass) then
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
	local added = ns.AddJournalHidden(kept, query, wishOnly)
	if ns.SortEntries("mounts", kept) or dropped or added then
		local provider = CreateDataProvider()
		for _, e in ipairs(kept) do provider:Insert({ index = e.index, mountID = e.id, hidden = e.hidden }) end
		MountJournal.ScrollBox:SetDataProvider(provider, ScrollBoxConstants.RetainScrollPosition)
	end
end

---------------------------------------------------------------------------------------------------
-- Journal-hidden mounts. Forever flags some mounts "leave out of the Mount Journal until learned",
-- so a missing one never shows, even once a vendor sells it. Collector adds a row for each one you
-- can get now in released content (ns.ObtainableNow: not Zul'Gurub's, not "no known source") and
-- don't have, when the list shows missing mounts. Forever's flag doesn't decide; what's out does.
-- Blizzard's row code reads its mount by list index, and these have none: each row borrows the
-- index of a missing mount that is listed (so Blizzard draws a greyed, unclickable row), then
-- Collector redraws it as the hidden mount and makes a click select it by mountID.

local function SearchText(query)
	if query ~= "" then return query end
	return MountJournal.searchBox and ns.NormalizeQuery(MountJournal.searchBox:GetText()) or ""
end

-- The first listed mount the player doesn't have: what the hidden rows borrow.
local function BorrowedIndex()
	for index = 1, C_MountJournal.GetNumDisplayedMounts() do
		if not select(11, C_MountJournal.GetDisplayedMountInfo(index)) then return index end
	end
end

-- Journal-hidden mounts in the game that the player doesn't have (for the lists and the totals).
-- otherFaction: the other faction's, which "My faction" hides.
local function AddMissing(out, seen, mountID, factionOnly)
	if seen[mountID] then return end
	local name, _, _, _, _, _, _, isFactionSpecific, faction, hideOnChar, isCollected = C_MountJournal.GetMountInfoByID(mountID)
	local otherFaction = ns.IsOtherFactionMount(isFactionSpecific, faction) or (factionOnly and hideOnChar == true)
	-- Your own faction's mounts with flag 0x4 are in the journal already
	if factionOnly and not otherFaction then return end
	if name and not isCollected and ns.ObtainableNow("mounts", mountID) then
		seen[mountID] = true
		out[#out + 1] = { id = mountID, name = name, isFactionSpecific = isFactionSpecific, faction = faction, otherFaction = otherFaction }
	end
end

function ns.JournalHiddenMissing()
	local out, seen = {}, {}
	for _, mountID in ipairs(ns.journalHidden or {}) do AddMissing(out, seen, mountID, false) end
	-- The journal leaves the other faction's flag-0x4 mounts out (the Venomhide Ravasaur for the Alliance)
	for _, mountID in ipairs(ns.journalFaction or {}) do AddMissing(out, seen, mountID, true) end
	return out
end

function ns.AddJournalHidden(kept, query, wishOnly)
	if not C_MountJournal.GetCollectedFilterSetting(LE_MOUNT_JOURNAL_FILTER_NOT_COLLECTED) then return false end
	local borrowed = BorrowedIndex()
	if not borrowed then return false end
	local text, added, myClass = SearchText(query), false, MyClass()
	for _, m in ipairs(ns.JournalHiddenMissing()) do
		local keep = not (CollectorDB.hideOtherFaction and m.otherFaction)
			and not MountFilteredOut(m.id, myClass)
			and not (wishOnly and not ns.IsWished("mounts", m.id))
			and ns.MatchesSearch(text, m.name, "mounts", m.id)
		if keep then
			kept[#kept + 1] = { index = borrowed, id = m.id, name = m.name, collected = false, favorite = false, hidden = true }
			added = true
		end
	end
	return added
end

-- Blizzard's MOUNT_FACTION_TEXTURES is local to its file
local FACTION_ICONS = { [0] = "MountJournalIcons-Horde", [1] = "MountJournalIcons-Alliance" }

-- Redraws a row that borrowed an index as its hidden mount, after Blizzard drew it.
local function DrawHiddenRow(button, elementData)
	button.collectorHidden = elementData and elementData.hidden and elementData.mountID or nil
	if not button.collectorHidden then return end
	local mountID = elementData.mountID
	local name, spellID, icon, _, _, _, _, isFactionSpecific, faction = C_MountJournal.GetMountInfoByID(mountID)
	button.name:SetText(name)
	button.icon:SetTexture(icon)
	button.icon:SetDesaturated(true)
	button.icon:SetAlpha(0.25)
	button.name:SetFontObject("GameFontDisable")
	if button.new then button.new:Hide() end
	if button.newGlow then button.newGlow:Hide() end
	if button.SteadyFlightLabel then button.SteadyFlightLabel:Hide() end
	button.spellID, button.mountID, button.active = spellID, mountID, false
	button.DragButton:SetEnabled(false)
	button.DragButton.ActiveTexture:Hide()
	button.favorite:Hide()
	if isFactionSpecific and FACTION_ICONS[faction] then
		button.factionIcon:SetAtlas(FACTION_ICONS[faction], true)
		button.factionIcon:Show()
	else
		button.factionIcon:Hide()
	end
	button.selected = MountJournal.selectedMountID == mountID
	button.selectedTexture:SetShown(button.selected)
	if not button.collectorHiddenHooked then
		button.collectorHiddenHooked = true
		-- Blizzard's click would select the borrowed mount and scroll the list to it. Selecting the right
		-- one just before makes Blizzard's click see it's already selected, and do nothing.
		button:HookScript("PreClick", function(self, mouse)
			if self.collectorHidden and mouse == "LeftButton" and not IsModifiedClick("CHATLINK") then
				MountJournal_SelectByMountID(self.collectorHidden)
			end
		end)
	end
	if button.showingTooltip then MountJournalMountButton_UpdateTooltip(button) end
end

function ns.HookJournalHidden()
	if MountJournal and MountJournal_InitMountButton then
		hooksecurefunc("MountJournal_InitMountButton", function(button, elementData) ns.Try(DrawHiddenRow, button, elementData) end)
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

-- Filtering works in combat: the list rows aren't protected. One thing on the Mounts tab is: opening
-- it, Blizzard shows or hides its "Summon Random" button right after filling the list, and since
-- Collector filled that list before, the call counts as Collector's and gets blocked in combat
-- (ADDON_ACTION_BLOCKED, Frame:SetShown). Forever never shows that button, so the call changes
-- nothing: it's left out in combat and made when combat ends.
local function GuardSummonRandom()
	local frame = MountJournal.SummonRandomFavoriteSpellFrame
	local update = frame and frame.UpdateVisibility
	if not update then return end
	frame.UpdateVisibility = function(self)
		if ns.AfterCombat("summonRandom", function() update(self) end) then return end
		update(self)
	end
end

function ns.HookSearch()
	if MountJournal then
		GuardSummonRandom()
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
