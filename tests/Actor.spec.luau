--!strict

const Lest = require("@Lest")
local describe, it, expect = Lest.describe, Lest.it, Lest.expect

const Canopy = require("../src")

-- The specs try untyped and hand-written values on purpose, so their setup is typed loosely.
const S = Canopy.setup<<any, string, string, any, any>>()

-- A guard that idles, fights when it spots someone, and swings for one second inside the fight.
const function guardTree()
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
				tags = { "hostile" },
				on = {
					lost = "idle",
				},
				states = {
					attacking = S.state({
						duration = 1,
						onTimeUp = "recovering",
						onStart = function(context: any)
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

-- The registry is shared by every spec, so each one stops the actors it made.
const made: { any } = {}

const function spawn(tree: any?, context: any?, options: any?): any
	const actor = S.actor(tree or guardTree(), context or { log = {} }, options)

	table.insert(made, actor)

	return actor
end

const function cleanUp()
	for _, actor in made do
		actor:stop()
	end

	table.clear(made)
end

describe(
	"actor",
	function()
		it(
			"is a machine with a new id, found by its id",
			function()
				const first = spawn()
				const second = spawn()

				expect(Canopy.isActor(first)).toBe(true)
				expect(Canopy.isMachine(first)).toBe(true)
				expect(Canopy.isActor(S.new(guardTree(), { log = {} }))).toBe(false)
				expect(second:getId() > first:getId()).toBe(true)
				expect(Canopy.getActor(first:getId())).toBe(first)
				expect(Canopy.getActorCount()).toBe(2)
				expect(first:isIn("idle")).toBe(true)
				cleanUp()
			end
		)

		it(
			"leaves the registry when it stops, and its id is not reused",
			function()
				const actor = spawn()
				const id = actor:getId()

				actor:send("spotted")
				actor:stop()
				expect(actor:isStopped()).toBe(true)
				expect(Canopy.getActor(id)).toBe(nil)
				expect(Canopy.getActorCount()).toBe(0)
				expect(actor:send("spotted")).toBe(false)
				expect(S.send(id, "spotted")).toBe(false)
				expect(spawn():getId() > id).toBe(true)
				expect(Canopy.step(10)).toBe(0)
				cleanUp()
			end
		)

		it(
			"takes the options of a machine",
			function()
				expect(
					function()
						S.actor(guardTree(), {}, { maxMoves = 0 })
					end
				).toThrow("Canopy.actor: 'maxMoves' must be 1 or more.")
				expect(Canopy.getActorCount()).toBe(0)

				const actor = spawn(nil, nil, { at = 5 })

				actor:send("spotted")
				Canopy.step(5.5)
				expect(actor:getRun("attacking").startedAt).toBe(5.5)
				cleanUp()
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
				const actor = spawn()

				expect(actor:send("spotted")).toBe(false)
				expect(actor:isIn("idle")).toBe(true)
				expect(Canopy.step(0)).toBe(1)
				expect(actor:isIn("attacking")).toBe(true)
				cleanUp()
			end
		)

		it(
			"is reached by id with S.send and Canopy.send",
			function()
				const actor = spawn()

				expect(S.send(actor:getId(), "spotted")).toBe(true)
				Canopy.step(0)
				expect(actor:isIn("attacking")).toBe(true)

				expect(Canopy.send(actor:getId(), "lost")).toBe(true)
				actor:process(0)
				expect(actor:isIn("idle")).toBe(true)

				expect(S.send(-1, "spotted")).toBe(false)
				cleanUp()
			end
		)

		it(
			"keeps the order the messages were sent in",
			function()
				const actor = spawn()

				actor:send("spotted")
				actor:send("lost")
				actor:process(0)
				expect(actor:isIn("idle")).toBe(true)
				cleanUp()
			end
		)

		it(
			"runs time-ups before the messages of the same step",
			function()
				const context = { log = {} }
				const actor = spawn(nil, context)

				actor:send("spotted")
				Canopy.step(0)
				expect(actor:isIn("attacking")).toBe(true)

				-- At 1 the swing ends, then `ready` starts the next one.
				actor:send("ready")
				Canopy.step(1)
				expect(actor:isIn("attacking")).toBe(true)
				expect(#context.log).toBe(2)
				cleanUp()
			end
		)

		it(
			"lets actors message each other without running inside each other",
			function()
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

				const a = spawn(tree, { name = "a" })
				const b = spawn(tree, { name = "b" })

				a:getContext().peer = b:getId()
				b:getContext().peer = a:getId()

				a:send("ping")
				Canopy.step(0)

				-- `a` handled its message and sent `b` one, which waits for the next step.
				expect(order).toEqual({ "a" })
				expect(b:isIn("waiting")).toBe(true)

				Canopy.step(0)
				expect(order).toEqual({ "a", "b" })
				expect(b:isIn("done")).toBe(true)

				-- `b`'s reply reaches `a` in `done`, which has no handler, and is dropped.
				Canopy.step(0)
				expect(order).toEqual({ "a", "b" })
				cleanUp()
			end
		)

		it(
			"passes buffer options through to delivery",
			function()
				const actor = spawn()

				actor:send("ready", nil, nil, { buffer = 5 })
				actor:process(0)
				expect(actor:isBuffered("ready")).toBe(true)
				expect(
					function()
						actor:send("ready", nil, nil, { buffer = -1 })
					end
				).toThrow("'buffer' must be seconds")
				cleanUp()
			end
		)

		it(
			"costs a step nothing while it is empty and the actor only waits",
			function()
				const actor = spawn()

				expect(Canopy.step(0)).toBe(0)
				actor:send("spotted")
				expect(Canopy.step(0.5)).toBe(1)
				expect(Canopy.step(1.4)).toBe(0)
				expect(Canopy.step(1.5)).toBe(1)
				expect(actor:isIn("recovering")).toBe(true)
				cleanUp()
			end
		)
	end
)

describe(
	"queries",
	function()
		it(
			"finds the actors in a state, nested states included",
			function()
				const first = spawn()
				const second = spawn()
				const idle = Canopy.query():inState("idle")
				const attacking = Canopy.query():inState("attacking")
				const fighting = Canopy.query():inState("fighting")

				expect(idle:count()).toBe(2)
				expect(attacking:count()).toBe(0)

				first:send("spotted")
				Canopy.step(0)

				expect(idle:count()).toBe(1)
				expect(fighting:count()).toBe(1)
				expect(attacking:getActors()).toEqual({ first })

				for id, actor in attacking do
					expect(id).toBe(first:getId())
					expect(actor).toBe(first)
				end

				Canopy.step(1)
				expect(attacking:count()).toBe(0)
				expect(fighting:count()).toBe(1)

				second:stop()
				expect(idle:count()).toBe(0)
				expect(Canopy.query():count()).toBe(1)
				cleanUp()
			end
		)

		it(
			"narrows by tag, tree and filter, and lists actors by id",
			function()
				const guards = guardTree()
				const other = S.tree({
					initial = "fighting",
					states = {
						fighting = S.state({}),
					},
				})
				const boss = spawn(guards, { log = {}, isBoss = true })
				const grunt = spawn(guards, { log = {}, isBoss = false })
				const dummy = spawn(other, { log = {} })

				boss:goTo("fighting")
				grunt:goTo("fighting")

				expect(Canopy.query():inState("fighting"):getActors()).toEqual({ boss, grunt, dummy })
				expect(Canopy.query():inState("fighting"):ofTree(guards):count()).toBe(2)
				expect(Canopy.query():hasTag("hostile"):getActors()).toEqual({ boss, grunt })
				expect(
					Canopy.query()
						:inState("fighting")
						:where(function(actor: any)
							return actor:getContext().isBoss
						end)
						:getActors()
				).toEqual({ boss })
				expect(Canopy.query():inState("fighting"):inState("attacking"):count()).toBe(2)
				cleanUp()
			end
		)

		it(
			"returns a new query from each narrowing",
			function()
				const all = Canopy.query()
				const idle = all:inState("idle")

				spawn()
				expect(Canopy.isQuery(all)).toBe(true)
				expect(all:count()).toBe(1)
				expect(idle:count()).toBe(1)
				expect(all:hasTag("hostile"):count()).toBe(0)
				expect(all:count()).toBe(1)
				cleanUp()
			end
		)

		it(
			"lets the caller move and stop actors while iterating",
			function()
				for _ = 1, 3 do
					spawn()
				end

				local seen = 0

				for _, actor in Canopy.query():inState("idle") do
					seen += 1
					actor:stop()
				end

				expect(seen).toBe(3)
				expect(Canopy.getActorCount()).toBe(0)
				cleanUp()
			end
		)

		it(
			"checks its arguments",
			function()
				expect(
					function()
						Canopy.query():inState(1 :: any)
					end
				).toThrow("inState takes a state's name")
				expect(
					function()
						Canopy.query():where(nil :: any)
					end
				).toThrow("where takes a function")
			end
		)
	end
)
