--!optimize 2

const lookupValueToCharacter = buffer.create(64)
const lookupCharacterToValue = buffer.create(256)

const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
const padding = string.byte("=")

for index = 1, 64 do
	const value = index - 1
	const character = string.byte(alphabet, index)

	buffer.writeu8(lookupValueToCharacter, value, character)
	buffer.writeu8(lookupCharacterToValue, character, value)
end

const function encode(input: buffer): buffer
	const inputLength = buffer.len(input)
	const inputChunks = math.ceil(inputLength / 3)

	const outputLength = inputChunks * 4
	const output = buffer.create(outputLength)

	-- Since we use readu32 and chunks are 3 bytes large, we can't read the last chunk here
	for chunkIndex = 1, inputChunks - 1 do
		const inputIndex = (chunkIndex - 1) * 3
		const outputIndex = (chunkIndex - 1) * 4

		const chunk = bit32.byteswap(buffer.readu32(input, inputIndex))

		-- 8 + 24 - (6 * index)
		const value1 = bit32.rshift(chunk, 26)
		const value2 = bit32.band(bit32.rshift(chunk, 20), 0b111111)
		const value3 = bit32.band(bit32.rshift(chunk, 14), 0b111111)
		const value4 = bit32.band(bit32.rshift(chunk, 8), 0b111111)

		buffer.writeu8(output, outputIndex, buffer.readu8(lookupValueToCharacter, value1))
		buffer.writeu8(output, outputIndex + 1, buffer.readu8(lookupValueToCharacter, value2))
		buffer.writeu8(output, outputIndex + 2, buffer.readu8(lookupValueToCharacter, value3))
		buffer.writeu8(output, outputIndex + 3, buffer.readu8(lookupValueToCharacter, value4))
	end

	const inputRemainder = inputLength % 3

	if inputRemainder == 1 then
		const chunk = buffer.readu8(input, inputLength - 1)

		const value1 = bit32.rshift(chunk, 2)
		const value2 = bit32.band(bit32.lshift(chunk, 4), 0b111111)

		buffer.writeu8(output, outputLength - 4, buffer.readu8(lookupValueToCharacter, value1))
		buffer.writeu8(output, outputLength - 3, buffer.readu8(lookupValueToCharacter, value2))
		buffer.writeu8(output, outputLength - 2, padding)
		buffer.writeu8(output, outputLength - 1, padding)
	elseif inputRemainder == 2 then
		const chunk =
			bit32.bor(bit32.lshift(buffer.readu8(input, inputLength - 2), 8), buffer.readu8(input, inputLength - 1))

		const value1 = bit32.rshift(chunk, 10)
		const value2 = bit32.band(bit32.rshift(chunk, 4), 0b111111)
		const value3 = bit32.band(bit32.lshift(chunk, 2), 0b111111)

		buffer.writeu8(output, outputLength - 4, buffer.readu8(lookupValueToCharacter, value1))
		buffer.writeu8(output, outputLength - 3, buffer.readu8(lookupValueToCharacter, value2))
		buffer.writeu8(output, outputLength - 2, buffer.readu8(lookupValueToCharacter, value3))
		buffer.writeu8(output, outputLength - 1, padding)
	elseif inputRemainder == 0 and inputLength ~= 0 then
		const chunk = bit32.bor(
			bit32.lshift(buffer.readu8(input, inputLength - 3), 16),
			bit32.lshift(buffer.readu8(input, inputLength - 2), 8),
			buffer.readu8(input, inputLength - 1)
		)

		const value1 = bit32.rshift(chunk, 18)
		const value2 = bit32.band(bit32.rshift(chunk, 12), 0b111111)
		const value3 = bit32.band(bit32.rshift(chunk, 6), 0b111111)
		const value4 = bit32.band(chunk, 0b111111)

		buffer.writeu8(output, outputLength - 4, buffer.readu8(lookupValueToCharacter, value1))
		buffer.writeu8(output, outputLength - 3, buffer.readu8(lookupValueToCharacter, value2))
		buffer.writeu8(output, outputLength - 2, buffer.readu8(lookupValueToCharacter, value3))
		buffer.writeu8(output, outputLength - 1, buffer.readu8(lookupValueToCharacter, value4))
	end

	return output
end

--- Decodes base64 with padding, as `encode` writes it. It does not check its input.
const function decode(input: buffer): buffer
	const inputLength = buffer.len(input)
	const inputChunks = math.ceil(inputLength / 4)

	local inputPadding = 0
	if inputLength ~= 0 then
		if buffer.readu8(input, inputLength - 1) == padding then
			inputPadding += 1
		end
		if buffer.readu8(input, inputLength - 2) == padding then
			inputPadding += 1
		end
	end

	const outputLength = inputChunks * 3 - inputPadding
	const output = buffer.create(outputLength)

	for chunkIndex = 1, inputChunks - 1 do
		const inputIndex = (chunkIndex - 1) * 4
		const outputIndex = (chunkIndex - 1) * 3

		const value1 = buffer.readu8(lookupCharacterToValue, buffer.readu8(input, inputIndex))
		const value2 = buffer.readu8(lookupCharacterToValue, buffer.readu8(input, inputIndex + 1))
		const value3 = buffer.readu8(lookupCharacterToValue, buffer.readu8(input, inputIndex + 2))
		const value4 = buffer.readu8(lookupCharacterToValue, buffer.readu8(input, inputIndex + 3))

		const chunk = bit32.bor(bit32.lshift(value1, 18), bit32.lshift(value2, 12), bit32.lshift(value3, 6), value4)

		const character1 = bit32.rshift(chunk, 16)
		const character2 = bit32.band(bit32.rshift(chunk, 8), 0b11111111)
		const character3 = bit32.band(chunk, 0b11111111)

		buffer.writeu8(output, outputIndex, character1)
		buffer.writeu8(output, outputIndex + 1, character2)
		buffer.writeu8(output, outputIndex + 2, character3)
	end

	if inputLength ~= 0 then
		const lastInputIndex = (inputChunks - 1) * 4
		const lastOutputIndex = (inputChunks - 1) * 3

		const lastValue1 = buffer.readu8(lookupCharacterToValue, buffer.readu8(input, lastInputIndex))
		const lastValue2 = buffer.readu8(lookupCharacterToValue, buffer.readu8(input, lastInputIndex + 1))
		const lastValue3 = buffer.readu8(lookupCharacterToValue, buffer.readu8(input, lastInputIndex + 2))
		const lastValue4 = buffer.readu8(lookupCharacterToValue, buffer.readu8(input, lastInputIndex + 3))

		const lastChunk = bit32.bor(
			bit32.lshift(lastValue1, 18),
			bit32.lshift(lastValue2, 12),
			bit32.lshift(lastValue3, 6),
			lastValue4
		)

		if inputPadding <= 2 then
			const lastCharacter1 = bit32.rshift(lastChunk, 16)
			buffer.writeu8(output, lastOutputIndex, lastCharacter1)

			if inputPadding <= 1 then
				const lastCharacter2 = bit32.band(bit32.rshift(lastChunk, 8), 0b11111111)
				buffer.writeu8(output, lastOutputIndex + 1, lastCharacter2)

				if inputPadding == 0 then
					const lastCharacter3 = bit32.band(lastChunk, 0b11111111)
					buffer.writeu8(output, lastOutputIndex + 2, lastCharacter3)
				end
			end
		end
	end

	return output
end

return table.freeze({
	encode = encode,
	decode = decode,
})
