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

return nil
