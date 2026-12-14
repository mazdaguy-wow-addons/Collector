-- /collector probe: asks the server about every item Collector's data can't confirm (no row in the
-- client's item table), a few at a time, and saves what it says in CollectorDB.probe:
--   [itemID] = false (the server doesn't know it) or quality + 10 * bind type (1 pickup, 2 equip...)
-- tools/generate_data.py reads that back to tell which items Forever really has, and which are
-- bind-on-equip world drops. Takes a few minutes; it can be stopped (/collector probe stop) and resumed.
local _, ns = ...

local BATCH, INTERVAL, TIMEOUT = 25, 0.2, 10
local queue, pending, running, ticker, frame
local asked, answered = 0, 0

local function Record(itemID, success)
	if not pending[itemID] then return end
	pending[itemID] = nil
	answered = answered + 1
	if success then
		local _, _, quality, _, _, _, _, _, _, _, _, _, _, bindType = C_Item.GetItemInfo(itemID)
		CollectorDB.probe[itemID] = (quality or 0) + 10 * (bindType or 0)
	else
		CollectorDB.probe[itemID] = false
	end
end

local function Finish()
	running = false
	if ticker then ticker:Cancel() ticker = nil end
	local yes, no = 0, 0
	for _, v in pairs(CollectorDB.probe) do
		if v then yes = yes + 1 else no = no + 1 end
	end
	print(format("|cff33ff99Collector|r probe done: %d items exist, %d don't. /reload to save, then tell Claude.", yes, no))
end

local function Tick()
	local now = GetTime()
	-- the server never answered: count it as unknown to it
	for itemID, t in pairs(pending) do
		if now - t > TIMEOUT then Record(itemID, false) end
	end
	local sent = 0
	while sent < BATCH and #queue > 0 do
		local itemID = table.remove(queue)
		if CollectorDB.probe[itemID] == nil then
			pending[itemID] = now
			asked = asked + 1
			sent = sent + 1
			C_Item.RequestLoadItemDataByID(itemID)
			-- a cached item answers at once
			if C_Item.IsItemDataCachedByID(itemID) then Record(itemID, true) end
		end
	end
	if asked % 1000 < BATCH and sent > 0 then
		print(format("|cff33ff99Collector|r probe: %d asked, %d left", asked, #queue))
	end
	if #queue == 0 and not next(pending) then Finish() end
end

function ns.Probe(arg)
	CollectorDB.probe = CollectorDB.probe or {}
	if arg == "stop" then
		if running then Finish() end
		return
	end
	if arg == "reset" then wipe(CollectorDB.probe) end
	if running then print("|cff33ff99Collector|r probe is already running.") return end
	if not frame then
		frame = CreateFrame("Frame")
		frame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
		frame:SetScript("OnEvent", function(_, _, itemID, success) if running then Record(itemID, success) end end)
	end
	queue, pending, asked, answered = {}, {}, 0, 0
	for itemID in pairs(ns.unreleased) do
		if CollectorDB.probe[itemID] == nil then queue[#queue + 1] = itemID end
	end
	if #queue == 0 then print("|cff33ff99Collector|r probe: nothing left to ask (/collector probe reset to start over).") return end
	running = true
	print(format("|cff33ff99Collector|r probe: asking the server about %d items, about %d minutes...", #queue, math.ceil(#queue / BATCH * INTERVAL / 60)))
	ticker = C_Timer.NewTicker(INTERVAL, function() ns.Try(Tick) end)
end
