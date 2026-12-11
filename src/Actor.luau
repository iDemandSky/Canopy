-- Actors: machines with an id and a mailbox, kept in one registry. The registry steps them together, finds them by id, and answers queries by state, tag and tree.
const Core = require("./Machine/Core")
const Group = require("./Group")
const Identifier = require("./Identifier")
const Machine = require("./Machine")
const Types = require("./Types")

type Self = any

-- A message waiting in an actor's mailbox.
type Message = { event: any, data: any, options: Types.SendOptions? }

const Methods = Core.Methods
const build = Core.build
const transition = Core.transition
const settle = Core.settle
const isValidBuffer = Core.isValidBuffer

--- The methods of every actor: a machine's, with `send`, `process` and `stop` changed, and `getId`. One flat table, so a method costs one lookup.
const ActorMethods: { [string]: any } = {}

for name, method in Methods do
	ActorMethods[name] = method
end

ActorMethods.__index = ActorMethods

-- The running actors by id.
const actorOf: { [number]: Self } = {}
-- The running actors in each state name a query has asked for. Shared with every actor, so entering a state reads one table, and only the names that are queried cost anything.
const indexOf: { [string]: { [Self]: boolean } } = {}
-- Steps the actors, paying only for those that poll, have mail, or whose next duration has ended.
const group = Group.new()
local lastId = 0
local count = 0

function ActorMethods.send(self: Self, event: any, data: any?, _: number?, options: Types.SendOptions?): boolean
	const keepFor = if options then options.buffer else nil

	if keepFor ~= nil and not isValidBuffer(keepFor) then
		error("Canopy: 'buffer' must be seconds, 0 or more.", 2)
	end

	if self.hasStopped then
		return false
	end

	const message: Message = {
		event = event,
		data = data,
		options = options,
	}

	table.insert(self.mailbox, message)

	-- Read by an idle `process` and by the group, so the next step picks the actor up.
	if not self.isPolling then
		self.isPolling = true

		const owner = self.group

		if owner then
			owner:schedule(self)
		end
	end

	-- Like a machine's `send` while it moves, the message waits, so it has not moved the actor yet.
	return false
end

function ActorMethods.process(self: Self, now: number): boolean
	if self.isBusy or self.hasStopped then
		return false
	end

	local hasMoved = Methods.process(self, now)
	const mailbox: { Message } = self.mailbox

	if #mailbox == 0 or self.hasStopped then
		return hasMoved
	end

	-- Messages sent while these are handled, by this actor or another, go to a fresh mailbox and wait for the next step.
	self.mailbox = {}

	for _, message in mailbox do
		if self.hasStopped then
			break
		end

		if Methods.send(self, message.event, message.data, now, message.options) then
			hasMoved = true
		end
	end

	-- Read `isPolling` again now that the mailbox is empty.
	self.isStale = true
	settle(self)

	return hasMoved
end

function ActorMethods.stop(self: Self)
	if self.hasStopped then
		return
	end

	-- Leaving its states takes it out of every state index.
	Methods.stop(self)
	table.clear(self.mailbox)

	if actorOf[self.id] == self then
		actorOf[self.id] = nil
		count -= 1
	end
end

function ActorMethods.getId(self: Self): number
	return self.id
end

const Actor = {}

--- A started actor with a new id, in the tree's `initial` state, stepped by `step`.
function Actor.new(
	tree: Types.Tree<any, any, any, any, any>,
	context: any,
	options: Types.MachineOptions<any, any, any, any, any>?
): Types.Actor<any, any, any, any, any>
	const self: Self = build("actor", tree, context, options)

	lastId += 1
	setmetatable(self :: any, ActorMethods)
	self.id = lastId
	self.mailbox = {}
	self.indexOf = indexOf

	actorOf[self.id] = self
	count += 1

	self.isBusy = true
	transition(self, tree.initial, nil, self.time)
	self.isBusy = false

	-- Added before `settle`, so the group reads its first end.
	group:add(self)
	settle(self)

	return self
end

--- Whether `value` was made by `actor`.
function Actor.isActor(value: unknown): boolean
	return Machine.isMachine(value) and getmetatable(value :: any) == ActorMethods
end

--- The running actor with `id`.
function Actor.get(id: number): Types.Actor<any, any, any, any, any>?
	return actorOf[id]
end

