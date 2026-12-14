-- One line on item tooltips anywhere in the game (bags, loot, vendors, auction house, chat links):
-- whether the mount, pet, toy or appearance it gives is collected.
local _, ns = ...

local PREFIX = "|cff33ff99Collector|r "
local YES = "|cff20ff20Collected|r"
local NO = "|cffff5050Not collected|r"

local mountByItem, speciesByItem, isToy, ownedSpecies

local function BuildMaps()
	mountByItem, speciesByItem, isToy = {}, {}, {}
	for mountID, items in pairs(ns.mountItems) do
		for _, itemID in ipairs(items) do mountByItem[itemID] = mountID end
	end
	for speciesID, items in pairs(ns.petItems) do
		for _, itemID in ipairs(items) do speciesByItem[itemID] = speciesID end
	end
	for _, itemID in ipairs(ns.toys) do isToy[itemID] = true end
end

local function AppearanceLine(itemID)
	local appearanceID, sourceID = C_TransmogCollection.GetItemInfo(itemID)
	if not sourceID then return nil end
	local info = C_TransmogCollection.GetSourceInfo(sourceID)
	if info and info.isCollected then
		return "Appearance: " .. YES
	end
	-- the same look may be collected from another item
	for _, otherID in ipairs(appearanceID and C_TransmogCollection.GetAllAppearanceSources(appearanceID) or {}) do
		local other = C_TransmogCollection.GetSourceInfo(otherID)
		if other and other.isCollected then
			return "Appearance: " .. YES .. " |cffaaaaaa(from another item)|r"
		end
	end
	return "Appearance: " .. NO
end

local function StatusLine(itemID)
	local mountID = mountByItem[itemID]
	if mountID then
		local isCollected = select(11, C_MountJournal.GetMountInfoByID(mountID))
		return "Mount: " .. (isCollected and YES or NO)
	end
	local speciesID = speciesByItem[itemID]
	if speciesID then
		ownedSpecies = ownedSpecies or ns.OwnedSpecies()
		return "Pet: " .. (ownedSpecies[speciesID] and YES or NO)
	end
	if isToy[itemID] then
		return "Toy: " .. (PlayerHasToy(itemID) and YES or NO)
	end
	return AppearanceLine(itemID)
end

function ns.HookTooltips()
	if not (TooltipDataProcessor and Enum.TooltipDataType) then return end
	BuildMaps()
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
		if not (CollectorDB and CollectorDB.tooltipLine) or not data or not data.id then return end
		if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip and not (tooltip.GetName and (tooltip:GetName() or ""):find("^ShoppingTooltip")) then
			return
		end
		local ok, line = pcall(StatusLine, data.id)
		if ok and line then
			tooltip:AddLine(PREFIX .. line)
		end
	end)
	local events = CreateFrame("Frame")
	events:RegisterEvent("NEW_PET_ADDED")
	events:RegisterEvent("PET_JOURNAL_LIST_UPDATE")
	events:SetScript("OnEvent", function() ownedSpecies = nil end)
end
