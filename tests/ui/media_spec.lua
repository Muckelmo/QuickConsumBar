local Addon = require("tests.helpers.addon")

local function Bytes(path)
	local f = io.open(path, "rb")
	if not f then return nil end
	local bytes = f:read("*a")
	f:close()
	return bytes
end

local function PowerOfTwo(n)
	while n > 1 and n % 2 == 0 do n = n / 2 end
	return n == 1
end

-- Width, height and whether the image has an alpha channel, from the header of a TGA or PNG.
local function Header(bytes)
	if bytes:sub(1, 8) == "\137PNG\r\n\26\n" then
		local function Number(at) return bytes:byte(at) * 16777216 + bytes:byte(at + 1) * 65536 + bytes:byte(at + 2) * 256 + bytes:byte(at + 3) end
		local colourType = bytes:byte(26)
		return Number(17), Number(21), colourType == 4 or colourType == 6
	end
	-- TGA: uncompressed true colour (type 2), sizes little-endian, bits per pixel at byte 17.
	assert(bytes:byte(3) == 2, "not an uncompressed true-colour TGA")
	return bytes:byte(13) + bytes:byte(14) * 256, bytes:byte(15) + bytes:byte(16) * 256, bytes:byte(17) == 32
end

describe("Media", function()
	local ns = Addon.Load({ "Media" })

	it("every image is a file in the addon, the same as its source in logos/", function()
		for key, image in pairs(ns.Media.FILES) do
			local bytes = Bytes(Addon.ROOT .. "media/" .. image.file)
			assert.truthy(bytes, key .. ": no file media/" .. image.file)
			assert.is_true(bytes == Bytes("logos/" .. image.source), key .. " differs from logos/" .. image.source)
		end
	end)

	it("every image is one the client draws: sides a power of two, with transparency", function()
		for key, image in pairs(ns.Media.FILES) do
			local width, height, alpha = Header(Bytes(Addon.ROOT .. "media/" .. image.file))
			assert.is_true(PowerOfTwo(width) and PowerOfTwo(height), key .. " is " .. width .. " x " .. height)
			assert.is_true(alpha, key .. " has no alpha channel")
		end
	end)

	it("gives each image a path in the addon's folder", function()
		for key, image in pairs(ns.Media.FILES) do
			local path = ns.Media.Path(key)
			assert.truthy(path:find(Addon.NAME, 1, true))
			assert.equals(image.file, path:sub(-#image.file))
		end
	end)
end)
