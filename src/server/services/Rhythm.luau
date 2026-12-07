--!strict
-- Server side of practice: owns each player's beat segment and judges every tap they send.
-- The client only draws the track and reports when the player tapped (server clock time).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local BeatClock = require(Shared.BeatClock)
local Night = require(Shared.Night)
local Score = require(Shared.Score)
local Analytics = require(script.Parent.Analytics)
local Data = require(script.Parent.Data)
local QuestService = require(script.Parent.QuestService)

type Session = {
	startTime: number,
	bpm: number,
	pattern: BeatClock.Pattern,
	lastBeat: number,
	score: Score.State,
	tapped: { [number]: boolean }, -- tapped beats not yet settled by the sweep
	settled: number, -- beats up to here are tapped or counted as skipped
}

local Rhythm = {}

-- Taps reported more than this far from the server's own clock are dropped (lag or tampering).
Rhythm.maxClockSkew = 1
-- How far a reported tap time may differ from its arrival time (BeatClock.trustedTapTime).
Rhythm.tapTolerance = 0.1
-- A beat is settled (tapped or skipped) this long after the midpoint to the next beat, so a
-- late-arriving tap is never counted as both.
Rhythm.settleDelay = 0.35
Rhythm.maxCalibration = 0.3 -- seconds, either way

local sessions: { [Player]: Session } = {}
-- Between circuit legs: the score (and combo) waiting for the next leg's Rhythm.start.
local paused: { [Player]: Score.State } = {}
-- Dawn Rush: every hit pays double (Round sets it for the last Night.rushTime).
Rhythm.rush = false

-- Called with every judged tap; the night cycle uses it to drain focus on misses.
function Rhythm.onGrade(_player: Player, _grade: BeatClock.Grade) end
-- Called once per beat the player didn't tap at all.
function Rhythm.onSkip(_player: Player) end
-- Called after every hit that grows the combo (Party: the HUSS! shockwave).
function Rhythm.onCombo(_player: Player, _combo: number) end

-- Adds points to a practising (or paused) player's score.
function Rhythm.bonus(player: Player, points: number)
	local session = sessions[player]
	local score = if session then session.score else paused[player]
	if score then
		score.points += points
	end
end

local remotes = Instance.new("Folder")
remotes.Name = "RhythmRemotes"
local tapEvent = Instance.new("RemoteEvent")
tapEvent.Name = "Tap" -- client -> server: tapTime (number, server clock)
tapEvent.Parent = remotes
local resultEvent = Instance.new("RemoteEvent")
resultEvent.Name = "Result" -- server -> client: beat, grade, earned, points, combo, skill
resultEvent.Parent = remotes
-- server -> every client: player, grade, skill. Others replay the hit on that player's avatar
-- and props, so you can watch the trainer next door lift, dribble and stack.
local stationHitEvent = Instance.new("RemoteEvent")
stationHitEvent.Name = "StationHit"
stationHitEvent.Parent = remotes
-- Misses too: partiers see the trainer fumble, so they know their distraction landed.
local function broadcast(player: Player, grade: string, skill: boolean)
	for _, other in Players:GetPlayers() do
		if other ~= player then
			stationHitEvent:FireClient(other, player, grade, skill)
		end
	end
end
local calibrate = Instance.new("RemoteFunction")
calibrate.Name = "SetTapOffset" -- client -> server: seconds; saved, returns nil or a reason
calibrate.Parent = remotes
local setVolume = Instance.new("RemoteFunction")
setVolume.Name = "SetVolume" -- client -> server: "music" | "beat" | "sfx", 0-2; saved, returns nil or a reason
setVolume.Parent = remotes
local setCalm = Instance.new("RemoteFunction")
setCalm.Name = "SetCalmFlashing" -- client -> server: boolean; saved, returns nil or a reason
setCalm.Parent = remotes
remotes.Parent = ReplicatedStorage

setCalm.OnServerInvoke = function(player: Player, on: unknown): string?
	if typeof(on) ~= "boolean" then
		return "Invalid"
	end
	return Data.update(player, function(data)
		data.calmFlashing = on
		return nil
	end)
end

setVolume.OnServerInvoke = function(player: Player, kind: unknown, value: unknown): string?
	if
		(kind ~= "music" and kind ~= "beat" and kind ~= "sfx")
		or typeof(value) ~= "number"
		or value ~= value
	then
		return "Invalid"
	end
	return Data.update(player, function(data)
		(data.volume :: any)[kind] = math.clamp(math.round(value * 100) / 100, 0, 2)
		return nil
	end)
end

calibrate.OnServerInvoke = function(player: Player, offset: unknown): string?
	if typeof(offset) ~= "number" or offset ~= offset then
		return "Invalid"
	end
	return Data.update(player, function(data)
		data.tapOffset = math.clamp(offset, -Rhythm.maxCalibration, Rhythm.maxCalibration)
		return nil
	end)
end

function Rhythm.start(player: Player, bpm: number, leadIn: number?, startAt: number?)
	local startTime = startAt or workspace:GetServerTimeNow() + (leadIn or 2)
	local previous = sessions[player]
	sessions[player] = {
		startTime = startTime,
		bpm = bpm,
		pattern = Night.pattern(player:GetAttribute("Station"), player:GetAttribute("NightMode")),
		lastBeat = -1,
		tapped = {},
		settled = -1,
		-- A tempo change or the next circuit leg starts a new segment but keeps score and combo.
		score = if previous then previous.score else paused[player] or Score.new(),
	}
	paused[player] = nil
	-- The client reads the segment from attributes, so it can't miss it while loading.
	player:SetAttribute("BeatBpm", bpm)
	player:SetAttribute("BeatStart", startTime)
