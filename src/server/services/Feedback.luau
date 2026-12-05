-- Feedback (Settings > FEEDBACK): a player's idea or bug report goes into a memory-store queue;
-- Vesper, the Flamingo Skies Discord bot, reads the queue over Open Cloud and posts each item to
-- a private channel. (Discord blocks requests from Roblox servers, so no webhook here.)
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Progress = require(ReplicatedStorage.Shared.Progress)

local Feedback = {}

Feedback.categories = table.freeze({ Idea = true, Bug = true, Other = true })
Feedback.maxLength = 300
Feedback.gap = 120 -- seconds between messages from one player
Feedback.keep = 30 * 24 * 3600 -- seconds an unread message waits in the queue

local queue = MemoryStoreService:GetQueue("Feedback")
local lastSent: { [Player]: number } = {}
local DEVICES = { touch = "Phone", pc = "PC", pad = "Console" } -- Ui.device()

local remote = Instance.new("RemoteFunction")
remote.Name = "SendFeedback" -- client -> server: category, text, device; returns nil or a reason
remote.Parent = ReplicatedStorage:WaitForChild("RhythmRemotes")

-- Roblox's filter first: the text leaves the game. Unfiltered text is never sent.
local function filtered(player: Player, text: string): string?
	local ok, result = pcall(TextService.FilterStringAsync, TextService, text, player.UserId)
	if not ok then
		return nil
	end
	local okText, clean = pcall(result.GetNonChatStringForBroadcastAsync, result)
	return if okText then clean else nil
end

remote.OnServerInvoke = function(
	player: Player,
	category: unknown,
	text: unknown,
	device: unknown
): string?
	if
		typeof(category) ~= "string"
		or not Feedback.categories[category]
		or typeof(text) ~= "string"
	then
		return "Invalid"
	end
	text = string.gsub(string.gsub(text, "^%s+", ""), "%s+$", "")
	if #text < 3 then
		return "TooShort"
	end
	if
		utf8.len(text) == nil
		or #text > Feedback.maxLength * 4
		or utf8.len(text) > Feedback.maxLength
	then
		return "TooLong"
	end
	local now = os.clock()
	if now - (lastSent[player] or -math.huge) < Feedback.gap then
		return "TooSoon"
	end
	local clean = filtered(player, text)
	if not clean then
		return "TryLater"
	end
	lastSent[player] = now
	local station = player:GetAttribute("Station")
	local item = {
		category = category,
		text = clean,
		userId = player.UserId,
		name = player.Name,
		displayName = player.DisplayName,
		station = station,
		level = if typeof(station) == "string"
			then Progress.level(tonumber(player:GetAttribute(`XP_{station}`)) or 0)
			else nil,
		device = DEVICES[device :: any] or "?",
		mode = player:GetAttribute("Mode"),
		nights = player:GetAttribute("SessionNights") or 0,
		placeVersion = game.PlaceVersion,
		time = os.time(),
	}
	local ok = pcall(queue.AddAsync, queue, item, Feedback.keep)
	if not ok then
		lastSent[player] = nil
		return "TryLater"
	end
	return nil
end

Players.PlayerRemoving:Connect(function(player)
	lastSent[player] = nil
end)

return Feedback
