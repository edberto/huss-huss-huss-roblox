local ReplicatedStorage = game:GetService("ReplicatedStorage")
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BeatClock = require(ReplicatedStorage.Shared.BeatClock)

local describe, expect, it = JestGlobals.describe, JestGlobals.expect, JestGlobals.it

describe("BeatClock", function()
	-- 120 BPM = one beat every 0.5 s, starting at t = 10.
	it("finds the nearest beat and the signed offset", function()
		local beat, offset = BeatClock.nearest(10, 120, 11.04)
		expect(beat).toBe(2)
		expect(offset).toBeCloseTo(0.04)

		beat, offset = BeatClock.nearest(10, 120, 11.46)
		expect(beat).toBe(3)
		expect(offset).toBeCloseTo(-0.04)
	end)

	it("gives a tap to the earlier open note while it's within reach", function()
		-- Notes on eighths 6 and 7 (a double): 7 is 0.25 s after 6 at 120 BPM.
		local pattern = { 0, 6, 7 }
		local six = BeatClock.noteTime(10, 120, 1, pattern)
		-- 0.15 s after note 1 is nearer note 2, but note 1 is still open: it's note 1, late.
		local beat, offset = BeatClock.pick(10, 120, six + 0.15, pattern, 1)
		expect(beat).toBe(1)
		expect(offset).toBeCloseTo(0.15)
		-- Note 1 already taken: the tap goes to the nearest, note 2.
		beat = BeatClock.pick(10, 120, six + 0.15, pattern, 2)
		expect(beat).toBe(2)
		-- Too far past the open note: the nearest note.
		beat = BeatClock.pick(10, 120, six + 0.24, pattern, 1)
		expect(beat).toBe(2)
	end)

	it("grades by distance from the beat, early or late", function()
		expect(BeatClock.grade(0.05)).toBe("Perfect")
		expect(BeatClock.grade(-0.1)).toBe("Good")
		expect(BeatClock.grade(0.15)).toBe("Almost")
		expect(BeatClock.grade(-0.25)).toBe("Miss")
	end)

	it("makes every fourth beat the skill move", function()
		expect(BeatClock.isSkillBeat(2)).toBe(false)
		expect(BeatClock.isSkillBeat(3)).toBe(true)
		expect(BeatClock.isSkillBeat(7)).toBe(true)
	end)

	it("trusts reported tap times only near arrival, then calibrates", function()
		-- Honest: reported 50 ms before it arrived with 50 ms one-way delay -> unchanged.
		expect(BeatClock.trustedTapTime(10.0, 10.05, 0.05, 0, 0.1)).toBeCloseTo(10.0)
		-- Tampered: claims a time 0.4 s earlier than possible -> clamped to 0.1 s early.
		expect(BeatClock.trustedTapTime(9.6, 10.05, 0.05, 0, 0.1)).toBeCloseTo(9.9)
		-- Calibration of 0.2 s (late audio) moves the judged tap 0.2 s earlier.
		expect(BeatClock.trustedTapTime(10.0, 10.05, 0.05, 0.2, 0.1)).toBeCloseTo(9.8)
	end)

	it("calibrates from the average lateness, ignoring stray taps", function()
		local beats = { 1, 1.6, 2.2, 2.8 }
		local taps = { 1.14, 1.74, 2.34, 2.94, 2.5 } -- 2.5 is 0.3 off any beat: ignored
		expect(BeatClock.averageOffset(taps, beats, 0.25, 4)).toBeCloseTo(0.14)
		expect(BeatClock.averageOffset({ 1.1, 1.7 }, beats, 0.25, 4)).toBe(nil)
	end)

	it("follows a station pattern: off-beat notes and the skill note", function()
		local burgers = { 1, 3, 5, 7 } -- every "and"; 120 BPM = 0.25 s per eighth, start 10
		expect(BeatClock.noteTime(10, 120, 0, burgers)).toBeCloseTo(10.25)
		expect(BeatClock.noteTime(10, 120, 5, burgers)).toBeCloseTo(12.75)
		local note, offset = BeatClock.nearest(10, 120, 10.78, burgers)
		expect(note).toBe(1)
		expect(offset).toBeCloseTo(0.03)
		expect(BeatClock.isSkillBeat(3, burgers)).toBe(true)
		local gym = { 0, 4, 6, 7 } -- the double rep: notes 2 and 3 are one eighth apart
		note = BeatClock.nearest(10, 120, 11.70, gym)
		expect(note).toBe(3)
	end)

	it("changes the bar pattern every 4 bars in a phrase list", function()
		local phrases = { { 0, 2, 4, 6 }, { 1, 3, 5, 7 } } -- 120 BPM: a bar is 2 s, start 0
		expect(BeatClock.notesPerBar(phrases)).toBe(4)
		expect(BeatClock.noteTime(0, 120, 0, phrases)).toBeCloseTo(0) -- bar 0, phrase 1
		expect(BeatClock.noteTime(0, 120, 16, phrases)).toBeCloseTo(8.25) -- bar 4, phrase 2
		expect(BeatClock.noteTime(0, 120, 32, phrases)).toBeCloseTo(16) -- bar 8, back to 1
		local note, offset = BeatClock.nearest(0, 120, 8.27, phrases)
		expect(note).toBe(16)
		expect(offset).toBeCloseTo(0.02)
		expect(BeatClock.isSkillBeat(19, phrases)).toBe(true)
	end)

	it("assigns each note one of two keys", function()
		local medium = {}
		for n = 0, 5 do
			table.insert(medium, BeatClock.lane(n, "Medium"))
		end
		expect(medium).toEqual({ 1, 1, 2, 2, 2, 1 }) -- 3-note bars: L L R, then R R L
		local seen = {}
		for n = 0, 63 do
			local lane = BeatClock.lane(n, "Hard")
			expect(lane == 1 or lane == 2).toBe(true)
			seen[lane] = (seen[lane] or 0) + 1
		end
		expect(seen[1] > 16 and seen[2] > 16).toBe(true) -- both keys, roughly evenly
	end)
end)
