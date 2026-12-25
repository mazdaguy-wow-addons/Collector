-- Appearances: an armor type menu (All / Cloth / Leather / Mail / Plate) on armor slots, where
-- Blizzard shows its weapon type menu on weapon slots. It lists only the types the class picked in
-- the class menu can wear, and narrows the grid to that type. Back, shirt and tabard have no armor
-- type, so the menu isn't shown for them; "All" also shows typeless pieces (hats, some robes).
local _, ns = ...

local TYPE_NAMES = { "Cloth", "Leather", "Mail", "Plate" }
local typeOf  -- [appearanceID] = armor type, from Data.lua's armorVisuals
local dropdown, items

local function TypeOf(visual)
	if not typeOf then
		typeOf = {}
		for _, flat in pairs(ns.armorVisuals or {}) do
			local i = 1
			while i <= #flat do
				typeOf[flat[i]] = flat[i + 1]
				i = i + 3 + flat[i + 2]
			end
		end
	end
	return typeOf[visual]
end

local function HasTypes(category)
	return category and ns.armorVisuals and ns.armorVisuals[category] and #ns.armorVisuals[category] > 0
end

-- The chosen type, or nil for all (also when the class can't wear the chosen one).
local function Chosen()
	local t = CollectorDB.armorType
	if t and t > 0 and t <= ns.ClassMaxArmorType() then return t end
end

-- Narrows Blizzard's list in place (the same table, not a new one).
function ns.FilterArmorType(list, category)
	local t = Chosen()
	if not t or not HasTypes(category) then return list end
	local kept = 0
	for i = 1, #list do
		local v = list[i]
		if TypeOf(v.collectorVisualID or v.visualID) == t then  -- (a look HiddenLooks.lua adds: its own)
			kept = kept + 1
			list[kept] = v
		end
	end
	for i = #list, kept + 1, -1 do list[i] = nil end
	return list
end

local function Apply()
	if not items then return end
	items.PagingFrame:SetCurrentPage(1)
	items:RefreshVisualsList()
	items:UpdateItems()
end

local function Update()
	if not (items and dropdown) then return end
	local category = items:GetActiveCategory()
	local show = items.transmogLocation and items.transmogLocation:IsAppearance() and HasTypes(category)
	dropdown:SetShown(show and true or false)
	if not show then return end
	dropdown:SetupMenu(function(_, root)
		root:SetTag("MENU_COLLECTOR_ARMOR_TYPE")
		local function IsSelected(t) return (Chosen() or 0) == t end
		local function Select(t)
			CollectorDB.armorType = t
			Apply()
		end
		root:CreateRadio("All armor types", IsSelected, Select, 0)
		for t = 1, ns.ClassMaxArmorType() do
			root:CreateRadio(TYPE_NAMES[t], IsSelected, Select, t)
		end
	end)
end

function ns.HookArmorType()
	items = WardrobeCollectionFrame and WardrobeCollectionFrame.ItemsCollectionFrame
	if not (items and items.WeaponDropdown and items.UpdateWeaponDropdown) then return end
	-- Blizzard's weapon menu (Forever: TOPRIGHT -25, -58) touches Collector's progress bars under
	-- the slot buttons; lower it 8 px, still above the models (they start at -94). The armor menu
	-- follows it.
	items.WeaponDropdown:ClearAllPoints()
	items.WeaponDropdown:SetPoint("TOPRIGHT", items, "TOPRIGHT", -25, -66)
	dropdown = CreateFrame("DropdownButton", nil, items, "WowStyle1DropdownTemplate")
	dropdown:SetPoint("TOPRIGHT", items.WeaponDropdown, "TOPRIGHT")
	dropdown:SetWidth(157)
	dropdown:Hide()
	hooksecurefunc(items, "UpdateWeaponDropdown", function() ns.Try(Update) end)
	-- the class menu changes which types are offered
	hooksecurefunc(C_TransmogCollection, "SetClassFilter", function()
		C_Timer.After(0, function() ns.Try(Update) end)
	end)
	if items:IsShown() then ns.Try(Update) end
end
