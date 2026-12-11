const Bench = require("./Bench")
const Lest = require("@Lest")

local describe, it = Lest.describe, Lest.it

const trees = Bench.trees

describe(
	"machine benchmark",
	function()
		it(
			"measures making machines",
			function()
				Bench.measure(
					"create",
					"flat",
					function()
						Bench.S.new(trees.flat, {})
					end
				)

				Bench.measure(
					"create",
					"nested three deep",
					function()
						Bench.S.new(trees.nested, {})
					end
				)

				Bench.measure(
					"create",
					"with history",
					function()
						Bench.S.new(
							trees.recorded,
							{},
							{
								history = Bench.S.history(),
							}
						)
					end
				)
			end
		)

		it(
			"measures process",
			function()
				const flat = Bench.machines(trees.flat)
				const waiting = Bench.machines(trees.waiting)
				const polling = Bench.machines(trees.polling)
				const nested = Bench.machines(trees.nested)
				const timed = Bench.machines(trees.timed)

				Bench.measure(
					"process",
					"idle, no duration",
					function(index, round)
						flat[index]:process(round)
					end
				)

				Bench.measure(
					"process",
					"idle, duration not up",
					function(index, round)
						waiting[index]:process(round)
					end
				)

				Bench.measure(
					"process",
					"idle, nested three deep",
					function(index, round)
						nested[index]:process(round)
					end
				)

				Bench.measure(
					"process",
					"onProcess that stays",
					function(index, round)
						polling[index]:process(round)
					end
				)

				Bench.measure(
					"process",
					"time up and move",
					function(index, round)
						timed[index]:process(round)
					end
				)

				const cued = Bench.machines(trees.cued)

				Bench.measure(
					"process",
					"time up and move, with a timeline cue",
					function(index, round)
						cued[index]:process(round)
					end
				)
			end
		)

		it(
			"measures send",
			function()
				const flat = Bench.machines(trees.flat)
				const nested = Bench.machines(trees.nested)
				const remembering = Bench.machines(trees.remembering)

				Bench.measure(
					"send",
					"ignored",
					function(index, round)
						flat[index]:send("unknown", nil, round)
					end
				)

				Bench.measure(
					"send",
					"move",
					function(index, round)
						flat[index]:send("toggle", nil, round)
					end
				)

				Bench.measure(
					"send",
					"move from three deep",
					function(index, round)
						nested[index]:send("toggle", nil, round)
					end
				)

				Bench.measure(
					"send",
					"move into memory",
					function(index, round)
						remembering[index]:send("toggle", nil, round)
					end
				)

				const guarded = Bench.machines(trees.guarded)

				Bench.measure(
					"send",
					"move through canEnter",
					function(index, round)
						guarded[index]:send("toggle", nil, round)
					end
				)

				const buffering = Bench.machines(trees.flat)
				const options = {
					buffer = 1e9,
				}

				Bench.measure(
					"send",
					"ignored, kept in the buffer",
					function(index, round)
						buffering[index]:send("unknown", nil, round, options)
					end
				)

				Bench.measure(
					"process",
					"one event kept",
					function(index, round)
						buffering[index]:process(round)
					end
				)

				const both = table.create(Bench.COUNT)

				for index = 1, Bench.COUNT do
					both[index] = Bench.S.parallel(
						{
							first = trees.flat,
							second = trees.nested,
						},
						{}
					)
				end

				Bench.measure(
					"send",
					"parallel, two regions, both move",
					function(index, round)
						both[index]:send("toggle", nil, round)
					end
				)
			end
		)

		it(
			"measures goTo",
			function()
				const flat = Bench.machines(trees.flat)
				const timed = Bench.machines(trees.timed)
				const hooked = Bench.machines(
					trees.flat,
					function()
						return {
							hooks = {
								onEnter = function() end,
								onExit = function() end,
								onChanged = function() end,
							},
						}
					end
				)

				Bench.measure(
					"goTo",
					"flat",
					function(index, round)
						flat[index]:goTo(if round % 2 == 0 then "a" else "b", nil, round)
					end
				)

				Bench.measure(
					"goTo",
					"timed state",
					function(index, round)
						timed[index]:goTo(if round % 2 == 0 then "a" else "b", nil, round)
					end
				)

				Bench.measure(
					"goTo",
					"with every hook",
					function(index, round)
						hooked[index]:goTo(if round % 2 == 0 then "a" else "b", nil, round)
					end
				)
			end
		)

		it(
			"measures queries",
			function()
				const nested = Bench.machines(trees.nested)

				Bench.measure(
					"query",
					"isIn",
					function(index)
						nested[index]:isIn("middle")
					end
				)

				Bench.measure(
					"query",
					"getLeaf",
					function(index)
						nested[index]:getLeaf()
					end
				)

				Bench.measure(
					"query",
					"getPath",
					function(index)
						nested[index]:getPath()
					end
				)

				Bench.measure(
					"query",
					"getRun",
					function(index)
						nested[index]:getRun("inner")
					end
				)

				const tagged = Bench.machines(trees.tagged)

				Bench.measure(
					"query",
					"hasTag",
					function(index)
						tagged[index]:hasTag("canMove")
					end
				)
			end
		)
	end
)

