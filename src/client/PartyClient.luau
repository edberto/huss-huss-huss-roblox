--!strict
-- Partier screen (ability buttons, party points, marker on the nearest trainer in range) and
-- what a trainer sees when tempted: Invite flyer, Speaker fake beats, Dance battle border.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Night = require(ReplicatedStorage.Shared.Night)
local StationFx = require(script.Parent.StationFx)
local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("RhythmRemotes")
local abilityEvent = remotes:WaitForChild("PartyAbility") :: RemoteEvent
local effectEvent = remotes:WaitForChild("PartyEffect") :: RemoteEvent

local C = Ui.colors
local make, corner, label = Ui.make, Ui.corner, Ui.label

local BUTTONS = {
	{ ability = "Invite", name = "Invite", color = C.pink },
	{ ability = "Speaker", name = "Speaker", color = C.orange },
	-- Shown as Dance-Off so it isn't confused with the DANCE emote button.
	{ ability = "Dance", name = "Dance-Off", color = C.purple },
}

local PartyClient = {}

-- A trainer is a player, or an NPC trainer's model (workspace.Npcs, "NpcTrainer" attribute).
type Target = Player | Model
local function rootOf(target: Target): BasePart?
	local character = if target:IsA("Player") then target.Character else target
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end
local function nameOf(target: Target): string
	return if target:IsA("Player") then target.DisplayName else target.Name
end

-- Nearest trainer within `range` (default: ability range), or nil.
local function nearestTrainer(range: number?): Target?
	local mine = rootOf(player)
	if not mine then
		return nil
	end
	local candidates: { Target } = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and other:GetAttribute("Team") == "Trainer" then
			table.insert(candidates, other)
		end
	end
	local npcs = workspace:FindFirstChild("Npcs")
	for _, model in if npcs then npcs:GetChildren() else {} do
		if model:IsA("Model") and model:GetAttribute("NpcTrainer") == true then
			table.insert(candidates, model)
		end
	end
	local best, bestDistance = nil, range or Night.abilityRange
	for _, candidate in candidates do
		local root = rootOf(candidate)
		local distance = if root then (root.Position - mine.Position).Magnitude else math.huge
		if distance <= bestDistance then
			best, bestDistance = candidate, distance
		end
	end
	return best
end

