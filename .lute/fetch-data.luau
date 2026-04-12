-- Run with: lute run fetch-data

local fs = require("@std/fs")
local net = require("@std/net")
local path = require("@std/path")

local config = require("./lib/config")

local function ensureParent(filePath: string)
	local dir = path.dirname(filePath)
	if not fs.exists(dir) then
		fs.createDirectory(dir, { makeParents = true })
	end
end

local function fetchFile(relativePath: string)
	local url = config.UNICODE_BASE_URL .. relativePath
	local outputPath = path.join(config.UNICODE_DATA_DIR, relativePath)

	local response = net.request(url)
	if not response.ok then
		error(`Failed to fetch {url} (status {response.status})`)
	end

	ensureParent(outputPath)
	fs.writeStringToFile(outputPath, response.body)
end

for _, file in config.UNICODE_FILES do
	fetchFile(file)
end
