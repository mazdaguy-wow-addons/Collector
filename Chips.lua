-- Filter chips: a row under the search box on Mounts and Pets, in place of Blizzard's Filter menu
-- entries (most of which match nothing in Forever: its mounts and pets have no source, and Flying,
-- Aquatic and Ride Along mounts don't exist).
--   Mounts: "Usable only" (other classes' mounts out), "All | 40 | 60" (every mount, or normal-speed
--           or fast mounts only: the lit side is the choice), "My faction" (Settings > Hide the other
--           faction's mounts) and the Wishlist star. The filtering is in Search.lua.
--   Pets:   the 10 pet families as icons. Click one to list only that family, again for all.
local _, ns = ...

local ROW_HEIGHT = 22
local GOLD = { 1, 0.82, 0 }
local GREY = { 0.45, 0.45, 0.45 }

local BACKDROP = {
	bgFile = "Interface/Buttons/WHITE8X8",
	edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
	edgeSize = 10,
	insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

local function StyleChip(chip, on)
	local c = on and GOLD or GREY
	chip:SetBackdropBorderColor(c[1], c[2], c[3], 1)
	chip:SetBackdropColor(on and 0.25 or 0.05, on and 0.2 or 0.05, on and 0.05 or 0.05, 0.85)
	if chip.text then
		if on then chip.text:SetTextColor(1, 1, 1) else chip.text:SetTextColor(0.6, 0.6, 0.6) end
	end
	if chip.icon then
		chip.icon:SetDesaturated(not on)
		chip.icon:SetAlpha(on and 1 or 0.45)
	end
end

local function ShowTooltip(chip)
	if chip.getTip then chip.tip = chip.getTip() end
	if not chip.tip then return end
	GameTooltip:SetOwner(chip, "ANCHOR_TOP")
	GameTooltip:SetText(chip.tipTitle or "", 1, 1, 1)
	GameTooltip:AddLine(chip.tip, nil, nil, nil, true)
	GameTooltip:Show()
end

local function NewChip(parent, label, icon, texCoord)
	local chip = CreateFrame("Button", nil, parent, "BackdropTemplate")
	chip:SetBackdrop(BACKDROP)
	chip:SetHeight(ROW_HEIGHT)
	if icon then
		chip:SetWidth(ROW_HEIGHT)
		chip.icon = chip:CreateTexture(nil, "ARTWORK")
		chip.icon:SetPoint("TOPLEFT", 3, -3)
		chip.icon:SetPoint("BOTTOMRIGHT", -3, 3)
		chip.icon:SetTexture(icon)
		chip.icon:SetTexCoord(unpack(texCoord or { 0.08, 0.92, 0.08, 0.92 }))
	else
		chip.text = chip:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		chip.text:SetPoint("CENTER")
		chip.text:SetText(label)
		chip:SetWidth(chip.text:GetStringWidth() + 18)
	end
	chip:SetHighlightTexture("Interface/Buttons/UI-Listbox-Highlight2", "ADD")
	chip:GetHighlightTexture():SetAlpha(0.25)
	chip:SetScript("OnEnter", ShowTooltip)
	chip:SetScript("OnLeave", GameTooltip_Hide)
	return chip
end

-- Makes room for the row: the list starts one row lower in its inset.
local function MakeRoom(journal)
	local box, inset = journal.ScrollBox, journal.LeftInset
	if not (box and inset) then return end
	box:ClearAllPoints()
	box:SetPoint("TOPLEFT", inset, "TOPLEFT", 3, -36 - ROW_HEIGHT - 4)
	box:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -2, 3)
	if journal.ScrollBar then
		journal.ScrollBar:ClearAllPoints()
		journal.ScrollBar:SetPoint("TOPLEFT", box, "TOPRIGHT", 5, 0)
		journal.ScrollBar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 5, 0)
	end
end

local function NewRow(journal)
	local row = CreateFrame("Frame", nil, journal)
	row:SetPoint("TOPLEFT", journal.LeftInset, "TOPLEFT", 10, -34)
	row:SetPoint("TOPRIGHT", journal.LeftInset, "TOPRIGHT", -8, -34)
	row:SetHeight(ROW_HEIGHT)
	row:SetFrameLevel(journal.ScrollBox:GetFrameLevel() + 5)
	row:SetFrameStrata(journal.ScrollBox:GetFrameStrata())
	return row
end

---------------------------------------------------------------------------------------------------
-- Mounts

local mountChips = {}

local function UpdateMountChips()
	if mountChips.usable then StyleChip(mountChips.usable, CollectorDB.mountUsableOnly) end
	if mountChips.riding40 then
		local r = CollectorDB.mountRiding
		if r == 75 then r = 40 elseif r == 150 then r = 60 end  -- 1.2.0 test builds kept the skill
		CollectorDB.mountRiding = (r == 40 or r == 60) and r or 0
		StyleChip(mountChips.ridingAll, CollectorDB.mountRiding == 0)
		StyleChip(mountChips.riding40, CollectorDB.mountRiding == 40)
		StyleChip(mountChips.riding60, CollectorDB.mountRiding == 60)
	end
	-- Fit the row (the list is narrow): the text chips share what the icon chip and gaps leave
	if mountChips.row and mountChips.wish then
		local texts = { mountChips.usable, mountChips.ridingAll, mountChips.riding40, mountChips.riding60, mountChips.faction }
		local used = 0
		for _, chip in ipairs(texts) do used = used + chip.text:GetStringWidth() end
		local free = (mountChips.row:GetWidth() or 0) - mountChips.wish:GetWidth() - 4 * 3 + 2 - used
		local pad = math.max(6, math.min(18, free / #texts))
		for _, chip in ipairs(texts) do chip:SetWidth(chip.text:GetStringWidth() + pad) end
	end
	if mountChips.faction then StyleChip(mountChips.faction, CollectorDB.hideOtherFaction) end
	if mountChips.wish then StyleChip(mountChips.wish, CollectorDB.mountWishOnly) end
end

local function BuildMountChips()
	local row = NewRow(MountJournal)
	MakeRoom(MountJournal)

	local usable = NewChip(row, "Usable only")
	usable:SetPoint("LEFT", row, "LEFT", 0, 0)
	usable.tipTitle = "Usable only"
	usable.tip = "Leave out other classes' mounts (the warlock and paladin mounts). Faction is \"My faction\"'s job, riding skill the next chip's."
	usable:SetScript("OnClick", function()
		CollectorDB.mountUsableOnly = not CollectorDB.mountUsableOnly
		PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
		ns.RefreshMountList()
		UpdateMountChips()
	end)

	-- "All | 40 | 60": three sides touching, like radio buttons; the lit one is the choice
	local function RidingHalf(level, label, title, tip)
		local half = NewChip(row, label)
		half.tipTitle = title
		half.tip = tip
		half:SetScript("OnClick", function()
			CollectorDB.mountRiding = level
			PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
			ns.RefreshMountList()
			UpdateMountChips()
		end)
		return half
	end
	local ridingAll = RidingHalf(0, "All", "Mount speed: all", "List mounts of every speed.")
	ridingAll:SetPoint("LEFT", usable, "RIGHT", 4, 0)
	local riding40 = RidingHalf(40, "40", "Mount speed: level 40", "List only normal-speed mounts (level 40, Apprentice Riding), the Felsteed and Warhorse included.")
	riding40:SetPoint("LEFT", ridingAll, "RIGHT", -1, 0)  -- touching: one three-sided chip
	local riding60 = RidingHalf(60, "60", "Mount speed: level 60", "List only fast mounts (level 60, Journeyman Riding), the Dreadsteed and Charger included.")
	riding60:SetPoint("LEFT", riding40, "RIGHT", -1, 0)

	local faction = NewChip(row, "My faction")
	faction:SetPoint("LEFT", riding60, "RIGHT", 4, 0)
	faction.tipTitle = "My faction"
	faction.tip = "Leave out mounts only the other faction can get, in the list and the count (ones you've collected stay)."
	faction:SetScript("OnClick", function()
		CollectorDB.hideOtherFaction = not CollectorDB.hideOtherFaction
		PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
		ns.RefreshMountList()
		ns.UpdateCounts()
		UpdateMountChips()
	end)

	local wish = NewChip(row, nil, ns.WISH_ICON, { 0, 1, 0, 1 })
	wish:SetPoint("LEFT", faction, "RIGHT", 4, 0)
	wish.tipTitle = "Wishlist"
	wish.tip = "List only the mounts on your wishlist (the star at the top right of a mount adds it)."
	wish:SetScript("OnClick", function()
		CollectorDB.mountWishOnly = not CollectorDB.mountWishOnly
		PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
		MountJournal_UpdateMountList()
		UpdateMountChips()
	end)

	mountChips.usable, mountChips.ridingAll, mountChips.riding40, mountChips.riding60 = usable, ridingAll, riding40, riding60
	mountChips.faction, mountChips.wish = faction, wish
	-- The game's own Unusable filter also hides the other faction's mounts: leave it showing everything
	-- (the old "Usable only" chip switched it; carry that choice over once).
	if MountJournal_GetUnusableFilter and not MountJournal_GetUnusableFilter() then
		MountJournal_SetUnusableFilter(true)
		CollectorDB.mountUsableOnly = true
	end
	mountChips.row = row
	MountJournal:HookScript("OnShow", UpdateMountChips)
	hooksecurefunc("MountJournal_UpdateMountList", UpdateMountChips)
	UpdateMountChips()
end

ns.UpdateMountChips = UpdateMountChips

---------------------------------------------------------------------------------------------------
-- Pets

local familyChips = {}

local function NumFamilies()
	return C_PetJournal.GetNumPetTypes and C_PetJournal.GetNumPetTypes() or 10
end

-- Families named for what's in them here: every "Flying" pet in Forever is a bird.
local FAMILY_LABEL = { [3] = "Birds" }

local function UpdatePetChips()
	local only = CollectorDB.petFamily
	local listed = ns.petFamilyListed or {}
	for _, chip in ipairs(familyChips) do
		StyleChip(chip, only == nil or only == chip.family)
		-- nothing listed in that family with the current filters and search: dimmed
		chip:SetAlpha((listed[chip.family] or 0) > 0 and 1 or 0.4)
		if GameTooltip:GetOwner() == chip then ShowTooltip(chip) end
	end
end
ns.UpdatePetChips = UpdatePetChips

-- How many pets each family has, by Collector's families (Data.lua petFamily: Forever files nearly
-- every pet as Critter, so the game's own family filter is no use).
local function FamilyCounts()
	local counts = {}
	for _, family in pairs(ns.petFamily or {}) do counts[family] = (counts[family] or 0) + 1 end
	return counts
end

-- The family choice (CollectorDB.petFamily: a family number, or nil for all) is applied by Collector's
-- list filter (Search.lua FilterPetList); the game's family filters are all left on. Called after
-- Collector resets the pet filters on the first opening (Collector.lua).
function ns.ApplyPetFamily()
	if CollectorDB.petFamily and not (FamilyCounts()[CollectorDB.petFamily]) then CollectorDB.petFamily = nil end
	for i = 1, NumFamilies() do
		if not C_PetJournal.IsPetTypeChecked(i) then C_PetJournal.SetPetTypeFilter(i, true) end
	end
	UpdatePetChips()
end

local function BuildPetChips()
	local row = NewRow(PetJournal)
	MakeRoom(PetJournal)
	local previous
	local counts = FamilyCounts()
	for i = 1, NumFamilies() do
		if counts[i] then
			local suffix = PET_TYPE_SUFFIX and PET_TYPE_SUFFIX[i]
			-- the square family emblem in the PetIcon sheet, cropped as the pet card's type icon is
			local chip = NewChip(row, nil, suffix and ("Interface/PetBattles/PetIcon-" .. suffix) or "Interface/PetBattles/PetIcon-NO_TYPE",
				{ 0.79687500, 0.49218750, 0.50390625, 0.65625000 })
			chip:SetPoint("LEFT", previous or row, previous and "RIGHT" or "LEFT", previous and 2 or 0, 0)
			local name = FAMILY_LABEL[i] or _G["BATTLE_PET_NAME_" .. i] or suffix or ("Family " .. i)
			chip.tipTitle = name
			chip.getTip = function()
				local n = ns.petFamilyListed and ns.petFamilyListed[i] or 0
				return format("%d listed with your current filters and search. Click to list only %s; click again to list every family.", n, name)
			end
			chip:SetScript("OnClick", function()
				CollectorDB.petFamily = CollectorDB.petFamily ~= i and i or nil
				PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
				ns.ApplyPetFamily()
				PetJournal_UpdatePetList()
			end)
			familyChips[#familyChips + 1] = chip
			chip.family = i
			previous = chip
		end
	end
	PetJournal:HookScript("OnShow", UpdatePetChips)
	UpdatePetChips()
end

function ns.HookChips()
	if MountJournal and MountJournal.LeftInset then BuildMountChips() end
	if PetJournal and PetJournal.LeftInset then BuildPetChips() end
end
