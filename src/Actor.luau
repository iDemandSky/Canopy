-- Actors: machines that live on a Jecs entity, with a mailbox. Each world has one registry, made on first use, that holds the `Actor` component, the state tags made by `inState`, and the group that steps its actors.
const Core = require("./Machine/Core")
const Group = require("./Group")
const Jecs = require("@packages/jecs")
const Machine = require("./Machine")
const Types = require("./Types")

type Self = any

-- A message waiting in an actor's mailbox.
type Message = {
	event: any,
	data: any,
	options: Types.SendOptions?,
}

type Registry = {
	world: Jecs.World,
	Actor: Jecs.Entity<any>,
	-- The tag of each state name asked for with `inState`. Shared with every actor of the world, so entering a state reads one table.
	tagOf: { [string]: Jecs.Entity<nil> },
	actorOf: { [any]: Self },
	-- The entities Canopy made, deleted again when their actor stops.
	ownsEntity: { [any]: boolean },
	group: any,
	count: number,
}

const Methods = Core.Methods
const build = Core.build
const transition = Core.transition
const settle = Core.settle
const isValidBuffer = Core.isValidBuffer

--- The methods of every actor: a machine's, with `send`, `process` and `stop` changed. One flat table, so a method costs one lookup.
const ActorMethods: { [string]: any } = {}

for name, method in Methods do
	ActorMethods[name] = method
end

ActorMethods.__index = ActorMethods

-- The registry of each world, made on first use. Weak, so a world that is dropped is collected.
const registryOf: { [any]: Registry } = setmetatable({}, { __mode = "k" }) :: any

const function isWorld(value: any): boolean
	return type(value) == "table" and type(value.query) == "function" and type(value.add) == "function"
end

-- Stops the actor of an entity whose `Actor` component is removed or that is deleted, unless its own `stop` is doing it.
const function onRemoved(registry: Registry, entity: any, isDeleted: boolean?)
	const actor = registry.actorOf[entity]

	if not actor then
		return
	end

	-- A deleted entity is going away, so its states are left without touching it. A removed component leaves the entity, so its state tags are taken off.
	if isDeleted then
		actor.isDeleting = true
	end

	-- Let go of here, so `stop` leaves the component to the removal that is under way.
	registry.actorOf[entity] = nil
	registry.ownsEntity[entity] = nil
	registry.count -= 1
	actor:stop()
end

const function registryFor(world: Jecs.World): Registry
	const existing = registryOf[world]

	if existing then
		return existing
	end

	const registry: Registry = {
		world = world,
		Actor = world:component(),
		tagOf = {},
		actorOf = {},
		ownsEntity = {},
		group = Group.new(),
		count = 0,
	}

	world:set(registry.Actor, Jecs.Name, "Canopy.Actor")
	world:removed(registry.Actor, function(entity, _, isDeleted)
		onRemoved(registry, entity, isDeleted)
	end)

	registryOf[world] = registry

	return registry
end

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

		const group = self.group

		if group then
			group:schedule(self)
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

	Methods.stop(self)
	table.clear(self.mailbox)

	const registry: Registry = registryFor(self.world)
	const entity = self.entity

	if registry.actorOf[entity] ~= self then
		return
	end

	registry.actorOf[entity] = nil
	registry.count -= 1

	const ownsEntity = registry.ownsEntity[entity]

	registry.ownsEntity[entity] = nil

	-- Taken out of the world after `actorOf`, so the removal hook finds no actor and does not stop it again.
	if not registry.world:contains(entity) then
		return
	end

	if ownsEntity then
		registry.world:delete(entity)
	elseif registry.world:has(entity, registry.Actor) then
		registry.world:remove(entity, registry.Actor)
	end
end

const Actor = {}

--- A started actor: a machine on `entity` (a new entity by default) in `world`, with the `Actor` component set to it.
function Actor.new(
	world: Jecs.World,
	tree: Types.Tree<any, any, any, any, any>,
	context: any,
	options: Types.ActorOptions<any, any, any, any, any>?
): Types.Actor<any, any, any, any, any>
	if not isWorld(world) then
		error("Canopy.actor: 'world' must be a Jecs world.", 3)
	end

	-- Built first, so bad options error before an entity is made.
	const self: Self = build("actor", tree, context, options)
	const registry = registryFor(world)
	const given: any = options or {}
	local entity = given.entity
	local ownsEntity = false

	if entity == nil then
		entity = world:entity()
		ownsEntity = true
	elseif not world:contains(entity) then
		error("Canopy.actor: 'entity' must be an entity of the world.", 3)
	elseif registry.actorOf[entity] ~= nil then
		error("Canopy.actor: the entity has an actor already. Stop it first.", 3)
	end

	setmetatable(self, ActorMethods)
	self.mailbox = {}
	self.world = world
	self.entity = entity
	self.tagOf = registry.tagOf

	registry.actorOf[entity] = self
	registry.count += 1

	if ownsEntity then
		registry.ownsEntity[entity] = true
	end

	world:set(entity, registry.Actor, self)

	self.isBusy = true
	transition(self, tree.initial, nil, self.time)
	self.isBusy = false

	-- Stepped by its world's `step`. Added before `settle`, so the group reads its first end.
	registry.group:add(self)
	settle(self)

	return self
end

--- Whether `value` was made by `actor`.
function Actor.isActor(value: unknown): boolean
	return Machine.isMachine(value) and getmetatable(value :: any) == ActorMethods
end

--- The actors of `world`: its `Actor` component, a tag per state for queries, and the step that runs its actors.
function Actor.actors(world: Jecs.World): Types.Actors
	if not isWorld(world) then
		error("Canopy.actors: 'world' must be a Jecs world.", 2)
	end

	const registry = registryFor(world)
	const existing = (registry :: any).face

	if existing then
		return existing
	end

	const face: any = {}

	face.world = world
	face.Actor = registry.Actor

	function face.inState(_: any, name: string): Jecs.Entity<nil>
		if type(name) ~= "string" then
			error("Canopy: inState takes a state's name.", 2)
		end

		const known = registry.tagOf[name]

		if known then
			return known
		end

		const tag = world:entity()

		world:set(tag, Jecs.Name, `Canopy.inState({name})`)
		registry.tagOf[name] = tag

		-- The actors in that state already are tagged now; the others are as they enter it.
		for entity, actor in registry.actorOf do
			if table.find(actor.path, name) then
				world:add(entity, tag)
			end
		end

		return tag
	end

	function face.get(_: any, entity: any): Types.Actor<any, any, any, any, any>?
		return registry.actorOf[entity]
	end

	function face.send(_: any, entity: any, event: any, data: any?, options: Types.SendOptions?): boolean
		const actor = registry.actorOf[entity]

		if not actor then
			return false
		end

		actor:send(event, data, nil, options)

		return true
	end

	function face.step(_: any, now: number): number
		return registry.group:process(now)
	end

	function face.getSize(_: any): number
		return registry.count
	end

	table.freeze(face);
	(registry :: any).face = face

	return face :: any
end

Actor.Methods = ActorMethods

return table.freeze(Actor)
