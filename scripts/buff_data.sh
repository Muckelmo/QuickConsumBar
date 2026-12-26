#!/usr/bin/env bash
# Make QuickConsumBar/core/buff/BuffData.lua, what each buff spell gives, from the game's public data
# tables on wago.tools (the WoW Forever product). Run it again after a game patch that changes
# consumables or class buffs.
#
# Usage: scripts/buff_data.sh            # download the tables (once, to .tools/db2) and write the file
#        scripts/buff_data.sh --fresh    # download them again first
#        scripts/buff_data.sh --report   # only print the aura types no stat is known for
# Needs Lua 5.1 (see LUA in .env) and curl.
set -euo pipefail
. "$(dirname "$0")/env.sh"
cd "$ROOT"

CACHE="$ROOT/.tools/db2"
TABLES=(Item ItemSparse ItemEffect ItemXItemEffect Spell SpellName SpellEffect SpellMisc SpellDuration
	SkillLine SkillLineAbility SpellItemEnchantment SpellEquippedItems SpellReagents)

[[ "${1:-}" == "--fresh" ]] && rm -rf "$CACHE"
mkdir -p "$CACHE"
for table in "${TABLES[@]}"; do
	file="$CACHE/$table.enUS.csv"
	if [[ ! -s "$file" ]]; then
		curl -fsS -A "qcb-buff-data" -o "$file.part" "https://wago.tools/db2/$table/csv?product=wowf&locale=enUS"
		mv "$file.part" "$file"
	fi
done

if [[ "${1:-}" == "--report" ]]; then
	lua51 scripts/buff_data.lua "$CACHE" - report
else
	lua51 scripts/buff_data.lua "$CACHE" QuickConsumBar/core/buff/BuffData.lua
fi
