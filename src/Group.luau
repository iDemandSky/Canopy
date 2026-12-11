const Identifier = require("./Identifier")
const Core = require("./Machine/Core")
const Machine = require("./Machine")
const Time = require("./Machine/Time")
const Types = require("./Types")

-- A machine as the group reads it: the fields the machine keeps for an idle `process`.
type Member = {
	nextEndsAt: number,
	isPolling: boolean,
	hasStopped: boolean,
	group: any,
	path: { string },
	tree: any,
	indexOf: { [string]: { [Member]: boolean } }?,
	process: (Member, number) -> boolean,
}

--- Machines processed together. Each call runs only the machines that poll with `onProcess` and those whose next duration has ended, found in a heap of end times, so a machine that is only waiting costs nothing.
const Group = {}
Group.__index = Group

type Fields = {
	identifier: Identifier.GroupIdentifier,
	count: number,
	-- The stamp of each member's latest heap entry. Older entries for it are skipped when they come up.
	stampOf: { [Member]: number },
	polling: { [Member]: boolean },
	-- The heap of end times, as three lists side by side, so an entry makes no table.
	heapAt: { number },
	heapMember: { Member },
	heapStamp: { number },
	nextStamp: number,
	-- Lists reused by `process`, so a call makes no tables.
	due: { Member },
	dueStamp: { number },
	pollingList: { Member },
	-- Whether `pause` holds every member, and the scale every member's own is multiplied by.
	holdsPause: boolean,
	timeScale: number,
	-- The members in each state name a query has asked for, shared with every member, which updates it as it enters and leaves states.
	indexOf: { [string]: { [Member]: boolean } },
}

type Self = typeof(setmetatable({}::Fields, Group))

const function swap(self: Self, a: number, b: number)
	self.heapAt[a], self.heapAt[b] = self.heapAt[b], self.heapAt[a]
	self.heapMember[a], self.heapMember[b] = self.heapMember[b], self.heapMember[a]
	self.heapStamp[a], self.heapStamp[b] = self.heapStamp[b], self.heapStamp[a]
end

const function siftUp(self: Self, index: number)
	local child = index

	while child > 1 do
		const parent = child // 2

		if self.heapAt[parent] <= self.heapAt[child] then
			break
		end

		swap(self, parent, child)
		child = parent
	end
end

const function siftDown(self: Self, index: number)
	const size = #self.heapAt
	local parent = index

	while true do
		const left = parent * 2
		const right = left + 1
		local smallest = parent

		if left <= size and self.heapAt[left] < self.heapAt[smallest] then
			smallest = left
		end

		if right <= size and self.heapAt[right] < self.heapAt[smallest] then
			smallest = right
		end

		if smallest == parent then
			break
		end

		swap(self, parent, smallest)
		parent = smallest
	end
end

