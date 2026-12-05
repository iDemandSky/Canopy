const History = require("@self/History")
const Machine = require("@self/Machine")
const Tree = require("@self/Tree")
const Types = require("@self/Types")

export type Run<Memory> = Types.Run<Memory>
export type GoTo<Name> = Types.GoTo<Name>
export type Duration = Types.Duration
export type Handler<Context, Name, Memory> = Types.Handler<Context, Name, Memory>
export type StateDefinition<Context, Event, Name, Memory, Record = nil> = Types.StateDefinition<Context, Event, Name, Memory, Record>
export type State<Context, Event, Name, Record = nil> = Types.State<Context, Event, Name, Record>
export type TreeDefinition<Context, Event, Name, Record = nil> = Types.TreeDefinition<Context, Event, Name, Record>
export type Tree<Context, Event, Name, Record = nil> = Types.Tree<Context, Event, Name, Record>
export type Hooks<Context, Name> = Types.Hooks<Context, Name>
export type HistoryEntry<Name, Record> = Types.HistoryEntry<Name, Record>
export type HistoryOptions = Types.HistoryOptions
export type History<Name, Record> = Types.History<Name, Record>
export type MachineOptions<Context, Name, Record = nil> = Types.MachineOptions<Context, Name, Record>
export type Machine<Context, Event, Name, Record = nil> = Types.Machine<Context, Event, Name, Record>
export type MemoryBuilder<Context, Event, Name, Memory, Record = nil> = Types.MemoryBuilder<Context, Event, Name, Memory, Record>
export type Setup<Context, Event, Name, Record = nil> = Types.Setup<Context, Event, Name, Record>

const function withMemory(factory: any): any
	if type(factory) ~= "function" then
		error("SuperState.withMemory: the memory factory must be a function.", 2)
	end

	return table.freeze({
		state = function(_, definition: any)
			return Tree.state(definition, factory)
		end,
	})
end

const builders = table.freeze({
	state = function(definition: any)
		return Tree.state(definition)
	end,
	withMemory = withMemory,
	tree = function(definition: any)
		return Tree.tree(definition)
	end,
	goTo = function(target: any, data: any?)
		return Tree.goTo(target, data)
	end,
	new = function(tree: any, context: any, options: any?)
		return Machine.new(tree, context, options)
	end,
	history = function(options: any?)
		return History.new(options)
	end,
})

--- The builders for one kind of machine. Annotate the result with `Setup<Context, Event, Name, Record>` to type everything built with it.
const function setup(): Setup<any, any, any, any>
	return builders :: any
end

--- A hierarchical state machine. Build a tree once with `setup`, then make one machine per owner with its `new`.
return table.freeze({
	setup = setup,
	isState = Tree.isState,
	isTree = Tree.isTree,
	isGoTo = Tree.isGoTo,
	isMachine = Machine.isMachine,
	isHistory = History.isHistory,
	isValidDuration = Tree.isValidDuration,
})
