--!strict
-- Effects every station shares: sounds, the "huss" bubble, the hand position, and the
-- "ahh almost almost" moment (bubble + camera punch, at most once every 20 s).
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer

-- huss1-6 and almost: our own recordings (assets/audio). 1-3 and 4-6 are each one "huss huss huss" phrase.
-- The rest are Creator Store sound effects (free to use in experiences).
local SOUND_IDS = {
	huss1 = "rbxassetid://90960262508418",
	huss2 = "rbxassetid://71869590388356",
	huss3 = "rbxassetid://116677625462859",
	huss4 = "rbxassetid://96533280196463",
	huss5 = "rbxassetid://71587162942892",
	huss6 = "rbxassetid://97272623021431",
	almost = "rbxassetid://71905871777804", -- our "ahh almost almost"
	-- Training music, one track per station: ElevenLabs Music (paid Starter plan, commercial
	-- licence), cut to 32-bar loops at 100 BPM that start on the beat (assets/audio/music_*.ogg).
	music_Basketball = "rbxassetid://83928609767873",
	music_Gym = "rbxassetid://123830177190736",
	music_Burgers = "rbxassetid://117870652959833",
	bounce = "rbxassetid://377958030", -- basketball bounce
	rim = "rbxassetid://81912260477958", -- brick rim hit
	clank = "rbxassetid://9116717775", -- Pro Sound Effects: metal knock
	wrap = "rbxassetid://9117410302", -- Pro Sound Effects: cellophane crunch
	thud = "rbxassetid://9119342958", -- Pro Sound Effects: muted thud
	kick = "rbxassetid://128535338677323", -- the beat: our punchy kick, audible on phone speakers
	clap = "rbxassetid://9114771714", -- Pro Sound Effects: hand slap claps; skill beats
	tempo = "rbxassetid://9113551773", -- Pro Sound Effects: boom thump; "TEMPO UP!"
}

-- The Burgers track is about 2 dB louder than the other two.
local VOLUMES =
	{ kick = 0.6, clap = 0.9, music_Basketball = 0.5, music_Gym = 0.5, music_Burgers = 0.4 }
-- The training groove; Settings → BEAT scales these (player attribute "Vol_beat", 0-2) and
-- SOUNDS scales the rest: the voice and effects ("Vol_sfx").
local BEAT =
	{ kick = true, clap = true, music_Basketball = true, music_Gym = true, music_Burgers = true }
local MUSIC_BPM, MUSIC_LOOP = 100, 76.8 -- 32 bars at 100 BPM

local ALMOST_COOLDOWN = 20

local StationFx = {}

-- What every station module's start() returns.
export type Station = {
	onResult: (grade: string, skill: boolean) -> (),
	setActive: (boolean) -> (),
	destroy: () -> (), -- the owner left
}

local sounds: { [string]: Sound } = {}
for name, id in SOUND_IDS do
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = id
	VOLUMES[name] = VOLUMES[name] or if string.find(name, "^huss") then 0.6 else 0.7
	sound.Parent = SoundService
	sounds[name] = sound
end
local function applyVolumes()
	local beat = tonumber(player:GetAttribute("Vol_beat")) or 1
	local sfx = tonumber(player:GetAttribute("Vol_sfx")) or 1
	for name, sound in sounds do
		sound.Volume = VOLUMES[name] * if BEAT[name] then beat else sfx
	end
end
player:GetAttributeChangedSignal("Vol_beat"):Connect(applyVolumes)
player:GetAttributeChangedSignal("Vol_sfx"):Connect(applyVolumes)
applyVolumes()

function StationFx.play(name: string, pitch: number?)
	local sound = sounds[name]
	if sound then
		sound.PlaybackSpeed = pitch or 1
		SoundService:PlayLocalSound(sound)
	end
end

