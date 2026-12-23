--- The random numbers of the fuzzers. A generator that repeats itself would leave the fuzzers with nothing to find, and
--- they would still report success.

const test = require("@std/test")

const inputs = require("../lib/fuzz-inputs")

const DRAWS = 20000

test.suite("FuzzRandom", function(suite)
	suite:case("every value of a small range is about as likely", function(assert)
		for _, seed in { 0, 1, 14, 1766361600, 2147483646, 4294967296 } do
			for _, limit in { 2, 3, 4, 10, 16, 33 } do
				const random = inputs.newRandom(seed)
				const counts: { number } = table.create(limit, 0)
				for _ = 1, DRAWS do
					counts[random(limit)] += 1
				end
				const expected = DRAWS / limit
				for value, count in counts do
					if math.abs(count - expected) > 6 * math.sqrt(expected) then
						assert.eq(`seed {seed}, limit {limit}: {value} came up {count} times`, `about {expected} times`)
					end
				end
			end
		end
	end)

	suite:case("consecutive values are independent", function(assert)
		const random = inputs.newRandom(14)
		const counts: { number } = table.create(16, 0)
		for _ = 1, DRAWS do
			counts[(random(4) - 1) * 4 + random(4)] += 1
		end
		for _, count in counts do
			assert.that(math.abs(count - DRAWS / 16) <= 6 * math.sqrt(DRAWS / 16))
		end
	end)

	suite:case("a large range is covered to its ends", function(assert)
		const random = inputs.newRandom(1)
		const limit = 0x110000
		local lowest, highest = limit, 1
		for _ = 1, DRAWS do
			const value = random(limit)
			assert.that(value >= 1 and value <= limit and value % 1 == 0)
			lowest = math.min(lowest, value)
			highest = math.max(highest, value)
		end
		assert.that(lowest < limit / 1000 and highest > limit - limit / 1000)
	end)

	suite:case("random texts have every length and differ", function(assert)
		const lengths: { [number]: boolean } = {}
		const seen: { [string]: boolean } = {}
		local distinct = 0
		const source: inputs.Source = {
			corpus = {},
			pool = { 0x61, 0x62, 0x63 },
			kindOf = tostring,
			sweep = utf8.char,
		}
		inputs.generate({ mode = "random", count = 1000, maxLen = 16, seed = 7 }, source, function(line)
			lengths[utf8.len(inputs.decodeLine(line)) or 0] = true
			if not seen[line] then
				seen[line] = true
				distinct += 1
			end
		end)
		for length = 1, 16 do
			assert.eq(lengths[length], true)
		end
		assert.that(distinct > 800)
	end)
end)
