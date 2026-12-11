-- A snapshot packed into a buffer, for sending many machines over the network. State names become their place in the tree's sorted names, so both sides must build the same tree. Only data that is nil, a boolean, a number or a string can be packed.
const Types = require("./Types")

-- The first byte of every encoded snapshot. Raised when the layout changes, so an old buffer is refused rather than misread.
const VERSION = 1

-- The bits of the header's flags.
const HAS_PAUSE = 1
const HAS_SCALE = 2
const HAS_COOLDOWNS = 4
const HAS_REMEMBERED = 8

-- The bits of a run's flags.
const HAS_END = 1
const IS_TIME_UP = 2
const HAS_CUE = 4

-- The kinds of a run's data.
const DATA_NIL = 0
const DATA_FALSE = 1
const DATA_TRUE = 2
const DATA_NUMBER = 3
const DATA_STRING = 4

-- The most states a tree may have to be encoded, so each name fits in two bytes.
const MAX_STATES = 65535

-- A tree as encoding reads it.
type Tree = { stateOf: { [string]: any } }

-- The sorted names of each tree and the place of each name, worked out once per tree.
type Names = { list: { string }, indexOf: { [string]: number } }

const namesOf: { [Tree]: Names } = setmetatable(
	{},
	{
		__mode = "k",
	}
) :: any

const function namesFor(tree: Tree): Names
	const known = namesOf[tree]

	if known then
		return known
	end

	const list: { string } = {}

	for name in tree.stateOf do
		table.insert(list, name)
	end

	table.sort(list)

	const indexOf: { [string]: number } = {}

	for index, name in list do
		indexOf[name] = index
	end

	const names = {
		list = list,
		indexOf = indexOf,
	}

	namesOf[tree] = names

	return names
end

-- A buffer that grows as it is written, and the place of the next byte.
type Writer = { data: buffer, at: number }

const function reserve(writer: Writer, size: number)
	const needed = writer.at + size
	const length = buffer.len(writer.data)

	if needed <= length then
		return
	end

	const grown = buffer.create(math.max(needed, length * 2))

	buffer.copy(grown, 0, writer.data, 0, writer.at)
	writer.data = grown
end

const function writeU8(writer: Writer, value: number)
	reserve(writer, 1)
	buffer.writeu8(writer.data, writer.at, value)
	writer.at += 1
end

const function writeU16(writer: Writer, value: number)
	reserve(writer, 2)
	buffer.writeu16(writer.data, writer.at, value)
	writer.at += 2
end

const function writeF64(writer: Writer, value: number)
	reserve(writer, 8)
	buffer.writef64(writer.data, writer.at, value)
	writer.at += 8
end

