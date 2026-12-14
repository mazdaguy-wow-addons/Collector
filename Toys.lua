-- Toys: Forever's client leaves uncollected toys out of the toy box's list whatever the filters say
-- (every Forever toy is flagged hidden until collected). Collector adds them after yours, greyed out,
-- in the empty slots of Blizzard's grid. They are Collector's own buttons with Blizzard's
-- uncollected look, not Blizzard's (protected) toy buttons, so nothing here can taint using a toy.
local _, ns = ...

local TOYS_PER_PAGE = 18  -- Blizzard_ToyBox.lua
local extras = {}         -- uncollected toys after Blizzard's list, in grid order
local buttons = {}
local pendingNames = {}
local missing = {}        -- [itemID] = true: the server says the item doesn't exist

-- The toy box names an item it hasn't loaded yet "Retrieving item information": no name yet.
local function RealName(name)
	if not name or name == "" or name == RETRIEVING_ITEM_INFO then return nil end
	return name
end

local function Refresh()
	if ToyBox and ToyBox:IsShown() then
		ToyBox_UpdatePages()
		ToyBox_UpdateButtons()
	end
end
ns.RefreshToys = Refresh

-- A name asked for above has arrived, or the server says there's no such item (then it's left out).
local loads = CreateFrame("Frame")
loads:RegisterEvent("ITEM_DATA_LOAD_RESULT")
loads:SetScript("OnEvent", function(_, _, itemID, success)
	if not pendingNames[itemID] then return end
	pendingNames[itemID] = nil
	if not success then missing[itemID] = true end
	Refresh()
end)