end

-- Tempo step without a jolt: the new tempo starts on the old beat's next bar line at least
-- three-quarters of a bar away. Clients see it coming ("BeatNextStart"/"BeatNextBpm"), draw
-- the old notes up to the bar line and the new ones after, and switch on the bar line.
function Rhythm.changeTempo(player: Player, bpm: number)
	local session = sessions[player]
	if not session then
		Rhythm.start(player, bpm)
		return
	end
	local now = workspace:GetServerTimeNow()
	local bar = 240 / session.bpm -- 8 eighth notes
	local bars = math.ceil((now + bar * 0.75 - session.startTime) / bar)
	local switchAt = session.startTime + bars * bar
	player:SetAttribute("BeatNextStart", switchAt)
	player:SetAttribute("BeatNextBpm", bpm)
	task.delay(switchAt - now, function()
		if sessions[player] ~= session then
			return -- stopped or restarted meanwhile
		end
		-- The old segment's note on the bar line is the new segment's note 0: carry its tap.
		local onBarLine = bars * BeatClock.notesPerBar(session.pattern)
		Rhythm.start(player, bpm, nil, switchAt)
		local fresh = sessions[player]
		if session.lastBeat >= onBarLine then
			fresh.lastBeat = 0
			fresh.tapped[0] = true
		end
		player:SetAttribute("BeatNextStart", nil)
		player:SetAttribute("BeatNextBpm", nil)
	end)
end

function Rhythm.isActive(player: Player): boolean
	return sessions[player] ~= nil
end

-- The player's current streak (0 when not practising).
function Rhythm.combo(player: Player): number
	local session = sessions[player]
	local score = if session then session.score else paused[player] -- kept on the run
	return if score then score.combo else 0
end

-- Ends the segment (a run between legs) but keeps the score for the next Rhythm.start.
-- Returns the points so far.
function Rhythm.pause(player: Player): number
	local session = sessions[player]
	local score = Rhythm.stop(player)
	if session and score then
		paused[player] = score
	end
	return if score then score.points else 0
end

function Rhythm.stop(player: Player): Score.State?
	local session = sessions[player]
	sessions[player] = nil
	local held = paused[player]
	paused[player] = nil
	player:SetAttribute("BeatStart", nil)
	player:SetAttribute("BeatBpm", nil)
	player:SetAttribute("BeatNextStart", nil)
	player:SetAttribute("BeatNextBpm", nil)
	return if session then session.score else held
end

tapEvent.OnServerEvent:Connect(function(player: Player, tapTime: unknown)
	local session = sessions[player]
	if not session or typeof(tapTime) ~= "number" or tapTime ~= tapTime then
		return
	end
	local now = workspace:GetServerTimeNow()
	if math.abs(now - tapTime) > Rhythm.maxClockSkew then
		return
	end
	local judged = BeatClock.trustedTapTime(
		tapTime,
		now,
		player:GetNetworkPing() / 2,
		tonumber(player:GetAttribute("TapOffset")) or 0,
		Rhythm.tapTolerance
	)
	if judged < BeatClock.noteTime(session.startTime, session.bpm, 0, session.pattern) - 0.3 then
		return
	end
	local beat, offset = BeatClock.pick(
		session.startTime,
		session.bpm,
		judged,
		session.pattern,
		math.max(session.lastBeat, session.settled) + 1
	)
	-- One judged tap per beat: extra taps are ignored, which also caps tap spam at the BPM.
	-- Beats the sweep already settled as skipped can't be tapped any more.
	if beat <= session.lastBeat or beat <= session.settled then
		return
	end
	session.lastBeat = beat
	session.tapped[beat] = true
	local grade = BeatClock.grade(offset)
	local skill = BeatClock.isSkillBeat(beat, session.pattern)
	local earned
	local comboBefore = session.score.combo
	session.score, earned = Score.apply(session.score, grade, skill)
	if Rhythm.rush and earned > 0 then
		session.score.points += earned
		earned *= 2
	end
	resultEvent:FireClient(
		player,
		beat,
		grade,
		earned,
		session.score.points,
		session.score.combo,
		skill
	)
	broadcast(player, grade, skill)
	Rhythm.onGrade(player, grade)
	if session.score.combo > comboBefore then
		Rhythm.onCombo(player, session.score.combo)
	end
	if grade == "Perfect" then
		QuestService.add(player, "perfects", 1)
	end
	QuestService.add(player, "multiplier", Score.multiplier(session.score.combo))
	Analytics.step(player, "FirstTap")
	if Score.multiplier(session.score.combo) >= 2 then
		Analytics.step(player, "Combo")
	end
end)

-- Settle past notes: untapped ones break the combo and cost focus (Rhythm.onSkip). A note
-- closes once taps would map to the next one (halfway between them) plus settleDelay.
RunService.Heartbeat:Connect(function()
	local now = workspace:GetServerTimeNow()
	for player, session in sessions do
		while true do
			local n = session.settled + 1
			local due = BeatClock.noteTime(session.startTime, session.bpm, n, session.pattern)
			local nextDue =
				BeatClock.noteTime(session.startTime, session.bpm, n + 1, session.pattern)
			local closesAt = (due + nextDue) / 2 + Rhythm.settleDelay
			if now < closesAt then
				break
			end
			if session.tapped[n] then
				session.tapped[n] = nil
			else
				session.score = Score.apply(session.score, "Miss")
				broadcast(player, "Miss", false)
				Rhythm.onSkip(player)
			end
			session.settled = n
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	sessions[player] = nil
	paused[player] = nil
end)

return Rhythm
