-- Collector: adds what's missing to Forever's Account Collections window (Blizzard_Collections).
-- Only post-hooks (hooksecurefunc): Blizzard's own code keeps running untouched, so summoning,
-- toys and transmogrifying aren't tainted.
local addonName, ns = ...

local DEFAULTS = {
	uncollectedAppearances = true,  -- Forever hides them; we show them again unless turned off
	uncollectedJournals = true,     -- Mounts, Pets, Toys: lift Forever's "only collected" setting
	rememberLast = true,            -- reopen the last tab, mount and pet
	defaultView = "remember",       -- "remember", "all", "collected" or "missing" when the window loads
	tooltipLine = true,             -- "Collector Mount: Collected" on item tooltips
	alerts = true,                  -- popup for a new mount, pet or toy
	appearanceAlerts = false,       -- and for each new appearance
	hideFilterButtons = true,       -- All / Collected / Missing replace Blizzard's Filter buttons
	hideOtherFaction = true,        -- Mounts: leave out the other faction's (unless collected)
	searchSources = true,           -- the search boxes also match where things come from
	hideUnobtainable = true,        -- leave out what can't be obtained yet (unless collected)
	mountWishOnly = false,          -- Mounts "Wishlist" chip
	mountUsableOnly = false,        -- Mounts "Usable only" chip: hide other classes' mounts
	mountRiding = 0,                -- Mounts "40 | 60" chip: 0 both, 40 normal-speed mounts only, 60 fast ones only
	zoneAppearances = true,         -- Checklists tab lists appearance items too
	zoneMissingOnly = false,        -- Checklists tab lists only what's missing
	gridView = false,               -- Mounts and Pets as a grid of icons instead of a list
	versionCheck = true,            -- tell me when another player has a newer Collector
	slotBars = true,                -- Appearances: the progress bar under each slot button
	sortOrder = "az",               -- Mounts and Pets: az, za, recent or family (Sort.lua)
	sortGroup = "collected",        -- collected first, missing first, or mixed
}

-- Forever turns this on: the Mounts, Pets and Toys tabs then reset their filters to "collected only"
-- and hide their Filter button. They read it when Blizzard_Collections loads, so set it before that.
local ONLY_COLLECTED_CVAR = "onlyShowCollectedItemsInJournal"

local function Print(msg)
	print("|cff33ff99Collector|r: " .. msg)
end

---------------------------------------------------------------------------------------------------
-- Appearances: Forever forces "Not Collected" off every time the Filter menu is built.

local function ApplyAppearanceFilter()
	C_TransmogCollection.SetUncollectedShown(CollectorDB.uncollectedAppearances)
end

