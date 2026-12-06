-- Pausing a machine and changing how fast its durations run.
const Core = require("./Core")
const Fields = require("./Fields")

type Self = Fields.Self
type Run = Fields.Run

const refresh = Core.refresh
const isValidScale = Core.isValidScale

const methods = {}

-- Where a run's timer stands: frozen where the pause began (or where the run began, if later) while paused, else at `at`.
const function timerPoint(self: Self, run: Run, at: number): number
	const pausedAt = self.pausedAt

	if not pausedAt then
		return at
	end

	return math.max(pausedAt, run.startedAt)
end

-- Whether `run` is waiting on a finite duration that has not come up.

const function isTimed(run: Run): boolean
	const isFinite = run.endsAt < math.huge

	return isFinite and not run.isTimeUp
end

function methods.pause(self: Self, at: number?)
	if self.pausedAt or self.hasStopped then
		return
	end

	self.pausedAt = at or self.time
	refresh(self)
end

function methods.resume(self: Self, at: number?)
	const pausedAt = self.pausedAt

	if not pausedAt then
		return
	end

	const time = at or self.time

	for _, run in self.runs do
		const point = timerPoint(self, run, time)
		const isWaiting = isTimed(run)
		const isAhead = run.endsAt > point

		if isWaiting and isAhead then
			run.endsAt += time - point
		end

		const nextCue = self.cueOf and self.cueOf[run]

		if nextCue and nextCue.at > point then
			nextCue.at += time - point
		end
	end

	self.pausedAt = nil
	self.time = math.max(self.time, time)
	refresh(self)
end

function methods.isPaused(self: Self): boolean
	return self.pausedAt ~= nil
end

function methods.setTimeScale(self: Self, scale: number, at: number?)
	if not isValidScale(scale) then
		error("Canopy: the time scale must be more than 0.", 2)
	end

	const previous = self.timeScale or 1
	const time = at or self.time

	for _, run in self.runs do
		const point = timerPoint(self, run, time)
		const isWaiting = isTimed(run)
		const isAhead = run.endsAt > point

		if isWaiting and isAhead then
			run.endsAt = point + (run.endsAt - point) * previous / scale
		end

		const nextCue = self.cueOf and self.cueOf[run]

		if nextCue and nextCue.at > point then
			nextCue.at = point + (nextCue.at - point) * previous / scale
		end
	end

	self.timeScale = if scale == 1 then nil else scale
	refresh(self)
end

function methods.getTimeScale(self: Self): number
	return self.timeScale or 1
end

return table.freeze({
	methods = table.freeze(methods),
})
