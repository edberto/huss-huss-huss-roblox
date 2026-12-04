--!strict
-- The party next door as a DJ set: a shuffled playlist from the house lawn, each song
-- crossfading into the next over its last FADE seconds. It plays full for everyone outside the
-- Night and for partiers at Night (from the lawn). Trainers at Night hear it faint and muffled,
-- like bass through the wall, under their training groove; a Bass Drop swells it for a moment. Now-playing pop-up for each new song. Licensed Creator Store tracks.
-- ponytail: each client shuffles on its own, so two partiers may hear different songs.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Ui = require(script.Parent.Ui)

local TRACKS = {
	{ id = 1839059453, title = "House Of Techno", credit = "APM Music" },
	{ id = 1839246734, title = "Euro Techno", credit = "APM Music" },
	{ id = 1840081722, title = "Dance Baby Dance", credit = "APM Music" },
	{ id = 125418384596720, title = "Techno Rave", credit = "via DistroKid" },
	{ id = 9042020196, title = "Powerful Engine", credit = "APM Music" },
	{ id = 118888070605046, title = "Miami Nights", credit = "via DistroKid" },
	{ id = 1839016134, title = "Trance Telecom", credit = "APM Music" },
	{ id = 1846760367, title = "Tektrance A", credit = "APM Music" },
	{ id = 1837674078, title = "Radiation", credit = "APM Music" },
}
type Track = typeof(TRACKS[1])

local FADE = 5
local VOLUME = 0.65
local NEAR_NIGHT, NEAR_DAY = 25, 600 -- RollOffMinDistance: from the lawn at Night, everywhere else
local THROUGH_WALL = 0.15 -- trainers at Night: level of the party under the groove
local BASS_DROP = 0.6 -- ... while a Bass Drop temptation is on
local LOAD_TIMEOUT = 10 -- a song that won't load (moderation, outage) is skipped

local player = Players.LocalPlayer
local PartyMusic = {}

local function isPartier(): boolean
	return player:GetAttribute("Team") == "Partier"
end

-- Trainers only hear the party through the wall during the Night; everyone else hears it full.
local function hearsParty(): boolean
	return isPartier() or ReplicatedStorage:GetAttribute("Phase") ~= "Night"
end
local bassDropUntil = 0

