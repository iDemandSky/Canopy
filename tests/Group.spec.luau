--!strict

const Lest = require("@Lest")
local describe, it, expect = Lest.describe, Lest.it, Lest.expect

const Canopy = require("../src")

-- The specs try untyped and hand-written values on purpose, so their setup is typed loosely.
const S = Canopy.setup<<any, string, string, any, any>>()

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
			"finds the machines in a state, and keeps the answer up to date as they move",
			function()
				const group = S.group()
				const first = S.new(timedTree(1), {})
				const second = S.new(timedTree(5), {})
				const outside = S.new(timedTree(1), {})

				group:add(first)
				group:add(second)
				expect(group:countIn("busy")).toBe(2)
				expect(group:countIn("resting")).toBe(0)

				group:process(1)
				expect(group:getMachinesIn("resting")).toEqual({
					first,
				})
				expect(group:countIn("busy")).toBe(1)

				first:goTo("busy", nil, 2)
				outside:goTo("resting", nil, 2)
				expect(group:countIn("busy")).toBe(2)
				expect(group:countIn("resting")).toBe(0)
			end
		)

		it(
			"counts a machine in every state on its path",
			function()
				const nested = S.tree({
					initial = "outer",
					states = {
						outer = S.state({
							initial = "inner",
							states = {
								inner = S.state({}),
							},
						}),
					},
				})
				const group = S.group()

				group:add(S.new(nested, {}))
				expect(group:countIn("outer")).toBe(1)
				expect(group:countIn("inner")).toBe(1)
			end
		)

		it(
			"adds a machine to the index when it joins, and drops it when it leaves or stops",
			function()
				const group = S.group()
				const joined = S.new(timedTree(1), {})
				const removed = S.new(timedTree(1), {})
				const stopped = S.new(timedTree(1), {})

				expect(group:countIn("busy")).toBe(0)
				group:add(joined)
				group:add(removed)
				group:add(stopped)
				expect(group:countIn("busy")).toBe(3)

				group:remove(removed)
				stopped:stop()
				expect(group:getMachinesIn("busy")).toEqual({
					joined,
				})

				-- Moving after leaving does not touch the group's index.
				removed:goTo("resting")
				expect(group:countIn("resting")).toBe(0)
			end
		)

		it(
			"finds the machines with a tag on their active path",
			function()
				const tagged = S.tree({
					initial = "free",
					states = {
						free = S.state({
							tags = {
								"canMove",
							},
							on = {
								stun = "stunned",
							},
						}),
						stunned = S.state({}),
					},
				})
				const group = S.group()
				const free = S.new(tagged, {})
				const stunned = S.new(tagged, {})

				group:add(free)
				group:add(stunned)
				stunned:send("stun")

				expect(group:getMachinesWithTag("canMove")).toEqual({
					free,
				})
				expect(group:countWithTag("canMove")).toBe(1)
				expect(group:countWithTag("missing")).toBe(0)
			end
		)

		it(
			"refuses a query without a name or a tag",
			function()
				const group = S.group()

				expect(function()
					group:countIn(1 :: any)
				end).toThrow("countIn takes a state's name")
				expect(function()
					group:getMachinesWithTag(nil :: any)
				end).toThrow("getMachinesWithTag takes a tag")
			end
		)

		it(
			"pauses every machine, and resumes them with their ends pushed back",
			function()
				const group = S.group()
				const machine = S.new(timedTree(1), {})

				group:add(machine)
				group:pause(0.5)
				expect(group:isPaused()).toBe(true)
				expect(machine:isPaused()).toBe(true)
				expect(group:process(2)).toBe(0)
				group:resume(2)
				expect(machine:isPaused()).toBe(false)
				expect(group:process(2.4)).toBe(0)
				expect(group:process(2.5)).toBe(1)
			end
		)

		it(
			"keeps a machine paused by its owner when the group resumes",
			function()
				const group = S.group()
				const machine = S.new(timedTree(1), {})

				group:add(machine)
				group:pause(0)
				machine:pause(0)
				group:resume(1)
				expect(machine:isPaused()).toBe(true)
				machine:resume(1)
				expect(machine:isPaused()).toBe(false)
			end
		)

		it(
			"keeps a machine paused by the group when its owner resumes",
			function()
				const group = S.group()
				const machine = S.new(timedTree(1), {})

				group:add(machine)
				group:pause(0)
				machine:pause(0)
				machine:resume(1)
				expect(machine:isPaused()).toBe(true)
				group:resume(1)
				expect(machine:isPaused()).toBe(false)
			end
		)

		it(
			"pauses a machine added while paused, and lets go of one removed",
			function()
				const group = S.group()
				const added = S.new(timedTree(1), {})

				group:pause(0)
				group:add(added)
				expect(added:isPaused()).toBe(true)
				group:remove(added)
				expect(added:isPaused()).toBe(false)
			end
		)

		it(
			"multiplies each machine's own time scale, and keeps the own scale apart",
			function()
				const group = S.group()
				const machine = S.new(timedTree(4), {})

				machine:setTimeScale(2, 0)
				group:add(machine)
				group:setTimeScale(0.5, 0)
				expect(group:getTimeScale()).toBe(0.5)
				expect(machine:getTimeScale()).toBe(2)
				-- 4 seconds at 2 is 2 seconds, and at half speed again 4.
				expect(group:process(3.9)).toBe(0)
				expect(group:process(4)).toBe(1)
				expect(machine:getSnapshot().timeScale).toBe(2)
			end
		)

		it(
			"applies a new own scale on top of the group's",
			function()
				const group = S.group()
				const machine = S.new(timedTree(4), {})

				group:add(machine)
				group:setTimeScale(2, 0)
				machine:setTimeScale(2, 0)
				expect(machine:getTimeScale()).toBe(2)
				expect(group:process(0.9)).toBe(0)
				expect(group:process(1)).toBe(1)
			end
		)

		it(
			"takes a machine back to its own scale when removed",
			function()
				const group = S.group()
				const machine = S.new(timedTree(4), {})

				group:setTimeScale(2, 0)
				group:add(machine)
				group:remove(machine)
				expect(machine:getTimeScale()).toBe(1)
				machine:process(2)
				expect(machine:isIn("busy")).toBe(true)
				machine:process(4)
				expect(machine:isIn("resting")).toBe(true)
			end
		)

		it(
			"leaves the group's pause out of a snapshot, keeping the time left",
			function()
				const group = S.group()
				const machine = S.new(timedTree(2), {})

				group:add(machine)
				machine:process(0.5)
				group:pause(0.5)
				machine:process(3)

				const snapshot = machine:getSnapshot()
				const restored = S.restore(timedTree(2), {}, snapshot)

				expect(snapshot.pausedAt).toBe(nil)
				expect(restored:isPaused()).toBe(false)
				-- 1.5 seconds were left at the pause, counted from the last process time.
				restored:process(4.4)
				expect(restored:isIn("busy")).toBe(true)
				restored:process(4.5)
				expect(restored:isIn("resting")).toBe(true)
			end
		)

		it(
			"keeps the owner's pause in a snapshot, even while the group pauses too",
			function()
				const group = S.group()
				const machine = S.new(timedTree(2), {})

				group:add(machine)
				machine:pause(0.5)
				group:pause(1)

				const snapshot = machine:getSnapshot()

				expect(snapshot.pausedAt).toBe(0.5)
				expect(S.restore(timedTree(2), {}, snapshot):isPaused()).toBe(true)
			end
		)

		it(
			"refuses a time scale of 0 or less",
			function()
				const group = S.group()

				expect(function()
					group:setTimeScale(0)
				end).toThrow("must be more than 0")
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
				expect(Canopy.isGroup(first)).toBe(true)
				expect(Canopy.isGroup({})).toBe(false)
			end
		)
	end
)

return nil
