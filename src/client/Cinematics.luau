--!strict
-- Short camera moments (players skip them with a tap): night falls (a sweep from over the party
-- house down to your station, ~2 s, inside the beat's lead-in) and the Dawn Rush punch (a zoom
-- kick while you keep playing). No Dawn shot: the results card covers the screen then.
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
		-- ">" not an arrow: the display font has no arrow glyph
		play("PARTY NIGHT", "1 · DRIVEWAY  >  2 · GARAGE  >  3 · KITCHEN", {
			{ CFrame.lookAt(over, target.Position), 0.6 },
			{ target, 1.3 },
		}, updateCamera)
		busy = false
	end

	-- Dusk and Dawn happen in front of the party house: frame the podium, the house behind it, from
	-- the crowd's side (the camera otherwise keeps whatever angle the night left it at).
	local function frameGathering()
		local podium = ReplicatedStorage:GetAttribute("Podium")
		if typeof(podium) ~= "Vector3" then
			return
		end
		-- After the server has moved the character: the camera module snaps behind a teleported
		-- character, so frame it once that's done (and again in case the move arrived late).
		task.wait(0.8)
		-- A held shot: the Custom camera would re-centre on the head and hide the steps' names
		-- behind the bottom buttons. Walking, or the next phase, hands the camera back.
		local phase = ReplicatedStorage:GetAttribute("Phase")
		camera.CameraType = Enum.CameraType.Scriptable
		local shot = CFrame.lookAt(podium + Vector3.new(20, 6, 0), podium + Vector3.new(0, 2, 0))
		camera.CFrame = shot
		repeat
			task.wait(0.1)
			local character = Players.LocalPlayer.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local walking = humanoid and humanoid.MoveDirection.Magnitude > 0
		until walking or ReplicatedStorage:GetAttribute("Phase") ~= phase or camera.CFrame ~= shot
		if camera.CFrame == shot then -- not if another shot (the night sweep) took over
			camera.CameraType = Enum.CameraType.Custom
		end
	end

	ReplicatedStorage:GetAttributeChangedSignal("Phase"):Connect(function()
		local phase = ReplicatedStorage:GetAttribute("Phase")
		if phase == "Night" then
			task.spawn(nightFalls)
		elseif phase == "Dusk" or phase == "Dawn" then
			task.spawn(frameGathering)
		end
	end)

	-- Dawn Rush: a zoom kick, play goes on (none with calm flashing on).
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