-- Shuffle bag: every song once before any repeats, and never the same song twice in a row.
local bag: { Track } = {}
local last: Track? = nil
local function nextTrack(): Track
	if #bag == 0 then
		bag = table.clone(TRACKS)
		for i = #bag, 2, -1 do
			local j = math.random(i)
			bag[i], bag[j] = bag[j], bag[i]
		end
		if bag[#bag] == last then
			bag[1], bag[#bag] = bag[#bag], bag[1]
		end
	end
	last = table.remove(bag) :: Track
	return last :: Track
end

-- Now-playing pop-up: slides in from the right, holds, slides out.
local toast: Frame
local toastTitle: TextLabel
local toastCredit: TextLabel
local toastTween: Tween? = nil
local function buildToast()
	local gui = Ui.make("ScreenGui", {
		Name = "NowPlaying",
		ResetOnSpawn = false,
		DisplayOrder = 5,
		Parent = player:WaitForChild("PlayerGui"),
	})
	toastTitle = Ui.label({
		Position = UDim2.fromScale(0.3, 0.32),
		Size = UDim2.fromScale(0.66, 0.36),
		Text = "",
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	toastCredit = Ui.label({
		Position = UDim2.fromScale(0.3, 0.68),
		Size = UDim2.fromScale(0.66, 0.2),
		Text = "",
		TextColor3 = Color3.fromHex("C8B4E6"),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	toast = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		BackgroundColor3 = Color3.fromHex("281250"),
		Position = UDim2.new(1, 20, 0.97, 0),
		Size = UDim2.fromScale(0.24, 0.09),
		SizeConstraint = Enum.SizeConstraint.RelativeXX,
		Visible = false,
		Parent = gui,
	}, {
		Ui.corner(14),
		Ui.make("UIStroke", { Color = Ui.colors.pink, Thickness = 3 }),
		Ui.make("UIAspectRatioConstraint", { AspectRatio = 3.1 }),
		Ui.make("Frame", { -- the record
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Color3.fromHex("140A1E"),
			Position = UDim2.fromScale(0.15, 0.5),
			Size = UDim2.fromScale(0.7, 0.7),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
		}, {
			Ui.corner(),
			Ui.make("UIStroke", { Color = Ui.colors.pink, Thickness = 2 }),
			Ui.make("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = Color3.fromHex("50DCFF"),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.3, 0.3),
			}, { Ui.corner() }),
		}),
		Ui.label({
			Position = UDim2.fromScale(0.3, 0.1),
			Size = UDim2.fromScale(0.66, 0.2),
			Text = "♪ NOW PLAYING",
			TextColor3 = Color3.fromHex("50DCFF"),
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
		toastTitle,
		toastCredit,
	})
end

function PartyMusic.showNowPlaying(track: Track)
	if not hearsParty() then
		return -- training: nothing on screen but the practice
	end
	toastTitle.Text = track.title
	toastCredit.Text = track.credit
	if toastTween then
		toastTween:Cancel()
	end
	toast.Visible = true
	toast.Position = UDim2.new(1, 20, 0.97, 0)
	local slideIn = TweenService:Create(
		toast,
		TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Position = UDim2.new(0.985, -toast.AbsoluteSize.X, 0.97, 0) }
	)
	toastTween = slideIn
	slideIn:Play()
	slideIn.Completed:Connect(function(state)
		if state ~= Enum.PlaybackState.Completed then
			return
		end
		task.wait(4)
		if toastTween ~= slideIn then
			return
		end
		local slideOut = TweenService:Create(
			toast,
			TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Position = UDim2.new(1, 20, 0.97, 0) }
		)
		toastTween = slideOut
		slideOut:Play()
	end)
end

-- Two decks on the lawn, like a DJ: one playing, one fading out.
type Deck = {
	sound: Sound,
	eq: EqualizerSoundEffect,
	track: Track?,
	startedAt: number,
	fadingSince: number?,
}
local decks: { Deck } = {}
-- The decks sit on a local, invisible emitter: on the lawn, except for trainers at Night, who
-- hear the party straight ahead (the emitter rides just in front of their camera), so every
-- house hears it the same, centred rather than panned to one side.
local emitter: BasePart? = nil
local lawn: BasePart? = nil
local live = 1
local level = 0
local muffle = 0 -- 0 = clear, 1 = through the wall
local current: Track? = nil

local function play(deck: Deck)
	local track = nextTrack()
	deck.track = track
	deck.sound.SoundId = "rbxassetid://" .. track.id
	deck.sound.TimePosition = 0
	deck.sound:Play()
	deck.startedAt = os.clock()
	deck.fadingSince = nil
	current = track
	if hearsParty() then
		PartyMusic.showNowPlaying(track)
	end
end

-- Start the next song on the other deck and fade this one out over FADE seconds.
local function crossfade()
	decks[live].fadingSince = os.clock()
	live = live % 2 + 1
	play(decks[live])
end

local function step(dt: number)
	local night = ReplicatedStorage:GetAttribute("Phase") == "Night"
	local dropping = os.clock() < bassDropUntil
	local target = if hearsParty() then 1 elseif dropping then BASS_DROP else THROUGH_WALL
	local muffleTarget = if hearsParty() then 0 elseif dropping then 0.4 else 1
	level += (target - level) * math.min(1, dt * (if dropping then 3 else 0.8)) -- eases in a few seconds
	muffle += (muffleTarget - muffle) * math.min(1, dt * 1.5)
	local setting = tonumber(player:GetAttribute("Vol_music")) or 1
	local gain = VOLUME * level * setting
	-- Partiers hear it from the lawn at Night; trainers hear it through their own walls.
	local near = if night and isPartier() then NEAR_NIGHT else NEAR_DAY
	if emitter and lawn then
		emitter.CFrame = if night and not isPartier()
			then workspace.CurrentCamera.CFrame * CFrame.new(0, 0, -8)
			else lawn.CFrame
	end

	local deck = decks[live]
	local sound = deck.sound
	local age = os.clock() - deck.startedAt
	local stuck = not sound.IsLoaded and age > LOAD_TIMEOUT
	local ending = sound.IsLoaded
		and sound.TimeLength > FADE * 2
		and sound.TimePosition >= sound.TimeLength - FADE
	if stuck or ending then
		crossfade()
	end

	for _, d in decks do
		local weight
		if d.fadingSince then
			weight = 1 - math.clamp((os.clock() - d.fadingSince) / FADE, 0, 1)
			if weight <= 0 and d.sound.IsPlaying then
				d.sound:Stop()
			end
		elseif d == decks[live] then
			weight = math.clamp((os.clock() - d.startedAt) / FADE, 0, 1)
		else
			weight = 0
		end
		d.sound.Volume = gain * weight
		d.eq.HighGain = -30 * muffle
		d.eq.MidGain = -12 * muffle
		d.sound.RollOffMinDistance += (near - d.sound.RollOffMinDistance) * math.min(1, dt * 0.5)
	end
end

function PartyMusic.start()
	buildToast()
	lawn =
		workspace:WaitForChild("Town"):WaitForChild("PartyHouse"):WaitForChild("Lawn") :: BasePart
	emitter = Ui.make("Part", {
		Name = "PartyEmitter",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Transparency = 1,
		Size = Vector3.one,
		CFrame = (lawn :: BasePart).CFrame,
		Parent = workspace,
	}) :: BasePart
	for i = 1, 2 do
		local sound = Ui.make("Sound", {
			Name = "PartyDeck" .. i,
			Volume = 0,
			RollOffMode = Enum.RollOffMode.InverseTapered,
			RollOffMinDistance = NEAR_DAY,
			RollOffMaxDistance = 1000,
			Parent = emitter,
		}) :: Sound
		local eq = Ui.make("EqualizerSoundEffect", {
			LowGain = 0,
			MidGain = 0,
			HighGain = 0,
			Parent = sound,
		}) :: EqualizerSoundEffect
		decks[i] = { sound = sound, eq = eq, track = nil, startedAt = 0, fadingSince = nil }
	end
	play(decks[live])
	-- Becoming a partier mid-song: show what's on.
	player:GetAttributeChangedSignal("Team"):Connect(function()
		if isPartier() and current and ReplicatedStorage:GetAttribute("Phase") == "Night" then -- gave in
			PartyMusic.showNowPlaying(current)
		end
	end)
	-- A Bass Drop temptation turns the party up through the wall for its window.
	local temptation =
		ReplicatedStorage:WaitForChild("RhythmRemotes"):WaitForChild("Temptation") :: RemoteEvent
	temptation.OnClientEvent:Connect(function(_id: number, kind: string, window: number)
		if kind == "BassDrop" then
			bassDropUntil = os.clock() + window
		end
	end)
	-- Dawn: trainers hear the party again, so show what's on.
	ReplicatedStorage:GetAttributeChangedSignal("Phase"):Connect(function()
		if ReplicatedStorage:GetAttribute("Phase") == "Dawn" and not isPartier() and current then
			PartyMusic.showNowPlaying(current)
		end
	end)
	RunService.Heartbeat:Connect(step)
end

-- The give-in cutscene swells the party in at once.
function PartyMusic.swell()
	level = math.max(level, 1)
end

return PartyMusic
