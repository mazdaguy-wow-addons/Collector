-- Grid view for the Mounts and Pets tabs (Settings > "Show Mounts and Pets as a grid"): icons in
-- place of Blizzard's list. The grid copies whatever the list holds (Blizzard's filters plus
-- Collector's search, chips and hiding), so it filters nothing itself. Clicking selects through
-- Blizzard's own functions, so the model, the pet card and Collector's detail buttons follow.
local _, ns = ...

local SIZE, GAP, STRIDE = 42, 6, 5
local grids = {}  -- [kind] = { journal, box, bar }

local function Wished(kind, id) return id and ns.IsWished(kind, id) end

---------------------------------------------------------------------------------------------------
-- What each tab shows and does. data: { index = Blizzard's list index, id = mountID / speciesID,
-- petID = owned pet's ID }

local KIND = {}

KIND.mounts = {
	Info = function(data)
		local name, spellID, icon, active, isUsable, _, isFavorite, _, _, _, isCollected, mountID
		if data.hidden then  -- a journal-hidden mount (Search.lua): it has no list index of its own
			name, spellID, icon, active, isUsable, _, isFavorite, _, _, _, isCollected, mountID = C_MountJournal.GetMountInfoByID(data.id)
		else
			name, spellID, icon, active, isUsable, _, isFavorite, _, _, _, isCollected, mountID = C_MountJournal.GetDisplayedMountInfo(data.index)
		end
		return {
			name = name, icon = icon, collected = isCollected, usable = isUsable, favorite = isFavorite,
			spellID = spellID, active = active, id = mountID or data.id,
			selected = MountJournal.selectedMountID ~= nil and MountJournal.selectedMountID == (mountID or data.id),
		}
	end,
	Select = function(data, info)
		if MountJournal.selectedMountID ~= info.id then
			if data.hidden then MountJournal_SelectByMountID(data.id) else MountJournal_Select(data.index) end
		end
	end,
	Link = function(data, info)
		if MacroFrame and MacroFrame:IsShown() then
			local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(info.spellID)
			if name then ChatFrameUtil.InsertLink(name) end
		else
			ChatFrameUtil.InsertLink(C_MountJournal.GetMountLink(info.spellID))
		end
	end,
	Drag = function(data, info)
		if info.collected then C_MountJournal.Pickup(data.index) end
	end,
	-- Blizzard's own mount menu is local to its file: the same choices, rebuilt.
	Menu = function(button, data, info)
		MenuUtil.CreateContextMenu(button, function(_, root)
			if info.collected then
				local fanfare = C_MountJournal.NeedsFanfare(info.id)
				local use = root:CreateButton(fanfare and UNWRAP or (info.active and BINDING_NAME_DISMOUNT or MOUNT), function()
					if fanfare then MountJournal_Select(data.index) end
					MountJournalMountButton_UseMount(info.id)
				end)
				if not fanfare and not info.active then use:SetEnabled(info.usable) end
				if not fanfare then
					local isFavorite, canFavorite = C_MountJournal.GetIsFavorite(data.index)
					local fav = root:CreateButton(isFavorite and BATTLE_PET_UNFAVORITE or BATTLE_PET_FAVORITE, function()
						C_MountJournal.SetIsFavorite(data.index, not isFavorite)
					end)
					fav:SetEnabled(canFavorite)
				end
			else
				root:CreateButton(Wished("mounts", info.id) and "Remove from wishlist" or "Add to wishlist", function()
					ns.ToggleWished("mounts", info.id)
				end)
			end
		end)
	end,
	IsSelected = function(data)
		return MountJournal.selectedMountID ~= nil and data.id == MountJournal.selectedMountID
	end,
}

KIND.pets = {
	Info = function(data)
		local petID, speciesID, isOwned, customName, _, favorite, isRevoked, name, icon = C_PetJournal.GetPetInfoByIndex(data.index)
		local usable = true
		if isOwned and petID and not isRevoked then
			local _, err = C_PetJournal.GetPetSummonInfo(petID)
			usable = err ~= Enum.PetJournalError.InvalidFaction
		end
		local card = PetJournalPetCard
		local selected
		if card and card.petID then selected = petID == card.petID
		else selected = card and not petID and speciesID == card.speciesID end
		return {
			name = customName or name, icon = icon, collected = isOwned, usable = usable and not isRevoked,
			favorite = favorite, petID = petID, revoked = isRevoked, id = speciesID or data.id, selected = selected,
		}
	end,
	Select = function(data)
		PetJournal_ShowPetCard(data.index)
	end,
	Link = function(data, info)
		-- (battle pet links need Mists of Pandaria: Forever's Pets tab never uses them)
		ChatFrameUtil.InsertLink(C_PetJournal.GetNonBattlePetLinkByIndex(data.index))
	end,
	Drag = function(data, info)
		if info.petID and not info.revoked then C_PetJournal.PickupPet(info.petID) end
	end,
	Menu = function(button, data, info)
		if info.collected then
			PetJournal_ShowPetDropdown(button, data.index)
		else
			MenuUtil.CreateContextMenu(button, function(_, root)
				root:CreateButton(Wished("pets", info.id) and "Remove from wishlist" or "Add to wishlist", function()
					ns.ToggleWished("pets", info.id)
				end)
			end)
		end
	end,
	IsSelected = function(data)
		local card = PetJournalPetCard
		if not card then return false end
		if card.petID then return data.petID == card.petID end
		return data.petID == nil and data.id == card.speciesID
	end,
}

---------------------------------------------------------------------------------------------------
-- One icon

local function Button_OnEnter(button)
	local data, info = button.data, button.info
	if not (data and info) then return end
	GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	GameTooltip:SetText(info.name or "?")
	if info.collected then
		GameTooltip:AddLine(COLLECTED, 0.1, 1, 0.1)
	else
		GameTooltip:AddLine(NOT_COLLECTED, 0.6, 0.6, 0.6)
	end
	local lines = ns.SourceLines(ns.ItemsOf(button.kind, info.id), ns.NotesOf(button.kind, info.id))
	for _, line in ipairs(lines or {}) do GameTooltip:AddLine(line, 1, 1, 1, true) end
	if not info.collected then
		GameTooltip:AddLine(Wished(button.kind, info.id) and "Right-click: remove from wishlist" or "Right-click: add to wishlist", 0.5, 0.5, 0.5)
	end
	GameTooltip:Show()
end

local function Button_OnClick(button, mouse)
	local data, info, kind = button.data, button.info, KIND[button.kind]
	if not (data and info) then return end
	if mouse == "RightButton" then
		kind.Menu(button, data, info)
	elseif IsModifiedClick("CHATLINK") then
		kind.Link(data, info)
	else
		kind.Select(data, info)
	end
end

local function Button_OnDragStart(button)
	if button.data and button.info then KIND[button.kind].Drag(button.data, button.info) end
end

local function Build(button)
	button:SetSize(SIZE, SIZE)
	local back = button:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(0, 0, 0, 0.5)
	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetPoint("TOPLEFT", 2, -2)
	button.icon:SetPoint("BOTTOMRIGHT", -2, 2)
	button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	button.selected = button:CreateTexture(nil, "OVERLAY")
	button.selected:SetTexture("Interface/Buttons/CheckButtonHilight")
	button.selected:SetBlendMode("ADD")
	button.selected:SetAllPoints()
	button.favorite = button:CreateTexture(nil, "OVERLAY", nil, 6)
	button.favorite:SetAtlas("PetJournal-FavoritesIcon")
	button.favorite:SetSize(16, 16)
	button.favorite:SetPoint("TOPLEFT", -3, 3)
	button.wish = button:CreateTexture(nil, "OVERLAY", nil, 7)
	button.wish:SetTexture(ns.WISH_ICON)
	button.wish:SetSize(13, 13)
	button.wish:SetPoint("TOPRIGHT", -1, -1)
	button:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetScript("OnEnter", Button_OnEnter)
	button:SetScript("OnLeave", GameTooltip_Hide)
	button:SetScript("OnClick", Button_OnClick)
	button:SetScript("OnDragStart", Button_OnDragStart)
	button.built = true
end

local function Draw(button, kind, data)
	if not button.built then Build(button) end
	button.kind, button.data = kind, data
	local info = KIND[kind].Info(data)
	button.info = info
	button.icon:SetTexture(info.icon or 134400)
	button.icon:SetDesaturated(not info.collected)
	button.icon:SetAlpha(info.collected and 1 or 0.45)
	if info.collected and not info.usable then
		button.icon:SetVertexColor(1, 0.35, 0.35)
	else
		button.icon:SetVertexColor(1, 1, 1)
	end
	button.selected:SetShown(info.selected and true or false)
	button.favorite:SetShown(info.collected and info.favorite and true or false)
	button.wish:SetShown(not info.collected and Wished(kind, info.id) or false)
	if GameTooltip:GetOwner() == button then Button_OnEnter(button) end
end

---------------------------------------------------------------------------------------------------
-- The grid over a journal's list

local function Redraw(grid)
	if grid.box:IsShown() then
		grid.box:ForEachFrame(function(button, data) Draw(button, grid.kind, data) end)
	end
end

-- Copies the list's entries, then keeps the selected one in view.
local function Mirror(grid)
	if not CollectorDB.gridView then return end
	local source = grid.journal.ScrollBox:GetDataProvider()
	local provider = CreateDataProvider()
	if source then
		for _, d in source:EnumerateEntireRange() do
			provider:Insert({ index = d.index, id = d.mountID or d.speciesID, petID = d.petID, hidden = d.hidden })
		end
	end
	grid.box:SetDataProvider(provider, ScrollBoxConstants.RetainScrollPosition)
end

local function ShowSelected(grid)
	if not grid.box:IsShown() then return end
	Redraw(grid)
	local isSelected = KIND[grid.kind].IsSelected
	if not grid.box:FindFrameByPredicate(function(_, data) return isSelected(data) end) then
		grid.box:ScrollToElementDataByPredicate(isSelected)
	end
end

local function Apply(grid)
	local on = CollectorDB.gridView and true or false
	grid.box:SetShown(on)
	grid.bar:SetShown(on)
	grid.journal.ScrollBox:SetShown(not on)
	grid.journal.ScrollBar:SetShown(not on)
	if on then
		Mirror(grid)
		ShowSelected(grid)
	end
end

local function NewGrid(kind, journal)
	local box = CreateFrame("Frame", nil, journal, "WowScrollBoxList")
	box:SetFrameStrata("HIGH")
	box:SetAllPoints(journal.ScrollBox)
	-- The same scroll bar as the list's own: the Pet Journal's is a MinimalScrollBar; a WowTrimScrollBar
	-- has a Backplate, a MinimalScrollBar doesn't
	local template = journal.ScrollBar and journal.ScrollBar.Backplate and "WowTrimScrollBar" or "MinimalScrollBar"
	local bar = CreateFrame("EventFrame", nil, journal, template)
	bar:SetFrameStrata("HIGH")
	bar:SetPoint("TOPLEFT", journal.ScrollBar, "TOPLEFT")
	bar:SetPoint("BOTTOMLEFT", journal.ScrollBar, "BOTTOMLEFT")
	local width = math.max(journal.ScrollBox:GetWidth() or 0, 200)
	local pad = math.max(2, math.floor((width - (STRIDE * SIZE + (STRIDE - 1) * GAP)) / 2))
	local view = CreateScrollBoxListGridView(STRIDE, 4, 4, pad, pad, GAP, GAP)
	view:SetElementSize(SIZE, SIZE)
	view:SetElementInitializer("CollectorGridButtonTemplate", function(button, data) Draw(button, kind, data) end)
	ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
	local grid = { kind = kind, journal = journal, box = box, bar = bar }
	grids[kind] = grid
	hooksecurefunc(journal.ScrollBox, "SetDataProvider", function() ns.Try(Mirror, grid) end)
	box:Hide()
	bar:Hide()
	return grid
end

---------------------------------------------------------------------------------------------------
-- List / Grid buttons beside the count above the list (the same choice as the Settings checkbox)

local toggles = {}

local function Glyph(button, grid)
	local color = function(t) t:SetColorTexture(1, 1, 1) return t end
	button.glyph = {}
	if grid then
		for i = 0, 3 do
			local t = color(button:CreateTexture(nil, "ARTWORK"))
			t:SetSize(6, 6)
			t:SetPoint("TOPLEFT", 5 + (i % 2) * 8, -5 - math.floor(i / 2) * 8)
			button.glyph[#button.glyph + 1] = t
		end
	else
		for i = 0, 2 do
			local t = color(button:CreateTexture(nil, "ARTWORK"))
			t:SetSize(12, 2)
			t:SetPoint("TOPLEFT", 5, -6 - i * 5)
			button.glyph[#button.glyph + 1] = t
		end
	end
end

local function UpdateToggles()
	for _, button in ipairs(toggles) do
		local active = (CollectorDB.gridView and true or false) == button.grid
		for _, t in ipairs(button.glyph) do
			if active then t:SetVertexColor(1, 0.82, 0) else t:SetVertexColor(0.5, 0.5, 0.5) end
		end
		button.border:SetShown(active)
	end
end

local function NewToggle(parent, anchor, grid)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(24, 24)
	button:SetFrameLevel(parent:GetFrameLevel() + 20)
	local back = button:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(0, 0, 0, 0.6)
	button.border = button:CreateTexture(nil, "BORDER")
	button.border:SetPoint("TOPLEFT", -1, 1)
	button.border:SetPoint("BOTTOMRIGHT", 1, -1)
	button.border:SetColorTexture(1, 0.82, 0, 0.5)
	Glyph(button, grid)
	button:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
	button.grid = grid
	button:SetScript("OnClick", function()
		CollectorDB.gridView = grid
		ns.ApplyGrid()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	end)
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(grid and "Grid view" or "List view")
		GameTooltip:AddLine(grid and "Show icons instead of the list." or "Show the list with names.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", GameTooltip_Hide)
	toggles[#toggles + 1] = button
	return button
end

local function AddToggles(journal, count)
	local list = NewToggle(journal, count, false)
	list:SetPoint("LEFT", count, "RIGHT", 6, 0)
	local grid = NewToggle(journal, list, true)
	grid:SetPoint("LEFT", list, "RIGHT", 4, 0)
end

function ns.ApplyGrid()
	for _, grid in pairs(grids) do ns.Try(Apply, grid) end
	UpdateToggles()
end

function ns.HookGrid()
	if MountJournal and MountJournal.ScrollBox then
		local grid = NewGrid("mounts", MountJournal)
		if MountJournal.MountCount then AddToggles(MountJournal, MountJournal.MountCount) end
		hooksecurefunc("MountJournal_SetSelected", function() ns.Try(ShowSelected, grid) end)
	end
	if PetJournal and PetJournal.ScrollBox then
		local grid = NewGrid("pets", PetJournal)
		if PetJournal.PetCount then AddToggles(PetJournal, PetJournal.PetCount) end
		hooksecurefunc("PetJournal_UpdatePetCard", function() ns.Try(ShowSelected, grid) end)
	end
	ns.OnWishlistChanged(function()
		for _, grid in pairs(grids) do Redraw(grid) end
	end)
	ns.ApplyGrid()
end
