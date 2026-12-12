--!strict
-- The night cycle: Dusk -> Party Night -> Dawn, forever (design doc: core loop).
-- Publishes ReplicatedStorage attributes "Phase", "PhaseEnds" (server time) and "NightClock",
-- and sends each night's ranking to every client at Dawn.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Night = require(ReplicatedStorage.Shared.Night)
local Analytics = require(script.Parent.Analytics)
local Badges = require(script.Parent.Badges)
local QuestService = require(script.Parent.QuestService)
local Referrals = require(script.Parent.Referrals)
local Decor = require(script.Parent.Decor)
local Focus = require(script.Parent.Focus)
local Homes = require(script.Parent.Homes)
local Party = require(script.Parent.Party)
local Data = require(script.Parent.Data)
local Leaderboards = require(script.Parent.Leaderboards)
local Npcs = require(script.Parent.Npcs)
local Progress = require(ReplicatedStorage.Shared.Progress)
local Streak = require(ReplicatedStorage.Shared.Streak)
local BeatClock = require(ReplicatedStorage.Shared.BeatClock)
local Rhythm = require(script.Parent.Rhythm)

export type Result = {
	userId: number,
	name: string,
	points: number,
	perfects: number,
	lasted: string?, -- clock time the player gave in; nil = locked in all night
	progress: number, -- how far through the night they lasted, 0-1
	party: number, -- party points earned as a partier
	station: string, -- the last circuit station reached
	legs: { [string]: number }, -- points per circuit station
	npc: boolean?,
	earned: number?, -- Huss Points credited at Dawn
	levelBefore: number?,
	levelAfter: number?,
	boosted: boolean?,
	secondNight: boolean?, -- the session's second night, paid double
	streak: number?, -- nights in a row this session, this one included (Streak.luau)
	streakPay: number?, -- this night's streak pay multiplier
	firstDawn: boolean?, -- lasted all of their first night (bonus Huss)
	mode: string?, -- difficulty mode played (Huss multiplier)
}

local Round = {}

local partyLawn =
	workspace:WaitForChild("Town"):WaitForChild("PartyHouse"):WaitForChild("Lawn") :: BasePart

-- Dusk and Dawn: everyone meets on the street in front of the party house (the afterparty),
-- facing the Dawn podium; trainers go home when night falls.
local GATHER = Vector3.new(partyLawn.Position.X + 16, 3.2, partyLawn.Position.Z)
local PODIUM = GATHER + Vector3.new(-5, 0, 0) -- between the crowd and the lawn
local STREET_Y = 0.2
ReplicatedStorage:SetAttribute("Podium", PODIUM) -- clients frame the Dusk / Dawn camera on it

local function toGather(player: Player)
	local character = player.Character
	if not character then
		return
	end
	-- Anywhere on the half circle in front of the podium.
	local angle = (math.random() - 0.5) * math.pi
	local radius = 4 + math.random() * 5
	local at = GATHER + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
	character:PivotTo(CFrame.lookAt(at, Vector3.new(PODIUM.X, at.Y, PODIUM.Z)))
end

-- The top three real players stand on gold / silver / bronze blocks at Dawn, named overhead.
local PODIUM_STEPS = {
	{ height = 5, z = 0, color = Color3.fromHex("FFD246") },
	{ height = 3.5, z = -5.2, color = Color3.fromHex("C8D2E6") },
	{ height = 2.2, z = 5.2, color = Color3.fromHex("E68C50") },
}
local podium: Model? = nil
local function clearPodium()
	if podium then
		podium:Destroy()
		podium = nil
	end
