--!strict
-- A setup given an `Info` type: each state's `info` is checked against it, and `getInfo` returns it.
const Canopy = require("../../src")

type Context = {}
type Event = "crouched" | "stood"
type Name = "grounded" | "standing" | "crouching"
type Info = { walkSpeed: number, animation: string? }

const S = Canopy.setup<<Context, Event, Name, nil, nil, Info>>()

const tree = S.tree({
	initial = "grounded",
	states = {
		grounded = S.state({
			initial = "standing",
			info = {
				walkSpeed = 16,
			},
			states = {
				standing = S.state({}),
				crouching = S.state({
					info = {
						walkSpeed = 8,
						animation = "crouch",
					},
				}),
			},
		}),
	},
})

const machine = S.new(tree, {})
const machineInfo: Info? = machine:getInfo()
const treeInfo: Info? = tree:getInfo("crouching")
const walkSpeed: number = if machineInfo then machineInfo.walkSpeed else 0
const typedMachine: Canopy.Machine<Context, Event, Name, nil, nil, Info> = machine
const group = S.group()

group:add(machine)

return function()
	return treeInfo, walkSpeed, typedMachine
end
