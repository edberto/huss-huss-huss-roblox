--!strict
-- Station and mode choice: players pick both at Dusk; each is a player attribute ("Station",
-- "Mode") and stays until they pick again. Basketball and Easy by default. A first night is
-- always Easy (Round sets "NightMode", the mode actually in play).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Night = require(ReplicatedStorage.Shared.Night)

local pickEvent = Instance.new("RemoteEvent")
pickEvent.Name = "PickStation" -- client -> server: station name
pickEvent.Parent = ReplicatedStorage:WaitForChild("RhythmRemotes")

-- "Skip practice, just party": the player's "PartyTonight" attribute. Allowed with the Party
-- Animal pass or at least one Party Ticket; the ticket is spent when the night starts (Round).
local modeEvent = Instance.new("RemoteEvent")
modeEvent.Name = "PickMode" -- client -> server: "Easy" | "Medium" | "Hard"
modeEvent.Parent = ReplicatedStorage:WaitForChild("RhythmRemotes")

modeEvent.OnServerEvent:Connect(function(player: Player, mode: unknown)
	if ReplicatedStorage:GetAttribute("Phase") == "Dusk" and Night.modeInfo[mode :: any] then
		player:SetAttribute("Mode", mode)
	end
end)

local skipEvent = Instance.new("RemoteEvent")
skipEvent.Name = "SkipToParty" -- client -> server: no arguments
skipEvent.Parent = ReplicatedStorage:WaitForChild("RhythmRemotes")

pickEvent.OnServerEvent:Connect(function(player: Player, station: unknown)
	if
		ReplicatedStorage:GetAttribute("Phase") == "Dusk" and table.find(Night.stations, station)
	then
		player:SetAttribute("Station", station)
		player:SetAttribute("PartyTonight", false)
	end
end)

skipEvent.OnServerEvent:Connect(function(player: Player)
	local allowed = player:GetAttribute("PartyAnimal") == true
		or (tonumber(player:GetAttribute("PartyTickets")) or 0) > 0
	if ReplicatedStorage:GetAttribute("Phase") == "Dusk" and allowed then
		player:SetAttribute("PartyTonight", true)
		player:SetAttribute("Answered", true) -- an answer too (Round's ready-up)
	end
end)

Players.PlayerAdded:Connect(function(player)
	player:SetAttribute("Station", Night.stations[1])
	player:SetAttribute("Mode", "Easy")
end)

return {}
