--- The identifiers that mark each object SuperState builds. Each is a private value, compared by identity, so a hand-written table cannot pass as a built object.
export type StateIdentifier = { kind: "State" }
export type TreeIdentifier = { kind: "Tree" }
export type GoToIdentifier = { kind: "GoTo" }
export type MachineIdentifier = { kind: "Machine" }
export type HistoryIdentifier = { kind: "History" }

const state: StateIdentifier = table.freeze({
	kind = "State",
}) :: any

const tree: TreeIdentifier = table.freeze({
	kind = "Tree",
}) :: any

const goTo: GoToIdentifier = table.freeze({
	kind = "GoTo",
}) :: any

const machine: MachineIdentifier = table.freeze({
	kind = "Machine",
}) :: any

const history: HistoryIdentifier = table.freeze({
	kind = "History",
}) :: any

return table.freeze({
	state = state,
	tree = tree,
	goTo = goTo,
	machine = machine,
	history = history,
})
