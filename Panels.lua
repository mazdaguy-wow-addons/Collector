-- Collector's own tabs in the Collections window: Overview (above Mounts), then Blizzard's tabs, then
-- the extra panels other files register (Zones, Wishlist, Statistics), then Settings at the bottom. They are Collector's frames: Blizzard's tab list and tab code stay untouched, so the
-- window's own tabs (and using toys from it) aren't tainted.
local addonName, ns = ...

local panels, tabs = {}, {}
local shownPanel  -- a panel key ("overview", "zones", "settings"...) or nil
local titles = { overview = "Collector", settings = "Collector Settings" }
local extras = {}  -- registered panels, in tab order: { key, icon, tooltip, build }

-- Registers a panel with its own tab, below Blizzard's tabs. build(panel) fills panel.inset.
function ns.RegisterPanel(key, icon, tooltip, title, build)
	extras[#extras + 1] = { key = key, icon = icon, tooltip = tooltip, build = build }
	titles[key] = title
end

function ns.CollectorPanelShown()
	return shownPanel ~= nil
end

local BLIZZARD_PANELS = { "MountJournal", "PetJournal", "ToyBox", "HeirloomsJournal", "WardrobeCollectionFrame", "WarbandSceneJournal" }

local function UncheckBlizzardTabs()
	for _, tab in ipairs(CollectionsJournal.TabContainer.Tabs) do
		tab:SetChecked(false)
	end
end

local ShowPanel
function ShowPanel(name)
	if InCombatLockdown() then
		UIErrorsFrame:AddMessage("Collector: can't switch tabs in combat.", 1, 0.1, 0.1)
		return
	end
	shownPanel = name
	for _, frameName in ipairs(BLIZZARD_PANELS) do
		local frame = _G[frameName]
		if frame then frame:Hide() end
	end
	UncheckBlizzardTabs()
	for key, panel in pairs(panels) do
		panel:SetShown(key == name)
		tabs[key]:SetChecked(key == name)
	end
	CollectionsJournal:SetTitle(titles[name] or "Collector")
	CollectionsJournal:SetPortraitToAsset("Interface\\Icons\\INV_Misc_Bag_10_Blue")
	CollectorDB.lastPanel = name
	ns.UpdateToggle()
end

function ns.ShowPanel(name)
	if not CollectionsJournal:IsShown() then ShowUIPanel(CollectionsJournal) end
	ShowPanel(name)
end

-- Blizzard showed one of its tabs (a click, or the window opening): put ours away.
local function OnBlizzardTab()
	shownPanel = nil
	for key, panel in pairs(panels) do
		panel:Hide()
		tabs[key]:SetChecked(false)
	end
end

-- Opens a Blizzard tab (by ID) from one of Collector's panels.
function ns.OpenTab(tabID)
	if InCombatLockdown() then
		UIErrorsFrame:AddMessage("Collector: can't switch tabs in combat.", 1, 0.1, 0.1)
		return
	end
	CollectionsJournal_SetTab(CollectionsJournal, tabID)
end

local function CreateTab(key, icon, tooltip)
	local tab = CreateFrame("Frame", nil, CollectionsJournal.TabContainer, "LargeSideTabButtonTemplate")
	tab.Icon:SetTexture(icon)
	tab:SetFillToInterior(true)
	tab.tooltipText = tooltip
	tab:SetCustomOnMouseUpHandler(function(_, button, upInside)
		if button == "LeftButton" and upInside then ShowPanel(key) end
	end)
	tab:SetChecked(false)
	tabs[key] = tab
	return tab
end

-- Overview above the first shown Blizzard tab, Settings a little below the last.
local function LayoutTabs()
	local first, last
	for _, tab in ipairs(CollectionsJournal.TabContainer.Tabs) do
		if tab:IsShown() then
			first = first or tab
			last = tab
		end
	end
	if not first then return end
	local container = CollectionsJournal.TabContainer
	tabs.overview:ClearAllPoints()
	tabs.overview:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -60)
	first:ClearAllPoints()
	first:SetPoint("TOPLEFT", tabs.overview, "BOTTOMLEFT", 0, -2)
	for i, extra in ipairs(extras) do
		local tab = tabs[extra.key]
		tab:ClearAllPoints()
		tab:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, i == 1 and -16 or -2)
		last = tab
	end
	tabs.settings:ClearAllPoints()
	tabs.settings:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -16)
