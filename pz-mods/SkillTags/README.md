# Crafting Uses: Skill Tags (`SkillTags`)

A Project Zomboid **Build 42** mod (42.22+, singleplayer and multiplayer). It shows what each item is used for in
crafting, grouped by skill, so you know what to loot.

It only changes what you see. It runs on the client and changes no items, recipes, loot or server state.

## Features

**Tooltip section** under the vanilla item tooltip:

```
─ Crafting Uses ─
Tailoring  TOOL  2 recipes  Lv 1–4
Hold Shift for full list
```

- One line per skill and role. The skill name is coloured. Roles are:
  - **TOOL**: kept
  - **MATERIAL**: consumed
  - **REPAIR**: used to fix items
  - **UNLOCK**: literature that teaches recipes
- **Hold Shift** to list each recipe. **✓** (green) means your level meets the requirement, or for UNLOCK
  that you already know the recipe. **✗** (grey) means it doesn't. Each group lists at most 12 recipes, then "...and N more".
- Items used in **25+ recipes** collapse to `Common material (N recipes)` until you hold Shift.
- Items with no uses show a faded `No crafting uses`.

**Skill highlight mode.** Bind the hotkey in Mod Options. Each press cycles through the skills, then off.
Inventory and loot rows with items used by that skill get a soft tint, and the pane shows `Highlight: <Skill>`.

**Inventory badges** (on by default). A small skill-coloured initial sits next to the item icon. `+` means
the item is used by several skills.

### How a recipe's skill is picked

1. Each `SkillRequired` skill, at its level.
2. If there are none, each `xpAward` skill, at level 0.
3. If there are neither, **General**.

Tag inputs (`tags[...]`) are expanded to every matching item. Fluid, energy and "any item" inputs are ignored.

## Options (Main menu → Options → Mods)

| Option | Default |
|---|---|
| Show crafting uses in item tooltips | on |
| Show skill badges on inventory items | on |
| Collapse common materials (25+ recipes) | on |
| Only show skills I have levels in | off |
| Always show the full recipe list | off |
| Hide Cooking when Mutie's Tooltips is active | on |
| Cycle skill highlight (hotkey) | unbound |

## Install

Copy the `SkillTags` folder to `%UserProfile%\Zomboid\mods\SkillTags`. The folder must contain `mod.info`, `42/` and
`common/`. Then enable **Crafting Uses: Skill Tags** in the Mods menu.

## Compatibility

- **Other tooltip mods.** The mod wraps `ISToolTipInv.render` and always calls the original. It only enlarges the
  panel while the original runs, so other mods that wrap the same function still run. It never replaces vanilla.
- **Starlit Library.** If it's installed, the section is added through Starlit's `onFillItemTooltip` event
  instead of the render wrapper.
- **Mutie's Tooltips.** Cooking lines can be hidden, because Mutie's already lists food uses. The mod id used for
  detection is a guess (see NOTES.md).
- **Modded recipes** are indexed too. Each recipe is indexed inside its own `pcall`, so one broken modded recipe is logged
  and skipped without stopping the rest.
- **Multiplayer.** The mod runs only on the client, so there's nothing to install on the server for it to work.
  The server still needs it in its mod list if the server requires matching mods.

## Performance

The index is built once at game start and logged as `[SkillTags] index built: ... N ms`. Hovering an item is a
table lookup. Tooltip lines are cached per item for 500 ms.

## Debug console

```lua
SkillTags.dump("Base.Needle")   -- print every indexed use of an item
SkillTags.rebuild()             -- rebuild the index
```

## Testing

`tests/run_all.sh` runs the mock tests with `lua5.1`. They cover the index logic, tooltip lines, both tooltip paths,
stacking with another tooltip mod, badges, highlight cycling, and recovery from errors. The mock follows the B42.23 API
signatures, but **it is not the game**. Check in game, with `-debug`:

1. Hover over a needle, thread, scrap metal, propane torch, hammer, plank, a magazine and a junk item. Compare with the crafting menu.
2. Hold Shift. The ✓/✗ marks should match your levels.
3. Bind the hotkey and cycle it over a full loot container. Check the badges.
4. Search `Zomboid\console.txt` for `[SkillTags]` and `ERROR`.
5. Enable one other tooltip mod and check that both sections draw.

See NOTES.md for which APIs were verified and which were inferred.