const function writeString(writer: Writer, value: string)
	reserve(writer, 4 + #value)
	buffer.writeu32(writer.data, writer.at, #value)
	buffer.writestring(writer.data, writer.at + 4, value)
	writer.at += 4 + #value
end

-- Writes a run's data. Returns `false` for a value that cannot be packed, without writing it.
const function writeData(writer: Writer, value: any): boolean
	const kind = type(value)

	if value == nil then
		writeU8(writer, DATA_NIL)
	elseif value == false then
		writeU8(writer, DATA_FALSE)
	elseif value == true then
		writeU8(writer, DATA_TRUE)
	elseif kind == "number" then
		writeU8(writer, DATA_NUMBER)
		writeF64(writer, value)
	elseif kind == "string" then
		writeU8(writer, DATA_STRING)
		writeString(writer, value)
	else
		return false
	end

	return true
end

-- The number of entries of a name-keyed table, `nil` for a missing or empty one.
const function countOf(map: { [any]: any }?): number?
	if map == nil then
		return nil
	end

	local count = 0

	for _ in map do
		count += 1
	end

	return if count > 0 then count else nil
end

const Encoding = {}

--- `snapshot` packed into a buffer, read back with `decode` on the same tree. Errors on data it cannot pack.
function Encoding.encode(tree: Tree, snapshot: Types.Snapshot<any, any>): buffer
	const given: any = snapshot
	const isSnapshot = type(given) == "table" and type(given.runs) == "table" and type(given.time) == "number"

	if not isSnapshot then
		error("Canopy.encodeSnapshot: the snapshot must be made by getSnapshot.", 3)
	end

	const names = namesFor(tree)

	if #names.list > MAX_STATES then
		error(`Canopy.encodeSnapshot: the tree has more than {MAX_STATES} states.`, 3)
	end

	const indexOf = names.indexOf
	const cooldownCount = countOf(given.cooldownEnds)
	const rememberedCount = countOf(given.remembered)
	local flags = 0

	if given.pausedAt ~= nil then
		flags += HAS_PAUSE
	end

	if given.timeScale ~= nil then
		flags += HAS_SCALE
	end

	if cooldownCount then
		flags += HAS_COOLDOWNS
	end

	if rememberedCount then
		flags += HAS_REMEMBERED
	end

	const writer: Writer = {
		data = buffer.create(64),
		at = 0,
	}

	writeU8(writer, VERSION)
	writeU16(writer, #names.list)
	writeF64(writer, given.time)
	writeU8(writer, flags)

	if given.pausedAt ~= nil then
		writeF64(writer, given.pausedAt)
	end

	if given.timeScale ~= nil then
		writeF64(writer, given.timeScale)
	end

	if #given.runs > 255 then
		error("Canopy.encodeSnapshot: the snapshot has more than 255 runs.", 3)
	end

	writeU8(writer, #given.runs)

	for _, run in given.runs do
		const index = indexOf[run.name]

		if not index then
			error(`Canopy.encodeSnapshot: '{run.name}' is not in the tree.`, 3)
		end

		local runFlags = 0

		if run.endsAt ~= nil then
			runFlags += HAS_END
		end

		if run.isTimeUp then
			runFlags += IS_TIME_UP
		end

		if run.cue ~= nil then
			runFlags += HAS_CUE
		end

		writeU16(writer, index)
		writeF64(writer, run.startedAt)
		writeU8(writer, runFlags)

		if run.endsAt ~= nil then
			writeF64(writer, run.endsAt)
		end

		if run.cue ~= nil then
			writeU16(writer, run.cue)
			writeF64(writer, run.cueAt)
		end

		if not writeData(writer, run.data) then
			error(
				`Canopy.encodeSnapshot: the data of '{run.name}' is a {typeof(run.data)}. Only nil, booleans, numbers and strings can be encoded.`,
				3
			)
		end
	end

	if cooldownCount then
		writeU16(writer, cooldownCount)

		for name, endsAt in given.cooldownEnds do
			const index = indexOf[name]

			if not index then
				error(`Canopy.encodeSnapshot: '{name}' is not in the tree.`, 3)
			end

			writeU16(writer, index)
			writeF64(writer, endsAt)
		end
	end

	if rememberedCount then
		writeU16(writer, rememberedCount)

		for name, child in given.remembered do
			const index = indexOf[name]
			const childIndex = indexOf[child]

			if not index or not childIndex then
				error(`Canopy.encodeSnapshot: '{name}' remembers '{child}', which is not in the tree.`, 3)
			end

			writeU16(writer, index)
			writeU16(writer, childIndex)
		end
	end

	const result = buffer.create(writer.at)

	buffer.copy(result, 0, writer.data, 0, writer.at)

	return result
end

-- Reads a snapshot from `data`, or errors with any message when the bytes do not hold one. `decode` gives the caller its own message.
const function read(list: { string }, data: buffer): Types.Snapshot<any, any>
	local at = 0

	const function u8(): number
		const value = buffer.readu8(data, at)

		at += 1

		return value
	end

	const function u16(): number
		const value = buffer.readu16(data, at)

		at += 2

		return value
	end

	const function f64(): number
		const value = buffer.readf64(data, at)

		at += 8

		return value
	end

	const function name(): string
		const value = list[u16()]

		assert(value ~= nil, "unknown state")

		return value
	end

	assert(u8() == VERSION, "version")
	assert(u16() == #list, "state count")

	const time = f64()
	const flags = u8()
	const pausedAt = if bit32.btest(flags, HAS_PAUSE) then f64() else nil
	const timeScale = if bit32.btest(flags, HAS_SCALE) then f64() else nil
	const runs: { Types.SnapshotRun<any, any> } = {}

	for _ = 1, u8() do
		const runName = name()
		const startedAt = f64()
		const runFlags = u8()
		const endsAt = if bit32.btest(runFlags, HAS_END) then f64() else nil
		const cue = if bit32.btest(runFlags, HAS_CUE) then u16() else nil
		const cueAt = if cue ~= nil then f64() else nil
		const kind = u8()
		local value: any = nil

		if kind == DATA_FALSE then
			value = false
		elseif kind == DATA_TRUE then
			value = true
		elseif kind == DATA_NUMBER then
			value = f64()
		elseif kind == DATA_STRING then
			const length = buffer.readu32(data, at)

			value = buffer.readstring(data, at + 4, length)
			at += 4 + length
		else
			assert(kind == DATA_NIL, "data kind")
		end

		table.insert(
			runs,
			{
				name = runName,
				data = value,
				startedAt = startedAt,
				endsAt = endsAt,
				isTimeUp = bit32.btest(runFlags, IS_TIME_UP),
				cue = cue,
				cueAt = cueAt,
			}
		)
	end

	local cooldownEnds: { [string]: number }? = nil
	local remembered: { [string]: string }? = nil

	if bit32.btest(flags, HAS_COOLDOWNS) then
		const ends: { [string]: number } = {}

		for _ = 1, u16() do
			const cooled = name()

			ends[cooled] = f64()
		end

		cooldownEnds = ends
	end

	if bit32.btest(flags, HAS_REMEMBERED) then
		const children: { [string]: string } = {}

		for _ = 1, u16() do
			const parent = name()
			const child = name()

			children[parent] = child
		end

		remembered = children
	end

	assert(at == buffer.len(data), "trailing bytes")

	return {
		runs = runs,
		time = time,
		pausedAt = pausedAt,
		timeScale = timeScale,
		cooldownEnds = cooldownEnds,
		remembered = remembered,
	}
end

--- The snapshot packed in `data` by `encode` on the same tree, to give to `restore`.
function Encoding.decode(tree: Tree, data: buffer): Types.Snapshot<any, any>
	if type(data) ~= "buffer" then
		error("Canopy.decodeSnapshot: takes a buffer made by encodeSnapshot.", 3)
	end

	const list = namesFor(tree).list
	const ok, result = pcall(read, list, data)

	if not ok then
		error("Canopy.decodeSnapshot: the buffer is not a snapshot of this tree.", 3)
	end

	return result
end

return table.freeze(Encoding)