end

local CreatePanel
function CreatePanel(key)
	local panel = CreateFrame("Frame", nil, CollectionsJournal)
	panel:SetAllPoints(CollectionsJournal)
	panel:Hide()
	local inset = CreateFrame("Frame", nil, panel, "InsetFrameTemplate")
	inset:SetPoint("TOPLEFT", 4, -60)
	inset:SetPoint("BOTTOMRIGHT", -6, 26)
	panel.inset = inset
	panels[key] = panel
	return panel
end
ns.CreatePanel = CreatePanel

---------------------------------------------------------------------------------------------------
-- Overview

local boxes = {}

local function CreateBox(parent, kind)
	-- A secure "click" on Blizzard's own tab: the tab opens just as if you clicked it. Opening it
	-- from Collector's code would make the Toy Box's pages Collector's, and a click on a toy (a
	-- protected action) would then be blocked.
	local box = CreateFrame("Button", nil, parent, "BackdropTemplate, SecureActionButtonTemplate")
	box:RegisterForClicks("LeftButtonUp")
	box:SetAttribute("type", "click")
	for _, tab in ipairs(CollectionsJournal.TabContainer and CollectionsJournal.TabContainer.Tabs or {}) do
		if tab:GetID() == ns.TAB[kind] then box:SetAttribute("clickbutton", tab) end
	end
	box:SetSize(318, 120)
	box:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 16,
		insets = { left = 4, right = 4, top = 4, bottom = 4 },
	})
	box:SetBackdropColor(0.08, 0.08, 0.08, 0.9)
	box:SetBackdropBorderColor(0.6, 0.5, 0.3, 1)

	box.icon = box:CreateTexture(nil, "ARTWORK")
	box.icon:SetSize(56, 56)
	box.icon:SetPoint("TOPLEFT", 14, -14)
	box.icon:SetTexture(ns.KIND_ICONS[kind])

	box.title = box:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
	box.title:SetPoint("TOPLEFT", box.icon, "TOPRIGHT", 12, -2)
	box.title:SetText(ns.KIND_NAMES[kind])

	box.count = box:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
	box.count:SetPoint("TOPLEFT", box.title, "BOTTOMLEFT", 0, -6)

	box.bar = CreateFrame("StatusBar", nil, box)
	box.bar:SetPoint("BOTTOMLEFT", 14, 16)
	box.bar:SetPoint("BOTTOMRIGHT", -14, 16)
	box.bar:SetHeight(20)
	box.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	box.bar:SetStatusBarColor(0.1, 0.75, 0.2)
	local bg = box.bar:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.6)
	box.percent = box.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	box.percent:SetPoint("CENTER")

	local highlight = box:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetPoint("TOPLEFT", 4, -4)
	highlight:SetPoint("BOTTOMRIGHT", -4, 4)
	highlight:SetColorTexture(1, 0.82, 0, 0.08)

	if not box:GetAttribute("clickbutton") then
		box:SetScript("OnClick", function() ns.OpenTab(ns.TAB[kind]) end)
	end
	box:SetScript("OnEnter", function(self)
		self:SetBackdropBorderColor(1, 0.82, 0, 1)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(ns.KIND_NAMES[kind])
		GameTooltip:AddLine("Click to open.", 1, 1, 1)
		GameTooltip:Show()
	end)
	box:SetScript("OnLeave", function(self)
		self:SetBackdropBorderColor(0.6, 0.5, 0.3, 1)
		GameTooltip_Hide()
	end)
	return box
end

