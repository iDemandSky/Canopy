const Buffer = require("@self/Buffer")
const Core = require("@self/Core")
const Fields = require("@self/Fields")
const Identifier = require("./Identifier")
const Queries = require("@self/Queries")
const Snapshot = require("@self/Snapshot")
const Time = require("@self/Time")
const Types = require("./Types")

type Self = Fields.Self

const build = Core.build
const transition = Core.transition
const exitLast = Core.exitLast
const settle = Core.settle

--- One machine, made from a shared tree. It reads no clock and writes nothing: the owner passes the time.
const Machine = {}

const methods = Core.Methods

--- A started machine in the tree's `initial` state and its initial children.
function Machine.new(
	tree: Types.Tree<any, any, any, any, any>,
	context: any,
	options: Types.MachineOptions<any, any, any, any, any>?
): Types.Machine<any, any, any, any, any>
	const self = build("new", tree, context, options)

	self.isBusy = true
	transition(self, tree.initial, nil, self.time)
	self.isBusy = false
	settle(self)

	-- `Types.Machine` is the public face of these methods.
	return self :: any
end

--- Whether `value` was made by `new`.
function Machine.isMachine(value: unknown): boolean
	if type(value) ~= "table" then
		return false
	end

	return (value :: any).identifier == Identifier.machine
end

function methods.stop(self: Self)
	if self.hasStopped then
		return
	end

	self.hasStopped = true
	self.isBusy = true

	const group = self.group

	if group then
		group:remove(self)
	end

	if self.queue then
		table.clear(self.queue)
	end

	self.buffer = nil

	while #self.path > 0 do
		exitLast(self, self.time)
	end
end

methods.describe = require("./Describe").describeMachine

--- A machine put back where `snapshot` was taken, without running `onStart`, `record` or hooks. Each state's memory is made again.
Machine.restore = Snapshot.restore

for _, part in {
	Buffer.methods,
	require("@self/Listeners").methods,
	Queries.methods,
	Snapshot.methods,
	Time.methods,
} do
	for name, method in part do
		methods[name] = method
	end
end

table.freeze(methods)

return table.freeze(Machine)
