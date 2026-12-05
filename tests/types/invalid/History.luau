--!strict
-- A combo: three skills in a row make the next one its ultimate form. Lines marked EXPECT must be reported.
const SuperState = require("../../../src")

type Skill = "slash" | "kick" | "burst"
type Context = { history: SuperState.History<Name, Skill> }
type Event = "skillUsed" | "skillEnded"
type Name = "free" | "usingSkill" | "ultimate"

const S = SuperState.setup<<Context, Event, Name, Skill, Skill>>()

const COMBO: { Skill } = {
	"slash",
	"slash",
	"kick",
}

const tree = S.tree({
	initial = "free",
	states = {
		free = S.state({
			on = {
				skillUsed = function(context, run, skill)
					if context.history:endsWith(COMBO) then
						return S.goTo("ultimate", skill)
					end

					return S.goTo("usingSkill", skill)
				end,
			},
		}),
		usingSkill = S.state({
			record = function(context, run)
				return run.data or "slash"
			end,
			on = {
				skillEnded = "free",
			},
		}),
		ultimate = S.state({
			record = function()
				return "burst"
			end,
			on = {
				skillEnded = "free",
			},
		}),
	},
})

const history = S.history({
	limit = 8,
})
const machine = S.new(
	tree,
	{
		history = history,
	},
	{
		history = history,
	}
)

const records: { Skill } = history:getRecords(3)
const last = history:getLast()
const lastName: Name? = if last then last.name else nil
const lastSkill: Skill? = if last then last.record else nil

const wrongState = S.state({
	record = function()
		return 5 -- EXPECT the record must be a Skill
	end,
})
const wrongRecords: { number } = history:getRecords() -- EXPECT records are Skills
machine:send("skillUsed", "jump") -- EXPECT the data must be a Skill
const _wrongCombo = history:endsWith({
	"jump", -- EXPECT not a Skill
})
const comboTime: number = history:getDuration(3, 10)
const wrongDuration: string = history:getDuration() -- EXPECT the duration is a number

return function()
	return machine, records, lastName, lastSkill, wrongState, wrongRecords, comboTime, wrongDuration
end
