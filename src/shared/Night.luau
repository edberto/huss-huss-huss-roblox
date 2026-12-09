--!strict
-- Night cycle tuning (design doc: core loop, party pressure). Shared so the client can show
-- the same timings it is judged by.
local BeatClock = require(script.Parent.BeatClock)
local Night = {}

Night.duskTime = 20
Night.readyTime = 5 -- what's left of Dusk once every player has answered "HUSS TONIGHT?"
Night.nightTime = 90 -- 1.5 min (was 2, before that 2.5): the top huss games run 1-2 min rounds
Night.dawnTime = 15 -- short: most players left after one night while waiting for the next

-- The night clock runs from 9:00 PM to 6:00 AM over the Party Night phase.
Night.clockStartMinutes = 21 * 60
Night.clockEndMinutes = 30 * 60

-- One BPM per quarter of the night: the beat gets faster towards dawn.
Night.bpmSteps = table.freeze({ 100, 108, 116, 124 })

-- Practice stations, in circuit order (easiest rhythm first). Every home has all of them.
Night.stations = table.freeze({ "Basketball", "Gym", "Burgers" })

-- The night circuit: every trainer practises each station in order, with a short run between
-- them (players disliked a whole night on one spot). legStarts = seconds into the night each
-- station starts; the run takes the runTime before it. The last rushTime pays double.
Night.legStarts = table.freeze({ 0, 30, 60 })
Night.runTime = 4
Night.rushTime = 15

-- Which leg the night is on `elapsed` seconds in, and whether it's the run to it.
function Night.leg(elapsed: number): (number, boolean)
	for i = #Night.legStarts, 2, -1 do
		local start = Night.legStarts[i]
		if elapsed >= start - Night.runTime then
			return i, elapsed < start
		end
	end
	return 1, false
end

function Night.isRush(elapsed: number): boolean
	return elapsed >= Night.nightTime - Night.rushTime
