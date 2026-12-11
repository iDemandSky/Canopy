--!strict

const Lest = require("@Lest")
local describe, it, expect = Lest.describe, Lest.it, Lest.expect

const Canopy = require("../src")

-- The specs try untyped and hand-written values on purpose, so their setup is typed loosely.
const S = Canopy.setup<<any, string, string, any, any>>()

-- A tree with every part a snapshot keeps: nesting, a remembered child, a cooldown, a duration and a timeline.
const tree = S.tree({
	initial = "idle",
	states = {
		idle = S.state({
			on = {
				attack = "combo",
			},
		}),
		combo = S.state({
			initial = "first",
			remember = true,
			on = {
				reset = "idle",
			},
			states = {
				first = S.state({
					duration = 2,
					onTimeUp = "second",
					timeline = {
						[0.5] = function() end,
						[1] = function() end,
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

describe(
	"encodeSnapshot",
	function()
		it(
			"reads back the snapshot it packed",
			function()
				const machine = S.new(tree, {})

				machine:send("attack", "heavy", 1)
				machine:process(3)
				machine:send("back", nil, 4)
				machine:process(4.7)
				machine:setTimeScale(2, 4.7)
				machine:pause(5)

				const snapshot = machine:getSnapshot()
				const decoded = tree:decodeSnapshot(tree:encodeSnapshot(snapshot))

				expect(decoded).toEqual(snapshot)
			end
		)

		it(
			"keeps numbers, booleans and strings as data",
			function()
				for _, data in {
					0.1,
					true,
					false,
					"",
					"a longer name",
				} :: { any } do
					const machine = S.new(tree, {})

					machine:send("attack", data, 1)

					const decoded = tree:decodeSnapshot(tree:encodeSnapshot(machine:getSnapshot()))

					expect(decoded.runs[2].data).toBe(data)
				end
			end
		)

		it(
			"restores a machine from the decoded snapshot",
			function()
				const machine = S.new(tree, {})

				machine:send("attack", nil, 1)

				const restored = S.restore(tree, {}, tree:decodeSnapshot(tree:encodeSnapshot(machine:getSnapshot())))

				expect(restored:getPath()).toEqual({
					"combo",
					"first",
				})
				restored:process(3)
				expect(restored:isIn("second")).toBe(true)
			end
		)

		it(
			"packs a machine with one state and no data into 25 bytes",
			function()
				const flat = S.tree({
					initial = "a",
					states = {
						a = S.state({}),
						b = S.state({}),
					},
				})

				expect(buffer.len(flat:encodeSnapshot(S.new(flat, {}):getSnapshot()))).toBe(25)
			end
		)

		it(
			"refuses data it cannot pack, and anything not a snapshot",
			function()
				const machine = S.new(tree, {})

				machine:send(
					"attack",
					{
						target = 1,
					},
					1
				)
				expect(function()
					tree:encodeSnapshot(machine:getSnapshot())
				end).toThrow("the data of 'combo' is a table")
				expect(function()
					tree:encodeSnapshot({} :: any)
				end).toThrow("must be made by getSnapshot")
			end
		)

		it(
			"refuses a buffer made by another tree, cut short, or not a buffer",
			function()
				const other = S.tree({
					initial = "a",
					states = {
						a = S.state({}),
					},
				})
				const encoded = other:encodeSnapshot(S.new(other, {}):getSnapshot())
				const own = tree:encodeSnapshot(S.new(tree, {}):getSnapshot())
				const cut = buffer.create(buffer.len(own) - 1)

				buffer.copy(cut, 0, own, 0, buffer.len(cut))

				expect(function()
					tree:decodeSnapshot(encoded)
				end).toThrow("not a snapshot of this tree")
				expect(function()
					tree:decodeSnapshot(cut)
				end).toThrow("not a snapshot of this tree")
				expect(function()
					tree:decodeSnapshot("data" :: any)
				end).toThrow("takes a buffer")
			end
		)
	end
)

return nil
