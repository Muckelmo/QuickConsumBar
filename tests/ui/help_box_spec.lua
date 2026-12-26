local Addon = require("tests.helpers.addon")
local FakeUI = require("tests.helpers.fakeui")

describe("HelpBox", function()
	local ns

	before_each(function()
		FakeUI.Install()
		ns = Addon.Load({ "AddOn", "Media", "HelpBox" })
	end)

	after_each(function()
		FakeUI.Uninstall()
		QuickConsumBarHelp = nil
	end)

	it("shows the lines as text", function()
		ns.HelpBox.Show({ "First line", "Second line" })
		local text = QuickConsumBarHelp.Text:GetText()
		assert.truthy(text:find("First line", 1, true))
		assert.truthy(text:find("Second line", 1, true))
		assert.is_true(QuickConsumBarHelp:IsOwnShown())
	end)

	it("shows the logo on top, with the text below it and the window tall enough for both", function()
		ns.HelpBox.Show({ "First line" })
		local f = QuickConsumBarHelp
		assert.equals(ns.Media.Path("logo"), f.Logo:GetTexture())
		local logoBottom = -f.Logo.points[1].y + f.Logo:GetHeight()
		local textTop = -f.Text.points[1].y
		assert.is_true(f.Logo:GetHeight() > 0)
		assert.is_true(textTop >= logoBottom)
		assert.is_true(f:GetHeight() >= textTop + f.Text:GetStringHeight())
	end)

	it("closes on the next toggle", function()
		ns.HelpBox.Toggle({ "First line" })
		ns.HelpBox.Toggle({ "First line" })
		assert.is_false(QuickConsumBarHelp:IsOwnShown())
	end)
end)
