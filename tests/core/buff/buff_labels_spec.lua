local Addon = require("tests.helpers.addon")

-- A stat of the buff data without a label would show its raw key in the list ("+9 thorns").
describe("buff data labels", function()
	local ns = Addon.Load(Addon.WithEffects({ "BuffData" }))

	local function Key(stat)
		return stat == "health" and "statHealth" or stat
	end

	it("every stat a buff gives has a label, short and long", function()
		for spellID, record in pairs(ns.BuffData) do
			for _, stat in ipairs(record.stats or {}) do
				for style, labels in pairs({ short = ns.EffectFormat.LABELS.short, long = ns.EffectFormat.LABELS.long }) do
					assert.truthy(labels[Key(stat.stat)], "no " .. style .. " label for " .. stat.stat .. " (spell " .. spellID .. ")")
				end
			end
		end
	end)

	-- The buff items are shown in German and English; the other languages fall back to English.
	it("German has a label for each of them too", function()
		local own = ns.EffectLanguages.labels.deDE
		for _, record in pairs(ns.BuffData) do
			for _, stat in ipairs(record.stats or {}) do
				assert.truthy(own.short[Key(stat.stat)] and own.long[Key(stat.stat)], "deDE has no label for " .. stat.stat)
			end
		end
	end)
end)
