-- New version notice. Addons can't reach the internet, so Collector users tell each other their
-- version over addon messages (guild, party / raid / instance group): at login and when a group
-- forms, and back to anyone with an older one. Seeing a newer version prints one line a session
-- pointing to CurseForge; the newest one seen is kept (CollectorDB.newestVersion), so the notice
-- comes back at the next login until you update. A dev copy (no version in its TOC) stays quiet.
-- Off with Settings > General > "Tell me when a newer version is out" (CollectorDB.versionCheck).
local addonName, ns = ...

local PREFIX = "Collector"
local THROTTLE = 60  -- seconds between messages on one channel
local FORGET = 14 * 24 * 3600  -- a newer version not heard of again in two weeks is forgotten
local CHANNELS = { GUILD = true, PARTY = true, RAID = true, INSTANCE_CHAT = true }

local GetMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata

-- "1.2.3" (or "v1.2.3", "1.2.3-beta") -> { 1, 2, 3 }, or nil when it isn't a version
local function Parse(text)
	local a, b, c = tostring(text or ""):match("^v?(%d+)%.(%d+)%.(%d+)")
	if a then return { tonumber(a), tonumber(b), tonumber(c) } end
end

-- true when version x is newer than y
local function Newer(x, y)
	for i = 1, 3 do
		if x[i] ~= y[i] then return x[i] > y[i] end
	end
	return false
end

local mine, mineText
local lastSent = {}
local told = false

local function Send(channel)
	if not mine then return end
	local now = GetTime()
	if lastSent[channel] and now - lastSent[channel] < THROTTLE then return end
	lastSent[channel] = now
	C_ChatInfo.SendAddonMessage(PREFIX, "V:" .. mineText, channel)
end

local function GroupChannel()
	if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
	if IsInRaid() then return "RAID" end
	if IsInGroup() then return "PARTY" end
end

local function Announce()
	if IsInGuild() then Send("GUILD") end
	local group = GroupChannel()
	if group then Send(group) end
end

local function Tell()
	if told or CollectorDB.versionCheck == false then return end
	local newest = Parse(CollectorDB.newestVersion)
	if newest and mine and Newer(newest, mine) then
		told = true
		print(format("|cff33ff99Collector|r: version %s is out (you have %s). Update it from CurseForge.",
			CollectorDB.newestVersion, mineText))
	end
end

-- A version heard from another player.
function ns.HeardVersion(text, channel)
	local theirs = Parse(text)
	if not (theirs and mine) then return end
	if theirs[1] > mine[1] + 1 then return end  -- no such version: a joke or a broken message
	if Newer(theirs, mine) then
		local newest = Parse(CollectorDB.newestVersion)
		if not newest or Newer(theirs, newest) then CollectorDB.newestVersion = text end
		if not Newer(newest or mine, theirs) then CollectorDB.newestHeard = time() end
		Tell()
	elseif Newer(mine, theirs) and channel then
		Send(channel)  -- theirs is older: let them know
	end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, ...)
	if event == "PLAYER_LOGIN" then
		mineText = GetMetadata and GetMetadata(addonName, "Version")
		mine = Parse(mineText)
		if not mine then return end  -- a dev copy: "@project-version@"
		C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
		self:RegisterEvent("CHAT_MSG_ADDON")
		self:RegisterEvent("GROUP_ROSTER_UPDATE")
		-- forget a remembered "newer" version once this one has caught up
		local newest = Parse(CollectorDB.newestVersion)
		if newest and (not Newer(newest, mine) or time() - (CollectorDB.newestHeard or 0) > FORGET) then
			CollectorDB.newestVersion, CollectorDB.newestHeard = nil, nil
		end
		C_Timer.After(10, function()
			ns.Try(Tell)
			ns.Try(Announce)
		end)
	elseif event == "GROUP_ROSTER_UPDATE" then
		local group = GroupChannel()
		if group then ns.Try(Send, group) end
	elseif event == "CHAT_MSG_ADDON" then
		local prefix, message, channel, sender = ...
		if prefix ~= PREFIX or not message or not CHANNELS[channel] then return end
		if sender and Ambiguate(sender, "none") == UnitName("player") then return end
		local version = message:match("^V:(.+)$")
		if version then ns.Try(ns.HeardVersion, version, channel) end
	end
end)

-- for the tests
ns.ParseVersion, ns.NewerVersion = Parse, Newer
function ns.SetVersionForTests(text) mineText, mine, told = text, Parse(text), false end
