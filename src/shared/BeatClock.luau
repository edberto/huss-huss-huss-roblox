--!strict
-- Beat timing shared by client and server. Both compute beats from the same server clock
-- (workspace:GetServerTimeNow()), so a tap gets the same grade on both sides and the server
-- can re-judge every tap the client sends.
-- ponytail: one fixed BPM per segment; when the night speeds up, RoundService starts a new
-- segment (new startTime + bpm) instead of this module tracking a tempo curve.

export type Grade = "Perfect" | "Good" | "Almost" | "Miss"
-- Note positions in eighth notes within a 4-beat bar (0-7, ascending). Notes are numbered
-- 0, 1, 2... across bars; the last note of each bar is the skill move. A phrase list (one bar
-- pattern per entry, all the same length) changes the bar every PHRASE_BARS bars, in order.
export type Pattern = { any } -- { number } or { { number } }

local BeatClock = {}

BeatClock.everyBeat = table.freeze({ 0, 2, 4, 6 }) :: Pattern

local PHRASE_BARS = 4

-- The bar pattern used in bar `bar`.
local function barPattern(p: Pattern, bar: number): { number }
	if type(p[1]) == "table" then
		return p[(bar // PHRASE_BARS) % #p + 1]
	end
	return p :: { number }
end

-- Notes in one bar.
function BeatClock.notesPerBar(pattern: Pattern?): number
	return #barPattern(pattern or BeatClock.everyBeat, 0)
end

-- Seconds either side of a beat. Tune from phone playtests (design doc: about 120 ms for lag).
BeatClock.windows = table.freeze({
	Perfect = 0.05,
	Good = 0.12,
	Almost = 0.2,
})

-- When note `n` is due.
function BeatClock.noteTime(startTime: number, bpm: number, n: number, pattern: Pattern?): number
	local count = BeatClock.notesPerBar(pattern)
	local bar = n // count
	return startTime
		+ (bar * 8 + barPattern(pattern or BeatClock.everyBeat, bar)[n % count + 1]) * 30 / bpm
end

-- Nearest note to time `t` and the offset from it in seconds (negative = early).
function BeatClock.nearest(
	startTime: number,
	bpm: number,
	t: number,
	pattern: Pattern?
): (number, number)
	local count = BeatClock.notesPerBar(pattern)
	local bar = math.floor((t - startTime) / (240 / bpm))
	local best, bestOffset = 0, math.huge
	for n = math.max(0, (bar - 1) * count), (bar + 2) * count - 1 do
		local offset = t - BeatClock.noteTime(startTime, bpm, n, pattern)
		if math.abs(offset) < math.abs(bestOffset) then
			best, bestOffset = n, offset
		end
	end
	return best, bestOffset
end

-- Which note a tap is for. The nearest one, except that an earlier note still open (`firstOpen`:
-- the first note not yet tapped or settled) wins while the tap is within its Almost window: an
-- early tap on a close double used to count for the second note and leave the first missed.
function BeatClock.pick(
	startTime: number,
	bpm: number,
	t: number,
	pattern: Pattern?,
	firstOpen: number
): (number, number)
	local beat, offset = BeatClock.nearest(startTime, bpm, t, pattern)
	if beat > firstOpen then
		local earlier = t - BeatClock.noteTime(startTime, bpm, firstOpen, pattern)
		if math.abs(earlier) <= BeatClock.windows.Almost then
			return firstOpen, earlier
		end
	end
	return beat, offset
end

function BeatClock.grade(offset: number): Grade
	local distance = math.abs(offset)
	if distance <= BeatClock.windows.Perfect then
		return "Perfect"
	elseif distance <= BeatClock.windows.Good then
		return "Good"
	elseif distance <= BeatClock.windows.Almost then
		return "Almost"
	end
	return "Miss"
end

-- The tap time the server judges. The client reports when it tapped; the server only trusts that
-- within `tolerance` of when the tap actually arrived (minus the one-way network delay), so a
-- tampered client can shift a tap by at most `tolerance`. `offset` is the player's saved timing
-- calibration (positive = their audio runs late, e.g. Bluetooth earbuds).
-- ponytail: a cheater still gains up to `tolerance`; tighten it if phone playtests allow.
function BeatClock.trustedTapTime(
	claimed: number,
	received: number,
	oneWay: number,
	offset: number,
	tolerance: number
): number
	local arrived = received - oneWay
	return math.clamp(claimed, arrived - tolerance, arrived + tolerance) - offset
end

-- Timing calibration: the average lateness of taps against the beats they were aimed at,
-- ignoring taps further than `maxError` from any beat. Returns nil with fewer than `minTaps`.
function BeatClock.averageOffset(
	taps: { number },
	beats: { number },
	maxError: number,
	minTaps: number
): number?
	local sum, count = 0, 0
	for _, tap in taps do
		local best = math.huge
		for _, beat in beats do
			if math.abs(tap - beat) < math.abs(best) then
				best = tap - beat
			end
		end
		if math.abs(best) <= maxError then
			sum += best
			count += 1
		end
	end
	return if count >= minTaps then sum / count else nil
end

-- The last note of every bar is the station's skill move; the others are "huss" taps.
function BeatClock.isSkillBeat(note: number, pattern: Pattern?): boolean
	local count = BeatClock.notesPerBar(pattern)
	return note % count == count - 1
end

-- Which of the 2 keys (1 = left, 2 = right) note `n` asks for, with 3 notes a bar (Medium and
-- Hard use 3-note bars). Medium: left-left-right, then right-right-left. Hard: one of these bar
-- shapes, mixed per bar (no straight L-R-L: too hard to read).
local HARD_LANES = {
	{ 1, 1, 2 },
	{ 2, 2, 1 },
	{ 1, 2, 2 },
	{ 2, 1, 1 },
	{ 1, 1, 1 },
	{ 2, 2, 2 },
}
function BeatClock.lane(n: number, mode: string): number
	local bar = n // 3
	if mode == "Hard" then
		return HARD_LANES[(bar * 5 + bar // 3 + (bar * bar) % 5) % #HARD_LANES + 1][n % 3 + 1]
	end
	local shape = if bar % 2 == 0 then HARD_LANES[1] else HARD_LANES[2]
	return shape[n % 3 + 1]
end

return BeatClock
