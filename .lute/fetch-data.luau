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

const function fetchFile(relativePath: string)
	const url = config.UNICODE_BASE_URL .. relativePath
	const outputPath = path.format(path.join(config.UNICODE_DATA_DIR, relativePath))

	const response = net.request(url)
	if not response.ok then
		error(`Failed to fetch {url} (status {response.status})`)
	end

	ensureParent(outputPath)
	fs.writeStringToFile(outputPath, response.body)
end

for _, file in config.UNICODE_FILES do
	fetchFile(file)
end
