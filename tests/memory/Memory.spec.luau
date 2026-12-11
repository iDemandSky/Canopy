const Bench = require("../bench/Bench")
const Canopy = require("../support/Canopy")
const Lest = require("@Lest")

local describe, it = Lest.describe, Lest.it

const trees = Bench.trees

-- Everything a measurement made stays alive until the end, so the collector does not free it during the next measurement and make that one read lower.
local graveyard: { any } = {}

-- The memory in use in kilobytes. Roblox cannot force a collection, so this waits frame by frame until the reading has stopped falling for 15 frames, giving up after 300.
const function memoryNow(): number
	local previous = collectgarbage("count")
	local steady = 0

	for _ = 1, 300 do
		task.wait()

		local now = collectgarbage("count")

		if now < previous - 4 then
			steady = 0
		else
			steady += 1
		end

		previous = math.min(previous, now)

		if steady >= 15 then
			break
		end
	end

	return previous
end

-- Prints the bytes each of `Bench.COUNT` machines takes, made by `make`, or prints nothing without a name.
const function measureMemory(name: string?, make: () -> any)
	const before = memoryNow()
	const made = table.create(Bench.COUNT)

	for index = 1, Bench.COUNT do
		made[index] = make()
	end

	const after = memoryNow()

	table.insert(graveyard, made)

	if not name then
		return
	end

	print(
		string.format(
			"[bench] memory, %s: %.0f bytes each (%d made)",
			name,
			(after - before) * 1024 / Bench.COUNT,
			Bench.COUNT
		)
	)
end

describe(
	"memory benchmark",
	function()
		it(
			"measures the memory of one machine",
			function()
				-- Studio is still settling when the suite starts, so the first reading is thrown away.
				measureMemory(
					nil,
					function()
						return Bench.S.new(trees.flat, {})
					end
				)

				measureMemory(
					"flat machine",
					function()
						return Bench.S.new(trees.flat, {})
					end
				)

				measureMemory(
					"nested machine, three deep",
					function()
						return Bench.S.new(trees.nested, {})
					end
				)

				measureMemory(
					"machine in a state with memory",
					function()
						return Bench.S.new(trees.remembering, {})
					end
				)

				-- Only fresh machines, because the garbage a move leaves is collected at an unknown time and would land in another reading.
				measureMemory(
					"machine with a history",
					function()
						return Bench.S.new(
							trees.recorded,
							{},
							{
								history = Bench.S.history(),
							}
						)
					end
				)

				measureMemory(
					"flat actor",
					function()
						return Bench.S.actor(trees.flat, {})
					end
				)

				-- The actors stay in the registry until stopped, so they are stopped before the graveyard lets them go.
				for _, made in graveyard do
					for _, value in made do
						if Canopy.isActor(value) then
							value:stop()
						end
					end
				end

				table.clear(graveyard)
			end
		)
	end
)

return nil
