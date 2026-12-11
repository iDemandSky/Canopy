--!strict

const Lest = require("@Lest")
local describe, it, expect = Lest.describe, Lest.it, Lest.expect

const Canopy = require("../src")

-- The specs try untyped and hand-written values on purpose, so their setup is typed loosely.
const S = Canopy.setup<<any, string, string, any, any>>()

const tree = S.tree({
	initial = "idle",
	states = {
		idle = S.state({
			tags = {
				"canMove",
			},
			on = {
				attack = "combo",
			},
		}),
		combo = S.state({
			initial = "first",
			on = {
				reset = "idle",
			},
			states = {
				first = S.state({
					duration = 2,
					onTimeUp = "second",
					timeline = {
						[0.5] = function() end,
					},
				}),
				second = S.state({
					cooldown = 3,
					on = {
						back = "first",
					},
				}),
			},
		}),
	},
})

-- Whether `text` has `line` as one of its lines.
const function hasLine(text: string, line: string): boolean
	return table.find(string.split(text, "\n"), line) ~= nil
end

describe(
	"describe",
	function()
		it(
			"shows the path, each run's time left and next cue, and the trace",
			function()
				const machine = S.new(
					tree,
					{},
					{
						trace = 10,
					}
				)

				machine:send("attack", "heavy", 1)

				expect(machine:describe(1.25)).toBe(
					table.concat(
						{
							"combo > first at 1.25",
							'  combo: entered 1.00, data "heavy"',
							'    first: entered 1.00, data "heavy", 1.75s left, next cue in 0.25s',
							"trace, last 1 of 1:",
							"  1.00  attack: handled by idle, moved",
						},
						"\n"
					)
				)
			end
		)

		it(
			"shows tags, the pause and who holds it, the time scale and cooldowns",
			function()
				const group = S.group()
				const machine = S.new(tree, {})

				group:add(machine)
				machine:send("attack", nil, 0)
				machine:process(2)
				machine:send("back", nil, 2)
				machine:send("reset", nil, 2)
				machine:setTimeScale(2, 2)
				group:setTimeScale(0.5, 2)
				group:pause(2)
				machine:pause(2)

				const text = machine:describe(3)

				expect(hasLine(text, "tags: canMove")).toBe(true)
				expect(hasLine(text, "paused since 2.00 (own and group)")).toBe(true)
				expect(hasLine(text, "time scale 2 times the group's 0.5")).toBe(true)
				expect(hasLine(text, "cooling down: second 2.00s")).toBe(true)
			end
		)

		it(
			"freezes the time left while paused",
			function()
				const machine = S.new(tree, {})

				machine:send("attack", nil, 0)
				machine:pause(0.25)

				expect(hasLine(machine:describe(10), "    first: entered 0.00, 1.75s left, next cue in 0.25s")).toBe(
					true
				)
			end
		)

		it(
			"describes each region of a parallel, and a stopped machine",
			function()
				const other = S.tree({
					initial = "calm",
					states = {
						calm = S.state({}),
					},
				})
				const both = S.parallel(
					{
						body = tree,
						mind = other,
					},
					{}
				)

				both:getRegion("mind"):stop()

				expect(both:describe()).toBe(
					table.concat(
						{
							"[body]",
							"  idle at 0.00",
							"    idle: entered 0.00",
							"  tags: canMove",
							"[mind]",
							"  stopped",
						},
						"\n"
					)
				)
			end
		)

		it(
			"refuses a time that is not a number",
			function()
				const machine = S.new(tree, {})

				expect(function()
					machine:describe("now" :: any)
				end).toThrow("describe takes a time in seconds")
			end
		)
	end
)

return nil
