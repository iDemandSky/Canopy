--!strict

const Lest = require("@Lest")
local describe, it, expect = Lest.describe, Lest.it, Lest.expect

const SuperState = require("../src")

type Context = { log: { string } }

-- The specs try untyped and hand-written values on purpose, so their setup is typed loosely.
const S = SuperState.setup<<any, string, string, any, any>>()

const function newLogMachine(tree: any, options: any?)
	const context: Context = {
		log = {},
	}
	const given = options or {}

	given.hooks = {
		onEnter = function(entered: Context, name: string)
			table.insert(entered.log, `+{name}`)
		end,
		onExit = function(left: Context, name: string)
			table.insert(left.log, `-{name}`)
		end,
	}

	return S.new(tree, context, given), context
end

const function logOf(context: Context): string
	return table.concat(context.log, " ")
end

-- A character: free, using a move in three phases, or knocked back.
const function characterTree()
	return S.tree({
		initial = "free",
		states = {
			free = S.state({
				on = {
					knockedBack = "knockedBack",
					moveStarted = "usingMove",
				},
			}),
			usingMove = S.state({
				initial = "windUp",
				on = {
					knockedBack = "knockedBack",
					moveStarted = "usingMove",
					moveCancelled = "free",
				},
				states = {
					windUp = S.state({
						on = {
							phaseEnded = "active",
						},
					}),
					active = S.state({
						on = {
							phaseEnded = "recovery",
						},
					}),
					recovery = S.state({
						on = {
							phaseEnded = "free",
						},
					}),
				},
			}),
			knockedBack = S.state({
				initial = "flying",
				on = {
					knockedBack = "knockedBack",
				},
				states = {
					flying = S.state({
						on = {
							hitWall = "wallImpact",
							landed = "groundImpact",
						},
					}),
					wallImpact = S.state({
						on = {
							landed = "groundImpact",
						},
					}),
					groundImpact = S.state({
						duration = 0.8,
						onTimeUp = "free",
					}),
				},
			}),
		},
	})
end

describe(
	"tree",
	function()
		it(
			"refuses a name used twice",
			function()
				expect(function()
					S.tree({
						initial = "a",
						states = {
							a = S.state({
								initial = "b",
								states = {
									b = S.state({}),
								},
							}),
							b = S.state({}),
						},
					})
				end).toThrow()
			end
		)

		it(
			"refuses a parent with no initial child, and a handler to an unknown state",
			function()
				expect(function()
					S.tree({
						initial = "a",
						states = {
							a = S.state({
								states = {
									b = S.state({}),
								},
							}),
						},
					})
				end).toThrow()

				expect(function()
					S.tree({
						initial = "a",
						states = {
							a = S.state({
								on = {
									poke = "nowhere",
								},
							}),
						},
					})
				end).toThrow()

				expect(function()
					S.tree({
						initial = "a",
						states = {
							a = S.state({
								onTimeUp = "nowhere",
							}),
						},
					})
				end).toThrow()
			end
		)

		it(
			"refuses a bad duration, and fields that SuperState sets",
			function()
				expect(function()
					S.state({
						duration = {
							3,
							1,
						},
					})
				end).toThrow()

				expect(function()
					S.state(
						{
							memory = function() end,
						} :: any
					)
				end).toThrow()
			end
		)

		it(
			"answers questions about the tree",
			function()
				const tree = characterTree()

				expect(tree:hasState("groundImpact")).toBe(true)
				expect(tree:hasState("dancing")).toBe(false)
				expect(tree:getParent("flying")).toBe("knockedBack")
				expect(tree:getParent("free")).toBe(nil)
				expect(table.concat(tree:getPath("flying") :: { string }, ">")).toBe("knockedBack>flying")
				expect(tree:isWithin("flying", "knockedBack")).toBe(true)
				expect(tree:isWithin("knockedBack", "flying")).toBe(false)
			end
		)
	end
)

