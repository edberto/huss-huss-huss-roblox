--!strict
-- The night streak: nights played in a row this session (Round counts them). Pay climbs to a cap
-- and milestones hand out streak-only items, so a long session always has a next goal.
local Streak = {}

Streak.rejoinGrace = 300 -- seconds: a crash or rejoin within this keeps the streak (same server)

-- Pay multiplier for the night that brings the streak to `nights`. Capped so long sessions
-- can't flood the shop.
function Streak.pay(nights: number): number
	if nights >= 10 then
		return 2.5
	elseif nights >= 5 then
		return 2.25
	elseif nights >= 2 then
		return 2
	end
	return 1
end

export type Milestone = {
	nights: number,
	tickets: number?,
	item: string?,
	name: string, -- banners and the Dawn line
	short: string, -- the Dawn card's reward track
}
Streak.milestones = table.freeze({
	{ nights = 3, tickets = 1, name = "1 PARTY TICKET", short = "TICKET" },
	{ nights = 5, item = "title_nightowl", name = "NIGHT OWL TITLE", short = "NIGHT OWL" },
	{ nights = 10, item = "trail_moonlight", name = "MOONLIGHT TRAIL", short = "MOON TRAIL" },
	{ nights = 15, tickets = 2, name = "2 PARTY TICKETS", short = "2 TICKETS" },
	{
		nights = 20,
		item = "title_cantstop",
		name = "CAN'T STOP HUSSING TITLE",
		short = "CAN'T STOP",
	},
	{ nights = 30, item = "hat_sunrise", name = "SUNRISE CROWN", short = "CROWN" },
} :: { Milestone })

-- The milestone reached exactly at `nights`, if any.
function Streak.at(nights: number): Milestone?
	for _, milestone in Streak.milestones do
		if milestone.nights == nights then
			return milestone
		end
	end
	return nil
end

-- The next milestone after `nights` (nil once they're all done).
function Streak.nextAfter(nights: number): Milestone?
	for _, milestone in Streak.milestones do
		if milestone.nights > nights then
			return milestone
		end
	end
	return nil
end

return Streak
