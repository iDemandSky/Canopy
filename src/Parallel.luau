const Describe = require("./Describe")
const Identifier = require("./Identifier")
const Machine = require("./Machine")
const Tree = require("./Tree")
const Types = require("./Types")

type AnyMachine = Types.Machine<any, any, any, any, any>

--- Machines that run side by side on one context, one per region, such as movement and combat. Events, time and pauses reach every region; a move or a question about a state goes to the region that holds it.
const Parallel = {}
Parallel.__index = Parallel

type Fields = {
	identifier: Identifier.ParallelIdentifier,
	context: any,
	-- The region names, sorted, so every call reaches the regions in the same order.
	names: { string },
	machineOf: { [string]: AnyMachine },
	-- The region whose tree holds each state's name.
	regionOf: { [string]: AnyMachine },
}

type Self = typeof(setmetatable({}::Fields, Parallel))

--- One machine per region of `regions`, all on `context`, each made with `options`.
function Parallel.new(
	regions: { [string]: Types.Tree<any, any, any, any, any> },
	context: any,
	options: Types.MachineOptions<any, any, any, any, any>?
): Types.Parallel<any, any, any, any, any>
	if type(regions) ~= "table" or next(regions) == nil then
		error("Canopy.parallel: 'regions' maps names to trees made with tree.", 2)
	end

	const names: { string } = {}

	for name, tree in regions do
		if type(name) ~= "string" or not Tree.isTree(tree) then
			error("Canopy.parallel: 'regions' maps names to trees made with tree.", 2)
		end

		table.insert(names, name)
	end

	table.sort(names)

	const machineOf: { [string]: AnyMachine } = {}
	const regionOf: { [string]: AnyMachine } = {}
	const regionNameOf: { [string]: string } = {}

	for _, name in names do
		const tree: Tree.BuiltTree = regions[name] :: any

		for stateName in tree.stateOf do
			const other = regionNameOf[stateName]

			if other then
				error(
					`Canopy.parallel: the state '{stateName}' is in the regions '{other}' and '{name}'. A name must be used once across the regions.`,
					2
				)
			end

			regionNameOf[stateName] = name
		end
	end

	for _, name in names do
		const machine = Machine.new(regions[name], context, options)
		const tree: Tree.BuiltTree = regions[name] :: any

		machineOf[name] = machine

		for stateName in tree.stateOf do
			regionOf[stateName] = machine
		end
	end

	const self: Self = setmetatable(
		{
			identifier = Identifier.parallel,
			context = context,
			names = table.freeze(names),
			machineOf = table.freeze(machineOf),
			regionOf = table.freeze(regionOf),
		},
		Parallel
	)

	-- `Types.Parallel` is the public face of these methods.
	return self :: any
end

--- Whether `value` was made by `parallel`.
function Parallel.isParallel(value: unknown): boolean
	if type(value) ~= "table" then
		return false
	end

	return (value :: any).identifier == Identifier.parallel
end

function Parallel.process(self: Self, now: number): boolean
	local hasMoved = false

	for _, name in self.names do
		if self.machineOf[name]:process(now) then
			hasMoved = true
		end
	end

	return hasMoved
end

function Parallel.send(self: Self, event: any, data: any?, at: number?, options: Types.SendOptions?): boolean
	local hasMoved = false

	for _, name in self.names do
		if self.machineOf[name]:send(event, data, at, options) then
			hasMoved = true
		end
	end

	return hasMoved
end

function Parallel.goTo(self: Self, target: any, data: any?, at: number?): boolean
	const machine = self.regionOf[target]

	if not machine then
		-- The first region warns that no tree has `target`.
		return self.machineOf[self.names[1]]:goTo(target, data, at)
	end

	return machine:goTo(target, data, at)
end

function Parallel.canSend(self: Self, event: any, data: any?, at: number?): boolean
	for _, name in self.names do
		if self.machineOf[name]:canSend(event, data, at) then
			return true
		end
	end

	return false
end

function Parallel.isIn(self: Self, stateName: any): boolean
	const machine = self.regionOf[stateName]

	return machine ~= nil and machine:isIn(stateName)
end

function Parallel.hasTag(self: Self, tag: string): boolean
	for _, name in self.names do
		if self.machineOf[name]:hasTag(tag) then
			return true
		end
	end

	return false
end

function Parallel.getTags(self: Self): { string }
	const seen: { [string]: boolean } = {}
	const tags: { string } = {}

	for _, name in self.names do
		for _, tag in self.machineOf[name]:getTags() do
			if not seen[tag] then
				seen[tag] = true
				table.insert(tags, tag)
			end
		end
	end

	table.sort(tags)

	return tags
end

function Parallel.pause(self: Self, at: number?)
	for _, name in self.names do
		self.machineOf[name]:pause(at)
	end
end

function Parallel.resume(self: Self, at: number?)
	for _, name in self.names do
		self.machineOf[name]:resume(at)
	end
end

function Parallel.setTimeScale(self: Self, scale: number, at: number?)
	for _, name in self.names do
		self.machineOf[name]:setTimeScale(scale, at)
	end
end

function Parallel.stop(self: Self)
	for _, name in self.names do
		self.machineOf[name]:stop()
	end
end

-- Whether every region has stopped.
function Parallel.isStopped(self: Self): boolean
	for _, name in self.names do
		if not self.machineOf[name]:isStopped() then
			return false
		end
	end

	return true
end

function Parallel.getRegion(self: Self, regionName: string): AnyMachine?
	return self.machineOf[regionName]
end

function Parallel.getRegionNames(self: Self): { string }
	return table.clone(self.names)
end

function Parallel.getSnapshot(self: Self): { [string]: Types.Snapshot<any, any> }
	const snapshots: { [string]: Types.Snapshot<any, any> } = {}

	for _, name in self.names do
		snapshots[name] = self.machineOf[name]:getSnapshot()
	end

	return snapshots
end

function Parallel.describe(self: Self, now: number?): string
	return Describe.describeRegions(self.machineOf, self.names, now)
end

function Parallel.getContext(self: Self): any
	return self.context
end

-- Listens to the hook `name` on every region, and returns one function that disconnects them all.
const function listenAll(self: Self, name: string, listener: any): () -> ()
	if type(listener) ~= "function" then
		error(`Canopy: {name} takes a function.`, 3)
	end

	const disconnects: { () -> () } = {}

	for _, regionName in self.names do
		const machine: any = self.machineOf[regionName]

		const disconnect: () -> () = machine[name](machine, listener)

		table.insert(disconnects, disconnect)
	end

	return function()
		for _, disconnect in disconnects do
			disconnect()
		end
	end
end

function Parallel.onEnter(self: Self, listener: any): () -> ()
	return listenAll(self, "onEnter", listener)
end

function Parallel.onExit(self: Self, listener: any): () -> ()
	return listenAll(self, "onExit", listener)
end

function Parallel.onChanged(self: Self, listener: any): () -> ()
	return listenAll(self, "onChanged", listener)
end

function Parallel.onEvent(self: Self, listener: any): () -> ()
	return listenAll(self, "onEvent", listener)
end

return table.freeze(Parallel)
