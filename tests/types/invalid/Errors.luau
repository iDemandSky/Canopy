--!strict
-- Every line marked EXPECT must be reported by the type checker.
const SuperState = require("../../../src")

type Context = { health: number }
type Event = "knockedBack" | "landed"
type Name = "free" | "flying"

const S = SuperState.setup<<Context, Event, Name, nil, nil>>()

const counted = S.withMemory(function()
	return {
		hits = 0,
	}
end):state({
	onProcess = function(context, run)
		const _wrongMemory: string = run.memory.hits -- EXPECT memory is typed
		const _wrongContext: string = context.health -- EXPECT context is typed

		return nil
	end,
})

const misspelt = S.state({
	on = {
		landd = "free", -- Not reported: the type checker does not check on keys. The events list given to setup catches it when the state is built.
	},
})

const badTarget = S.state({
	onTimeUp = "flyin", -- EXPECT unknown state
})

const badGoTo = S.goTo("fre") -- EXPECT unknown state

const tree = S.tree({
	initial = "free",
	states = {
		free = {}, -- EXPECT not a built state
		flying = counted,
	},
})

const machine = S.new(
	tree,
	{
		health = "full", -- EXPECT wrong context
	}
)

machine:send("jumped") -- EXPECT unknown event
machine:goTo("flyng") -- EXPECT unknown state

const _checked = SuperState.setup<<Context, Event, Name, nil, nil>>({
	events = {
		"landd", -- EXPECT unknown event in the list
	},
})


return function()
	return misspelt, badTarget, badGoTo
end
