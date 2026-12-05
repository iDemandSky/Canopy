const Identifier = require("./Identifier")
const Types = require("./Types")

type Entry = Types.HistoryEntry<any, any>

const DEFAULT_LIMIT = 16

--- The entries of recorded states, oldest first. It keeps the last `limit` entries and drops the oldest.
const History = {}
History.__index = History

type Fields = {
	identifier: Identifier.HistoryIdentifier,
	limit: number,
	entries: { Entry },
}

type Self = typeof(setmetatable({}::Fields, History))

-- The index of the first of the last `count` entries.
const function firstOf(self: Self, count: number?): number
	if count == nil then
		return 1
	end

	return math.max(1, #self.entries - count + 1)
end

--- A history keeping the last `limit` entries.
function History.new(options: Types.HistoryOptions<any, any>?): Types.History<any, any>
	const given: Types.HistoryOptions<any, any> = options or {}
	const limit = given.limit or DEFAULT_LIMIT

	if type(limit) ~= "number" or limit < 1 then
		error("SuperState.history: 'limit' must be 1 or more.", 3)
	end

	if given.entries ~= nil and type(given.entries) ~= "table" then
		error("SuperState.history: 'entries' must be a list of entries.", 3)
	end

	const self: Self = setmetatable(
		{
			identifier = Identifier.history,
			limit = limit,
			entries = {},
		} :: Fields,
		History
	)

	const entries: { any } = given.entries or {}

	for _, entry in entries do
		const isEntry = type(entry) == "table" and type(entry.enteredAt) == "number"

		if not isEntry then
			error("SuperState.history: each of 'entries' needs a number 'enteredAt'.", 3)
		end

		History.push(self, table.clone(entry))
	end

	-- `Types.History` is the public face of these methods.
	return self :: any
end

--- Whether `value` was made by `history`.
function History.isHistory(value: unknown): boolean
	if type(value) ~= "table" then
		return false
	end

	return (value :: any).identifier == Identifier.history
end

--- Adds an entry, dropping the oldest past the limit. Used by the machine.
function History.push(self: Self, entry: Entry)
	table.insert(self.entries, entry)

	if #self.entries > self.limit then
		table.remove(self.entries, 1)
	end
end

function History.getEntries(self: Self, count: number?): { Entry }
	const entries = {}

	for index = firstOf(self, count), #self.entries do
		table.insert(entries, table.clone(self.entries[index]))
	end

	return entries
end

function History.getRecords(self: Self, count: number?): { any }
	const records = {}

	for index = firstOf(self, count), #self.entries do
		table.insert(records, self.entries[index].record)
	end

	return records
end

function History.getLast(self: Self): Entry?
	const last = self.entries[#self.entries]

	return if last then table.clone(last) else nil
end

function History.endsWith(self: Self, records: { any }): boolean
	const offset = #self.entries - #records

	if offset < 0 then
		return false
	end

	for index, record in records do
		if self.entries[offset + index].record ~= record then
			return false
		end
	end

	return true
end

function History.getDuration(self: Self, count: number?, now: number?): number
	const entries = self.entries
	const newest = entries[#entries]

	if not newest then
		return 0
	end

	const oldest = entries[firstOf(self, count)]
	const endsAt = newest.leftAt or now or newest.enteredAt

	return endsAt - oldest.enteredAt
end

function History.clear(self: Self)
	table.clear(self.entries)
end

return table.freeze(History)
