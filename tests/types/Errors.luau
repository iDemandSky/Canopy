--!strict
-- Every line marked EXPECT must be reported by the type checker.
const SuperState = require("../../src")

type Context = { health: number }
type Event = "knockedBack" | "landed"
type Name = "free" | "flying"

const S: SuperState.Setup<Context, Event, Name> = SuperState.setup()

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
		landd = "free", -- EXPECT unknown event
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

return function()
	return misspelt, badTarget, badGoTo
end
