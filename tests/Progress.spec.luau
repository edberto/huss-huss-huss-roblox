local ReplicatedStorage = game:GetService("ReplicatedStorage")
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Night = require(ReplicatedStorage.Shared.Night)
local Progress = require(ReplicatedStorage.Shared.Progress)

local describe, expect, it = JestGlobals.describe, JestGlobals.expect, JestGlobals.it

describe("Progress", function()
	it("resets an old release-timed calibration once", function()
		local old = { tapOffset = 0.12, calibrationVersion = 0 }
		Progress.migrate(old)
		expect(old.tapOffset).toBe(0)
		expect(old.calibrationVersion).toBe(1)
		local fresh = { tapOffset = 0.05, calibrationVersion = 1 } -- calibrated on press
		Progress.migrate(fresh)
		expect(fresh.tapOffset).toBe(0.05)
	end)

	it("pays each circuit station's points with its own bonus", function()
		local bonuses = { Basketball = 0, Gym = 0.1, Burgers = 0.25 }
		expect(Progress.circuitPoints({ Basketball = 100, Gym = 100, Burgers = 100 }, bonuses)).toBe(
			335
		)
		expect(Progress.circuitPoints({}, bonuses)).toBe(0)
	end)

	it("runs the night circuit in order with a run before each later station", function()
		local function at(t)
			local leg, running = Night.leg(t)
			return `{leg}{if running then "r" else ""}`
		end
		expect(at(0)).toBe("1")
		expect(at(25.9)).toBe("1")
		expect(at(26)).toBe("2r")
		expect(at(30)).toBe("2")
		expect(at(57)).toBe("3r")
		expect(at(89)).toBe("3")
		expect(Night.isRush(74)).toBe(false)
		expect(Night.isRush(75)).toBe(true)
	end)

	it("levels up as XP passes each step", function()
		expect(Progress.level(0)).toBe(1)
		expect(Progress.level(49)).toBe(1)
		expect(Progress.level(50)).toBe(2)
		expect(Progress.level(150)).toBe(3)
		expect(Progress.level(10 ^ 9)).toBe(200)
	end)

	it("ranks by total levels", function()
		expect(Progress.rank(3)).toBe("Rookie")
		expect(Progress.rank(50)).toBe("Locked In")
		expect(Progress.rank(450)).toBe("GOAT")
	end)

	it("pays placement bonuses only with enough players", function()
		expect(Progress.nightReward(100, 20, 1, 5, true)).toBe(5 + 10 + 150 + 15)
		expect(Progress.nightReward(100, 0, 3, 5, false)).toBe(5 + 75)
		expect(Progress.nightReward(100, 0, 1, 1, true)).toBe(5 + 15)
		expect(Progress.nightReward(3019, 0, 4, 1, false)).toBe(150) -- rounds down
	end)

	it("pays harder stations more", function()
		expect(Progress.stationPoints(200, 0)).toBe(200)
		expect(Progress.stationPoints(200, 0.1)).toBe(220)
		expect(Progress.stationPoints(201, 0.25)).toBe(251)
	end)
end)
