local Addon = require("tests.helpers.addon")
local FakeWoW = require("tests.helpers.fakewow")

-- Spells of a small buff table of this spec's own (see buffs_spec.lua for the rules themselves).
local STRENGTH_4, STRENGTH_8, INTELLECT, ARMOR, STONE, FORTITUDE = 1, 2, 3, 4, 10, 20
local SWORD, MACE, SHIELD_CLASS = 7, 4, 4

local function Item(name, subClassID, itemLevel, spellID, effect)
	return { name = name, icon = 1, classID = 0, subClassID = subClassID, itemLevel = itemLevel, minLevel = 1,
		spellID = spellID, effect = effect or (name .. " does something no rule reads.") }
end

local ITEMS = {
	[1] = FakeWoW.BREAD,
	[2] = FakeWoW.WATER,
	[3] = Item("Elixir of Strength", 2, 5, STRENGTH_4),
	[4] = Item("Elixir of More Strength", 2, 20, STRENGTH_8),
	[5] = Item("Elixir of Wisdom", 2, 10, INTELLECT),
	[6] = Item("Scroll of Protection", 4, 1, ARMOR),
	[7] = Item("Sharpening Stone", 8, 5, STONE),
	[8] = Item("Healthstone", 8, 5, 500),
	[9] = Item("Healing Potion", 1, 5, 501, "Restores 70 to 90 health."),
	[100] = { name = "Sword", icon = 1, classID = 2, subClassID = SWORD },
	[101] = { name = "Mace", icon = 1, classID = 2, subClassID = MACE },
	[102] = { name = "Shield", icon = 1, classID = SHIELD_CLASS, subClassID = 6 },
}

local function Bags(...)
	local bag = { size = 16 }
	for slot, itemID in ipairs({ ... }) do bag[slot] = { itemID = itemID, count = 1 } end
	return { [0] = bag }
end

