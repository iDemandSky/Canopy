--!strict

const Lest = require("@Lest")
local describe, it, expect = Lest.describe, Lest.it, Lest.expect

const Canopy = require("../src")
const Jecs = require("@packages/jecs")

-- The specs try untyped and hand-written values on purpose, so their setup is typed loosely.
type Context = { log: { string }, peer: any? }

-- A guard that idles, fights when it spots someone, and swings for one second inside the fight.
const function guardTree(S: any)
	return S.tree({
		initial = "idle",
		states = {
			idle = S.state({
				on = {
					spotted = "fighting",
				},
			}),
			fighting = S.state({
				initial = "attacking",
				on = {
					lost = "idle",
				},
				states = {
					attacking = S.state({
						duration = 1,
						onTimeUp = "recovering",
						onStart = function(context: Context)
							table.insert(context.log, "attack")
						end,
					}),
					recovering = S.state({
						on = {
							ready = "attacking",
						},
					}),
				},
			}),
		},
	})
end

const function count(query: any): number
	local total = 0

	for _ in query do
		total += 1
	end

	return total
end

describe(
	"actor",
	function()
		it(
			"is a machine on a new entity of the setup's world, held by the Actor component",
			function()
				const world = Jecs.world()
				const S = Canopy.setup<<any, string, string, any, any>>({ world = world })
				const actors = Canopy.actors(world)
				const actor = S.actor(guardTree(S), { log = {} })

				expect(Canopy.isActor(actor)).toBe(true)
				expect(Canopy.isMachine(actor)).toBe(true)
				expect(Canopy.isActor(S.new(guardTree(S), { log = {} }))).toBe(false)
				expect(actor.world).toBe(world)
				expect(world:contains(actor.entity)).toBe(true)
				expect(world:get(actor.entity, actors.Actor)).toBe(actor)
				expect(actors:get(actor.entity)).toBe(actor)
				expect(actors:getSize()).toBe(1)
				expect(actor:isIn("idle")).toBe(true)
			end
		)

		it(
			"uses Canopy.world when the setup has no world",
			function()
				const S = Canopy.setup<<any, string, string, any, any>>()
				const actor = S.actor(guardTree(S), { log = {} })

				expect(actor.world).toBe(Canopy.world)
				expect(Canopy.actors():get(actor.entity)).toBe(actor)
				actor:stop()
			end
		)

		it(
			"can live on an entity the caller made",
			function()
				const world = Jecs.world()
				const S = Canopy.setup<<any, string, string, any, any>>({ world = world })
				const Health = world:component()
				const entity = world:entity()

				world:set(entity, Health, 100)

				const actor = S.actor(guardTree(S), { log = {} }, { entity = entity })

				expect(actor.entity).toBe(entity)
				expect(
					function()
						S.actor(guardTree(S), { log = {} }, { entity = entity })
					end
				).toThrow("has an actor already")

				-- Stopping leaves the caller's entity, without the actor.
				actor:stop()
				expect(world:contains(entity)).toBe(true)
				expect(world:get(entity, Health)).toBe(100)
				expect(world:has(entity, Canopy.actors(world).Actor)).toBe(false)
			end
		)

		it(
			"checks its world and entity",
			function()
				const world = Jecs.world()
				const S = Canopy.setup<<any, string, string, any, any>>({ world = world })
				const dead = world:entity()

				world:delete(dead)

				expect(
					function()
						S.actor(guardTree(S), { log = {} }, { entity = dead })
					end
				).toThrow("'entity' must be an entity of the world")
				expect(
					function()
						Canopy.setup<<any, string, string, any, any>>({ world = {} :: any })
					end
				).toThrow("'world' must be a Jecs world")
				expect(
					function()
						Canopy.actors({} :: any)
					end
				).toThrow("'world' must be a Jecs world")
			end
		)
	end
)

