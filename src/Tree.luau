const Encoding = require("./Encoding")
const Identifier = require("./Identifier")
const Types = require("./Types")

type GoTo = Types.GoTo<string, any>
type Duration = Types.Duration
type StateDefinition = Types.StateDefinition<any, any, any, any, any, any>
type TreeDefinition = Types.TreeDefinition<any, any, any, any, any>

-- Makes a state's memory on each entry, from the context and the data it was entered with.
export type MemoryFactory = (context: any, data: any) -> any

-- The events given to `setup`, as a set.
export type EventSet = { [string]: boolean }

-- What `setup` checks names against: its `events` and its `tags`, each as a set, or `nil` when it was not given them.
export type Checks = { events: EventSet?, tags: { [string]: boolean }? }

-- A built state as Canopy reads it. The public `Types.State` hides these fields.
export type BuiltState = {
	identifier: Identifier.StateIdentifier,
	states: { [string]: BuiltState }?,
	initial: string?,
	duration: Duration?,
	on: { [string]: any }?,
	onTimeUp: any,
	onStart: ((any, any) -> ())?,
	onProcess: ((any, any, number) -> any)?,
	onEnd: ((any, any) -> ())?,
	record: ((any, any) -> any)?,
	remember: boolean?,
	cooldown: number?,
	canEnter: ((any, any) -> boolean)?,
	tags: { string }?,
	info: any,
	timeline: { [number]: (any, any) -> () }?,
	-- The `timeline` as a list sorted by time, `nil` without one.
	cues: { Cue }?,
	memory: MemoryFactory?,
}

-- One function of a state's timeline: `run` is called `at` seconds after the state is entered.
export type Cue = { at: number, run: (any, any) -> () }

-- A built tree as Canopy reads it. `stateOf` maps each name to its state, `pathOf` to its names from the outermost down.
export type BuiltTree = {
	identifier: Identifier.TreeIdentifier,
	initial: string,
	states: { [string]: BuiltState },
	stateOf: { [string]: BuiltState },
	pathOf: { [string]: { string } },
	-- Whether any state has a `cooldown` or `canEnter`, so a move in a tree without one skips the checks.
	hasEntryChecks: boolean,
	-- Whether any state remembers its child, so leaving a state in a tree without one skips the check.
	hasRemember: boolean,
	-- The events given to the setup that built the tree, so `send` can warn about another. `nil` without them.
	events: EventSet?,
	-- The tags given to the setup that built the tree, so `hasTag` can warn about another. `nil` without them.
	tags: { [string]: boolean }?,
	-- Each state's tags with those of every state holding it, as a set.
	tagsOf: { [string]: { [string]: boolean } },
	-- Each state's `info`, or that of the nearest state holding it that has one. A state with neither is left out.
	infoOf: { [string]: any },
}

type State = BuiltState

--- Builds and checks states, trees and goTos, and answers questions about a tree.
const api = {}

const FIELDS: { [string]: string } = table.freeze({
	states = "table",
	on = "table",
	onStart = "function",
	onProcess = "function",
	onEnd = "function",
	record = "function",
	remember = "boolean",
	canEnter = "function",
	timeline = "table",
	tags = "table",
}) :: any

const function isHandler(handler: any): boolean
	const isName = type(handler) == "string"
	const isFunction = type(handler) == "function"

	return isName or isFunction
end

--- Whether `value` was made by `state`.
function api.isState(value: unknown): boolean
	if type(value) ~= "table" then
		return false
	end

	return (value :: any).identifier == Identifier.state
end

--- Whether `value` was made by `tree`.
function api.isTree(value: unknown): boolean
	if type(value) ~= "table" then
		return false
	end

	return (value :: any).identifier == Identifier.tree
end

--- The one `Stay`, shared because it carries nothing.
api.STAY = table.freeze({
	identifier = Identifier.stay,
})

--- Whether `value` was made by `stay`.
function api.isStay(value: unknown): boolean
	if type(value) ~= "table" then
		return false
	end

	return (value :: any).identifier == Identifier.stay
end

--- Whether `value` was made by `goTo`.

function api.isGoTo(value: unknown): boolean
	if type(value) ~= "table" then
		return false
	end

	return (value :: any).identifier == Identifier.goTo
end

--- Whether `duration` is seconds (0 or more) or `{ min, max }` with 0 <= min <= max.
function api.isValidDuration(duration: Duration): boolean
	if type(duration) == "number" then
		return duration >= 0
	end

	if type(duration) ~= "table" then
		return false
	end

	const min: number?, max: number? = duration[1], duration[2]

	if type(min) ~= "number" or type(max) ~= "number" then
		return false
	end

	const isMinValid = min >= 0
	const isOrdered = min <= max

	return isMinValid and isOrdered
