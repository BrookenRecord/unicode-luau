const test = require("@std/test")

const base64 = require("@unicode-core").base64

const function encode(text: string): string
	return buffer.tostring(base64.encode(buffer.fromstring(text)))
end

const function decode(text: string): string
	return buffer.tostring(base64.decode(buffer.fromstring(text)))
end

test.suite("Base64", function(suite)
	suite:case("encodes the RFC 4648 test vectors", function(assert)
		-- RFC 4648, section 10.
		assert.eq(encode(""), "")
		assert.eq(encode("f"), "Zg==")
		assert.eq(encode("fo"), "Zm8=")
		assert.eq(encode("foo"), "Zm9v")
		assert.eq(encode("foob"), "Zm9vYg==")
		assert.eq(encode("fooba"), "Zm9vYmE=")
		assert.eq(encode("foobar"), "Zm9vYmFy")
	end)

	suite:case("decodes the RFC 4648 test vectors", function(assert)
		assert.eq(decode(""), "")
		assert.eq(decode("Zg=="), "f")
		assert.eq(decode("Zm8="), "fo")
		assert.eq(decode("Zm9v"), "foo")
		assert.eq(decode("Zm9vYg=="), "foob")
		assert.eq(decode("Zm9vYmE="), "fooba")
		assert.eq(decode("Zm9vYmFy"), "foobar")
	end)

	suite:case("round-trips every byte value at every length up to 300", function(assert)
		for length = 0, 300 do
			const input = buffer.create(length)
			for index = 0, length - 1 do
				buffer.writeu8(input, index, (index * 7 + length) % 256)
			end
			const output = base64.decode(base64.encode(input))
			assert.eq(buffer.tostring(output), buffer.tostring(input))
		end
	end)
end)