function PartyClient.start()
	local gui = make("ScreenGui", {
		Name = "PartyScreens",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 4,
		Parent = player:WaitForChild("PlayerGui"),
	})

	-- Partier view ----------------------------------------------------------------------------
	local partierView = make(
		"Frame",
		{ BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = gui }
	)
	-- Under the Huss pill, top right (top left belongs to Roblox's buttons and the side menu).
	local pointsLabel = label({
		AnchorPoint = Vector2.new(1, 0),
		BackgroundColor3 = C.partyWall,
		BackgroundTransparency = 0,
		Position = UDim2.new(1, -16, 0, 62),
		Size = UDim2.fromOffset(290, 28),
		TextColor3 = C.pink,
		Parent = partierView,
	}, {
		corner(10),
		make("UIPadding", { PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5) }),
	})
	local pointsScale = make("UIScale", { Parent = pointsLabel })
	-- Below the Huss pill, and below the friend bonus chip when it shows (RhythmClient).
	local function placePoints()
		local s = Ui.hudScale()
		local friends = (tonumber(player:GetAttribute("FriendsHere")) or 0) > 0
		pointsScale.Scale = s
		pointsLabel.Position = UDim2.new(1, -16, 0, (8 + 46 + 8 + (if friends then 32 else 0)) * s)
	end
	Ui.onResize(placePoints)
	player:GetAttributeChangedSignal("FriendsHere"):Connect(placePoints)
	-- Just above the DANCE button, bottom centre.
	local hint = label({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.925, -22),
		Size = UDim2.fromOffset(420, 20),
		Text = "Walk up to a trainer, then tap an ability",
		TextColor3 = Color3.fromHex("B4B2A9"),
		Parent = partierView,
	})
	local buttonRow = make("Frame", {
		AnchorPoint = Vector2.new(1, 1),
		BackgroundTransparency = 1,
		-- On phones, sit above the jump button.
		Position = UDim2.new(1, -16, 1, if UserInputService.TouchEnabled then -150 else -16),
		Size = UDim2.fromScale(0.42, 0.2),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		Parent = partierView,
	}, {
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0.04, 0),
		}),
	})
	local readyAt: { [string]: number } = {}
	local buttons: { [string]: TextButton } = {}
	for i, spec in BUTTONS do
		local button = make("TextButton", {
			BackgroundColor3 = spec.color,
			FontFace = Ui.font,
			LayoutOrder = i,
			Size = UDim2.fromScale(1, 1),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			Text = spec.name,
			TextColor3 = C.cream,
			TextScaled = true,
			Parent = buttonRow,
		}, {
			corner(),
			make(
				"UIStroke",
				{ Color = C.cream, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }
			),
			make("UIPadding", {
				PaddingTop = UDim.new(0.3, 0),
				PaddingBottom = UDim.new(0.3, 0),
				PaddingLeft = UDim.new(0.12, 0),
				PaddingRight = UDim.new(0.12, 0),
			}),
		})
		buttons[spec.ability] = button
		local function use()
			local target = nearestTrainer()
			if not target or os.clock() < (readyAt[spec.ability] or 0) then
				return
			end
			readyAt[spec.ability] = os.clock() + Night.abilities[spec.ability].cooldown
			abilityEvent:FireServer(spec.ability, target)
		end
		button.Activated:Connect(use)
		Ui.bind(
			button,
			{ ({ Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.R })[i] },
			{ ({ Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonY, Enum.KeyCode.ButtonB })[i] },
			use
		)
	end

	-- Marker over the nearest trainer in range.
	local marker = make("BillboardGui", {
		AlwaysOnTop = true,
		Size = UDim2.fromOffset(230, 30),
		StudsOffset = Vector3.new(0, 4, 0),
		Enabled = false,
		Parent = gui,
	})
	local markerText = label({
		BackgroundColor3 = C.navy,
		BackgroundTransparency = 0,
		Size = UDim2.fromScale(1, 1),
		TextColor3 = C.pink,
		Parent = marker,
	}, {
		corner(10),
		make(
			"UIStroke",
			{ Color = C.pink, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }
		),
		make("UIPadding", { PaddingTop = UDim.new(0.15, 0), PaddingBottom = UDim.new(0.15, 0) }),
	})

	RunService.Heartbeat:Connect(function()
		local isPartier = player:GetAttribute("Team") == "Partier"
			and ReplicatedStorage:GetAttribute("Phase") == "Night"
		partierView.Visible = isPartier
		if not isPartier then
			marker.Enabled = false
			return
		end
		local endsAt = tonumber(ReplicatedStorage:GetAttribute("PhaseEnds")) or 0
		pointsLabel.Text = `Partier · {math.floor(
			tonumber(player:GetAttribute("PartyPoints")) or 0
		)} party pts · dawn in {Ui.countdown(endsAt)}`
		local target = nearestTrainer()
		-- Nobody in range: point at the nearest trainer anywhere, so a quiet server still shows
		-- a partier where to go (most new players quit while waiting for Dawn).
		local far = if target then nil else nearestTrainer(math.huge)
		local shown = target or far
		marker.Enabled = shown ~= nil
		if shown then
			marker.Adornee = rootOf(shown)
			local mine, theirs = rootOf(player), rootOf(shown)
			local metres = if mine and theirs
				then math.floor((theirs.Position - mine.Position).Magnitude * 0.28)
				else 0
			markerText.Text = if target
				then `{nameOf(shown)} · in range`
				else `DRAG IN {string.upper(nameOf(shown))} · {metres} m`
			markerText.TextColor3 = if target then C.pink else C.gold
		end
		-- The marker can be behind the camera, so the hint names the way too.
		hint.Text = if target
			then "Run into them to TAG, or tap an ability!"
			elseif far then `Nearest trainer: {nameOf(far)} · run in and tag them`
			else "Everyone gave in · party till dawn!"
		for _, spec in BUTTONS do
			local left = math.ceil((readyAt[spec.ability] or 0) - os.clock())
			local button = buttons[spec.ability]
			button.Text = if left > 0 then `{left} s` else spec.name
			button.BackgroundColor3 = if left > 0 or not target then C.panel else spec.color
		end
	end)

	-- Trainer effects -------------------------------------------------------------------------
	-- The Invite flyer covers the beat track until it times out, or until you toss it (tap it,
	-- E, or X on a controller).
	local flyer = make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		AutoButtonColor = false,
		BackgroundColor3 = C.gold,
		FontFace = Ui.font,
		Position = UDim2.fromScale(0.42, 0.48),
		Rotation = -8,
		Size = UDim2.fromScale(0.46, 0.46), -- big: it covers part of the screen until tossed
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		Text = "",
		Visible = false,
		ZIndex = 30,
		Parent = gui,
	}, {
		corner(10),
		make(
			"UIStroke",
			{ ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = C.partyWall, Thickness = 5 }
		),
		label({
			FontFace = Ui.font,
			Position = UDim2.fromScale(0.08, 0.1),
			Size = UDim2.fromScale(0.84, 0.55),
			Text = "PARTY\nTONIGHT",
			TextColor3 = C.partyWall,
			ZIndex = 31,
		}),
		label({
			BackgroundColor3 = C.partyWall,
			BackgroundTransparency = 0,
			Position = UDim2.fromScale(0.08, 0.72),
			Size = UDim2.fromScale(0.84, 0.16),
			Text = "TAP ME TO REMOVE",
			TextColor3 = C.gold,
			ZIndex = 31,
		}, { corner(6) }),
	})
	local function tossFlyer()
		flyer.Visible = false
	end
	-- NightScreens' E-spam lock ignores presses aimed at the flyer.
	flyer:GetPropertyChangedSignal("Visible"):Connect(function()
		player:SetAttribute("FlyerUp", flyer.Visible)
	end)
	flyer.Activated:Connect(tossFlyer)
	Ui.bind(flyer, { Enum.KeyCode.E }, { Enum.KeyCode.ButtonX }, tossFlyer)
	-- Speaker: fake pink circles with closing rings, like real notes (RhythmClient), between
	-- the real ones and at their own spots. Tapping them does nothing; tapping the real button
	-- off-beat is a miss, which is the trap.
	local fakeDots: { Frame } = {}
	local fakeRings: { UIScale } = {}
	for i = 1, 2 do
		fakeRings[i] = make("UIScale", {})
		fakeDots[i] = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = C.pink,
			Size = UDim2.fromScale(0.2, 0.2),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			Visible = false,
			ZIndex = 4,
			Parent = gui,
		}, {
			corner(),
			make("UIStroke", { Color = C.partyWall, Thickness = 4 }),
			label({
				FontFace = Ui.font,
				Size = UDim2.fromScale(1, 1),
				Text = "X",
				TextColor3 = Color3.new(1, 1, 1),
			}),
			make("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundTransparency = 1,
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(1, 1),
			}, { corner(), make("UIStroke", { Color = C.pink, Thickness = 4 }), fakeRings[i] }),
		})
	end
	local fakeWarning = label({
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = C.pink,
		BackgroundTransparency = 0,
		Position = UDim2.fromScale(0.5, 0.15),
		Size = UDim2.fromOffset(300, 34),
		Text = "PINK = FAKE! Don't tap them",
		TextColor3 = Color3.new(1, 1, 1),
		Visible = false,
		Parent = gui,
	}, {
		corner(10),
		make("UIPadding", { PaddingTop = UDim.new(0.15, 0), PaddingBottom = UDim.new(0.15, 0) }),
	})
	local danceBorder = make("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = gui,
	}, { make("UIStroke", { Color = C.pink, Thickness = 8 }) })
	local danceBanner = label({
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = C.purple,
		BackgroundTransparency = 0,
		Position = UDim2.fromScale(0.5, 0.22),
		Size = UDim2.fromOffset(300, 34),
		Text = "Dance battle! Keep hitting",
		Visible = false,
		Parent = gui,
	}, {
		corner(10),
		make("UIPadding", { PaddingTop = UDim.new(0.15, 0), PaddingBottom = UDim.new(0.15, 0) }),
	})

	-- Tag feedback (server Party: Night.tag), for both sides of a tag. Lower middle: the top is
	-- where temptation prompts, the LOCKED IN line and the run banner live.
	local tagWord = Ui.shout({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.64),
		Size = UDim2.fromScale(0.5, 0.08),
		Text = "",
		Thickness = 4,
		Visible = false,
		ZIndex = 20,
		Parent = gui,
	})
	local tagShown, toldShield = 0, false
	local function tagFlash(text: string, color: Color3)
		tagShown += 1
		local shown = tagShown
		tagWord.Text = text
		tagWord.TextColor3 = color
		tagWord.Visible = true
		task.delay(1.6, function()
			if tagShown == shown then
				tagWord.Visible = false
			end
		end)
	end

	local speakerUntil = 0
	effectEvent.OnClientEvent:Connect(function(ability: string, duration: number, extra: any)
		if ability == "Shockwave" then
			local hit = tonumber(duration) or 0 -- the server sends the partiers hit as the duration
			tagFlash(
				if hit > 0
					then `HUSS! BLASTED {hit} +{hit * Night.shockwave.points}`
					else `HUSS! {Night.shockwave.combo} IN A ROW`,
				C.pink
			)
			StationFx.play("huss6")
		elseif ability == "Blasted" then
			-- We own our character, so the knockback is ours to apply.
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and typeof(extra) == "Vector3" then
				local away = (root.Position - extra) * Vector3.new(1, 0, 1)
				local dir = if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis
				root.AssemblyLinearVelocity = dir * 70 + Vector3.new(0, 35, 0)
			end
			tagFlash(`BLASTED! NO TAGS FOR {duration}s`, C.pink)
			StationFx.play("thud")
		elseif ability == "Tagged" then
			-- The first tag also says how to stop the next one.
			tagFlash(
				if toldShield
					then `TAGGED! -{Night.tag.drain} FOCUS`
					else `TAGGED! Hit {Night.tag.shieldCombo} in a row for a shield`,
				C.pink
			)
			toldShield = true
			StationFx.play("thud")
		elseif ability == "TagHit" then
			tagFlash(`TAGGED! +{Night.tag.points}`, C.gold)
			StationFx.play("clap")
		elseif ability == "TagBlocked" then
			tagFlash("BLOCKED! STREAK SHIELD", Color3.fromHex("50DCFF"))
			StationFx.play("clank")
		elseif ability == "Invite" then
			flyer.Visible = true
			task.delay(duration, function()
				flyer.Visible = false
			end)
		elseif ability == "Speaker" then
			speakerUntil = os.clock() + duration
			fakeWarning.Visible = true
			task.delay(duration, function()
				fakeWarning.Visible = os.clock() < speakerUntil
			end)
		elseif ability == "Dance" then
			danceBorder.Visible = true
			danceBanner.Visible = true
			task.delay(duration, function()
				danceBorder.Visible = false
				danceBanner.Visible = false
			end)
		end
	end)

	-- The run to the next circuit station needs a clear view: no leftover temptations.
	player:GetAttributeChangedSignal("RunTo"):Connect(function()
		if player:GetAttribute("RunTo") ~= nil then
			tossFlyer()
			speakerUntil = 0
			fakeWarning.Visible = false
			danceBorder.Visible = false
			danceBanner.Visible = false
		end
	end)

	-- Fake beats sit a quarter beat off the real ones (between notes on every station), sliding at
	-- the same speed, and you hear them.
	local fakeHeard = math.huge
	RunService.RenderStepped:Connect(function()
		local active = os.clock() < speakerUntil
		local startTime, bpm = player:GetAttribute("BeatStart"), player:GetAttribute("BeatBpm")
		for _, dot in fakeDots do
			dot.Visible = false
		end
		if not active or typeof(startTime) ~= "number" or typeof(bpm) ~= "number" then
			fakeHeard = math.huge -- first frame of the next Speaker only arms it
			return
		end
		local now = workspace:GetServerTimeNow()
		local interval = 60 / bpm
		-- One fake every other beat (every beat was too much).
		local half = math.floor(((now - startTime) / interval - 0.25) / 2)
		if half > fakeHeard then
			StationFx.play("kick", 1.15)
		end
		fakeHeard = half
		-- Each fake is due a quarter beat after every other beat, its ring closing over 2 beats.
		local first = math.ceil(((now - startTime) / interval - 0.25) / 2) * 2
		for i, dot in fakeDots do
			local due = startTime + (first + 2 * (i - 1) + 0.25) * interval
			local ahead = due - now
			if ahead >= 0 and ahead <= interval * 2 then
				local rng = Random.new(math.floor(due * 1000))
				dot.Position =
					UDim2.fromScale(rng:NextNumber(0.34, 0.74), rng:NextNumber(0.34, 0.58))
				fakeRings[i].Scale = 1 + ahead / interval
				dot.Visible = true
			end
		end
	end)
end

return PartyClient