--- Puts a message in the mailbox of the actor with `id`. Returns whether there was one.
function Actor.send(id: number, event: any, data: any?, options: Types.SendOptions?): boolean
	const actor = actorOf[id]

	if not actor then
		return false
	end

	actor:send(event, data, nil, options)

	return true
end

--- Steps every actor that is due. Returns how many moved.
function Actor.step(now: number): number
	return group:process(now)
end

function Actor.getCount(): number
	return count
end

-- The actors in the state named `name`, indexed from the first time a query asks.
const function indexFor(name: string): { [Self]: boolean }
	const known = indexOf[name]

	if known then
		return known
	end

	const index = {}

	for _, actor in actorOf do
		if table.find(actor.path, name) then
			index[actor] = true
		end
	end

	indexOf[name] = index

	return index
end

-- What a query keeps: each condition is optional, and every one given must hold.
type QueryFields = {
	identifier: any,
	states: { string },
	tags: { string },
	tree: any?,
	filter: ((any) -> boolean)?,
}

const Query: { [string]: any } = {}
Query.__index = Query

const function copy(self: QueryFields): QueryFields
	return {
		identifier = Identifier.query,
		states = table.clone(self.states),
		tags = table.clone(self.tags),
		tree = self.tree,
		filter = self.filter,
	}
end

const function matches(self: QueryFields, actor: Self, from: number): boolean
	for index = from, #self.states do
		if not table.find(actor.path, self.states[index]) then
			return false
		end
	end

	if self.tree ~= nil and actor.tree ~= self.tree then
		return false
	end

	for _, tag in self.tags do
		if not actor:hasTag(tag) then
			return false
		end
	end

	const filter = self.filter

	return filter == nil or filter(actor)
end

-- The actors that match, lowest id first. Found before any is returned, so a caller may move or stop them while it reads the list.
const function collect(self: QueryFields): { Self }
	const found: { Self } = {}

	if #self.states > 0 then
		-- The first state's index narrows the search; the rest are checked on each actor.
		for actor in indexFor(self.states[1]) do
			if matches(self, actor, 2) then
				table.insert(found, actor)
			end
		end
	else
		for _, actor in actorOf do
			if matches(self, actor, 1) then
				table.insert(found, actor)
			end
		end
	end

	table.sort(
		found,
		function(a: Self, b: Self): boolean
			return a.id < b.id
		end
	)

	return found
end

function Query.getActors(self: QueryFields): { any }
	return collect(self)
end

function Query.count(self: QueryFields): number
	return #collect(self)
end

function Query.inState(self: QueryFields, name: string)
	if type(name) ~= "string" then
		error("Canopy: inState takes a state's name.", 2)
	end

	const result = copy(self)

	table.insert(result.states, name)

	return setmetatable(result, Query)
end

function Query.hasTag(self: QueryFields, tag: string)
	if type(tag) ~= "string" then
		error("Canopy: hasTag takes a tag.", 2)
	end

	const result = copy(self)

	table.insert(result.tags, tag)

	return setmetatable(result, Query)
end

function Query.ofTree(self: QueryFields, tree: any)
	const result = copy(self)

	result.tree = tree

	return setmetatable(result, Query)
end

function Query.where(self: QueryFields, filter: (any) -> boolean)
	if type(filter) ~= "function" then
		error("Canopy: where takes a function.", 2)
	end

	const result = copy(self)
	const previous = self.filter

	result.filter = if previous then function(actor)
			return previous(actor) and filter(actor)
		end
		else filter

	return setmetatable(result, Query)
end

-- `for id, actor in query do`, over the actors that match, lowest id first.
function Query.__iter(self: QueryFields)
	const found = collect(self)
	local index = 0

	return function(): (number?, any)
		index += 1

		const actor = found[index]

		if actor == nil then
			return nil, nil
		end

		return actor.id, actor
	end
end

table.freeze(Query)

--- A query over every running actor. Narrow it with `inState`, `hasTag`, `ofTree` and `where`; each returns a new query.
function Actor.query(): Types.ActorQuery
	const fields: QueryFields = {
		identifier = Identifier.query,
		states = {},
		tags = {},
		tree = nil,
		filter = nil,
	}

	return setmetatable(fields, Query) :: any
end

--- Whether `value` was made by `query`.
function Actor.isQuery(value: unknown): boolean
	return type(value) == "table" and (value :: any).identifier == Identifier.query
end

return table.freeze(Actor)