const function push(self: Self, at: number, member: Member, stamp: number)
	table.insert(self.heapAt, at)
	table.insert(self.heapMember, member)
	table.insert(self.heapStamp, stamp)
	siftUp(self, #self.heapAt)
end

const function popTop(self: Self)
	const last = #self.heapAt

	swap(self, 1, last)
	table.remove(self.heapAt)
	table.remove(self.heapMember)
	table.remove(self.heapStamp)

	if last > 1 then
		siftDown(self, 1)
	end
end

-- Builds the heap again from the members' latest entries, once old entries make up most of it.
const function compact(self: Self)
	const heapAt, heapMember, heapStamp = self.heapAt, self.heapMember, self.heapStamp
	local kept = 0

	for index = 1, #heapAt do
		const member = heapMember[index]

		if self.stampOf[member] == heapStamp[index] then
			kept += 1
			heapAt[kept], heapMember[kept], heapStamp[kept] = heapAt[index], member, heapStamp[index]
		end
	end

	for index = #heapAt, kept + 1, -1 do
		heapAt[index], heapMember[index], heapStamp[index] = nil, nil, nil
	end

	for index = kept // 2, 1, -1 do
		siftDown(self, index)
	end
end

--- An empty group.
function Group.new(): Types.Group<any, any, any, any, any>
	const self: Self = setmetatable(
		{
			identifier = Identifier.group,
			count = 0,
			stampOf = {},
			polling = {},
			heapAt = {},
			heapMember = {},
			heapStamp = {},
			nextStamp = 0,
			due = {},
			dueStamp = {},
			pollingList = {},
			holdsPause = false,
			timeScale = 1,
			indexOf = {},
		} :: Fields,
		Group
	)

	-- `Types.Group` is the public face of these methods.
	return self :: any
end

--- Whether `value` was made by `group`.
function Group.isGroup(value: unknown): boolean
	if type(value) ~= "table" then
		return false
	end

	return (value :: any).identifier == Identifier.group
end

--- Puts `member` where its next `process` is due: in the polling set, in the heap at its next end, or nowhere while it only waits for an event. Called by the machine each time it reads its end again.
function Group.schedule(self: Self, member: Member)
	self.nextStamp += 1

	const stamp = self.nextStamp

	self.stampOf[member] = stamp

	if member.isPolling then
		self.polling[member] = true

		return
	end

	self.polling[member] = nil

	if member.nextEndsAt < math.huge then
		push(self, member.nextEndsAt, member, stamp)

		const isMostlyOld = #self.heapAt > self.count * 2 + 32

		if isMostlyOld then
			compact(self)
		end
	end
end

function Group.add(self: Self, machine: Types.Machine<any, any, any, any, any>)
	if not Machine.isMachine(machine) then
		error("Canopy: a group holds machines made with new or restore.", 2)
	end

	const member: Member = machine :: any

	if member.group == self or member.hasStopped then
		return
	end

	if member.group ~= nil then
		error("Canopy: the machine is in another group already. Remove it from that group first.", 2)
	end

	member.group = self
	member.indexOf = self.indexOf
	self.count += 1
	Group.schedule(self, member)

	for _, name in member.path do
		const index = self.indexOf[name]

		if index then
			index[member] = true
		end
	end

	-- A machine joins the group's pause and time scale at its own last process time.
	if self.holdsPause then
		Time.setGroupPause(member :: any, true, (member :: any).time)
	end

	if self.timeScale ~= 1 then
		Time.setGroupScale(member :: any, self.timeScale, (member :: any).time)
	end
end

function Group.remove(self: Self, machine: Types.Machine<any, any, any, any, any>)
	const member: Member = machine :: any

	if member.group ~= self then
		return
	end

	member.group = nil
	member.indexOf = nil
	self.count -= 1
	self.stampOf[member] = nil
	self.polling[member] = nil

	-- Called by `stop` before the machine leaves its states, so its path still says where it is indexed.
	for _, name in member.path do
		const index = self.indexOf[name]

		if index then
			index[member] = nil
		end
	end

	-- A machine leaves the group's pause and time scale behind. A stopped machine is left alone.
	Time.setGroupPause(member :: any, false, (member :: any).time)

	if self.timeScale ~= 1 then
		Time.setGroupScale(member :: any, 1, (member :: any).time)
	end
end

function Group.has(self: Self, machine: Types.Machine<any, any, any, any, any>): boolean
	const member: Member = machine :: any

	return member.group == self
end

function Group.getSize(self: Self): number
	return self.count
end

function Group.getMachines(self: Self): { Types.Machine<any, any, any, any, any> }
	const machines: { Types.Machine<any, any, any, any, any> } = table.create(self.count) :: any

	for member in self.stampOf do
		table.insert(machines, member :: any)
	end

	return machines
end

function Group.process(self: Self, now: number): number
	const pollingList, due, dueStamp = self.pollingList, self.due, self.dueStamp
	local moved = 0

	-- The members are listed before any runs, because a machine's functions may send to other members and change the sets.
	for member in self.polling do
		table.insert(pollingList, member)
	end

	while #self.heapAt > 0 and self.heapAt[1] <= now do
		const member, stamp = self.heapMember[1], self.heapStamp[1]
		const isLatest = self.stampOf[member] == stamp

		popTop(self)

		if isLatest then
			table.insert(due, member)
			table.insert(dueStamp, stamp)
		end
	end

	for _, member in pollingList do
		if member.group ~= self then
			continue
		end

		if member:process(now) then
			moved += 1
		end
	end

	for index, member in due do
		if member.group ~= self then
			continue
		end

		if member:process(now) then
			moved += 1
		end

		-- A machine that did not read its end again, such as one already busy, would have no entry left, so it is put back.
		const isUnscheduled = member.group == self and self.stampOf[member] == dueStamp[index]

		if isUnscheduled then
			Group.schedule(self, member)
		end
	end

	table.clear(pollingList)
	table.clear(due)
	table.clear(dueStamp)

	return moved
end

-- The members in the state `name`, indexed from the first time a query asks, then kept up to date by the members.
const function indexFor(self: Self, name: string): { [Member]: boolean }
	const known = self.indexOf[name]

	if known then
		return known
	end

	const index: { [Member]: boolean } = {}

	for member in self.stampOf do
		if table.find(member.path, name) then
			index[member] = true
		end
	end

	self.indexOf[name] = index

	return index
end

-- Whether the active path of `member` has `tag`, without the warning `hasTag` gives for a tag `setup` was not given.
const function hasTag(member: Member, tag: string): boolean
	const leaf = member.path[#member.path]

	if leaf == nil then
		return false
	end

	return member.tree.tagsOf[leaf][tag] == true
end

function Group.getMachinesIn(self: Self, name: string): { Types.Machine<any, any, any, any, any> }
	if type(name) ~= "string" then
		error("Canopy: getMachinesIn takes a state's name.", 2)
	end

	const found: { any } = {}

	for member in indexFor(self, name) do
		table.insert(found, member)
	end

	return found
end

function Group.countIn(self: Self, name: string): number
	if type(name) ~= "string" then
		error("Canopy: countIn takes a state's name.", 2)
	end

	local count = 0

	for _ in indexFor(self, name) do
		count += 1
	end

	return count
end

function Group.getMachinesWithTag(self: Self, tag: string): { Types.Machine<any, any, any, any, any> }
	if type(tag) ~= "string" then
		error("Canopy: getMachinesWithTag takes a tag.", 2)
	end

	const found: { any } = {}

	for member in self.stampOf do
		if hasTag(member, tag) then
			table.insert(found, member)
		end
	end

	return found
end

function Group.countWithTag(self: Self, tag: string): number
	if type(tag) ~= "string" then
		error("Canopy: countWithTag takes a tag.", 2)
	end

	local count = 0

	for member in self.stampOf do
		if hasTag(member, tag) then
			count += 1
		end
	end

	return count
end

function Group.pause(self: Self, at: number?)
	if self.holdsPause then
		return
	end

	self.holdsPause = true

	-- Listed first, because pausing a machine schedules it again in the group.
	for _, member in Group.getMachines(self) do
		const machine: any = member

		Time.setGroupPause(machine, true, at or machine.time)
	end
end

function Group.resume(self: Self, at: number?)
	if not self.holdsPause then
		return
	end

	self.holdsPause = false

	for _, member in Group.getMachines(self) do
		const machine: any = member

		Time.setGroupPause(machine, false, at or machine.time)
	end
end

function Group.isPaused(self: Self): boolean
	return self.holdsPause
end

function Group.setTimeScale(self: Self, scale: number, at: number?)
	if not Core.isValidScale(scale) then
		error("Canopy: the time scale must be more than 0.", 2)
	end

	self.timeScale = scale

	for _, member in Group.getMachines(self) do
		const machine: any = member

		Time.setGroupScale(machine, scale, at or machine.time)
	end
end

function Group.getTimeScale(self: Self): number
	return self.timeScale
end

return table.freeze(Group)
