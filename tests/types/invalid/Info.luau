--!strict
-- Every line marked EXPECT must be reported by the type checker.
const Canopy = require("../../../src")

type Name = "a" | "b"
type Info = { walkSpeed: number }

const S = Canopy.setup<<{ }, "go", Name, nil, nil, Info>>()

const wrongInfo = S.state({
	info = { -- EXPECT info is checked against Info
		walkSpeed = "fast",
	},
})

const tree = S.tree({
	initial = "a",
	states = {
		a = S.state({}),
		b = wrongInfo,
	},
})

const machine = S.new(tree, {})
const _wrongRead: string? = machine:getInfo() -- EXPECT getInfo returns Info
const _wrongTreeRead: number? = tree:getInfo("a") -- EXPECT tree:getInfo returns Info

return nil
