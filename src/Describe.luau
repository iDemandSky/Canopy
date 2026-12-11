-- A machine or a parallel as readable text, for debugging: where it is, how long each timed state has left, its tags, pause, time scale, cooldowns and latest trace.
const Time = require("./Machine/Time")

-- How many trace entries the text shows, newest last.
const TRACE_SHOWN = 5

-- A number of seconds with two decimals.
const function seconds(value: number): string
	return string.format("%.2f", value)
end

-- A value of a run's data, short enough for one line.
const function shortValue(value: any): string
	const kind = typeof(value)

	if kind == "string" then
		return string.format("%q", value)
	end

	const isPlain = kind == "number" or kind == "boolean"

	if isPlain then
		return tostring(value)
	end

	return kind
end

-- Where a run's timer stands at `now`: frozen where the pause began while paused.
const function timerPoint(self: any, run: any, now: number): number
	const pausedAt = self.pausedAt

	if not pausedAt then
		return now
	end

	return math.max(pausedAt, run.startedAt)
end

-- The line of one run: its name, when it was entered, its data, and the time left of its duration and next cue.
const function runLine(self: any, run: any, depth: number, now: number): string
	const parts = {
		`entered {seconds(run.startedAt)}`,
	}

	if run.data ~= nil then
		table.insert(parts, `data {shortValue(run.data)}`)
	end

	const point = timerPoint(self, run, now)

	if run.isTimeUp then
		table.insert(parts, "time up")
	elseif run.endsAt < math.huge then
		table.insert(parts, `{seconds(math.max(0, run.endsAt - point))}s left`)
	end

	const nextCue = self.cueOf and self.cueOf[run]

	if nextCue then
		table.insert(parts, `next cue in {seconds(math.max(0, nextCue.at - point))}s`)
	end

	return `{string.rep("  ", depth)}{run.name}: {table.concat(parts, ", ")}`
end

-- The line of one trace entry.
const function traceLine(entry: any): string
	const what = if entry.isTimeUp then "time up" else tostring(entry.event)
	local outcome = "not handled"

	if entry.handledBy ~= nil then
		outcome = `handled by {entry.handledBy}`

		if entry.hasMoved then
			outcome ..= ", moved"
		end
	end

	return `  {seconds(entry.at)}  {what}: {outcome}`
end

-- The lines describing one machine, each indented by `indent`.
const function machineLines(self: any, now: number?, indent: string): { string }
	const lines: { string } = {}

	const function add(line: string)
		table.insert(lines, indent .. line)
	end

	if self.hasStopped then
		add("stopped")

		return lines
	end

	const at = now or self.time

	add(`{table.concat(self.path, " > ")} at {seconds(at)}`)

	for depth, run in self.runs do
		add(runLine(self, run, depth, at))
	end

	const tags = self:getTags()

	if #tags > 0 then
		add(`tags: {table.concat(tags, ", ")}`)
	end

	if self.pausedAt then
		const holders: { string } = {}

		if self.isOwnerPaused then
			table.insert(holders, "own")
		end

		if self.isGroupPaused then
			table.insert(holders, "group")
		end

		add(`paused since {seconds(self.pausedAt)} ({table.concat(holders, " and ")})`)
	end

	const ownScale = Time.ownScaleOf(self)
	const groupScale = self.groupTimeScale

	if groupScale then
		add(`time scale {ownScale} times the group's {groupScale}`)
	elseif ownScale ~= 1 then
		add(`time scale {ownScale}`)
	end

	const cooldownEndOf = self.cooldownEndOf

	if cooldownEndOf then
		const cooling: { string } = {}

		for name, endsAt in cooldownEndOf do
			if at < endsAt then
				table.insert(cooling, `{name} {seconds(endsAt - at)}s`)
			end
		end

		table.sort(cooling)

		if #cooling > 0 then
			add(`cooling down: {table.concat(cooling, ", ")}`)
		end
	end

	const buffered = self.buffer

	if buffered and #buffered > 0 then
		const kept: { string } = {}

		for _, entry in buffered do
			table.insert(kept, `{tostring(entry.event)} until {seconds(entry.expiresAt)}`)
		end

		add(`buffered: {table.concat(kept, ", ")}`)
	end

	const trace = self.trace

	if trace and #trace > 0 then
		const first = math.max(1, #trace - TRACE_SHOWN + 1)

		add(`trace, last {#trace - first + 1} of {#trace}:`)

		for index = first, #trace do
			add(traceLine(trace[index]))
		end
	end

	return lines
end

--- The machine `self` as readable text, for `print` or a `TextLabel`: where it is, how long each timed state has left at `now` (its last process time by default), and its tags, pause, time scale, cooldowns, buffered events and latest trace.
const function describeMachine(self: any, now: number?): string
	if now ~= nil and type(now) ~= "number" then
		error("Canopy: describe takes a time in seconds.", 2)
	end

	return table.concat(machineLines(self, now, ""), "\n")
end

--- Each region of a parallel under its name, described as `describeMachine` describes a machine.
const function describeRegions(regions: { [string]: any }, names: { string }, now: number?): string
	if now ~= nil and type(now) ~= "number" then
		error("Canopy: describe takes a time in seconds.", 3)
	end

	const lines: { string } = {}

	for _, regionName in names do
		table.insert(lines, `[{regionName}]`)

		for _, line in machineLines(regions[regionName], now, "  ") do
			table.insert(lines, line)
		end
	end

	return table.concat(lines, "\n")
end

return table.freeze({
	describeMachine = describeMachine,
	describeRegions = describeRegions,
})