describe("App.Entries with buff items", function()
	local ns

	local function World(fields)
		local world = { items = ITEMS, class = "WARRIOR", auras = {}, weapons = { [16] = { itemID = 100 } } }
		for k, v in pairs(fields) do world[k] = v end
		FakeWoW.Install(world)
	end

	local function Names()
		local names = {}
		for i, entry in ipairs(ns.App.Entries()) do names[i] = entry.name end
		return names
	end

	local function Entry(name)
		for _, entry in ipairs(ns.App.Entries()) do
			if entry.name == name then return entry end
		end
	end

	before_each(function()
		ns = Addon.Load(Addon.LogicFiles())
		ns.BuffData = {
			[STRENGTH_4] = { stats = { { stat = "strength", amount = 4, index = 1 } } },
			[STRENGTH_8] = { stats = { { stat = "strength", amount = 8, index = 1 } } },
			[INTELLECT] = { stats = { { stat = "intellect", amount = 6, index = 1 } } },
			[ARMOR] = { stats = { { stat = "armor", amount = 60, index = 1 } } },
			[STONE] = { enchant = 40, weapons = 2 ^ SWORD, role = "physical" },
			[FORTITUDE] = { stats = { { stat = "armor", amount = 80, index = 1 } } },
		}
		ns.BuffEnchants = { [40] = { "Sharpened", 2 } }
		ns.Options.Init({})
	end)

	after_each(function() FakeWoW.Uninstall() end)

	it("lists missing buffs first, then food and drink, then potions", function()
		World({ bags = Bags(1, 9, 2, 7, 6, 3) })
		assert.same({ "Elixir of Strength", "Scroll of Protection", "Sharpening Stone", "Water", "Bread", "Healing Potion" }, Names())
	end)

	it("sorts each item into the tab of its kind", function()
		World({ bags = Bags(1, 2, 3, 6, 7, 9) })
		local kinds = {}
		for _, entry in ipairs(ns.App.Entries()) do kinds[entry.name] = entry.kind end
		assert.same({ ["Elixir of Strength"] = "elixir", ["Scroll of Protection"] = "buff", ["Sharpening Stone"] = "weapon",
			Water = "drink", Bread = "food", ["Healing Potion"] = "potion" }, kinds)
	end)

	it("leaves out a consumable that is none of these", function()
		World({ bags = Bags(1, 8) })
		assert.same({ "Bread" }, Names())
	end)

	it("leaves out an elixir while its buff is on the player", function()
		World({ bags = Bags(3, 6), auras = { { spellId = STRENGTH_4 } } })
		assert.same({ "Scroll of Protection" }, Names())
	end)

	it("leaves out the weaker elixir while a stronger buff is on, and keeps the stronger one over a weaker buff", function()
		World({ bags = Bags(3, 4), auras = { { spellId = STRENGTH_8 } } })
		assert.same({}, Names())
		World({ bags = Bags(3, 4), auras = { { spellId = STRENGTH_4 } } })
		assert.same({ "Elixir of More Strength" }, Names())
	end)

	it("counts a class spell against an item of the same stat", function()
		World({ bags = Bags(6), auras = { { spellId = FORTITUDE } } })
		assert.same({}, Names())
	end)

	it("shows both strengths of an elixir while neither buff is on", function()
		World({ bags = Bags(3, 4) })
		assert.same({ "Elixir of More Strength", "Elixir of Strength" }, Names())
	end)

	it("does not count a buff the client keeps secret", function()
		World({ bags = Bags(3), auras = { { spellId = STRENGTH_4, secret = true } } })
		assert.same({ "Elixir of Strength" }, Names())
	end)

	it("lists everything in the bags when buffs are not to be left out", function()
		ns.Options.Init({ hideActiveBuffs = false })
		World({ bags = Bags(3, 7), auras = { { spellId = STRENGTH_4 } }, weapons = { [16] = { itemID = 100, enchantID = 40 } } })
		assert.same({ "Elixir of Strength", "Sharpening Stone" }, Names())
	end)

	describe("a weapon item", function()
		it("aims at the main hand while it has no enchant", function()
			World({ bags = Bags(7) })
			assert.equals(16, Entry("Sharpening Stone").targetSlot)
		end)

		it("aims at the off hand once the main hand has one", function()
			World({ bags = Bags(7), weapons = { [16] = { itemID = 100, enchantID = 40 }, [17] = { itemID = 100 } } })
			assert.equals(17, Entry("Sharpening Stone").targetSlot)
		end)

		it("is left out when every weapon has an enchant, it fits none, or the off hand is a shield", function()
			World({ bags = Bags(7), weapons = { [16] = { itemID = 100, enchantID = 40 }, [17] = { itemID = 102 } } })
			assert.same({}, Names())
			World({ bags = Bags(7), weapons = { [16] = { itemID = 101 } } })
			assert.same({}, Names())
			World({ bags = Bags(7), weapons = {} })
			assert.same({}, Names())
		end)
	end)

	describe("the class", function()
		it("does not see buffs it has no use for", function()
			World({ bags = Bags(3, 5, 6), class = "WARRIOR" })
			assert.same({ "Elixir of Strength", "Scroll of Protection" }, Names())
			World({ bags = Bags(3, 5, 6, 7), class = "MAGE" })
			assert.same({ "Elixir of Wisdom", "Scroll of Protection" }, Names())
		end)

		it("sees every buff when it can be either, and with the option Everything", function()
			World({ bags = Bags(3, 5), class = "DRUID" })
			assert.same({ "Elixir of Wisdom", "Elixir of Strength" }, Names())
			ns.Options.Init({ buffRole = "all" })
			World({ bags = Bags(3, 5), class = "WARRIOR" })
			assert.same({ "Elixir of Wisdom", "Elixir of Strength" }, Names())
		end)

		it("is overruled by the option", function()
			ns.Options.Init({ buffRole = "caster" })
			World({ bags = Bags(3, 5), class = "WARRIOR" })
			assert.same({ "Elixir of Wisdom" }, Names())
		end)
	end)

	describe("the player's own buff spells", function()
		local MIGHT, MIGHT_2, WISDOM = 30, 31, 32
		local SPELLS = { [MIGHT] = "Blessing of Might", [MIGHT_2] = "Blessing of Might", [WISDOM] = "Blessing of Wisdom" }

		before_each(function()
			ns.BuffData[MIGHT] = { stats = { { stat = "attackPower", amount = 20, index = 1 } }, family = MIGHT, rank = 1, only = "blessing" }
			ns.BuffData[MIGHT_2] = { stats = { { stat = "attackPower", amount = 35, index = 1 } }, family = MIGHT, rank = 2, only = "blessing" }
			ns.BuffData[WISDOM] = { stats = { { stat = "manaRegen", amount = 10, index = 1, unit = "per5" } }, family = WISDOM, rank = 1, only = "blessing" }
		end)

		it("come first, the strongest rank known of each, as entries that cast the spell on the player", function()
			World({ bags = Bags(1, 3), class = "PALADIN", spells = SPELLS })
			assert.same({ "Blessing of Might", "Blessing of Wisdom", "Elixir of Strength", "Bread" }, Names())
			local might = ns.App.Entries()[1]
			assert.equals(MIGHT_2, might.spell)
			assert.is_nil(might.itemID)
			assert.equals("spell", might.kind)
			assert.equals("player", might.unit)
			assert.is_true(might.stay)
			assert.truthy(might.detail:find("35", 1, true), might.detail)
		end)

		it("are left out once the player has a buff of their group, and come back when it is gone", function()
			World({ bags = Bags(1), class = "PALADIN", spells = SPELLS, auras = { { spellId = MIGHT_2 } } })
			assert.same({ "Bread" }, Names())
			World({ bags = Bags(1), class = "PALADIN", spells = SPELLS })
			assert.same({ "Blessing of Might", "Blessing of Wisdom", "Bread" }, Names())
		end)

		it("are only those the player has learned", function()
			World({ bags = Bags(1), class = "PALADIN", spells = { [MIGHT] = "Blessing of Might" } })
			assert.equals(MIGHT, ns.App.Entries()[1].spell)
			World({ bags = Bags(1), class = "PALADIN", spells = {} })
			assert.same({ "Bread" }, Names())
		end)

		it("follow the role like items do", function()
			World({ bags = Bags(1), class = "WARRIOR", spells = SPELLS })
			assert.same({ "Blessing of Might", "Bread" }, Names())
		end)

		it("are not listed when the option is off, or on a client that does not tell what is learned", function()
			World({ bags = Bags(1), class = "PALADIN" })
			assert.same({ "Bread" }, Names())
			ns.Options.Init({ classSpells = false })
			World({ bags = Bags(1), class = "PALADIN", spells = SPELLS })
			assert.same({ "Bread" }, Names())
		end)
	end)

	it("leaves out potions and bandages when the option is off", function()
		ns.Options.Init({ potions = false })
		World({ bags = Bags(1, 9, 3) })
		assert.same({ "Elixir of Strength", "Bread" }, Names())
	end)

	it("keeps the list open after a buff item, and closes it after food or a potion", function()
		World({ bags = Bags(1, 3, 6, 7, 9) })
		for _, entry in ipairs(ns.App.Entries()) do
			local buff = entry.kind == "elixir" or entry.kind == "buff" or entry.kind == "weapon"
			assert.equals(buff, entry.stay == true, entry.name)
		end
	end)

	it("uses an elixir or a scroll on the player, whatever is targeted", function()
		World({ bags = Bags(1, 3, 6) })
		assert.equals("player", Entry("Elixir of Strength").unit)
		assert.equals("player", Entry("Scroll of Protection").unit)
		assert.is_nil(Entry("Bread").unit)
	end)

	it("shows what the table knows of a text no rule reads, and the text itself otherwise", function()
		World({ bags = Bags(3, 7) })
		local detail = Entry("Elixir of Strength").detail
		assert.truthy(detail:find("4", 1, true) and not detail:find("no rule", 1, true), detail)
		assert.truthy(Entry("Sharpening Stone").detail:find("no rule", 1, true))
	end)

	describe("an open list", function()
		local view

		before_each(function()
			view = { shown = true, renders = 0 }
			function view:Render(entries) self.entries, self.renders = entries, self.renders + 1 end
			function view:IsShown() return self.shown end
			ns.App.Init(view)
		end)

		it("refreshes when a buff the list reads comes or goes", function()
			World({ bags = Bags(3) })
			ns.App.Refresh()
			World({ bags = Bags(3), auras = { { spellId = STRENGTH_4 } } })
			ns.App.OnBuffsChanged()
			assert.equals(2, view.renders)
			assert.equals(0, #view.entries)
		end)

		it("refreshes when a weapon gets its enchant", function()
			World({ bags = Bags(7) })
			ns.App.Refresh()
			World({ bags = Bags(7), weapons = { [16] = { itemID = 100, enchantID = 40 } } })
			ns.App.OnBuffsChanged()
			assert.equals(2, view.renders)
		end)

		it("does not refresh for a buff it does not read, or while closed", function()
			World({ bags = Bags(3) })
			ns.App.Refresh()
			World({ bags = Bags(3), auras = { { spellId = 9999 } } })
			ns.App.OnBuffsChanged()
			assert.equals(1, view.renders)
			view.shown = false
			World({ bags = Bags(3), auras = { { spellId = STRENGTH_4 } } })
			ns.App.OnBuffsChanged()
			assert.equals(1, view.renders)
		end)
	end)
end)