describe(
	"identifiers",
	function()
		it(
			"recognises each built object",
			function()
				const tree = characterTree()
				const machine = S.new(tree, {})

				expect(SuperState.isState(S.state({}))).toBe(true)
				expect(SuperState.isTree(tree)).toBe(true)
				expect(SuperState.isGoTo(S.goTo("free"))).toBe(true)
				expect(SuperState.isMachine(machine)).toBe(true)
				expect(SuperState.isState(tree)).toBe(false)
				expect(SuperState.isTree(machine)).toBe(false)
				expect(SuperState.isState("free")).toBe(false)
			end
		)

		it(
			"refuses a hand-written or copied object",
			function()
				const copied = table.clone(S.state({}) :: any)

				copied.identifier = {
					_kind = "State",
				}

				expect(SuperState.isState(copied)).toBe(false)

				expect(function()
					S.tree({
						initial = "a",
						states = {
							a = {} :: any,
						},
					})
				end).toThrow()

				expect(function()
					S.new(
						{
							initial = "a",
						} :: any,
						{}
					)
				end).toThrow()
			end
		)
	end
)

describe(
	"events",
	function()
		it(
			"starts in the initial states",
			function()
				const machine, context = newLogMachine(characterTree())

				expect(machine:isIn("free")).toBe(true)
				expect(logOf(context)).toBe("+free")
			end
		)

		it(
			"flies, lands and gets up",
			function()
				const machine, context = newLogMachine(characterTree())

				machine:send("knockedBack")
				expect(machine:isIn("flying")).toBe(true)
				expect(machine:isIn("knockedBack")).toBe(true)

				machine:send("landed", nil, 1)
				machine:process(2)
				expect(machine:isIn("free")).toBe(true)
				expect(logOf(context)).toBe("+free -free +knockedBack +flying -flying +groundImpact -groundImpact -knockedBack +free")
			end
		)

		it(
			"ignores an event no state handles",
			function()
				const machine, context = newLogMachine(characterTree())

				expect(machine:send("landed")).toBe(false)
				expect(#context.log).toBe(1)
			end
		)

		it(
			"enters a state again when it is the target",
			function()
				const machine, context = newLogMachine(characterTree())

				machine:send("knockedBack")
				machine:send("landed")
				table.clear(context.log)
				machine:send("knockedBack")
				expect(logOf(context)).toBe("-groundImpact -knockedBack +knockedBack +flying")

				const other, otherContext = newLogMachine(characterTree())

				other:send("moveStarted")
				other:send("phaseEnded")
				table.clear(otherContext.log)
				other:send("moveStarted")
				expect(logOf(otherContext)).toBe("-active -usingMove +usingMove +windUp")
			end
		)

		it(
			"lets a handler function decide, or pass the event outwards",
			function()
				const tree = S.tree({
					initial = "outer",
					states = {
						outer = S.state({
							initial = "inner",
							on = {
								poke = "done",
							},
							states = {
								inner = S.state({
									on = {
										poke = function(_, _, data: any)
											return if data == "stay" then S.goTo("inner") else nil
										end,
									},
								}),
							},
						}),
						done = S.state({}),
					},
				})
				const machine = newLogMachine(tree)

				machine:send("poke", "stay")
				expect(machine:isIn("inner")).toBe(true)

				machine:send("poke", "leave")
				expect(machine:isIn("done")).toBe(true)
			end
		)
	end
)

describe(
	"memory",
	function()
		it(
			"makes a state's memory on each entry from the context and data",
			function()
				local made = 0
				const tree = S.tree({
					initial = "idle",
					states = {
						idle = S.state({}),
						attacking = S.withMemory(function(_, data)
							made += 1

							return {
								hits = 0,
								power = data,
							}
						end):state({
							on = {
								hit = function(_, run)
									run.memory.hits += 1

									return nil
								end,
							},
						}),
					},
				})
				const machine = S.new(tree, {})

				machine:goTo("attacking", 7)
				machine:send("hit")
				machine:send("hit")

				const run = machine:getRun("attacking") :: any

				expect(run.memory.hits).toBe(2)
				expect(run.memory.power).toBe(7)

				machine:goTo("idle")
				machine:goTo("attacking", 3)
				expect((machine:getRun("attacking") :: any).memory.hits).toBe(0)
				expect(made).toBe(2)
			end
		)

		it(
			"has no memory without a factory",
			function()
				const machine = S.new(characterTree(), {})

				expect((machine:getRun("free") :: any).memory).toBe(nil)
			end
		)
	end
)

describe(
	"process",
	function()
		it(
			"moves through onProcess, outermost first, in one process",
			function()
				const order: { string } = {}
				const tree = S.tree({
					initial = "idle",
					states = {
						idle = S.state({
							onProcess = function()
								table.insert(order, "idle")

								return S.goTo("slam", 7)
							end,
						}),
						fighting = S.state({
							initial = "choosing",
							onProcess = function()
								table.insert(order, "fighting")

								return nil
							end,
							states = {
								choosing = S.state({}),
								slamCombo = S.state({
									initial = "jump",
									states = {
										jump = S.state({}),
										slam = S.withMemory(function(_, data)
											return {
												power = data,
											}
										end):state({
											onProcess = function(_, run)
												table.insert(order, `slam{run.memory.power}`)

												return nil
											end,
										}),
									},
								}),
							},
						}),
					},
				})
				const machine, context = newLogMachine(tree)

				expect(machine:process(1)).toBe(true)
				expect(table.concat(machine:getPath(), ">")).toBe("fighting>slamCombo>slam")
				expect(logOf(context)).toBe("+idle -idle +fighting +slamCombo +slam")
				expect(table.concat(order, " ")).toBe("idle fighting slam7")
				expect((machine:getRun("slam") :: any).startedAt).toBe(1)
			end
		)

		it(
			"lets a parent's goTo skip its children",
			function()
				local childRan = false
				const tree = S.tree({
					initial = "fighting",
					states = {
						fighting = S.state({
							initial = "attacking",
							onProcess = function()
								return S.goTo("returning")
							end,
							states = {
								attacking = S.state({
									onProcess = function()
										childRan = true

										return nil
									end,
								}),
							},
						}),
						returning = S.state({}),
					},
				})
				const machine = newLogMachine(tree)

				machine:process(0)
				expect(machine:isIn("returning")).toBe(true)
				expect(childRan).toBe(false)
			end
		)

		it(
			"runs onTimeUp at the state's own end, from that state outwards",
			function()
				const tree = S.tree({
					initial = "outer",
					states = {
						outer = S.state({
							initial = "waiting",
							onTimeUp = "done",
							states = {
								waiting = S.state({
									duration = 2,
								}),
							},
						}),
						done = S.state({}),
					},
				})
				const machine = newLogMachine(
					tree,
					{
						at = 10,
					}
				)

				machine:process(11.9)
				expect(machine:isIn("waiting")).toBe(true)

				machine:process(15)
				expect(machine:isIn("done")).toBe(true)
				expect((machine:getRun("done") :: any).startedAt).toBe(12)
			end
		)

		it(
			"rolls a { min, max } duration and lets onStart change the end",
			function()
				const tree = S.tree({
					initial = "resting",
					states = {
						resting = S.state({
							duration = {
								2,
								4,
							},
						}),
						waiting = S.state({
							onStart = function(_, run)
								run.endsAt = run.startedAt + 1
							end,
						}),
					},
				})
				const machine = newLogMachine(tree)
				const endsAt = (machine:getRun("resting") :: any).endsAt
				const isAboveMin = endsAt >= 2
				const isBelowMax = endsAt <= 4

				expect(isAboveMin and isBelowMax).toBe(true)

				machine:goTo("waiting", nil, 5)
				expect((machine:getRun("waiting") :: any).endsAt).toBe(6)
			end
		)

		it(
			"reaches an end that onStart moved, and skips the processes before it",
			function()
				const tree = S.tree({
					initial = "a",
					states = {
						a = S.state({
							duration = 10,
							onTimeUp = "b",
							onStart = function(_, run)
								run.endsAt = run.startedAt + 1
							end,
						}),
						b = S.state({}),
					},
				})
				const machine = newLogMachine(tree)

				expect(machine:process(0.5)).toBe(false)
				expect(machine:process(1)).toBe(true)
				expect(machine:isIn("b")).toBe(true)
			end
		)

		it(
			"reaches an end that a handler changed while passing the event on",
			function()
				const tree = S.tree({
					initial = "a",
					states = {
						a = S.state({
							onTimeUp = "b",
							on = {
								delay = function(_, run)
									run.endsAt = 3

									return nil
								end,
							},
						}),
						b = S.state({}),
					},
				})
				const machine = newLogMachine(tree)

				expect(machine:send("delay")).toBe(false)
				expect(machine:process(2)).toBe(false)
				expect(machine:process(3)).toBe(true)
				expect(machine:isIn("b")).toBe(true)
			end
		)

		it(
			"times a state entered from onProcess, once the polling state is left",
			function()
				const tree = S.tree({
					initial = "a",
					states = {
						a = S.state({
							onProcess = function()
								return S.goTo("b")
							end,
						}),
						b = S.state({
							duration = 2,
							onTimeUp = "c",
						}),
						c = S.state({}),
					},
				})
				const machine = newLogMachine(tree)

				expect(machine:process(0)).toBe(true)
				expect(machine:process(1)).toBe(false)
				expect(machine:process(2)).toBe(true)
				expect(machine:isIn("c")).toBe(true)
			end
		)

		it(
			"queues a goTo made from inside a state's function",
			function()
				local machine: any = nil
				const tree = S.tree({
					initial = "a",
					states = {
						a = S.state({
							onEnd = function()
								machine:goTo("c")
							end,
							onProcess = function()
								return S.goTo("b")
							end,
						}),
						b = S.state({}),
						c = S.state({}),
					},
				})
				const created, context = newLogMachine(tree)

				machine = created
				machine:process(0)
				expect(logOf(context)).toBe("+a -a +b -b +c")
			end
		)

		it(
			"stays put on a goTo to a state it does not have",
			function()
				const tree = S.tree({
					initial = "a",
					states = {
						a = S.state({
							onProcess = function()
								return S.goTo("nowhere")
							end,
						}),
					},
				})
				const machine = newLogMachine(tree)

				expect(machine:process(0)).toBe(false)
				expect(machine:goTo("nowhere")).toBe(false)
				expect(machine:isIn("a")).toBe(true)
			end
		)

		it(
			"stops a loop of goTos after maxMoves",
			function()
				local entries = 0
				const tree = S.tree({
					initial = "a",
					states = {
						a = S.state({
							onStart = function()
								entries += 1
							end,
							onProcess = function()
								return S.goTo("b")
							end,
						}),
						b = S.state({
							onProcess = function()
								return S.goTo("a")
							end,
						}),
					},
				})
				const machine = newLogMachine(
					tree,
					{
						maxMoves = 4,
					}
				)

				expect(machine:process(0)).toBe(true)
				expect(entries).toBe(3)
			end
		)

		it(
			"leaves every state when stopped",
			function()
				const machine, context = newLogMachine(characterTree())

				machine:send("moveStarted")
				table.clear(context.log)
				machine:stop()
				expect(logOf(context)).toBe("-windUp -usingMove")
				expect(machine:isStopped()).toBe(true)
				expect(machine:send("moveCancelled")).toBe(false)
			end
		)
	end
)
