local Addon = require("tests.helpers.addon")
local FakeWoW = require("tests.helpers.fakewow")
local FakeUI = require("tests.helpers.fakeui")

-- The whole addon, as the client loads it from Load.xml, with fake WoW and UI APIs.
describe("Main wiring", function()
	local ns

	before_each(function()
		FakeUI.Install()
		FakeWoW.Install({
			items = { [1] = FakeWoW.BREAD },
			bags = { [0] = { size = 16, [1] = { itemID = 1, count = 3 } } },
		})
		Settings = {
			VarType = { Boolean = "Boolean" },
			RegisterVerticalLayoutCategory = function() return {}, { AddInitializer = function() end } end,
			RegisterAddOnSetting = function() return {} end,
			CreateCheckbox = function() end,
			RegisterAddOnCategory = function() end,
		}
		CreateSettingsButtonInitializer = function() return {} end
		QuickConsumBarDB = nil
		ns = Addon.Load(Addon.LoadFiles())
	end)

	after_each(function()
		FakeUI.Uninstall()
		FakeWoW.Uninstall()
		Settings, CreateSettingsButtonInitializer, QuickConsumBarDB = nil, nil, nil
	end)

	local function List() return ns.App.view end

	it("opens the list on key down and closes it on key up", function()
		QuickConsumBar_OnBinding("down")
		assert.is_true(List():IsShown())
		assert.equals("Bread", List().rows[1].Name:GetText())
		QuickConsumBar_OnBinding("up")
		assert.is_false(List():IsShown())
	end)

	it("with Key behaviour Press once, opens on one press and closes on the next", function()
		ns.Options.Init({ keyMode = "press" })
		QuickConsumBar_OnBinding("down")
		QuickConsumBar_OnBinding("up")
		assert.is_true(List():IsShown())
		QuickConsumBar_OnBinding("down")
		assert.is_false(List():IsShown())
	end)

	it("shows the bag food's tooltip text in a copyable box with /qcb export", function()
		C_TooltipInfo.GetItemByID = function(id)
			if id == 1 then return { lines = { { leftText = "Bread" }, { leftText = "Use: Restores 73 health over 18 sec.\194\160 Must remain seated." } } } end
			return { lines = {} }
		end
		C_Item.RequestLoadItemDataByID = function() end
		SlashCmdList.QUICKCONSUMBAR("export 42")
		local text = QuickConsumBarExport.Edit:GetText()
		assert.truthy(text:find("interface 16001", 1, true))
		assert.truthy(text:find("== 42 ==\n(loading", 1, true))
		assert.truthy(text:find("== 1 ==\nBread\nUse: Restores 73 health", 1, true))
		assert.truthy(text:find("bytes: Use: Restores 73 health over 18 sec.\\194\\160 Must", 1, true))
		assert.is_true(QuickConsumBarExport.Edit.highlighted)
	end)

	it("opens on /qcb toggle (the action bar macro), and closes on the next", function()
		ns.ActionBar.Anchor = function() return nil end
		SlashCmdList.QUICKCONSUMBAR("toggle")
		assert.is_true(List():IsShown())
		assert.is_true(List().press)
		SlashCmdList.QUICKCONSUMBAR("toggle")
		assert.is_false(List():IsShown())
	end)

	it("shows the quick overview with /qcb help", function()
		SlashCmdList.QUICKCONSUMBAR("help")
		assert.is_true(QuickConsumBarHelp:IsOwnShown())
		assert.truthy(QuickConsumBarHelp.Text:GetText():find("1-9", 1, true))
	end)

	describe("first-use window", function()
		local key, macro

		before_each(function()
			key, macro = nil, 0
			QuickConsumBarWelcome = nil -- a window from an earlier test
			GetBindingKey = function() return key end
			GetMacroIndexByName = function() return macro end
			FakeUI.Fire("PLAYER_LOGIN")
		end)

		after_each(function() GetBindingKey, GetMacroIndexByName, SettingsPanel = nil, nil, nil end)

		local function Shown() return QuickConsumBarWelcome ~= nil and QuickConsumBarWelcome:IsOwnShown() end

		it("shows at login while there is no key and no macro", function()
			FakeUI.Fire("PLAYER_ENTERING_WORLD")
			assert.is_true(Shown())
		end)

		it("shows on a character's first login though the account has a key, and not again once closed there", function()
			key = "F"
			FakeUI.Fire("PLAYER_ENTERING_WORLD")
			assert.is_true(Shown())
			FakeUI.Run(QuickConsumBarWelcome.Okay, "OnClick")
			assert.is_true(ns.Options.Get("welcomeSeen"))
		end)

		it("does not show on a character that closed it with a key or the macro set", function()
			key = "F"
			QuickConsumBarCharDB.welcomeSeen = true
			FakeUI.Fire("PLAYER_ENTERING_WORLD")
			assert.is_false(Shown())
		end)

		it("shows again on a character that closed it without a way to open the list", function()
			FakeUI.Fire("PLAYER_ENTERING_WORLD")
			FakeUI.Run(QuickConsumBarWelcome.Okay, "OnClick")
			assert.is_false(ns.Options.Get("welcomeSeen"))
		end)

		it("asks whose buffs to list, for this character only", function()
			FakeUI.Fire("PLAYER_ENTERING_WORLD")
			for _, b in ipairs(QuickConsumBarWelcome.Roles) do
				FakeUI.Run(b, "OnClick")
				assert.equals(b.value, QuickConsumBarCharDB.buffRole)
				assert.equals(b.value, ns.Options.Get("buffRole"))
				assert.is_true(b.highlightLocked)
				for _, other in ipairs(QuickConsumBarWelcome.Roles) do
					if other ~= b then assert.is_false(other.highlightLocked) end
				end
			end
			assert.equals(ns.Options.DEFAULTS.buffRole, QuickConsumBarDB.buffRole)
		end)

		it("stays open once a key and the button are set, showing both, until Okay", function()
			FakeUI.Fire("PLAYER_ENTERING_WORLD")
			local before = QuickConsumBarWelcome.SetKey.Status:GetText()
			key = "F"
			FakeUI.Fire("UPDATE_BINDINGS")
			assert.is_true(Shown())
			assert.truthy(QuickConsumBarWelcome.SetKey.Status:GetText():find("F", 1, true))
			assert.is_false(before == QuickConsumBarWelcome.SetKey.Status:GetText())
			local noButton = QuickConsumBarWelcome.ActionBar.Status:GetText()
			macro = 1
			FakeUI.Fire("UPDATE_MACROS")
			assert.is_true(Shown())
			assert.is_false(noButton == QuickConsumBarWelcome.ActionBar.Status:GetText())
			FakeUI.Run(QuickConsumBarWelcome.Okay, "OnClick")
			assert.is_false(Shown())
			assert.is_false(QuickConsumBarDB.welcomeDismissed)
		end)

		it("picks each style and previews the list in it, until the window closes", function()
			FakeUI.Fire("PLAYER_ENTERING_WORLD")
			local preview = QuickConsumBarWelcomePreviewList
			assert.is_true(preview:IsOwnShown())
			for _, b in ipairs(QuickConsumBarWelcome.Styles) do
				FakeUI.Run(b, "OnClick")
				assert.equals(b.value, QuickConsumBarDB.style)
				assert.is_true(b.highlightLocked)
				assert.is_true(preview:IsOwnShown())
				for _, other in ipairs(QuickConsumBarWelcome.Styles) do
					if other ~= b then assert.is_false(other.highlightLocked) end
				end
			end
			FakeUI.Run(QuickConsumBarWelcome.Okay, "OnClick")
			assert.is_false(preview:IsOwnShown())
		end)

		it("stays open while Set key opens the Settings page, and Escape there closes only the page", function()
			-- The client's Settings page: opening it, and Escape on it, close every UISpecialFrames window.
			local function CloseSpecialWindows()
				for _, name in ipairs(UISpecialFrames) do _G[name]:Hide() end
			end
			local page = CreateFrame("Frame", "SettingsPanel", UIParent)
			page:Hide()
			Settings.OpenToCategory = function()
				CloseSpecialWindows()
				page:Show()
			end
			FakeUI.Fire("PLAYER_ENTERING_WORLD")
			FakeUI.Run(QuickConsumBarWelcome.SetKey, "OnClick")
			assert.is_true(Shown())
			CloseSpecialWindows() -- Escape on the page
			page:Hide()
			assert.is_true(Shown())
			CloseSpecialWindows() -- Escape again, with the page closed
			assert.is_false(Shown())
		end)

		it("hides the preview when combat starts", function()
			FakeUI.Fire("PLAYER_ENTERING_WORLD")
			FakeUI.Fire("PLAYER_REGEN_DISABLED")
			assert.is_false(QuickConsumBarWelcomePreviewList:IsOwnShown())
		end)

		it("stays away for good when closed with Don't show this again ticked", function()
			FakeUI.Fire("PLAYER_ENTERING_WORLD")
			QuickConsumBarWelcome.DontShow:SetChecked(true)
			QuickConsumBarWelcome:Hide()
			assert.is_true(QuickConsumBarCharDB.welcomeDismissed)
			assert.is_false(QuickConsumBarDB.welcomeDismissed) -- the other characters still get the window
		end)

		it("does not show after Don't show this again", function()
			QuickConsumBarCharDB.welcomeDismissed = true
			FakeUI.Fire("PLAYER_ENTERING_WORLD")
			assert.is_false(Shown())
		end)
	end)

	it("creates the saved options on login", function()
		FakeUI.Fire("PLAYER_LOGIN")
		assert.same(ns.Options.DEFAULTS, QuickConsumBarDB)
	end)

	it("says once per combat in chat why the list does not open", function()
		InCombatLockdown = function() return true end
		ns.ActionBar.Anchor = function() return nil end
		QuickConsumBar_OnBinding("down")
		QuickConsumBar_OnBinding("up")
		QuickConsumBar_OnBinding("down")
		SlashCmdList.QUICKCONSUMBAR("toggle")
		assert.is_false(List():IsShown())
		assert.equals(1, #FakeUI.printed)
		assert.truthy(FakeUI.printed[1]:find("combat", 1, true))
		FakeUI.Fire("PLAYER_REGEN_ENABLED") -- the next combat says it again, once
		QuickConsumBar_OnBinding("down")
		QuickConsumBar_OnBinding("down")
		assert.equals(2, #FakeUI.printed)
	end)

	it("closes the list at once when combat starts", function()
		QuickConsumBar_OnBinding("down")
		FakeUI.Fire("PLAYER_REGEN_DISABLED")
		assert.is_false(List().frame:IsOwnShown())
	end)

	it("refreshes an open list when the bags change", function()
		QuickConsumBar_OnBinding("down")
		FakeWoW.Install({ items = { [2] = FakeWoW.WATER }, bags = { [0] = { size = 16, [1] = { itemID = 2, count = 1 } } } })
		FakeUI.Fire("BAG_UPDATE_DELAYED")
		assert.equals("Water", List().rows[1].Name:GetText())
	end)

	it("reports an error in chat once, and passes it to the error handler", function()
		ns.App.OnBinding = function() error("boom", 0) end
		QuickConsumBar_OnBinding("down")
		QuickConsumBar_OnBinding("down")
		assert.equals(1, #FakeUI.printed)
		assert.truthy(FakeUI.printed[1]:find("boom", 1, true))
		assert.same({ "boom" }, FakeUI.errors)
	end)

	it("closes the list after a row is clicked", function()
		QuickConsumBar_OnBinding("down")
		FakeUI.Run(List().rows[1], "PostClick")
		assert.is_false(List():IsShown())
	end)

	it("closes the list and opens the settings from the gear", function()
		local opened = 0
		ns.SettingsPanel.Open = function() opened = opened + 1 end
		QuickConsumBar_OnBinding("down")
		FakeUI.Run(List().gear, "OnClick")
		assert.equals(1, opened)
		assert.is_false(List():IsShown())
	end)
end)