describe(
	"mailbox",
	function()
		it(
			"handles messages on the next step, not when they are sent",
			function()
				const world = Jecs.world()
				const S = Canopy.setup<<any, string, string, any, any>>({ world = world })
				const actors = Canopy.actors(world)
				const actor = S.actor(guardTree(S), { log = {} })

				expect(actor:send("spotted")).toBe(false)
				expect(actor:isIn("idle")).toBe(true)
				expect(actors:step(0)).toBe(1)
				expect(actor:isIn("attacking")).toBe(true)
			end
		)

		it(
			"is reached by entity with S.send and actors:send",
			function()
				const world = Jecs.world()
				const S = Canopy.setup<<any, string, string, any, any>>({ world = world })
				const actors = Canopy.actors(world)
				const actor = S.actor(guardTree(S), { log = {} })

				expect(S.send(actor.entity, "spotted")).toBe(true)
				actors:step(0)
				expect(actor:isIn("attacking")).toBe(true)

				expect(actors:send(actor.entity, "lost")).toBe(true)
				actor:process(0)
				expect(actor:isIn("idle")).toBe(true)

				expect(S.send(world:entity(), "spotted")).toBe(false)
			end
		)

		it(
			"keeps the order the messages were sent in",
			function()
				const world = Jecs.world()
				const S = Canopy.setup<<any, string, string, any, any>>({ world = world })
				const actor = S.actor(guardTree(S), { log = {} })

				actor:send("spotted")
				actor:send("lost")
				actor:process(0)
				expect(actor:isIn("idle")).toBe(true)
			end
		)

		it(
			"runs time-ups before the messages of the same step",
			function()
				const world = Jecs.world()
				const S = Canopy.setup<<any, string, string, any, any>>({ world = world })
				const context = { log = {} }
				const actor = S.actor(guardTree(S), context)

				actor:send("spotted")
				Canopy.actors(world):step(0)
				expect(actor:isIn("attacking")).toBe(true)

				-- At 1 the swing ends, then `ready` starts the next one.
				actor:send("ready")
				Canopy.actors(world):step(1)
				expect(actor:isIn("attacking")).toBe(true)
				expect(#context.log).toBe(2)
			end
		)

		it(
			"lets actors message each other without running inside each other",
			function()
				const world = Jecs.world()
				const S = Canopy.setup<<any, string, string, any, any>>({ world = world })
				const order: { string } = {}

				const tree = S.tree({
					initial = "waiting",
					states = {
						waiting = S.state({
							on = {
								ping = function(context: any)
									table.insert(order, context.name)
									S.send(context.peer, "ping")

									return S.goTo("done")
								end,
							},
						}),
						done = S.state({}),
					},
				})

				const a = S.actor(tree, { name = "a" })
				const b = S.actor(tree, { name = "b" })

				a:getContext().peer = b.entity
				b:getContext().peer = a.entity

				a:send("ping")
				Canopy.actors(world):step(0)

				-- `a` handled its message and sent `b` one, which waits for the next step.
				expect(order).toEqual({ "a" })
				expect(b:isIn("waiting")).toBe(true)

				Canopy.actors(world):step(0)
				expect(order).toEqual({ "a", "b" })
				expect(b:isIn("done")).toBe(true)

				-- `b`'s reply reaches `a` in `done`, which has no handler, and is dropped.
				Canopy.actors(world):step(0)
				expect(order).toEqual({ "a", "b" })
			end
		)

		it(
			"passes buffer options through to delivery",
			function()
				const world = Jecs.world()
				const S = Canopy.setup<<any, string, string, any, any>>({ world = world })
				const actor = S.actor(guardTree(S), { log = {} })

				actor:send("ready", nil, nil, { buffer = 5 })
				actor:process(0)
				expect(actor:isBuffered("ready")).toBe(true)
				expect(
					function()
						actor:send("ready", nil, nil, { buffer = -1 })
					end
				).toThrow("'buffer' must be seconds")
			end
		)

		it(
			"costs a step nothing while it is empty and the actor only waits",
			function()
				const world = Jecs.world()
				const S = Canopy.setup<<any, string, string, any, any>>({ world = world })
				const actors = Canopy.actors(world)
				const actor = S.actor(guardTree(S), { log = {} })

				expect(actors:step(0)).toBe(0)
				actor:send("spotted")
				expect(actors:step(0.5)).toBe(1)
				expect(actors:step(1.4)).toBe(0)
				expect(actors:step(1.5)).toBe(1)
				expect(actor:isIn("recovering")).toBe(true)
			end
		)
	end
)

describe(
	"queries",
	function()
		it(
			"finds the actors in a state with inState, nested states included",
			function()
				const world = Jecs.world()
				const S = Canopy.setup<<any, string, string, any, any>>({ world = world })
				const actors = Canopy.actors(world)
				const tree = guardTree(S)
				const first = S.actor(tree, { log = {} })
				const second = S.actor(tree, { log = {} })

				-- The tag is made on first use and given to the actors already in the state.
				const idle = actors:inState("idle")

				expect(actors:inState("idle")).toBe(idle)
				expect(count(world:query(actors.Actor):with(idle))).toBe(2)

				const attacking = actors:inState("attacking")
				const fighting = actors:inState("fighting")

				first:send("spotted")
				actors:step(0)

				expect(count(world:query(actors.Actor):with(idle))).toBe(1)
				expect(count(world:query(actors.Actor):with(fighting))).toBe(1)
				expect(count(world:query(actors.Actor):with(attacking))).toBe(1)

				for entity, actor in world:query(actors.Actor):with(attacking) do
					expect(entity).toBe(first.entity)
					expect(actor).toBe(first)
				end

				actors:step(1)
				expect(count(world:query(actors.Actor):with(attacking))).toBe(0)
				expect(count(world:query(actors.Actor):with(fighting))).toBe(1)

				second:stop()
				expect(count(world:query(actors.Actor))).toBe(1)
			end
		)

		it(
			"keeps tags in step with goTo and with the caller's own components",
			function()
				const world = Jecs.world()
				const S = Canopy.setup<<any, string, string, any, any>>({ world = world })
				const actors = Canopy.actors(world)
				const Boss = world:component()
				const boss = world:entity()

				world:set(boss, Boss, true)

				const bossActor = S.actor(guardTree(S), { log = {} }, { entity = boss })
				const grunt = S.actor(guardTree(S), { log = {} })
				const fighting = actors:inState("fighting")

				bossActor:goTo("fighting")
				grunt:goTo("fighting")
				expect(count(world:query(actors.Actor):with(fighting, Boss))).toBe(1)

				bossActor:stop()
				expect(world:has(boss, fighting)).toBe(false)
				expect(world:has(boss, Boss)).toBe(true)
			end
		)
	end
)

describe(
	"actor lifetime",
	function()
		it(
			"deletes the entity it made when it stops",
			function()
				const world = Jecs.world()
				const S = Canopy.setup<<any, string, string, any, any>>({ world = world })
				const actors = Canopy.actors(world)
				const actor = S.actor(guardTree(S), { log = {} })
				const entity = actor.entity

				actor:send("spotted")
				actor:stop()
				expect(actor:isStopped()).toBe(true)
				expect(world:contains(entity)).toBe(false)
				expect(actors:get(entity)).toBe(nil)
				expect(actors:getSize()).toBe(0)
				expect(actor:send("spotted")).toBe(false)
				expect(S.send(entity, "spotted")).toBe(false)
			end
		)

		it(
			"stops when its entity is deleted",
			function()
				const world = Jecs.world()
				const S = Canopy.setup<<any, string, string, any, any>>({ world = world })
				const actors = Canopy.actors(world)
				const left: { string } = {}
				const actor = S.actor(
					guardTree(S),
					{ log = {} },
					{
						hooks = {
							onExit = function(_, name)
								table.insert(left, name)
							end,
						},
					}
				)

				actors:inState("idle")
				world:delete(actor.entity)
				expect(actor:isStopped()).toBe(true)
				expect(left).toEqual({ "idle" })
				expect(actors:getSize()).toBe(0)
				expect(actors:step(10)).toBe(0)
			end
		)

		it(
			"stops when its Actor component is removed, and takes its state tags off",
			function()
				const world = Jecs.world()
				const S = Canopy.setup<<any, string, string, any, any>>({ world = world })
				const actors = Canopy.actors(world)
				const entity = world:entity()
				const actor = S.actor(guardTree(S), { log = {} }, { entity = entity })
				const idle = actors:inState("idle")

				expect(world:has(entity, idle)).toBe(true)
				world:remove(entity, actors.Actor)
				expect(actor:isStopped()).toBe(true)
				expect(world:contains(entity)).toBe(true)
				expect(world:has(entity, idle)).toBe(false)
				expect(world:has(entity, actors.Actor)).toBe(false)
				expect(actors:getSize()).toBe(0)

				-- The entity is free for a new actor.
				const again = S.actor(guardTree(S), { log = {} }, { entity = entity })

				expect(world:has(entity, idle)).toBe(true)
				expect(actors:get(entity)).toBe(again)
			end
		)
	end
)
