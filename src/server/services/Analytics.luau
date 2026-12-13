--!strict
-- Funnel and custom events for the Creator Hub analytics (Roblox AnalyticsService). The
-- onboarding funnel only counts new players (tutorial not done), each step once per session.
local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")

local Analytics = {}

-- Onboarding steps, in order. Read the drop-off between them in Creator Hub > Analytics.
Analytics.steps = table.freeze({
	Joined = 1,
	Training = 2, -- first night started
	FirstTap = 3,
	Combo = 4, -- reached an x2 multiplier: they get the rhythm
	NightOver = 5, -- gave in or lasted until dawn
	Dawn = 6, -- saw the results (tutorial done)
	Night2 = 7, -- finished a second night this session
	Night3 = 8, -- and a third (~5 min in)
	Night5 = 9, -- the night streak (Streak.luau): ~10 min in
	Night10 = 10, -- ~20 min
	Night20 = 11, -- ~40 min
	Night30 = 12, -- ~1 hour
})

local logged: { [Player]: { [string]: boolean } } = {}

function Analytics.step(player: Player, name: string)
	local done = logged[player]
	if not done then
		return
	end
	-- New = tutorial not done when the session started (it flips at the first Dawn).
	if player:GetAttribute("TutorialDone") == false then
		done.new = true
	end
	if not done.new or done[name] then
		return
	end
	done[name] = true
	pcall(
		AnalyticsService.LogOnboardingFunnelStepEvent,
		AnalyticsService,
		player,
		Analytics.steps[name],
		name
	)
end

-- fields: up to 3 breakdown labels (Creator Hub shows them as CustomField01-03).
function Analytics.event(player: Player, name: string, value: number, fields: { string }?)
	pcall(function() -- all inside: a bad field name must never break the caller
		local custom = nil
		if fields then
			custom = {}
			for i, label in fields do
				custom[Enum.AnalyticsCustomFieldKeys[`CustomField0{i}`].Name] = label
			end
		end
		AnalyticsService:LogCustomEvent(player, name, value, custom)
	end)
end

-- Station levels as progression paths (Creator Hub > Analytics > Progression): one complete
-- event per level gained, path = the station.
function Analytics.levelUp(player: Player, station: string, level: number)
	pcall(
		AnalyticsService.LogProgressionCompleteEvent,
		AnalyticsService,
		player,
		station,
		level,
		`Lv {level}`
	)
end

-- Huss Points sources and sinks for Creator Hub > Analytics > Economy. transaction: a Roblox
-- AnalyticsEconomyTransactionType name (IAP, Shop, Gameplay, TimedReward, Onboarding, ...).
function Analytics.economy(
	player: Player,
	amount: number,
	balance: number,
	transaction: string,
	sku: string?
)
	local flow = if amount > 0
		then Enum.AnalyticsEconomyFlowType.Source
		else Enum.AnalyticsEconomyFlowType.Sink
	pcall(
		AnalyticsService.LogEconomyEvent,
		AnalyticsService,
		player,
		flow,
		"Huss",
		math.abs(amount),
		balance,
		transaction,
		sku
	)
end

Players.PlayerAdded:Connect(function(player)
	logged[player] = {}
end)
for _, player in Players:GetPlayers() do
	logged[player] = {}
end
Players.PlayerRemoving:Connect(function(player)
	logged[player] = nil
end)

return Analytics