end

--- The seconds a duration gives, rolling a `{ min, max }`.
function api.rollDuration(duration: Duration, random: Random?): number
	if type(duration) == "number" then
		return duration
	end

	const min, max = duration[1], duration[2]

	return if random then random:NextNumber(min, max) else min + math.random() * (max - min)
end

--- A checked, frozen state with an optional memory factory. Errors on a wrong field.
function api.state(definition: StateDefinition, memory: MemoryFactory?, checks: Checks?): State
	if type(definition) ~= "table" then
		error("Canopy.state: a state is a table.", 3)
	end

	-- The checks below catch what the types cannot: an unannotated setup, or a value cast past them.
	const unchecked: any = definition

	for field, expected in FIELDS do
		const value = unchecked[field]
		const isWrongType = value ~= nil and type(value) ~= expected

		if isWrongType then
			error(`Canopy.state: '{field}' must be a {expected}.`, 3)
		end
	end

	if unchecked.initial ~= nil and type(unchecked.initial) ~= "string" then
		error("Canopy.state: 'initial' must be a state's name.", 3)
	end

	if unchecked.duration ~= nil and not api.isValidDuration(unchecked.duration) then
		error("Canopy.state: 'duration' must be seconds (0 or more) or { min, max }.", 3)
	end

	if unchecked.cooldown ~= nil then
		const isNumber = type(unchecked.cooldown) == "number"

		if not isNumber or unchecked.cooldown < 0 then
			error("Canopy.state: 'cooldown' must be seconds, 0 or more.", 3)
		end
	end

	if unchecked.onTimeUp ~= nil and not isHandler(unchecked.onTimeUp) then
		error("Canopy.state: 'onTimeUp' must be a state's name or a function.", 3)
	end

	if unchecked.identifier ~= nil or unchecked.memory ~= nil or unchecked.cues ~= nil then
		error(
			"Canopy.state: 'identifier', 'memory' and 'cues' are set by Canopy. Use withMemory for a state's memory.",
			3
		)
	end

	const cues: { Cue } = {}

	for at, run in unchecked.timeline or {} do
		const isTime = type(at) == "number" and at >= 0 and at < math.huge

		if not isTime or type(run) ~= "function" then
			error("Canopy.state: 'timeline' maps seconds (0 or more) to functions.", 3)
		end

		table.insert(
			cues,
			table.freeze({
				at = at,
				run = run,
			})
		)
	end

	table.sort(
		cues,
		function(a: Cue, b: Cue)
			return a.at < b.at
		end
	)

	const events = if checks then checks.events else nil
	const tags = if checks then checks.tags else nil

	for _, tag in unchecked.tags or {} do
		if type(tag) ~= "string" then
			error("Canopy.state: 'tags' must be a list of tag names.", 3)
		end

		if tags and not tags[tag] then
			error(`Canopy.state: '{tag}' is not one of the tags given to setup.`, 3)
		end
	end

	for event, handler in unchecked.on or {} do
		const isEventName = type(event) == "string"

		if not isEventName or not isHandler(handler) then
			error("Canopy.state: 'on' maps an event's name to a state's name or a function.", 3)
		end

		if events and not events[event] then
			error(`Canopy.state: '{event}' is not one of the events given to setup.`, 3)
		end
	end

	for name, child in unchecked.states or {} do
		if type(name) ~= "string" or not api.isState(child) then
			error("Canopy.state: 'states' maps names to states made with state.", 3)
		end
	end

	const state = table.clone(unchecked)

	state.identifier = Identifier.state
	state.memory = memory
	state.cues = if #cues > 0 then table.freeze(cues) else nil

	return table.freeze(state)
end

const function index(
	states: { [string]: State },
	parentPath: { string },
	stateOf: { [string]: State },
	pathOf: { [string]: { string } }
)
	for name, state in states do
		if stateOf[name] then
			error(`Canopy.tree: the state '{name}' is used twice. A name must be used once in the whole tree.`, 4)
		end

		const path = table.clone(parentPath)

		table.insert(path, name)
		stateOf[name] = state
		pathOf[name] = table.freeze(path)

		if state.states then
			index(state.states, path, stateOf, pathOf)
		end
	end
end

const function checkHandler(name: string, handler: any, stateOf: { [string]: State }, source: string)
	if type(handler) == "string" and not stateOf[handler] then
		error(`Canopy.tree: the state '{name}' goes to '{handler}' on {source}, which is not in the tree.`, 4)
	end
end

-- The methods of a tree, typed by `Types.Tree`.
const TreeMethods = {}
TreeMethods.__index = TreeMethods

