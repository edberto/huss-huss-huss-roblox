--!strict
-- First-night tutorial (design doc): a new player's first night shows short hints at the moment
-- each thing first matters. Reaching Dawn completes it (+100 HP, saved).
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("RhythmRemotes")

local HINTS = {
	dusk = if game:GetService("UserInputService").TouchEnabled
		then "Tonight: hoops, gym, then burgers. Tap HUSS! Earbuds? Tap Settings"
		else "Tonight: hoops, gym, then burgers. Hit HUSS!",
	beat = "Tap when the ring closes on the circle. Get 4 in a row!",
	skill = "Orange circle = skill move, x2!",
	temptation = "Say no! Tap before it runs out",
	partiers = "Partiers will distract you. Last till dawn!",
	done = "First night done! +100 Huss. Spend it in the Shop",
}

local Tutorial = {}

function Tutorial.start()
	if player:GetAttribute("TutorialDone") == nil then
		player:GetAttributeChangedSignal("TutorialDone"):Wait()
	end
	if player:GetAttribute("TutorialDone") == true then
		return
	end

	local gui = Ui.make("ScreenGui", {
		Name = "Tutorial",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 6,
		Parent = player:WaitForChild("PlayerGui"),
	})
	-- Hint card: bottom left, just above the beat track and beside the side buttons, so it never
	-- covers the player's avatar, the HUSS button or the temptation prompt. Pops in when it changes.
	local cardScale = Ui.make("UIScale", {})
	local card = Ui.label({
		AnchorPoint = Vector2.new(0, 1),
		BackgroundColor3 = Ui.colors.cream,
		BackgroundTransparency = 0,
		Position = UDim2.new(0, 150, 0.86, 0),
		Size = UDim2.fromScale(0.34, 0.07),
		TextColor3 = Ui.colors.navy,
		TextWrapped = true,
		Visible = false,
		Parent = gui,
	}, {
		Ui.corner(14),
		cardScale,
		Ui.make("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Color3.new(0, 0, 0),
			Thickness = 3,
		}),
		Ui.make("UIPadding", {
			PaddingTop = UDim.new(0.16, 0),
			PaddingBottom = UDim.new(0.16, 0),
			PaddingLeft = UDim.new(0.1, 0),
			PaddingRight = UDim.new(0.04, 0),
		}),
		Ui.make("Frame", { -- the "i" badge
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Color3.fromHex("50DCFF"),
			Position = UDim2.new(0, -18, 0.5, 0),
			Size = UDim2.fromScale(1.15, 1.15),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
		}, {
			Ui.corner(),
			Ui.make("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2.5 }),
			Ui.shout({ Size = UDim2.fromScale(1, 1), Text = "i", Thickness = 2 }),
		}),
	})
	-- At Dusk the bottom holds the DONE and SKIP buttons, so the Dusk hint sits under the title.
	local function place()
		local height = workspace.CurrentCamera.ViewportSize.Y
		if ReplicatedStorage:GetAttribute("Phase") == "Dusk" then
			card.AnchorPoint = Vector2.new(0.5, 0)
			card.Position = UDim2.fromScale(0.5, 0.13)
		else
			card.AnchorPoint = Vector2.new(0, 1)
			card.Position = UDim2.fromOffset(150 * Ui.hudScale(), height - Ui.trackClearance() - 6)
		end
	end
	Ui.onResize(place)
	ReplicatedStorage:GetAttributeChangedSignal("Phase"):Connect(place)

	local shown: { [string]: boolean } = {}
	local learned, misses = false, 0
	local token = 0
	local function hint(key: string, seconds: number)
		if shown[key] then
			return
		end
		if player:GetAttribute("Team") == "Partier" and key ~= "done" then
			return -- trainer hints only; partiers have their own give-in card
		end
		shown[key] = true
		token += 1
		local mine = token
		card.Text = HINTS[key]
		card.Visible = true
		cardScale.Scale = 0.8
		TweenService:Create(cardScale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 })
			:Play()
		task.delay(seconds, function()
			if token == mine then
				card.Visible = false
			end
		end)
	end

	local function onPhase()
		local phase = ReplicatedStorage:GetAttribute("Phase")
		if phase == "Dusk" then
			hint("dusk", 12)
		elseif phase == "Night" then
			hint("beat", 45) -- stays until they get the beat (see Result below)
			task.delay(35, hint, "partiers", 8)
		elseif phase == "Dawn" and shown.beat then
			hint("done", 8)
			remotes:WaitForChild("CompleteTutorial"):InvokeServer()
			task.delay(10, gui.Destroy, gui)
		end
	end
	ReplicatedStorage:GetAttributeChangedSignal("Phase"):Connect(onPhase)
	onPhase()
	-- Giving in clears any trainer hint so it never sits over the give-in card.
	player:GetAttributeChangedSignal("Team"):Connect(function()
		if player:GetAttribute("Team") == "Partier" then
			token += 1
			card.Visible = false
		end
	end)

	remotes
		:WaitForChild("Result").OnClientEvent
		:Connect(function(_beat, grade, _earned, _total, combo, skill)
			-- The beat hint stays up until 4 in a row, and comes back after 4 misses running.
			if not learned and typeof(combo) == "number" and combo >= 4 then
				learned = true
				if card.Text == HINTS.beat then
					token += 1
					card.Visible = false
				end
			elseif not learned and grade == "Miss" then
				misses += 1
				if misses >= 4 then
					misses = 0
					shown.beat = nil
					hint("beat", 20)
				end
			end
			if grade ~= "Miss" then
				misses = 0
			end
			if skill then
				hint("skill", 6)
			end
		end)
	remotes:WaitForChild("Temptation").OnClientEvent:Connect(function()
		hint("temptation", 4)
	end)
end

return Tutorial
