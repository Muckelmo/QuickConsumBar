-- Sort list entries into kinds, order them and filter them by tab. Pure Lua: no WoW API.
local _, ns = ...

local Groups = {}
ns.Groups = Groups

-- always: the tab shows with no entries too; the others only when they have some.
Groups.TABS = {
	{ key = "all", label = "All", always = true },
	{ key = "food", label = "Food", always = true },
	{ key = "drink", label = "Drink", always = true },
	{ key = "spell", label = "Spells" },
	{ key = "elixir", label = "Elixirs" },
	{ key = "buff", label = "Buffs" },
	{ key = "weapon", label = "Weapon" },
	{ key = "potion", label = "Potions" },
}

-- Enum.ItemConsumableSubclass values.
local POTION, ELIXIR, FLASK, SCROLL, FOOD_AND_DRINK, BANDAGE = 1, 2, 3, 4, 5, 7
local BY_SUBCLASS = { [POTION] = "potion", [BANDAGE] = "potion", [ELIXIR] = "elixir", [FLASK] = "elixir", [SCROLL] = "buff" }

-- Kinds whose items leave a buff: on All they come first, and using one keeps the list open for the next.
Groups.BUFF_KINDS = { spell = true, elixir = true, buff = true, weapon = true }
-- The order of kinds on All: what is missing first, then food and drink together, then what heals in a fight.
Groups.ORDER = { spell = 0, elixir = 1, buff = 2, weapon = 3, food = 4, drink = 4, potion = 5 }

-- effect: from Effect.Parse (or nil). The seated clause decides ("while drinking" -> "drink",
-- "while eating" -> "food"); without it, "drink" when it restores mana and no health; else "food".
function Groups.Kind(effect)
	if not effect then return "food" end
	if effect.seated == "drinking" then return "drink" end
	if effect.seated == "eating" then return "food" end
	local health, mana = false, false
	for _, restore in ipairs(effect.restores) do
		if restore.resource == "health" then health = true elseif restore.resource == "mana" then mana = true end
	end
	if mana and not health then return "drink" end
	return "food"
end

-- The kind of any consumable, or nil for one the list does not show. subClassID: the item's
-- consumable subclass. buff: { weapon, known }, what the buff table says of the item's spell (weapon:
-- it goes on a weapon; known: it leaves a buff), which decides where the subclass does not.
function Groups.KindOf(subClassID, effect, buff)
	if subClassID == FOOD_AND_DRINK then return Groups.Kind(effect) end
	if buff and buff.weapon then return "weapon" end
	if BY_SUBCLASS[subClassID] then return BY_SUBCLASS[subClassID] end
	if buff and buff.known then return "buff" end
	return nil
end

-- The entries in the order of All: by kind (Groups.ORDER), and as they came within a kind.
function Groups.Sort(entries)
	local order, at = Groups.ORDER, {}
	for index, entry in ipairs(entries) do at[entry] = index end
	table.sort(entries, function(a, b)
		local rankA, rankB = order[a.kind] or 0, order[b.kind] or 0
		if rankA ~= rankB then return rankA < rankB end
		return at[a] < at[b]
	end)
	return entries
end

-- Entries of the tab: "all", or a kind (by entry.kind).
function Groups.Filter(entries, tab)
	if tab == "all" then return entries end
	local out = {}
	for _, entry in ipairs(entries) do
		if entry.kind == tab then out[#out + 1] = entry end
	end
	return out
end

-- Count of entries per tab: { all = n, food = n, drink = n }, and each other kind that has entries.
function Groups.Counts(entries)
	local counts = { all = #entries, food = 0, drink = 0 }
	for _, entry in ipairs(entries) do counts[entry.kind] = (counts[entry.kind] or 0) + 1 end
	return counts
end

-- The tabs to show for `counts`: those that always show and those with entries, in order.
function Groups.Visible(counts)
	local out = {}
	for _, tab in ipairs(Groups.TABS) do
		if tab.always or (counts[tab.key] or 0) > 0 then out[#out + 1] = tab end
	end
	return out
end
