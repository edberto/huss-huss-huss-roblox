--!strict
-- The night circuit on screen: while the server's "RunTo" is set, "RUN TO THE GARAGE!" with a
-- bar for the run, a glowing path on the floor to the next spot and the camera turned along it
-- (practice resumes as soon as they get there); for the last Night.rushTime, the DAWN RUSH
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
	local runHint = Ui.shout({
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
	-- A glowing line on the floor from the player to the next spot. The kitchen has no street
	-- door: from the garage the way in is the doorway at the back of the dividing wall.
	local pathParts: { Instance } = {}
	local function clearPath()
		for _, part in pathParts do
			part:Destroy()
		end
		table.clear(pathParts)
	end
	local function routeTo(home: Model, to: string): { Vector3 }?
		local spot = (
			home:FindFirstChild(`PracticeSpot_{to}`) or home:FindFirstChild("PracticeSpot")
		) :: BasePart?
		if not spot then
			return nil
		end
		-- The spot floats above the floor: find the floor under it (characters ignored).
		local params = RaycastParams.new()
		params.RespectCanCollide = true
		params.FilterDescendantsInstances = { player.Character :: Instance }
		local below = workspace:Raycast(spot.Position, Vector3.new(0, -12, 0), params)
		local floor = (if below then below.Position.Y else spot.Position.Y - 2.5) + 0.15
		local function at(v: Vector3): Vector3
			return Vector3.new(v.X, floor, v.Z)
		end
		local divider = home:FindFirstChild("Divider") :: BasePart?
		local door = home:FindFirstChild("DividerHeader") :: BasePart?
		local from = player:GetAttribute("Station")
		if to == "Burgers" and from == "Gym" and divider and door then
			local normal = divider.CFrame.RightVector * Vector3.new(1, 0, 1)
			local gym = home:FindFirstChild("PracticeSpot_Gym") :: BasePart?
			local side = if gym and (gym.Position - divider.Position):Dot(normal) < 0 then -1 else 1
			return {
				at(door.Position + normal * side * 2.5), -- garage side of the doorway
				at(door.Position - normal * side * 4.5), -- kitchen side, clear of the counter
				at(spot.Position),
			}
		end
		return { at(spot.Position) }
	end
	local function drawPath(start: Vector3, route: { Vector3 })
		clearPath()
		local points = { Vector3.new(start.X, route[1].Y, start.Z) }
		for _, point in route do
			table.insert(points, point)
		end
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local length = (b - a).Magnitude
			if length > 0.1 then
				local part = Ui.make("Part", {
					Anchored = true,
					CanCollide = false,
					CanQuery = false,
					CanTouch = false,
					CastShadow = false,
					Color = GOLD,
					Material = Enum.Material.Neon,
					Size = Vector3.new(1.2, 0.1, length),
					CFrame = CFrame.lookAt((a + b) / 2, b),
					Transparency = 0.25,
					Parent = workspace,
				})
				table.insert(pathParts, part)
			end
		end
		local last = points[#points]
		table.insert(
			pathParts,
			Ui.make("Part", { -- a ring on the spot itself
				Anchored = true,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
				Color = GOLD,
				Material = Enum.Material.Neon,
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.1, 4, 4),
				CFrame = CFrame.new(last) * CFrame.Angles(0, 0, math.rad(90)),
				Transparency = 0.4,
				Parent = workspace,
			})
		)
	end

	local function onRun()
		local to = player:GetAttribute("RunTo")
		run.Visible = typeof(to) == "string"
		if typeof(to) ~= "string" then
			clearPath()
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
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local route = home and routeTo(home :: Model, to)
		if not route or not root then
			return
		end
		drawPath(root.Position, route)
		runHint.Text = if #route > 1
			then "THROUGH THE BACK DOOR · FOLLOW THE GOLD LINE"
			else "KEEP YOUR COMBO · DODGE THE PARTIERS"
		-- Out on the driveway: camera behind the player, facing the path. Indoors (garage to
		-- kitchen) the camera stays where the practice view left it, looking into the garage at the
		-- doorway: pulled back 12 studs it ended up inside a wall.
		if #route > 1 then
			return
		end
		task.defer(function() -- after the camera switches back to following the player
			local camera = workspace.CurrentCamera
			local flat = (route[1] - root.Position) * Vector3.new(1, 0, 1)
			local dir = if flat.Magnitude > 0.1 then flat.Unit else -camera.CFrame.LookVector
			Ui.aimCamera(
				CFrame.lookAt(
					root.Position - dir * 12 + Vector3.new(0, 6, 0),
					root.Position + dir * 10
				)
			)
		end)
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
	local rushAnnounced = false
	local function onRush()
		local on = ReplicatedStorage:GetAttribute("Rush") == true
			and ReplicatedStorage:GetAttribute("Phase") == "Night"
			and player:GetAttribute("Team") == "Trainer"
		-- Out of the way of the Invite flyer and temptation prompts (it sat on top of them).
		local covered = player:GetAttribute("FlyerUp") == true
			or player:GetAttribute("PromptUp") == true
		if on and not rushAnnounced then -- the slam and voice once, when the rush starts
			rushAnnounced = true
			StationFx.play("huss6")
			rushScale.Scale = 1.6
			TweenService:Create(
				rushScale,
				TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			):Play()
		elseif not on then
			rushAnnounced = false
		end
		rush.Visible = on and not covered
	end
	ReplicatedStorage:GetAttributeChangedSignal("Rush"):Connect(onRush)
	ReplicatedStorage:GetAttributeChangedSignal("Phase"):Connect(onRush)
	player:GetAttributeChangedSignal("Team"):Connect(onRush)
	player:GetAttributeChangedSignal("FlyerUp"):Connect(onRush)
	player:GetAttributeChangedSignal("PromptUp"):Connect(onRush)
	onRush()
end

return Circuit
