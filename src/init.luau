const Actor = require("@self/Actor")
const Group = require("@self/Group")
const History = require("@self/History")
const Machine = require("@self/Machine")
const Parallel = require("@self/Parallel")
const Tree = require("@self/Tree")
const Types = require("@self/Types")
const Jecs = require("@packages/jecs")

export type Run<Name, Data, Memory> = Types.Run<Name, Data, Memory>
export type RunInfo<Name, Data> = Types.RunInfo<Name, Data>
export type GoTo<Name, Data> = Types.GoTo<Name, Data>
export type Stay = Types.Stay

export type Duration = Types.Duration
export type Handler<Context, Name, Data, Memory> = Types.Handler<Context, Name, Data, Memory>
export type StateDefinition<Context, Event, Name, Data, Memory, Record, Info = nil> = Types.StateDefinition<Context, Event, Name, Data, Memory, Record, Info>
export type State<Context, Event, Name, Data, Record = nil> = Types.State<Context, Event, Name, Data, Record>
export type TreeDefinition<Context, Event, Name, Data, Record = nil> = Types.TreeDefinition<Context, Event, Name, Data, Record>
export type Tree<Context, Event, Name, Data, Record = nil, Info = nil> = Types.Tree<Context, Event, Name, Data, Record, Info>
export type Hooks<Context, Event, Name, Data> = Types.Hooks<Context, Event, Name, Data>
export type HistoryEntry<Name, Record> = Types.HistoryEntry<Name, Record>
export type HistoryOptions<Name = string, Record = nil> = Types.HistoryOptions<Name, Record>
export type SnapshotRun<Name, Data> = Types.SnapshotRun<Name, Data>
export type Snapshot<Name, Data> = Types.Snapshot<Name, Data>
export type TraceEntry<Event, Name, Data> = Types.TraceEntry<Event, Name, Data>
export type History<Name, Record> = Types.History<Name, Record>
export type MachineOptions<Context, Event, Name, Data, Record = nil> = Types.MachineOptions<Context, Event, Name, Data, Record>
export type Machine<Context, Event, Name, Data, Record = nil, Info = nil> = Types.Machine<Context, Event, Name, Data, Record, Info>
export type MemoryBuilder<Context, Event, Name, Data, Memory, Record = nil, Info = nil> = Types.MemoryBuilder<Context, Event, Name, Data, Memory, Record, Info>
export type Setup<Context, Event, Name, Data, Record = nil, Info = nil> = Types.Setup<Context, Event, Name, Data, Record, Info>
export type Group<Context, Event, Name, Data, Record = nil, Info = nil> = Types.Group<Context, Event, Name, Data, Record, Info>
export type Parallel<Context, Event, Name, Data, Record = nil, Info = nil> = Types.Parallel<Context, Event, Name, Data, Record, Info>
export type SetupOptions<Event> = Types.SetupOptions<Event>
export type SendOptions = Types.SendOptions
export type ActorOptions<Context, Event, Name, Data, Record = nil> = Types.ActorOptions<Context, Event, Name, Data, Record>
export type Actor<Context, Event, Name, Data, Record = nil, Info = nil> = Types.Actor<Context, Event, Name, Data, Record, Info>
export type Actors = Types.Actors

--- The world of every actor made from a setup given no world.
const defaultWorld = Jecs.world()

