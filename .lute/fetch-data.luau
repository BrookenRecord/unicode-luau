-- Run with: lute run fetch-data

const fs = require("@std/fs")
const net = require("@std/net")
const path = require("@std/path")

const config = require("./lib/config")

const function ensureParent(filePath: string)
	const dir = path.dirname(filePath)
	if not fs.exists(dir) then
		fs.createDirectory(dir, { makeParents = true })
	end
end

--- Downloads a file from under `baseUrl` to the same path under `directory`.
const function fetchFile(baseUrl: string, directory: string, relativePath: string)
	const url = baseUrl .. relativePath
	const outputPath = path.format(path.join(directory, relativePath))

	const response = net.request(url)
	if not response.ok then
		error(`Failed to fetch {url} (status {response.status})`)
	end

	ensureParent(outputPath)
	fs.writeStringToFile(outputPath, response.body)
end

for _, file in config.UNICODE_FILES do
	fetchFile(config.UNICODE_BASE_URL, config.UNICODE_DATA_DIR, file)
end
for _, file in config.UNICODE_EMOJI_FILES do
	fetchFile(config.UNICODE_EMOJI_URL, `{config.UNICODE_DATA_DIR}/emoji`, file)
end
for _, file in config.BIDI_REFERENCE_FILES do
	fetchFile(config.BIDI_REFERENCE_URL, `{config.UNICODE_DATA_DIR}/bidi-reference`, file)
end
