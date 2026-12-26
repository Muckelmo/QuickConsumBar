local Addon = require("tests.helpers.addon")

-- A small table of its own, so the rules are pinned and not this patch's numbers.
local STRENGTH_4, STRENGTH_8, MONGOOSE, FORTITUDE, MEAL, WELL_FED, UNKNOWN = 1, 2, 3, 4, 5, 6, 99
local STONE_2, STONE_3, WEIGHT_2, OIL, LURE = 10, 11, 12, 13, 14
local SWORD, MACE, DAGGER, POLE = 7, 4, 15, 20

local function Data()
	return {
		[STRENGTH_4] = { stats = { { stat = "strength", amount = 4, index = 1 } } },
		[STRENGTH_8] = { stats = { { stat = "strength", amount = 8, index = 1 } } },
		[MONGOOSE] = { stats = { { stat = "agility", amount = 25, index = 1 },
			{ stat = "critChance", amount = 2, index = 2, unit = "percent" } } },
		[FORTITUDE] = { stats = { { stat = "stamina", amount = 3, index = 1 } } },
		[MEAL] = { via = { WELL_FED } },
		[WELL_FED] = { stats = { { stat = "stamina", amount = 2, index = 1 }, { stat = "spirit", amount = 2, index = 2 } } },
		[STONE_2] = { enchant = 40, weapons = 2 ^ SWORD + 2 ^ DAGGER, role = "physical" },
		[STONE_3] = { enchant = 41, weapons = 2 ^ SWORD + 2 ^ DAGGER, role = "physical" },
		[WEIGHT_2] = { enchant = 50, weapons = 2 ^ MACE, role = "physical" },
		[OIL] = { enchant = 60, role = "caster" },
		[LURE] = { enchant = 70, weapons = 2 ^ POLE },
	}
end
local ENCHANTS = { [40] = { "Sharpened", 2 }, [41] = { "Sharpened", 3 }, [50] = { "Weighted", 2 } }

