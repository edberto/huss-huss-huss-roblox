local ReplicatedStorage = game:GetService("ReplicatedStorage")
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Streak = require(ReplicatedStorage.Shared.Streak)

local describe, expect, it = JestGlobals.describe, JestGlobals.expect, JestGlobals.it

describe("Streak", function()
	it("pays more as the streak grows, up to a cap", function()
		expect(Streak.pay(1)).toBe(1)
		expect(Streak.pay(2)).toBe(2)
		expect(Streak.pay(4)).toBe(2)
		expect(Streak.pay(5)).toBe(2.25)
		expect(Streak.pay(10)).toBe(2.5)
		expect(Streak.pay(60)).toBe(2.5)
	end)

	it("finds the milestone reached and the next one", function()
		expect(Streak.at(4)).toBe(nil)
		expect((Streak.at(5) :: any).item).toBe("title_nightowl")
		expect((Streak.nextAfter(0) :: any).nights).toBe(3)
		expect((Streak.nextAfter(5) :: any).nights).toBe(10)
		expect(Streak.nextAfter(30)).toBe(nil)
	end)

	it("only grants items that exist", function()
		for _, milestone in Streak.milestones do
			if milestone.item then
				expect(Cosmetics.items[milestone.item]).never.toBe(nil)
			end
		end
	end)
end)
