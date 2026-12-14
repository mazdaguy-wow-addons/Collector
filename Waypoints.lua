-- Map waypoints to where an entry comes from. Uses TomTom when it's loaded, otherwise the game's own
-- map pin (shown on the map and the minimap, and tracked on screen).
local _, ns = ...

local function PlayerMap()
	return C_Map.GetBestMapForUnit("player")
end

-- Places with coordinates, the ones in the player's zone first, then vendors before drops.
local ORDER = { Vendor = 1, ["Found in"] = 2, Quest = 3, Drop = 4 }
function ns.PointsOf(places)
	local here = PlayerMap()
	local points = {}
	for _, p in ipairs(places) do
		if p.x and p.y then points[#points + 1] = p end
	end
	table.sort(points, function(a, b)
		local ah, bh = a.map == here, b.map == here
		if ah ~= bh then return ah end
		if ORDER[a.what] ~= ORDER[b.what] then return (ORDER[a.what] or 9) < (ORDER[b.what] or 9) end
		return a.label < b.label
	end)
	return points
end

local function ZoneName(map)
	local info = C_Map.GetMapInfo(map)
	return info and info.name or ("map " .. map)
end

local function Say(text)
	print("|cff33ff99Collector|r " .. text)
end

-- Sets one waypoint; title says what it's for ("Swift Frostsaber").
function ns.SetWaypoint(point, title)
	local label = format("%s: %s", title or "Collector", point.label)
	if TomTom and TomTom.AddWaypoint then
		local ok = pcall(TomTom.AddWaypoint, TomTom, point.map, point.x, point.y, { title = label, from = "Collector", persistent = false })
		if ok then
			Say(format("TomTom waypoint: %s, %s (%.1f, %.1f)", label, ZoneName(point.map), point.x * 100, point.y * 100))
			return true
		end
	end
	if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(point.map) then
		Say(format("%s is in %s at %.1f, %.1f (the map can't hold a pin there).", label, ZoneName(point.map), point.x * 100, point.y * 100))
		return false
	end
	local ok = pcall(function()
		C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(point.map, point.x, point.y))
		if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
	end)
	if ok then
		Say(format("Map pin set: %s, %s (%.1f, %.1f)", label, ZoneName(point.map), point.x * 100, point.y * 100))
	else
		Say(format("%s is in %s at %.1f, %.1f.", label, ZoneName(point.map), point.x * 100, point.y * 100))
	end
	return ok
end

-- Waypoint to the best place for an entry (kind, id), or say why there's none.
function ns.WaypointTo(kind, id, places)
	local name = ns.EntryInfo(kind, id)
	local points = ns.PointsOf(places or ns.EntryPlaces(kind, id))
	if #points == 0 then
		Say(format("No known spot for %s%s.", name or "this", ns.HasWorldDrop(kind, id) and " (it's a world drop)" or ""))
		return false
	end
	return ns.SetWaypoint(points[1], name)
end

function ns.HasWorldDrop(kind, id)
	for _, itemID in ipairs(ns.ItemsOf(kind, id)) do
		local src = ns.sources[itemID]
		if src and src.d and #src.d > ns.WORLD_DROP then return true end
	end
	return false
end

function ns.HasWaypoint(kind, id)
	for _, p in ipairs(ns.EntryPlaces(kind, id)) do
		if p.x then return true end
	end
	return false
end

-- A small map-pin button; onClick runs on click.
function ns.CreatePinButton(parent, size, onClick, tooltip)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size, size)
	b:SetNormalTexture("Interface/Icons/INV_Misc_Map_01")  -- a plain icon every client has
	b:GetNormalTexture():SetTexCoord(0.08, 0.92, 0.08, 0.92)
	b:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
	b:SetScript("OnClick", function(self) onClick(self) end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Waypoint")
		GameTooltip:AddLine(tooltip or "Set a map waypoint to where this comes from.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	return b
end