-- Plays `station`'s track `beats` beats in, sped up to `bpm`; nil (or no beat yet) stops it.
-- Re-seeks only when it drifts off the beat clock, so it plays smoothly in between.
function StationFx.music(station: string?, beats: number, bpm: number)
	local want = if station and beats >= 0 then sounds[`music_{station}`] else nil
	for name, sound in sounds do
		if sound ~= want and sound.IsPlaying and string.find(name, "^music_") then
			sound:Stop()
		end
	end
	if not want then
		return
	end
	want.Looped = true
	want.PlaybackSpeed = bpm / MUSIC_BPM
	local at = (beats * 60 / MUSIC_BPM) % MUSIC_LOOP
	local off = math.abs(want.TimePosition - at)
	if not want.IsPlaying then
		want.TimePosition = at
		want:Play()
	elseif math.min(off, MUSIC_LOOP - off) > 0.12 then
		want.TimePosition = at
	end
end

-- Over the head: a "HUSS!" pop per hit (each one lands at a slightly different spot and angle,
-- so a run of hits stacks up like comic sound effects) and the big "ahh almost almost" bubble.
-- PlayerGui clears the BillboardGui when the character respawns (every Dusk), so it's rebuilt
-- whenever it's gone; reusing the destroyed one errored and stopped every station's hit
-- animation after the first night.
local bubble: BillboardGui, bubbleText: TextLabel
local function newBubble()
	bubble = Instance.new("BillboardGui")
	bubble.Size = UDim2.fromOffset(240, 120)
	bubble.StudsOffset = Vector3.new(0, 3.6, 0)
	bubble.AlwaysOnTop = true
	bubble.ResetOnSpawn = false
	bubbleText = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Ui.colors.cream,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(170, 48),
		TextColor3 = Ui.colors.navy,
		TextTransparency = 1,
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = bubble,
	}, { Ui.make("UICorner", { CornerRadius = UDim.new(0.4, 0) }) })
end
newBubble()

local function attach()
	local ok = pcall(function()
		bubble.Parent = player:FindFirstChildOfClass("PlayerGui")
	end)
	if not ok then
		newBubble()
		bubble.Parent = player:FindFirstChildOfClass("PlayerGui")
	end
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	bubble.Adornee = head or (character and character.PrimaryPart)
end

function StationFx.say(text: string)
	attach()
	bubbleText.Text = text
	bubbleText.TextTransparency = 0
	bubbleText.BackgroundTransparency = 0
	local fade = TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(bubbleText, fade, { TextTransparency = 1, BackgroundTransparency = 1 })
		:Play()
end

