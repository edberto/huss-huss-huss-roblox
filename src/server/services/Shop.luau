--!strict
-- Cosmetics shop: buy and equip with Huss Points, and show equipped cosmetics to everyone:
-- a trail behind the character and an overhead tag with the player's rank and title.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Data = require(script.Parent.Data)
local QuestService = require(script.Parent.QuestService)

local remotes = ReplicatedStorage:WaitForChild("RhythmRemotes")
local buyEvent = Instance.new("RemoteFunction")
buyEvent.Name = "ShopBuy" -- client -> server: item id; returns nil or a failure reason
buyEvent.Parent = remotes
local equipEvent = Instance.new("RemoteFunction")
equipEvent.Name = "ShopEquip" -- client -> server: slot, item id or nil; returns nil or a reason
equipEvent.Parent = remotes

local function applyTrail(player: Player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	for _, name in { "HussTrail", "HussTrailTop", "HussTrailBottom" } do
		local old = root:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local item = Cosmetics.items[player:GetAttribute("Equipped_trail") :: string]
	if not item or not item.colors then
		return
	end
	local top = Instance.new("Attachment")
	top.Name = "HussTrailTop"
	top.Position = Vector3.new(0, 0.8, 0.4)
	top.Parent = root
	local bottom = Instance.new("Attachment")
	bottom.Name = "HussTrailBottom"
	bottom.Position = Vector3.new(0, -0.8, 0.4)
	bottom.Parent = root
	local trail = Instance.new("Trail")
	trail.Name = "HussTrail"
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Lifetime = 0.5
	trail.LightEmission = 0.6
	trail.Color = ColorSequence.new(
		Color3.fromHex(item.colors[1]),
		Color3.fromHex(item.colors[2] or item.colors[1])
	)
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.Parent = root
end

-- Hats: a few blocky parts welded to the head, sized from it (works for R6 and R15 heads).
local UP = CFrame.Angles(0, 0, math.rad(90)) -- a Cylinder's axis is X: this stands it up
local function hatPart(
	hat: Model,
	head: BasePart,
	size: Vector3,
	offset: CFrame,
	color: string,
	shape: Enum.PartType
)
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.Color = Color3.fromHex(color)
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
	p.CFrame = head.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = head, p
	weld.Parent = p
	p.Parent = hat
end

local function applyHat(player: Player)
	local head = player.Character and player.Character:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end
	local old = (player.Character :: Model):FindFirstChild("HussHat")
	if old then
		old:Destroy()
	end
	local id = player:GetAttribute("Equipped_hat")
	local item = Cosmetics.items[id :: string]
	if not item or not item.colors then
		return
	end
	local hat = Instance.new("Model")
	hat.Name = "HussHat"
	local w, h = math.max(head.Size.X, head.Size.Z), head.Size.Y
	local top = h / 2
	local cyl, ball = Enum.PartType.Cylinder, Enum.PartType.Ball
	local main, trim = item.colors[1], item.colors[2] or item.colors[1]
	if id == "hat_santa" then
		hatPart(
			hat,
			head,
			Vector3.new(0.28, w * 1.08, w * 1.08),
			CFrame.new(0, top, 0) * UP,
			trim,
			cyl
		)
		for i, scale in { 0.9, 0.7, 0.5 } do
			local y = top + 0.2 + (i - 0.5) * 0.3 * h
			hatPart(
				hat,
				head,
				Vector3.new(0.32 * h, w * scale, w * scale),
				CFrame.new(0, y, 0.08 * i) * UP,
				main,
				cyl
			)
		end
		hatPart(hat, head, Vector3.one * 0.38 * w, CFrame.new(0, top + 0.2 + h, 0.42), trim, ball)
	elseif id == "hat_sunrise" then -- a band with sun rays standing up round it
		hatPart(
			hat,
			head,
			Vector3.new(0.2 * h, w * 1.08, w * 1.08),
			CFrame.new(0, top - 0.05 * h, 0) * UP,
			trim,
			cyl
		)
		for i = 0, 6 do
			local angle = i / 7 * math.pi * 2
			local tall = if i % 2 == 0 then 0.6 else 0.4
			hatPart(
				hat,
				head,
				Vector3.new(0.18 * w, tall * h, 0.08 * w),
				CFrame.Angles(0, angle, 0)
					* CFrame.new(0, top + tall * h / 2, -0.5 * w)
					* CFrame.Angles(math.rad(-12), 0, 0),
				main,
				Enum.PartType.Block
			)
		end
	elseif id == "hat_chef" then
		hatPart(
			hat,
			head,
			Vector3.new(0.55 * h, w * 0.95, w * 0.95),
			CFrame.new(0, top + 0.25 * h, 0) * UP,
			main,
			cyl
		)
		hatPart(hat, head, Vector3.one * 1.05 * w, CFrame.new(0, top + 0.75 * h, 0), main, ball)
	else -- headband / sweatband: a band round the forehead with a stripe
		hatPart(
			hat,
			head,
			Vector3.new(0.22 * h, w * 1.06, w * 1.06),
			CFrame.new(0, 0.22 * h, 0) * UP,
			main,
			cyl
		)
		hatPart(
			hat,
			head,
			Vector3.new(0.07 * h, w * 1.08, w * 1.08),
			CFrame.new(0, 0.22 * h, 0) * UP,
			trim,
			cyl
		)
	end
	hat.Parent = player.Character
end

local function applyTag(player: Player)
	local head = player.Character and player.Character:FindFirstChild("Head")
	if not head then
		return
	end
	local tag = head:FindFirstChild("HussTag") :: BillboardGui?
	if not tag then
		local gui = Instance.new("BillboardGui")
		gui.Name = "HussTag"
		gui.Size = UDim2.fromOffset(200, 26)
		gui.StudsOffset = Vector3.new(0, 2.6, 0)
		gui.MaxDistance = 80
		local text = Instance.new("TextLabel")
		text.Name = "Text"
		text.BackgroundTransparency = 1
		text.Size = UDim2.fromScale(1, 1)
		text.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
		text.TextScaled = true
		text.TextColor3 = Color3.fromHex("3DFFB0")
		text.TextStrokeTransparency = 0.4
		text.Parent = gui
		gui.Parent = head
		tag = gui
	end
	local item = Cosmetics.items[player:GetAttribute("Equipped_title") :: string]
	local rank = tostring(player:GetAttribute("Rank") or "Rookie")
	local label = (tag :: BillboardGui):FindFirstChild("Text") :: TextLabel
	local text = if item then `{rank} · {item.name}` else rank
	local vip = player:GetAttribute("VIP") == true
	label.Text = if vip then `👑 VIP · {text}` else text
	-- VIP: white text under a gold gradient with a thick dark-gold outline, a bit bigger.
	label.TextColor3 = if vip then Color3.new(1, 1, 1) else Color3.fromHex("3DFFB0")
	label.TextStrokeTransparency = if vip then 1 else 0.4
	(tag :: BillboardGui).Size = if vip
		then UDim2.fromOffset(240, 32)
		else UDim2.fromOffset(200, 26)
	local gold = label:FindFirstChild("VipGold")
	if vip and not gold then
		local gradient = Instance.new("UIGradient")
		gradient.Name = "VipGold"
		gradient.Rotation = 90
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHex("FFF4B8")),
			ColorSequenceKeypoint.new(0.5, Color3.fromHex("FFD34D")),
			ColorSequenceKeypoint.new(1, Color3.fromHex("E89B1A")),
		})
		gradient.Parent = label
		local stroke = Instance.new("UIStroke")
		stroke.Name = "VipStroke"
		stroke.Color = Color3.fromHex("5A3300")
		stroke.Thickness = 2
		stroke.Parent = label
	elseif not vip and gold then
		gold:Destroy()
		local stroke = label:FindFirstChild("VipStroke")
		if stroke then
			stroke:Destroy()
		end
	end
