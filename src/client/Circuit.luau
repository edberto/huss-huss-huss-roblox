--!strict
-- The night circuit on screen: while the server's "RunTo" is set, "RUN TO THE GARAGE!" with a
-- bar for the run and a marker over the next spot; for the last Night.rushTime, the DAWN RUSH
-- banner (every hit pays double).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Night = require(ReplicatedStorage.Shared.Night)
local StationFx = require(script.Parent.StationFx)
local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer
local Circuit = {}

local SPOTS = { Basketball = "DRIVEWAY", Gym = "GARAGE", Burgers = "KITCHEN" }
local GOLD = Color3.fromHex("FFD246")

function Circuit.start()
	local gui = Ui.make("ScreenGui", {
		Name = "Circuit",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 8,
		Parent = player:WaitForChild("PlayerGui"),
	})

	-- The run ------------------------------------------------------------------------------------
	local run = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		-- Top: the middle is the player's own character, and no temptations come on the run.
		Position = UDim2.fromScale(0.5, 0.35), -- under the LOCKED IN line
		Size = UDim2.fromScale(0.6, 0.16),
		Visible = false,
		Parent = gui,
	})
	local runText =
		Ui.shout({ Size = UDim2.fromScale(1, 0.55), Text = "", TextColor3 = GOLD, Parent = run })
	Ui.shout({
		Position = UDim2.fromScale(0, 0.58),
		Size = UDim2.fromScale(1, 0.2),
		Text = "KEEP YOUR COMBO · DODGE THE PARTIERS",
		Thickness = 2,
		Parent = run,
	})
	local barBack = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Color3.fromHex("140C28"),
		Position = UDim2.fromScale(0.5, 0.86),
		Size = UDim2.fromScale(0.45, 0.1),
		Parent = run,
	}, { Ui.corner() })
	local barFill = Ui.make(
		"Frame",
		{ BackgroundColor3 = GOLD, Size = UDim2.fromScale(1, 1), Parent = barBack },
		{ Ui.corner() }
	)
	-- Over the next spot, seen through walls.
	local marker = Ui.make("BillboardGui", {
		AlwaysOnTop = true,
		Enabled = false,
		Size = UDim2.fromOffset(140, 56),
		StudsOffset = Vector3.new(0, 3, 0),
		ResetOnSpawn = false,
		Parent = gui.Parent, -- a BillboardGui inside a ScreenGui never draws
	}, { Ui.shout({ Size = UDim2.fromScale(1, 1), Text = "▼ HERE", TextColor3 = GOLD }) })

	local function onRun()
		local to = player:GetAttribute("RunTo")
		run.Visible = typeof(to) == "string"
		if typeof(to) ~= "string" then
			marker.Enabled = false
			return
		end
		runText.Text = `RUN TO THE {SPOTS[to] or string.upper(to)}!`
		StationFx.play("tempo", 1.2)
		barFill.Size = UDim2.fromScale(1, 1)
		TweenService:Create(barFill, TweenInfo.new(Night.runTime, Enum.EasingStyle.Linear), {
			Size = UDim2.fromScale(0, 1),
		}):Play()
		local homes = workspace:FindFirstChild("Homes")
		local home = homes and homes:FindFirstChild(tostring(player:GetAttribute("Home")))
		local spot = home
			and (home:FindFirstChild(`PracticeSpot_{to}`) or home:FindFirstChild("PracticeSpot"))
		marker.Adornee = spot :: any
		marker.Enabled = spot ~= nil
		-- Turn the camera to face the next spot from behind the player, so they see where to go.
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if spot and root and spot:IsA("BasePart") then
			task.defer(function() -- after the camera switches back to following the player
				local camera = workspace.CurrentCamera
				local flat = (spot.Position - root.Position) * Vector3.new(1, 0, 1)
				local dir = if flat.Magnitude > 0.1 then flat.Unit else -camera.CFrame.LookVector
				camera.CFrame =
					CFrame.lookAt(root.Position - dir * 12 + Vector3.new(0, 6, 0), spot.Position)
			end)
		end
	end
	player:GetAttributeChangedSignal("RunTo"):Connect(onRun)
	onRun()

	-- Dawn Rush ----------------------------------------------------------------------------------
	local rushScale = Ui.make("UIScale", {})
	local rush, rushText = Ui.pill({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 86), -- under the night clock and DAWN IN line
		Size = UDim2.fromOffset(250, 42),
		Visible = false,
		Parent = gui,
	}, "FF2E93", "8A3CFF")
	rushScale.Parent = rush
	rushText.Text = "DAWN RUSH · HITS x2"
	local function onRush()
		local on = ReplicatedStorage:GetAttribute("Rush") == true
			and ReplicatedStorage:GetAttribute("Phase") == "Night"
			and player:GetAttribute("Team") == "Trainer"
		if on and not rush.Visible then
			StationFx.play("huss6")
			rushScale.Scale = 1.6
			TweenService:Create(
				rushScale,
				TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			):Play()
		end
		rush.Visible = on
	end
	ReplicatedStorage:GetAttributeChangedSignal("Rush"):Connect(onRush)
	ReplicatedStorage:GetAttributeChangedSignal("Phase"):Connect(onRush)
	player:GetAttributeChangedSignal("Team"):Connect(onRush)
	onRush()
end

return Circuit
