--!strict
-- Practice screen: focus bar, night clock, points, beat track, tap button, hit words.
-- Draws the beat from the server clock and sends tap times; the server judges every tap.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local BeatClock = require(ReplicatedStorage.Shared.BeatClock)
local Night = require(ReplicatedStorage.Shared.Night)
local Products = require(ReplicatedStorage.Shared.Products)
local Progress = require(ReplicatedStorage.Shared.Progress)
local Score = require(ReplicatedStorage.Shared.Score)
local StationFx = require(script.Parent.StationFx)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("RhythmRemotes")
local tapEvent = remotes:WaitForChild("Tap") :: RemoteEvent
local resultEvent = remotes:WaitForChild("Result") :: RemoteEvent

local Ui = require(script.Parent.Ui)
local NAVY, CREAM, AMBER = Ui.colors.navy, Ui.colors.cream, Ui.colors.amber
local ORANGE, MINT, PINK = Ui.colors.orange, Ui.colors.mint, Ui.colors.pink

local GRADE_STYLE = {
	Perfect = { text = "PERFECT", color = MINT },
	Good = { text = "GOOD", color = CREAM },
	Almost = { text = "ALMOST…", color = AMBER },
	Miss = { text = "MISS", color = PINK },
}

local BEATS_SHOWN = 4 -- beats visible ahead of the hit ring

local RhythmClient = {}

local make, corner, label = Ui.make, Ui.corner, Ui.label

