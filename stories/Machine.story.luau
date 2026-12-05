-- A live view of one machine: its tree with the active path lit, the time each timed state has left, a button per event (dimmed when no state would take it), and the last events from its trace. Open it with the UI Labs plugin in Studio.
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const RunService = game:GetService("RunService")

-- An instance require, because Larvae only processes `src/`, so a string alias here would not resolve in Studio. The type checker cannot follow it, so this dev-only story is typed loosely.
const SuperState: any = require(ReplicatedStorage:WaitForChild("SuperState"))

type Event = "moveStarted" | "phaseEnded" | "moveCancelled" | "knockedBack" | "hitWall" | "landed"
type Name =
	| "free"
	| "usingMove"
	| "windUp"
	| "active"
	| "recovery"
	| "knockedBack"
	| "flying"
	| "wallImpact"
	| "groundImpact"

const EVENTS: { Event } = {
	"moveStarted",
	"phaseEnded",
	"moveCancelled",
	"knockedBack",
	"hitWall",
	"landed",
}

const S = SuperState.setup({
	events = EVENTS,
})

const tree = S.tree({
	initial = "free",
	states = {
		free = S.state({
			on = {
				moveStarted = "usingMove",
				knockedBack = "knockedBack",
			},
		}),
		usingMove = S.state({
			initial = "windUp",
			cooldown = 1,
			on = {
				moveCancelled = "free",
				knockedBack = "knockedBack",
			},
			states = {
				windUp = S.state({
					duration = 0.4,
					onTimeUp = "active",
					on = {
						phaseEnded = "active",
					},
				}),
				active = S.state({
					duration = 0.3,
					onTimeUp = "recovery",
					on = {
						phaseEnded = "recovery",
					},
				}),
				recovery = S.state({
					duration = 0.5,
					onTimeUp = "free",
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

const ROW_HEIGHT = 22
const IDLE_COLOR = Color3.fromRGB(40, 40, 48)
const PATH_COLOR = Color3.fromRGB(88, 64, 160)
const LEAF_COLOR = Color3.fromRGB(139, 92, 246)
const TEXT_COLOR = Color3.fromRGB(235, 235, 245)

-- The states of `states`, the initial one first, then by name, each followed by its own children, with their depth.
const function listStates(
	states: { [string]: any },
	initial: string?,
	depth: number,
	rows: { { name: string, depth: number } }
)
	const names = {}

	for name in states do
		table.insert(names, name)
	end

	table.sort(
		names,
		function(a: string, b: string)
			if a == initial then
				return true
			end

			if b == initial then
				return false
			end

			return a < b
		end
	)

	for _, name in names do
		const state = states[name]

		table.insert(
			rows,
			{
				name = name,
				depth = depth,
			}
		)

		if state.states then
			listStates(state.states, state.initial, depth + 1, rows)
		end
	end
end

const function makeLabel(parent: Instance, text: string, size: UDim2, order: number): TextLabel
	const label = Instance.new("TextLabel")

	label.Size = size
	label.LayoutOrder = order
	label.BackgroundColor3 = IDLE_COLOR
	label.BorderSizePixel = 0
	label.TextColor3 = TEXT_COLOR
	label.Font = Enum.Font.Code
	label.TextSize = 14
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = text
	label.Parent = parent

	return label
end

const function makeColumn(parent: Instance, name: string, width: UDim, order: number): Frame
	const column = Instance.new("Frame")
	const layout = Instance.new("UIListLayout")
	const padding = Instance.new("UIPadding")

	column.Name = name
	column.Size = UDim2.new(width.Scale, width.Offset, 1, 0)
	column.LayoutOrder = order
	column.BackgroundTransparency = 1
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2)
	layout.Parent = column
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingTop = UDim.new(0, 8)
	padding.Parent = column
	column.Parent = parent

	return column
end

return function(target: Frame)
	const machine = S.new(
		tree,
		{},
		{
			at = os.clock(),
			trace = 8,
		}
	)
	const root = Instance.new("Frame")
	const layout = Instance.new("UIListLayout")

	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
	root.BorderSizePixel = 0
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = root

	const treeColumn = makeColumn(root, "Tree", UDim.new(0.4, 0), 1)
	const controlColumn = makeColumn(root, "Controls", UDim.new(0.6, 0), 2)

	const rows: { { name: string, depth: number } } = {}
	const labelOf: { [string]: TextLabel } = {}

	listStates((tree :: any).states, tree.initial, 0, rows)

	for order, row in rows do
		labelOf[row.name] = makeLabel(treeColumn, "", UDim2.new(1, -16, 0, ROW_HEIGHT), order)
	end

	const buttonOf: { [string]: TextButton } = {}

	for order, event in EVENTS do
		const button = Instance.new("TextButton")

		button.Size = UDim2.fromOffset(160, ROW_HEIGHT)
		button.LayoutOrder = order
		button.BackgroundColor3 = PATH_COLOR
		button.BorderSizePixel = 0
		button.TextColor3 = TEXT_COLOR
		button.Font = Enum.Font.Code
		button.TextSize = 14
		button.Text = `send {event}`
		button.Activated:Connect(function()
			machine:send(event, nil, os.clock())
		end)
		button.Parent = controlColumn
		buttonOf[event] = button
	end

	const traceLabel = makeLabel(controlColumn, "", UDim2.new(1, -16, 0, ROW_HEIGHT * 9), #EVENTS + 1)

	traceLabel.TextYAlignment = Enum.TextYAlignment.Top
	traceLabel.RichText = false

	const function draw(now: number)
		const path = machine:getPath()
		const leaf = machine:getLeaf()

		for _, row in rows do
			const label = labelOf[row.name]
			const run = machine:getRun(row.name :: any)
			const isOnPath = table.find(path, row.name) ~= nil
			const isLeaf = row.name == leaf
			local suffix = ""

			if run and run.endsAt < math.huge then
				suffix = string.format("  %.1fs left", math.max(0, run.endsAt - now))
			end

			if machine:isCoolingDown(row.name :: any, now) then
				suffix ..= string.format("  cooling %.1fs", (machine:getCooldownEnd(row.name :: any) :: number) - now)
			end

			label.Text = `{string.rep("  ", row.depth)}{row.name}{suffix}`
			label.BackgroundColor3 = if isLeaf then LEAF_COLOR elseif isOnPath then PATH_COLOR else IDLE_COLOR
		end

		for event, button in buttonOf do
			button.BackgroundTransparency = if machine:canSend(event :: any, nil, now) then 0 else 0.7
		end

		const lines = {
			"Last events:",
		}

		for _, entry in machine:getTrace() do
			const what = if entry.isTimeUp then "time up" else tostring(entry.event)
			const result = if entry.hasMoved then "moved" elseif entry.handledBy then "stayed" else "ignored"

			table.insert(lines, `{what} -> {entry.handledBy or "-"} ({result})`)
		end

		traceLabel.Text = table.concat(lines, "\n")
	end

	const connection = RunService.Heartbeat:Connect(function()
		const now = os.clock()

		machine:process(now)
		draw(now)
	end)

	draw(os.clock())
	root.Parent = target

	return function()
		connection:Disconnect()
		machine:stop()
		root:Destroy()
	end
end
