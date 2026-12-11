-- Pausing a machine and changing how fast its durations run. A machine is paused by its own `pause`, by its group's, or by both, and runs again once neither holds it. Its time scale is its own times its group's.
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

-- The scale set with the machine's own `setTimeScale`, without its group's.
const function ownScaleOf(self: Self): number
	if self.groupTimeScale then
		return self.ownTimeScale or 1
	end

	return self.timeScale or 1
end

-- Freezes every duration at `at`, unless they are frozen already.
const function freeze(self: Self, at: number)
	if self.pausedAt then
		return
	end

	self.pausedAt = at
	refresh(self)
end

-- Unfreezes the durations at `at`, pushing each end back by the time they were frozen.
const function thaw(self: Self, at: number)
	const pausedAt = self.pausedAt

	if not pausedAt then
		return
	end

	for _, run in self.runs do
		const point = timerPoint(self, run, at)
		const isWaiting = isTimed(run)
		const isAhead = run.endsAt > point

		if isWaiting and isAhead then
			run.endsAt += at - point
		end

		const nextCue = self.cueOf and self.cueOf[run]

		if nextCue and nextCue.at > point then
			nextCue.at += at - point
		end
	end

	self.pausedAt = nil
	self.time = math.max(self.time, at)
	refresh(self)
end

-- Runs durations at `scale` from `at` on, stretching or shrinking the time each state has left.
const function applyScale(self: Self, scale: number, at: number)
	const previous = self.timeScale or 1

	for _, run in self.runs do
		const point = timerPoint(self, run, at)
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

function methods.pause(self: Self, at: number?)
	if self.isOwnerPaused or self.hasStopped then
		return
	end

	self.isOwnerPaused = true
	freeze(self, at or self.time)
end

function methods.resume(self: Self, at: number?)
	if not self.isOwnerPaused then
		return
	end

	self.isOwnerPaused = nil

	if self.isGroupPaused then
		return
	end

	thaw(self, at or self.time)
end

function methods.isPaused(self: Self): boolean
	return self.pausedAt ~= nil
end

function methods.setTimeScale(self: Self, scale: number, at: number?)
	if not isValidScale(scale) then
		error("Canopy: the time scale must be more than 0.", 2)
	end

	const groupScale = self.groupTimeScale

	if groupScale then
		self.ownTimeScale = if scale == 1 then nil else scale
	end

	applyScale(self, scale * (groupScale or 1), at or self.time)
end

function methods.getTimeScale(self: Self): number
	return ownScaleOf(self)
end

-- Pauses or resumes the machine for its group at `at`. A machine its owner paused stays paused when the group resumes.
const function setGroupPause(self: Self, isPaused: boolean, at: number)
	if self.hasStopped then
		return
	end

	if isPaused then
		self.isGroupPaused = true
		freeze(self, at)

		return
	end

	if not self.isGroupPaused then
		return
	end

	self.isGroupPaused = nil

	if not self.isOwnerPaused then
		thaw(self, at)
	end
end

-- Sets the group's part of the machine's time scale at `at`, keeping the machine's own.
const function setGroupScale(self: Self, groupScale: number, at: number)
	if self.hasStopped then
		return
	end

	const own = ownScaleOf(self)

	if groupScale == 1 then
		self.groupTimeScale = nil
		self.ownTimeScale = nil
	else
		self.groupTimeScale = groupScale
		self.ownTimeScale = if own == 1 then nil else own
	end

	applyScale(self, own * groupScale, at)
end

return table.freeze({
	methods = table.freeze(methods),
	ownScaleOf = ownScaleOf,
	setGroupPause = setGroupPause,
	setGroupScale = setGroupScale,
})
