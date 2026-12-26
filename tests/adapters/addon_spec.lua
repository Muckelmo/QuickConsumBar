local Addon = require("tests.helpers.addon")

describe("AddOn", function()
	after_each(function() C_AddOns = nil end)

	it("shows the TOC title as the addon name", function()
		C_AddOns = { GetAddOnMetadata = function(_, field) return field == "Title" and "QuickConsumBar" or nil end }
		assert.equals("QuickConsumBar", Addon.Load({ "AddOn" }).TITLE)
	end)

	it("falls back to the folder name", function()
		assert.equals("QuickConsumBar", Addon.Load({ "AddOn" }).TITLE)
	end)

	it("is titled QuickConsumBar in the TOC", function()
		local toc = io.open("QuickConsumBar/QuickConsumBar.toc"):read("*a")
		assert.truthy(toc:find("## Title: QuickConsumBar\n", 1, true))
	end)
end)
