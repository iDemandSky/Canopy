const Bench = require("./Bench")
const Canopy = require("../support/Canopy")
const Lest = require("@Lest")

local describe, it = Lest.describe, Lest.it

const trees = Bench.trees

-- `Bench.COUNT` started actors made from `tree`.
const function actors(tree: any): { any }
	local made = table.create(Bench.COUNT)

	for index = 1, Bench.COUNT do
		made[index] = Bench.S.actor(tree, {})
	end

	return made
end

-- Stops every actor in `list`, so the registry is empty again and the next measurement does not pay for them.
const function stopAll(list: { any })
	for _, actor in list do
		actor:stop()
	end
end

describe(
	"actor benchmark",
	function()
		it(
			"measures making actors",
			function()
				const made: { any } = {}

				Bench.measure(
					"actor",
					"create, flat",
					function()
						table.insert(made, Bench.S.actor(trees.flat, {}))
					end
				)

				stopAll(made)

				Bench.measure(
					"actor",
					"create and stop, flat",
					function()
						Bench.S.actor(trees.flat, {}):stop()
					end
				)
			end
		)

		it(
			"measures send and step",
			function()
				const flat = actors(trees.flat)

				-- Without a step, so after the first round each mailbox already holds mail and the send only queues it.
				Bench.measure(
					"actor",
					"send, mailbox has mail",
					function(index)
						flat[index]:send("toggle")
					end
				)

				Bench.measure(
					"actor",
					"send by id, mailbox has mail",
					function(index)
						Canopy.send(flat[index]:getId(), "toggle")
					end
				)

				-- Handles the mail left by the two above, so the next measurement starts with empty mailboxes.
				Canopy.step(0)

				Bench.measure(
					"actor",
					"send and step, move",
					function(index, round)
						flat[index]:send("toggle")

						if index == Bench.COUNT then
							Canopy.step(round)
						end
					end
				)

				Bench.measure(
					"actor",
					"send and step, ignored",
					function(index, round)
						flat[index]:send("unknown")

						if index == Bench.COUNT then
							Canopy.step(round)
						end
					end
				)

				stopAll(flat)

				const waiting = actors(trees.waiting)

				Bench.measure(
					"actor",
					"step, every actor waiting",
					function(index, round)
						if index == 1 then
							Canopy.step(round)
						end
					end
				)

				stopAll(waiting)

				const timed = actors(trees.timed)

				Bench.measure(
					"actor",
					"step, every actor due and moving",
					function(index, round)
						if index == 1 then
							Canopy.step(round)
						end
					end
				)

				stopAll(timed)
			end
		)

		it(
			"measures queries, per actor running",
			function()
				const flat = actors(trees.flat)
				const tagged = actors(trees.tagged)
				const inA = Canopy.query():inState("a")
				const inMiddle = Canopy.query():inState("middle")

				-- Asked once first, so the index is built before the timing starts.
				inA:count()
				inMiddle:count()

				Bench.measure(
					"actor query",
					"inState, count",
					function(index)
						if index == 1 then
							inA:count()
						end
					end
				)

				local seen = 0

				Bench.measure(
					"actor query",
					"inState, iterate",
					function(index)
						if index == 1 then
							for _ in inA do
								seen += 1
							end
						end
					end
				)

				assert(seen > 0, "the query found no actors to iterate")

				const withTag = Canopy.query():hasTag("canMove")

				Bench.measure(
					"actor query",
					"hasTag, count",
					function(index)
						if index == 1 then
							withTag:count()
						end
					end
				)

				const narrowed = inMiddle:hasTag("canMove"):ofTree(trees.tagged)

				Bench.measure(
					"actor query",
					"inState, hasTag and ofTree, count",
					function(index)
						if index == 1 then
							narrowed:count()
						end
					end
				)

				-- Both states of `flat` are indexed now, so every move also updates the index.
				Canopy.query():inState("b"):count()

				Bench.measure(
					"actor",
					"send and step, move between indexed states",
					function(index, round)
						flat[index]:send("toggle")

						if index == Bench.COUNT then
							Canopy.step(round)
						end
					end
				)

				stopAll(flat)
				stopAll(tagged)
			end
		)
	end
)

return nil
