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
			on = {
				walk = "walking",
			},
		}),
		walking = S.state({
			on = {
				stop = "idle",
			},
		}),
	},
})

describe(
	"listeners",
	function()
		it(
			"calls a listener added after the machine was made, after the hook",
			function()
				const calls: { string } = {}
				const machine = S.new(
					tree,
					{},
					{
						hooks = {
							onChanged = function()
								table.insert(calls, "hook")
							end,
						},
					}
				)

				-- The hook also ran on the first entry, before anything listened.
				table.clear(calls)
				machine:onChanged(function(_, path, previousPath, at)
					table.insert(calls, `{previousPath[1]}>{path[1]}@{at}`)
				end)
				machine:send("walk", nil, 2)

				expect(calls).toEqual({
					"hook",
					"idle>walking@2",
				})
			end
		)

		it(
			"stops calling a listener once it is disconnected, and keeps the others",
			function()
				const machine = S.new(tree, {})
				local first, second = 0, 0
				const disconnect = machine:onEnter(function()
					first += 1
				end)

				machine:onEnter(function()
					second += 1
				end)
				machine:send("walk")
				disconnect()
				disconnect()
				machine:send("stop")

				expect(first).toBe(1)
				expect(second).toBe(2)
			end
		)

		it(
			"puts back the given hooks once every listener is gone",
			function()
				const hooks = {
					onExit = function() end,
				}
				const machine = S.new(
					tree,
					{},
					{
						hooks = hooks,
					}
				)
				const disconnectExit = machine:onExit(function() end)
				const disconnectEvent = machine:onEvent(function() end)

				disconnectExit()
				disconnectEvent()

				expect((machine :: any).hooks).toBe(hooks)
			end
		)

		it(
			"skips a listener disconnected by an earlier one in the same call",
			function()
				const machine = S.new(tree, {})
				local secondCalls = 0
				local disconnectSecond: () -> () = function() end

				machine:onChanged(function()
					disconnectSecond()
				end)
				disconnectSecond = machine:onChanged(function()
					secondCalls += 1
				end)
				machine:send("walk")

				expect(secondCalls).toBe(0)
			end
		)

		it(
			"tells onEvent listeners about events without a trace",
			function()
				const machine = S.new(tree, {})
				const seen: { any } = {}

				machine:onEvent(function(_, entry)
					table.insert(seen, entry)
				end)
				machine:send("walk", nil, 1)
				machine:send("unknown", nil, 2)

				expect(#seen).toBe(2)
				expect(seen[1].handledBy).toBe("idle")
				expect(seen[2].hasMoved).toBe(false)
			end
		)

		it(
			"listens to every region of a parallel, and disconnects them together",
			function()
				const other = S.tree({
					initial = "calm",
					states = {
						calm = S.state({
							on = {
								walk = "alert",
							},
						}),
						alert = S.state({}),
					},
				})
				const both = S.parallel(
					{
						body = tree,
						mind = other,
					},
					{}
				)
				const entered: { string } = {}
				const disconnect = both:onEnter(function(_, name)
					table.insert(entered, name)
				end)

				both:send("walk")
				disconnect()
				both:send("stop")

				table.sort(entered)
				expect(entered).toEqual({
					"alert",
					"walking",
				})
			end
		)

		it(
			"refuses a listener that is not a function",
			function()
				const machine = S.new(tree, {})

				expect(function()
					machine:onChanged(5 :: any)
				end).toThrow("onChanged takes a function")
			end
		)
	end
)

return nil
