const Identifier = require("./Identifier")
const Types = require("./Types")

type State = Types.State<any, any, any>
type Tree = Types.Tree<any, any, any>
type Duration = Types.Duration

--- Builds and checks states, trees and goTos, and answers questions about a tree.
const api = {}

const FIELDS: { [string]: string } = table.freeze({
	states = "table",
	on = "table",
	onStart = "function",
	onProcess = "function",
	onEnd = "function",
	record = "function",
}) :: any

const function isHandler(handler: any): boolean
	const isName = type(handler) == "string"
	const isFunction = type(handler) == "function"

	return isName or isFunction
end

--- Whether `value` was made by `state`.
function api.isState(value: any): boolean
	if type(value) ~= "table" then
		return false
	end

	return value.identifier == Identifier.state
end

--- Whether `value` was made by `tree`.
function api.isTree(value: any): boolean
	if type(value) ~= "table" then
		return false
	end

	return value.identifier == Identifier.tree
end

--- Whether `value` was made by `goTo`.
function api.isGoTo(value: any): boolean
	if type(value) ~= "table" then
		return false
	end

	return value.identifier == Identifier.goTo
end

--- Whether `duration` is seconds (0 or more) or `{ min, max }` with 0 <= min <= max.
function api.isValidDuration(duration: any): boolean
	if type(duration) == "number" then
		return duration >= 0
	end

	if type(duration) ~= "table" then
		return false
	end

	const min, max = duration[1], duration[2]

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
function api.state(definition: any, memory: any?): State
	if type(definition) ~= "table" then
		error("SuperState.state: a state is a table.", 3)
	end

	for field, expected in FIELDS do
		const value = definition[field]
		const isWrongType = value ~= nil and type(value) ~= expected

		if isWrongType then
			error(`SuperState.state: '{field}' must be a {expected}.`, 3)
		end
	end

	if definition.initial ~= nil and type(definition.initial) ~= "string" then
		error("SuperState.state: 'initial' must be a state's name.", 3)
	end

	if definition.duration ~= nil and not api.isValidDuration(definition.duration) then
		error("SuperState.state: 'duration' must be seconds (0 or more) or { min, max }.", 3)
	end

	if definition.onTimeUp ~= nil and not isHandler(definition.onTimeUp) then
		error("SuperState.state: 'onTimeUp' must be a state's name or a function.", 3)
	end

	if definition.identifier ~= nil or definition.memory ~= nil then
		error(
			"SuperState.state: 'identifier' and 'memory' are set by SuperState. Use withMemory for a state's memory.",
			3
		)
	end

	for event, handler in definition.on or {} do
		const isEventName = type(event) == "string"

		if not isEventName or not isHandler(handler) then
			error("SuperState.state: 'on' maps an event's name to a state's name or a function.", 3)
		end
	end

	for name, child in definition.states or {} do
		if type(name) ~= "string" or not api.isState(child) then
			error("SuperState.state: 'states' maps names to states made with state.", 3)
		end
	end

	const state = table.clone(definition)

	state.identifier = Identifier.state
	state.memory = memory

	return table.freeze(state) :: any
end

const function index(
	states: { [string]: State },
	parentPath: { string },
	stateOf: { [string]: State },
	pathOf: { [string]: { string } }
)
	for name, state in states do
		if stateOf[name] then
			error(`SuperState.tree: the state '{name}' is used twice. A name must be used once in the whole tree.`, 4)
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
		error(`SuperState.tree: the state '{name}' goes to '{handler}' on {source}, which is not in the tree.`, 4)
	end
end

-- The methods of a tree. Internal fields: `stateOf` maps each name to its state, `pathOf` to its names from the outermost down.
const TreeMethods = {}
TreeMethods.__index = TreeMethods

function TreeMethods.hasState(self: any, name: string): boolean
	return self.stateOf[name] ~= nil
end

function TreeMethods.getPath(self: any, name: string): { string }?
	return self.pathOf[name]
end

function TreeMethods.getParent(self: any, name: string): string?
	const path = self.pathOf[name]

	if not path then
		return nil
	end

	return if #path > 1 then path[#path - 1] else nil
end

function TreeMethods.isWithin(self: any, name: string, withinName: string): boolean
	const path = self.pathOf[name]

	if not path then
		return false
	end

	return table.find(path, withinName) ~= nil
end

table.freeze(TreeMethods)

--- A checked, indexed tree. Errors on a repeated name, a missing `initial` or a handler leading to an unknown state.
function api.tree(definition: any): Tree
	if type(definition) ~= "table" or type(definition.states) ~= "table" then
		error("SuperState.tree: a tree is { initial, states }.", 3)
	end

	for name, state in definition.states do
		if type(name) ~= "string" or not api.isState(state) then
			error("SuperState.tree: 'states' maps names to states made with state.", 3)
		end
	end

	const stateOf: { [string]: State } = {}
	const pathOf: { [string]: { string } } = {}

	index(definition.states, {}, stateOf, pathOf)

	if type(definition.initial) ~= "string" or not definition.states[definition.initial] then
		error("SuperState.tree: 'initial' must be one of the outermost states.", 3)
	end

	for name, state in stateOf do
		const children = state.states
		const hasValidInitial = children ~= nil and state.initial ~= nil and children[state.initial] ~= nil

		if children and not hasValidInitial then
			error(
				`SuperState.tree: the state '{name}' holds other states and needs an 'initial' that is one of them.`,
				3
			)
		end

		if state.initial and not children then
			error(`SuperState.tree: the state '{name}' has an 'initial' but holds no states.`, 3)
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
		},
		TreeMethods
	)

	return table.freeze(tree) :: any
end

--- Where a state leads. `data` reaches every state entered.
function api.goTo(target: any, data: any?): Types.GoTo<any>
	if type(target) ~= "string" then
		error("SuperState.goTo: the target is a state's name.", 3)
	end

	return table.freeze({
		identifier = Identifier.goTo,
		target = target,
		data = data,
	}) :: any
end

return table.freeze(api)