local POP_COLORS = { Color3.fromHex("FFD75A"), Color3.new(1, 1, 1), Color3.fromHex("3DFFB0") }
-- One "HUSS!": pops in at a random spot near the middle with a slight tilt, drifts up, fades.
function StationFx.pop()
	attach()
	local label = Ui.shout({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(
			0.5 + (math.random() - 0.5) * 0.4,
			0.5 + (math.random() - 0.5) * 0.4
		),
		Rotation = math.random(-14, 14),
		Size = UDim2.fromOffset(110, 40),
		Text = "HUSS!",
		TextColor3 = POP_COLORS[math.random(#POP_COLORS)],
		Thickness = 3,
		Parent = bubble,
	})
	local scale = Ui.make("UIScale", { Scale = 0.4, Parent = label })
	local stroke = label:FindFirstChildOfClass("UIStroke") :: UIStroke
	TweenService:Create(scale, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	local fade = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.15)
	TweenService:Create(label, fade, {
		TextTransparency = 1,
		Position = label.Position - UDim2.fromScale(0, 0.12),
	}):Play()
	TweenService:Create(stroke, fade, { Transparency = 1 }):Play()
	task.delay(0.75, label.Destroy, label)
end

-- "MISS!" over another trainer's head, so partiers see their distraction landed. A local
-- billboard inside their Head (like the VIP tag), so it goes away with the character.
function StationFx.missOver(who: Player)
	local head = who.Character and who.Character:FindFirstChild("Head")
	if not head then
		return
	end
	local board = head:FindFirstChild("MissBoard") :: BillboardGui?
	if not board then
		board = Ui.make("BillboardGui", {
			Name = "MissBoard",
			Size = UDim2.fromOffset(160, 90),
			StudsOffset = Vector3.new(0, 3.2, 0),
			AlwaysOnTop = true,
			MaxDistance = 120,
			Parent = head,
		})
	end
	local label = Ui.shout({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5 + (math.random() - 0.5) * 0.3, 0.6),
		Rotation = math.random(-14, 14),
		Size = UDim2.fromOffset(110, 40),
		Text = "MISS!",
		TextColor3 = Color3.fromHex("FF4D6D"),
		Thickness = 3,
		Parent = board,
	})
	local scale = Ui.make("UIScale", { Scale = 0.4, Parent = label })
	local stroke = label:FindFirstChildOfClass("UIStroke") :: UIStroke
	TweenService:Create(scale, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	local fade = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.2)
	TweenService:Create(label, fade, {
		TextTransparency = 1,
		Position = label.Position - UDim2.fromScale(0, 0.25),
	}):Play()
	TweenService:Create(stroke, fade, { Transparency = 1 }):Play()
	task.delay(0.85, label.Destroy, label)
end
-- The meme rhythm: three hits each say one "huss", the fourth says the whole "huss huss huss"
-- at once. Takes 1-3 and 4-6 are two recordings of the phrase; each round of four uses one for
-- the singles and the other for the phrase, then they swap. While the phrase plays, the next
-- hit keeps quiet (its pop still shows) so voices don't pile up. A pause over 1.5 s starts over.
local PHRASE_GAP = 0.16 -- takes are ~0.2 s; tight so the phrase ends before the next bar starts
local hits, round, lastHuss, quietUntil = 0, 0, -math.huge, 0
function StationFx.huss()
	local now = os.clock()
	if now - lastHuss > 1.5 then
		hits = 0
	end
	lastHuss = now
	hits += 1
	local singles = if round % 2 == 0 then 0 else 3 -- take offset for this round's singles
	if hits <= 3 then
		if now >= quietUntil then
			StationFx.play("huss" .. singles + hits)
		end
		StationFx.pop()
		return
	end
	local phrase = 3 - singles
	for k = 1, 3 do
		task.delay((k - 1) * PHRASE_GAP, function()
			StationFx.play("huss" .. phrase + k)
			StationFx.pop()
		end)
	end
	quietUntil = now + 2 * PHRASE_GAP + 0.05 -- until the last take has started
	hits, round = 0, round + 1
end

local lastAlmost = -math.huge
-- A near miss on the skill move. Rate-limited so it stays funny.
function StationFx.almost()
	if os.clock() - lastAlmost < ALMOST_COOLDOWN then
		return
	end
	lastAlmost = os.clock()
	StationFx.play("almost")
	StationFx.say("ahh almost almost")
	local camera = workspace.CurrentCamera
	local punch = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true)
	TweenService:Create(camera, punch, { FieldOfView = camera.FieldOfView - 8 }):Play()
end

-- Just below the right hand, or in front of the player's right side for avatars without one.
function StationFx.handPosition(who: Player?): Vector3?
	local character = (who or player).Character
	local hand = character
		and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hand and hand:IsA("BasePart") then
		local at = hand.Position - Vector3.new(0, hand.Size.Y / 2 + 0.6, 0)
		-- Avatars whose hands hang near the floor would hold the ball under the driveway.
		local floor = if root then root.Position.Y - 2 else at.Y
		return Vector3.new(at.X, math.max(at.Y, floor), at.Z)
	end
	if not root then
		return nil
	end
	return (root.CFrame * CFrame.new(1.6, -0.6, -1.4)).Position
end

function StationFx.rootCFrame(who: Player?): CFrame?
	local character = (who or player).Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and root.CFrame
end

-- What a station module uses: where the owner's hand and body are, plus the voice and sounds.
-- Your own stations get the real ones; another trainer's stations (replayed on your screen) stay
-- silent so a full street doesn't drown out your own beat.
export type Fx = {
	handPosition: () -> Vector3?,
	rootCFrame: () -> CFrame?,
	huss: () -> (),
	play: (name: string, pitch: number?) -> (),
	almost: () -> (),
}
local function silent() end
function StationFx.forPlayer(who: Player): Fx
	local mine = who == player
	return {
		handPosition = function()
			return StationFx.handPosition(who)
		end,
		rootCFrame = function()
			return StationFx.rootCFrame(who)
		end,
		huss = if mine then StationFx.huss else silent,
		play = if mine then StationFx.play else silent :: any,
		almost = if mine then StationFx.almost else silent,
	}
end

return StationFx
