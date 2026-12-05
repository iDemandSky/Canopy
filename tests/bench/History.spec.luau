const Bench = require("./Bench")
const Lest = require("@Lest")

local describe, it = Lest.describe, Lest.it

describe(
	"history benchmark",
	function()
		it(
			"measures recording and reading a history",
			function()
				const recorded = Bench.machines(
					Bench.trees.recorded,
					function()
						return {
							history = Bench.S.history(),
						}
					end
				)

				Bench.measure(
					"history",
					"move and record",
					function(index, round)
						recorded[index]:send("toggle", nil, round)
					end
				)

				const pattern = {
					"a",
					"b",
					"a",
				}

				Bench.measure(
					"history",
					"endsWith three",
					function(index)
						recorded[index]:getHistory():endsWith(pattern)
					end
				)

				Bench.measure(
					"history",
					"getRecords",
					function(index)
						recorded[index]:getHistory():getRecords()
					end
				)

				Bench.measure(
					"history",
					"getLast",
					function(index)
						recorded[index]:getHistory():getLast()
					end
				)
			end
		)
	end
)

return nil
