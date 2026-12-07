-- Reading and clearing the events kept with `send`'s `buffer`. Trying them again is part of `Core`, because every move does it.
const Core = require("./Core")
const Fields = require("./Fields")

type Self = Fields.Self

const refresh = Core.refresh

const methods = {}

function methods.isBuffered(self: Self, event: any): boolean
	for _, entry in self.buffer or {} do
		if entry.event == event then
			return true
		end
	end

	return false
end

function methods.clearBuffer(self: Self, event: any?)
	const kept = self.buffer

	if not kept then
		return
	end

	if event == nil then
		table.clear(kept)
	else
		for index, entry in kept do
			if entry.event == event then
				table.remove(kept, index)

				break
			end
		end
	end

	refresh(self)
end

return table.freeze({
	methods = table.freeze(methods),
})