function TreeMethods.hasState(self: BuiltTree, name: string): boolean
	return self.stateOf[name] ~= nil
end

function TreeMethods.getPath(self: BuiltTree, name: string): { string }?
	return self.pathOf[name]
end

function TreeMethods.getParent(self: BuiltTree, name: string): string?
	const path = self.pathOf[name]

	if not path then
		return nil
	end

	return if #path > 1 then path[#path - 1] else nil
end

function TreeMethods.getInfo(self: BuiltTree, name: string): any
	return self.infoOf[name]
end

function TreeMethods.isWithin(self: BuiltTree, name: string, withinName: string): boolean
	const path = self.pathOf[name]

	if not path then
		return false
	end

	return table.find(path, withinName) ~= nil
end

function TreeMethods.encodeSnapshot(self: BuiltTree, snapshot: Types.Snapshot<any, any>): buffer
	return Encoding.encode(self, snapshot)
end

function TreeMethods.decodeSnapshot(self: BuiltTree, data: buffer): Types.Snapshot<any, any>
	return Encoding.decode(self, data)
end

table.freeze(TreeMethods)

--- A checked, indexed tree. Errors on a repeated name, a missing `initial` or a handler leading to an unknown state.
function api.tree(definition: TreeDefinition, checks: Checks?): BuiltTree
	if type(definition) ~= "table" then
		error("Canopy.tree: a tree is { initial, states }.", 3)
	end

	-- The checks below catch what the types cannot: an unannotated setup, or a value cast past them.
	const unchecked: any = definition

	if type(unchecked.states) ~= "table" then
		error("Canopy.tree: a tree is { initial, states }.", 3)
	end

	for name, state in unchecked.states do
		if type(name) ~= "string" or not api.isState(state) then
			error("Canopy.tree: 'states' maps names to states made with state.", 3)
		end
	end

	const stateOf: { [string]: State } = {}
	const pathOf: { [string]: { string } } = {}

	index(unchecked.states, {}, stateOf, pathOf)

	if type(unchecked.initial) ~= "string" or not unchecked.states[unchecked.initial] then
		error("Canopy.tree: 'initial' must be one of the outermost states.", 3)
	end

	local hasEntryChecks = false
	local hasRemember = false
	const tagsOf: { [string]: { [string]: boolean } } = {}
	const infoOf: { [string]: any } = {}

	for name, path in pathOf do
		const set: { [string]: boolean } = {}

		for _, holder in path do
			const holderState = stateOf[holder]

			for _, tag in holderState.tags or {} do
				set[tag] = true
			end

			-- The path runs outermost first, so the innermost state with `info` is the last one set.
			if holderState.info ~= nil then
				infoOf[name] = holderState.info
			end
		end

		tagsOf[name] = table.freeze(set)
	end

	for name, state in stateOf do
		const children = state.states

		if state.cooldown or state.canEnter then
			hasEntryChecks = true
		end

		if state.remember and not children then
			error(`Canopy.tree: the state '{name}' remembers its child but holds no states.`, 3)
		end

		if state.remember then
			hasRemember = true
		end
		const hasValidInitial = children ~= nil and state.initial ~= nil and children[state.initial] ~= nil

		if children and not hasValidInitial then
			error(`Canopy.tree: the state '{name}' holds other states and needs an 'initial' that is one of them.`, 3)
		end

		if state.initial and not children then
			error(`Canopy.tree: the state '{name}' has an 'initial' but holds no states.`, 3)
		end

		if state.on then
			for event, handler in state.on do
				checkHandler(name, handler, stateOf, `'{event}'`)
			end
		end

		checkHandler(name, state.onTimeUp, stateOf, "time up")
	end

	const tree = setmetatable(
		{
			identifier = Identifier.tree,
			initial = definition.initial,
			states = table.freeze(table.clone(definition.states)),
			stateOf = table.freeze(stateOf),
			pathOf = table.freeze(pathOf),
			hasEntryChecks = hasEntryChecks,
			hasRemember = hasRemember,
			events = if checks then checks.events else nil,
			tags = if checks then checks.tags else nil,
			tagsOf = table.freeze(tagsOf),
			infoOf = table.freeze(infoOf),
		},
		TreeMethods
	)

	return table.freeze(tree) :: any
end

--- Where a state leads. `data` reaches every state entered.
function api.goTo(target: string, data: any?): GoTo
	if type(target) ~= "string" then
		error("Canopy.goTo: the target is a state's name.", 3)
	end

	const goTo: GoTo = {
		identifier = Identifier.goTo,
		target = target,
		data = data,
	}

	-- Frozen fields read as read-only to the new solver, which `GoTo` does not declare.
	return table.freeze(goTo) :: any
end

return table.freeze(api)
