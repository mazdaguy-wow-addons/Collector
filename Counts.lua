-- "Mounts Collected: 3 / 136" in place of Blizzard's "Total Mounts 3", on every tab; Appearances
-- had none (Forever hides its progress bar), so it gets one in the bar's place.
local _, ns = ...

local COUNT_WIDTH = 230
local LABELS = {
	mounts = "Mounts Collected:",
	pets = "Pets Collected:",
	toys = "Toys Collected:",
	appearances = "Appearances Collected:",
}

local function Set(countFrame, kind)
	if not countFrame then return end
	local owned, total = ns.Totals(kind)
	countFrame:SetWidth(COUNT_WIDTH)
	countFrame.Label:SetText(LABELS[kind])
	countFrame.Count:SetText(total > 0 and format("%d / %d", owned, total) or owned)
end

local appearanceCount

function ns.UpdateCounts()
	if MountJournal then Set(MountJournal.MountCount, "mounts") end
	if PetJournal then Set(PetJournal.PetCount, "pets") end
	if ToyBox and ToyBox.ProgressTracker and ToyBox.ProgressTracker.isCount then Set(ToyBox.ProgressTracker, "toys") end
	if appearanceCount then Set(appearanceCount, "appearances") end
end

function ns.HookCounts()
	if MountJournal then
		hooksecurefunc("MountJournal_UpdateMountList", function() Set(MountJournal.MountCount, "mounts") end)
	end
	if PetJournal then
		hooksecurefunc("PetJournal_UpdatePetList", function() Set(PetJournal.PetCount, "pets") end)
	end
	if ToyBox then
		hooksecurefunc("ToyBox_UpdateProgress", function(self)
			if self.ProgressTracker and self.ProgressTracker.isCount then Set(self.ProgressTracker, "toys") end
		end)
	end
	local wardrobe = WardrobeCollectionFrame
	if wardrobe and wardrobe.ItemsTab then
		appearanceCount = CreateFrame("Frame", nil, wardrobe, "CollectionsCountTemplate")
		appearanceCount:ClearAllPoints()
		appearanceCount:SetPoint("TOPLEFT", wardrobe.ItemsTab, "TOPLEFT", 195, -11)
		appearanceCount:SetFrameLevel(wardrobe.ItemsTab:GetFrameLevel() + 1)
		wardrobe:HookScript("OnShow", function() Set(appearanceCount, "appearances") end)
		local events = CreateFrame("Frame")
		events:RegisterEvent("TRANSMOG_COLLECTION_UPDATED")
		events:SetScript("OnEvent", function()
			if wardrobe:IsShown() then Set(appearanceCount, "appearances") end
		end)
	end
	ns.UpdateCounts()
end
