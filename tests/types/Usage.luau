--!strict
const Canopy = require("../../src")

type Context = { health: number }
type Event = "knockedBack" | "landed" | "moveStarted"
type Name = "free" | "usingMove" | "windUp" | "active" | "knockedBack" | "flying"

const S = Canopy.setup<<Context, Event, Name, Model, nil>>({
	events = {
		"knockedBack",
		"landed",
		"moveStarted",
	},
})

const active = S.withMemory(function(context, data)
	return {
		hits = 0,
		target = data,
	}
end):state({
	duration = 0.5,
	onTimeUp = "free",
	onProcess = function(context, run, now)
		run.memory.hits += 1

		const hits: number = run.memory.hits
		const health: number = context.health

		return if hits > health then S.goTo("free") else nil
	end,
})

const tree = S.tree({
	initial = "free",
	states = {
		free = S.state({
			canEnter = function(context, data)
				const health: number = context.health
				const target: Model? = data

				return health > 0 and target == nil
			end,
			tags = {
				"canMove",
			},
			on = {
				knockedBack = "knockedBack",
				moveStarted = "usingMove",
			},
		}),
		usingMove = S.state({
			initial = "windUp",
			states = {
				windUp = S.state({
					timeline = {
						[0.1] = function(context, run)
							const _health: number = context.health
							const _startedAt: number = run.startedAt
						end,
					},
					duration = 0.2,
					onTimeUp = "active",
				}),
				active = active,
			},
		}),
		knockedBack = S.state({
			initial = "flying",
			states = {
				flying = S.state({
					on = {
						landed = function(context, run, data)
							return S.goTo("free")
						end,
						knockedBack = function(context, run, data)
							return S.stay()
						end,
					},
				}),
			},
		}),
	},
})

const machine = S.new(
	tree,
	{
		health = 100,
	}
)

machine:send("landed")

const _canMove: boolean = machine:hasTag("canMove")
const _tags: { string } = machine:getTags()
const _canLand: boolean = machine:canSend("landed", nil, 1)
machine:send(
	"moveStarted",
	nil,
	1,
	{
		buffer = 0.2,
	}
)
const _isBuffered: boolean = machine:isBuffered("moveStarted")
machine:clearBuffer()

const both = S.parallel(
	{
		body = tree,
	},
	{
		health = 100,
	}
)
const _isFree: boolean = both:isIn("free")
const _region: Canopy.Machine<Context, Event, Name, Model, nil>? = both:getRegion("body")
machine:goTo("free")

const disconnect: () -> () = machine:onChanged(function(context, path, previousPath, at)
	const _health: number = context.health
	const _path: { Name } = path
	const _previous: { Name } = previousPath
	const _at: number = at
end)

disconnect()
machine:onEnter(function(_, name, run)
	const _name: Name = name
	const _target: Model? = run.data
end)
const _text: string = machine:describe()
const _regions: string = both:describe(1)

both:onEvent(function(_, entry)
	const _event: Event? = entry.event
end)

const leaf: Name? = machine:getLeaf()
const context: Context = machine:getContext()
const path: { Name }? = tree:getPath("flying")
const parent: Name? = tree:getParent("flying")

return function()
	return leaf, context, path, parent
end
