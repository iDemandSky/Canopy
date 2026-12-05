--!strict

const Lest = require("@Lest")
local describe, it, expect = Lest.describe, Lest.it, Lest.expect

const SuperState = require("../src")

-- The specs try untyped and hand-written values on purpose, so their setup is typed loosely.
const S = SuperState.setup<<any, string, string, any, any>>()

-- A state that lasts `seconds`, then rests, and one that polls until told to stop.
const function timedTree(seconds: number)
	return S.tree({
		initial = "busy",
		states = {
			busy = S.state({
				duration = seconds,
				onTimeUp = "resting",
			}),
			resting = S.state({
				on = {
					work = "busy",
					poll = "polling",
				},
			}),
			polling = S.state({
				onProcess = function(context, _, now)
					context.polls += 1

					return if now >= context.stopAt then S.goTo("resting") else nil
				end,
			}),
		},
	})
end

describe(
	"group",
	function()
		it(
			"processes only the machines whose duration has ended",
			function()
				const group = S.group()
				const short = S.new(timedTree(1), {})
				const long = S.new(timedTree(5), {})

				group:add(short)
				group:add(long)
				expect(group:getSize()).toBe(2)

				expect(group:process(0.5)).toBe(0)
				expect(group:process(1)).toBe(1)
				expect(short:isIn("resting")).toBe(true)
				expect(long:isIn("busy")).toBe(true)
				expect(group:process(5)).toBe(1)
				expect(long:isIn("resting")).toBe(true)
			end
		)

		it(
			"sees a duration started by an event sent outside the group",
			function()
				const group = S.group()
				const machine = S.new(timedTree(1), {})

				group:add(machine)
				group:process(1)
				machine:send("work", nil, 2)
				expect(group:process(2.5)).toBe(0)
				expect(group:process(3)).toBe(1)
			end
		)

		it(
			"processes a polling machine on every call until it stops polling",
			function()
				const group = S.group()
				const context = {
					polls = 0,
					stopAt = 3,
				}
				const machine = S.new(timedTree(0), context)

				group:add(machine)
				group:process(0)
				machine:send("poll", nil, 0)
				group:process(1)
				group:process(2)
				expect(context.polls).toBe(2)
				group:process(3)
				expect(machine:isIn("resting")).toBe(true)
				group:process(4)
				expect(context.polls).toBe(3)
			end
		)

		it(
			"waits while a machine is paused",
			function()
				const group = S.group()
				const machine = S.new(timedTree(1), {})

				group:add(machine)
				machine:pause(0)
				expect(group:process(2)).toBe(0)
				machine:resume(2)
				expect(group:process(2.9)).toBe(0)
				expect(group:process(3)).toBe(1)
			end
		)

		it(
			"drops a stopped or removed machine",
			function()
				const group = S.group()
				const stopped = S.new(timedTree(1), {})
				const removed = S.new(timedTree(1), {})

				group:add(stopped)
				group:add(removed)
				stopped:stop()
				group:remove(removed)
				expect(group:getSize()).toBe(0)
				expect(group:has(removed)).toBe(false)
				expect(group:process(2)).toBe(0)
				expect(removed:isIn("busy")).toBe(true)
			end
		)

		it(
			"keeps up with many moves without growing its heap without end",
			function()
				const group = S.group()
				const machine = S.new(timedTree(1), {})

				group:add(machine)

				for at = 1, 500 do
					machine:goTo("busy", nil, at)
				end

				expect(#(group :: any).heapAt <= 34).toBe(true)
				expect(group:process(501)).toBe(1)
			end
		)

		it(
			"refuses a machine in another group, and anything not a machine",
			function()
				const first = S.group()
				const second = S.group()
				const machine = S.new(timedTree(1), {})

				first:add(machine)
				expect(function()
					second:add(machine)
				end).toThrow("in another group already")
				expect(function()
					first:add({} :: any)
				end).toThrow("holds machines")
				expect(SuperState.isGroup(first)).toBe(true)
				expect(SuperState.isGroup({})).toBe(false)
			end
		)
	end
)

return nil