describe("Buffs", function()
	local Buffs

	before_each(function()
		local ns = Addon.Load({ "Buffs" })
		ns.BuffData, ns.BuffEnchants = Data(), ENCHANTS
		Buffs = ns.Buffs
	end)

	local function State(...)
		return Buffs.State({ ... })
	end
	local function Aura(spellID, ...)
		return { spellId = spellID, points = { ... } }
	end

	describe("an item is covered", function()
		it("while its own buff is on the player", function()
			assert.is_true(Buffs.Covered(STRENGTH_4, State(Aura(STRENGTH_4))))
			assert.is_false(Buffs.Covered(STRENGTH_4, State()))
		end)

		it("while a stronger buff of the same stat is on, but not a weaker one", function()
			assert.is_true(Buffs.Covered(STRENGTH_4, State(Aura(STRENGTH_8))))
			assert.is_false(Buffs.Covered(STRENGTH_8, State(Aura(STRENGTH_4))))
		end)

		it("only when every stat it gives is there", function()
			assert.is_false(Buffs.Covered(WELL_FED, State(Aura(FORTITUDE)))) -- Stamina, but no Spirit
			assert.is_false(Buffs.Covered(MONGOOSE, State(Aura(STRENGTH_8))))
		end)

		it("by the amount the client shows for a buff, which talents can raise", function()
			assert.is_false(Buffs.Covered(STRENGTH_8, State(Aura(STRENGTH_4))))
			assert.is_true(Buffs.Covered(STRENGTH_8, State(Aura(STRENGTH_4, 9))))
		end)

		it("not by a buff the table does not know, whatever it gives", function()
			assert.is_false(Buffs.Covered(STRENGTH_4, State(Aura(UNKNOWN, 50))))
		end)

		it("a meal, while the buff it casts is on, or its stats are", function()
			assert.is_true(Buffs.Covered(MEAL, State(Aura(WELL_FED))))
			assert.is_false(Buffs.Covered(MEAL, State(Aura(FORTITUDE))))
		end)

		it("never by stats when the table does not know it", function()
			assert.is_false(Buffs.Covered(UNKNOWN, State(Aura(STRENGTH_8))))
			assert.is_true(Buffs.Covered(UNKNOWN, State(Aura(UNKNOWN))))
			assert.is_false(Buffs.Covered(nil, State()))
		end)
	end)

	describe("a weapon item", function()
		local function Hands(main, off)
			return { [Buffs.MAIN_HAND] = main, [Buffs.OFF_HAND] = off }
		end

		it("goes on the main hand first, then on the off hand", function()
			local sword = { subClassID = SWORD }
			assert.equals(Buffs.MAIN_HAND, Buffs.WeaponSlot(STONE_2, Hands(sword, { subClassID = DAGGER })))
			assert.equals(Buffs.OFF_HAND, Buffs.WeaponSlot(STONE_2, Hands({ subClassID = SWORD, enchantID = 40 }, { subClassID = DAGGER })))
		end)

		it("is not needed when every weapon it fits has an enchant", function()
			assert.is_nil(Buffs.WeaponSlot(STONE_2, Hands({ subClassID = SWORD, enchantID = 40 })))
			assert.is_nil(Buffs.WeaponSlot(STONE_2, Hands({ subClassID = SWORD, enchantID = 999 })))
		end)

		it("goes over a weaker enchant of its own series only", function()
			assert.equals(Buffs.MAIN_HAND, Buffs.WeaponSlot(STONE_3, Hands({ subClassID = SWORD, enchantID = 40 })))
			assert.is_nil(Buffs.WeaponSlot(STONE_2, Hands({ subClassID = SWORD, enchantID = 41 })))
			assert.is_nil(Buffs.WeaponSlot(STONE_3, Hands({ subClassID = SWORD, enchantID = 50 })))
		end)

		it("skips a weapon it does not fit and a hand without a weapon", function()
			assert.is_nil(Buffs.WeaponSlot(STONE_2, Hands({ subClassID = MACE })))
			assert.equals(Buffs.MAIN_HAND, Buffs.WeaponSlot(WEIGHT_2, Hands({ subClassID = MACE })))
			assert.is_nil(Buffs.WeaponSlot(STONE_2, Hands(nil, nil)))
			assert.is_nil(Buffs.WeaponSlot(STONE_2, nil))
		end)

		it("fits any weapon when the table names none", function()
			assert.equals(Buffs.MAIN_HAND, Buffs.WeaponSlot(OIL, Hands({ subClassID = MACE })))
		end)

		it("takes an enchanted hand when asked to list it anyway", function()
			assert.equals(Buffs.MAIN_HAND, Buffs.WeaponSlot(STONE_2, Hands({ subClassID = SWORD, enchantID = 41 }), true))
			assert.is_nil(Buffs.WeaponSlot(STONE_2, Hands({ subClassID = MACE, enchantID = 41 }), true))
		end)

		it("is told apart from other buff items", function()
			assert.is_true(Buffs.IsWeapon(STONE_2))
			assert.is_false(Buffs.IsWeapon(STRENGTH_4))
			assert.is_false(Buffs.IsWeapon(nil))
		end)
	end)

	describe("who wants an item", function()
		it("goes by its stats: physical, caster, or everyone's", function()
			assert.is_true(Buffs.Wanted(STRENGTH_4, "physical"))
			assert.is_false(Buffs.Wanted(STRENGTH_4, "caster"))
			assert.is_true(Buffs.Wanted(FORTITUDE, "physical"))
			assert.is_true(Buffs.Wanted(FORTITUDE, "caster"))
		end)

		it("keeps an item with one stat for the role", function()
			assert.is_true(Buffs.Wanted(MEAL, "physical")) -- Stamina is everyone's, Spirit a caster's
		end)

		it("goes by the role of a weapon item; one without a role is anyone's", function()
			assert.is_true(Buffs.Wanted(STONE_2, "physical"))
			assert.is_false(Buffs.Wanted(STONE_2, "caster"))
			assert.is_true(Buffs.Wanted(OIL, "caster"))
			assert.is_false(Buffs.Wanted(OIL, "physical"))
			assert.is_true(Buffs.Wanted(LURE, "caster"))
		end)

		it("is everyone with the role all, and for an item the table does not know", function()
			for spellID in pairs(Data()) do assert.is_true(Buffs.Wanted(spellID, "all")) end
			assert.is_true(Buffs.Wanted(UNKNOWN, "caster"))
		end)
	end)

	describe("the role of a class", function()
		it("is fixed for classes that are one thing", function()
			assert.equals("physical", Buffs.Role("WARRIOR"))
			assert.equals("caster", Buffs.Role("MAGE"))
		end)

		it("follows the primary stat of the specialization for classes that can be either", function()
			assert.equals("caster", Buffs.Role("DRUID", 4))
			assert.equals("physical", Buffs.Role("DRUID", 2))
			assert.equals("all", Buffs.Role("DRUID", nil))
			assert.equals("all", Buffs.Role(nil, nil))
		end)
	end)

	describe("the signature", function()
		it("changes with a known buff, its amount or a weapon enchant, and with nothing else", function()
			local hands = { [Buffs.MAIN_HAND] = { subClassID = SWORD } }
			local base = Buffs.Signature({ Aura(STRENGTH_4) }, hands)
			assert.equals(base, Buffs.Signature({ Aura(STRENGTH_4), Aura(UNKNOWN) }, hands))
			assert.is_false(base == Buffs.Signature({ Aura(STRENGTH_4), Aura(FORTITUDE) }, hands))
			assert.is_false(base == Buffs.Signature({ Aura(STRENGTH_4, 6) }, hands))
			assert.is_false(base == Buffs.Signature({ Aura(STRENGTH_4) }, { [Buffs.MAIN_HAND] = { subClassID = SWORD, enchantID = 40 } }))
		end)
	end)

	describe("the effect to show", function()
		local function Parsed(fields)
			local effect = { text = "Erhöht die Stärke 1 Stunde lang um 4.", restores = {}, buffs = {}, procs = {}, other = { "x" } }
			for k, v in pairs(fields or {}) do effect[k] = v end
			return effect
		end

		it("takes its stats from the table when the parser read none", function()
			local effect = Buffs.Effect(Parsed(), STRENGTH_4)
			assert.equals("strength", effect.buffs[1].stat)
			assert.equals(4, effect.buffs[1].amount)
			assert.equals(1, effect.buffs[1].sign)
			assert.equals(0, #effect.other)
		end)

		it("shows stats of one amount as one group", function()
			local effect = Buffs.Effect(Parsed(), MEAL)
			assert.equals(effect.buffs[1].group, effect.buffs[2].group)
			local two = Buffs.Effect(Parsed(), MONGOOSE)
			assert.is_false(two.buffs[1].group == two.buffs[2].group)
		end)

		it("leaves what the parser read, what is still loading, and what the table does not know", function()
			local read = Parsed({ buffs = { { stat = "strength", amount = 4 } } })
			assert.is_true(Buffs.Effect(read, STRENGTH_4) == read)
			local loading = Parsed({ partial = "gap" })
			assert.is_true(Buffs.Effect(loading, STRENGTH_4) == loading)
			local unknown = Parsed()
			assert.is_true(Buffs.Effect(unknown, UNKNOWN) == unknown)
			assert.is_nil(Buffs.Effect(nil, STRENGTH_4))
		end)

		it("never changes the parser's own effect, which is shared", function()
			local parsed = Parsed()
			Buffs.Effect(parsed, STRENGTH_4)
			assert.equals(0, #parsed.buffs)
			assert.equals(1, #parsed.other)
		end)
	end)
end)

describe("BuffData", function()
	local ns = Addon.Load({ "BuffData", "Buffs" })

	it("gives every spell stats, a buff it casts, or a weapon enchant", function()
		for spellID, record in pairs(ns.BuffData) do
			local has = (record.stats and #record.stats > 0) or (record.via and #record.via > 0) or record.enchant
			assert.truthy(has, "empty record " .. spellID)
		end
	end)

	it("knows every buff a spell casts in turn", function()
		for spellID, record in pairs(ns.BuffData) do
			for _, cast in ipairs(record.via or {}) do
				assert.truthy(ns.BuffData[cast], spellID .. " casts the unknown " .. cast)
			end
		end
	end)

	it("has amounts above zero and stat keys Buffs can sort by role", function()
		for spellID, record in pairs(ns.BuffData) do
			for _, stat in ipairs(record.stats or {}) do
				assert.truthy(stat.amount > 0 and stat.index >= 1, "bad stat in " .. spellID)
				assert.equals("string", type(stat.stat))
			end
		end
	end)
end)