describe(
	"group benchmark",
	function()
		it(
			"measures a group, per machine in it",
			function()
				const waiting = Bench.S.group()
				const timed = Bench.S.group()

				for _, machine in Bench.machines(Bench.trees.waiting) do
					waiting:add(machine)
				end

				for _, machine in Bench.machines(Bench.trees.timed) do
					timed:add(machine)
				end

				Bench.measure(
					"group",
					"process, every machine waiting",
					function(index, round)
						if index == 1 then
							waiting:process(round)
						end
					end
				)

				Bench.measure(
					"group",
					"process, every machine due and moving",
					function(index, round)
						if index == 1 then
							timed:process(round)
						end
					end
				)
			end
		)

		it(
			"measures asking a group, per machine in it",
			function()
				const flat = Bench.S.group()
				const tagged = Bench.S.group()
				const machines = Bench.machines(Bench.trees.flat)

				for _, machine in machines do
					flat:add(machine)
				end

				for _, machine in Bench.machines(Bench.trees.tagged) do
					tagged:add(machine)
				end

				-- Asked once first, so the index is built before the timing starts.
				flat:countIn("a")
				flat:countIn("b")

				Bench.measure(
					"group query",
					"countIn",
					function(index)
						if index == 1 then
							flat:countIn("a")
						end
					end
				)

				Bench.measure(
					"group query",
					"getMachinesIn",
					function(index)
						if index == 1 then
							flat:getMachinesIn("a")
						end
					end
				)

				Bench.measure(
					"group query",
					"countWithTag",
					function(index)
						if index == 1 then
							tagged:countWithTag("canMove")
						end
					end
				)

				Bench.measure(
					"send",
					"move between indexed states, in a group",
					function(index, round)
						machines[index]:send("toggle", nil, round)
					end
				)
			end
		)
	end
)

describe(
	"snapshot encoding benchmark",
	function()
		it(
			"measures packing and reading a snapshot",
			function()
				const nested = Bench.machines(Bench.trees.nested)
				const tree = Bench.trees.nested
				const snapshot = nested[1]:getSnapshot()
				const packed = tree:encodeSnapshot(snapshot)

				Bench.measure(
					"snapshot",
					"getSnapshot, three deep",
					function(index)
						nested[index]:getSnapshot()
					end
				)

				Bench.measure(
					"snapshot",
					"encodeSnapshot, three deep",
					function()
						tree:encodeSnapshot(snapshot)
					end
				)

				Bench.measure(
					"snapshot",
					"decodeSnapshot, three deep",
					function()
						tree:decodeSnapshot(packed)
					end
				)
			end
		)
	end
)

return nil
