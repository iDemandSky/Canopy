-- Taking a machine's state as plain data, and making a machine again from it.
const Core = require("./Core")
const Fields = require("./Fields")
const Time = require("./Time")
const Tree = require("../Tree")
const Types = require("../Types")

type Self = Fields.Self
type Run = Fields.Run
type State = Fields.State

const build = Core.build
const refresh = Core.refresh
const isValidScale = Core.isValidScale

const methods = {}

-- A copy of a name-keyed table, or `nil` for a missing or empty one, so a snapshot holds no empty tables.
const function copyOrNil<Value>(source: { [string]: Value }?): { [string]: Value }?
	if source == nil or next(source) == nil then
		return nil
	end

	return table.clone(source)
end

function methods.getSnapshot(self: Self): Types.Snapshot<any, any>
	const runs: { Types.SnapshotRun<any, any> } = table.create(#self.runs) :: any
	const time = self.time
	-- Only the owner's pause is kept. A machine only its group pauses is taken as if resumed at its last process time, so a restored machine is not paused and each state keeps the time it had left, as the group's time scale is left out too.
	const frozenAt = if self.isOwnerPaused then nil else self.pausedAt

	for index, run in self.runs do
		const nextCue = self.cueOf and self.cueOf[run]
		local endsAt = if run.endsAt < math.huge then run.endsAt else nil
		local cueAt = if nextCue then nextCue.at else nil

		if frozenAt then
			const point = math.max(frozenAt, run.startedAt)
			const isWaiting = endsAt ~= nil and not run.isTimeUp and endsAt > point

			if isWaiting then
				endsAt = (endsAt :: number) + time - point
			end

			if cueAt and cueAt > point then
				cueAt += time - point
			end
		end

		runs[index] = {
			name = run.name,
			data = run.data,
			startedAt = run.startedAt,
			endsAt = endsAt,
			isTimeUp = run.isTimeUp,
			cue = if nextCue then nextCue.index else nil,
			cueAt = cueAt,
		}
	end

	-- The machine's own scale, so a group's slow-down does not stay with a restored machine.
	const ownScale = Time.ownScaleOf(self)

	return {
		runs = runs,
		time = time,
		pausedAt = if frozenAt then nil else self.pausedAt,
		timeScale = if ownScale == 1 then nil else ownScale,
		cooldownEnds = copyOrNil(self.cooldownEndOf),
		remembered = copyOrNil(self.rememberedOf),
	}
end

-- Errors with `message` about a snapshot that cannot be restored, at the caller of `restore` (through `checkSnapshot`, `Machine.restore` and the builder).
const function refuseSnapshot(message: string): never
	error(`Canopy.restore: {message}`, 5)
end

-- Checks that `snapshot` describes a machine of `tree`, before anything is made from it.
const function checkSnapshot(tree: Tree.BuiltTree, snapshot: any)
	if type(snapshot) ~= "table" or type(snapshot.runs) ~= "table" then
		refuseSnapshot("the snapshot must be made by getSnapshot.")
	end

	const runs: { any } = snapshot.runs

	if #runs == 0 then
		refuseSnapshot("the snapshot has no states, which a stopped machine gives.")
	end

	if type(snapshot.time) ~= "number" then
		refuseSnapshot("the snapshot's 'time' must be a number.")
	end

	if snapshot.timeScale ~= nil and not isValidScale(snapshot.timeScale) then
		refuseSnapshot("the snapshot's 'timeScale' must be more than 0.")
	end

	for index, run in runs do
		if type(run) ~= "table" or type(run.name) ~= "string" then
			refuseSnapshot("each run of the snapshot needs a state's name.")
		end

		const isStartValid = type(run.startedAt) == "number"
		const isEndValid = run.endsAt == nil or type(run.endsAt) == "number"

		if not isStartValid or not isEndValid then
			refuseSnapshot(`the run of '{run.name}' needs a number 'startedAt' and 'endsAt'.`)
		end

		const path = tree.pathOf[run.name]
		const isAtDepth = path ~= nil and #path == index and path[index] == run.name
		const isUnderParent = index == 1 or (path ~= nil and path[index - 1] == runs[index - 1].name)

		if not isAtDepth or not isUnderParent then
			refuseSnapshot(`'{run.name}' is not where the snapshot puts it in the tree.`)
		end

		if run.cue ~= nil then
			const cues = tree.stateOf[run.name].cues
			const isIndex = type(run.cue) == "number" and cues ~= nil and cues[run.cue] ~= nil
			const isTime = type(run.cueAt) == "number"

			if not isIndex or not isTime then
				refuseSnapshot(`the run of '{run.name}' has a cue its state's timeline does not have.`)
			end
		end
	end

	const leaf = runs[#runs].name

	if tree.stateOf[leaf].initial then
		refuseSnapshot(`the snapshot ends at '{leaf}', which holds other states.`)
	end

	for name in snapshot.cooldownEnds or {} do
		if not tree.stateOf[name] then
			refuseSnapshot(`the snapshot has a cooldown for '{name}', which is not in the tree.`)
		end
	end

	for name, child in snapshot.remembered or {} do
		const childPath = tree.pathOf[child]
		const parentName = if childPath then childPath[#childPath - 1] else nil

		if parentName ~= name then
			refuseSnapshot(`the snapshot remembers '{child}' for '{name}', which the tree does not hold.`)
		end
	end
end

--- A machine put back where `snapshot` was taken, without running `onStart`, `record` or hooks. Each state's memory is made again.
const function restore(
	tree: Types.Tree<any, any, any, any, any>,
	context: any,
	snapshot: Types.Snapshot<any, any>,
	options: Types.MachineOptions<any, any, any, any, any>?
): Types.Machine<any, any, any, any, any>
	const self = build("restore", tree, context, options)
	const given: any = snapshot

	checkSnapshot(self.tree, given)

	self.time = given.time
	self.pausedAt = given.pausedAt
	-- A machine restored paused was paused by its owner, as far as it knows, so its own `resume` runs it again.
	self.isOwnerPaused = if given.pausedAt ~= nil then true else nil
	self.timeScale = if given.timeScale == 1 then nil else given.timeScale
	self.cooldownEndOf = if given.cooldownEnds then table.clone(given.cooldownEnds) else nil
	self.rememberedOf = if given.remembered then table.clone(given.remembered) else nil

	for _, saved in given.runs do
		const state: State = self.tree.stateOf[saved.name]
		const run: Run = {
			name = saved.name,
			data = saved.data,
			memory = if state.memory then state.memory(context, saved.data) else nil,
			startedAt = saved.startedAt,
			endsAt = saved.endsAt or math.huge,
			isTimeUp = saved.isTimeUp == true,
		}

		table.insert(self.path, saved.name)
		table.insert(self.runs, run)

		if saved.cue then
			const cueOf = self.cueOf or {}

			self.cueOf = cueOf
			cueOf[run] = {
				index = saved.cue,
				at = saved.cueAt,
			}
		end
	end

	refresh(self)

	-- `Types.Machine` is the public face of these methods.
	return self :: any
end

return table.freeze({
	methods = table.freeze(methods),
	restore = restore,
})
