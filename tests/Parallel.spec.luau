--!strict

const Lest = require("@Lest")
local describe, it, expect = Lest.describe, Lest.it, Lest.expect

const SuperState = require("../src")

-- Typed loosely, as in the other specs.
const S = SuperState.setup<<any, string, string, any, any>>()

const function makeParallel(context: any?)
	const movement = S.tree({
		initial = "standing",
		states = {
			standing = S.state({
				tags = { "canAttack" },
				on = {
					jump = "airborne",
				},
			}),
			airborne = S.state({
				duration = 1,
				onTimeUp = "standing",
				on = {
					hit = "standing",
				},
			}),
		},
	})
	const combat = S.tree({
		initial = "ready",
		states = {
			ready = S.state({
				on = {
					attack = "swinging",
				},
			}),
			swinging = S.state({
				tags = { "isAttacking" },
				canEnter = function(state)
					return state.parallel == nil or state.parallel:hasTag("canAttack")
				end,
				duration = 0.5,
				onTimeUp = "ready",
				on = {
					hit = "ready",
				},
			}),
		},
	})

	return S.parallel(
		{
			movement = movement,
			combat = combat,
		},
		context or {}
	)
end

describe(
	"parallel",
	function()
		it(
			"runs one machine per region, each in its own state",
			function()
				const both = makeParallel()

				expect(SuperState.isParallel(both)).toBe(true)
				expect(both:getRegionNames()).toEqual({ "combat", "movement" })
				expect(both:isIn("standing")).toBe(true)
				expect(both:isIn("ready")).toBe(true)
				expect(both:isIn("airborne")).toBe(false)
				expect(both:isIn("nowhere")).toBe(false)
				expect(both:getRegion("combat"):getLeaf()).toBe("ready")
				expect(both:getRegion("nowhere")).toBe(nil)
			end
		)

		it(
			"sends events and time to every region",
			function()
				const both = makeParallel()

				expect(both:send("attack", nil, 0)).toBe(true)
				expect(both:send("jump", nil, 0)).toBe(true)
				expect(both:isIn("swinging")).toBe(true)
				expect(both:isIn("airborne")).toBe(true)
				expect(both:getTags()).toEqual({ "isAttacking" })

				expect(both:send("hit", nil, 0.1)).toBe(true)
				expect(both:isIn("standing")).toBe(true)
				expect(both:isIn("ready")).toBe(true)

				both:send("attack", nil, 0.2)
				expect(both:process(0.8)).toBe(true)
				expect(both:isIn("ready")).toBe(true)
			end
		)

		it(
			"moves the region that holds a goTo's target",
			function()
				const both = makeParallel()

				expect(both:goTo("airborne")).toBe(true)
				expect(both:getRegion("movement"):getLeaf()).toBe("airborne")
				expect(both:getRegion("combat"):getLeaf()).toBe("ready")
			end
		)

		it(
			"lets one region ask about another through the shared context",
			function()
				const context: any = {}
				const both = makeParallel(context)

				context.parallel = both
				both:goTo("airborne")
				expect(both:canSend("attack")).toBe(false)
				expect(both:send("attack")).toBe(false)
				both:goTo("standing")
				expect(both:send("attack")).toBe(true)
				expect(both:hasTag("isAttacking")).toBe(true)
			end
		)

		it(
			"pauses, snapshots and stops every region",
			function()
				const both = makeParallel()

				both:send("jump", nil, 0)
				both:pause(0.5)
				expect(both:process(5)).toBe(false)
				both:resume(5)
				expect(both:process(5.4)).toBe(false)
				expect(both:process(5.6)).toBe(true)

				const snapshot = both:getSnapshot()

				expect(snapshot.movement.runs[1].name).toBe("standing")
				expect(snapshot.combat.runs[1].name).toBe("ready")

				both:stop()
				expect(both:isStopped()).toBe(true)
			end
		)

		it(
			"errors on a name used in two regions, and on regions that are not trees",
			function()
				const one = S.tree({
					initial = "a",
					states = {
						a = S.state({}),
					},
				})

				expect(function()
					S.parallel(
						{
							first = one,
							second = one,
						},
						{}
					)
				end).toThrow("the state 'a' is in the regions 'first' and 'second'")

				expect(function()
					S.parallel({}, {})
				end).toThrow("'regions' maps names to trees made with tree")
			end
		)
	end
)

return nil
