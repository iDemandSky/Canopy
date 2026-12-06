-- Shared pieces of the benchmarks: the trees they run and the `measure` that times them.
const SuperState = require("../support/SuperState")

-- Every measurement runs `ROUNDS` rounds over its machines, throws the first round away as a warm-up, and prints the median and the fastest round in microseconds for one call.
const ROUNDS = 21

-- How many machines each measurement runs, so the numbers show the cost of many machines in one frame.
const COUNT = 1000

const S = SuperState.setup()

-- Two states with no duration, toggled by an event, for the cost of a move without time.
const flat = S.tree({
	initial = "a",
	states = {
		a = S.state({
			on = {
				toggle = "b",
			},
		}),
		b = S.state({
			on = {
				toggle = "a",
			},
		}),
	},
})

-- Two states that hand over to each other when their duration ends.
const timed = S.tree({
	initial = "a",
	states = {
		a = S.state({
			duration = 1,
			onTimeUp = "b",
		}),
		b = S.state({
			duration = 1,
			onTimeUp = "a",
		}),
	},
})

-- A state that never ends, for the cost of `process` on a machine waiting for something.
const waiting = S.tree({
	initial = "a",
	states = {
		a = S.state({
			duration = math.huge,
			onTimeUp = "b",
		}),
		b = S.state({}),
	},
})

-- A state with an `onProcess` that stays, for the cost of polling every frame.
const polling = S.tree({
	initial = "a",
	states = {
		a = S.state({
			onProcess = function()
				return nil
			end,
		}),
	},
})

-- Three levels deep; the event is handled by the outermost state, so it passes through every level.
const nested = S.tree({
	initial = "outer",
	states = {
		outer = S.state({
			initial = "middle",
			on = {
				toggle = "other",
			},
			states = {
				middle = S.state({
					initial = "inner",
					states = {
						inner = S.state({}),
					},
				}),
			},
		}),
		other = S.state({
			on = {
				toggle = "outer",
			},
		}),
	},
})

-- States with their own memory, made on each entry.
const remembering = S.tree({
	initial = "a",
	states = {
		a = S.withMemory(function()
			return {
				hits = 0,
			}
		end):state({
			on = {
				toggle = "b",
			},
		}),
		b = S.withMemory(function()
			return {
				hits = 0,
			}
		end):state({
			on = {
				toggle = "a",
			},
		}),
	},
})

-- Recorded states, for the cost of writing to a history on each entry.
const recorded = S.tree({
	initial = "a",
	states = {
		a = S.state({
			on = {
				toggle = "b",
			},
			record = function()
				return "a"
			end,
		}),
		b = S.state({
			on = {
				toggle = "a",
			},
			record = function()
				return "b"
			end,
		}),
	},
})

-- Two states that each check `canEnter`, for the cost of an entry condition on a move.
const guarded = S.tree({
	initial = "a",
	states = {
		a = S.state({
			canEnter = function()
				return true
			end,
			on = {
				toggle = "b",
			},
		}),
		b = S.state({
			canEnter = function()
				return true
			end,
			on = {
				toggle = "a",
			},
		}),
	},
})

-- Timed states with a cue halfway, so each time-up also runs a cue.
const cued = S.tree({
	initial = "a",
	states = {
		a = S.state({
			duration = 1,
			onTimeUp = "b",
			timeline = {
				[0.5] = function() end,
			},
		}),
		b = S.state({
			duration = 1,
			onTimeUp = "a",
			timeline = {
				[0.5] = function() end,
			},
		}),
	},
})

-- Three levels deep, with a tag on the outermost state.
const tagged = S.tree({
	initial = "outer",
	states = {
		outer = S.state({
			initial = "middle",
			tags = { "canMove" },
			states = {
				middle = S.state({
					initial = "inner",
					states = {
						inner = S.state({}),
					},
				}),
			},
		}),
	},
})

const function machines(tree: any, options: ((index: number) -> any)?): { any }
	local made = table.create(COUNT)

	for index = 1, COUNT do
		const machineOptions = if options then options(index) else nil

		made[index] = S.new(tree, {}, machineOptions)
	end

	return made
end

-- Times `work` over `COUNT` calls per round. `work` gets the call's index and the round, so a measurement can move its clock forward once per round.
const function measure(group: string, name: string, work: (index: number, round: number) -> ())
	local rounds: { number } = {}

	for round = 1, ROUNDS do
		local began = os.clock()

		for index = 1, COUNT do
			work(index, round)
		end

		local elapsed = os.clock() - began

		if round > 1 then
			table.insert(rounds, elapsed / COUNT * 1e6)
		end
	end

	table.sort(rounds)

	print(
		string.format(
			"[bench] %s, %s: median %.3f us, fastest %.3f us (%d calls per round)",
			group,
			name,
			rounds[math.ceil(#rounds / 2)],
			rounds[1],
			COUNT
		)
	)
end

return table.freeze({
	COUNT = COUNT,
	S = S,
	trees = table.freeze({
		flat = flat,
		timed = timed,
		waiting = waiting,
		polling = polling,
		nested = nested,
		remembering = remembering,
		recorded = recorded,
		guarded = guarded,
		cued = cued,
		tagged = tagged,
	}),
	machines = machines,
	measure = measure,
})
