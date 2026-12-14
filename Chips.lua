-- Filter chips: a row under the search box on Mounts and Pets, in place of Blizzard's Filter menu
-- entries (most of which match nothing in Forever: its mounts and pets have no source, and Flying,
-- Aquatic and Ride Along mounts don't exist).
--   Mounts: "Usable only" (Blizzard's Unusable filter, inverted) and "My faction" (Settings > Hide
--           the other faction's mounts).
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
	if mountChips.usable then StyleChip(mountChips.usable, not MountJournal_GetUnusableFilter()) end
	if mountChips.faction then StyleChip(mountChips.faction, CollectorDB.hideOtherFaction) end
	if mountChips.wish then StyleChip(mountChips.wish, CollectorDB.mountWishOnly) end
end

local function BuildMountChips()
	local row = NewRow(MountJournal)
	MakeRoom(MountJournal)

	local usable = NewChip(row, "Usable only")
	usable:SetPoint("LEFT", row, "LEFT", 0, 0)
	usable.tipTitle = "Usable only"
	usable.tip = "List only mounts this character can ride now (faction, class and riding skill)."
	usable:SetScript("OnClick", function()
		MountJournal_SetUnusableFilter(not MountJournal_GetUnusableFilter())
		PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
		UpdateMountChips()
	end)

	local faction = NewChip(row, "My faction")
	faction:SetPoint("LEFT", usable, "RIGHT", 4, 0)
	faction.tipTitle = "My faction"
	faction.tip = "Leave out mounts only the other faction can get, in the list and the count (ones you've collected stay)."
	faction:SetScript("OnClick", function()
		CollectorDB.hideOtherFaction = not CollectorDB.hideOtherFaction
		PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
		ns.RefreshMountList()
		ns.UpdateCounts()
		UpdateMountChips()
	end)

	local wish = NewChip(row, "Wishlist")
	wish:SetPoint("LEFT", faction, "RIGHT", 4, 0)
	wish.tipTitle = "Wishlist"
	wish.tip = "List only the mounts on your wishlist (the star at the top right of a mount adds it)."
	wish:SetScript("OnClick", function()
		CollectorDB.mountWishOnly = not CollectorDB.mountWishOnly
		PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
		MountJournal_UpdateMountList()
		UpdateMountChips()
	end)

	mountChips.usable, mountChips.faction, mountChips.wish = usable, faction, wish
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

local function UpdatePetChips()
	local only = CollectorDB.petFamily
	for i, chip in ipairs(familyChips) do
		StyleChip(chip, only == nil or only == i)
	end
end

-- Puts the saved family choice (CollectorDB.petFamily: a family number, or nil for all) into the game's
-- family filters. Called after Collector resets the pet filters on the first opening (Collector.lua).
function ns.ApplyPetFamily()
	local only = CollectorDB.petFamily
	for i = 1, NumFamilies() do
		C_PetJournal.SetPetTypeFilter(i, only == nil or only == i)
	end
	UpdatePetChips()
end

local function BuildPetChips()
	local row = NewRow(PetJournal)
	MakeRoom(PetJournal)
	local previous
	for i = 1, NumFamilies() do
		local suffix = PET_TYPE_SUFFIX and PET_TYPE_SUFFIX[i]
		-- the square family emblem in the PetIcon sheet, cropped as the pet card's type icon is
		local chip = NewChip(row, nil, suffix and ("Interface/PetBattles/PetIcon-" .. suffix) or "Interface/PetBattles/PetIcon-NO_TYPE",
			{ 0.79687500, 0.49218750, 0.50390625, 0.65625000 })
		chip:SetPoint("LEFT", previous or row, previous and "RIGHT" or "LEFT", previous and 2 or 0, 0)
		local name = _G["BATTLE_PET_NAME_" .. i] or suffix or ("Family " .. i)
		chip.tipTitle = name
		chip.tip = "Click to list only " .. name .. " pets. Click again to list every family."
		chip:SetScript("OnClick", function()
			CollectorDB.petFamily = CollectorDB.petFamily ~= i and i or nil
			PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
			ns.ApplyPetFamily()
			PetJournal_UpdatePetList()
		end)
		familyChips[i] = chip
		previous = chip
	end
	PetJournal:HookScript("OnShow", UpdatePetChips)
	UpdatePetChips()
end

function ns.HookChips()
	if MountJournal and MountJournal.LeftInset then BuildMountChips() end
	if PetJournal and PetJournal.LeftInset then BuildPetChips() end
end
