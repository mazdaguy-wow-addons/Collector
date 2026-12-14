-- Sort order for the Mounts and Pets lists (Settings > Sorting), applied by Collector's list filter
-- (Search.lua), so the grid view follows too:
--   order: name A to Z (the game's), Z to A, most recently collected first, or by family (mount
--     family from Data.lua mountFamily, pet family from petFamily), then by name
--   group: collected first (the game's), missing first, or both mixed
-- Favorites stay first, as the game keeps them. A to Z with collected first leaves the game's own
-- order alone. Collection dates are Collector's own record (CollectorDB.collectedAt): the game
-- keeps none, so what you owned before Collector started recording sorts as the oldest.
local _, ns = ...

ns.SORT_ORDERS = {
	{ "az", "Name, A to Z" },
	{ "za", "Name, Z to A" },
	{ "recent", "Most recently collected first" },
	{ "family", "By family (rams, sabers, raptors...)" },
}
ns.SORT_GROUPS = {
	{ "collected", "Collected first" },
	{ "missing", "Missing first" },
	{ "mixed", "Collected and missing mixed" },
}

-- Called when a mount, pet (species) or toy is collected (Wishlist.lua).
function ns.RecordCollected(kind, id)
	if not id then return end
	local seen = CollectorDB.collectedSeen and CollectorDB.collectedSeen[kind]
	if seen then seen[id] = true end
	CollectorDB.collectedAt = CollectorDB.collectedAt or {}
	local dates = CollectorDB.collectedAt[kind] or {}
	CollectorDB.collectedAt[kind] = dates
	dates[id] = dates[id] or time()
end

local function FamilyName(kind, id)
	if kind == "mounts" then return ns.mountFamily and ns.mountFamily[id] or "Other" end
	local family = ns.petFamily and ns.petFamily[id]
	if not family then return "~" end
	return family == 3 and "Birds" or _G["BATTLE_PET_NAME_" .. family] or tostring(family)
end

-- entries: { { index = Blizzard's list index, id = mountID / speciesID, name, collected, favorite }, ... }
-- Sorts them in place. Returns false when the game's own order is wanted (nothing changed).
function ns.SortEntries(kind, entries)
	local order, group = CollectorDB.sortOrder or "az", CollectorDB.sortGroup or "collected"
	if order == "az" and group == "collected" then return false end
	local dates = CollectorDB.collectedAt and CollectorDB.collectedAt[kind] or {}
	for _, e in ipairs(entries) do
		e.lname = (e.name or ""):lower()
		e.when = e.collected and dates[e.id] or 0
		if order == "family" then e.family = FamilyName(kind, e.id):lower() end
	end
	table.sort(entries, function(a, b)
		if group ~= "mixed" and a.collected ~= b.collected then
			if group == "collected" then return a.collected end
			return b.collected
		end
		if a.favorite ~= b.favorite then return a.favorite end
		if order == "recent" and a.when ~= b.when then return a.when > b.when end
		if order == "family" and a.family ~= b.family then return a.family < b.family end
		if a.lname ~= b.lname then
			if order == "za" then return a.lname > b.lname end
			return a.lname < b.lname
		end
		return a.index < b.index
	end)
	return true
end

-- What you own now, per kind ({ [id] = true }), or nil when the game hasn't loaded it yet.
local function OwnedNow(kind)
	local owned, any = {}, false
	if kind == "mounts" then
		for _, id in ipairs(C_MountJournal.GetMountIDs() or {}) do
			if select(11, C_MountJournal.GetMountInfoByID(id)) then owned[id], any = true, true end
		end
	elseif kind == "pets" then
		for id in pairs(ns.OwnedSpecies()) do owned[id], any = true, true end
	elseif kind == "toys" then
		for _, id in ipairs(ns.toys or {}) do
			if PlayerHasToy(id) then owned[id], any = true, true end
		end
	end
	return any and owned or nil
end

-- Catch-up for what was collected without Collector seeing it happen: while it was off, before
-- this version, or on another computer (collections are account-wide; CollectorDB is shared by
-- every character of this account, on this computer). CollectorDB.collectedSeen holds what you
-- owned last time; anything owned now that isn't in it gets now as its date: late, but in the
-- right order. The first time, what you own is only noted (no dates: it sorts as the oldest).
function ns.CatchUpCollected()
	CollectorDB.collectedSeen = CollectorDB.collectedSeen or {}
	for _, kind in ipairs({ "mounts", "pets", "toys" }) do
		local owned = OwnedNow(kind)
		if owned then
			local seen = CollectorDB.collectedSeen[kind]
			if not seen then
				CollectorDB.collectedSeen[kind] = owned
			else
				for id in pairs(owned) do
					if not seen[id] then
						seen[id] = true
						ns.RecordCollected(kind, id)
					end
				end
			end
		end
	end
end

function ns.HookCollectedDates()
	CollectionsJournal:HookScript("OnShow", function() ns.Try(ns.CatchUpCollected) end)
	ns.Try(ns.CatchUpCollected)
end

-- Re-sorts the open lists after a change in Settings.
function ns.ApplySort()
	if ns.RefreshLists then ns.RefreshLists() end
end
