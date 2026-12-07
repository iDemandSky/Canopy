-- The methods that read a machine without moving it, and those that clear what it keeps (cooldowns, remembered children).
const Core = require("./Core")
const Fields = require("./Fields")
const Warnings = require("./Warnings")

type Self = Fields.Self
type Run = Fields.Run
type TraceEntry = Fields.TraceEntry

const countShared = Core.countShared
const isRefused = Core.isRefused
const pickEvent = Core.pickEvent
const checkTag = Warnings.checkTag

const methods = {}

-- Whether a move to `target` with `data` at `at` is one a cooldown or `canEnter` refuses.
const function isTargetRefused(self: Self, target: string, data: any, at: number): boolean
	const targetPath = self.tree.pathOf[target]

	if not targetPath or not self.tree.hasEntryChecks then
		return false
	end

	return isRefused(self, target, targetPath, countShared(self, targetPath), data, at)
end

function methods.isCoolingDown(self: Self, name: any, at: number?): boolean
	const cooldownEndOf = self.cooldownEndOf
	const endsAt = cooldownEndOf and cooldownEndOf[name]

	return endsAt ~= nil and (at or self.time) < endsAt
end

function methods.getCooldownEnd(self: Self, name: any): number?
	const cooldownEndOf = self.cooldownEndOf

	return cooldownEndOf and cooldownEndOf[name]
end

function methods.resetCooldown(self: Self, name: any?)
	const cooldownEndOf = self.cooldownEndOf

	if not cooldownEndOf then
		return
	end

	if name == nil then
		table.clear(cooldownEndOf)
	else
		cooldownEndOf[name] = nil
	end
end

function methods.hasTag(self: Self, tag: string): boolean
	const leaf = self.path[#self.path]

	if leaf and self.tree.tagsOf[leaf][tag] then
		return true
	end

	checkTag(self, tag)

	return false
end

function methods.getTags(self: Self): { string }
	const leaf = self.path[#self.path]
	const tags = {}

	if not leaf then
		return tags
	end

	for tag in self.tree.tagsOf[leaf] do
		table.insert(tags, tag)
	end

	table.sort(tags)

	return tags
end

function methods.getInfo(self: Self): any
	const leaf = self.path[#self.path]

	if not leaf then
		return nil
	end

	return self.tree.infoOf[leaf]
end

function methods.forget(self: Self, name: any?)
	const rememberedOf = self.rememberedOf

	if not rememberedOf then
		return
	end

	if name == nil then
		table.clear(rememberedOf)
	else
		rememberedOf[name] = nil
	end
end

function methods.isIn(self: Self, name: any): boolean
	return table.find(self.path, name) ~= nil
end

function methods.canSend(self: Self, event: any, data: any?, at: number?): boolean
	if self.hasStopped then
		return false
	end

	for index = #self.path, 1, -1 do
		const handler = pickEvent(self.tree.stateOf[self.path[index]], event)
		const isTarget = type(handler) == "string"

		if isTarget and isTargetRefused(self, handler, data, at or self.time) then
			continue
		end

		if handler ~= nil then
			return true
		end
	end

	return false
end

function methods.isStopped(self: Self): boolean
	return self.hasStopped
end

function methods.getPath(self: Self): { string }
	return table.clone(self.path)
end

function methods.getLeaf(self: Self): string?
	return self.path[#self.path]
end

function methods.getRun(self: Self, name: any): Run?
	const index = table.find(self.path, name)

	return if index then self.runs[index] else nil
end

function methods.getTrace(self: Self, count: number?): { TraceEntry }
	const trace = self.trace

	if not trace then
		return {}
	end

	const first = if count then math.max(1, #trace - count + 1) else 1
	const entries = {}

	for index = first, #trace do
		table.insert(entries, table.clone(trace[index]))
	end

	return entries
end

function methods.getContext(self: Self): any
	return self.context
end

function methods.getHistory(self: Self): any
	return self.history
end

function methods.getTree(self: Self): any
	return self.tree
end

return table.freeze({
	methods = table.freeze(methods),
})
