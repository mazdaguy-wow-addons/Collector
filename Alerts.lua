-- A short popup when you collect something new: what it is and your new total.
local _, ns = ...

local SHOW_SECONDS = 5
local queue, frame = {}, nil

local function CreatePopup()
	local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
	f:SetSize(320, 64)
	f:SetPoint("TOP", UIParent, "TOP", 0, -140)
	f:SetFrameStrata("DIALOG")
	f:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 16,
		insets = { left = 4, right = 4, top = 4, bottom = 4 },
	})
	f:SetBackdropColor(0.05, 0.05, 0.05, 0.92)
	f:SetBackdropBorderColor(1, 0.82, 0, 1)
	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetSize(44, 44)
	f.icon:SetPoint("LEFT", 10, 0)
	f.title = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	f.title:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 10, -2)
	f.title:SetPoint("RIGHT", -10, 0)
	f.title:SetJustifyH("LEFT")
	f.name = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
	f.name:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -3)
	f.name:SetPoint("RIGHT", -10, 0)
	f.name:SetJustifyH("LEFT")
	f.name:SetWordWrap(false)
	f:EnableMouse(true)
	f:SetScript("OnMouseUp", function(self) self:Hide() end)
	f.fade = f:CreateAnimationGroup()
	local alpha = f.fade:CreateAnimation("Alpha")
	alpha:SetFromAlpha(1)
	alpha:SetToAlpha(0)
	alpha:SetDuration(0.6)
	alpha:SetStartDelay(SHOW_SECONDS)
	f.fade:SetScript("OnFinished", function() f:Hide() end)
	f:SetScript("OnHide", function(self)
		self.fade:Stop()
		self:SetAlpha(1)
		if #queue > 0 then C_Timer.After(0.2, ns.ShowNextAlert) end
	end)
	f:Hide()
	return f
end

function ns.ShowNextAlert()
	if #queue == 0 or (frame and frame:IsShown()) then return end
	frame = frame or CreatePopup()
	local alert = table.remove(queue, 1)
	frame.icon:SetTexture(alert.icon or 134400)
	frame.title:SetText(alert.title)
	frame.name:SetText(alert.name or "")
	frame:SetAlpha(1)
	frame:Show()
	frame.fade:Play()
	PlaySound(SOUNDKIT.UI_EPICLOOT_TOAST or 31578)
end

local function Alert(kind, name, icon)
	local owned, total = ns.Totals(kind)
	local label = ns.KIND_NAMES[kind]
	queue[#queue + 1] = {
		title = total > 0 and format("New %s! %s %d / %d", ns.KIND_SINGULAR[kind], label, owned, total)
			or format("New %s!", ns.KIND_SINGULAR[kind]),
		name = name, icon = icon,
	}
	ns.ShowNextAlert()
	if ns.UpdateCounts then ns.UpdateCounts() end
end

ns.KIND_SINGULAR = { mounts = "mount", pets = "pet", toys = "toy", appearances = "appearance" }

local events = CreateFrame("Frame")
events:RegisterEvent("NEW_MOUNT_ADDED")
events:RegisterEvent("NEW_PET_ADDED")
events:RegisterEvent("NEW_TOY_ADDED")
events:RegisterEvent("TRANSMOG_COLLECTION_SOURCE_ADDED")
events:SetScript("OnEvent", function(_, event, id)
	if not CollectorDB or not CollectorDB.alerts then return end
	if event == "NEW_MOUNT_ADDED" then
		local name, _, icon = C_MountJournal.GetMountInfoByID(id)
		Alert("mounts", name, icon)
	elseif event == "NEW_PET_ADDED" then
		local _, customName, _, _, _, _, _, name, icon = C_PetJournal.GetPetInfoByPetID(id)
		Alert("pets", customName or name, icon)
	elseif event == "NEW_TOY_ADDED" then
		local _, name, icon = C_ToyBox.GetToyInfo(id)
		Alert("toys", name, icon)
	elseif event == "TRANSMOG_COLLECTION_SOURCE_ADDED" and CollectorDB.appearanceAlerts then
		local info = C_TransmogCollection.GetSourceInfo(id)
		if info then
			Alert("appearances", info.name, info.itemID and C_Item.GetItemIconByID(info.itemID))
		end
	end
end)

--@debug@
-- Developer commands: the packager comments these blocks out of release builds.
-- /collector alert: a sample popup, to see where it shows.
function ns.TestAlert()
	Alert("mounts", "Swift Razzashi Raptor", 132253)
end
--@end-debug@
