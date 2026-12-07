--!strict
-- Short camera moments (players skip them with a tap): night falls (a sweep from over the party
-- house down to your station, ~2 s, inside the beat's lead-in), the Dawn Rush punch (a zoom
-- kick while you keep playing) and Dawn (the street's top trainer, ~3 s).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local Cinematics = {}

local function lawn(): BasePart?
	local town = workspace:FindFirstChild("Town")
	local house = town and town:FindFirstChild("PartyHouse")
	return house and house:FindFirstChild("Lawn") :: BasePart?
end

-- Plays `shots` (each { cframe, seconds }) with a title; returns when done or skipped.
-- `restore` runs at the end either way.
local function play(title: string, sub: string, shots: { { any } }, restore: () -> ())
	local gui = Ui.make("ScreenGui", {
		Name = "Cinematic",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 19,
		Parent = player:WaitForChild("PlayerGui"),
	})
	local scale = Ui.make("UIScale", { Scale = 1.5 })
	local titleLabel = Ui.shout({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromScale(0.7, 0.12),
		Text = title,
		TextColor3 = Color3.fromHex("FFD246"),
		Parent = gui,
	})
	scale.Parent = titleLabel
	Ui.shout({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.37),
		Size = UDim2.fromScale(0.6, 0.05),
		Text = sub,
		Thickness = 2,
		Parent = gui,
	})
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	Ui.label({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.97),
		Size = UDim2.fromScale(0.3, 0.035),
		Text = "Tap to skip",
		TextTransparency = 0.3,
		Parent = gui,
	})
	local finished = false
	local skip = UserInputService.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if
			kind == Enum.UserInputType.MouseButton1
			or kind == Enum.UserInputType.Touch
			or input.KeyCode == Enum.KeyCode.ButtonA
		then
			finished = true
		end
	end)
	camera.CameraType = Enum.CameraType.Scriptable
	for _, shot in shots do
		if finished then
			break
		end
		local tween = TweenService:Create(
			camera,
			TweenInfo.new(shot[2], Enum.EasingStyle.Quart, Enum.EasingDirection.InOut),
			{ CFrame = shot[1] }
		)
		tween:Play()
		local ends = os.clock() + shot[2]
		while os.clock() < ends and not finished do
			task.wait()
		end
		tween:Cancel()
	end
	skip:Disconnect()
	gui:Destroy()
	restore()
end

function Cinematics.start(updateCamera: () -> ())
	local busy = false
	local function nightFalls()
		local spot = lawn()
		if busy or not spot or player:GetAttribute("Team") ~= "Trainer" then
			return
		end
		busy = true
		task.wait() -- after updateCamera put the practice view in place
		local target = camera.CFrame
		local over = spot.Position + Vector3.new(0, 45, 0)
		camera.CFrame = CFrame.lookAt(over + (target.Position - over) * -0.3, target.Position)
		play("PARTY NIGHT", "1 · DRIVEWAY  →  2 · GARAGE  →  3 · KITCHEN", {
			{ CFrame.lookAt(over, target.Position), 0.6 },
			{ target, 1.3 },
		}, updateCamera)
		busy = false
	end

	local function dawn(results: { any })
		local top = results[1]
		local who = top and top.lasted == nil and Players:GetPlayerByUserId(top.userId or 0)
		local character = who and who.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if busy or not root or not who then
			return
		end
		busy = true
		local at = root.Position
		play("LOCKED IN ALL NIGHT", string.upper(who.DisplayName), {
			{ CFrame.lookAt(at + Vector3.new(14, 7, 14), at), 0.8 },
			{ CFrame.lookAt(at + Vector3.new(-8, 3, 9), at + Vector3.new(0, 1.5, 0)), 2 },
		}, updateCamera)
		busy = false
	end

	ReplicatedStorage:GetAttributeChangedSignal("Phase"):Connect(function()
		if ReplicatedStorage:GetAttribute("Phase") == "Night" then
			task.spawn(nightFalls)
		end
	end)
	local remotes = ReplicatedStorage:WaitForChild("RhythmRemotes")
	;(remotes:WaitForChild("NightResults") :: RemoteEvent).OnClientEvent:Connect(function(results)
		task.spawn(dawn, results)
	end)

	-- Dawn Rush: a zoom kick and a short shake, play goes on (none with calm flashing on).
	ReplicatedStorage:GetAttributeChangedSignal("Rush"):Connect(function()
		if
			ReplicatedStorage:GetAttribute("Rush") ~= true
			or player:GetAttribute("CalmFlashing") == true
			or player:GetAttribute("Team") ~= "Trainer"
		then
			return
		end
		local base = camera.FieldOfView
		local kick = TweenService:Create(camera, TweenInfo.new(0.12), { FieldOfView = base + 14 })
		kick:Play()
		kick.Completed:Wait()
		TweenService:Create(
			camera,
			TweenInfo.new(0.5, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out),
			{ FieldOfView = base }
		):Play()
	end)
end

return Cinematics
