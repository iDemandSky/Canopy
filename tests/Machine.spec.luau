--!strict

const Lest = require("@Lest")
local describe, it, expect = Lest.describe, Lest.it, Lest.expect

const SuperState = require("../src")

-- The specs try untyped and hand-written values on purpose, so their setup is typed loosely.
const S = SuperState.setup<<any, string, string, any, any>>()

describe(
	"canSend",
	function()
		it(
			"finds a handler in the innermost state or an outer one",
			function()
				const tree = S.tree({
					initial = "outer",
					states = {
						outer = S.state({
							initial = "inner",
							on = {
								leave = "other",
							},
							states = {
								inner = S.state({
									on = {
										poke = function()
											return nil
										end,
									},
								}),
							},
						}),
						other = S.state({}),
					},
				})
				const machine = S.new(tree, {})

				expect(machine:canSend("poke")).toBe(true)
				expect(machine:canSend("leave")).toBe(true)
				expect(machine:canSend("jump")).toBe(false)

				machine:goTo("other")
				expect(machine:canSend("leave")).toBe(false)

				machine:stop()
				expect(machine:canSend("poke")).toBe(false)
			end
		)

		it(
			"sends nothing and runs nothing",
			function()
				local calls = 0
				const tree = S.tree({
					initial = "a",
					states = {
						a = S.state({
							on = {
								poke = function()
									calls += 1

									return nil
								end,
							},
						}),
					},
				})
				const machine = S.new(tree, {})

				expect(machine:canSend("poke")).toBe(true)
				expect(calls).toBe(0)
			end
		)
	end
)

-- A skill in three steps that remembers where it was cut off, and a stun that cuts it off.
const function comboTree()
	return S.tree({
		initial = "free",
		states = {
			free = S.state({
				on = {
					attack = "attacking",
				},
			}),
			attacking = S.state({
				initial = "first",
				remember = true,
				on = {
					stunned = "stunned",
					next = function(_, run)
						return nil
					end,
				},
				states = {
					first = S.state({
						on = {
							next = "second",
						},
					}),
					second = S.state({
						on = {
							next = "third",
						},
					}),
					third = S.state({}),
				},
			}),
			stunned = S.state({
				on = {
					recovered = "attacking",
				},
			}),
		},
	})
end

describe(
	"remember",
	function()
		it(
			"enters the child it was last in",
			function()
				const machine = S.new(comboTree(), {})

				machine:send("attack")
				machine:send("next")
				expect(machine:getLeaf()).toBe("second")

				machine:send("stunned")
				machine:send("recovered")
				expect(machine:getLeaf()).toBe("second")
			end
		)

		it(
			"enters initial again once forgotten",
			function()
				const machine = S.new(comboTree(), {})

				machine:send("attack")
				machine:send("next")
				machine:send("stunned")
				machine:forget("attacking")
				machine:send("recovered")
				expect(machine:getLeaf()).toBe("first")
			end
		)

		it(
			"enters initial on the first entry",
			function()
				const machine = S.new(comboTree(), {})

				machine:send("attack")
				expect(machine:getLeaf()).toBe("first")
			end
		)

		it(
			"keeps the child when the state itself is entered again",
			function()
				const machine = S.new(comboTree(), {})

				machine:send("attack")
				machine:send("next")
				machine:goTo("attacking")
				expect(machine:getLeaf()).toBe("second")
			end
		)

		it(
			"errors on a state that remembers with no children",
			function()
				expect(function()
					S.tree({
						initial = "a",
						states = {
							a = S.state({
								remember = true,
							}),
						},
					})
				end).toThrow("remembers its child but holds no states")
			end
		)
	end
)

-- A dash with a cooldown, and a fallback the outer state offers when the dash is refused.
const function dashTree()
	return S.tree({
		initial = "moving",
		states = {
			moving = S.state({
				initial = "walking",
				on = {
					dash = "stumbling",
				},
				states = {
					walking = S.state({
						on = {
							dash = "dashing",
						},
					}),
					dashing = S.state({
						cooldown = 2,
						duration = 0.5,
						onTimeUp = "walking",
					}),
				},
			}),
			stumbling = S.state({}),
		},
	})
end