local function UpdateOverview()
	for kind, box in pairs(boxes) do
		local owned, total = ns.Totals(kind)
		box.count:SetText(format("%d / %d collected", owned, total))
		box.bar:SetMinMaxValues(0, math.max(total, 1))
		box.bar:SetValue(owned)
		box.percent:SetText(total > 0 and format("%d%%", math.floor(owned / total * 100 + 0.5)) or "")
	end
end

local function BuildOverview()
	local panel = CreatePanel("overview")
	local inset = panel.inset

	local title = inset:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
	title:SetPoint("TOPLEFT", 24, -20)
	title:SetText("Collector")

	local intro = inset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	intro:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
	intro:SetPoint("RIGHT", inset, "RIGHT", -24, 0)
	intro:SetJustifyH("LEFT")
	intro:SetText("Every mount, pet, toy and appearance in WoW Forever, with what you're missing greyed out "
		.. "and where to get it in each tooltip. Click a box to open that collection.")

	local positions = { mounts = { 1, 1 }, pets = { 2, 1 }, toys = { 1, 2 }, appearances = { 2, 2 } }
	for _, kind in ipairs(ns.KINDS) do
		local box = CreateBox(inset, kind)
		local col, row = positions[kind][1], positions[kind][2]
		box:SetPoint("TOPLEFT", inset, "TOPLEFT", 16 + (col - 1) * 334, -110 - (row - 1) * 136)
		boxes[kind] = box
	end

	local version = inset:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	version:SetPoint("BOTTOMRIGHT", -12, 10)
	version:SetText("Collector " .. (C_AddOns.GetAddOnMetadata(addonName, "Version") or ""))

	panel:SetScript("OnShow", UpdateOverview)
end

---------------------------------------------------------------------------------------------------
-- Settings

local function Checkbox(parent, anchor, text, tooltip, get, set)
	local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	cb:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -6)
	cb.Text:SetText(text)
	cb.Text:SetFontObject("GameFontHighlight")
	cb:SetScript("OnShow", function(self) self:SetChecked(get()) end)
	cb:SetScript("OnClick", function(self) set(self:GetChecked()) end)
	if tooltip then
		cb:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(text)
			GameTooltip:AddLine(tooltip, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		cb:SetScript("OnLeave", GameTooltip_Hide)
	end
	return cb
end

local function Heading(parent, anchor, text, offsetY)
	local h = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	h:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, offsetY or -18)
	h:SetText(text)
	return h
end

local VIEW_CHOICES = {
	{ "remember", "Keep the last choice" },
	{ "all", ALL },
	{ "collected", COLLECTED },
	{ "missing", "Missing" },
}

-- A short grey explanation under a page's title.
local function Note(parent, anchor, text, offsetY)
	local note = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	note:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, offsetY or -6)
	note:SetPoint("RIGHT", parent, "RIGHT", -24, 0)
	note:SetJustifyH("LEFT")
	note:SetTextColor(0.7, 0.7, 0.7)
	note:SetText(text)
	return note
end

