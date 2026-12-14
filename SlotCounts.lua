-- Appearances: how much of each slot you've collected, for the class picked in the class menu.
--   A thin bar under each slot button (green when complete).
--   The slot's tooltip: "Collected: X / Y (Z%)", and for weapon slots each weapon type.
-- Counted with ns.AppearanceCategoryCounts (Lookup.lua), which follows the class menu; refreshed
-- when the class changes.
local _, ns = ...

local bars = {}  -- [slot button] = bar
local ARMOR_TYPE_NAMES = { "Cloth", "Leather", "Mail", "Plate" }

-- Only weapon types have a name in GetCategoryInfo; armor categories return none but still count.
local function Count(category)
	local ok, name = pcall(C_TransmogCollection.GetCategoryInfo, category)
	if not ok then name = nil end  -- the counts can still work
	local have, total = ns.AppearanceCategoryCounts(category)
	if not have then return nil end
	return have, total, name or ""
end

-- The categories behind a slot button: one for armor, every valid weapon type for weapon slots.
local function CategoriesOf(button)
	local loc = button.transmogLocation
	if not loc or not loc:IsAppearance() then return {} end
	if loc:IsEitherHand() or loc:IsRangedSlot() then
		local list = {}
		for category = FIRST_TRANSMOG_COLLECTION_WEAPON_TYPE, LAST_TRANSMOG_COLLECTION_WEAPON_TYPE do
			local ok, name, isWeapon, _, canMainHand, canOffHand, canRanged = pcall(C_TransmogCollection.GetCategoryInfo, category)
			if ok and name and isWeapon and ((loc:IsMainHand() and canMainHand) or (loc:IsOffHand() and canOffHand) or (loc:IsRangedSlot() and canRanged)) then
				list[#list + 1] = category
			end
		end
		return list
	end
	local category = loc:GetArmorCategoryID()
	return category and { category } or {}
end

local function SlotTotals(button)
	local have, total, parts = 0, 0, {}
	for _, category in ipairs(CategoriesOf(button)) do
		local h, t, name = Count(category)
		if h and t > 0 then
			have, total = have + h, total + t
			parts[#parts + 1] = { name = name, have = h, total = t }
		end
	end
	return have, total, parts
end

local function Percent(have, total)
	return total > 0 and math.floor(have / total * 100 + 0.5) or 0
end

local function UpdateBars()
	for button, bar in pairs(bars) do
		local have, total = SlotTotals(button)
		bar:SetShown(CollectorDB.slotBars ~= false and total > 0)
		bar:SetMinMaxValues(0, math.max(total, 1))
		bar:SetValue(have)
		if total > 0 and have == total then
			bar:SetStatusBarColor(0.1, 0.9, 0.2)
		else
			bar:SetStatusBarColor(1, 0.82, 0)
		end
	end
end

ns.UpdateSlotBars = UpdateBars

local function AddBar(button)
	local bar = CreateFrame("StatusBar", nil, button:GetParent())
	bar:SetSize(button:GetWidth() - 4, 3)
	bar:SetPoint("TOP", button, "BOTTOM", 0, -2)
	bar:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
	local bg = bar:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.7)
	bars[button] = bar

	button:HookScript("OnEnter", function(self)
		local have, total, parts = SlotTotals(self)
		if total == 0 or GameTooltip:GetOwner() ~= self then return end
		GameTooltip:AddLine(format("Collected: |cffffffff%d / %d|r (%d%%)", have, total, Percent(have, total)))
		if #parts > 1 then
			for _, p in ipairs(parts) do
				GameTooltip:AddDoubleLine(p.name, format("%d / %d", p.have, p.total), 0.8, 0.8, 0.8, 1, 1, 1)
			end
		elseif #parts == 1 then
			-- armor: each type the class can wear; whatever has no type (hats, some robes, and the
			-- few appearances Collector's data doesn't know) makes up the rest
			local counts = ns.ArmorTypeCounts(CategoriesOf(self)[1])
			if next(counts) then
				local typedHave, typedTotal = 0, 0
				for t = 1, ns.ClassMaxArmorType() do
					local c = counts[t]
					if c and c[2] > 0 then
						typedHave, typedTotal = typedHave + c[1], typedTotal + c[2]
						GameTooltip:AddDoubleLine(ARMOR_TYPE_NAMES[t], format("%d / %d", c[1], c[2]), 0.8, 0.8, 0.8, 1, 1, 1)
					end
				end
				local restHave, restTotal = math.max(have - typedHave, 0), math.max(total - typedTotal, 0)
				if restTotal > 0 then
					GameTooltip:AddDoubleLine("No armor type", format("%d / %d", restHave, restTotal), 0.8, 0.8, 0.8, 1, 1, 1)
				end
			end
		end
		GameTooltip:Show()
	end)
end

local pending
local function Refresh()
	if pending then return end
	pending = true
	-- after the game has applied the change
	C_Timer.After(0, function()
		pending = nil
		ns.Try(UpdateBars)
		if ns.UpdateCounts then ns.Try(ns.UpdateCounts) end
	end)
end

function ns.HookSlotCounts()
	local items = WardrobeCollectionFrame and WardrobeCollectionFrame.ItemsCollectionFrame
	local slots = items and items.SlotsFrame
	if not (slots and slots.Buttons) then return end
	for _, button in ipairs(slots.Buttons) do
		if not button.isSmallButton and button.transmogLocation and button.transmogLocation:IsAppearance() then
			AddBar(button)
		end
	end
	items:HookScript("OnShow", Refresh)
	hooksecurefunc(C_TransmogCollection, "SetClassFilter", Refresh)
	local events = CreateFrame("Frame")
	events:RegisterEvent("TRANSMOG_COLLECTION_UPDATED")
	events:SetScript("OnEvent", function() if items:IsVisible() then Refresh() end end)
	Refresh()
end

---------------------------------------------------------------------------------------------------
--@debug@
-- Developer commands: the packager comments these blocks out of release builds.
-- /collector slots: every count the game offers for each appearance category, saved in
-- CollectorDB.slotDiag (read from the SavedVariables file after a /reload) and summed in chat.
function ns.SlotDiagnostic(label)
	local T = C_TransmogCollection
	local items = WardrobeCollectionFrame and WardrobeCollectionFrame.ItemsCollectionFrame
	local locations = {}
	if items and items.SlotsFrame then
		for _, button in ipairs(items.SlotsFrame.Buttons) do
			if button.transmogLocation and button.transmogLocation:IsAppearance() then
				for _, category in ipairs(CategoriesOf(button)) do
					locations[category] = locations[category] or button.transmogLocation
				end
			end
		end
	end
	local run = {
		label = label ~= "" and label or nil,
		class = T.GetClassFilter and T.GetClassFilter(),
		collectedShown = T.GetCollectedShown(),
		uncollectedShown = T.GetUncollectedShown(),
		search = WardrobeCollectionFrame and WardrobeCollectionFrame.SearchBox and WardrobeCollectionFrame.SearchBox:GetText(),
		categories = {},
	}
	local sums = { 0, 0, 0, 0, 0, 0 }
	for _, category in pairs(Enum.TransmogCollectionType) do
		local row = { id = category }
		local ok, name, isWeapon = pcall(T.GetCategoryInfo, category)
		row.name, row.isWeapon = ok and name or nil, ok and isWeapon or nil
		pcall(function() row.plainHave, row.plainTotal = T.GetCategoryCollectedCount(category), T.GetCategoryTotal(category) end)
		pcall(function() row.filteredHave, row.filteredTotal = T.GetFilteredCategoryCollectedCount(category), T.GetFilteredCategoryTotal(category) end)
		pcall(function()
			local list = T.GetCategoryAppearances(category, locations[category] and locations[category]:GetData() or nil) or {}
			local n, have, usable = 0, 0, 0
			for _, v in ipairs(list) do
				if not v.isHideVisual then
					n = n + 1
					if v.isCollected then have = have + 1 end
					if v.isUsable then usable = usable + 1 end
				end
			end
			row.listTotal, row.listHave, row.listUsable, row.hasLocation = n, have, usable, locations[category] ~= nil
		end)
		run.categories[#run.categories + 1] = row
		sums[1], sums[2] = sums[1] + (row.plainHave or 0), sums[2] + (row.plainTotal or 0)
		sums[3], sums[4] = sums[3] + (row.filteredHave or 0), sums[4] + (row.filteredTotal or 0)
		sums[5], sums[6] = sums[5] + (row.listHave or 0), sums[6] + (row.listTotal or 0)
	end
	table.sort(run.categories, function(a, b) return a.id < b.id end)
	CollectorDB.slotDiag = CollectorDB.slotDiag or {}
	table.insert(CollectorDB.slotDiag, run)
	print(format("|cff33ff99Collector|r class %s, collected shown %s, uncollected shown %s", tostring(run.class), tostring(run.collectedShown), tostring(run.uncollectedShown)))
	print(format("|cff33ff99Collector|r plain %d / %d, filtered %d / %d, grid list %d / %d. Saved as run %d.", sums[1], sums[2], sums[3], sums[4], sums[5], sums[6], #CollectorDB.slotDiag))
end
--@end-debug@