local function HookAppearances()
	local frame = WardrobeCollectionFrame
	if not frame or not frame.InitItemsFilterButtonSetupMenu then return end

	hooksecurefunc(frame, "InitItemsFilterButtonSetupMenu", function(_, _, rootDescription)
		ApplyAppearanceFilter()
		rootDescription:Insert(MenuUtil.CreateCheckbox(COLLECTED, C_TransmogCollection.GetCollectedShown, function()
			C_TransmogCollection.SetCollectedShown(not C_TransmogCollection.GetCollectedShown())
		end), 1)
		rootDescription:Insert(MenuUtil.CreateCheckbox(NOT_COLLECTED, C_TransmogCollection.GetUncollectedShown, function()
			CollectorDB.uncollectedAppearances = not C_TransmogCollection.GetUncollectedShown()
			ApplyAppearanceFilter()
		end), 2)
	end)
	frame:HookScript("OnShow", ApplyAppearanceFilter)

	-- Blizzard sorts by collected, usable, favourite... then the appearance's UI order, with no
	-- tie-breaker. Two thirds of Forever's appearances have UI order 0, so their order changed with
	-- every filter (All vs Collected). Same rules, plus the appearance ID last: a stable order.
	local items = frame.ItemsCollectionFrame
	if items and items.SortVisuals then
		hooksecurefunc(items, "SortVisuals", function(self)
			if self.filteredVisualsList then
				if ns.ExtendAppearanceSearch then ns.Try(ns.ExtendAppearanceSearch, self) end
				if ns.AddHiddenLooks then ns.Try(ns.AddHiddenLooks, self) end
				if ns.FilterArmorType then ns.FilterArmorType(self.filteredVisualsList, self:GetActiveCategory()) end
				if not (ns.SortAppearances and ns.SortAppearances(self.filteredVisualsList, self.activeCategory, self.transmogLocation)) then
					table.sort(self.filteredVisualsList, ns.CompareAppearance)
				end
			end
		end)
	end

	if ns.HookAppearanceSort then ns.HookAppearanceSort() end
	if ns.HookAppearanceSearch then ns.HookAppearanceSearch() end
	if ns.HookAppearanceWishlist then ns.HookAppearanceWishlist() end
	if ns.HookHiddenLooks then ns.HookHiddenLooks() end

	hooksecurefunc(frame, "SetAppearanceTooltip", function(self, _, sources, primarySourceID)
		if not (sources and #sources > 0 and GameTooltip:GetOwner()) then return end
		-- the source Blizzard titled the tooltip with (CollectionWardrobeUtil.SetAppearanceTooltip)
		local U = CollectionWardrobeUtil
		local index = U and U.GetDefaultSourceIndex and select(2, pcall(U.GetDefaultSourceIndex, sources, primarySourceID))
		ns.Try(ns.FinishAppearanceTooltip, sources, type(index) == "number" and index or 1)
	end)
end

local function QualityColor(quality)
	local data = ColorManager and ColorManager.GetColorDataForItemQuality and ColorManager.GetColorDataForItemQuality(quality)
	return data and data.color or WHITE_FONT_COLOR
end

-- A source the game has no name for: Collector's own (Data.lua itemNames), and its quality color.
local function OwnName(source)
	local own = source.itemID and ns.itemNames and ns.itemNames[source.itemID]
	if own then return own[1], QualityColor(own[2]) end
end

-- After Blizzard's appearance tooltip (sources: the look's items, as it sorted them):
--   names the items the game can't (the title and its "Retrieving item information" lines),
--   lists the other items with the same look when it's collected (Blizzard lists them only while
--   it isn't), and adds where the item comes from.
function ns.FinishAppearanceTooltip(sources, headerIndex)
	local header = sources[headerIndex or 1]
	if not header then return end
	local nameless = {}
	for _, source in ipairs(sources) do
		if not source.name or source.name == "" then nameless[#nameless + 1] = source end
	end
	if #nameless > 0 then
		local title = GameTooltipTextLeft1
		if title and title:GetText() == RETRIEVING_ITEM_INFO and (not header.name or header.name == "") then
			local name, color = OwnName(header)
			if name then
				title:SetText(name)
				title:SetTextColor(color:GetRGB())
			end
		end
		-- Blizzard's list of the other items (uncollected looks): its nameless lines, in order
		local n = 1
		local pattern = RETRIEVING_ITEM_INFO:gsub("%p", "%%%0")
		for i = 2, GameTooltip:NumLines() do
			local line = _G["GameTooltipTextLeft" .. i]
			local text = line and line:GetText()
			if text and text:find(RETRIEVING_ITEM_INFO, 1, true) then
				local source = nameless[n]
				n = n + 1
				local name, color
				if source then name, color = OwnName(source) end
				if name then
					line:SetText((text:gsub(pattern, (name:gsub("%%", "%%%%")))))
					line:SetTextColor(color:GetRGB())
				end
			end
		end
	end
	-- the other items with this look: all of them for a collected look (the game lists none); for
	-- a missing one, those the game's own list leaves out
	local shown = {}
	if not header.isCollected then
		for _, source in ipairs(sources) do shown[source.itemID or 0] = true end
	end
	local others = {}
	for _, other in ipairs(ns.OtherSources and header.visualID and ns.OtherSources(header) or {}) do
		if not shown[other.itemID] then others[#others + 1] = other end
	end
	if #others > 0 then
		if header.isCollected or #sources < 2 then
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(WARDROBE_OTHER_ITEMS or "Other items using this appearance:", NORMAL_FONT_COLOR:GetRGB())
		end
		for _, other in ipairs(others) do
			local r, g, b = QualityColor(other.quality):GetRGB()
			GameTooltip:AddLine("   " .. other.name .. (other.collected and " |cff20ff20(" .. COLLECTED .. ")|r" or ""), r, g, b)
		end
	end
	if header.itemID then ns.AddSourceLinesToTooltip(GameTooltip, { header.itemID }) end
	GameTooltip:Show()
end

---------------------------------------------------------------------------------------------------
-- Mounts: the Source line on the right is empty on Forever.

function ns.RefreshMountList()
	if MountJournal and MountJournal:IsShown() then MountJournal_UpdateMountList() end
end

local function HookMounts()
	hooksecurefunc("MountJournal_UpdateMountDisplay", function()
		local mountID = MountJournal and MountJournal.selectedMountID
		if not mountID then return end
		local _, _, sourceText = C_MountJournal.GetMountInfoExtraByID(mountID)
		if sourceText and sourceText ~= "" then return end
		local text = ns.SourceText(ns.mountItems[mountID] or {}, ns.mountNotes[mountID])
		if text then
			MountJournal.MountDisplay.InfoButton.Source:SetText(text)
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Pets: the pet card's tooltip has an empty source.

-- Forever's Pets tab is the Classic pet journal: its Filter menu shows only Collected and Not
-- Collected, but the game also keeps pet family and source filters it never shows. A Collector
-- build of 2026-12-14 changed those, the change came back at every login, and the list stayed
-- empty until the Filter menu's reset (X). So the first time Pets opens each session, Collector
-- does what the X does, restoring the hidden filters to the game's defaults, and keeps your
-- Collected / Not Collected choice.
-- The game doesn't reliably keep the pet Collected / Not Collected filters between sessions (they
-- came back both off, listing nothing). So Collector keeps the Pets choice itself (CollectorDB.petMode:
-- all / collected / missing) and puts it back the first time Pets opens each session, unless
-- Settings > "Start each tab showing" names a fixed mode. Both off is never kept: that's All.
local petFiltersReset
local function SavePetMode()
	if not petFiltersReset then return end  -- the login state isn't a choice
	local collected = PetJournalFilterDropdown_GetCollectedFilter()
	local missing = PetJournalFilterDropdown_GetNotCollectedFilter()
	if collected and missing then CollectorDB.petMode = "all"
	elseif collected then CollectorDB.petMode = "collected"
	elseif missing then CollectorDB.petMode = "missing" end
end

local function ResetHiddenPetFilters()
	local collected, missing
	if not petFiltersReset then
		local mode = CollectorDB.defaultView ~= "remember" and CollectorDB.defaultView or CollectorDB.petMode or "all"
		collected, missing = mode ~= "missing", mode ~= "collected"
		C_PetJournal.SetDefaultFilters()
		if ns.ApplyPetFamily then pcall(ns.ApplyPetFamily) end
	else
		collected = PetJournalFilterDropdown_GetCollectedFilter()
		missing = PetJournalFilterDropdown_GetNotCollectedFilter()
		if collected or missing then return end
		collected, missing = true, true
	end
	petFiltersReset = true
	PetJournalFilterDropdown_SetCollectedFilter(collected)
	PetJournalFilterDropdown_SetNotCollectedFilter(missing)
	PetJournal_UpdatePetList()
	PetJournal_FindPetCardIndex()
	PetJournal_UpdatePetCard(PetJournalPetCard)
	SavePetMode()
end

--@debug@
-- Developer commands: the packager comments these blocks out of release builds.
-- /collector pets: what the game lists, and how many hidden filters are off.
function ns.PetDiagnostic()
	local listed, owned = C_PetJournal.GetNumPets()
	local typesOff, sourcesOff = 0, 0
	for i = 1, C_PetJournal.GetNumPetTypes() do
		if not C_PetJournal.IsPetTypeChecked(i) then typesOff = typesOff + 1 end
	end
	for i = 1, C_PetJournal.GetNumPetSources() do
		if not C_PetJournal.IsPetSourceChecked(i) then sourcesOff = sourcesOff + 1 end
	end
	print(("|cff33ff99Collector|r pets listed %d, owned %d; Collected %s, Not Collected %s; families off %d of %d, sources off %d of %d; game defaults %s"):format(
		listed or 0, owned or 0, tostring(PetJournalFilterDropdown_GetCollectedFilter()), tostring(PetJournalFilterDropdown_GetNotCollectedFilter()),
		typesOff, C_PetJournal.GetNumPetTypes(), sourcesOff, C_PetJournal.GetNumPetSources(), tostring(C_PetJournal.IsUsingDefaultFilters())))
end
--@end-debug@

local function HookPets()
	if PetJournal then
		PetJournal:HookScript("OnShow", function() pcall(ResetHiddenPetFilters) end)
		hooksecurefunc("PetJournalFilterDropdown_SetCollectedFilter", SavePetMode)
		hooksecurefunc("PetJournalFilterDropdown_SetNotCollectedFilter", SavePetMode)
	end
	hooksecurefunc("PetJournal_UpdatePetCard", function(card)
		local info = card and card.PetInfo
		local speciesID = card and card.speciesID
		if not speciesID and card and card.petID then
			speciesID = C_PetJournal.GetPetInfoByPetID(card.petID)
		end
		ns.RememberPet(speciesID)
		if not info or (info.sourceText and info.sourceText ~= "") then return end
		info.sourceText = speciesID and ns.SourceText(ns.petItems[speciesID] or {}, ns.NotesOf("pets", speciesID)) or info.sourceText
	end)
end

---------------------------------------------------------------------------------------------------
-- Toys: add the sources under the toy's tooltip.

local function HookToys()
	hooksecurefunc("ToySpellButton_OnEnter", function(button)
		if button.itemID and GameTooltip:GetOwner() == button and ns.AddSourceLinesToTooltip(GameTooltip, { button.itemID }) then
			GameTooltip:Show()
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Filter menus: Blizzard's offer filters Forever has no data for. Every Forever mount is of a
-- Forever-only mount type and every mount and toy has source type "none", so the Type, Sources and
-- Expansion filters never match. Keep only the ones that work, and switch the dead ones all on so
-- one unticked earlier can't keep hiding things.

local function Checkbox(root, text, get, set)
	root:CreateCheckbox(text, get, function() set(not get()) end)
end

local function HookMountFilters()
	local dropdown = MountJournal and MountJournal.FilterDropdown
	if not dropdown then return end
	C_MountJournal.SetAllTypeFilters(true)
	C_MountJournal.SetAllSourceFilters(true)
	dropdown:SetupMenu(function(_, root)
		root:SetTag("MENU_MOUNT_COLLECTION_FILTER")
		Checkbox(root, COLLECTED, MountJournal_GetCollectedFilter, MountJournal_SetCollectedFilter)
		Checkbox(root, NOT_COLLECTED, MountJournal_GetNotCollectedFilter, MountJournal_SetNotCollectedFilter)
		Checkbox(root, MOUNT_JOURNAL_FILTER_UNUSABLE, MountJournal_GetUnusableFilter, MountJournal_SetUnusableFilter)
	end)
end

-- The Toy Box keeps Blizzard's own Filter menu (Collected, Not Collected): a menu of Collector's
-- would redraw the toy grid from Collector's code, and using a toy would then be blocked.
local function HookToyFilters()
	C_ToyBox.SetAllSourceTypeFilters(true)
	C_ToyBox.SetAllExpansionTypeFilters(true)
	-- refreshing Collector's uncollected toys after a change there
	if ToyBox and ToyBox.FilterDropdown and ns.RefreshToys then
		hooksecurefunc(C_ToyBox, "SetUncollectedShown", function() ns.RefreshToys() end)
	end
end

---------------------------------------------------------------------------------------------------

local function Safely(name, hook)
	local ok, err = pcall(hook)
	if not ok then
		Print(format("couldn't add to the %s tab: %s", name, tostring(err)))
	end
end

local function OnCollectionsLoaded()
	Safely("Mounts", HookMounts)
	Safely("Pets", HookPets)
	Safely("Toys", HookToys)
	Safely("Appearances", HookAppearances)
	Safely("Mounts filter", HookMountFilters)
	Safely("Toys filter", HookToyFilters)
	Safely("Toys grid", ns.HookToyGrid)
	Safely("counts", ns.HookCounts)
	Safely("Overview and Settings tabs", ns.HookPanels)
	Safely("All/Collected/Missing buttons", ns.HookToggle)
	Safely("remembering the last item", ns.HookRemember)
	Safely("hiding the Filter buttons", ns.HookFilterButtons)
	Safely("the filter chips", ns.HookChips)
	Safely("search by source", ns.HookSearch)
	Safely("journal-hidden mounts", ns.HookJournalHidden)
	Safely("the wishlist", ns.HookWishlist)
	Safely("grid view", ns.HookGrid)
	Safely("collection dates", ns.HookCollectedDates)
	Safely("appearance slot counts", ns.HookSlotCounts)
	Safely("armor type menu", ns.HookArmorType)
	Safely("default view", ns.ApplyDefaultView)
end

function ns.ApplyJournalSetting()
	local wanted = CollectorDB.uncollectedJournals and "0" or "1"
	if C_CVar.GetCVar(ONLY_COLLECTED_CVAR) ~= wanted then
		pcall(C_CVar.SetCVar, ONLY_COLLECTED_CVAR, wanted)
	end
end

--@debug@
-- Developer commands: the packager comments these blocks out of release builds.
local function Count(list, predicate)
	local n = 0
	for key, value in pairs(list) do
		if predicate(key, value) then n = n + 1 end
	end
	return n
end

-- What the game itself reports, and how much of it Collector knows sources for.
local function Status()
	Print(format("Only show collected (Forever's setting for Mounts, Pets, Toys): %s.",
		C_CVar.GetCVarBool(ONLY_COLLECTED_CVAR) and "on" or "off"))
	local mountIDs = C_MountJournal.GetMountIDs()
	local mountsOwned = 0
	for _, id in ipairs(mountIDs) do
		if select(11, C_MountJournal.GetMountInfoByID(id)) then mountsOwned = mountsOwned + 1 end
	end
	Print(format("Mounts: %d in the game, %d collected, %d listed with the window's current filters.",
		#mountIDs, mountsOwned, C_MountJournal.GetNumDisplayedMounts()))

	local petsListed, petsOwned = C_PetJournal.GetNumPets()
	Print(format("Pets: %d listed with the current filters, %d collected.", petsListed, petsOwned))

	Print(format("Toys: %d in the game, %d listed with the current filters, %d of them collected.",
		C_ToyBox.GetNumToys(), C_ToyBox.GetNumTotalDisplayedToys(), C_ToyBox.GetNumLearnedDisplayedToys()))

	local total, owned = 0, 0
	for _, category in pairs(Enum.TransmogCollectionType) do
		local ok, name = pcall(C_TransmogCollection.GetCategoryInfo, category)
		if ok and name then
			total = total + (C_TransmogCollection.GetCategoryTotal(category) or 0)
			owned = owned + (C_TransmogCollection.GetCategoryCollectedCount(category) or 0)
		end
	end
	Print(format("Appearances: %d in the game, %d collected. Not Collected is %s.", total, owned,
		C_TransmogCollection.GetUncollectedShown() and "shown" or "hidden"))

	local known = function(_, items)
		for _, item in ipairs(items) do
			if ns.sources[item] then return true end
		end
	end
	Print(format("Sources known for %d mounts, %d pets, %d appearance items.",
		Count(ns.mountItems, known), Count(ns.petItems, known), Count(ns.sources, function() return true end)))
end

-- Which toy filters let uncollected toys through: tries each combination, then puts yours back.
local function ToyCheck()
	local uncollected, unusable = C_ToyBox.GetUncollectedShown(), C_ToyBox.GetUnusableShown()
	Print(format("Toys: Not Collected %s, Usable Only %s. %d in the game, %d listed.",
		uncollected and "on" or "off", unusable and "off" or "on", C_ToyBox.GetNumToys(), C_ToyBox.GetNumFilteredToys()))
	C_ToyBox.SetCollectedShown(true)
	C_ToyBox.SetAllSourceTypeFilters(true)
	C_ToyBox.SetAllExpansionTypeFilters(true)
	C_ToyBox.SetFilterString("")
	for _, combo in ipairs({ { true, false }, { true, true } }) do
		C_ToyBox.SetUncollectedShown(combo[1])
		C_ToyBox.SetUnusableShown(combo[2])
		C_ToyBox.ForceToyRefilter()
		Print(format("  with Not Collected on and Usable Only %s: %d listed.", combo[2] and "off" or "on", C_ToyBox.GetNumFilteredToys()))
	end
	local hidden = {}
	for _, itemID in ipairs(ns.toys) do
		local id = C_ToyBox.GetToyInfo(itemID)
		if not PlayerHasToy(itemID) then
			hidden[#hidden + 1] = format("%d%s", itemID, id and "" or " (unknown to the toy box)")
		end
	end
	Print("  uncollected toy items: " .. (#hidden > 0 and table.concat(hidden, ", ") or "none"))
	C_ToyBox.SetUncollectedShown(uncollected)
	C_ToyBox.SetUnusableShown(unusable)
	C_ToyBox.ForceToyRefilter()
end
--@end-debug@

-- Developer commands ([word] = function(rest)), filled only in dev builds: the packager comments
-- out the @debug@ blocks, so a release has none of them.
local devCommands = {}
--@debug@
devCommands.alert = function() ns.TestAlert() end
devCommands.probe = function(rest) ns.Probe(rest:match("^(%a+)")) end
devCommands.wardrobe = function(rest) ns.WardrobeCheck(rest:match("^(%d+)")) end
devCommands.names = function() ns.HarvestNames() end
devCommands.slots = function(rest)
	if WardrobeCollectionFrame then ns.SlotDiagnostic(rest) else Print("open the Appearances tab once first.") end
end
devCommands.pets = function()
	if PetJournal then ns.PetDiagnostic() else Print("open the Collections window once first.") end
end
devCommands.toys = function()
	local ok, err = pcall(ToyCheck)
	if not ok then Print("toy check stopped: " .. tostring(err)) end
end
devCommands.status = function()
	local ok, err = pcall(Status)
	if not ok then Print("status stopped: " .. tostring(err)) end
end
-- how long the heavy work takes, in milliseconds (a frame is about 16 at 60 fps)
devCommands.timing = function()
	local function Time(label, f, ...)
		local start = debugprofilestop()
		local ok, err = pcall(f, ...)
		Print(format("%s: %.1f ms%s", label, debugprofilestop() - start, ok and "" or (" (error: " .. tostring(err) .. ")")))
	end
	Time("catch-up, mounts/pets/toys", ns.CatchUpCollected, { "mounts", "pets", "toys" })
	Time("catch-up, appearances", ns.CatchUpCollected, { "appearances" })
	Time("checklists, building all modes", ns.RebuildChecklists)
	UpdateAddOnMemoryUsage()
	local total = (GetAddOnMemoryUsage("Collector") or 0) / 1024
	Time("freeing unused memory (every addon's)", collectgarbage, "collect")
	UpdateAddOnMemoryUsage()
	local kept = (GetAddOnMemoryUsage("Collector") or 0) / 1024
	Print(format("Collector memory: %.1f MB in use (%.1f MB before freeing what it no longer used)", kept, total))
end
--@end-debug@

SLASH_COLLECTOR1 = "/collector"
SlashCmdList.COLLECTOR = function(msg)
	msg = strtrim(msg or ""):lower()
	local word, rest = msg:match("^(%S*)%s*(.-)$")
	if msg == "appearances on" or msg == "appearances off" then
		CollectorDB.uncollectedAppearances = msg == "appearances on"
		ApplyAppearanceFilter()
		Print("uncollected appearances " .. (CollectorDB.uncollectedAppearances and "shown." or "hidden."))
	elseif msg == "journals on" or msg == "journals off" then
		CollectorDB.uncollectedJournals = msg == "journals on"
		ns.ApplyJournalSetting()
		Print("uncollected mounts, pets and toys " .. (CollectorDB.uncollectedJournals and "shown" or "hidden") .. " after a /reload.")
	elseif devCommands[word] then
		devCommands[word](rest)
	elseif msg == "" and devCommands.status then
		devCommands.status("")
	elseif msg == "" or msg == "settings" then
		-- the Settings tab of the Collections window. Not loading the window's code from here: the
		-- Toy Box would set itself up from Collector's code, and using a toy would then be blocked.
		if InCombatLockdown() then
			Print("the Collections window can't open during combat.")
		elseif CollectionsJournal and ns.ShowPanel then
			ns.ShowPanel("settings")
		else
			Print("open the Collections window (Shift-P) once, then /collector opens its Settings tab.")
		end
	else
		Print("/collector  opens Collector's settings")
		Print("/collector appearances on|off  shows or hides uncollected appearances")
		Print("/collector journals on|off  shows or hides uncollected mounts, pets and toys (after a /reload)")
		if next(devCommands) then
			local words = {}
			for name in pairs(devCommands) do words[#words + 1] = name end
			table.sort(words)
			Print("dev build: /collector " .. table.concat(words, "|"))
		end
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, _, name)
	if name == addonName then
		CollectorDB = CollectorDB or {}
		for key, value in pairs(DEFAULTS) do
			if CollectorDB[key] == nil then CollectorDB[key] = value end
		end
		ns.ApplyJournalSetting()
		Safely("item tooltips", ns.HookTooltips)
		if C_AddOns.IsAddOnLoaded("Blizzard_Collections") then
			OnCollectionsLoaded()
			self:UnregisterEvent("ADDON_LOADED")
		end
	elseif name == "Blizzard_Collections" then
		OnCollectionsLoaded()
		self:UnregisterEvent("ADDON_LOADED")
	end
end)