-- A labelled set of radio buttons for one setting. choices: { { value, text }, ... }
local function Radios(parent, anchor, label, choices, key, onChange)
	local text = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	text:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 4, -14)
	text:SetText(label)
	local radios = {}
	for i, choice in ipairs(choices) do
		local r = CreateFrame("CheckButton", nil, parent, "UIRadioButtonTemplate")
		r:SetPoint("TOPLEFT", i == 1 and text or radios[i - 1], "BOTTOMLEFT", i == 1 and 4 or 0, i == 1 and -8 or -6)
		r.text:SetText(choice[2])
		r.text:SetFontObject("GameFontHighlight")
		r:SetScript("OnShow", function(self) self:SetChecked(CollectorDB[key] == choice[1]) end)
		r:SetScript("OnClick", function()
			CollectorDB[key] = choice[1]
			for _, other in ipairs(radios) do other:SetChecked(other == r) end
			if onChange then onChange() end
		end)
		radios[i] = r
	end
	return radios[#radios]
end

-- The pages, in the order of the category list. build(page, anchor) adds the settings under anchor.
local PAGES = {
	{ key = "general", name = "General", about = "What the Collections window shows when it opens.", build = function(page, anchor)
		local last = Checkbox(page, anchor, "Return to what I was last viewing",
			"On: reopen the last tab (Overview and Settings included), and the last mount and pet you were on.\nOff: open on the Overview tab, with Mounts and Pets starting at their first one.",
			function() return CollectorDB.rememberLast end,
			function(v) CollectorDB.rememberLast = v end)
		last = Checkbox(page, last, "Tell me when a newer version is out",
			"Players with Collector in your guild and groups share their version. When one has a newer one, a line in chat says so (once a session), until you update from CurseForge.",
			function() return CollectorDB.versionCheck ~= false end,
			function(v) CollectorDB.versionCheck = v end)
		local viewLabel = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		viewLabel:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 4, -14)
		viewLabel:SetText("Start each tab showing:")
		local radios = {}
		for i, choice in ipairs(VIEW_CHOICES) do
			local r = CreateFrame("CheckButton", nil, page, "UIRadioButtonTemplate")
			r:SetPoint("TOPLEFT", i == 1 and viewLabel or radios[i - 1], "BOTTOMLEFT", i == 1 and 4 or 0, i == 1 and -8 or -6)
			r.text:SetText(choice[2])
			r.text:SetFontObject("GameFontHighlight")
			r:SetScript("OnShow", function(self) self:SetChecked(CollectorDB.defaultView == choice[1]) end)
			r:SetScript("OnClick", function()
				CollectorDB.defaultView = choice[1]
				for _, other in ipairs(radios) do other:SetChecked(other == r) end
			end)
			radios[i] = r
		end
	end },

	{ key = "lists", name = "Lists", about = "What the Mounts, Pets and Toys lists include, and what their search finds.", build = function(page, anchor)
		local journals = Checkbox(page, anchor, "List uncollected mounts, pets and toys",
			"Forever lists only what you own on these tabs. Takes effect after a /reload.",
			function() return CollectorDB.uncollectedJournals end,
			function(v)
				CollectorDB.uncollectedJournals = v
				ns.ApplyJournalSetting()
				print("|cff33ff99Collector|r: /reload to apply.")
			end)
		local unobtainable = Checkbox(page, journals, "Hide unobtainable",
			"Leave out mounts, pets and toys that can't be obtained in Forever yet (in the game files but not sold or dropped anywhere), in the lists and the counts. Ones you've collected stay.",
			function() return CollectorDB.hideUnobtainable end,
			function(v)
				CollectorDB.hideUnobtainable = v
				ns.RefreshLists()
			end)
		local faction = Checkbox(page, unobtainable, "Hide the other faction's mounts",
			"Mounts only the other faction can get are left out of the list and the count (ones you've collected stay). Also the \"My faction\" chip on the Mounts tab.",
			function() return CollectorDB.hideOtherFaction end,
			function(v)
				CollectorDB.hideOtherFaction = v
				ns.RefreshMountList()
				ns.UpdateCounts()
			end)
		Checkbox(page, faction, "Search sources too",
			"The Mounts, Pets and Toys search boxes also find things by where they come from: a vendor, creature, zone or quest name, a profession, or Vendor, Drop, Quest, Crafted.",
			function() return CollectorDB.searchSources end,
			function(v)
				CollectorDB.searchSources = v
				ns.ReapplySearch()
			end)
	end },

	{ key = "display", name = "Display", about = "How the tabs look.", build = function(page, anchor)
		local grid = Checkbox(page, anchor, "Show Mounts and Pets as a grid",
			"Icons instead of the list, with the same filters and search. Also the List / Grid buttons beside the count on those tabs. Click to select, right-click for the menu (or the wishlist for ones you haven't collected), drag to your action bars, Shift-click to link.",
			function() return CollectorDB.gridView end,
			function(v)
				CollectorDB.gridView = v
				ns.ApplyGrid()
			end)
		Checkbox(page, grid, "Hide the Filter buttons",
			"The All / Collected / Missing buttons in the title bar replace them; the search box gets their space. The filters only they had (Unusable mounts, Usable Only toys, appearance sources) are set to show everything.",
			function() return CollectorDB.hideFilterButtons end,
			function(v)
				CollectorDB.hideFilterButtons = v
				ns.ApplyFilterButtons()
			end)
	end },

	{ key = "sorting", name = "Sorting", about = "The order of the Mounts, Pets and Appearances lists (and the grid), and of the Checklists. Favorites stay at the top, as the game keeps them. Appearances and toys have no families: \"By family\" sorts them by name.", build = function(page, anchor)
		local last = Radios(page, anchor, "Sort by:", ns.SORT_ORDERS, "sortOrder", ns.ApplySort)
		last = Radios(page, last, "Collected and missing:", ns.SORT_GROUPS, "sortGroup", ns.ApplySort)
		Note(page, last, "\"Most recently collected\" uses Collector's own record, which starts when you install it: the game keeps no dates, so what you collected before that sorts as the oldest.", -14)
	end },

	{ key = "appearances", name = "Appearances", about = "The Appearances tab.", build = function(page, anchor)
		local uncollected = Checkbox(page, anchor, "List uncollected appearances",
			"Forever hides appearances you haven't collected.",
			function() return CollectorDB.uncollectedAppearances end,
			function(v)
				CollectorDB.uncollectedAppearances = v
				C_TransmogCollection.SetUncollectedShown(v)
			end)
		Checkbox(page, uncollected, "Show slot progress bars",
			"The thin bar under each slot button showing how much of that slot you have. Its tooltip has the numbers either way.",
			function() return CollectorDB.slotBars end,
			function(v)
				CollectorDB.slotBars = v
				if ns.UpdateSlotBars then ns.UpdateSlotBars() end
			end)
	end },

	{ key = "checklists", name = "Checklists", about = "The Checklists tab. The same two choices are at its top right.", build = function(page, anchor)
		local appearances = Checkbox(page, anchor, "Include appearances",
			"List the gear whose look you can collect there, not just mounts, pets and toys; the counts include it too.",
			function() return CollectorDB.zoneAppearances end,
			function(v) CollectorDB.zoneAppearances = v end)
		Checkbox(page, appearances, "Only list what's missing",
			"Leave out what you've already collected.",
			function() return CollectorDB.zoneMissingOnly end,
			function(v) CollectorDB.zoneMissingOnly = v end)
	end },

	{ key = "alerts", name = "Tooltips & Alerts", about = "Collector's lines in item tooltips, and the popup when you collect something.", build = function(page, anchor)
		local tooltips = Checkbox(page, anchor, "Show collection status in item tooltips",
			"Bags, loot, vendors, the auction house and chat links: says whether a mount, pet, toy or appearance is collected.",
			function() return CollectorDB.tooltipLine end,
			function(v) CollectorDB.tooltipLine = v end)
		local alerts = Checkbox(page, tooltips, "Alert me when I collect a mount, pet or toy",
			nil,
			function() return CollectorDB.alerts end,
			function(v) CollectorDB.alerts = v end)
		Checkbox(page, alerts, "Alert me for new appearances too",
			"Can be frequent while levelling: every new piece of gear's look counts.",
			function() return CollectorDB.appearanceAlerts end,
			function(v) CollectorDB.appearanceAlerts = v end)
	end },
}

