--!strict
-- The approved night-cycle screens: Dusk station picker, temptation prompts, the give-in screen
-- and the Dawn results card. Driven by ReplicatedStorage "Phase"/"PhaseEnds" and the remotes.
local AvatarEditorService = game:GetService("AvatarEditorService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local MarketplaceService = game:GetService("MarketplaceService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Night = require(ReplicatedStorage.Shared.Night)
local Progress = require(ReplicatedStorage.Shared.Progress)
local Streak = require(ReplicatedStorage.Shared.Streak)
local Products = require(ReplicatedStorage.Shared.Products)
local StationFx = require(script.Parent.StationFx)
local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("RhythmRemotes")
local temptationEvent = remotes:WaitForChild("Temptation") :: RemoteEvent
local answerEvent = remotes:WaitForChild("TemptationAnswer") :: RemoteEvent
local resultsEvent = remotes:WaitForChild("NightResults") :: RemoteEvent

local C = Ui.colors
local make, corner, label = Ui.make, Ui.corner, Ui.label
local BLACK, WHITE = Color3.new(0, 0, 0), Color3.new(1, 1, 1)
local GOLD = Color3.fromHex("FFD75A")
local MEDALS = { Color3.fromHex("FFD23C"), Color3.fromHex("D2D7E6"), Color3.fromHex("E18C46") }
local function outline(thickness: number): UIStroke
	return make("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = BLACK,
		Thickness = thickness,
	})
end
local function purplePanel(props: { [string]: any }): Frame
	props.BackgroundColor3 = Color3.fromHex("23164B")
	return make("Frame", props, { corner(22), outline(5) })
end

local PROMPTS = {
	Doorbell = { text = "Ding dong! Party's next door", button = "Ignore" },
	Phone = { text = "New message: party at the end of the street", button = "Decline" },
	Friend = { text = "Come on, just one hour!", button = "Not tonight" },
	BassDrop = { text = "BASS DROP! Misses count double", button = nil },
}

local NightScreens = {}