describe(
	"cooldown",
	function()
		it(
			"refuses a state until its cooldown has passed, and passes the event outwards",
			function()
				const machine = S.new(dashTree(), {})

				expect(machine:send("dash", nil, 0)).toBe(true)
				machine:process(0.5)
				expect(machine:getLeaf()).toBe("walking")
				expect(machine:isCoolingDown("dashing", 1)).toBe(true)
				expect(machine:getCooldownEnd("dashing")).toBe(2.5)

				machine:send("dash", nil, 1)
				expect(machine:getLeaf()).toBe("stumbling")
			end
		)

		it(
			"lets the state be entered once the cooldown has passed",
			function()
				const machine = S.new(dashTree(), {})

				machine:send("dash", nil, 0)
				machine:process(0.5)
				expect(machine:isCoolingDown("dashing", 2.5)).toBe(false)
				expect(machine:send("dash", nil, 2.5)).toBe(true)
				expect(machine:getLeaf()).toBe("dashing")
				expect(machine:getCooldownEnd("dashing")).toBe(nil)
			end
		)

		it(
			"refuses a goTo and counts in canSend",
			function()
				const machine = S.new(dashTree(), {})

				machine:send("dash", nil, 0)
				machine:process(0.5)
				expect(machine:goTo("dashing", nil, 1)).toBe(false)
				expect(machine:getLeaf()).toBe("walking")
				expect(machine:canSend("dash", 1)).toBe(true)

				machine:resetCooldown("dashing")
				expect(machine:goTo("dashing", nil, 1)).toBe(true)
			end
		)

		it(
			"refuses entering a cooling state again while in it",
			function()
				const machine = S.new(dashTree(), {})

				machine:send("dash", nil, 0)
				expect(machine:goTo("dashing", nil, 0.1)).toBe(false)
				expect((machine:getRun("dashing") :: any).startedAt).toBe(0)
			end
		)

		it(
			"errors on a negative cooldown",
			function()
				expect(function()
					S.state({
						cooldown = -1,
					})
				end).toThrow("'cooldown' must be seconds")
			end
		)
	end
)

-- A hit that lasts one second, then recovers.
const function hitTree()
	return S.tree({
		initial = "hit",
		states = {
			hit = S.state({
				duration = 1,
				onTimeUp = "recovered",
			}),
			recovered = S.state({}),
		},
	})
end

describe(
	"pause",
	function()
		it(
			"freezes durations and pushes them back on resume",
			function()
				const machine = S.new(hitTree(), {})

				machine:pause(0.5)
				expect(machine:isPaused()).toBe(true)
				expect(machine:process(5)).toBe(false)
				expect(machine:isIn("hit")).toBe(true)

				machine:resume(2)
				expect(machine:isPaused()).toBe(false)
				expect((machine:getRun("hit") :: any).endsAt).toBe(2.5)
				expect(machine:process(2.4)).toBe(false)
				expect(machine:process(2.5)).toBe(true)
				expect(machine:isIn("recovered")).toBe(true)
			end
		)

		it(
			"starts a state entered while paused when resumed",
			function()
				const machine = S.new(hitTree(), {})

				machine:goTo("recovered", nil, 0)
				machine:pause(0)
				machine:goTo("hit", nil, 3)
				machine:resume(4)
				expect((machine:getRun("hit") :: any).endsAt).toBe(5)
			end
		)

		it(
			"still takes events while paused",
			function()
				const machine = S.new(hitTree(), {})

				machine:pause(0)
				expect(machine:goTo("recovered")).toBe(true)
			end
		)

		it(
			"leaves an end that passed before the pause",
			function()
				const machine = S.new(hitTree(), {})

				machine:pause(3)
				machine:resume(10)
				expect((machine:getRun("hit") :: any).endsAt).toBe(1)
				expect(machine:process(10)).toBe(true)
			end
		)
	end
)

describe(
	"timeScale",
	function()
		it(
			"divides new durations by the scale",
			function()
				const machine = S.new(
					hitTree(),
					{},
					{
						timeScale = 2,
					}
				)

				expect((machine:getRun("hit") :: any).endsAt).toBe(0.5)
				expect(machine:getTimeScale()).toBe(2)
			end
		)

		it(
			"stretches the time left when the scale changes",
			function()
				const machine = S.new(hitTree(), {})

				machine:setTimeScale(0.5, 0.5)
				expect((machine:getRun("hit") :: any).endsAt).toBe(1.5)
				expect(machine:process(1.4)).toBe(false)
				expect(machine:process(1.5)).toBe(true)
			end
		)

		it(
			"scales the frozen time left while paused",
			function()
				const machine = S.new(hitTree(), {})

				machine:pause(0.5)
				machine:setTimeScale(2, 3)
				machine:resume(4)
				expect((machine:getRun("hit") :: any).endsAt).toBe(4.25)
			end
		)

		it(
			"errors on a scale of 0 or less",
			function()
				const machine = S.new(hitTree(), {})

				expect(function()
					machine:setTimeScale(0)
				end).toThrow("more than 0")
				expect(function()
					S.new(
						hitTree(),
						{},
						{
							timeScale = -1,
						}
					)
				end).toThrow("'timeScale' must be more than 0")
			end
		)
	end
)

return nil
