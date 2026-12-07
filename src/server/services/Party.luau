--!strict
-- Partier abilities: Invite, Speaker, Dance (design doc: partiers). A partier near a trainer
-- uses an ability on them; the server checks team, range, cooldown and the trainer's shield.
-- Party points go to the player's "PartyPoints" attribute and count at Dawn.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Night = require(ReplicatedStorage.Shared.Night)
local Data = require(script.Parent.Data)
local Focus = require(script.Parent.Focus)
local QuestService = require(script.Parent.QuestService)
local Rhythm = require(script.Parent.Rhythm)

local Party = {}

local remotes = ReplicatedStorage:WaitForChild("RhythmRemotes")
local abilityEvent = Instance.new("RemoteEvent")
abilityEvent.Name = "PartyAbility" -- client -> server: ability, target (Player)
abilityEvent.Parent = remotes
local effectEvent = Instance.new("RemoteEvent")
effectEvent.Name = "PartyEffect" -- server -> target client: ability, duration, from (Player)
effectEvent.Parent = remotes

local cooldowns: { [Player]: { [string]: number } } = {}
local shields: { [Player]: number } = {}
local lastTempter: { [Player]: Player } = {}
local tagReady: { [Player]: number } = {} -- partier: when they can tag again
local tagImmune: { [Player]: number } = {} -- trainer: when they can be tagged again

local function root(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function addPoints(player: Player, points: number)
	player:SetAttribute("PartyPoints", (tonumber(player:GetAttribute("PartyPoints")) or 0) + points)
end

-- A trainer (player or NPC) gave in right after this partier tempted them.
function Party.creditDragIn(tempter: Player)
	if tempter.Parent then
		addPoints(tempter, Night.giveInBonus)
		Data.recordStats(tempter, { draggedIn = 1 })
		QuestService.add(tempter, "dragIn", 1)
	end
end

-- Called by Round when a trainer gives in: whoever tempted them last gets the bonus.
function Party.creditGiveIn(trainer: Player)
	local tempter = lastTempter[trainer]
	lastTempter[trainer] = nil
	if tempter then
		Party.creditDragIn(tempter)
	end
end

-- For abilities aimed at NPC trainers (Npcs): the same team and cooldown rules as players.
-- Returns the ability's spec if it can be used now, and starts its cooldown.
function Party.spend(partier: Player, ability: unknown): { cooldown: number, points: number }?
	local spec = if typeof(ability) == "string" then (Night.abilities :: any)[ability] else nil
	if not spec or partier:GetAttribute("Team") ~= "Partier" then
		return nil
	end
	local now = os.clock()
	local mine = cooldowns[partier] or {}
	cooldowns[partier] = mine
	if now < (mine[ability :: string] or 0) then
		return nil
	end
	mine[ability :: string] = now + spec.cooldown
	return spec
end

function Party.addPoints(partier: Player, points: number)
	addPoints(partier, points)
end

Party.abilityEvent = abilityEvent

function Party.reset(player: Player)
	cooldowns[player] = nil
	shields[player] = nil
	lastTempter[player] = nil
	player:SetAttribute("PartyPoints", 0)
end

local function rootOfSource(source: Player | Model): BasePart?
	local character = if source:IsA("Player") then source.Character else source
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function sourceInRange(source: Player | Model, trainer: Player): boolean
	local a, b = rootOfSource(source), root(trainer)
	return a ~= nil and b ~= nil and (a.Position - b.Position).Magnitude <= Night.abilityRange
end

-- Applies an ability from a partier (player or NPC model) to a trainer. Checks the phase, range
-- and the trainer's shields (the short immunity after a hit, and the streak shield that blocks
-- everything); returns true when it landed. Cooldowns are the caller's job.
-- `onDrain` receives focus drained by a Dance (party points for player partiers).
function Party.apply(
	source: Player | Model,
	trainer: Player,
	ability: string,
	onDrain: ((number) -> ())?
): boolean
	local spec = Night.abilities[ability]
	if
		not spec
		or not Focus.isTrainer(trainer)
		or ReplicatedStorage:GetAttribute("Phase") ~= "Night"
		or trainer:GetAttribute("RunTo") ~= nil -- on the run only tags count
	then
		return false
	end
	local now = os.clock()
	if now < (shields[trainer] or 0) or not sourceInRange(source, trainer) then
		return false
	end
	shields[trainer] = now + Night.shieldTime
	-- The streak shield (combo >= Night.tag.shieldCombo) blocks every partier disturbance, not
	-- just tags. Blocked attempts still use up the trainer's short immunity window, so spam is
	-- capped like real hits.
	if Rhythm.combo(trainer) >= Night.tag.shieldCombo then
		effectEvent:FireClient(trainer, "TagBlocked", 1)
		if typeof(source) == "Instance" and source:IsA("Player") then
			effectEvent:FireClient(source, "TagBlocked", 1)
		end
		return false
	end
	effectEvent:FireClient(trainer, ability, spec.duration)
	if ability == "Dance" then
		-- Drains while the partier stays close; stops if they walk away or the trainer gives in.
		task.spawn(function()
			local ends = now + spec.duration
			while
				os.clock() < ends
				and Focus.isTrainer(trainer)
				and sourceInRange(source, trainer)
				and Rhythm.combo(trainer) < Night.tag.shieldCombo -- shield up: the dance-off ends
			do
				local drained = Focus.drain(trainer, (spec.drainPerSecond or 0) * 0.5, "DANCE-OFF")
				if onDrain then
					onDrain(drained)
				end
				task.wait(0.5)
			end
		end)
	end
	return true