end
-- Each station's rhythm (BeatClock.Pattern) and difficulty; harder stations pay more Huss.
Night.stationInfo = table.freeze({
	-- `difficulty` names the rhythm (not Easy/Medium/Hard: those are the modes now).
	Basketball = table.freeze({ difficulty = "On the beat", bonus = 0, pattern = { 0, 2, 4, 6 } }),
	-- Double rep = two quick notes, then a rest. ({ 0, 4, 6, 7 } ran 6, 7 straight into the next
	-- bar's 0: three in a row, and players tapped that 0 an eighth late every bar.)
	Gym = table.freeze({ difficulty = "Double reps", bonus = 0.1, pattern = { 0, 2, 4, 5 } }),
	Burgers = table.freeze({ difficulty = "Off-beat", bonus = 0.25, pattern = { 1, 3, 5, 7 } }),
})

-- Medium and Hard: each station's rhythm changes every 4 bars (a BeatClock phrase list), with
-- 3 notes a bar instead of 4 (4 with two keys was too much to read). Same feel as its Easy
-- pattern; the last note of a bar is still the skill move.
local PHRASES = table.freeze({
	Basketball = { { 0, 4, 6 }, { 0, 2, 6 }, { 0, 4, 5 }, { 0, 3, 6 } },
	Gym = { { 0, 6, 7 }, { 0, 4, 7 }, { 2, 6, 7 }, { 0, 3, 7 } },
	Burgers = { { 1, 5, 7 }, { 1, 3, 7 }, { 3, 5, 7 }, { 1, 4, 7 } },
})

-- Difficulty modes, picked at Dusk (a player's first night is always Easy). The Huss
-- multiplier stacks with the station bonus. Medium/Hard have 3 notes a bar to Easy's 4, so
-- their multipliers are set so a night still pays more than Easy (3 x 1.5 > 4, 3 x 2 >> 4). Easy: one button, the station's one pattern.
-- Medium: phrases change; keyboard/controller players hit each note with its own key (2 keys).
-- Hard: as Medium, with the keys mixed up more. On phones Medium/Hard tap each circle where it
-- appears (left/right like the keys) instead of the HUSS button.
Night.modes = table.freeze({ "Easy", "Medium", "Hard" })
Night.modeInfo = table.freeze({
	Easy = table.freeze({ multiplier = 1 }),
	Medium = table.freeze({ multiplier = 1.5 }),
	Hard = table.freeze({ multiplier = 2 }),
})

function Night.modeOf(mode: unknown): string
	return if Night.modeInfo[mode :: any] then mode :: string else "Easy"
end

function Night.pattern(station: unknown, mode: unknown?): BeatClock.Pattern
	local name = if Night.stationInfo[station :: any] then station :: string else "Basketball"
	if Night.modeOf(mode) == "Easy" then
		return Night.stationInfo[name].pattern
	end
	return PHRASES[name] :: any
end

Night.focusStart = 100
Night.missDrain = 1 -- focus lost per missed tap (doubled during a bass drop)
Night.skipDrain = 1 -- focus lost per beat not tapped at all (idle all night = gives in)
-- Focus never comes back during a night (only a Second Wind refills it): it's a stamina bar to
-- protect, so misses stay cheap and the pressure builds.

export type TemptationKind = "Doorbell" | "Phone" | "Friend" | "BassDrop"
-- window: seconds to answer; taps: answers needed (0 = nothing to answer); drain: focus lost if
-- not answered in time.
Night.temptations = table.freeze({
	Doorbell = { window = 2, taps = 1, drain = 10 },
	Phone = { window = 2.5, taps = 1, drain = 8 },
	Friend = { window = 3, taps = 3, drain = 15 },
	BassDrop = { window = 8, taps = 0, drain = 0 },
})
Night.temptationOrder =
	table.freeze({ "Doorbell", "Phone", "Friend", "BassDrop" } :: { TemptationKind })

-- Partier abilities (design doc: partiers). range in studs, cooldown and duration in seconds.
export type Ability = "Invite" | "Speaker" | "Dance"
Night.abilities = table.freeze({
	Invite = { cooldown = 15, duration = 4, points = 5 },
	Speaker = { cooldown = 15, duration = 5, points = 5 },
	Dance = { cooldown = 15, duration = 5, points = 0, drainPerSecond = 3 },
})
Night.abilityRange = 14
Night.shieldTime = 3 -- a trainer can't be hit by another ability this soon after one
Night.partierSpeed = 24
-- Tag: a partier who runs into a trainer drains their focus (the Huss Valley chase every top
-- huss game shares). A trainer on a hot streak (combo >= shieldCombo) is shielded and shows it.
Night.tag = table.freeze({
	range = 6, -- studs between the two
	drain = 8, -- focus
	points = 5, -- party points for the tagger
	cooldown = 4, -- seconds before the same partier can tag again
	immune = 2, -- seconds a tagged (or blocked) trainer can't be tagged again
	shieldCombo = 8,
})
-- HUSS! shockwave: every shockwave.combo hits in a row, the trainer blasts partiers within range
-- away (they can't tag for `stun` seconds) and earns `points` for each one hit.
Night.shockwave = table.freeze({ combo = 16, range = 16, stun = 3, points = 10 })
Night.giveInBonus = 50 -- party points for the partier who last tempted a trainer who gives in
Night.lockedInCount = 3 -- the last trainers standing glow for everyone

-- Christmas Eve party (December 2026): snow on the street, and every christmasEvery-th night of a
-- server is a Christmas night: last until Dawn on one for the Santa Hat.
Night.christmasEnds = 1798761600 -- 1 Jan 2027 00:00 UTC
Night.christmasEvery = 4

-- Station hats: reach this level at a station to unlock its hat (shows on your character).
Night.hatLevel = 20
Night.stationHats = table.freeze({
	Basketball = "hat_headband",
	Gym = "hat_sweatband",
	Burgers = "hat_chef",
})

-- A player's first night (tutorial not done) is forgiving: analytics showed almost every new
-- player gave in by midnight and most quit before Dawn. Temptations come this much less often
-- and every focus loss is scaled by firstNightDrain.
Night.firstNightGap = 2
Night.firstNightDrain = 0.5
Night.firstNightGrace = 20 -- seconds at the start of a first night with no focus loss at all
Night.firstDawnBonus = 150 -- Huss for lasting the whole of your first night
-- New players quit 30-70 s into their first night with plenty of focus left: give them a win
-- before that, once per account.
Night.firstWorkoutTime = 45 -- seconds of first-night practice
Night.firstWorkoutBonus = 50
Night.firstNightBpm = 84 -- tempo during the first-night grace, slower than the night's 100+

-- Seconds between temptations for one player: 14 at the start of the night, 6 at the end.
function Night.temptationGap(progress: number): number
	return 14 - 8 * math.clamp(progress, 0, 1)
end

function Night.bpm(progress: number): number
	local step = math.clamp(math.floor(progress * #Night.bpmSteps) + 1, 1, #Night.bpmSteps)
	return Night.bpmSteps[step]
end

-- progress 0..1 through the night -> "11:40 PM"
function Night.clockText(progress: number): string
	local span = Night.clockEndMinutes - Night.clockStartMinutes
	local minutes = Night.clockStartMinutes
		+ math.floor(span * math.clamp(progress, 0, 1) / 10) * 10
	local hour24 = (minutes // 60) % 24
	local hour12 = if hour24 % 12 == 0 then 12 else hour24 % 12
	return string.format("%d:%02d %s", hour12, minutes % 60, if hour24 < 12 then "AM" else "PM")
end

return Night