-- The toys to add for the current filters and search, sorted by name.
local function BuildExtras()
	wipe(extras)
	if not C_ToyBox.GetUncollectedShown() then return end
	local listed = {}
	for i = 1, C_ToyBox.GetNumFilteredToys() do
		listed[C_ToyBox.GetToyFromIndex(i)] = true
	end
	local search = strtrim(ToyBox.searchString or ""):lower()
	local names = {}
	for _, itemID in ipairs(ns.toys) do
		if not listed[itemID] and not missing[itemID] and not PlayerHasToy(itemID) and ns.IsAvailable("toy", itemID) then
			local known, name = C_ToyBox.GetToyInfo(itemID)
			if known then
				name = RealName(name) or RealName(C_Item.GetItemNameByID(itemID))
				if not name and not pendingNames[itemID] then
					pendingNames[itemID] = true
					C_Item.RequestLoadItemDataByID(itemID)
				end
				if ns.MatchesSearch(search, name, "toys", itemID) then
					extras[#extras + 1] = itemID
					names[itemID] = name or ""
				end
			end
		end
	end
	table.sort(extras, function(a, b)
		if names[a] ~= names[b] then return names[a] < names[b] end
		return a < b
	end)
end

local function Button_OnEnter(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if not GameTooltip:SetToyByItemID(self.itemID) then
		GameTooltip:SetItemByID(self.itemID)
	end
	ns.AddSourceLinesToTooltip(GameTooltip, { self.itemID })
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(ns.IsWished("toys", self.itemID) and "Right-click: take off your wishlist" or "Right-click: add to your wishlist", 0.5, 0.8, 1)
	if ns.HasWaypoint("toys", self.itemID) then
		GameTooltip:AddLine("Alt-click: set a waypoint", 0.5, 0.8, 1)
	end
	GameTooltip:Show()
end

local function Button_OnClick(self, button)
	if button == "RightButton" then
		ns.ToggleWished("toys", self.itemID)
		self.wish:SetShown(ns.IsWished("toys", self.itemID))
		Button_OnEnter(self)
		return
	end
	if IsAltKeyDown() then
		ns.WaypointTo("toys", self.itemID)
		return
	end
	if IsModifiedClick("CHATLINK") then
		local link = C_ToyBox.GetToyLink(self.itemID) or select(2, C_Item.GetItemInfo(self.itemID))
		if link then
			if ChatFrameUtil and ChatFrameUtil.InsertLink then
				ChatFrameUtil.InsertLink(link)
			else
				ChatEdit_InsertLink(link)
			end
		end
	end
end

-- Same layout and art as CollectionsSpellButtonTemplate's uncollected state.
local function CreateButton(slot)
	local blizzard = ToyBox.iconsFrame["spellButton" .. slot]
	local b = CreateFrame("Button", nil, ToyBox.iconsFrame)
	b:SetSize(50, 50)
	b:SetPoint("CENTER", blizzard, "CENTER")
	b:SetFrameLevel(blizzard:GetFrameLevel() + 1)

	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(42, 41)
	b.icon:SetPoint("CENTER", 0, 2)
	b.icon:SetTexCoord(0.063, 0.938, 0.063, 0.917)
	b.icon:SetDesaturated(true)
	b.icon:SetAlpha(0.18)

	b.glow = b:CreateTexture(nil, "ARTWORK", nil, 1)
	b.glow:SetAtlas("collections-itemborder-uncollected-innerglow", true)
	b.glow:SetPoint("CENTER", 0, 2)
	b.glow:SetAlpha(0.18)

	b.border = b:CreateTexture(nil, "OVERLAY", nil, 1)
	b.border:SetAtlas("collections-itemborder-uncollected")
	b.border:SetSize(50, 50)
	b.border:SetPoint("CENTER", 0, 2)

	b.name = b:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	b.name:SetSize(135, 0)
	b.name:SetMaxLines(3)
	b.name:SetJustifyH("LEFT")
	b.name:SetPoint("LEFT", b, "RIGHT", 9, 3)
	b.name:SetTextColor(0.33, 0.27, 0.20, 1)
	b.name:SetShadowColor(0, 0, 0, 0.33)

	local highlight = b:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	highlight:SetBlendMode("ADD")
	highlight:SetSize(48, 48)
	highlight:SetPoint("CENTER", 0, 1)

	b.wish = b:CreateTexture(nil, "OVERLAY", nil, 2)
	b.wish:SetTexture(ns.WISH_ICON)
	b.wish:SetSize(16, 16)
	b.wish:SetPoint("TOPRIGHT", 4, 4)
	b.wish:Hide()

	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetScript("OnEnter", Button_OnEnter)
	b:SetScript("OnLeave", GameTooltip_Hide)
	b:SetScript("OnClick", Button_OnClick)
	b:Hide()
	return b
end

local function UpdateButtons()
	BuildExtras()
	local listed = C_ToyBox.GetNumFilteredToys()
	local first = (ToyBox.PagingFrame:GetCurrentPage() - 1) * TOYS_PER_PAGE
	for slot = 1, TOYS_PER_PAGE do
		local itemID = extras[first + slot - listed]
		local b = buttons[slot]
		if itemID and first + slot > listed then
			b = b or CreateButton(slot)
			buttons[slot] = b
			local _, name, icon = C_ToyBox.GetToyInfo(itemID)
			b.itemID = itemID
			b.icon:SetTexture(icon or C_Item.GetItemIconByID(itemID))
			b.name:SetText(RealName(name) or RealName(C_Item.GetItemNameByID(itemID)) or "")
			b.wish:SetShown(ns.IsWished("toys", itemID))
			b:Show()
			if GameTooltip:GetOwner() == b then Button_OnEnter(b) end
		elseif b then
			b:Hide()
		end
	end
end

local function UpdatePages()
	BuildExtras()
	local total = C_ToyBox.GetNumFilteredToys() + #extras
	ToyBox.PagingFrame:SetMaxPages(1 + math.floor(math.max(total - 1, 0) / TOYS_PER_PAGE))
end

function ns.HookToyGrid()
	if not (ToyBox and ToyBox.iconsFrame and ToyBox.PagingFrame) then return end
	hooksecurefunc("ToyBox_UpdatePages", UpdatePages)
	hooksecurefunc("ToyBox_UpdateButtons", UpdateButtons)
	Refresh()
end
