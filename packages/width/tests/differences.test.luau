--- Where the package follows Unicode and not Rust's unicode-width crate. `README.md` lists the same differences.

const test = require("@std/test")

const unicodeData = require("./unicodeData")
const width = require("@unicode-width")

const function both(text: string): string
	return `{width.width(text)}, {width.widthCjk(text)}`
end

const function toText(codepoints: string): string
	const parts: { string } = {}
	for codepoint in string.gmatch(codepoints, "%x+") do
		table.insert(parts, utf8.char(tonumber(codepoint, 16) or 0))
	end
	return table.concat(parts)
end

test.suite("Differences", function(suite)
	-- UTS #51, section 2.4: an emoji presentation selector between an emoji and a modifier "should be ignored".
	suite:case("selectorBeforeAModifier", function(assert)
		assert.eq(both("\u{261D}\u{FE0F}\u{1F3FB}"), "2, 2")
		assert.eq(both("\u{270C}\u{FE0F}\u{1F3FD}\u{270C}"), "3, 3")
		assert.eq(both("\u{261D}\u{FE0F}\u{1F3FB}\u{200D}\u{1F4BB}"), "2, 2")
		-- The exception is for one selector, after a modifier base.
		assert.eq(both("\u{261D}\u{FE0F}\u{FE0F}\u{1F3FB}"), "4, 4")
		assert.eq(both("\u{2764}\u{FE0F}\u{1F3FB}"), "4, 4")
	end)

	-- UTS #51, section 2.7.1: a text presentation selector on any element of an emoji ZWJ sequence breaks it. U+1F4BB is
	-- narrow in text presentation outside CJK mode, and U+1F21A is wide in both.
	suite:case("textSelectorBreaksAZwjSequence", function(assert)
		assert.eq(both("\u{1F469}\u{200D}\u{1F4BB}\u{FE0E}"), "3, 4")
		assert.eq(both("\u{1F4BB}\u{FE0E}\u{200D}\u{1F469}"), "3, 4")
		-- U+1F469 has no text presentation, but the selector breaks the sequence all the same.
		assert.eq(both("\u{1F468}\u{200D}\u{1F469}\u{FE0E}\u{200D}\u{1F467}"), "6, 6")
		assert.eq(both("\u{1F469}\u{200D}\u{1F21A}\u{FE0E}"), "4, 4")
	end)

	-- Their halfwidth form is a character of its own, unlike the combining U+3099 and U+309A.
	suite:case("halfwidthVoicingMarks", function(assert)
		assert.eq(both("\u{FF76}\u{FF9E}"), "2, 2")
		assert.eq(both("\u{FF8A}\u{FF9F}"), "2, 2")
		assert.eq(width.clusterWidth("\u{FF76}\u{FF9E}"), 2)
		assert.eq(both("\u{30AB}\u{3099}"), "2, 2")
	end)

	-- UnicodeData.txt gives these numbers numeric values, no decompositions, so they stay between `=` and U+0338.
	suite:case("numbersAreNotDecompositions", function(assert)
		for _, codepoint in { 0x1011B, 0x1016B, 0x102F5, 0x109D4, 0x10E74, 0x1EC85, 0x1ED15 } do
			assert.eq(both(`={utf8.char(codepoint)}\u{338}`), "2, 2")
		end
	end)

	-- UTS #51: each fully-qualified emoji is one emoji, however many code points it has.
	suite:case("fullyQualifiedEmoji", function(assert)
		local count = 0
		for _, line in unicodeData.lines("emoji/emoji-test.txt") do
			const codepoints, status = string.match(line.text, "^([%x ]+);%s*(%S+)$")
			if status == "fully-qualified" then
				count += 1
				const text = toText(codepoints or "")
				if both(text) ~= "2, 2" or width.clusterWidth(text) ~= 2 then
					assert.eq(`{codepoints}: {both(text)}`, `{codepoints}: 2, 2`)
				end
			end
		end
		const total = string.match(unicodeData.read("emoji/emoji-test.txt"), "# fully%-qualified : (%d+)")
		assert.eq(tostring(count), total)
	end)
end)