end

abilityEvent.OnServerEvent:Connect(function(partier: Player, ability: unknown, target: unknown)
	if typeof(ability) ~= "string" or typeof(target) ~= "Instance" or not target:IsA("Player") then
		return
	end
	local spec = Night.abilities[ability]
	if not spec or partier:GetAttribute("Team") ~= "Partier" then
		return
	end
	local now = os.clock()
	local mine = cooldowns[partier] or {}
	cooldowns[partier] = mine
	if now < (mine[ability] or 0) then
		return
	end
	local trainer = target :: Player
	if
		not Party.apply(partier, trainer, ability, function(drained)
			addPoints(partier, drained)
		end)
	then
		return
	end
	mine[ability] = now + spec.cooldown
	lastTempter[trainer] = partier
	if ability == "Dance" then
		QuestService.add(partier, "danceOff", 1)
	end
	addPoints(partier, spec.points)
end)

-- Tag (Night.tag): a partier who runs into a trainer drains their focus. A trainer on a hot
-- streak wears a shield (a ForceField everyone sees) that blocks it. Checked 5 times a second.
local function setShield(trainer: Player, on: boolean)
	local character = trainer.Character
	local field = character and character:FindFirstChild("HussShield")
	if on and character and not field then
		local new = Instance.new("ForceField")
		new.Name = "HussShield"
		new.Parent = character
	elseif not on and field then
		field:Destroy()
	end
end

local function tagCheck()
	local night = ReplicatedStorage:GetAttribute("Phase") == "Night"
	local now = os.clock()
	local trainers = {}
	for _, player in Players:GetPlayers() do
		local trainer = night and Focus.isTrainer(player)
		setShield(player, trainer and Rhythm.combo(player) >= Night.tag.shieldCombo)
		if trainer then
			table.insert(trainers, player)
		end
	end
	if not night then
		return
	end
	for _, partier in Players:GetPlayers() do
		local from = root(partier)
		if
			from
			and partier:GetAttribute("Team") == "Partier"
			and now >= (tagReady[partier] or 0)
		then
			for _, trainer in trainers do
				local to = root(trainer)
				if
					to
					and now >= (tagImmune[trainer] or 0)
					-- first-night players can't be tagged: that night is where new players stay or go
					and trainer:GetAttribute("TutorialDone") == true
					and (from.Position - to.Position).Magnitude <= Night.tag.range
				then
					tagReady[partier] = now + Night.tag.cooldown
					tagImmune[trainer] = now + Night.tag.immune
					if Rhythm.combo(trainer) >= Night.tag.shieldCombo then
						effectEvent:FireClient(trainer, "TagBlocked", 1)
						effectEvent:FireClient(partier, "TagBlocked", 1)
					else
						Focus.drain(trainer, Night.tag.drain, "TAGGED")
						lastTempter[trainer] = partier
						addPoints(partier, Night.tag.points)
						effectEvent:FireClient(trainer, "Tagged", 1)
						effectEvent:FireClient(partier, "TagHit", 1)
					end
					break
				end
			end
		end
	end
end

-- HUSS! shockwave (Night.shockwave): a ring bursts from the trainer; partiers in range are
-- knocked back (their own client pushes them, it owns their character) and can't tag a moment.
local function ring(at: Vector3)
	local part = Instance.new("Part")
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.Shape = Enum.PartType.Cylinder
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromHex("FF2E93")
	part.Size = Vector3.new(0.4, 4, 4)
	part.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90))
	part.Parent = workspace
	TweenService
		:Create(part, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.4, Night.shockwave.range * 2, Night.shockwave.range * 2),
			Transparency = 1,
		})
		:Play()
	Debris:AddItem(part, 0.6)
end

function Party.shockwave(trainer: Player)
	local from = root(trainer)
	if not from or ReplicatedStorage:GetAttribute("Phase") ~= "Night" then
		return
	end
	ring(from.Position - Vector3.new(0, 2.5, 0))
	local hit = 0
	for _, partier in Players:GetPlayers() do
		local to = root(partier)
		if
			to
			and partier:GetAttribute("Team") == "Partier"
			and (to.Position - from.Position).Magnitude <= Night.shockwave.range
		then
			hit += 1
			tagReady[partier] = math.max(tagReady[partier] or 0, os.clock() + Night.shockwave.stun)
			effectEvent:FireClient(partier, "Blasted", Night.shockwave.stun, from.Position)
		end
	end
	Rhythm.bonus(trainer, hit * Night.shockwave.points)
	effectEvent:FireClient(trainer, "Shockwave", hit)
end

Rhythm.onCombo = function(player: Player, combo: number)
	if combo % Night.shockwave.combo == 0 then
		Party.shockwave(player)
	end
end

local sinceCheck = 0
RunService.Heartbeat:Connect(function(dt)
	sinceCheck += dt
	if sinceCheck >= 0.2 then
		sinceCheck = 0
		tagCheck()
	end
end)

Players.PlayerRemoving:Connect(function(player)
	tagReady[player] = nil
	tagImmune[player] = nil
	cooldowns[player] = nil
	shields[player] = nil
	lastTempter[player] = nil
	for trainer, tempter in lastTempter do
		if tempter == player then
			lastTempter[trainer] = nil
		end
	end
end)

return Party