end
local RISE_TIME = 1
local RISE_START = 0.9 -- once the clients have framed the podium (Cinematics), before the results card
local function buildPodium(ranking: { any })
	clearPodium()
	local model = Instance.new("Model")
	model.Name = "Podium"
	local risers = {}
	local place = 0
	for _, result in ranking do
		local player = if result.npc then nil else Players:GetPlayerByUserId(result.userId)
		local character = player and player.Character
		if player and character and place < #PODIUM_STEPS then
			place += 1
			local step = PODIUM_STEPS[place]
			local block = Instance.new("Part")
			block.Name = `Step{place}`
			block.Anchored = true
			block.Size = Vector3.new(4, step.height, 5)
			block.Position = Vector3.new(PODIUM.X, STREET_Y + step.height / 2, PODIUM.Z + step.z)
			block.Color = step.color
			block.Material = Enum.Material.SmoothPlastic
			block.TopSurface = Enum.SurfaceType.Smooth
			block.Parent = model
			-- printed on the step's crowd-facing side: a billboard above the head lands on the
			-- arch sign, which draws over it even with AlwaysOnTop
			local face = Instance.new("SurfaceGui")
			face.Face = Enum.NormalId.Right -- +x, towards the crowd and the camera
			face.LightInfluence = 0
			face.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			face.PixelsPerStud = 40
			face.Parent = block
			-- Display names run to 20 characters with no spaces: past 10, break in the middle so
			-- the name stays readable instead of shrinking to a thread.
			local name = string.upper(player.DisplayName)
			local chars = utf8.len(name) or #name
			if chars > 10 then
				local cut = utf8.offset(name, math.ceil(chars / 2) + 1) or #name + 1
				name = name:sub(1, cut - 1) .. "\n" .. name:sub(cut)
			end
			for _, line in { { `{place}`, 0.04, 0.4 }, { name, 0.46, 0.48 } } do
				local label = Instance.new("TextLabel")
				label.BackgroundTransparency = 1
				label.Position = UDim2.fromScale(0.06, line[2])
				label.Size = UDim2.fromScale(0.88, line[3])
				label.FontFace = Font.new("rbxasset://fonts/families/LuckiestGuy.json")
				label.Text = line[1]
				label.TextColor3 = Color3.new(1, 1, 1)
				label.TextScaled = true
				label.TextStrokeTransparency = 0
				label.Parent = face
			end
			table.insert(risers, { block = block, character = character, place = place })
		end
	end
	model.Parent = workspace
	podium = model
	-- The steps rise out of the street with their players standing on them: bronze, silver,
	-- then gold. Each root is anchored for the ride so the player can't step off mid-rise.
	for _, riser in risers do
		local block, character = riser.block, riser.character
		local final = block.Position
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.Anchored = true
		end
		local function at(eased: number)
			block.Position = final - Vector3.new(0, block.Size.Y * (1 - eased), 0)
			local top = block.Position + Vector3.new(0, block.Size.Y / 2 + 3, 0)
			character:PivotTo(CFrame.lookAt(top, top + Vector3.new(1, 0, 0))) -- facing the crowd
		end
		at(0) -- sunk, top flush with the street, until its turn
		task.spawn(function()
			task.wait(RISE_START + (#risers - riser.place) * 0.25)
			local started = os.clock()
			repeat
				RunService.Heartbeat:Wait()
				if not block.Parent or character.Parent == nil then
					break
				end
				local t = math.min((os.clock() - started) / RISE_TIME, 1)
				at(TweenService:GetValue(t, Enum.EasingStyle.Back, Enum.EasingDirection.Out))
			until t >= 1
			if root then
				root.Anchored = false
			end
		end)
	end
end

local resultsEvent = Instance.new("RemoteEvent")
resultsEvent.Name = "NightResults" -- server -> client: { Result }, sorted best first
resultsEvent.Parent = ReplicatedStorage:WaitForChild("RhythmRemotes")

-- Sitting out ("NOT TONIGHT" at Dusk, or idle all last night): no station, no team, can't be
-- targeted, roams freely. It carries over to the next Dusk, where HUSS! takes it back.
local afkEvent = Instance.new("RemoteEvent")
afkEvent.Name = "SetAfk" -- client -> server: boolean
afkEvent.Parent = ReplicatedStorage
afkEvent.OnServerEvent:Connect(function(player: Player, on: unknown)
	if typeof(on) ~= "boolean" then
		return
	end
	-- Already practising or partying tonight: AFK can only start once this night is over.
	if
		on
		and ReplicatedStorage:GetAttribute("Phase") == "Night"
		and player:GetAttribute("Team") ~= "Afk"
	then
		return
	end
	player:SetAttribute("Afk", on)
	if ReplicatedStorage:GetAttribute("Phase") == "Dusk" then
		player:SetAttribute("Team", if on then "Afk" else "Trainer")
		player:SetAttribute("Answered", true) -- for the ready-up (cycle)
	end
end)

local function playing(): number
	local count = 0
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("Team") ~= "Afk" then
			count += 1
		end
	end
	return count
end

local results: { [Player]: Result } = {}
-- The night streak (Streak.luau): nights played in a row this session. Sitting a night out
-- pauses it; leaving ends it, unless they're back on this server within Streak.rejoinGrace.
local sessionNights: { [Player]: number } = {}
-- ponytail: same-server only; save it in Data if cross-server rejoins matter
local leftWith: { [number]: { nights: number, at: number } } = {}
Players.PlayerAdded:Connect(function(player)
	local saved = leftWith[player.UserId]
	leftWith[player.UserId] = nil
	if saved and os.clock() - saved.at < Streak.rejoinGrace then
		sessionNights[player] = saved.nights
		player:SetAttribute("SessionNights", saved.nights)
	end
end)
local firstNight: { [Player]: boolean } = {} -- training their first night ever (tutorial)
local slowUntil: { [Player]: number? } = {} -- os.clock() until which a first-timer gets the slow beat
local workoutAt: { [Player]: number } = {} -- first night: when the first-workout bonus is due
local christmas = false -- tonight is a Christmas night (set at Dusk)
-- Circuit: points per station so far tonight, and the score total when the current leg began.
local legPoints: { [Player]: { [string]: number } } = {}
local legBase: { [Player]: number } = {}

-- Books the points since the current leg began to the station the player is on.
local function bookLeg(player: Player, total: number)
	local legs = legPoints[player] or {}
	legPoints[player] = legs
	local station = tostring(player:GetAttribute("Station") or Night.stations[1])
	legs[station] = (legs[station] or 0) + total - (legBase[player] or 0)
	legBase[player] = total
end

local function tempoFor(player: Player, nightBpm: number): number
	local until_ = slowUntil[player]
	return if until_ and os.clock() < until_ then Night.firstNightBpm else nightBpm
end
local nightStart = 0
-- Tonight's taps per player, for LeftMidNight (why players quit: too hard or bored?).
local nightStats: { [Player]: { taps: number, misses: number, best: number } } = {}
local function statsFor(player: Player)
	local stats = nightStats[player]
	if not stats then
		stats = { taps = 0, misses = 0, best = 0 }
		nightStats[player] = stats
	end
	return stats
end
Players.PlayerRemoving:Connect(function(player)
	-- Left between nights (Dawn results or Dusk pick): value = nights finished this session.
	if ReplicatedStorage:GetAttribute("Phase") ~= "Night" then
		Analytics.event(player, "LeftBetweenNights", sessionNights[player] or 0)
	else
		-- Left mid-night: value = seconds into the night; fields say which night and team,
		-- best combo, and how many notes they missed (high = too hard, low = bored/confused).
		local stats = nightStats[player] or { taps = 0, misses = 0, best = 0 }
		local missRate = if stats.taps > 0 then stats.misses / stats.taps else -1
		Analytics.event(player, "LeftMidNight", math.floor(os.clock() - nightStart), {
			`{if (sessionNights[player] or 0) == 0 then "Night 1" else "Night 2+"} · {player:GetAttribute(
				"Team"
			) or "?"}`,
			if stats.best >= 16
				then "Best 16+"
				elseif stats.best >= 8 then "Best 8-15"
				elseif stats.best >= 4 then "Best 4-7"
				else "Best 0-3",
			if missRate < 0
				then "No taps"
				elseif missRate < 0.25 then "Miss <25%"
				elseif missRate < 0.5 then "Miss 25-50%"
				else "Miss 50%+",
		})
	end
	nightStats[player] = nil
	if (sessionNights[player] or 0) > 0 then
		leftWith[player.UserId] = { nights = sessionNights[player], at = os.clock() }
	end
	sessionNights[player] = nil
	slowUntil[player] = nil
	legPoints[player] = nil
	legBase[player] = nil
end)

local function setPhase(phase: string, duration: number)
	ReplicatedStorage:SetAttribute("Phase", phase)
	ReplicatedStorage:SetAttribute("PhaseEnds", workspace:GetServerTimeNow() + duration)
end

local function progressNow(): number
	return math.clamp((os.clock() - nightStart) / Night.nightTime, 0, 1)
end

-- Free = walk around (partier speed at Night, normal speed at Dusk and Dawn); not free = held on
-- the practice spot.
local function setMovement(player: Player, free: boolean)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local night = ReplicatedStorage:GetAttribute("Phase") == "Night"
			and player:GetAttribute("Team") ~= "Afk"
		humanoid.UseJumpPower = false
		humanoid.WalkSpeed = if not free then 0 elseif night then Night.partierSpeed else 16
		humanoid.JumpHeight = if free then 7.2 else 0
	end
end

local function record(player: Player, lasted: string?, progress: number)
	local score = Rhythm.stop(player)
	if score then
		Data.recordStats(player, { combo = score.best })
	end
	bookLeg(player, if score then score.points else 0)
	results[player] = {
		userId = player.UserId,
		name = player.DisplayName,
		points = if score then score.points else 0,
		perfects = if score then score.perfects else 0,
		lasted = lasted,
		progress = progress,
		party = 0,
		station = tostring(player:GetAttribute("Station") or "Basketball"),
		legs = legPoints[player] or {},
	}
	-- The give-in screen shows these straight away; the full ranking comes at Dawn.
	player:SetAttribute("NightPoints", results[player].points)
	player:SetAttribute("LastedUntil", lasted)
end

-- Gives an earned cosmetic once and wears it if no hat is on; the client shows "Unlocked".
local function grantItem(player: Player, id: string, name: string)
	local refused = Data.update(player, function(data)
		if data.owned[id] then
			return "AlreadyOwned"
		end
		data.owned[id] = true
		if data.equipped.hat == nil then
			data.equipped.hat = id
		end
		return nil
	end)
	if not refused then
		player:SetAttribute("Unlocked", name)
	end
end

-- A streak milestone: Party Tickets, or a streak-only item. An item they already own (an
-- earlier session's streak) becomes a Party Ticket. The client's banner keys off the name.
local function grantMilestone(player: Player, milestone: Streak.Milestone)
	local refused = Data.update(player, function(data)
		local item = milestone.item
		if item and not data.owned[item] then
			data.owned[item] = true
			if item:sub(1, 4) == "hat_" and data.equipped.hat == nil then
				data.equipped.hat = item
			end
		else
			data.partyTickets += milestone.tickets or 1
		end
		return nil
	end)
	if not refused then
		player:SetAttribute("Unlocked", milestone.name)
	end
end

-- A first-night trainer still practising after Night.firstWorkoutTime: a one-time bonus and a
-- banner (the client shows it when "FirstWorkout" is set).
local function firstWorkout(player: Player)
	local refused = Data.update(player, function(data)
		if data.firstWorkout then
			return "AlreadyClaimed"
		end
		data.firstWorkout = true
		data.hp += Night.firstWorkoutBonus
		return nil
	end, "Onboarding", "FirstWorkout")
	if not refused then
		player:SetAttribute("FirstWorkout", workspace:GetServerTimeNow())
	end
end

local function startTraining(player: Player)
	Analytics.step(player, "Training")
	player:SetAttribute("Team", "Trainer")
	-- The circuit leg the night is on (a mid-night joiner starts where everyone is).
	local leg = Night.leg(os.clock() - nightStart)
	player:SetAttribute("Station", Night.stations[leg])
	player:SetAttribute("RunTo", nil)
	legPoints[player], legBase[player] = {}, 0
	-- Roaming since Dusk: now to the station's spot, held there.
	Homes.placeOnSpot(player)
	setMovement(player, false)
	Focus.begin(player, os.clock())
	-- Read now: the client completes the tutorial as Dawn starts, which can beat the payout.
	firstNight[player] = player:GetAttribute("TutorialDone") == false
	-- The mode in play tonight (Rhythm reads it for the pattern, the client for the controls).
	player:SetAttribute(
		"NightMode",
		if firstNight[player] then "Easy" else Night.modeOf(player:GetAttribute("Mode"))
	)
	-- First night: a slower beat while the grace lasts, then the night's tempo (see the loop).
	slowUntil[player] = if firstNight[player] then os.clock() + Night.firstNightGrace else nil
	workoutAt[player] = if firstNight[player] then os.clock() + Night.firstWorkoutTime else nil
	Rhythm.start(player, tempoFor(player, Night.bpm(progressNow())))
end

-- Leaving mid-night while still training: when, and how much focus was left, tells whether the
-- night drags (late, high focus) or the temptations wear them down (low focus). First nights
-- get their own event names: that is where the onboarding funnel loses people.
Players.PlayerRemoving:Connect(function(player)
	local first = firstNight[player] -- cleared here, not in the other handler: order isn't fixed
	firstNight[player] = nil
	workoutAt[player] = nil
	if
		ReplicatedStorage:GetAttribute("Phase") ~= "Night"
		or player:GetAttribute("Team") ~= "Trainer"
	then
		return
	end
	local prefix = if first then "QuitFirstNight" else "QuitNight"
	Analytics.event(player, prefix .. "Progress", math.floor(progressNow() * 100)) -- % of the night
	Analytics.event(
		player,
		prefix .. "Focus",
		math.floor(tonumber(player:GetAttribute("Focus")) or 0)
	)
end)

-- Focus hit 0: the player walks over to the party and plays as a partier until Dawn.
Focus.onBroken = function(player: Player)
	player:SetAttribute("RunTo", nil) -- gave in on the run
	record(player, Night.clockText(progressNow()), progressNow())
	Analytics.step(player, "NightOver")
	Analytics.event(player, "GiveInProgress", math.floor(progressNow() * 100)) -- % of the night
	Party.creditGiveIn(player)
	Badges.award(player, "cant_resist")
	player:SetAttribute("Team", "Partier")
	setMovement(player, true)
	if player.Character then
		player.Character:PivotTo(
			partyLawn.CFrame + Vector3.new(math.random(-6, 6), 3, math.random(-4, 4))
		)
		Decor.dressPartier(player.Character)
	end
end
Rhythm.onGrade = function(player: Player, grade: BeatClock.Grade)
	local stats = statsFor(player)
	stats.taps += 1
	if grade == "Miss" then
		stats.misses += 1
	end
	stats.best = math.max(stats.best, Rhythm.combo(player))
	Focus.onGrade(player, grade)
end
Rhythm.onSkip = function(player: Player)
	local stats = statsFor(player)
	stats.taps += 1
	stats.misses += 1 -- an untapped note breaks the combo like a miss
	Focus.onSkip(player)
end

-- "Skip practice, just party": free with Party Animal, otherwise one Party Ticket.
local function spendSkip(player: Player): boolean
	if player:GetAttribute("PartyAnimal") == true then
		return true
	end
	return Data.update(player, function(data)
		if data.partyTickets <= 0 then
			return "NoTickets"
		end
		data.partyTickets -= 1
		return nil
	end) == nil
end

-- Straight to the party lawn as a partier for the whole night.
local function joinPartyNow(player: Player)
	Analytics.event(player, "SkippedToParty", 1)
	record(player, "Partied all night", 0)
	player:SetAttribute("Team", "Partier")
	setMovement(player, true)
	if player.Character then
		player.Character:PivotTo(
			partyLawn.CFrame + Vector3.new(math.random(-6, 6), 3, math.random(-4, 4))
		)
		Decor.dressPartier(player.Character)
	end
end

local function setLockedIn(player: Player, on: boolean)
	local character = player.Character
	local glow = character and character:FindFirstChild("LockedInGlow")
	if on and character and not glow then
		local highlight = Instance.new("Highlight")
		highlight.Name = "LockedInGlow"
		highlight.FillTransparency = 1
		highlight.OutlineColor = Color3.fromHex("3DFFB0")
		highlight.Parent = character
	elseif not on and glow then
		glow:Destroy()
	end
end

local function trainersLeft(): number
	local count = 0
	for _, player in Players:GetPlayers() do
		if Focus.isTrainer(player) then
			count += 1
		end
	end
	return count
end

-- The run to the next circuit station: practice pauses (score and combo kept), trainers are
-- free to move, and partiers can tag them on the way.
-- Arrived (or out of time): practice picks up at the new station.
local function finishRun(player: Player, leg: number)
	if player:GetAttribute("RunTo") == nil then
		return
	end
	player:SetAttribute("RunTo", nil)
	if Focus.isTrainer(player) then
		player:SetAttribute("Station", Night.stations[leg])
		Homes.placeOnSpot(player) -- lines them up on the spot (and fetches anyone who got lost)
		setMovement(player, false)
		Rhythm.start(player, tempoFor(player, Night.bpm(progressNow())), 1.5)
	end
end

local function beginRun(leg: number)
	for _, player in Players:GetPlayers() do
		if Focus.isTrainer(player) and Rhythm.isActive(player) then
			bookLeg(player, Rhythm.pause(player))
			player:SetAttribute("RunTo", Night.stations[leg])
			setMovement(player, true)
		end
	end
	-- Whoever reaches the spot first starts practising first: running fast pays.
	-- ponytail: trusts the client's position (it owns its character); a teleport saves ~2 s at most.
	local ends = os.clock() + Night.runTime
	while os.clock() < ends do
		for _, player in Players:GetPlayers() do
			if
				player:GetAttribute("RunTo") ~= nil and Homes.atSpot(player, Night.stations[leg])
			then
				finishRun(player, leg)
			end
		end
		task.wait(0.1)
	end
end

local function endRun(leg: number)
	for _, player in Players:GetPlayers() do
		finishRun(player, leg)
	end
end

local function runNight()
	table.clear(results)
	nightStart = os.clock()
	nightStats = {}
	Rhythm.rush = false
	ReplicatedStorage:SetAttribute("Rush", false)
	for leg = 2, #Night.legStarts do
		local start = Night.legStarts[leg]
		task.delay(start - Night.runTime, beginRun, leg)
		task.delay(start, endRun, leg)
	end
	task.delay(Night.nightTime - Night.rushTime, function()
		Rhythm.rush = true
		ReplicatedStorage:SetAttribute("Rush", true)
	end)
	setPhase("Night", Night.nightTime)
	for _, player in Players:GetPlayers() do
		Party.reset(player)
		player:SetAttribute("UsedSecondWind", false)
		if player:GetAttribute("Afk") == true then
			player:SetAttribute("Team", "Afk")
			setMovement(player, true)
		elseif player:GetAttribute("PartyTonight") == true and spendSkip(player) then
			joinPartyNow(player)
		else
			startTraining(player)
		end
	end
	Npcs.beginNight()
	local bpm = Night.bpm(0)
	local hadTrainers, allIn = false, false
	local streetTotal = 0
	while os.clock() - nightStart < Night.nightTime do
		local progress = progressNow()
		ReplicatedStorage:SetAttribute("NightClock", Night.clockText(progress))
		bpm = Night.bpm(progress)
		for _, player in Players:GetPlayers() do
			local want = tempoFor(player, bpm)
			local has = player:GetAttribute("BeatNextBpm") or player:GetAttribute("BeatBpm")
			if Rhythm.isActive(player) and has ~= want then
				Rhythm.changeTempo(player, want)
			end
		end
		Focus.tick(os.clock(), progress)
		for player, at in workoutAt do
			if os.clock() >= at then
				workoutAt[player] = nil
				if Focus.isTrainer(player) then
					task.spawn(firstWorkout, player)
				end
			end
		end
		Npcs.tick(progress, Night.clockText(progress), bpm)
		-- The last few trainers glow for everyone (only meaningful with more players than that).
		local left = trainersLeft()
		-- The street's race, on every HUD: "5/8" still locked in, NPC trainers included.
		local street = left + Npcs.trainersLeft()
		streetTotal = math.max(streetTotal, street)
		ReplicatedStorage:SetAttribute("LockedIn", `{street}/{streetTotal}`)
		for _, player in Players:GetPlayers() do
			setLockedIn(
				player,
				Focus.isTrainer(player)
					and left <= Night.lockedInCount
					and playing() > Night.lockedInCount
			)
		end
		-- No early end when everyone gives in: partiers (and Party Animal skippers) get the
		-- whole night to party. The moment the last trainer falls, the street celebrates once.
		if left > 0 then
			hadTrainers = true
		elseif hadTrainers and not allIn and progressNow() < 0.95 then
			allIn = true
			Leaderboards.allInFireworks()
			for _, player in Players:GetPlayers() do
				if player:GetAttribute("Team") == "Partier" then
					Badges.award(player, "full_house")
				end
			end
		end
		task.wait(1)
	end
	ReplicatedStorage:SetAttribute("NightClock", Night.clockText(1))
	Rhythm.rush = false
	ReplicatedStorage:SetAttribute("Rush", false)
	ReplicatedStorage:SetAttribute("LockedIn", nil)
	local ended = math.min(1, progressNow())
	Npcs.finish(ended, Night.clockText(ended))
	for _, player in Players:GetPlayers() do
		setLockedIn(player, false)
		if Focus.isTrainer(player) then
			Focus.finish(player)
			record(player, nil, 1)
		end
	end
end

local BONUSES = {}
for name, info in Night.stationInfo do
	BONUSES[name] = info.bonus
end

local function sortedResults(): { Result }
	local list = {}
	for player, result in results do
		result.party = math.floor(tonumber(player:GetAttribute("PartyPoints")) or 0)
		table.insert(list, result)
	end
	for _, row in Npcs.results() do
		table.insert(list, row)
	end
	-- Whoever lasted longest first (locked in all night = 1); points break ties.
	table.sort(list, function(a, b)
		if a.progress ~= b.progress then
			return a.progress > b.progress
		end
		return a.points > b.points
	end)
	return list
end

function Round.run()
	-- A player who joins mid-night trains from their arrival; at other times they wait for Dusk.
	Players.PlayerAdded:Connect(function(player)
		Homes.assign(player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("HumanoidRootPart")
			-- Everyone starts at home; only a trainer spawning mid-Night is held on the spot.
			local partier = player:GetAttribute("Team") == "Partier"
			local roaming = player:GetAttribute("Team") == "Afk"
				or ReplicatedStorage:GetAttribute("Phase") ~= "Night"
			if roaming then
				toGather(player) -- Dusk, Dawn, or sitting the night out: at the party house
			elseif not partier then
				Homes.placeOnSpot(player) -- a trainer spawning mid-Night: held on the spot
			end
			setMovement(player, partier or roaming)
		end)
		if ReplicatedStorage:GetAttribute("Phase") == "Night" then
			startTraining(player)
		end
	end)

	local nightCount = 0
	-- One Dusk → Night → Dawn. pcall below: a bug in one night must not freeze the server forever.
	local function cycle()
		nightCount += 1
		-- Christmas Eve party (Night.christmasEvery): the server's first night, then every Nth.
		christmas = os.time() < Night.christmasEnds and nightCount % Night.christmasEvery == 1
		ReplicatedStorage:SetAttribute("Christmas", christmas)
		ReplicatedStorage:SetAttribute("Snow", os.time() < Night.christmasEnds)
		setPhase("Dusk", Night.duskTime)
		ReplicatedStorage:SetAttribute("NightClock", nil)
		Npcs.clear()
		clearPodium()
		for _, player in Players:GetPlayers() do
			player:SetAttribute(
				"Team",
				if player:GetAttribute("Afk") == true then "Afk" else "Trainer"
			)
			player:SetAttribute("PartyTonight", false) -- choose again each Dusk
			player:SetAttribute("Answered", false)
			task.spawn(QuestService.refresh, player) -- a new UTC day brings new quests
			task.spawn(Referrals.collect, player) -- rewards for friends who joined elsewhere
			player:SetAttribute("Focus", Night.focusStart)
			task.spawn(player.LoadCharacter, player) -- everyone fresh, at the party house
		end
		-- Ready-up: once everyone has answered "HUSS TONIGHT?" the rest of Dusk shrinks to a few
		-- seconds. Anyone still browsing menus just hasn't answered, so they keep the full time.
		-- Players already sitting out from last night count as answered (they may be away).
		local duskEnds = os.clock() + Night.duskTime
		local shortened = false
		while os.clock() < duskEnds do
			task.wait(0.25)
			if not shortened and duskEnds - os.clock() > Night.readyTime then
				local everyone = #Players:GetPlayers() > 0
				for _, player in Players:GetPlayers() do
					if
						player:GetAttribute("Answered") ~= true
						and player:GetAttribute("Afk") ~= true
					then
						everyone = false
					end
				end
				if everyone then
					shortened = true
					duskEnds = os.clock() + Night.readyTime
					ReplicatedStorage:SetAttribute(
						"PhaseEnds",
						workspace:GetServerTimeNow() + Night.readyTime
					)
				end
			end
		end

		runNight()

		setPhase("Dawn", Night.dawnTime)
		for _, player in Players:GetPlayers() do
			toGather(player) -- the afterparty: the whole street in front of the party house
			setMovement(player, true) -- free to roam until the next Dusk
		end
		local ranking = sortedResults()
		buildPodium(ranking)
		-- Pay everyone: points, party points and placement bonuses become saved Huss Points,
		-- and the night's points become XP for the station they practised.
		for place, result in ranking do
			-- NPC rows have negative ids, and so do Studio test players (Player1 = -1): skip NPCs.
			local player = if result.npc then nil else Players:GetPlayerByUserId(result.userId)
			if player then
				-- Didn't play at all tonight (no hits, no party points): probably away. Next Dusk
				-- they start out as "sitting out"; HUSS! brings them back.
				if (result.points or 0) == 0 and (result.party or 0) == 0 then
					player:SetAttribute("Afk", true)
				end
				-- Second Wind users can't win the last-trainer-standing bonus (design doc).
				local rewardPlace = if player:GetAttribute("UsedSecondWind") == true
					then math.max(place, 2)
					else place
				local hp = Progress.nightReward(
					Progress.circuitPoints(result.legs, BONUSES),
					result.party,
					rewardPlace,
					playing(), -- placement bonuses count real players in the night only
					result.lasted == nil
				)
				-- Medium and Hard pay more; stacks with the station bonus.
				local mode = Night.modeOf(player:GetAttribute("NightMode"))
				hp = math.floor(hp * Night.modeInfo[mode].multiplier)
				result.mode = mode
				-- Lasting your whole first night is the win the game is about: make it count.
				if result.lasted == nil and firstNight[player] then
					hp += Night.firstDawnBonus
					result.firstDawn = true
				end
				-- The streak: an idle night (above) doesn't count, and pays no streak bonus.
				local idle = (result.points or 0) == 0 and (result.party or 0) == 0
				local nights = (sessionNights[player] or 0) + (if idle then 0 else 1)
				sessionNights[player] = nights
				player:SetAttribute("SessionNights", nights)
				if not idle then
					if Analytics.steps[`Night{nights}`] then
						Analytics.step(player, `Night{nights}`)
					end
					local pay = Streak.pay(nights)
					hp = math.floor(hp * pay)
					result.streak, result.streakPay = nights, pay
					result.secondNight = pay > 1 -- older clients' "x2" line
					local milestone = Streak.at(nights)
					if milestone then
						Analytics.event(player, "StreakMilestone", nights)
						task.spawn(grantMilestone, player, milestone)
					end
				end
				result.earned = hp
				Analytics.step(player, "NightOver") -- no-op if they already gave in
				Analytics.step(player, "Dawn")
				if player:GetAttribute("Team") == "Partier" then
					Badges.award(player, "party_starter")
				end
				Analytics.event(player, "DawnPlace", place)
				Data.recordStats(player, {
					dawnAt = if result.lasted == nil then result.station else nil,
					partyPoints = result.party,
				})
				Data.bankPlaytime(player)
				result.levelBefore, result.levelAfter, result.earned, result.boosted =
					Data.creditNight(player, hp, result.station, result.legs)
				QuestService.night(player, result)
				for station in result.legs do
					local hat = Night.stationHats[station]
					if
						hat
						and (tonumber(player:GetAttribute(`Lv_{station}`)) or 0)
							>= Night.hatLevel
					then
						task.spawn(grantItem, player, hat, `{station} hat`)
					end
				end
				if christmas and result.lasted == nil then
					task.spawn(grantItem, player, "hat_santa", "Santa Hat")
				end
			end
		end
		resultsEvent:FireAllClients(ranking)
		for _, player in Players:GetPlayers() do
			Leaderboards.write(player)
		end
		Leaderboards.dawnFireworks()
		task.wait(Night.dawnTime)
	end

	while true do
		local ok, err = pcall(cycle)
		if not ok then
			warn(`[Huss] night cycle failed, starting the next Dusk: {err}`)
			task.wait(1)
		end
	end
end

return Round
