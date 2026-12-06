--!strict

const Lest = require("@Lest")
local describe, it, expect = Lest.describe, Lest.it, Lest.expect

const Canopy = require("../src")

-- The specs try untyped and hand-written values on purpose, so their setup is typed loosely.
const S = Canopy.setup<<any, string, string, any, any>>()

describe(
	"canSend",
	function()
		it(
			"finds a handler in the innermost state or an outer one",
			function()
				const tree = S.tree({
					initial = "outer",
					states = {
						outer = S.state({
							initial = "inner",
							on = {
								leave = "other",
							},
							states = {
								inner = S.state({
									on = {
										poke = function()
											return nil
										end,
									},
								}),
							},
						}),
						other = S.state({}),
					},
				})
				const machine = S.new(tree, {})

				expect(machine:canSend("poke")).toBe(true)
				expect(machine:canSend("leave")).toBe(true)
				expect(machine:canSend("jump")).toBe(false)

				machine:goTo("other")
				expect(machine:canSend("leave")).toBe(false)

				machine:stop()
				expect(machine:canSend("poke")).toBe(false)
			end
		)

		it(
			"sends nothing and runs nothing",
			function()
				local calls = 0
				const tree = S.tree({
					initial = "a",
					states = {
						a = S.state({
							on = {
								poke = function()
									calls += 1

									return nil
								end,
							},
						}),
					},
				})
				const machine = S.new(tree, {})

				expect(machine:canSend("poke")).toBe(true)
				expect(calls).toBe(0)
			end
		)
	end
)

-- A skill in three steps that remembers where it was cut off, and a stun that cuts it off.
const function comboTree()
	return S.tree({
		initial = "free",
		states = {
			free = S.state({
				on = {
					attack = "attacking",
				},
			}),
			attacking = S.state({
				initial = "first",
				remember = true,
				on = {
					stunned = "stunned",
					next = function(_, run)
						return nil
					end,
				},
				states = {
					first = S.state({
						on = {
							next = "second",
						},
					}),
					second = S.state({
						on = {
							next = "third",
						},
					}),
					third = S.state({}),
				},
			}),
			stunned = S.state({
				on = {
					recovered = "attacking",
				},
			}),
		},
	})
end

describe(
	"remember",
	function()
		it(
			"enters the child it was last in",
			function()
				const machine = S.new(comboTree(), {})

				machine:send("attack")
				machine:send("next")
				expect(machine:getLeaf()).toBe("second")

				machine:send("stunned")
				machine:send("recovered")
				expect(machine:getLeaf()).toBe("second")
			end
		)

		it(
			"enters initial again once forgotten",
			function()
				const machine = S.new(comboTree(), {})

				machine:send("attack")
				machine:send("next")
				machine:send("stunned")
				machine:forget("attacking")
				machine:send("recovered")
				expect(machine:getLeaf()).toBe("first")
			end
		)

		it(
			"enters initial on the first entry",
			function()
				const machine = S.new(comboTree(), {})

				machine:send("attack")
				expect(machine:getLeaf()).toBe("first")
			end
		)

		it(
			"keeps the child when the state itself is entered again",
			function()
				const machine = S.new(comboTree(), {})

				machine:send("attack")
				machine:send("next")
				machine:goTo("attacking")
				expect(machine:getLeaf()).toBe("second")
			end
		)

		it(
			"errors on a state that remembers with no children",
			function()
				expect(function()
					S.tree({
						initial = "a",
						states = {
							a = S.state({
								remember = true,
							}),
						},
					})
				end).toThrow("remembers its child but holds no states")
			end
		)
	end
)

-- A dash with a cooldown, and a fallback the outer state offers when the dash is refused.
const function dashTree()
	return S.tree({
		initial = "moving",
		states = {
			moving = S.state({
				initial = "walking",
				on = {
					dash = "stumbling",
				},
				states = {
					walking = S.state({
						on = {
							dash = "dashing",
						},
					}),
					dashing = S.state({
						cooldown = 2,
						duration = 0.5,
						onTimeUp = "walking",
					}),
				},
			}),
			stumbling = S.state({}),
		},
	})
end