end

buyEvent.OnServerInvoke = function(player: Player, id: unknown): string?
	if typeof(id) ~= "string" then
		return "NotForSale"
	end
	local refused = Data.update(player, function(data)
		return Cosmetics.buy(data :: any, id)
	end, "Shop", id)
	if not refused then
		QuestService.add(player, "shopBuy", 1)
	end
	return refused
end

equipEvent.OnServerInvoke = function(player: Player, slot: unknown, id: unknown): string?
	if typeof(slot) ~= "string" or (id ~= nil and typeof(id) ~= "string") then
		return "BadSlot"
	end
	return Data.update(player, function(data)
		return Cosmetics.equip(data :: any, slot, id :: string?)
	end)
end

Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Head")
		character:WaitForChild("HumanoidRootPart")
		applyTrail(player)
		applyTag(player)
		applyHat(player)
	end)
	-- Avatars can resize after spawning: fit the hat again once the look has loaded.
	player.CharacterAppearanceLoaded:Connect(function()
		applyHat(player)
	end)
	player:GetAttributeChangedSignal("Equipped_hat"):Connect(function()
		applyHat(player)
	end)
	player:GetAttributeChangedSignal("Equipped_trail"):Connect(function()
		applyTrail(player)
	end)
	player:GetAttributeChangedSignal("Equipped_title"):Connect(function()
		applyTag(player)
	end)
	player:GetAttributeChangedSignal("Rank"):Connect(function()
		applyTag(player)
	end)
	player:GetAttributeChangedSignal("VIP"):Connect(function()
		applyTag(player)
	end)
end)

return {}
