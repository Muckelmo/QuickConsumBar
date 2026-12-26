local Addon = require("tests.helpers.addon")
local FakeWoW = require("tests.helpers.fakewow")

describe("Player", function()
	after_each(function() FakeWoW.Uninstall() end)

	local Player = Addon.Load({ "Player" }).Player

	it("returns the player level", function()
		FakeWoW.Install({ level = 23 })
		assert.equals(23, Player.Level())
	end)

	it("reports combat lockdown", function()
		FakeWoW.Install({ combat = true })
		assert.is_true(Player.InCombat())
		FakeWoW.Install({})
		assert.is_false(Player.InCombat())
	end)

	describe("FullColor", function()
		local NORMAL, FULL = { r = 1, g = 1, b = 1 }, { r = 0.5, g = 0.5, b = 0.5 }
		local Reveal = FakeWoW.Reveal

		it("never compares secret health (the fake raises an error if it does)", function()
			FakeWoW.Install({ health = { 100, 100 } })
			assert.is_false(pcall(function() return UnitHealth("player") >= 1 end))
			assert.equals(FULL, Reveal(Player.FullColor("health", NORMAL, FULL)))
		end)

		it("gives a secret colour for health: it can only be passed on", function()
			FakeWoW.Install({ health = { 100, 100 } })
			local color = Player.FullColor("health", NORMAL, FULL)
			local r = color:GetRGB()
			assert.is_false(pcall(function() return r > 0.5 end))
		end)

		it("is the full colour only at 100 % health", function()
			FakeWoW.Install({ health = { 99, 100 } })
			assert.equals(NORMAL, Reveal(Player.FullColor("health", NORMAL, FULL)))
		end)

		it("reads readable mana directly", function()
			FakeWoW.Install({ mana = { 100, 100 } })
			assert.equals(FULL, Reveal(Player.FullColor("mana", NORMAL, FULL)))
			FakeWoW.Install({ mana = { 10, 100 } })
			assert.equals(NORMAL, Reveal(Player.FullColor("mana", NORMAL, FULL)))
		end)

		it("lets the client decide for secret mana", function()
			FakeWoW.Install({ mana = { 100, 100 }, secretMana = true })
			assert.equals(FULL, Reveal(Player.FullColor("mana", NORMAL, FULL)))
		end)

		it("needs readable full mana and full health for both", function()
			FakeWoW.Install({ health = { 100, 100 }, mana = { 100, 100 } })
			assert.equals(FULL, Reveal(Player.FullColor("both", NORMAL, FULL)))
			FakeWoW.Install({ health = { 100, 100 }, mana = { 10, 100 } })
			assert.equals(NORMAL, Reveal(Player.FullColor("both", NORMAL, FULL)))
			FakeWoW.Install({ health = { 100, 100 }, mana = { 100, 100 }, secretMana = true })
			assert.equals(NORMAL, Reveal(Player.FullColor("both", NORMAL, FULL)))
		end)

		it("counts no mana bar as full mana", function()
			FakeWoW.Install({ health = { 100, 100 }, mana = { 0, 0 } })
			assert.equals(FULL, Reveal(Player.FullColor("both", NORMAL, FULL)))
		end)

		it("falls back to the normal colour without colour curves", function()
			FakeWoW.Install({ health = { 100, 100 } })
			C_CurveUtil = nil
			assert.equals(NORMAL, Reveal(Player.FullColor("health", NORMAL, FULL)))
		end)
	end)
end)

describe("Player buffs and weapons", function()
	after_each(function() FakeWoW.Uninstall() end)

	local Player = Addon.Load({ "Player" }).Player
	local SWORD = { name = "Sword", classID = 2, subClassID = 7 }
	local SHIELD = { name = "Shield", classID = 4, subClassID = 6 }

	it("reads the player's buffs with their amounts", function()
		FakeWoW.Install({ auras = { { spellId = 1243, points = { 4 } }, { spellId = 673 } } })
		local auras = Player.Auras()
		assert.equals(2, #auras)
		assert.equals(1243, auras[1].spellId)
		assert.same({ 4 }, auras[1].points)
		assert.same({}, auras[2].points)
	end)

	it("leaves out a buff whose spell the client keeps secret", function()
		FakeWoW.Install({ auras = { { spellId = 1243, secret = true }, { spellId = 673 } } })
		local auras = Player.Auras()
		assert.equals(1, #auras)
		assert.equals(673, auras[1].spellId)
	end)

	it("reads no buffs on a client without the aura API", function()
		FakeWoW.Install({})
		assert.same({}, Player.Auras())
	end)

	it("reads the weapons in the hands, with their temporary enchant", function()
		FakeWoW.Install({ items = { [1] = SWORD, [2] = SHIELD }, weapons = { [16] = { itemID = 1, enchantID = 40 }, [17] = { itemID = 1 } } })
		local weapons = Player.Weapons()
		assert.equals(7, weapons[16].subClassID)
		assert.equals(40, weapons[16].enchantID)
		assert.is_nil(weapons[17].enchantID)
	end)

	it("has no entry for a hand with a shield or nothing", function()
		FakeWoW.Install({ items = { [1] = SWORD, [2] = SHIELD }, weapons = { [16] = { itemID = 1 }, [17] = { itemID = 2 } } })
		assert.is_nil(Player.Weapons()[17])
		FakeWoW.Install({ items = {}, weapons = {} })
		assert.same({}, Player.Weapons())
	end)

	it("gives the class, and none on a client that does not tell", function()
		FakeWoW.Install({ class = "WARRIOR" })
		assert.equals("WARRIOR", Player.Class())
		FakeWoW.Uninstall()
		FakeWoW.Install({})
		assert.is_nil(Player.Class())
	end)
end)