describe(
	"cooldown",
	function()
		it(
			"refuses a state until its cooldown has passed, and passes the event outwards",
			function()
				const machine = S.new(dashTree(), {})

				expect(machine:send("dash", nil, 0)).toBe(true)
				machine:process(0.5)
				expect(machine:getLeaf()).toBe("walking")
				expect(machine:isCoolingDown("dashing", 1)).toBe(true)
				expect(machine:getCooldownEnd("dashing")).toBe(2.5)

				machine:send("dash", nil, 1)
				expect(machine:getLeaf()).toBe("stumbling")
			end
		)

		it(
			"lets the state be entered once the cooldown has passed",
			function()
				const machine = S.new(dashTree(), {})

				machine:send("dash", nil, 0)
				machine:process(0.5)
				expect(machine:isCoolingDown("dashing", 2.5)).toBe(false)
				expect(machine:send("dash", nil, 2.5)).toBe(true)
				expect(machine:getLeaf()).toBe("dashing")
				expect(machine:getCooldownEnd("dashing")).toBe(nil)
			end
		)

		it(
			"refuses a goTo and counts in canSend",
			function()
				const machine = S.new(dashTree(), {})

				machine:send("dash", nil, 0)
				machine:process(0.5)
				expect(machine:goTo("dashing", nil, 1)).toBe(false)
				expect(machine:getLeaf()).toBe("walking")
				expect(machine:canSend("dash", nil, 1)).toBe(true)

				machine:resetCooldown("dashing")
				expect(machine:goTo("dashing", nil, 1)).toBe(true)
			end
		)

		it(
			"refuses entering a cooling state again while in it",
			function()
				const machine = S.new(dashTree(), {})

				machine:send("dash", nil, 0)
				expect(machine:goTo("dashing", nil, 0.1)).toBe(false)
				expect((machine:getRun("dashing") :: any).startedAt).toBe(0)
			end
		)

		it(
			"errors on a negative cooldown",
			function()
				expect(function()
					S.state({
						cooldown = -1,
					})
				end).toThrow("'cooldown' must be seconds")
			end
		)
	end
)

-- A hit that lasts one second, then recovers.
const function hitTree()
	return S.tree({
		initial = "hit",
		states = {
			hit = S.state({
				duration = 1,
				onTimeUp = "recovered",
			}),
			recovered = S.state({}),
		},
	})
end

describe(
	"pause",
	function()
		it(
			"freezes durations and pushes them back on resume",
			function()
				const machine = S.new(hitTree(), {})

				machine:pause(0.5)
				expect(machine:isPaused()).toBe(true)
				expect(machine:process(5)).toBe(false)
				expect(machine:isIn("hit")).toBe(true)

				machine:resume(2)
				expect(machine:isPaused()).toBe(false)
				expect((machine:getRun("hit") :: any).endsAt).toBe(2.5)
				expect(machine:process(2.4)).toBe(false)
				expect(machine:process(2.5)).toBe(true)
				expect(machine:isIn("recovered")).toBe(true)
			end
		)

		it(
			"starts a state entered while paused when resumed",
			function()
				const machine = S.new(hitTree(), {})

				machine:goTo("recovered", nil, 0)
				machine:pause(0)
				machine:goTo("hit", nil, 3)
				machine:resume(4)
				expect((machine:getRun("hit") :: any).endsAt).toBe(5)
			end
		)

		it(
			"still takes events while paused",
			function()
				const machine = S.new(hitTree(), {})

				machine:pause(0)
				expect(machine:goTo("recovered")).toBe(true)
			end
		)

		it(
			"leaves an end that passed before the pause",
			function()
				const machine = S.new(hitTree(), {})

				machine:pause(3)
				machine:resume(10)
				expect((machine:getRun("hit") :: any).endsAt).toBe(1)
				expect(machine:process(10)).toBe(true)
			end
		)
	end
)

describe(
	"timeScale",
	function()
		it(
			"divides new durations by the scale",
			function()
				const machine = S.new(
					hitTree(),
					{},
					{
						timeScale = 2,
					}
				)

				expect((machine:getRun("hit") :: any).endsAt).toBe(0.5)
				expect(machine:getTimeScale()).toBe(2)
			end
		)

		it(
			"stretches the time left when the scale changes",
			function()
				const machine = S.new(hitTree(), {})

				machine:setTimeScale(0.5, 0.5)
				expect((machine:getRun("hit") :: any).endsAt).toBe(1.5)
				expect(machine:process(1.4)).toBe(false)
				expect(machine:process(1.5)).toBe(true)
			end
		)

		it(
			"scales the frozen time left while paused",
			function()
				const machine = S.new(hitTree(), {})

				machine:pause(0.5)
				machine:setTimeScale(2, 3)
				machine:resume(4)
				expect((machine:getRun("hit") :: any).endsAt).toBe(4.25)
			end
		)

		it(
			"errors on a scale of 0 or less",
			function()
				const machine = S.new(hitTree(), {})

				expect(function()
					machine:setTimeScale(0)
				end).toThrow("more than 0")
				expect(function()
					S.new(
						hitTree(),
						{},
						{
							timeScale = -1,
						}
					)
				end).toThrow("'timeScale' must be more than 0")
			end
		)
	end
)

