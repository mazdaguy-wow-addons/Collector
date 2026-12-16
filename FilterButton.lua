-- Settings > "Hide the Filter buttons": the All / Collected / Missing buttons replace them. The search
-- box takes the free space, as Blizzard lays it out when the Filter button isn't there. The few
-- filters only that menu had are set to show everything, so nothing stays hidden out of reach.
local _, ns = ...

local function SavePoints(region)
	local points = {}
	for i = 1, region:GetNumPoints() do points[i] = { region:GetPoint(i) } end
	return { points = points, width = region:GetWidth() }
end

local function RestorePoints(region, saved)
	region:ClearAllPoints()
	for _, p in ipairs(saved.points) do region:SetPoint(unpack(p)) end
	region:SetWidth(saved.width)
end

local journals = {}  -- { dropdown, searchBox, saved, widen = function }

local function AddJournal(dropdown, searchBox, widen)
	if not (dropdown and searchBox) then return end
	journals[#journals + 1] = { dropdown = dropdown, searchBox = searchBox, saved = SavePoints(searchBox), widen = widen }
end

-- Show everything the hidden menus could have filtered out.
local function ShowEverything()
	-- Unusable mounts shown: the game's filter also hides the other faction's ("My faction" decides that)
	pcall(C_MountJournal.SetCollectedFilterSetting, LE_MOUNT_JOURNAL_FILTER_UNUSABLE, true)
	pcall(C_MountJournal.SetAllSourceFilters, true)
	pcall(C_MountJournal.SetAllTypeFilters, true)
	-- Not the pet type and source filters: Forever's Pets tab is the Classic one, which never offers
	-- them, and switching "all sources" on emptied the list (every Forever pet's source is "none").
	pcall(C_ToyBox.SetUnusableShown, true)
	pcall(C_ToyBox.SetAllSourceTypeFilters, true)
	pcall(C_ToyBox.SetAllExpansionTypeFilters, true)
	pcall(C_TransmogCollection.SetAllSourceTypeFilters, true)
end

local function WardrobeLayout()
	local w = WardrobeCollectionFrame
	if not w or not w.FilterButton then return end
	local hide = CollectorDB.hideFilterButtons
	w.FilterButton:SetShown(not hide)
	if hide and w.selectedCollectionTab == WARDROBE_TAB_ITEMS then
		w.SearchBox:ClearAllPoints()
		w.SearchBox:SetPoint("TOPRIGHT", -12, -35)
		w.SearchBox:SetWidth(150)  -- clear of the "Appearances Collected" count to its left (Counts.lua)
	end
	-- not hidden: Blizzard's own SetTab has just placed it
end

function ns.ApplyFilterButtons()
	local hide = CollectorDB.hideFilterButtons
	for _, j in ipairs(journals) do
		j.dropdown:SetShown(not hide)
		if hide then j.widen(j.searchBox) else RestorePoints(j.searchBox, j.saved) end
	end
	if WardrobeCollectionFrame and WardrobeCollectionFrame.selectedCollectionTab then
		if hide then
			WardrobeLayout()
		else
			WardrobeCollectionFrame:SetTab(WardrobeCollectionFrame.selectedCollectionTab)
		end
	end
	if hide then ShowEverything() end
end

function ns.HookFilterButtons()
	local function fillInset(inset)
		return function(box)
			box:ClearAllPoints()
			box:SetPoint("TOPLEFT", inset, "TOPLEFT", 15, -9)
			box:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -10, -9)
		end
	end
	if MountJournal then AddJournal(MountJournal.FilterDropdown, MountJournal.searchBox, fillInset(MountJournal.LeftInset)) end
	if PetJournal then AddJournal(PetJournal.FilterDropdown, PetJournal.searchBox, fillInset(PetJournal.LeftInset)) end
	if ToyBox then
		AddJournal(ToyBox.FilterDropdown, ToyBox.searchBox, function(box)
			box:ClearAllPoints()
			box:SetPoint("TOPRIGHT", ToyBox, "TOPRIGHT", -12, -35)
			box:SetWidth(210)
		end)
	end
	if WardrobeCollectionFrame and WardrobeCollectionFrame.SetTab then
		hooksecurefunc(WardrobeCollectionFrame, "SetTab", function()
			if CollectorDB.hideFilterButtons then WardrobeLayout() end
		end)
	end
	ns.ApplyFilterButtons()
end
