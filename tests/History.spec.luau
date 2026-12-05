--!strict

const Lest = require("@Lest")
local describe, it, expect = Lest.describe, Lest.it, Lest.expect

const SuperState = require("../src")

-- The specs try untyped and hand-written values on purpose, so their setup is typed loosely.
const S = SuperState.setup<<any, string, string, any, any>>()

const COMBO = {
	"slash",
	"slash",
	"kick",
}

-- Three skills in a row make the next one its ultimate form.
const function comboTree()
	return S.tree({
		initial = "free",
		states = {
			free = S.state({
				on = {
					skillUsed = function(context, _, skill)
						if context.history:endsWith(COMBO) then
							return S.goTo("ultimate", skill)
						end

						return S.goTo("usingSkill", skill)
					end,
				},
			}),
			usingSkill = S.state({
				initial = "windUp",
				record = function(_, run)
					return run.data
				end,
				on = {
					skillEnded = "free",
				},
				states = {
					windUp = S.state({}),
				},
			}),
			ultimate = S.state({
				record = function(_, run)
					return `ultimate {run.data}`
				end,
				on = {
					skillEnded = "free",
				},
			}),
		},
	})
end

const function newComboMachine(limit: number?)
	const history = S.history({
		limit = limit,
	})
	const machine = S.new(
		comboTree(),
		{
			history = history,
		},
		{
			history = history,
		}
	)

	return machine, history
end

const function useSkill(machine: any, skill: string, at: number)
	machine:send("skillUsed", skill, at)
	machine:send("skillEnded", nil, at + 0.5)
end

describe(
	"history",
	function()
		it(
			"records only the states with a record function",
			function()
				const machine, history = newComboMachine()

				useSkill(machine, "slash", 1)

				const entries = history:getEntries()

				expect(#entries).toBe(1)
				expect(entries[1].name).toBe("usingSkill")
				expect(entries[1].record).toBe("slash")
				expect(entries[1].enteredAt).toBe(1)
				expect(entries[1].leftAt).toBe(1.5)
			end
		)

		it(
			"leaves leftAt empty while the machine is in the state",
			function()
				const machine, history = newComboMachine()

				machine:send("skillUsed", "kick", 2)
				expect((history:getLast() :: any).leftAt).toBe(nil)
			end
		)

		it(
			"triggers the ultimate form after the combo",
			function()
				const machine, history = newComboMachine()

				useSkill(machine, "slash", 1)
				useSkill(machine, "slash", 2)
				useSkill(machine, "kick", 3)
				machine:send("skillUsed", "burst", 4)

				expect(machine:isIn("ultimate")).toBe(true)
				expect(table.concat(history:getRecords(), ",")).toBe("slash,slash,kick,ultimate burst")
			end
		)

		it(
			"does not trigger it for another sequence",
			function()
				const machine = newComboMachine()

				useSkill(machine, "slash", 1)
				useSkill(machine, "kick", 2)
				useSkill(machine, "kick", 3)
				machine:send("skillUsed", "burst", 4)

				expect(machine:isIn("usingSkill")).toBe(true)
			end
		)

		it(
			"measures the time the last entries took",
			function()
				const machine, history = newComboMachine()

				expect(history:getDuration()).toBe(0)

				useSkill(machine, "slash", 1)
				useSkill(machine, "slash", 2)
				useSkill(machine, "kick", 4)

				expect(history:getDuration()).toBe(3.5)
				expect(history:getDuration(2)).toBe(2.5)
				expect(history:getDuration(1)).toBe(0.5)
				expect(history:getDuration(10)).toBe(3.5)
			end
		)

		it(
			"measures an entry not left yet up to now, or to its start without now",
			function()
				const machine, history = newComboMachine()

				useSkill(machine, "slash", 1)
				machine:send("skillUsed", "kick", 3)

				expect(history:getDuration()).toBe(2)
				expect(history:getDuration(nil, 5)).toBe(4)
				expect(history:getDuration(1, 5)).toBe(2)
			end
		)

		it(
			"keeps only the last limit entries",
			function()
				const machine, history = newComboMachine(2)

				useSkill(machine, "slash", 1)
				useSkill(machine, "kick", 2)
				useSkill(machine, "burst", 3)

				expect(table.concat(history:getRecords(), ",")).toBe("kick,burst")
				expect(table.concat(history:getRecords(1), ",")).toBe("burst")
			end
		)

		it(
			"matches only a sequence it holds in full",
			function()
				const machine, history = newComboMachine()

				useSkill(machine, "kick", 1)

				expect(
					history:endsWith({
						"slash",
						"kick",
					})
				).toBe(false)
				expect(
					history:endsWith({
						"kick",
					})
				).toBe(true)
				expect(history:endsWith({})).toBe(true)
			end
		)

		it(
			"returns copies of its entries, and clears",
			function()
				const machine, history = newComboMachine()

				useSkill(machine, "slash", 1)

				const entry = history:getEntries()[1]

				entry.record = "changed"
				expect((history:getLast() :: any).record).toBe("slash")

				history:clear()
				expect(#history:getEntries()).toBe(0)
				expect(history:getLast()).toBe(nil)
			end
		)

		it(
			"sets leftAt when the machine stops",
			function()
				const machine, history = newComboMachine()

				machine:process(5)
				machine:send("skillUsed", "slash")
				machine:stop()
				expect((history:getLast() :: any).leftAt).toBe(5)
			end
		)

		it(
			"records nothing without a history",
			function()
				local recorded = false
				const tree = S.tree({
					initial = "a",
					states = {
						a = S.state({
							record = function()
								recorded = true

								return nil
							end,
						}),
					},
				})
				const machine = S.new(tree, {})

				expect(machine:getHistory()).toBe(nil)
				expect(recorded).toBe(false)
			end
		)

		it(
			"refuses a bad limit and a hand-written history",
			function()
				expect(function()
					S.history({
						limit = 0,
					})
				end).toThrow()

				expect(function()
					S.new(
						comboTree(),
						{},
						{
							history = {} :: any,
						}
					)
				end).toThrow()

				expect(SuperState.isHistory(S.history())).toBe(true)
				expect(SuperState.isHistory({})).toBe(false)
			end
		)
	end
)