local LIST_WIDTH = 170

local function BuildSettings()
	local panel = CreatePanel("settings")
	local inset = panel.inset

	-- the category list on the left
	local list = CreateFrame("Frame", nil, inset, "BackdropTemplate")
	list:SetPoint("TOPLEFT", 6, -6)
	list:SetPoint("BOTTOMLEFT", 6, 6)
	list:SetWidth(LIST_WIDTH)
	list:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8x8", edgeFile = "Interface/Buttons/WHITE8x8", edgeSize = 1 })
	list:SetBackdropColor(0, 0, 0, 0.35)
	list:SetBackdropBorderColor(0.3, 0.3, 0.3, 0.8)

	local heading = list:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	heading:SetPoint("TOPLEFT", 12, -14)
	heading:SetText("Settings")

	local pages, buttons = {}, {}
	local function Select(key)
		CollectorDB.settingsPage = key
		for k, page in pairs(pages) do page:SetShown(k == key) end
		for k, button in pairs(buttons) do
			button.selected:SetShown(k == key)
			if k == key then button.label:SetTextColor(1, 1, 1) else button.label:SetTextColor(1, 0.82, 0) end
		end
	end

	local previous = heading
	for _, info in ipairs(PAGES) do
		local button = CreateFrame("Button", nil, list)
		button:SetHeight(26)
		button:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", previous == heading and -8 or 0, previous == heading and -10 or -2)
		button:SetPoint("RIGHT", list, "RIGHT", -4, 0)
		button.selected = button:CreateTexture(nil, "BACKGROUND")
		button.selected:SetAllPoints()
		button.selected:SetColorTexture(1, 0.82, 0, 0.18)
		button:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight", "ADD")
		button.label = button:CreateFontString(nil, "ARTWORK", "GameFontNormal")
		button.label:SetPoint("LEFT", 12, 0)
		button.label:SetText(info.name)
		button:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			Select(info.key)
		end)
		buttons[info.key] = button
		previous = button

		-- its page, to the right of the list
		local page = CreateFrame("Frame", nil, inset)
		page:SetPoint("TOPLEFT", list, "TOPRIGHT", 16, 0)
		page:SetPoint("BOTTOMRIGHT", -6, 6)
		page:Hide()
		local title = page:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
		title:SetPoint("TOPLEFT", 8, -14)
		title:SetText(info.name)
		local about = Note(page, title, info.about)
		local spacer = CreateFrame("Frame", nil, page)
		spacer:SetSize(1, 1)
		spacer:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -6)
		info.build(page, spacer)
		pages[info.key] = page
	end

	panel:HookScript("OnShow", function()
		Select(pages[CollectorDB.settingsPage or ""] and CollectorDB.settingsPage or PAGES[1].key)
	end)
	Select(PAGES[1].key)
