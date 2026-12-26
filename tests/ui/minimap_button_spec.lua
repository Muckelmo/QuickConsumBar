local Addon = require("tests.helpers.addon")
local FakeWoW = require("tests.helpers.fakewow")
local FakeUI = require("tests.helpers.fakeui")

-- The minimap button through the whole addon, as the client loads it.
describe("minimap button", function()
	local ns, world, opened, changed
	local MINIMAP = { 1700, 900, 200 } -- centre and width

	local function Start(minimap)
		FakeUI.Install({ minimap = minimap })
		world = { items = { [1] = FakeWoW.BREAD }, bags = { [0] = { size = 16, [1] = { itemID = 1, count = 3 } } } }
		FakeWoW.Install(world)
		opened, changed = nil, {}
		Settings = {
			VarType = { Boolean = "Boolean" },
			RegisterVerticalLayoutCategory = function() return { GetID = function() return 7 end }, { AddInitializer = function() end } end,
			RegisterAddOnSetting = function(_, variable) return { variable = variable } end,
			CreateCheckbox = function() end,
			RegisterAddOnCategory = function() end,
			OpenToCategory = function(id) opened = id end,
			SetOnValueChangedCallback = function(variable, fn) changed[variable] = fn end,
		}
		CreateSettingsButtonInitializer = function() return {} end
		C_EventUtils = { IsEventValid = function() return true end }
		GetBindingKey = function() return "F" end
		GetMacroIndexByName = function() return 0 end
		ns = Addon.Load(Addon.LoadFiles())
		FakeUI.Fire("PLAYER_LOGIN")
	end

	after_each(function()
		FakeUI.Uninstall()
		FakeWoW.Uninstall()
		Settings, CreateSettingsButtonInitializer, C_EventUtils = nil, nil, nil
		GetBindingKey, GetMacroIndexByName = nil, nil
		QuickConsumBarDB, QuickConsumBarMinimapButton = nil, nil
	end)

	local function Button() return QuickConsumBarMinimapButton end
	local function List() return ns.App.view end
	local function Click(mouseButton)
		-- As the client does: the press is seen everywhere first, the click comes on release.
		Button().mouseOver = true
		FakeUI.Fire("GLOBAL_MOUSE_DOWN", mouseButton)
		FakeUI.Run(Button(), "OnClick", mouseButton)
		Button().mouseOver = false
	end
	-- How far the button's middle is from the minimap's middle, and at which angle (degrees).
	local function Spot()
		local x, y = Button():GetCenter()
		local dx, dy = x - MINIMAP[1], y - MINIMAP[2]
		return math.sqrt(dx * dx + dy * dy), math.deg(math.atan2(dy, dx)) % 360
	end
	local function Drag(toX, toY)
		FakeUI.Run(Button(), "OnDragStart")
		FakeUI.cursor = { toX, toY }
		FakeUI.Update()
		FakeUI.Run(Button(), "OnDragStop")
	end

	it("shows by default, on the minimap's edge, with the addon's icon", function()
		Start(MINIMAP)
		assert.is_true(Button():IsOwnShown())
		assert.is_true(Button():GetParent() == Minimap)
		assert.equals(ns.Media.Path("minimap"), Button().Icon:GetTexture())
		local distance = Spot()
		assert.is_true(distance >= MINIMAP[3] / 2 and distance < MINIMAP[3] / 2 + Button():GetWidth())
	end)

	it("hides with the option off, and the settings checkbox changes it at once", function()
		QuickConsumBarDB = { minimapButton = false }
		Start(MINIMAP)
		assert.is_false(Button():IsOwnShown())
		QuickConsumBarDB.minimapButton = true
		changed.QuickConsumBar_MinimapButton()
		assert.is_true(Button():IsOwnShown())
		QuickConsumBarDB.minimapButton = false
		changed.QuickConsumBar_MinimapButton()
		assert.is_false(Button():IsOwnShown())
	end)

	-- Whether the open list leaves `frame` uncovered.
	local function Clear(frame)
		local p = List().frame.points[1]
		local left, top = p.x, p.y
		local right, bottom = left + List().frame:GetWidth(), top - List().frame:GetHeight()
		return right <= frame:GetLeft() or left >= frame:GetRight() or bottom >= frame:GetTop() or top <= frame:GetBottom()
	end

	it("opens the list beside the minimap on a left-click, and closes it on the next", function()
		Start(MINIMAP)
		Click("LeftButton")
		assert.is_true(List():IsShown())
		assert.is_true(Clear(Minimap))
		assert.is_true(Clear(Button()))
		Click("LeftButton")
		assert.is_false(List():IsShown())
	end)

	it("opens the list clear of the button wherever the button sits on the edge", function()
		Start(MINIMAP)
		for angle = 0, 345, 15 do
			QuickConsumBarDB.minimapAngle = angle
			ns.MinimapButton.Refresh()
			Click("LeftButton")
			assert.is_true(Clear(Minimap), "over the minimap at " .. angle)
			assert.is_true(Clear(Button()), "over the button at " .. angle)
			List():HideNow()
		end
	end)

	it("lets a click where the hidden button sits close a list the key opened", function()
		QuickConsumBarDB = { keyMode = "press", minimapButton = false }
		Start(MINIMAP)
		QuickConsumBar_OnBinding("down")
		Button().mouseOver = true
		FakeUI.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
		assert.is_false(List():IsShown())
	end)

	it("closes a list the key opened with Press once, and does not open it again", function()
		QuickConsumBarDB = { keyMode = "press" }
		Start(MINIMAP)
		QuickConsumBar_OnBinding("down")
		assert.is_true(List():IsShown())
		Click("LeftButton")
		assert.is_false(List():IsShown())
	end)

	it("opens the list at the fixed spot when the list has one", function()
		QuickConsumBarDB = { openAt = "fixed" }
		Start(MINIMAP)
		QuickConsumBar_OnBinding("down")
		local wanted = List().frame.points[1]
		List():HideNow()
		Click("LeftButton")
		local p = List().frame.points[1]
		assert.equals(wanted.x, p.x)
		assert.equals(wanted.y, p.y)
	end)

	it("opens the settings on a right-click", function()
		Start(MINIMAP)
		Click("RightButton")
		assert.equals(7, opened)
		assert.is_false(List():IsShown())
	end)

	it("closes an open list on a right-click, as the gear does", function()
		Start(MINIMAP)
		Click("LeftButton")
		Click("RightButton")
		assert.equals(7, opened)
		assert.is_false(List():IsShown())
	end)

	it("opens nothing in combat, and says why", function()
		Start(MINIMAP)
		world.combat = true
		Click("LeftButton")
		Click("RightButton")
		assert.is_false(List():IsShown())
		assert.is_nil(opened)
		assert.equals(2, #FakeUI.printed)
		for _, line in ipairs(FakeUI.printed) do assert.truthy(line:find("combat", 1, true)) end
	end)

	it("follows a drag round the minimap's edge, and is there again after a reload", function()
		Start(MINIMAP)
		local distance, before = Spot()
		Drag(MINIMAP[1], MINIMAP[2] + 500) -- straight above the minimap
		local dragged, angle = Spot()
		assert.is_true(math.abs(dragged - distance) < 0.001)
		assert.is_true(math.abs(angle - 90) < 1)
		assert.is_true(before ~= angle)
		-- The reload keeps only the saved variables.
		local saved = QuickConsumBarDB
		FakeUI.Uninstall()
		FakeWoW.Uninstall()
		QuickConsumBarMinimapButton = nil
		QuickConsumBarDB = saved
		Start(MINIMAP)
		local _, after = Spot()
		assert.is_true(math.abs(after - angle) < 1)
	end)

	it("makes no button, and no error, on a client without a minimap frame", function()
		Start(nil)
		FakeUI.Fire("PLAYER_ENTERING_WORLD")
		assert.is_nil(Button())
		assert.equals(0, #FakeUI.errors)
	end)
end)