describe(
	"snapshot",
	function()
		it(
			"restores a machine where the snapshot was taken, without running onStart",
			function()
				local starts = 0
				const tree = S.tree({
					initial = "free",
					states = {
						free = S.state({
							on = {
								attack = "attacking",
							},
						}),
						attacking = S.state({
							initial = "first",
							remember = true,
							states = {
								first = S.state({
									on = {
										next = "second",
									},
								}),
								second = S.withMemory(function(_, data)
									return {
										power = data,
									}
								end):state({
									duration = 2,
									onTimeUp = "free",
									onStart = function()
										starts += 1
									end,
								}),
							},
						}),
					},
				})
				const machine = S.new(tree, {})

				machine:send("attack", nil, 1)
				machine:send("next", 5, 1)
				machine:setTimeScale(0.5, 1)

				const snapshot = machine:getSnapshot()

				expect(#snapshot.runs).toBe(2)
				expect(snapshot.runs[1].endsAt).toBe(nil)
				expect(snapshot.runs[2].endsAt).toBe(5)
				expect(snapshot.timeScale).toBe(0.5)

				const restored = S.restore(tree, {}, snapshot)

				expect(starts).toBe(1)
				expect(table.concat(restored:getPath(), ">")).toBe("attacking>second")
				expect((restored:getRun("second") :: any).data).toBe(5)
				expect(restored:getTimeScale()).toBe(0.5)
				expect(restored:process(4.9)).toBe(false)
				expect(restored:process(5)).toBe(true)
				expect(restored:isIn("free")).toBe(true)

				restored:send("attack", nil, 6)
				expect(restored:getLeaf()).toBe("second")
			end
		)

		it(
			"keeps pause and cooldowns",
			function()
				const tree = S.tree({
					initial = "a",
					states = {
						a = S.state({
							cooldown = 3,
							on = {
								go = "b",
							},
						}),
						b = S.state({
							on = {
								back = "a",
							},
						}),
					},
				})
				const machine = S.new(tree, {})

				machine:send("go", nil, 1)
				machine:pause(2)

				const restored = S.restore(tree, {}, machine:getSnapshot())

				expect(restored:isPaused()).toBe(true)
				expect(restored:getCooldownEnd("a")).toBe(4)
				expect(restored:send("back", nil, 3)).toBe(false)
			end
		)

		it(
			"refuses a snapshot that does not fit the tree",
			function()
				const tree = S.tree({
					initial = "outer",
					states = {
						outer = S.state({
							initial = "inner",
							states = {
								inner = S.state({}),
							},
						}),
						other = S.state({}),
					},
				})
				const function restoreRuns(names: { string })
					const runs = {}

					for _, name in names do
						table.insert(
							runs,
							{
								name = name,
								startedAt = 0,
								isTimeUp = false,
							}
						)
					end

					return function()
						S.restore(
							tree,
							{},
							{
								runs = runs,
								time = 0,
							}
						)
					end
				end

				expect(
					restoreRuns({
						"inner",
					})
				).toThrow("is not where the snapshot puts it")
				expect(
					restoreRuns({
						"outer",
					})
				).toThrow("which holds other states")
				expect(
					restoreRuns({
						"nowhere",
					})
				).toThrow("is not where the snapshot puts it")
				expect(restoreRuns({})).toThrow("has no states")
				-- A snapshot that fits restores without an error.
				restoreRuns({
					"outer",
					"inner",
				})()
			end
		)

		it(
			"starts a history with the entries given",
			function()
				const history = S.history({
					limit = 2,
					entries = {
						{
							name = "a",
							record = "one",
							enteredAt = 0,
							leftAt = 1,
						},
						{
							name = "a",
							record = "two",
							enteredAt = 1,
							leftAt = 2,
						},
						{
							name = "a",
							record = "three",
							enteredAt = 2,
						},
					},
				})

				expect(table.concat(history:getRecords(), ",")).toBe("two,three")
			end
		)
	end
)

describe(
	"trace",
	function()
		it(
			"keeps each event and time-up with the state that handled it",
			function()
				const tree = S.tree({
					initial = "outer",
					states = {
						outer = S.state({
							initial = "inner",
							on = {
								hit = "hurt",
							},
							states = {
								inner = S.state({}),
							},
						}),
						hurt = S.state({
							duration = 1,
							onTimeUp = "outer",
						}),
					},
				})
				const machine = S.new(
					tree,
					{},
					{
						trace = 2,
					}
				)

				machine:send("jump", nil, 0)
				machine:send("hit", 4, 1)
				machine:process(2)

				const trace = machine:getTrace()

				expect(#trace).toBe(2)
				expect(trace[1].event).toBe("hit")
				expect(trace[1].data).toBe(4)
				expect(trace[1].handledBy).toBe("outer")
				expect(trace[1].hasMoved).toBe(true)
				expect(trace[2].isTimeUp).toBe(true)
				expect(trace[2].at).toBe(2)
				expect(trace[2].handledBy).toBe("hurt")
				expect(#machine:getTrace(1)).toBe(1)
			end
		)

		it(
			"tells onEvent about an ignored event, and keeps nothing without trace",
			function()
				local seen: any = nil
				const tree = S.tree({
					initial = "a",
					states = {
						a = S.state({}),
					},
				})
				const machine = S.new(
					tree,
					{},
					{
						hooks = {
							onEvent = function(_, entry)
								seen = entry
							end,
						},
					}
				)

				machine:send("jump", nil, 3)
				expect(seen.event).toBe("jump")
				expect(seen.handledBy).toBe(nil)
				expect(seen.hasMoved).toBe(false)
				expect(#machine:getTrace()).toBe(0)
			end
		)

		it(
			"errors on a trace of less than 1",
			function()
				const tree = S.tree({
					initial = "a",
					states = {
						a = S.state({}),
					},
				})

				expect(function()
					S.new(
						tree,
						{},
						{
							trace = 0,
						}
					)
				end).toThrow("'trace' must be 1 or more")
			end
		)
	end
)

describe(
	"setup events",
	function()
		const Checked = Canopy.setup<<any, string, string, any, any>>({
			events = {
				"landed",
				"jumped",
			},
		})

		it(
			"errors on an on key that is not one of the events",
			function()
				expect(function()
					Checked.state({
						on = {
							landd = "a",
						},
					})
				end).toThrow("'landd' is not one of the events given to setup")
			end
		)

		it(
			"builds states whose keys are all events",
			function()
				const tree = Checked.tree({
					initial = "a",
					states = {
						a = Checked.state({
							on = {
								landed = "b",
							},
						}),
						b = Checked.withMemory(function()
							return {}
						end):state({
							on = {
								jumped = "a",
							},
						}),
					},
				})
				const machine = Checked.new(tree, {})

				expect(machine:send("landed")).toBe(true)
				expect(machine:send("other")).toBe(false)
			end
		)

		it(
			"errors on events that are not names",
			function()
				expect(function()
					Canopy.setup<<any, any, string, any, any>>({
						events = {
							5,
						},
					})
				end).toThrow("'events' must be a list")
			end
		)
	end
)

describe(
	"stay",
	function()
		it(
			"takes an event without moving, so the outer state does not handle it",
			function()
				local used = 0
				const tree = S.tree({
					initial = "outer",
					states = {
						outer = S.state({
							initial = "inner",
							on = {
								attack = "other",
							},
							states = {
								inner = S.state({
									on = {
										attack = function()
											used += 1

											return S.stay()
										end,
									},
								}),
							},
						}),
						other = S.state({}),
					},
				})
				const machine = S.new(
					tree,
					{},
					{
						trace = 1,
					}
				)

				expect(machine:send("attack")).toBe(false)
				expect(used).toBe(1)
				expect(machine:getLeaf()).toBe("inner")
				expect(machine:getTrace()[1].handledBy).toBe("inner")
				expect(Canopy.isStay(S.stay())).toBe(true)
			end
		)

		it(
			"keeps a time-up from passing outwards",
			function()
				const tree = S.tree({
					initial = "outer",
					states = {
						outer = S.state({
							initial = "inner",
							onTimeUp = "other",
							states = {
								inner = S.state({
									duration = 1,
									onTimeUp = function()
										return S.stay()
									end,
								}),
							},
						}),
						other = S.state({}),
					},
				})
				const machine = S.new(tree, {})

				expect(machine:process(1)).toBe(false)
				expect(machine:getLeaf()).toBe("inner")
			end
		)
	end
)

describe(
	"tags",
	function()
		const tree = S.tree({
			initial = "free",
			states = {
				free = S.state({
					tags = { "canMove", "canAttack" },
				}),
				stunned = S.state({
					initial = "dazed",
					tags = { "isHurt" },
					states = {
						dazed = S.state({
							tags = { "canMove" },
						}),
						frozen = S.state({}),
					},
				}),
			},
		})

		it(
			"answers for the tags of the active path",
			function()
				const machine = S.new(tree, {})

				expect(machine:hasTag("canMove")).toBe(true)
				expect(machine:hasTag("isHurt")).toBe(false)
				expect(machine:getTags()).toEqual({ "canAttack", "canMove" })

				machine:goTo("dazed")
				expect(machine:hasTag("isHurt")).toBe(true)
				expect(machine:hasTag("canAttack")).toBe(false)
				expect(machine:getTags()).toEqual({ "canMove", "isHurt" })

				machine:goTo("frozen")
				expect(machine:getTags()).toEqual({ "isHurt" })

				machine:stop()
				expect(machine:hasTag("isHurt")).toBe(false)
				expect(machine:getTags()).toEqual({})
			end
		)

		it(
			"errors on tags that are not a list of names",
			function()
				expect(function()
					S.state({
						tags = { 5 } :: any,
					})
				end).toThrow("'tags' must be a list of tag names")
			end
		)

		it(
			"checks tags against the tags given to setup",
			function()
				const Checked = Canopy.setup<<any, string, string, any, any>>({
					events = {},
					tags = { "canMove" },
				})

				expect(function()
					Checked.state({
						tags = { "canMov" },
					})
				end).toThrow("'canMov' is not one of the tags given to setup")

				const machine = Checked.new(
					Checked.tree({
						initial = "a",
						states = {
							a = Checked.state({
								tags = { "canMove" },
							}),
						},
					}),
					{}
				)

				expect(machine:hasTag("canMove")).toBe(true)
				expect(machine:hasTag("canMov")).toBe(false)
			end
		)

		it(
			"errors on tags given to setup that are not names",
			function()
				expect(function()
					Canopy.setup<<any, any, string, any, any>>({
						events = {},
						tags = { 5 } :: any,
					})
				end).toThrow("'tags' must be a list")
			end
		)
	end
)

describe(
	"info",
	function()
		const groundedInfo = {
			walkSpeed = 16,
		}
		const crouchingInfo = {
			walkSpeed = 8,
		}
		const tree = S.tree({
			initial = "grounded",
			states = {
				grounded = S.state({
					initial = "standing",
					info = groundedInfo,
					states = {
						standing = S.state({}),
						crouching = S.state({
							info = crouchingInfo,
						}),
					},
				}),
				falling = S.state({}),
			},
		})

		it(
			"gives the info of the innermost state, or of the nearest state holding it",
			function()
				const machine = S.new(tree, {})

				expect(machine:getInfo()).toBe(groundedInfo)

				machine:goTo("crouching")
				expect(machine:getInfo()).toBe(crouchingInfo)

				machine:goTo("falling")
				expect(machine:getInfo()).toBe(nil)

				machine:goTo("standing")
				machine:stop()
				expect(machine:getInfo()).toBe(nil)
			end
		)

		it(
			"reads the same info from the tree, without a machine",
			function()
				expect(tree:getInfo("grounded")).toBe(groundedInfo)
				expect(tree:getInfo("standing")).toBe(groundedInfo)
				expect(tree:getInfo("crouching")).toBe(crouchingInfo)
				expect(tree:getInfo("falling")).toBe(nil)
				expect(tree:getInfo("missing")).toBe(nil)
			end
		)

		it(
			"shares one info between every machine of the tree",
			function()
				const first = S.new(tree, {})
				const second = S.new(tree, {})

				expect(first:getInfo()).toBe(second:getInfo())
			end
		)

		it(
			"takes info that is not a table",
			function()
				const machine = S.new(
					S.tree({
						initial = "a",
						states = {
							a = S.state({
								info = "slash",
							}),
						},
					}),
					{}
				)

				expect(machine:getInfo()).toBe("slash")
			end
		)
	end
)

describe(
	"canEnter",
	function()
		const function makeMachine()
			const tree = S.tree({
				initial = "free",
				states = {
					free = S.state({
						on = {
							attack = "attacking",
							cast = "casting",
						},
					}),
					attacking = S.state({
						canEnter = function(context)
							return context.stamina > 0
						end,
						on = {
							attack = "attacking",
						},
					}),
					casting = S.state({
						initial = "channel",
						states = {
							channel = S.state({
								canEnter = function(context, spell)
									return context.mana >= (spell or 0)
								end,
							}),
						},
					}),
				},
			})

			return S.new(
				tree,
				{
					stamina = 0,
					mana = 5,
				}
			)
		end

		it(
			"refuses a move into a state that says no, passing the event on",
			function()
				const machine = makeMachine()

				expect(machine:canSend("attack")).toBe(false)
				expect(machine:send("attack")).toBe(false)
				expect(machine:goTo("attacking")).toBe(false)
				expect(machine:getLeaf()).toBe("free")

				machine:getContext().stamina = 1
				expect(machine:canSend("attack")).toBe(true)
				expect(machine:send("attack")).toBe(true)
				expect(machine:getLeaf()).toBe("attacking")
			end
		)

		it(
			"checks re-entry and children entered by initial, with the move's data",
			function()
				const machine = makeMachine()

				machine:getContext().stamina = 1
				machine:send("attack")
				machine:getContext().stamina = 0
				expect(machine:send("attack")).toBe(false)

				machine:goTo("free")
				expect(machine:canSend("cast", 10)).toBe(false)
				expect(machine:send("cast", 10)).toBe(false)
				expect(machine:canSend("cast", 3)).toBe(true)
				expect(machine:send("cast", 3)).toBe(true)
				expect(machine:getLeaf()).toBe("channel")
			end
		)

		it(
			"errors when canEnter is not a function",
			function()
				expect(function()
					S.state({
						canEnter = true :: any,
					})
				end).toThrow("'canEnter' must be a function")
			end
		)
	end
)

describe(
	"timeline",
	function()
		const function makeMachine(log: { string }, options: any?)
			const tree = S.tree({
				initial = "attack",
				states = {
					attack = S.state({
						duration = 1,
						onTimeUp = "idle",
						timeline = {
							[0] = function()
								table.insert(log, "start")
							end,
							[0.5] = function()
								table.insert(log, "hit")
							end,
							[1] = function()
								table.insert(log, "end")
							end,
							[2] = function()
								table.insert(log, "never")
							end,
						},
						onEnd = function()
							table.insert(log, "left")
						end,
					}),
					idle = S.state({}),
				},
			})

			return S.new(tree, {}, options)
		end

		it(
			"runs each cue once, in order, before the time-up at the same moment",
			function()
				const log = {}
				const machine = makeMachine(log)

				expect(log).toEqual({})
				machine:process(0)
				expect(log).toEqual({ "start" })
				machine:process(0.4)
				expect(log).toEqual({ "start" })
				machine:process(0.6)
				machine:process(0.7)
				expect(log).toEqual({ "start", "hit" })
				machine:process(5)
				expect(log).toEqual({ "start", "hit", "end", "left" })
				expect(machine:getLeaf()).toBe("idle")
			end
		)

		it(
			"runs every cue due in one process",
			function()
				const log = {}
				const machine = makeMachine(log)

				machine:process(0.9)
				expect(log).toEqual({ "start", "hit" })
			end
		)

		it(
			"follows pauses and the time scale",
			function()
				const log = {}
				const machine = makeMachine(log)

				machine:process(0)
				machine:pause(0.2)
				machine:process(5)
				expect(log).toEqual({ "start" })
				machine:resume(10)
				machine:process(10.2)
				expect(log).toEqual({ "start" })
				machine:process(10.3)
				expect(log).toEqual({ "start", "hit" })

				const slow = {}
				const slowMachine = makeMachine(
					slow,
					{
						timeScale = 0.5,
					}
				)

				slowMachine:process(0.9)
				expect(slow).toEqual({ "start" })
				slowMachine:process(1)
				expect(slow).toEqual({ "start", "hit" })
			end
		)

		it(
			"keeps its place in a snapshot",
			function()
				const log = {}
				const machine = makeMachine(log)

				machine:process(0.6)

				const snapshot = machine:getSnapshot()

				expect(snapshot.runs[1].cue).toBe(3)
				expect(snapshot.runs[1].cueAt).toBe(1)

				const restoredLog = {}
				const restored = S.restore(makeMachine(restoredLog):getTree(), {}, snapshot)

				expect(restored:process(0.7)).toBe(false)
				expect(restoredLog).toEqual({})
			end
		)

		it(
			"errors on a timeline that does not map seconds to functions",
			function()
				expect(function()
					S.state({
						timeline = {
							[-1] = function() end,
						},
					})
				end).toThrow("'timeline' maps seconds (0 or more) to functions")
			end
		)
	end
)

describe(
	"buffer",
	function()
		const function makeMachine()
			const tree = S.tree({
				initial = "attacking",
				states = {
					attacking = S.state({
						duration = 0.5,
						onTimeUp = "free",
					}),
					free = S.state({
						on = {
							attack = "attacking",
							jump = "jumping",
						},
					}),
					jumping = S.state({}),
				},
			})

			return S.new(
				tree,
				{},
				{
					trace = 10,
				}
			)
		end

		it(
			"keeps an event no state takes and sends it once a state takes it",
			function()
				const machine = makeMachine()

				expect(
					machine:send(
						"attack",
						nil,
						0.2,
						{
							buffer = 0.5,
						}
					)
				).toBe(false)
				expect(machine:isBuffered("attack")).toBe(true)
				expect(machine:process(0.3)).toBe(false)
				expect(#machine:getTrace()).toBe(1)

				-- The time-up moves to `free`, and the kept attack moves back to `attacking`.
				machine:process(0.6)
				expect(machine:getLeaf()).toBe("attacking")
				expect(machine:isBuffered("attack")).toBe(false)

				const last = machine:getTrace()[#machine:getTrace()]

				expect(last.event).toBe("attack")
				expect(last.hasMoved).toBe(true)
			end
		)

		it(
			"drops an event once its buffer has run out",
			function()
				const machine = makeMachine()

				machine:send(
					"attack",
					nil,
					0,
					{
						buffer = 0.2,
					}
				)
				machine:process(0.3)
				expect(machine:isBuffered("attack")).toBe(false)
				machine:process(0.6)
				expect(machine:getLeaf()).toBe("free")
			end
		)

		it(
			"keeps one copy of each event, and tries them after a goTo",
			function()
				const machine = makeMachine()

				machine:send(
					"jump",
					1,
					0,
					{
						buffer = 1,
					}
				)
				machine:send(
					"jump",
					2,
					0,
					{
						buffer = 1,
					}
				)
				machine:send(
					"attack",
					nil,
					0,
					{
						buffer = 1,
					}
				)
				machine:clearBuffer("attack")
				expect(machine:isBuffered("attack")).toBe(false)
				expect(machine:goTo("free", nil, 0.1)).toBe(true)
				expect(machine:getLeaf()).toBe("jumping")
				expect(machine:getRun("jumping").data).toBe(2)
			end
		)

		it(
			"polls while an event is kept, in a group too",
			function()
				const tree = S.tree({
					initial = "free",
					states = {
						free = S.state({
							on = {
								attack = "attacking",
							},
						}),
						attacking = S.state({
							canEnter = function(context)
								return context.isReady
							end,
						}),
					},
				})
				const context = {
					isReady = false,
				}
				const machine = S.new(tree, context)
				const group = S.group()

				group:add(machine)
				machine:send(
					"attack",
					nil,
					0,
					{
						buffer = 5,
					}
				)
				expect(group:process(1)).toBe(0)

				context.isReady = true
				group:process(2)
				expect(machine:getLeaf()).toBe("attacking")
				expect(machine:isBuffered("attack")).toBe(false)

				machine:send(
					"attack",
					nil,
					2,
					{
						buffer = 5,
					}
				)
				machine:clearBuffer()
				expect(machine:isBuffered("attack")).toBe(false)
			end
		)

		it(
			"errors on a buffer that is not seconds",
			function()
				const machine = makeMachine()

				expect(function()
					machine:send(
						"attack",
						nil,
						nil,
						{
							buffer = -1,
						}
					)
				end).toThrow("'buffer' must be seconds, 0 or more")
			end
		)
	end
)

return nil