end

---------------------------------------------------------------------------------------------------

function ns.HookPanels()
	BuildOverview()
	for _, extra in ipairs(extras) do
		local ok, err = pcall(extra.build, CreatePanel(extra.key))
		if not ok then geterrorhandler()(err) end
	end
	BuildSettings()
	CreateTab("overview", "Interface\\Icons\\INV_Misc_Bag_10_Blue", "Collector")
	for _, extra in ipairs(extras) do
		CreateTab(extra.key, extra.icon, extra.tooltip)
	end
	CreateTab("settings", "Interface\\Icons\\Trade_Engineering", "Collector Settings")

	hooksecurefunc("CollectionsJournal_UpdateSelectedTab", function()
		if shownPanel then OnBlizzardTab() end
		ns.UpdateToggle()
	end)
	-- only a real tab change forgets ours (the window opening also runs UpdateSelectedTab)
	hooksecurefunc("CollectionsJournal_SetTab", function() CollectorDB.lastPanel = nil end)
	hooksecurefunc("CollectionsJournal_CheckAndDisplayTabs", LayoutTabs)
	CollectionsJournal:HookScript("OnShow", function()
		LayoutTabs()
		if not CollectorDB.rememberLast then
			ShowPanel("overview")
		elseif CollectorDB.lastPanel and panels[CollectorDB.lastPanel] then
			ShowPanel(CollectorDB.lastPanel)
		end
	end)
	if CollectionsJournal:IsShown() then LayoutTabs() end
end
