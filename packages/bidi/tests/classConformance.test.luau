--- Every case of BidiTest.txt, which gives its inputs as Bidi_Class values. Each value stands for a code point of
--- that class, chosen to have no paired bracket. Never skip or edit a case to make it pass.

const test = require("@std/test")

const conformance = require("./conformance")
const unicodeData = require("./unicodeData")

const SAMPLES: { [string]: number } = {
	L = 0x0061,
	R = 0x05D0,
	AL = 0x0627,
	EN = 0x0030,
	ES = 0x002B,
	ET = 0x0025,
	AN = 0x0660,
	CS = 0x002C,
	NSM = 0x0300,
	BN = 0x00AD,
	B = 0x2029,
	S = 0x0009,
	WS = 0x0020,
	ON = 0x0021,
	LRE = 0x202A,
	RLE = 0x202B,
	PDF = 0x202C,
	LRO = 0x202D,
	RLO = 0x202E,
	LRI = 0x2066,
	RLI = 0x2067,
	FSI = 0x2068,
	PDI = 0x2069,
}

--- The paragraph directions of the bitset, by bit.
const DIRECTIONS: { { bit: number, direction: "ltr" | "rtl" | "auto" } } = {
	{ bit = 1, direction = "auto" },
	{ bit = 2, direction = "ltr" },
	{ bit = 4, direction = "rtl" },
}

type Case = { number: number, text: string, order: { string } }
type Block = { levels: { string }, cases: { Case } }

--- The data lines, grouped by the `@Levels` line before them.
const function readBlocks(): { Block }
	const blocks: { Block } = {}
	local order: { string } = {}
	for _, line in unicodeData.lines("BidiTest.txt") do
		if const levels = string.match(line.text, "^@Levels:(.*)$") then
			const block: Block = { levels = conformance.words(levels), cases = {} }
			table.insert(blocks, block)
		elseif const reorder = string.match(line.text, "^@Reorder:(.*)$") then
			order = conformance.words(reorder)
		elseif string.sub(line.text, 1, 1) ~= "@" then
			table.insert(blocks[#blocks].cases, { number = line.number, text = line.text, order = order })
		end
	end
	return blocks
end

const function run(levels: { string }, entry: Case): string?
	const input, bitset = string.match(entry.text, "^(.-);%s*(%x+)$")
	if input == nil or bitset == nil then
		error(`line {entry.number}: cannot read "{entry.text}"`)
	end
	const codepoints: { number } = {}
	for _, class in conformance.words(input) do
		table.insert(codepoints, SAMPLES[class] or error(`line {entry.number}: unknown class {class}`))
	end
	const bits = tonumber(bitset, 16) or 0
	for _, each in DIRECTIONS do
		if bit32.btest(bits, each.bit) then
			if const mismatch = conformance.check(codepoints, each.direction, nil, levels, entry.order) then
				return `{each.direction}: {mismatch}`
			end
		end
	end
	return nil
end

test.suite("BidiClassConformance", function(suite)
	const blocks = readBlocks()

	suite:case("every case", function(assert)
		local count = 0
		for _, block in blocks do
			count += #block.cases
		end
		assert.eq(count, tonumber(string.match(unicodeData.read("BidiTest.txt"), "\n#Total Count:%s*(%d+)")))
	end)

	for index, block in blocks do
		suite:case(`levels_{index}_line_{block.cases[1].number}`, function(assert)
			for _, entry in block.cases do
				if const mismatch = run(block.levels, entry) then
					assert.eq(`line {entry.number}: {entry.text}: {mismatch}`, "a pass")
					return
				end
			end
		end)
	end
end)
