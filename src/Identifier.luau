--- The identifiers that mark each object SuperState builds. Each is a private value, compared by identity, so a hand-written table cannot pass as a built object.
export type StateIdentifier = { _kind: "State" }
export type TreeIdentifier = { _kind: "Tree" }
export type GoToIdentifier = { _kind: "GoTo" }
export type MachineIdentifier = { _kind: "Machine" }
export type HistoryIdentifier = { _kind: "History" }

const state: StateIdentifier = table.freeze({
	_kind = "State",
}) :: any

const tree: TreeIdentifier = table.freeze({
	_kind = "Tree",
}) :: any

const goTo: GoToIdentifier = table.freeze({
	_kind = "GoTo",
}) :: any

const machine: MachineIdentifier = table.freeze({
	_kind = "Machine",
}) :: any

const history: HistoryIdentifier = table.freeze({
	_kind = "History",
}) :: any

return table.freeze({
	state = state,
	tree = tree,
	goTo = goTo,
	machine = machine,
	history = history,
})