function NightScreens.start()
	local gui = make("ScreenGui", {
		Name = "NightScreens",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 5,
		Parent = player:WaitForChild("PlayerGui"),
	})

	-- 1. Dusk: pick a station ---------------------------------------------------------------------
	local dusk = make(
		"Frame",
		{ BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = gui }
	)
	local duskBar, duskTitle = Ui.pill({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.04),
		Size = UDim2.fromScale(0.5, 0.08),
		Parent = dusk,
	}, "3C2878", "1E1446")
	-- Half the screen wide, but never under Roblox's top-left buttons (phones). Tablets (4:3-ish)
	-- get a narrower title and card row: the side menu goes two columns wide there and the
	-- quests pill sits top right, and both ran under them.
	local cards: Frame
	Ui.onResize(function()
		local size = workspace.CurrentCamera.ViewportSize
		local tablet = size.X / size.Y < 1.6
		local room = 2 * (size.X / 2 - Ui.topInsetRight() - 8)
		duskBar.Size =
			UDim2.new(0, math.min(size.X * (if tablet then 0.42 else 0.5), room), 0.08, 0)
		if cards then
			cards.Size = UDim2.fromScale(if tablet then 0.56 else 0.62, 0.46)
		end
	end)
	-- Station cards: art, difficulty colour (green / blue / red), bonus chip and a 3-pip meter.
	local STYLE = {
		Basketball = { art = "131564544711416", top = "5AD278", bottom = "1E8C50", pips = 1 },
		Gym = { art = "113372981054456", top = "50C3FF", bottom = "1E6ED2", pips = 2 },
		Burgers = { art = "107620291266706", top = "FF6464", bottom = "C81E3C", pips = 3 },
	}
	local SPOTS = { Basketball = "DRIVEWAY", Gym = "GARAGE", Burgers = "KITCHEN" }
	cards = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.5, 0.49),
		Size = UDim2.fromScale(
			if workspace.CurrentCamera.ViewportSize.X / workspace.CurrentCamera.ViewportSize.Y
					< 1.6
				then 0.56
				else 0.62,
			0.46
		),
		Parent = dusk,
	}, {
		make("Configuration", { Name = "QuestCardAvoid" }), -- QuestClient folds its card off it
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0.035, 0),
		}),
	})
	-- "HUSS TONIGHT?": HUSS! (the default: nobody sits out by not answering) or NOT TONIGHT (sit
	-- the night out, free to roam; replaces the old AFK switch). Either folds the picker away (so
	-- does a click off the cards); the title pill stays with the countdown and opens it again.
	local afkEvent = ReplicatedStorage:WaitForChild("SetAfk") :: RemoteEvent
	local done = make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Color3.fromHex("5AD278"),
		FontFace = Ui.display,
		Position = UDim2.fromScale(0.26, 0.715),
		Size = UDim2.fromScale(0.14, 0.07),
		Text = "HUSS!",
		TextColor3 = Color3.new(1, 1, 1),
		TextScaled = true,
		Parent = dusk,
	}, {
		corner(),
		outline(4),
		make("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
			Color = BLACK,
			Thickness = 2.5,
		}),
		make("UIPadding", { PaddingTop = UDim.new(0.2, 0), PaddingBottom = UDim.new(0.14, 0) }),
	})
	local reopen = make("TextButton", { -- over the title pill
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.5, 0.04),
		Size = UDim2.fromScale(0.5, 0.08),
		Text = "",
		Visible = false,
		ZIndex = 5,
		Parent = dusk,
	})
	local skipButton: GuiObject? = nil -- set once the skip button exists, below
	local notTonightButton: GuiObject? = nil -- likewise
	-- What tonight wins on the night streak (Streak.luau), under the buttons. From night 2.
	local streakLine = Ui.shout({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.795),
		Size = UDim2.fromScale(0.6, 0.04),
		Text = "",
		TextColor3 = Color3.fromHex("FFB547"),
		Thickness = 2,
		Visible = false,
		Parent = dusk,
	})
	local function refreshStreakLine()
		local tonight = (tonumber(player:GetAttribute("SessionNights")) or 0) + 1
		local milestone = Streak.at(tonight)
		local nextOne = Streak.nextAfter(tonight - 1)
		streakLine.Text = if milestone
			then `🔥 TONIGHT = NIGHT {tonight} · WINS {milestone.name}!`
			elseif
				nextOne
			then `🔥 TONIGHT = NIGHT {tonight} · {nextOne.nights - tonight + 1} NIGHTS TO {nextOne.name}`
			else `🔥 TONIGHT = NIGHT {tonight} · PAYS x{Streak.pay(tonight)}`
		streakLine.Visible = tonight >= 2 and cards.Visible
	end
	player:GetAttributeChangedSignal("SessionNights"):Connect(refreshStreakLine)
	local function setPickerOpen(open: boolean)
		cards.Visible = open
		task.defer(refreshStreakLine)
		done.Visible = open
		if notTonightButton then
			notTonightButton.Visible = open
		end
		reopen.Visible = not open
		if skipButton then
			skipButton.Visible = open
		end
	end
	local function huss()
		afkEvent:FireServer(false)
		setPickerOpen(false)
	end
	done.Activated:Connect(huss)
	Ui.bind(done, { Enum.KeyCode.Return }, { Enum.KeyCode.ButtonB }, huss)
	local notTonight = make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Color3.fromHex("6E6A78"),
		FontFace = Ui.display,
		Position = UDim2.fromScale(0.41, 0.715),
		Size = UDim2.fromScale(0.14, 0.07),
		Text = "NOT TONIGHT",
		TextColor3 = Color3.new(1, 1, 1),
		TextScaled = true,
		Parent = dusk,
	}, {
		corner(),
		outline(4),
		make("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
			Color = BLACK,
			Thickness = 2,
		}),
		make("UIPadding", { PaddingTop = UDim.new(0.24, 0), PaddingBottom = UDim.new(0.18, 0) }),
	})
	notTonight.Activated:Connect(function()
		StationFx.play("clap", 0.8)
		afkEvent:FireServer(true)
		setPickerOpen(false)
	end)
	-- Answered NOT TONIGHT: the button says so (pressing HUSS! takes it back).
	local function refreshAnswer()
		local out = player:GetAttribute("Afk") == true
		notTonight.Text = if out then "✓ SITTING OUT" else "NOT TONIGHT"
		done.Text = if out then "HUSS AFTER ALL" else "HUSS!"
	end
	player:GetAttributeChangedSignal("Afk"):Connect(refreshAnswer)
	refreshAnswer()
	notTonightButton = notTonight
	reopen.Activated:Connect(function()
		setPickerOpen(true)
	end)
	local pickEvent = remotes:WaitForChild("PickStation") :: RemoteEvent
	type CardParts = {
		card: TextButton,
		stroke: UIStroke,
		glow: UIStroke,
		badge: Frame,
		scale: UIScale,
	}
	local cardParts: { [string]: CardParts } = {}
	for i, name in Night.stations do
		local info = Night.stationInfo[name]
		local style = STYLE[name]
		local scale = make("UIScale", {})
		local stroke = make("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = C.navy,
			Thickness = 4,
		})
		local card = make("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = Color3.new(1, 1, 1),
			LayoutOrder = i,
			Size = UDim2.fromScale(0.3, 0.92),
			Text = "",
			Parent = cards,
		}, {
			corner(18),
			stroke,
			scale,
			make("UIGradient", {
				Color = ColorSequence.new(Color3.fromHex(style.top), Color3.fromHex(style.bottom)),
				Rotation = 90,
			}),
			make("Frame", { -- glossy top highlight
				BackgroundColor3 = Color3.new(1, 1, 1),
				BackgroundTransparency = 0.7,
				Position = UDim2.fromScale(0.06, 0.03),
				Size = UDim2.fromScale(0.88, 0.05),
			}, { corner() }),
			make("Frame", { -- soft spotlight behind the art
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = Color3.new(1, 1, 1),
				BackgroundTransparency = 0.75,
				Position = UDim2.fromScale(0.5, 0.34),
				Size = UDim2.fromScale(0.78, 0.78),
				SizeConstraint = Enum.SizeConstraint.RelativeXX,
			}, { corner() }),
			make("ImageLabel", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundTransparency = 1,
				Image = "rbxassetid://" .. style.art,
				Position = UDim2.fromScale(0.5, 0.34),
				Size = UDim2.fromScale(0.68, 0.68),
				SizeConstraint = Enum.SizeConstraint.RelativeXX,
			}),
			Ui.shout({
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.71),
				Size = UDim2.fromScale(1.05, 0.17),
				Text = string.upper(name),
				Thickness = 4,
				ZIndex = 3,
			}),
			make("Frame", { -- difficulty pill (+ bonus chip)
				AnchorPoint = Vector2.new(0.5, 0),
				BackgroundTransparency = 1,
				Position = UDim2.fromScale(0.5, 0.79),
				Size = UDim2.fromScale(0.9, 0.08),
			}, {
				make("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					Padding = UDim.new(0.04, 0),
				}),
				label({
					BackgroundColor3 = C.navy,
					BackgroundTransparency = 0,
					LayoutOrder = 1,
					Size = UDim2.fromScale(0.44, 1),
					Text = string.upper(info.difficulty),
					TextColor3 = Color3.new(1, 1, 1),
				}, {
					corner(),
					make(
						"UIPadding",
						{ PaddingTop = UDim.new(0.18, 0), PaddingBottom = UDim.new(0.18, 0) }
					),
				}),
				if info.bonus > 0
					then label({
						BackgroundColor3 = Color3.fromHex("FFE63C"),
						BackgroundTransparency = 0,
						LayoutOrder = 2,
						Size = UDim2.fromScale(0.48, 1),
						Text = `+{math.round(info.bonus * 100)}% HUSS`,
						TextColor3 = C.navy,
					}, {
						corner(),
						make("UIStroke", {
							Color = C.navy,
							Thickness = 2,
							ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
						}),
						make(
							"UIPadding",
							{ PaddingTop = UDim.new(0.18, 0), PaddingBottom = UDim.new(0.18, 0) }
						),
					})
					else nil,
			}),
		})
		-- Difficulty meter: filled white pips with a dark outline.
		local meter = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			BackgroundTransparency = 1,
			Position = UDim2.fromScale(0.5, 0.895),
			Size = UDim2.fromScale(0.4, 0.05),
			Parent = card,
		}, {
			make("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0.08, 0),
			}),
		})
		for pip = 1, 3 do
			make("Frame", {
				BackgroundColor3 = if pip <= style.pips then Color3.new(1, 1, 1) else C.navy,
				BackgroundTransparency = if pip <= style.pips then 0 else 0.6,
				LayoutOrder = pip,
				Size = UDim2.fromScale(0.27, 1),
				Parent = meter,
			}, { corner(), make("UIStroke", { Color = C.navy, Thickness = 2 }) })
		end
		local glow = make("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Color3.fromHex("FFE63C"),
			Thickness = 8,
			Transparency = 1,
		})
		make("Frame", { -- glow ring around the selected card
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(-6, -6),
			Size = UDim2.new(1, 12, 1, 12),
			ZIndex = 0,
			Parent = card,
		}, { corner(24), glow })
		local badge = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Color3.fromHex("FFE63C"),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromScale(0.66, 0.08),
			Visible = false,
			ZIndex = 3,
			Parent = card,
		}, {
			corner(),
			make(
				"UIStroke",
				{ Color = C.navy, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }
			),
			label({
				Size = UDim2.fromScale(1, 1),
				Text = `{i} · {SPOTS[name]}`,
				TextColor3 = C.navy,
				ZIndex = 4,
			}, {
				make(
					"UIPadding",
					{ PaddingTop = UDim.new(0.15, 0), PaddingBottom = UDim.new(0.15, 0) }
				),
			}),
		})
		-- Press feedback: squash on press, pop on release.
		card.MouseButton1Down:Connect(function()
			TweenService:Create(scale, TweenInfo.new(0.08), { Scale = 0.94 }):Play()
		end)
		card.MouseLeave:Connect(function()
			TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1 }):Play()
		end)
		local function pick()
			StationFx.play("clap", 1.3)
			pickEvent:FireServer(name)
			task.delay(0.5, setPickerOpen, false) -- picked: fold away and let them roam
		end
		-- No 1/2/3 key binds any more: every night runs all three, so a key hint read as "pick one".
		-- A click still means "practise tonight" (it cancels Skip Practice).
		card.Activated:Connect(pick)
		cardParts[name] =
			{ card = card, stroke = stroke, glow = glow, badge = badge, scale = scale }
	end
	-- The cards light up with their circuit order (1 · DRIVEWAY …) unless the player skips to party.
	-- Skip practice, just party: a Party Ticket (or the Party Animal pass) sends you straight to
	-- the party when night falls. Without either, it offers the pass.
	local skip = make("TextButton", {
		AnchorPoint = Vector2.new(0, 0),
		BackgroundColor3 = Color3.fromHex("FF2E93"),
		FontFace = Ui.display,
		Position = UDim2.fromScale(0.49, 0.715), -- right of NOT TONIGHT
		Size = UDim2.fromScale(0.3, 0.07),
		Text = "",
		Parent = dusk,
	}, {
		corner(),
		outline(4),
	})
	local skipStroke = skip:FindFirstChildOfClass("UIStroke") :: UIStroke
	local skipLabel = Ui.shout({
		Position = UDim2.fromScale(0.07, 0),
		Size = UDim2.fromScale(0.68, 1),
		Text = "SKIP PRACTICE, JUST PARTY",
		Thickness = 2.5,
		Parent = skip,
	})
	make("UIPadding", {
		PaddingTop = UDim.new(0.24, 0),
		PaddingBottom = UDim.new(0.16, 0),
		Parent = skipLabel,
	})
	local ticketChip = make("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundColor3 = Color3.fromHex("FFD246"),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromScale(0.2, 0.78),
		Parent = skip,
	}, {
		corner(),
		make("UIStroke", { Color = BLACK, Thickness = 2.5 }),
		make("ImageLabel", {
			BackgroundTransparency = 1,
			Image = "rbxassetid://96730617685238",
			Position = UDim2.fromScale(0.04, 0.05),
			Size = UDim2.fromScale(0.5, 0.9),
			ScaleType = Enum.ScaleType.Fit,
		}),
	})
	local ticketCount = label({
		AnchorPoint = Vector2.new(1, 0.5),
		FontFace = Ui.display,
		Position = UDim2.fromScale(0.96, 0.55),
		Size = UDim2.fromScale(0.42, 0.8),
		Text = "x0",
		TextColor3 = Color3.fromHex("412402"),
		Parent = ticketChip,
	})
	local function refreshSkip()
		local animal = player:GetAttribute("PartyAnimal") == true
		local tickets = tonumber(player:GetAttribute("PartyTickets")) or 0
		local on = player:GetAttribute("PartyTonight") == true
		ticketCount.Text = if animal then "∞" else `x{tickets}`
		skipLabel.Text = if on then "✓ PARTYING TONIGHT" else "SKIP PRACTICE, JUST PARTY"
		skip.BackgroundColor3 = if on then Color3.fromHex("FF64B4") else Color3.fromHex("FF2E93")
		skipStroke.Color = if on then WHITE else BLACK
	end
	local function useSkip()
		local animal = player:GetAttribute("PartyAnimal") == true
		local tickets = tonumber(player:GetAttribute("PartyTickets")) or 0
		if animal or tickets > 0 then
			StationFx.play("clap", 1.3)
			remotes:WaitForChild("SkipToParty"):FireServer()
			task.delay(0.5, setPickerOpen, false)
		elseif Products.partyAnimalPassId ~= 0 then
			MarketplaceService:PromptGamePassPurchase(player, Products.partyAnimalPassId)
		end
	end
	skip.Activated:Connect(useSkip)
	Ui.bind(skip, { Enum.KeyCode.Four }, { Enum.KeyCode.ButtonY }, useSkip)
	for _, name in { "PartyAnimal", "PartyTickets", "PartyTonight" } do
		player:GetAttributeChangedSignal(name):Connect(refreshSkip)
	end
	refreshSkip()
	skipButton = skip

	-- Mode row under the title: Easy / Medium / Hard, picked per night and kept until changed.
	-- Picking is the confirmation (no DONE); it stays on screen for the whole Dusk. A first
	-- night is always Easy, so Medium and Hard show a lock until then.
	local modeEvent = remotes:WaitForChild("PickMode") :: RemoteEvent
	local MODE_TEXT = {
		Easy = { "EASY · x1", "Same beat", "Same beat" },
		Medium = { "MEDIUM · x1.5", "Tap the circles", "Beat changes · F / J" },
		Hard = { "HARD · x2", "Circles mix up", "Mixed F / J" },
	}
	local function modeSub(mode: string): string
		return MODE_TEXT[mode][if Ui.device() == "touch" then 2 else 3]
	end
	local modeRow = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.5, 0.135), -- below the title pill (0.04-0.12)
		Size = UDim2.fromScale(0.44, 0.07),
		Parent = dusk,
	}, {
		make("Configuration", { Name = "QuestCardAvoid" }), -- QuestClient folds its card off it
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0.02, 0),
		}),
	})
	local modeParts: { [string]: { button: TextButton, stroke: UIStroke, title: TextLabel, sub: TextLabel } } =
		{}
	for i, mode in Night.modes do
		local stroke = make("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = C.navy,
			Thickness = 3,
		})
		local title = label({
			Position = UDim2.fromScale(0, 0.06),
			Size = UDim2.fromScale(1, 0.55),
			FontFace = Ui.display,
			Text = MODE_TEXT[mode][1],
		})
		local sub = label({
			Position = UDim2.fromScale(0.04, 0.6),
			Size = UDim2.fromScale(0.92, 0.32),
			Text = modeSub(mode),
		})
		local button = make("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = C.navy,
			LayoutOrder = i,
			Size = UDim2.fromScale(0.32, 1),
			Text = "",
			Parent = modeRow,
		}, { corner(), stroke, title, sub })
		local function pickMode()
			if player:GetAttribute("TutorialDone") == false and mode ~= "Easy" then
				return -- locked until night 2
			end
			StationFx.play("clap", 1.1)
			modeEvent:FireServer(mode)
		end
		button.Activated:Connect(pickMode) -- no key badge: too small to carry one
		modeParts[mode] = { button = button, stroke = stroke, title = title, sub = sub }
	end
	local function refreshModes()
		local locked = player:GetAttribute("TutorialDone") == false
		local picked = if locked then "Easy" else Night.modeOf(player:GetAttribute("Mode"))
		for mode, parts in modeParts do
			local on = mode == picked
			parts.button.BackgroundColor3 = if on then Color3.new(1, 1, 1) else C.navy
			parts.stroke.Color = if on then Color3.fromHex("FFE63C") else C.navy
			parts.stroke.Thickness = if on then 4 else 3
			parts.title.TextColor3 = if on then C.navy else Color3.new(1, 1, 1)
			parts.sub.TextColor3 = if on then C.navy else Color3.fromHex("CECBF6")
			parts.title.Text = if locked and mode ~= "Easy"
				then `🔒 {string.split(MODE_TEXT[mode][1], " ")[1]}`
				else MODE_TEXT[mode][1]
			parts.sub.Text = if locked and mode ~= "Easy" then "From night 2" else modeSub(mode)
		end
	end
	player:GetAttributeChangedSignal("Mode"):Connect(refreshModes)
	player:GetAttributeChangedSignal("TutorialDone"):Connect(refreshModes)
	refreshModes()

	local function refreshCards()
		-- Every night runs the whole circuit: all three cards light up unless they're partying.
		local training = player:GetAttribute("PartyTonight") ~= true
		for _, parts in cardParts do
			local on = training
			parts.badge.Visible = on
			parts.stroke.Color = if on then Color3.new(1, 1, 1) else C.navy
			TweenService
				:Create(parts.glow, TweenInfo.new(0.2), { Transparency = if on then 0.15 else 1 })
				:Play()
			TweenService:Create(
				parts.scale,
				TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = if on then 1.06 else 0.97 }
			):Play()
		end
	end
	player:GetAttributeChangedSignal("Station"):Connect(refreshCards)
	player:GetAttributeChangedSignal("PartyTonight"):Connect(refreshCards)
	refreshCards()
	label({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.87), -- above the DANCE button
		Size = UDim2.fromScale(0.6, 0.05),
		Text = "In this town, everybody goes out partying… except me.",
		TextColor3 = Color3.fromHex("B4B2A9"),
		Parent = dusk,
	})

	-- 2. Temptation prompt ------------------------------------------------------------------------
	local prompt = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = C.cream,
		Position = UDim2.fromScale(0.5, 0.11),
		Size = UDim2.fromScale(0.42, 0.25),
		Visible = false,
		Parent = gui,
	}, { corner(18), outline(5) })
	-- RhythmClient hides its LOCKED IN · DAWN IN line under the prompt while it's up.
	prompt:GetPropertyChangedSignal("Visible"):Connect(function()
		player:SetAttribute("PromptUp", prompt.Visible)
	end)
	local promptText = label({
		FontFace = Ui.display,
		Position = UDim2.fromScale(0.06, 0.1),
		Size = UDim2.fromScale(0.88, 0.26),
		TextColor3 = C.navy,
		Parent = prompt,
	})
	local timerBack = make("Frame", {
		BackgroundColor3 = Color3.fromHex("140C28"),
		Position = UDim2.fromScale(0.06, 0.43),
		Size = UDim2.fromScale(0.88, 0.08),
		Parent = prompt,
	}, { corner(), outline(2.5) })
	local timerFill = make(
		"Frame",
		{ BackgroundColor3 = C.pink, Size = UDim2.fromScale(1, 1), Parent = timerBack },
		{ corner() }
	)
	local promptButton = make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.5, 0.6),
		Size = UDim2.fromScale(0.56, 0.3),
		Text = "",
		Parent = prompt,
	})
	local _, promptButtonText =
		Ui.pill({ Size = UDim2.fromScale(1, 1), Parent = promptButton }, "5AD278", "1E8C50")

	local activeId = 0
	local tapsLeft = 0
	local buttonText = ""
	local function refreshButton()
		promptButtonText.Text =
			string.upper(if tapsLeft > 1 then `{buttonText} ({tapsLeft})` else buttonText)
	end
	-- Mashing E to pre-empt temptations: a press with nothing to answer (and no Invite flyer to
	-- toss) locks answering for a moment, so spammers miss the next one.
	local lockedUntil, answeredAt = 0, 0
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		local key = input.KeyCode
		if gameProcessed or (key ~= Enum.KeyCode.E and key ~= Enum.KeyCode.ButtonX) then
			return
		end
		local practising = ReplicatedStorage:GetAttribute("Phase") == "Night"
			and player:GetAttribute("Team") == "Trainer"
		local justAnswered = os.clock() - answeredAt < 0.1 -- this same press closed the prompt
		if
			practising
			and not prompt.Visible
			and not justAnswered
			and player:GetAttribute("FlyerUp") ~= true
		then
			lockedUntil = os.clock() + 1.5
		end
	end)
	local function answer()
		if tapsLeft <= 0 then
			return
		end
		if os.clock() < lockedUntil then
			promptButtonText.Text = "TOO EAGER!"
			return
		end
		answeredAt = os.clock()
		answerEvent:FireServer(activeId)
		tapsLeft -= 1
		if tapsLeft <= 0 then
			prompt.Visible = false
		else
			refreshButton()
		end
	end
	promptButton.Activated:Connect(answer)
	Ui.bind(promptButton, { Enum.KeyCode.E }, { Enum.KeyCode.ButtonX }, answer)

	temptationEvent.OnClientEvent:Connect(function(id: number, kind: string, window: number)
		local spec = PROMPTS[kind]
		if not spec then
			return
		end
		activeId = id
		tapsLeft = if kind == "Friend" then 3 elseif spec.button then 1 else 0
		buttonText = spec.button or ""
		refreshButton()
		promptText.Text = spec.text
		promptButton.Visible = spec.button ~= nil
		prompt.BackgroundColor3 = if spec.button then C.cream else C.pink
		-- No button (bass drop): a slim strip at the top, clear of the note circles.
		prompt.Position = UDim2.fromScale(0.5, if spec.button then 0.11 else 0.09)
		prompt.Size =
			UDim2.fromScale(if spec.button then 0.42 else 0.34, if spec.button then 0.25 else 0.08)
		promptText.Position = UDim2.fromScale(0.06, if spec.button then 0.1 else 0.12)
		promptText.Size = UDim2.fromScale(0.88, if spec.button then 0.26 else 0.56)
		timerBack.Position = UDim2.fromScale(0.06, if spec.button then 0.43 else 0.76)
		timerBack.Size = UDim2.fromScale(0.88, if spec.button then 0.08 else 0.14)
		promptText.TextColor3 = if spec.button then C.navy else C.cream
		prompt.Visible = true
		timerFill.Size = UDim2.fromScale(1, 1)
		TweenService:Create(
			timerFill,
			TweenInfo.new(window, Enum.EasingStyle.Linear),
			{ Size = UDim2.fromScale(0, 1) }
		):Play()
		task.delay(window, function()
			if activeId == id then
				prompt.Visible = false
			end
		end)
	end)

	-- The last trainer gave in: a big banner for the whole street (with the server's fireworks).
	local allIn = Ui.shout({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromScale(0.6, 0.13),
		Text = "EVERYONE GAVE IN!",
		TextColor3 = GOLD,
		Thickness = 5,
		Visible = false,
		ZIndex = 20,
		Parent = gui,
	})
	local allInSub = Ui.shout({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromScale(0.7, 0.45),
		Text = "PARTY TILL 6 AM",
		Thickness = 3,
		ZIndex = 20,
		Parent = allIn,
	})
	local allInScale = make("UIScale", { Parent = allIn })
	-- Big banners (Christmas, YOU LASTED, UNLOCKED) fold the quest card out of their way.
	make("Configuration", { Name = "QuestCardAvoid", Parent = allIn })
	local allInShown = 0 -- bumped per showing, so an older hide timer can't cut a newer one short
	local allInPending = false -- AllIn arrived while your own gave-in screen is up: show it after
	-- At Dawn a celebration banner gets the screen to itself and the results card waits (it sat
	-- right on top of the card's rows). Set once the card exists, further down.
	local holdResults: (seconds: number) -> () = function() end
	local resultsHeld: () -> boolean = function()
		return false
	end
	local function popBanner(title: string, sub: string, seconds: number?)
		allInShown += 1
		local shown = allInShown
		allIn.Text = title
		allInSub.Text = sub
		allIn.Rotation = math.random(-4, 4)
		allInScale.Scale = 0.3
		allIn.Visible = true
		TweenService:Create(allInScale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 })
			:Play()
		task.delay(seconds or 4.5, function()
			if allInShown == shown then
				allIn.Visible = false
			end
		end)
	end

	-- Christmas night (Round, every Night.christmasEvery-th night in December): said at Dusk.
	-- Also for players who join partway through Dusk.
	local function christmasBanner()
		if
			ReplicatedStorage:GetAttribute("Phase") == "Dusk"
			and ReplicatedStorage:GetAttribute("Christmas") == true
		then
			-- The banner gets the screen first, then the station cards come back (it covered them).
			task.delay(1, function()
				setPickerOpen(false)
				popBanner("CHRISTMAS EVE PARTY!", "LAST UNTIL DAWN TONIGHT FOR A SANTA HAT", 2.5)
				task.delay(2.5, function()
					if ReplicatedStorage:GetAttribute("Phase") == "Dusk" then
						setPickerOpen(true)
					end
				end)
			end)
		end
	end
	ReplicatedStorage:GetAttributeChangedSignal("Phase"):Connect(christmasBanner)
	task.defer(christmasBanner)
	-- An earned cosmetic (station hat, Santa Hat): Round sets "Unlocked" to its name.
	player:GetAttributeChangedSignal("Unlocked"):Connect(function()
		local name = player:GetAttribute("Unlocked")
		if typeof(name) == "string" then
			task.delay(2.6, function() -- after a "YOU LASTED UNTIL DAWN!" banner
				holdResults(2.5)
				local milestone
				for _, m in Streak.milestones do
					if m.name == name then
						milestone = m
					end
				end
				if milestone then -- a night-streak reward (Round)
					local nextOne = Streak.nextAfter(milestone.nights)
					popBanner(
						`{milestone.nights}-NIGHT STREAK!`,
						`{milestone.name} · `
							.. if nextOne
								then `NEXT: {nextOne.short} AT {nextOne.nights} NIGHTS`
								else "EVERY STREAK REWARD WON",
						2.5
					)
				else
					popBanner("UNLOCKED!", `{string.upper(name)} · SHOP > HATS`, 2.5)
				end
			end)
		end
	end)

	-- First night, 45 s in (Round grants the bonus once per account): a win before the point
	-- where new players used to leave, and the goal for the rest of the night.
	player:GetAttributeChangedSignal("FirstWorkout"):Connect(function()
		popBanner(
			"FIRST WORKOUT DONE!",
			`+{Night.firstWorkoutBonus} HUSS · LAST UNTIL DAWN FOR +{Night.firstDawnBonus} MORE`
		)
		StationFx.play("huss6") -- our voice line
	end)

	local function showAllIn()
		popBanner(
			"EVERYONE GAVE IN!",
			if player:GetAttribute("Team") == "Partier"
				then "PARTY TILL 6 AM"
				else "THE STREET IS PARTYING"
		)
	end

	-- 3. Gave in to the party ---------------------------------------------------------------------
	local gaveIn = make("Frame", {
		BackgroundColor3 = C.partyWall,
		BackgroundTransparency = 0.25,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = gui,
	})
	local gaveInScale = make("UIScale", {})
	local gaveInTitle = Ui.shout({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.36),
		Rotation = -4,
		Size = UDim2.fromScale(0.75, 0.15),
		Text = "YOU GAVE IN TO THE PARTY!",
		TextColor3 = Color3.fromHex("FF50C8"),
		Thickness = 6,
		Parent = gaveIn,
	})
	gaveInScale.Parent = gaveInTitle
	local gaveInStats = Ui.shout({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.53),
		Size = UDim2.fromScale(0.5, 0.065),
		Text = "",
		Thickness = 3,
		Parent = gaveIn,
	})
	local _, tempt = Ui.pill({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.8),
		Size = UDim2.fromScale(0.44, 0.075),
		Parent = gaveIn,
	}, "FF64D2", "B42896")
	tempt.Text = "NOW DRAG THE OTHERS IN UNTIL DAWN"
	player:GetAttributeChangedSignal("Team"):Connect(function()
		if player:GetAttribute("Team") ~= "Partier" then
			return
		end
		prompt.Visible = false
		activeId = 0
		gaveInStats.Text =
			`LASTED UNTIL {player:GetAttribute("LastedUntil") or "?"} · {player:GetAttribute(
				"NightPoints"
			) or 0} HUSS`
		if allIn.Visible then -- one banner at a time: yours first, then everyone's
			allIn.Visible = false
			allInShown += 1
			allInPending = true
		end
		tempt.Text = if allInPending
			then "EVERYONE GAVE IN · PARTY TILL 6 AM"
			else "NOW DRAG THE OTHERS IN UNTIL DAWN"
		gaveIn.Visible = true
		gaveInScale.Scale = 1.4
		TweenService:Create(gaveInScale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 })
			:Play()
		task.delay(4, function()
			gaveIn.Visible = false
			if allInPending then
				allInPending = false
				showAllIn()
			end
		end)
	end)

	-- 4. Dawn results -----------------------------------------------------------------------------
	-- Sun + banner, the night's top 5 (who lasted longest) with your row highlighted, then your
	-- reward: Huss earned with a coin, Perfects, level, and a next-night countdown.
	local dawn = make(
		"Frame",
		{ BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = gui }
	)
	make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.5, 0.02),
		Size = UDim2.fromScale(0.5, 0.1),
		Parent = dawn,
	}, {
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0.02, 0),
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
		make("Frame", { -- the sun
			BackgroundColor3 = Color3.fromHex("FFC83C"),
			LayoutOrder = 1,
			Size = UDim2.fromScale(0.8, 0.8),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
		}, { corner(), outline(4) }),
		Ui.shout({
			LayoutOrder = 2,
			Size = UDim2.fromScale(0.75, 0.85),
			Text = "DAWN · 6:00 AM",
			TextColor3 = GOLD,
			Thickness = 5,
		}),
	})
	local card = purplePanel({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.14),
		Size = UDim2.fromScale(0.4, 0),
		Parent = dawn,
	})
	make("UISizeConstraint", { MinSize = Vector2.new(420, 0), Parent = card })
	-- Phones: the card shrinks to fit between the banner and the next-night pill.
	local cardScale = make("UIScale", { Parent = card })
	local function fitCard()
		local height = workspace.CurrentCamera.ViewportSize.Y
		local room = height * (0.95 - 0.065 - 0.14) - 10
		cardScale.Scale = math.min(1, room / math.max(card.Size.Y.Offset, 1))
	end
	Ui.onResize(fitCard)
	make("Configuration", { Name = "QuestCardAvoid", Parent = card }) -- QuestClient folds its card off it
	-- Close the results with the X (or a click off the card); the RESULTS pill brings them back.
	local closeResults = make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Color3.fromHex("FF505A"),
		Size = UDim2.fromOffset(40, 40),
		Text = "",
		ZIndex = 4,
		Parent = dawn,
	}, {
		corner(),
		outline(3),
		Ui.shout({ Size = UDim2.fromScale(1, 1), Text = "X", Thickness = 2.5, ZIndex = 5 }),
	})
	-- The X sits on the card's top-right corner (outside the card, so its list layout skips it).
	local function placeClose()
		local p, s = card.AbsolutePosition - dawn.AbsolutePosition, card.AbsoluteSize
		closeResults.Position = UDim2.fromOffset(p.X + s.X - 6, p.Y + 6)
	end
	card:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeClose)
	card:GetPropertyChangedSignal("AbsolutePosition"):Connect(placeClose)
	local showResults = make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Color3.fromHex("3C2878"),
		FontFace = Ui.display,
		Position = UDim2.fromScale(0.5, 0.14),
		Size = UDim2.fromScale(0.16, 0.065),
		Text = "RESULTS",
		TextColor3 = GOLD,
		TextScaled = true,
		Visible = false,
		Parent = dawn,
	}, {
		corner(),
		outline(4),
		make("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
			Color = BLACK,
			Thickness = 2.5,
		}),
		make("UIPadding", { PaddingTop = UDim.new(0.2, 0), PaddingBottom = UDim.new(0.14, 0) }),
	})
	local resultsPinned, dawnCount = false, 0
	local function setResultsOpen(open: boolean)
		card.Visible = open
		closeResults.Visible = open
		showResults.Visible = not open
		placeClose()
	end
	local held = 0 -- bumped per hold, so an older timer can't bring the card back early
	local heldUntil = 0 -- the phase change may land after the results: it mustn't reopen early
	holdResults = function(seconds: number)
		heldUntil = os.clock() + seconds
		held += 1
		local mine = held
		setResultsOpen(false)
		task.delay(seconds, function()
			if held == mine and ReplicatedStorage:GetAttribute("Phase") == "Dawn" then
				setResultsOpen(true)
			end
		end)
	end
	resultsHeld = function(): boolean
		return os.clock() < heldUntil
	end
	closeResults.Activated:Connect(function()
		setResultsOpen(false)
	end)
	showResults.Activated:Connect(function()
		resultsPinned = true -- opened by hand: no auto-fold
		setResultsOpen(true)
	end)
	Ui.bind(closeResults, { Enum.KeyCode.Return }, { Enum.KeyCode.ButtonB }, function()
		setResultsOpen(false)
	end)
	-- The key badge goes under the small X instead of over it.
	local closeBadge = closeResults:FindFirstChild("KeyBadge") :: Frame
	closeBadge.AnchorPoint = Vector2.new(0.5, 0)
	closeBadge.Position = UDim2.new(0.5, 0, 1, 4)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 12),
		PaddingBottom = UDim.new(0, 14),
		PaddingLeft = UDim.new(0, 16),
		PaddingRight = UDim.new(0, 16),
		Parent = card,
	})
	make(
		"UIListLayout",
		{ Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = card }
	)
	local nextNight = Ui.shout({
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundColor3 = Color3.fromHex("3C2878"),
		BackgroundTransparency = 0,
		Position = UDim2.fromScale(0.5, 0.95),
		Size = UDim2.fromScale(0.2, 0.065),
		Text = "",
		Thickness = 3,
		Parent = dawn,
	})
	corner().Parent = nextNight
	outline(4).Parent = nextNight
	make(
		"UIPadding",
		{ PaddingTop = UDim.new(0.2, 0), PaddingBottom = UDim.new(0.14, 0), Parent = nextNight }
	)

	local function line(order: number, height: number): Frame
		return make("Frame", {
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, height),
			Parent = card,
		})
	end

	local function row(place: number, result: any)
		local me = result.userId == player.UserId
		make("Frame", {
			BackgroundColor3 = if me then GOLD else Color3.fromHex("32235F"),
			LayoutOrder = place + 1,
			Size = UDim2.new(1, 0, 0, 40),
			Parent = card,
		}, {
			corner(12),
			if me then outline(3) else nil,
			make("Frame", {
				AnchorPoint = Vector2.new(0, 0.5),
				BackgroundColor3 = MEDALS[place] or Color3.fromHex("5A5082"),
				Position = UDim2.new(0, 8, 0.5, 0),
				Size = UDim2.fromOffset(28, 28),
			}, {
				corner(),
				make("UIStroke", { Color = BLACK, Thickness = 2 }),
				label(
					{ Size = UDim2.fromScale(1, 1), Text = tostring(place), TextColor3 = BLACK },
					{
						make(
							"UIPadding",
							{ PaddingTop = UDim.new(0.2, 0), PaddingBottom = UDim.new(0.2, 0) }
						),
					}
				),
			}),
			make("ImageLabel", {
				AnchorPoint = Vector2.new(0, 0.5),
				BackgroundColor3 = Color3.fromHex("C8AA8C"),
				Image = if result.userId > 0
					then `rbxthumb://type=AvatarHeadShot&id={result.userId}&w=48&h=48`
					else "",
				Position = UDim2.new(0, 44, 0.5, 0),
				Size = UDim2.fromOffset(30, 30),
			}, {
				corner(),
				make("UIStroke", { Color = BLACK, Thickness = 2 }),
				-- Fill-in townsfolk have no Roblox avatar: show their initial instead.
				if result.userId > 0
					then nil
					else Ui.shout({
						Size = UDim2.fromScale(1, 1),
						Text = string.sub(result.name, 1, 1),
						Thickness = 2,
					}),
			}),
			label({
				Position = UDim2.new(0, 84, 0.2, 0),
				Size = UDim2.new(0.45, -84, 0.6, 0),
				Text = if me then "You" else result.name,
				TextColor3 = if me then BLACK else WHITE,
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
			Ui.shout({
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -12, 0.18, 0),
				Size = UDim2.fromScale(0.5, 0.64),
				Text = string.upper(result.lasted or "Locked in all night"),
				TextColor3 = if me then WHITE else GOLD,
				TextXAlignment = Enum.TextXAlignment.Right,
				Thickness = 2,
			}),
		})
	end

	-- A top-3 finish asks to favorite, once per session (no rewards: Roblox forbids rewarding
	-- favorites). Inviting is the side menu's Invite tile, never an automatic prompt.
	local askedFavorite = false
	resultsEvent.OnClientEvent:Connect(function(results: { any })
		local topThree = false
		for i, result in results do
			-- Lasting the night counts too: a player who just won is the one to ask.
			if result.userId == player.UserId and (i <= 3 or result.lasted == nil) then
				topThree = true
			end
		end
		local ask: (() -> ())? = nil
		if topThree and not askedFavorite then
			askedFavorite = true
			ask = function()
				AvatarEditorService:PromptSetFavorite(game.PlaceId, Enum.AvatarItemType.Asset, true)
			end
		end
		if ask then
			task.delay(4, pcall, ask) -- after the Dawn card has had its moment
			-- Likes can't be prompted, only asked for (and never rewarded: Roblox rules).
			task.delay(9, pcall, StarterGui.SetCore, StarterGui, "SendNotification", {
				Title = "Enjoying Huss Huss Huss?",
				Text = "A thumbs up on the game page really helps a solo dev!",
				Duration = 8,
			})
		end
	end)

	resultsEvent.OnClientEvent:Connect(function(results: { any })
		for _, child in card:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		Ui.shout({
			LayoutOrder = 0,
			Size = UDim2.new(1, 0, 0, 30),
			Text = "WHO LASTED LONGEST",
			Thickness = 3,
			Parent = line(0, 30),
		})
		local mine = nil
		for i, result in results do
			if result.userId == player.UserId then
				mine = result
				if result.lasted == nil then -- resisted the party all night: the win
					holdResults(2.5)
					popBanner(
						"YOU LASTED UNTIL DAWN!",
						if result.firstDawn
							then `+{Night.firstDawnBonus} HUSS FIRST-NIGHT BONUS`
							else "LOCKED IN ALL NIGHT",
						2.5
					)
				end
			end
			if i <= 5 then
				row(i, result)
			end
		end
		if mine then
			make("Frame", {
				BackgroundColor3 = Color3.fromHex("5A4B96"),
				BorderSizePixel = 0,
				LayoutOrder = 50,
				Size = UDim2.new(1, 0, 0, 3),
				Parent = card,
			})
			local reward = line(51, 56)
			make("Frame", { -- coin
				AnchorPoint = Vector2.new(0, 0.5),
				BackgroundColor3 = Color3.fromHex("FFF096"),
				Position = UDim2.new(0, 4, 0.5, 0),
				Size = UDim2.fromOffset(46, 46),
				Parent = reward,
			}, {
				corner(),
				outline(3),
				label({
					FontFace = Ui.display,
					Size = UDim2.fromScale(1, 1),
					Text = "H",
					TextColor3 = Color3.fromHex("B4640A"),
				}, {
					make(
						"UIPadding",
						{ PaddingTop = UDim.new(0.18, 0), PaddingBottom = UDim.new(0.12, 0) }
					),
				}),
			})
			local earned = Ui.shout({
				Position = UDim2.fromOffset(60, 2),
				Size = UDim2.new(0.6, -60, 1, -4),
				Text = `+{mine.earned or 0} HUSS`,
				TextColor3 = GOLD,
				TextXAlignment = Enum.TextXAlignment.Left,
				Thickness = 4,
				Parent = reward,
			})
			-- Streak pay (Streak.luau) and the 2x boost multiply each other.
			local pay = mine.streakPay or (if mine.secondNight then 2 else 1)
			if mine.boosted or pay > 1 then
				local chip = Ui.shout({
					AnchorPoint = Vector2.new(1, 0.5),
					BackgroundColor3 = Color3.fromHex("5CC8C8"),
					BackgroundTransparency = 0,
					Position = UDim2.new(1, -4, 0.5, 0),
					Size = UDim2.fromOffset(110, 30),
					Text = if mine.boosted and pay > 1
						then `x{pay * 2} BOOST`
						elseif mine.boosted then "x2 BOOST"
						else `x{pay} STREAK`,
					Thickness = 2,
					Parent = reward,
				})
				corner().Parent = chip
				outline(3).Parent = chip
				make("UIPadding", {
					PaddingTop = UDim.new(0.18, 0),
					PaddingBottom = UDim.new(0.12, 0),
					Parent = chip,
				})
			end
			local pop = make("UIScale", { Scale = 1.5, Parent = earned })
			TweenService:Create(pop, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Scale = 1 })
				:Play()

			local detail = line(52, 32)
			Ui.shout({
				Size = UDim2.fromScale(0.55, 1),
				Text = `{mine.perfects} PERFECTS`
					.. if (mine.party or 0) > 0 then ` · {mine.party} PARTY PTS` else "",
				TextColor3 = Color3.fromHex("DCD2F5"),
				TextXAlignment = Enum.TextXAlignment.Left,
				Thickness = 2,
				Parent = detail,
			})
			local up = (mine.levelAfter or 1) > (mine.levelBefore or 1)
			local level = Ui.shout({
				AnchorPoint = Vector2.new(1, 0.5),
				BackgroundColor3 = if up
					then Color3.fromHex("5AD278")
					else Color3.fromHex("3C2D6E"),
				BackgroundTransparency = 0,
				Position = UDim2.fromScale(1, 0.5),
				Size = UDim2.fromScale(0.43, 1),
				Text = string.upper(
					if up
						then `LEVEL UP! {mine.station} LV {mine.levelAfter}`
						else `{mine.station} LV {mine.levelAfter or 1}`
				),
				Thickness = 2,
				Parent = detail,
			})
			corner().Parent = level
			outline(3).Parent = level
			make(
				"UIPadding",
				{ PaddingTop = UDim.new(0.2, 0), PaddingBottom = UDim.new(0.14, 0), Parent = level }
			)

			-- Next night: how close the next level is, and the second-night bonus, so one more
			-- night has a concrete payoff.
			local station = mine.station or "Basketball"
			local lv = tonumber(player:GetAttribute(`Lv_{station}`)) or mine.levelAfter or 1
			local xp = tonumber(player:GetAttribute(`XP_{station}`)) or 0
			local goals = {}
			if lv < Progress.maxLevel then
				local need = Progress.xpForLevel(lv + 1) - xp
				table.insert(
					goals,
					if need <= math.max(mine.points or 0, 1)
						then `ONE MORE NIGHT TO {string.upper(station)} LV {lv + 1}`
						else `{need} XP TO {string.upper(station)} LV {lv + 1}`
				)
			end
			local streak = mine.streak or tonumber(player:GetAttribute("SessionNights")) or 0
			if Streak.pay(streak + 1) > Streak.pay(streak) then
				table.insert(goals, `PAYS x{Streak.pay(streak + 1)}`)
			end
			if #goals > 0 then
				local nextLine = line(53, 34)
				local chip = Ui.shout({
					BackgroundColor3 = Color3.fromHex("FFCD3C"),
					BackgroundTransparency = 0,
					Size = UDim2.fromScale(1, 1),
					Text = "NEXT NIGHT: " .. table.concat(goals, " · "),
					TextColor3 = Color3.fromHex("23164B"),
					Thickness = 0,
					Parent = nextLine,
				})
				corner().Parent = chip
				outline(3).Parent = chip
				make("UIPadding", {
					PaddingTop = UDim.new(0.18, 0),
					PaddingBottom = UDim.new(0.12, 0),
					PaddingLeft = UDim.new(0, 8),
					PaddingRight = UDim.new(0, 8),
					Parent = chip,
				})
			end
		end
		-- The streak ladder: every reward, where you are, and what the next night wins. Short
		-- screens show a window round your spot instead of all six.
		if mine then
			local streak = mine.streak or tonumber(player:GetAttribute("SessionNights")) or 0
			local nextOne = Streak.nextAfter(streak)
			local header = line(54, 24)
			Ui.shout({
				Size = UDim2.fromScale(1, 1),
				-- Night 1 doubles as the intro: new players learn the streak exists here.
				Text = if nextOne and streak <= 1
					then `🔥 PLAY NIGHTS IN A ROW! {nextOne.nights - streak} MORE FOR {nextOne.name}`
					elseif
						nextOne
					then `🔥 STREAK {streak} · {nextOne.nights - streak} MORE FOR {nextOne.name}`
					else `🔥 STREAK {streak} · EVERY REWARD WON!`,
				TextColor3 = Color3.fromHex("FFB547"),
				Thickness = 2,
				Parent = header,
			})
			local shown = Streak.milestones
			if workspace.CurrentCamera.ViewportSize.Y < 500 then
				local first = 1
				for i, m in Streak.milestones do
					if m.nights <= streak then
						first = i -- the last one won
					end
				end
				first = math.clamp(first, 1, #Streak.milestones - 2)
				shown = {
					Streak.milestones[first],
					Streak.milestones[first + 1],
					Streak.milestones[first + 2],
				}
			end
			local track = line(55, 54)
			make("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, 4),
				Parent = track,
			})
			for i, m in shown do
				local won = m.nights <= streak
				local isNext = nextOne and m.nights == nextOne.nights
				local node = make("Frame", {
					BackgroundTransparency = 1,
					LayoutOrder = i,
					Size = UDim2.new(1 / #shown, -4, 1, 0),
					Parent = track,
				})
				local dot = Ui.shout({
					AnchorPoint = Vector2.new(0.5, 0),
					BackgroundColor3 = if won
						then Color3.fromHex("FF6B1A")
						else Color3.fromHex("32235F"),
					BackgroundTransparency = 0,
					Position = UDim2.fromScale(0.5, 0),
					Size = UDim2.fromOffset(30, 30),
					Text = if won then "✓" else tostring(m.nights),
					TextColor3 = if isNext then GOLD else WHITE,
					Thickness = 2,
					Parent = node,
				})
				corner().Parent = dot
				make("UIStroke", {
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					Color = if isNext
						then GOLD
						elseif won then Color3.fromHex("FFB547")
						else Color3.fromHex("5A43A0"),
					Thickness = 3,
					Parent = dot,
				})
				make("UIPadding", {
					PaddingTop = UDim.new(0.18, 0),
					PaddingBottom = UDim.new(0.12, 0),
					Parent = dot,
				})
				local label = Ui.shout({
					Position = UDim2.fromOffset(0, 33),
					Size = UDim2.new(1, 0, 0, 20),
					Text = m.short,
					TextColor3 = if won then Color3.fromHex("B4A5DC") else WHITE,
					TextWrapped = true,
					Thickness = 1.5,
					Parent = node,
				})
				-- One size for every label: short ones ("TICKET") would scale up past the rest.
				make("UITextSizeConstraint", { MaxTextSize = 11, Parent = label })
			end
		end
		-- Size the card to its rows (padding 12 + 14, 6 between rows).
		local height = 26
		for _, child in card:GetChildren() do
			if child:IsA("Frame") then
				height += child.Size.Y.Offset + 6
			end
		end
		card.Size = UDim2.new(0.4, 0, 0, height)
		fitCard()
	end)

	-- A click or tap on the world (not on any button) folds away the picker or the results.
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if
			gameProcessed
			or (
				input.UserInputType ~= Enum.UserInputType.MouseButton1
				and input.UserInputType ~= Enum.UserInputType.Touch
			)
		then
			return
		end
		local function inside(frame: GuiObject): boolean
			local p, s = frame.AbsolutePosition, frame.AbsoluteSize
			local x, y = input.Position.X, input.Position.Y
			return x >= p.X and x <= p.X + s.X and y >= p.Y and y <= p.Y + s.Y
		end
		if dusk.Visible and cards.Visible and not inside(cards) then
			setPickerOpen(false)
		elseif dawn.Visible and card.Visible and not inside(card) then
			setResultsOpen(false)
		end
	end)

	local fireworksEvent =
		ReplicatedStorage:WaitForChild("Leaderboards"):WaitForChild("Fireworks") :: RemoteEvent
	fireworksEvent.OnClientEvent:Connect(function(reason: string)
		if reason ~= "AllIn" then
			return
		end
		if gaveIn.Visible then -- you were the last one in: your screen first, then this
			allInPending = true
			tempt.Text = "EVERYONE GAVE IN · PARTY TILL 6 AM"
			return
		end
		showAllIn()
	end)

	-- Phase changes: show the right screen (the sky is Sky.luau) -----------------
	local function onPhase()
		local phase = ReplicatedStorage:GetAttribute("Phase")
		dusk.Visible = phase == "Dusk" -- everyone is asked, sitting-out players too
		dawn.Visible = phase == "Dawn"
		setPickerOpen(true) -- each Dusk and Dawn starts open
		setResultsOpen(not resultsHeld()) -- unless a celebration banner has the screen
		if phase ~= "Night" then
			prompt.Visible = false
		end
		-- The afterparty: the results card has its moment, then folds to its RESULTS button so the
		-- street (podium, dancing) is in view. Opening it again keeps it open.
		if phase == "Dawn" then
			resultsPinned = false
			dawnCount += 1
			local this = dawnCount
			task.delay(8, function()
				if this == dawnCount and not resultsPinned then
					setResultsOpen(false)
				end
			end)
		end
	end
	ReplicatedStorage:GetAttributeChangedSignal("Phase"):Connect(onPhase)
	onPhase()

	-- Countdowns tick once a second.
	task.spawn(function()
		while true do
			local endsAt = ReplicatedStorage:GetAttribute("PhaseEnds")
			if typeof(endsAt) == "number" then
				duskTitle.Text = `HUSS TONIGHT? · {Ui.countdown(endsAt)}`
				nextNight.Text = `NEXT NIGHT IN {Ui.countdown(endsAt)}`
			end
			task.wait(0.5)
		end
	end)
end

return NightScreens