function RhythmClient.start()
	local gui = make("ScreenGui", {
		Name = "HussHud",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})

	local BLACK = Color3.new(0, 0, 0)
	local function stroke(thickness: number): UIStroke
		return make("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = BLACK,
			Thickness = thickness,
		})
	end
	local function gradient(top: string, bottom: string): UIGradient
		return make("UIGradient", {
			Color = ColorSequence.new(Color3.fromHex(top), Color3.fromHex(bottom)),
			Rotation = 90,
		})
	end

	-- Top bar: moon + night clock. The top-left corner belongs to Roblox's menu buttons, so it
	-- sits in the middle. The focus meter sits on top of the beat track (placed below).
	local clock = Ui.shout({
		LayoutOrder = 2,
		Size = UDim2.fromOffset(104, 30),
		Text = "",
		Thickness = 2.5,
	})
	local focusFill = make(
		"Frame",
		{ BackgroundColor3 = Color3.fromHex("46EBA0"), Size = UDim2.fromScale(1, 1) },
		{
			corner(),
			make("Frame", { -- gloss
				BackgroundColor3 = Color3.new(1, 1, 1),
				BackgroundTransparency = 0.45,
				Position = UDim2.fromScale(0.03, 0.12),
				Size = UDim2.fromScale(0.94, 0.28),
			}, { corner() }),
		}
	)
	local focusText = Ui.label({
		Size = UDim2.fromScale(1, 1),
		Text = "FOCUS 100",
		TextColor3 = NAVY,
		ZIndex = 3,
	}, { make("UIPadding", { PaddingTop = UDim.new(0.12, 0), PaddingBottom = UDim.new(0.12, 0) }) })
	local focusBar = make("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		BackgroundColor3 = Color3.fromHex("140C28"),
		Position = UDim2.fromOffset(14, -10),
		Size = UDim2.new(0.6, 0, 0, 40),
	}, {
		corner(),
		stroke(3),
		focusFill,
		focusText,
		Ui.label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(0, 20),
			Rotation = -8,
			Size = UDim2.fromOffset(38, 46),
			Text = "⚡",
			TextColor3 = Color3.fromHex("FFE63C"),
			ZIndex = 4,
		}),
	})
	local topBar = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(0, 46),
		Visible = false,
		Parent = gui,
	}, {
		corner(),
		stroke(3),
		gradient("3C2878", "1E1446"),
		make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 14) }),
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
		Ui.label({ LayoutOrder = 1, Size = UDim2.fromOffset(30, 30), Text = "🌙" }),
		clock,
	})
	-- The night streak (Streak.luau): "🔥 7" = tonight is your 7th night in a row. From night 2.
	local streakChip = make("Frame", {
		BackgroundColor3 = Color3.fromHex("FF6B1A"),
		LayoutOrder = 3,
		Size = UDim2.fromOffset(64, 30),
		Visible = false,
		Parent = topBar,
	}, {
		corner(),
		stroke(2),
	})
	local streakText = Ui.shout({
		Size = UDim2.fromScale(1, 1),
		Text = "",
		Thickness = 2,
		Parent = streakChip,
	})
	make("UIPadding", {
		PaddingTop = UDim.new(0.16, 0),
		PaddingBottom = UDim.new(0.1, 0),
		Parent = streakText,
	})
	local function refreshStreak()
		local tonight = (tonumber(player:GetAttribute("SessionNights")) or 0) + 1
		streakChip.Visible = tonight >= 2
		streakText.Text = `🔥 {tonight}`
	end
	player:GetAttributeChangedSignal("SessionNights"):Connect(refreshStreak)
	refreshStreak()
	-- Phones: shrink, and keep clear of Roblox's own top-left buttons and the Huss pill. Centred
	-- on the screen when there's room; otherwise centred in the gap; otherwise a row lower.
	local topScale = make("UIScale", { Parent = topBar })
	local function placeTopBar()
		local s = Ui.hudScale()
		topScale.Scale = s
		local screen = workspace.CurrentCamera.ViewportSize
		local width = topBar.AbsoluteSize.X -- already scaled
		local left = Ui.topInsetRight() + 8
		local right = screen.X - (16 + 168 + 8) * s
		if screen.X / 2 - width / 2 >= left and screen.X / 2 + width / 2 <= right then
			topBar.Position = UDim2.new(0.5, 0, 0, 8)
		elseif right - left >= width then
			topBar.Position = UDim2.fromOffset((left + right) / 2, 8)
		else
			topBar.Position = UDim2.new(0.5, 0, 0, math.max(Ui.topInset(), 46 * s + 8) + 6)
		end
	end
	Ui.onResize(placeTopBar)
	topBar:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeTopBar)

	local function refreshFocus()
		local focus = math.clamp(tonumber(player:GetAttribute("Focus")) or 100, 0, 100)
		focusFill.Size = UDim2.fromScale(focus / 100, 1)
		focusFill.BackgroundColor3 = if focus > 35
			then Color3.fromHex("46EBA0")
			else Color3.fromHex("FF5064")
		focusText.Text = `FOCUS {math.round(focus)}`
	end
	player:GetAttributeChangedSignal("Focus"):Connect(refreshFocus)
	refreshFocus()
	-- Under the clock while practising: how long until Dawn, the goal of the night.
	local dawnIn = Ui.shout({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 58),
		Size = UDim2.fromOffset(300, 24),
		Text = "",
		TextColor3 = Color3.fromHex("FFD246"),
		Thickness = 2,
		Visible = false,
		Parent = gui,
	})
	local function refreshClock()
		local text = ReplicatedStorage:GetAttribute("NightClock")
		topBar.Visible = typeof(text) == "string"
			and ReplicatedStorage:GetAttribute("Phase") == "Night"
		clock.Text = if typeof(text) == "string" then text else ""
		local left = math.max(
			0,
			math.floor(
				(tonumber(ReplicatedStorage:GetAttribute("PhaseEnds")) or 0)
					- workspace:GetServerTimeNow()
			)
		)
		-- "5/8": trainers on the street still locked in (players and NPCs), out of the night's.
		local locked = ReplicatedStorage:GetAttribute("LockedIn")
		local still, total = string.match(tostring(locked), "^(%d+)/(%d+)$")
		-- Hidden while a temptation prompt (NightScreens) covers that strip.
		dawnIn.Visible = topBar.Visible and player:GetAttribute("PromptUp") ~= true
		-- Partiers already see the time to dawn in their own status line.
		local trainer = player:GetAttribute("Team") == "Trainer"
		dawnIn.Text = (if still then `{still} OF {total} LOCKED IN` else "")
			.. (if still and trainer then " · " else "")
			.. (if trainer then string.format("DAWN IN %d:%02d", left // 60, left % 60) else "")
	end
	ReplicatedStorage:GetAttributeChangedSignal("NightClock"):Connect(refreshClock)
	ReplicatedStorage:GetAttributeChangedSignal("LockedIn"):Connect(refreshClock)
	player:GetAttributeChangedSignal("PromptUp"):Connect(refreshClock)
	ReplicatedStorage:GetAttributeChangedSignal("Phase"):Connect(refreshClock)
	refreshClock()

	-- Top right: Huss total in a gold pill with a coin; pops when it goes up.
	local pointsScale = make("UIScale", {})
	-- Centred in the space right of the coin.
	local points = Ui.shout({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 48, 0.5, 0),
		Size = UDim2.new(1, -58, 0.75, 0),
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Center,
		Thickness = 2.5,
	})
	make(
		"UIPadding",
		{ PaddingTop = UDim.new(0.14, 0), PaddingBottom = UDim.new(0.04, 0), Parent = points }
	)
	local pill = make("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = UDim2.new(1, -16, 0, 8),
		Size = UDim2.fromOffset(168, 46),
		Parent = gui,
	}, {
		corner(),
		stroke(3),
		gradient("FFD246", "EB9614"),
		pointsScale,
		make("Frame", { -- the coin
			AnchorPoint = Vector2.new(0, 0.5),
			BackgroundColor3 = Color3.fromHex("FFF096"),
			Position = UDim2.new(0, 6, 0.5, 0),
			Size = UDim2.fromOffset(36, 36),
		}, {
			corner(),
			stroke(3),
			Ui.label({
				Size = UDim2.fromScale(1, 1),
				FontFace = Ui.display,
				Text = "H",
				TextColor3 = Color3.fromHex("B4640A"),
			}, {
				make(
					"UIPadding",
					{ PaddingTop = UDim.new(0.18, 0), PaddingBottom = UDim.new(0.12, 0) }
				),
			}),
		}),
		points,
	})

	-- Right: the HUSS button, a third of the screen height. Glossy, pulses on every beat
	-- and flashes mint on a hit, pink on a miss.
	local tapScale = make("UIScale", {})
	local tapStroke = stroke(6)
	local tapGlow = make("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = AMBER,
		Thickness = 10,
		Transparency = 0.6,
	})
	local tapButton = make("TextButton", {
		AnchorPoint = Vector2.new(1, 1),
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = UDim2.new(1, -24, 1, -20),
		Size = UDim2.fromScale(0.33, 0.33),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		Text = "",
		Parent = gui,
	}, {
		corner(),
		tapStroke,
		tapScale,
		gradient("FF9632", "E1460A"),
		make("Frame", { -- glow ring just outside the button
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 18, 1, 18),
		}, { corner(), tapGlow }),
		make("Frame", { -- gloss
			AnchorPoint = Vector2.new(0.5, 0),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.72,
			Position = UDim2.fromScale(0.5, 0.07),
			Size = UDim2.fromScale(0.7, 0.36),
		}, { corner() }),
		Ui.shout({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.53),
			Rotation = -5,
			Size = UDim2.fromScale(0.9, 0.36),
			Text = "HUSS",
			Thickness = 5,
		}),
	})
	tapButton.MouseButton1Down:Connect(function()
		TweenService:Create(tapScale, TweenInfo.new(0.06), { Scale = 0.92 }):Play()
	end)
	tapButton.MouseButton1Up:Connect(function()
		TweenService:Create(tapScale, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Scale = 1 })
			:Play()
	end)
	tapButton.MouseLeave:Connect(function()
		tapScale.Scale = 1
	end)

	-- Bottom: beat track. Dots slide right to left into the ring; orange = skill move.
	local track = make("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = UDim2.new(0, 16, 1, -16),
		Size = UDim2.new(0.62, 0, 0, 60),
		BackgroundTransparency = 1, -- osu-style circles now: this only holds the focus meter and combo
		Parent = gui,
	})
	-- Phones: the pill and the track shrink with the rest of the HUD (track width stays 62%).
	local trackScale = make("UIScale", { Parent = track })
	focusBar.Parent = track -- scales with it on phones
	-- Why focus just dropped (server Focus: "FocusHit"), above the bar: a missed note, an ignored
	-- pop-up, a dance-off or a tag. Repeats of the same reason add up while it's showing.
	local lossLabel = Ui.shout({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromOffset(6, -6),
		Size = UDim2.new(1, 0, 0, 26),
		Text = "",
		TextColor3 = PINK,
		TextXAlignment = Enum.TextXAlignment.Left,
		Thickness = 2,
		Visible = false,
		Parent = focusBar,
	})
	local lossReason, lossTotal, lossShown = "", 0, 0
	player:GetAttributeChangedSignal("FocusHit"):Connect(function()
		local reason, amount =
			string.match(tostring(player:GetAttribute("FocusHit")), "^(.-)|([%d%.]+)|")
		if not reason then
			return
		end
		lossTotal = (if lossLabel.Visible and reason == lossReason then lossTotal else 0)
			+ tonumber(amount)
		lossReason = reason
		lossLabel.Text = string.format(
			"-%s FOCUS · %s",
			string.format("%g", math.floor(lossTotal * 10 + 0.5) / 10),
			reason
		)
		lossLabel.Visible = true
		lossShown += 1
		local shown = lossShown
		task.delay(1.5, function()
			if lossShown == shown then
				lossLabel.Visible = false
			end
		end)
	end)
	Ui.onResize(function()
		local s = Ui.hudScale()
		pointsScale.Scale = s
		trackScale.Scale = s
		track.Size = UDim2.new(0.62 / s, 0, 0, 60)
	end)
	local RING_X = 36
	local ringGlow =
		make("UIStroke", { Color = Color3.fromHex("50DCFF"), Thickness = 8, Transparency = 0.5 })
	local ringStroke = make("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 4 })
	make("Frame", { -- the old bar's hit ring: kept for its strokes' colour feedback, not shown
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Position = UDim2.new(0, RING_X, 0.5, 0),
		Size = UDim2.fromOffset(44, 44),
		Visible = false,
		ZIndex = 3,
		Parent = track,
	}, {
		corner(),
		ringStroke,
		make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 10, 1, 10),
		}, { corner(), ringGlow }),
	})
	local combo = label({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -18, 0.5, 0),
		Size = UDim2.fromOffset(70, 22),
		Text = "",
		TextColor3 = Ui.colors.gold,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 3,
		Parent = track,
	})
	-- Faint ticks on every beat, so off-beat notes (Burgers) stay readable.
	local ticks: { Frame } = {}
	for i = 1, BEATS_SHOWN + 2 do
		ticks[i] = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = CREAM,
			BackgroundTransparency = 0.75,
			BorderSizePixel = 0,
			Size = UDim2.new(0, 2, 0.6, 0),
			Visible = false,
			Parent = track,
		})
	end
	local dots: { Frame } = {}
	for i = 1, BEATS_SHOWN + 2 do
		dots[i] = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = CREAM,
			Visible = false,
			ZIndex = 2,
			Parent = track,
		}, {
			corner(),
			make("UIStroke", { Color = BLACK, Thickness = 3 }),
			Ui.label({ Name = "Star", Size = UDim2.fromScale(1, 1), Text = "★", ZIndex = 2 }),
			Ui.label({
				Name = "Key",
				FontFace = Ui.display,
				Size = UDim2.fromScale(1, 1),
				Text = "",
				TextColor3 = NAVY,
				ZIndex = 3,
			}),
		})
	end

	-- Hit word over the player, e.g. PERFECT.
	local hitWord = label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		FontFace = Ui.display,
		Position = UDim2.fromScale(0.5, 0.38),
		Size = UDim2.fromScale(0.3, 0.09),
		Text = "",
		TextTransparency = 1,
		Parent = gui,
	})
	local hitStroke =
		make("UIStroke", { Color = BLACK, Thickness = 4, Transparency = 1, Parent = hitWord })
	-- Medium/Hard: the first few seconds of a night say how to read the circles.
	local modeHint = label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.14), -- above the highest circle (0.18)
		Size = UDim2.fromScale(0.5, 0.05),
		Text = "Each circle is one tap. Hit them in order (1, 2, 3) as each ring closes.",
		Visible = false,
		Parent = gui,
	}, { make("UIStroke", { Color = BLACK, Thickness = 3 }) })

	gui.Parent = player:WaitForChild("PlayerGui")

	-- Top right: saved Huss Points plus what this night has earned so far, as Dawn will pay it
	-- before its bonuses (station bonus, mode, second night x2). Every hit flies a coin into it.
	local sessionPoints = 0
	local function tonightHuss(total: number): number
		local info = Night.stationInfo[player:GetAttribute("Station") :: any]
			or Night.stationInfo.Basketball
		local hp = math.floor(Progress.stationPoints(total, info.bonus) * Progress.hussPerPoint)
		hp = math.floor(
			hp * Night.modeInfo[Night.modeOf(player:GetAttribute("NightMode"))].multiplier
		)
		return if player:GetAttribute("SessionNights") == 1 then hp * 2 else hp
	end
	local function refreshPoints()
		local saved = tonumber(player:GetAttribute("HP")) or 0
		local text = tostring(saved + sessionPoints)
		if text ~= points.Text and points.Text ~= "" then
			local base = Ui.hudScale()
			pointsScale.Scale = base * 1.12
			TweenService
				:Create(pointsScale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = base })
				:Play()
		end
		points.Text = text
	end
	player:GetAttributeChangedSignal("HP"):Connect(refreshPoints)
	refreshPoints()
	local function flyCoin()
		local from = hitWord.AbsolutePosition + hitWord.AbsoluteSize / 2
		local to = pill.AbsolutePosition + Vector2.new(26, pill.AbsoluteSize.Y / 2)
		local coin = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Color3.fromHex("FFD246"),
			Position = UDim2.fromOffset(from.X, from.Y),
			Size = UDim2.fromOffset(24, 24),
			ZIndex = 30,
			Parent = gui,
		}, { corner(), stroke(2) })
		local tween = TweenService:Create(
			coin,
			TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Position = UDim2.fromOffset(to.X, to.Y), Size = UDim2.fromOffset(14, 14) }
		)
		tween.Completed:Once(function()
			coin:Destroy()
			refreshPoints()
		end)
		tween:Play()
	end

	-- Under the pill: the friend bonus, while friends share the server (Products.nightMultiplier).
	local friendChip = Ui.label({
		AnchorPoint = Vector2.new(1, 0),
		BackgroundColor3 = Color3.fromHex("C8287A"),
		BackgroundTransparency = 0,
		Position = UDim2.new(1, 0, 1, 6),
		Size = UDim2.new(1, 0, 0, 26),
		TextColor3 = Color3.new(1, 1, 1),
		Visible = false,
		Parent = pill,
	}, {
		corner(),
		stroke(2.5),
		make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }),
	})
	local function refreshFriends()
		local friends = tonumber(player:GetAttribute("FriendsHere")) or 0
		local bonus =
			math.round(math.min(friends, Products.friendBonusMax) * Products.friendBonus * 100)
		friendChip.Visible = friends > 0
		friendChip.Text =
			`👥 {friends} friend{if friends == 1 then "" else "s"} · +{bonus}% Huss`
	end
	player:GetAttributeChangedSignal("FriendsHere"):Connect(refreshFriends)
	refreshFriends()

	local function flashWord(text: string, color: Color3, seconds: number)
		hitWord.Text = text
		hitWord.TextColor3 = color
		hitWord.TextTransparency = 0
		hitStroke.Transparency = 0
		local fade = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(hitWord, fade, { TextTransparency = 1 }):Play()
		TweenService:Create(hitStroke, fade, { Transparency = 1 }):Play()
	end

	-- Note circles (osu-style): a pool reused every frame.
	local APPROACH_BEATS = 3 -- the ring starts closing this many beats before the note
	local CIRCLE = 0.2 -- circle size off the button, fraction of screen height
	-- Keys and phone Medium/Hard: every note gets its own spot, F notes on the left, J on the right, stepping down the
	-- screen through the bar, so two queued notes are two circles (they used to stack in one spot
	-- and read as one circle with a guide ring).
	local function laneSpot(lane: number, index: number): UDim2
		local k = index % 3 -- Medium/Hard bars have 3 notes
		local x = (if lane == 1 then 0.36 else 0.64) + (if k == 1 then 0.05 else -0.05)
		return UDim2.fromScale(x, 0.34 + 0.13 * k) -- clear of the Dawn countdown above
	end
	type Circle = {
		frame: Frame,
		ring: UIStroke,
		ringScale: UIScale,
		key: TextLabel,
		badge: TextLabel,
		hit: TextButton,
	}
	local circles: { Circle } = {}
	for i = 1, 8 do
		local ring = make("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 4 })
		local ringScale = make("UIScale", {})
		local key = Ui.label({
			FontFace = Ui.display,
			Size = UDim2.fromScale(1, 1),
			Text = "",
			TextColor3 = NAVY,
		}, {
			make(
				"UIPadding",
				{ PaddingTop = UDim.new(0.22, 0), PaddingBottom = UDim.new(0.18, 0) }
			),
		})
		-- Corner badge: the tap order (1 = next) on spread-out circles, or "x2" on the button
		-- when more taps are queued behind the one showing.
		local badge = Ui.label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = NAVY,
			BackgroundTransparency = 0,
			FontFace = Ui.display,
			Position = UDim2.fromScale(0.1, 0.1), -- top-left: the button sits at the right screen edge
			Size = UDim2.fromScale(0.42, 0.42),
			Text = "",
			TextColor3 = CREAM,
			ZIndex = 2,
		}, {
			corner(),
			make(
				"UIPadding",
				{ PaddingTop = UDim.new(0.15, 0), PaddingBottom = UDim.new(0.12, 0) }
			),
		})
		local hit = make("TextButton", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1.5, 1.5),
			Text = "",
			Visible = false,
			ZIndex = 5,
		})
		local frame = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = CREAM,
			Visible = false,
			Parent = gui,
		}, {
			corner(),
			make("UIStroke", { Color = NAVY, Thickness = 4 }),
			key,
			badge,
			hit,
			make("Frame", { -- the approach ring
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundTransparency = 1,
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(1, 1),
			}, { corner(), ring, ringScale }),
		})
		circles[i] = {
			frame = frame,
			ring = ring,
			ringScale = ringScale,
			key = key,
			badge = badge,
			hit = hit,
		}
	end

	-- Tonight's mode (Round sets it when training starts). Medium/Hard on keyboard or controller:
	-- each note needs its own key, F/J or LB/RB. Phones in Medium/Hard: tap the circles themselves.
	local LANE_KEYS = {
		[Enum.KeyCode.F] = 1,
		[Enum.KeyCode.J] = 2,
		[Enum.KeyCode.ButtonL1] = 1,
		[Enum.KeyCode.ButtonR1] = 2,
	}
	local LANE_COLORS = { Color3.fromHex("50DCFF"), Color3.fromHex("FFD246") } -- never pink: pink = fake
	local function nightMode(): string
		return Night.modeOf(player:GetAttribute("NightMode"))
	end
	-- Touch or keys, decided once and then changed only by a real tap or key press: following the
	-- last input type flipped every frame when a mouse moved over a touch screen (flicker).
	local touchControls = Ui.device() == "touch"
	UserInputService.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			touchControls = true
		elseif
			input.UserInputType == Enum.UserInputType.Keyboard
			or string.find(input.UserInputType.Name, "^Gamepad")
		then
			touchControls = false
		end
	end)
	local function usesKeys(): boolean
		return nightMode() ~= "Easy" and not touchControls
	end
	-- Medium/Hard on a phone: tap each circle where it appears (osu on mobile); no HUSS button.
	local function tapsCircles(): boolean
		return nightMode() ~= "Easy" and touchControls
	end
	local function keyName(lane: number): string
		if Ui.device() == "pad" then
			return if lane == 1 then "LB" else "RB"
		end
		return if lane == 1 then "F" else "J"
	end
	type Segment = { startTime: number, bpm: number, pattern: BeatClock.Pattern }
	local function readSegment(startKey: string, bpmKey: string): Segment?
		local startTime, bpm = player:GetAttribute(startKey), player:GetAttribute(bpmKey)
		return if typeof(startTime) == "number" and typeof(bpm) == "number"
			then {
				startTime = startTime,
				bpm = bpm,
				pattern = Night.pattern(
					player:GetAttribute("Station"),
					player:GetAttribute("NightMode")
				),
			}
			else nil
	end
	-- `segment` is the beat now; `nextSegment` is a tempo step waiting on the next bar line
	-- (the server's Rhythm.changeTempo). The switch happens here on the bar line itself, so
	-- the beat carries straight on at the new speed.
	local segment: Segment? = nil
	local nextSegment: Segment? = nil
	local function refreshSegment()
		segment = readSegment("BeatStart", "BeatBpm")
		if not segment then
			sessionPoints = 0
			refreshPoints()
		end
	end
	local function refreshNext()
		local previous = nextSegment
		nextSegment = readSegment("BeatNextStart", "BeatNextBpm")
		if nextSegment and not previous then
			flashWord(`TEMPO UP! {nextSegment.bpm} BPM`, ORANGE, 1.4) -- a bar ahead of the change
			StationFx.play("tempo")
		end
	end
	-- The segment to play at `now`: the waiting tempo step once its bar line has passed.
	local function segmentAt(now: number): Segment?
		local waiting = nextSegment
		if waiting and now >= waiting.startTime then
			return waiting
		end
		return segment
	end
	player:GetAttributeChangedSignal("BeatStart"):Connect(refreshSegment)
	player:GetAttributeChangedSignal("BeatBpm"):Connect(refreshSegment)
	player:GetAttributeChangedSignal("BeatNextStart"):Connect(refreshNext)
	player:GetAttributeChangedSignal("BeatNextBpm"):Connect(refreshNext)
	refreshSegment()
	refreshNext()

	-- The audible beat: a kick every beat, a clap on each skill note (up to a frame late), and
	-- under it the station's music, kept on the beat clock. A tempo step carries the music on
	-- from the bar line; a new session starts it from the top.
	local clickStart, clickBeat, clapNote = 0, -1, -1
	local musicStart, musicBeats, musicBpm = 0, 0, 0
	RunService.RenderStepped:Connect(function()
		local current = segmentAt(workspace:GetServerTimeNow())
		if current then
			local now = workspace:GetServerTimeNow()
			local beat = math.floor((now - current.startTime) * current.bpm / 60)
			local note = BeatClock.nearest(current.startTime, current.bpm, now, current.pattern)
			if BeatClock.noteTime(current.startTime, current.bpm, note, current.pattern) > now then
				note -= 1
			end
			if current.startTime ~= clickStart then
				clickStart, clickBeat, clapNote =
					current.startTime, math.min(beat, -1), math.min(note, -1)
			end
			if current.startTime ~= musicStart then
				if musicBpm == 0 and nightMode() ~= "Easy" then -- a new night, not a tempo step
					modeHint.Visible = true
					task.delay(8, function()
						modeHint.Visible = false
					end)
				end
				musicBeats = if musicBpm > 0
					then musicBeats + (current.startTime - musicStart) * musicBpm / 60
					else 0
				musicStart, musicBpm = current.startTime, current.bpm
			end
			StationFx.music(
				player:GetAttribute("Station") :: string?,
				musicBeats + (now - current.startTime) * current.bpm / 60,
				current.bpm
			)
			if beat > clickBeat then
				clickBeat = beat
				StationFx.play("kick")
				-- Pulse the button glow and the hit ring on the beat (not with Reduce flashing).
				if player:GetAttribute("CalmFlashing") ~= true then
					tapGlow.Transparency = 0.1
					ringGlow.Transparency = 0.05
					TweenService:Create(tapGlow, TweenInfo.new(0.35), { Transparency = 0.7 }):Play()
					TweenService:Create(ringGlow, TweenInfo.new(0.35), { Transparency = 0.6 })
						:Play()
				end
			end
			if note > clapNote then
				clapNote = note
				if BeatClock.isSkillBeat(note, current.pattern) then
					StationFx.play("clap")
				end
			end
		end
		for _, dot in dots do
			dot.Visible = false
		end
		for _, tick in ticks do
			tick.Visible = false
		end
		-- Track and button only while practising (not at Dusk, Dawn or as a partier).
		track.Visible = current ~= nil
		focusBar.Visible = current ~= nil
		-- On keyboard/controller in Medium/Hard the keys are the input: no HUSS button.
		tapButton.Visible = current ~= nil and not usesKeys() and not tapsCircles()
		if not current then
			for _, c in circles do -- leftover note circles after the night ends
				c.frame.Visible = false
			end
			if musicBpm > 0 then
				musicBpm = 0
				StationFx.music(nil, 0, 0)
			end
			return
		end
		local now = workspace:GetServerTimeNow()
		local interval = 60 / current.bpm
		-- Children are laid out before the track's UIScale, so measure in unscaled pixels.
		local span = track.AbsoluteSize.X / trackScale.Scale - RING_X - 100
		local firstBeat = math.ceil((now - current.startTime) / interval - 0.25)
		for i, tick in ticks do
			local x = RING_X
				+ (current.startTime + (firstBeat + i - 1) * interval - now)
					/ (interval * BEATS_SHOWN)
					* span
			if x >= RING_X and x <= RING_X + span then
				tick.Position = UDim2.new(0, x, 0.5, 0)
				tick.Visible = false -- the bar is gone (osu-style circles)
			end
		end
		-- Notes to draw: this segment's up to a waiting tempo step's bar line, then the step's.
		local upcoming: { { time: number, skill: boolean, lane: number, index: number } } = {}
		local mode = nightMode()
		local waiting = if nextSegment and nextSegment ~= current then nextSegment else nil
		local cutoff = if waiting then waiting.startTime else math.huge
		-- (Parenthesised: nearest() also returns the offset, which must not reach math.max.)
		local first = math.max(
			0,
			(
				BeatClock.nearest(
					current.startTime,
					current.bpm,
					now - interval * 0.25,
					current.pattern
				)
			)
		)
		for beat = first, first + #dots - 1 do
			local time = BeatClock.noteTime(current.startTime, current.bpm, beat, current.pattern)
			if time >= cutoff then
				break
			end
			table.insert(upcoming, {
				time = time,
				skill = BeatClock.isSkillBeat(beat, current.pattern),
				lane = BeatClock.lane(beat, mode),
				index = beat,
			})
		end
		if waiting then
			for beat = 0, #dots - #upcoming - 1 do
				table.insert(upcoming, {
					time = BeatClock.noteTime(
						waiting.startTime,
						waiting.bpm,
						beat,
						waiting.pattern
					),
					skill = BeatClock.isSkillBeat(beat, waiting.pattern),
					lane = BeatClock.lane(beat, mode),
					index = beat,
				})
			end
		end
		-- osu-style: each note is a circle where it is to be hit, with a ring shrinking onto it.
		-- Hit when the ring closes. Circles on the HUSS button (Easy, Medium on a phone) are just
		-- the ring: the button is the circle, so only the next note's ring shows, with "x2" when
		-- more taps are queued (stacked rings read as one target).
		local keys, touching = usesKeys(), tapsCircles()
		local onButton = not keys and not touching
		-- The button keeps 2 beats of warning (as the first night had when most players got their
		-- first combo); keys and the jumping button get 3, they have to find the spot.
		local approach = interval * (if onButton then 2 else APPROACH_BEATS)
		-- "x2" on the button: notes that follow the next one closely (a double), not just any
		-- notes on their way.
		local queued, firstTime = 0, nil
		for _, note in upcoming do
			if note.time - now >= -0.12 then
				firstTime = firstTime or note.time
				if note.time - firstTime < interval * 0.75 then
					queued += 1
				end
			end
		end
		local used = 0
		for _, note in upcoming do
			local ahead = note.time - now
			if
				ahead <= approach
				and ahead >= -0.12
				and used < (if onButton then 1 else #circles)
			then
				used += 1
				local c = circles[used]
				c.badge.Text = if onButton then `x{queued}` else tostring(used)
				c.badge.Visible = not onButton or queued > 1
				c.hit.Visible = touching -- on the button (Easy) the HUSS button takes the tap
				if onButton then -- sit exactly on the button
					c.frame.AnchorPoint = tapButton.AnchorPoint
					c.frame.Position = tapButton.Position
					c.frame.Size = tapButton.Size
				else
					c.frame.AnchorPoint = Vector2.new(0.5, 0.5)
					c.frame.Position = laneSpot(note.lane, note.index)
					c.frame.Size = UDim2.fromScale(CIRCLE, CIRCLE)
				end
				c.frame.SizeConstraint = Enum.SizeConstraint.RelativeYY
				c.frame.BackgroundTransparency = if onButton then 1 else 0.05
				c.frame.BackgroundColor3 = if note.skill
					then ORANGE
					elseif keys then LANE_COLORS[note.lane]
					else CREAM
				c.key.Text = if onButton
					then ""
					elseif keys then keyName(note.lane)
					elseif note.skill then "★"
					else ""
				local t = math.clamp(ahead / approach, 0, 1)
				c.ringScale.Scale = 1 + 2 * t
				c.ring.Color = if note.skill then ORANGE else Color3.new(1, 1, 1)
				c.ring.Transparency = 0.1 + 0.6 * t
				c.frame.ZIndex = 20 - used -- the next note on top
				c.frame.Visible = true
			end
		end
		for i = used + 1, #circles do
			circles[i].frame.Visible = false
		end
	end)

	-- Medium/Hard on keyboard or controller: the HUSS button and Space don't count, the note's key does.
	local function tap()
		if not segment then
			return
		end
		if usesKeys() then
			flashWord(`USE {keyName(1)} / {keyName(2)}`, PINK, 0.8)
			return
		end
		tapEvent:FireServer(workspace:GetServerTimeNow())
	end
	-- A tap counts when the finger lands, not when it lifts (Activated fires on release: late on
	-- the beat, and it lost taps on phones).
	local function onPress(input: InputObject)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
			tap()
		end
	end
	tapButton.InputBegan:Connect(onPress)
	-- Medium/Hard on a phone: tapping a circle (its hit area is a bit bigger than the circle) is
	-- the tap. Buttons, so the touch isn't taken by the thumbstick or camera first (a screen
	-- touch handler missed taps on real phones).
	for _, c in circles do
		c.hit.InputBegan:Connect(onPress)
	end
	-- A wrong key spends the note: no second try with the right one.
	local spent: { [string]: boolean } = {}
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		local lane = LANE_KEYS[input.KeyCode]
		if gameProcessed or not lane or not usesKeys() or not track.Visible then
			return
		end
		local now = workspace:GetServerTimeNow()
		local current = segmentAt(now)
		if not current then
			return
		end
		local note = BeatClock.nearest(current.startTime, current.bpm, now, current.pattern)
		local id = `{current.startTime}:{note}`
		if spent[id] then
			return
		end
		if BeatClock.lane(note, nightMode()) ~= lane then
			spent[id] = true
			flashWord("WRONG KEY", PINK, 0.5)
			ringStroke.Color = PINK
			TweenService:Create(ringStroke, TweenInfo.new(0.3), { Color = Color3.new(1, 1, 1) })
				:Play()
			return
		end
		tapEvent:FireServer(now)
	end)
	-- Keys are ignored while typing in chat (Ui.bind skips game-processed input).
	Ui.bind(tapButton, { Enum.KeyCode.Space }, { Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonR2 }, tap)

	resultEvent.OnClientEvent:Connect(
		function(
			_beat: number,
			grade: string,
			_earned: number,
			total: number,
			streak: number,
			skill: boolean
		)
			local style = GRADE_STYLE[grade]
			if not style then
				return
			end
			sessionPoints = tonightHuss(total)
			if grade == "Perfect" or grade == "Good" then
				flyCoin()
			else
				refreshPoints()
			end
			combo.Text = if streak > 0 then `x{Score.multiplier(streak)} · {streak}` else ""
			flashWord(style.text, style.color, 0.5)
			tapStroke.Color = if grade == "Miss" then PINK else MINT
			TweenService:Create(tapStroke, TweenInfo.new(0.3), { Color = BLACK }):Play()
			-- The ring itself turns mint on a hit, pink on a miss: you can see you got the beat.
			ringStroke.Color = if grade == "Miss" then PINK else MINT
			TweenService:Create(ringStroke, TweenInfo.new(0.3), { Color = Color3.new(1, 1, 1) })
				:Play()
			RhythmClient.onResult(grade, skill)
		end
	)
end

-- Hook for the station's visuals and sounds; set by the station before start().
function RhythmClient.onResult(_grade: string, _skill: boolean) end

return RhythmClient