-- The builders behind every `setup`, checking `on` keys against its `events` and `tags` against its tags when it was given them, and making actors in `world`. Their types come from `Setup`, filled in by the caller's type arguments.
const function makeBuilders(checks: Tree.Checks?, world: Jecs.World)
	const function withMemory(factory: Tree.MemoryFactory)
		if type(factory) ~= "function" then
			error("Canopy.withMemory: the memory factory must be a function.", 2)
		end

		return table.freeze({
			state = function(_: any, definition: Types.StateDefinition<any, any, any, any, any, any>)
				return Tree.state(definition, factory, checks)
			end,
		})
	end

	return table.freeze({
		state = function(definition: Types.StateDefinition<any, any, any, any, any, any>)
			return Tree.state(definition, nil, checks)
		end,
		withMemory = withMemory,
		tree = function(definition: Types.TreeDefinition<any, any, any, any, any>)
			return Tree.tree(definition, checks)
		end,
		goTo = function(target: string, data: any?)
			return Tree.goTo(target, data)
		end,
		stay = function()
			return Tree.STAY
		end,
		new = function(
			tree: Types.Tree<any, any, any, any, any>,
			context: any,
			options: Types.MachineOptions<any, any, any, any, any>?
		)
			return Machine.new(tree, context, options)
		end,
		restore = function(
			tree: Types.Tree<any, any, any, any, any>,
			context: any,
			snapshot: Types.Snapshot<any, any>,
			options: Types.MachineOptions<any, any, any, any, any>?
		)
			return Machine.restore(tree, context, snapshot, options)
		end,
		actor = function(
			tree: Types.Tree<any, any, any, any, any>,
			context: any,
			options: Types.ActorOptions<any, any, any, any, any>?
		)
			return Actor.new(world, tree, context, options)
		end,
		send = function(entity: any, event: any, data: any?, options: Types.SendOptions?)
			return Actor.actors(world):send(entity, event, data, options)
		end,
		group = function()
			return Group.new()
		end,
		parallel = function(
			regions: { [string]: Types.Tree<any, any, any, any, any> },
			context: any,
			options: Types.MachineOptions<any, any, any, any, any>?
		)
			return Parallel.new(regions, context, options)
		end,
		history = function(options: Types.HistoryOptions<any, any>?)
			return History.new(options)
		end,
	})
end

-- A list of names as a frozen set, or `nil` for no list. Errors when it is not a list of strings.
const function toSet(list: { any }?, field: string): { [string]: boolean }?
	if list == nil then
		return nil
	end

	if type(list) ~= "table" then
		error(`Canopy.setup: '{field}' must be a list of the {field}' names.`, 3)
	end

	const set: { [string]: boolean } = {}

	for _, name in list do
		if type(name) ~= "string" then
			error(`Canopy.setup: '{field}' must be a list of the {field}' names.`, 3)
		end

		set[name] = true
	end

	return table.freeze(set)
end

-- The builders of every setup given no events and no tags, shared.
const unchecked = makeBuilders(nil, defaultWorld)

--- The builders for one kind of machine. Give its types when calling it: `setup<<Context, Event, Name, Data, Record, Info>>()`, with `nil` for `Data` or `Record` when unused. `Info` may be left out when no state has `info`. Give `options.events` to have every `on` key checked when the state is built, and `options.tags` to have every tag checked.
const function setup<Context, Event, Name, Data, Record, Info>(options: SetupOptions<Event>?): Setup<Context, Event, Name, Data, Record, Info>
	if options == nil then
		return unchecked :: any
	end

	const unknownOptions: any = options
	const checks: Tree.Checks = {
		events = toSet(unknownOptions.events, "events"),
		tags = toSet(unknownOptions.tags, "tags"),
	}
	const hasChecks = checks.events ~= nil or checks.tags ~= nil
	const world = unknownOptions.world

	if world ~= nil and not (type(world) == "table" and type(world.query) == "function") then
		error("Canopy.setup: 'world' must be a Jecs world.", 2)
	end

	if not hasChecks and world == nil then
		return unchecked :: any
	end

	table.freeze(checks)

	-- Cast because the new solver reports `Checks` as not fitting `Checks?` here.
	return makeBuilders(if hasChecks then checks :: any else nil, world or defaultWorld) :: any
end

--- A hierarchical state machine. Build a tree once with `setup`, then make one machine per owner with its `new`.
return table.freeze({
	setup = setup,
	isState = Tree.isState,
	isTree = Tree.isTree,
	isGoTo = Tree.isGoTo,
	isStay = Tree.isStay,
	isMachine = Machine.isMachine,
	isHistory = History.isHistory,
	isGroup = Group.isGroup,
	isParallel = Parallel.isParallel,
	isActor = Actor.isActor,

	--- The Jecs world of actors made from a setup given no world.
	world = defaultWorld,
	--- The actors of `world` (`Canopy.world` by default): the `Actor` component, a tag per state for queries, and `step`.
	actors = function(world: Jecs.World?): Actors
		return Actor.actors(world or defaultWorld)
	end,

	isValidDuration = Tree.isValidDuration,
})
