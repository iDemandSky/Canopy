--- The identifiers that mark each object Canopy builds. Each is a private value, compared by identity, so a hand-written table cannot pass as a built object.
export type StateIdentifier = { _kind: "State" }
export type TreeIdentifier = { _kind: "Tree" }
export type GoToIdentifier = { _kind: "GoTo" }
export type MachineIdentifier = { _kind: "Machine" }
export type HistoryIdentifier = { _kind: "History" }
export type GroupIdentifier = { _kind: "Group" }
export type StayIdentifier = { _kind: "Stay" }
export type ParallelIdentifier = { _kind: "Parallel" }
export type QueryIdentifier = { _kind: "Query" }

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

const group: GroupIdentifier = table.freeze({
	_kind = "Group",
}) :: any

const stay: StayIdentifier = table.freeze({
	_kind = "Stay",
}) :: any

const parallel: ParallelIdentifier = table.freeze({
	_kind = "Parallel",
}) :: any

const query: QueryIdentifier = table.freeze({
	_kind = "Query",
}) :: any

return table.freeze({
	query = query,
	stay = stay,
	parallel = parallel,

	group = group,

	state = state,
	tree = tree,
	goTo = goTo,
	machine = machine,
	history = history,
})
