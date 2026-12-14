-- All / Collected / Missing: one click instead of the Filter menu's two checkboxes. Sits in the
-- Collections window's title bar and acts on the tab that's showing.
local _, ns = ...

local MODES = { "all", "collected", "missing" }
local MODE_TEXT = { all = ALL, collected = COLLECTED, missing = "Missing" }

-- Per tab: read and set Blizzard's two filters (collected shown, not collected shown).
local FILTERS = {
	[ns.TAB.mounts] = {
		get = function() return MountJournal_GetCollectedFilter(), MountJournal_GetNotCollectedFilter() end,
		set = function(collected, missing)
			MountJournal_SetCollectedFilter(collected)
			MountJournal_SetNotCollectedFilter(missing)
		end,
	},
	[ns.TAB.pets] = {
		get = function() return PetJournalFilterDropdown_GetCollectedFilter(), PetJournalFilterDropdown_GetNotCollectedFilter() end,
		set = function(collected, missing)
			PetJournalFilterDropdown_SetCollectedFilter(collected)
			PetJournalFilterDropdown_SetNotCollectedFilter(missing)
		end,
	},
	[ns.TAB.toys] = {
		-- Blizzard's list (your toys) isn't touched: "Missing" covers it with Collector's pages
		-- (redrawing Blizzard's from here would get using a toy blocked)
		get = function() return C_ToyBox.GetCollectedShown() and not ns.ToysMissingOnly(), C_ToyBox.GetUncollectedShown() end,
		set = function(collected, missing)
			C_ToyBox.SetUncollectedShown(missing)
			ns.SetToysMissingOnly(not collected)
		end,
	},
	[ns.TAB.appearances] = {
		get = function() return C_TransmogCollection.GetCollectedShown(), C_TransmogCollection.GetUncollectedShown() end,
		set = function(collected, missing)
			CollectorDB.uncollectedAppearances = missing
			C_TransmogCollection.SetCollectedShown(collected)
			C_TransmogCollection.SetUncollectedShown(missing)
		end,
	},
}

local function ModeOf(collected, missing)
	if not collected and not missing then return nil end  -- shows nothing: no button lit
	if collected and not missing then return "collected" end
	if missing and not collected then return "missing" end
	return "all"
end

-- Puts one tab's filters into a mode ("all", "collected" or "missing").
function ns.SetShowMode(tab, mode)
	local filter = FILTERS[tab]
	if not filter then return end
	filter.set(mode ~= "missing", mode ~= "collected")
end

local bar, buttons = nil, {}

local function CurrentTab()
	if not CollectionsJournal:IsShown() or ns.CollectorPanelShown() then return nil end
	return CollectionsJournal_GetTab(CollectionsJournal)
end

function ns.UpdateToggle()
	if not bar then return end
	local tab = CurrentTab()
	local filter = tab and FILTERS[tab]
	bar:SetShown(filter ~= nil)
	if not filter then return end
	local ok, collected, missing = pcall(filter.get)
	local mode = ok and ModeOf(collected, missing) or nil
	for _, m in ipairs(MODES) do
		local b = buttons[m]
		if m == mode then
			b:LockHighlight()
			b:GetFontString():SetTextColor(1, 1, 1)
		else
			b:UnlockHighlight()
			b:GetFontString():SetTextColor(1, 0.82, 0)
		end
	end
end

function ns.HookToggle()
	bar = CreateFrame("Frame", nil, CollectionsJournal)
	bar:SetSize(3 * 72, 20)
	bar:SetPoint("TOPRIGHT", CollectionsJournal, "TOPRIGHT", -28, -1)
	-- above the window's border art (NineSlice, level 500) and title (TitleContainer, 510)
	local title = CollectionsJournal.TitleContainer
	bar:SetFrameLevel(math.max(title and title:GetFrameLevel() or 510, CollectionsJournal:GetFrameLevel()) + 5)
	local previous
	for _, mode in ipairs(MODES) do
		local b = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
		b:SetSize(70, 20)
		b:SetText(MODE_TEXT[mode])
		b:SetPoint("LEFT", previous or bar, previous and "RIGHT" or "LEFT", previous and 2 or 0, 0)
		b:SetScript("OnClick", function()
			local tab = CurrentTab()
			if tab then
				ns.SetShowMode(tab, mode)
				PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
			end
			ns.UpdateToggle()
		end)
		buttons[mode] = b
		previous = b
	end
	bar:Hide()

	EventRegistry:RegisterCallback("CollectionsJournal.TabSet", ns.UpdateToggle, bar)
	CollectionsJournal:HookScript("OnShow", ns.UpdateToggle)
	-- the Filter menus change the same settings
	if MountJournal then hooksecurefunc("MountJournal_UpdateMountList", ns.UpdateToggle) end
	if PetJournal then hooksecurefunc("PetJournal_UpdatePetList", ns.UpdateToggle) end
	if ToyBox then hooksecurefunc("ToyBox_UpdatePages", ns.UpdateToggle) end
	local events = CreateFrame("Frame")
	events:RegisterEvent("TRANSMOG_COLLECTION_UPDATED")
	events:SetScript("OnEvent", ns.UpdateToggle)
end

-- Settings: the mode each tab starts in when the Collections window first loads.
function ns.ApplyDefaultView()
	local mode = CollectorDB.defaultView
	if mode == "remember" then return end
	for tab in pairs(FILTERS) do
		pcall(ns.SetShowMode, tab, mode)
	end
end
