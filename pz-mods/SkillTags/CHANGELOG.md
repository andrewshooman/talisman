# Changelog

## 0.1.0 (unreleased, not yet tested in game)

- Index of crafting uses for every item, built once at game start, covering:
  - craft and build recipes, with tag inputs expanded to their items
  - repair (fixing) scripts
  - literature that teaches recipes
- Tooltip section: skill, role (TOOL, MATERIAL, REPAIR, UNLOCK), recipe count and level range. Hold Shift to list each
  recipe with ✓/✗ for your level. Common items (25+ recipes) collapse to one line. Items with no uses show a faded line.
- Skill highlight hotkey (unbound by default) tints matching inventory and loot rows and shows the active skill.
- Skill badges on inventory items.
- Mod options: tooltip, badges, collapse common, only my skills, always expand, hide Cooking with Mutie's Tooltips, hotkey.
- Uses Starlit Library's tooltip event when it is installed; otherwise wraps the tooltip render without replacing it.
- Log lines start with `[SkillTags]`. Each recipe is indexed in its own pcall.
