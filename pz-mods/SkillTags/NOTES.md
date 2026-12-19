# SkillTags: API notes

This file lists every game API the mod calls, where each one was checked, and how sure I am of it.

## How APIs were checked

The mod was built in a cloud container with **no Project Zomboid install**. I could not read the
vanilla `media/lua` and `media/scripts` folders. Instead I checked the APIs against:

| Source | What it gave | Version |
|---|---|---|
| [PZ-Umbrella / Umbrella](https://github.com/asledgehammer/Umbrella), EmmyLua stubs made from the game | Java class method signatures (`CraftRecipe`, `InputScript`, `ScriptManager`, `Fixing`, `Item`, `Perk`, `IsoGameCharacter`, `UIElement`), vanilla Lua class/field/function **signatures** (`ISToolTipInv`, `ISInventoryPane`, `ISUIElement`, `PZAPI.ModOptions`), the `Events` list | **42.23.0** (commit of 2026-12-14) |
| [Starlit Library](https://github.com/demiurgeQuantified/StarlitLibrary) source (archived; now on Codeberg) | A working B42.15+ `ISToolTipInv.render` hook and its `InventoryUI.onFillItemTooltip` event | 42-1.4.3 |
| [PhobosLib](https://github.com/phobos-dthorga/mod-pz-phobos-lib) source | A working B42 tooltip hook, with comments that describe the vanilla `ISToolTipInv.render` flow line by line; the B42.15+ translation layout (`Translate/EN/*.json`) | 1.67.0 |
| [gotmayonase/pz-modding-guide](https://github.com/gotmayonase/pz-modding-guide) | Mod folder layout, and the 42.15 change of translation files to `.json` | 42.16 |

Umbrella stubs list function **names and signatures** but not their **bodies**. So anything that
depends on *what vanilla does inside* a function is marked **INFERRED** below. Those are the things to check
in game first.

Labels: **VERIFIED** = the signature is in the 42.23 stubs. **INFERRED** = behaviour taken from
mod source or comments, not from vanilla code. **GUESSED** = no source found.

## Recipes (index)

| Call | Status | Notes |
|---|---|---|
| `getScriptManager():getAllCraftRecipes()` → `ArrayList<CraftRecipe>` | VERIFIED | |
| `getScriptManager():getAllBuildableRecipes()` → `ArrayList<CraftRecipe>` | VERIFIED | Unknown if it overlaps with the call above, so recipes are deduped by `getName()`. |
| `CraftRecipe:getName()`, `:getTranslationName()`, `:getCategory()` | VERIFIED | |
| `CraftRecipe:getRequiredSkillCount()`, `:getRequiredSkill(i)` → `CraftRecipe.RequiredSkill` | VERIFIED | |
| `RequiredSkill:getPerk()` → `PerkFactory.Perk`, `:getLevel()` → int | VERIFIED | |
| `CraftRecipe:getXPAwardCount()`, `:getXPAward(i)` → `XpAward:getPerk()` | VERIFIED | Used to give a skill to recipes that have no `SkillRequired` (level 0). |
| `CraftRecipe:getInputs()` → `ArrayList<InputScript>` | VERIFIED | |
| `InputScript:getResourceType()` → `ResourceType` (`ResourceType.Item`) | VERIFIED | Fluid and energy inputs are skipped. |
| `InputScript:getPossibleInputItems()` → `List<Item>` | VERIFIED (signature) / INFERRED (behaviour) | Expected to already resolve `tags[...]` and item lists to concrete items. This is what replaces manual tag resolution. |
| `InputScript:isKeep()`, `:isTool()` | VERIFIED | `true` from either → role TOOL, otherwise MATERIAL. Covers `mode:keep` and tool flags. |
| `InputScript:isAcceptsAnyItem()` | VERIFIED | Wildcard inputs are skipped, or every item would match. |
| `Item:getFullName()` → `"Module.Type"` | VERIFIED | Index key. Matches `InventoryItem:getFullType()`. |

### Which skill a recipe belongs to

1. Every `SkillRequired` entry gives (skill, level).
2. If there are none, every `xpAward` skill gives (skill, level 0). Many B42 recipes give XP without
   a level requirement, and players think of those as belonging to that skill.
3. If there are neither, the recipe goes under **General** (level 0).

If the crafting menu sorts recipes differently, this rule is the one to change, in `Index.lua`
`recipeSkills()`.

## Repair (Fixing)

| Call | Status |
|---|---|
| `getScriptManager():getAllFixing(ArrayList.new())` → `ArrayList<Fixing>` | VERIFIED (the result list is passed in) |
| `Fixing:getName()`, `:getRequiredItem()` → `ArrayList<string>`, `:getFixers()` → `LinkedList<Fixer>`, `:getGlobalItem()` → `Fixer` | VERIFIED |
| `Fixer:getFixerName()`, `:getFixerSkills()` → `LinkedList<FixerSkill>` | VERIFIED |
| `FixerSkill:getSkillName()` → string, `:getSkillLevel()` → int | VERIFIED |
| `Perks.FromString(name)` | VERIFIED |
| Format of a fixer name (`"DuctTape"` vs `"Base.DuctTape"` vs a tag) | GUESSED: tried as `getItem(name)`, then `getItem("Base." .. name)`, else skipped and counted in the log |

## Literature (UNLOCK)

| Call | Status |
|---|---|
| `getScriptManager():getAllItems()` → `ArrayList<Item>` | VERIFIED |
| `Item:getLearnedRecipes()` → `List<string>` | VERIFIED (signature). INFERRED: this is the script's `TeachedRecipes`. |
| `getScriptManager():getCraftRecipe(name)` | VERIFIED |
| `IsoGameCharacter:isRecipeKnown(name)` | VERIFIED (✓/✗ for UNLOCK lines) |
| VHS / recorded media that teach recipes | **No API found.** `zombie.radio.media` in 42.23 has nothing about recipes. A VHS item script with `TeachedRecipes` is still picked up by the `getLearnedRecipes()` pass. |

## Player

| Call | Status |
|---|---|
| `getSpecificPlayer(n)`, `getPlayer()` | VERIFIED |
| `IsoGameCharacter:getPerkLevel(perk)` | VERIFIED |
| `Perk:getId()`, `Perk:getName()` | VERIFIED (`getName` is taken to return the translated name: INFERRED) |
| `isShiftKeyDown()` | VERIFIED (global) |

## Tooltip

`ISToolTipInv` fields `item`, `tooltip`, `followMouse`, `contextMenu`, method `render()`: VERIFIED.

**Default path: wrap the render function.** `ISToolTipInv.render` is wrapped (the original is kept and always called).
While the original runs, `self.setHeight` and `self.setWidth` are swapped on the *instance* for
wrappers that add room for our block. Our block is drawn after the original returns, then the instance fields are put back.
INFERRED from PhobosLib's description of vanilla: render measures with `DoTooltip`, then calls `setWidth/setHeight`, then
draws the background at `self.width/self.height`, then renders `DoTooltip` again. If vanilla never calls
`setHeight`, nothing is drawn and one warning is logged. Other mods that wrap `render` the same way stack correctly,
because each wrapper adds its own height.

**Starlit path.** If `require("Starlit/client/ui/InventoryUI")` succeeds, the mod subscribes to
`InventoryUI.onFillItemTooltip:addListener(fn(tooltip, layout, item))` and adds rows with
`layout:addItem()` → `LayoutItem:setLabel(text, r,g,b,a)` / `:setValue(text, r,g,b,a)`. Our
render wrap is **not** installed. VERIFIED from Starlit 42.15 source. Note that Starlit is archived on GitHub,
so the Workshop copy may differ.

## Inventory / loot pane

| Call | Status |
|---|---|
| `ISInventoryPane:drawItemDetails(item, y, xoff, yoff, red)` | VERIFIED (signature in 42.23) |
| Row top = `self.headerHgt + y * self.itemHgt + yoff` | INFERRED (from B41 vanilla, where `y` is the row index) |
| `self.headerHgt`, `self.itemHgt`, `self.column2` | VERIFIED (fields in the 42.23 stubs) |
| Icon sits just left of `column2` | INFERRED; the badge is drawn at `column2 - 2`, right-aligned |
| `ISInventoryPane:render()` | VERIFIED; wrapped to draw the active-skill label |
| `drawRect`, `drawTextRight`, `drawRectStatic`, `drawTextStatic` | VERIFIED (ISUIElement) |
| Loot and inventory both use `ISInventoryPane` | INFERRED (B41 and B42 both do this, via `ISInventoryPage`) |

## Mod options

`PZAPI.ModOptions:create(id, name)` → options with `:addTitle`, `:addTickBox(id,name,value,tooltip)`,
`:addKeyBind(id,name,key,tooltip)`, `:addDescription`, `:getOption(id):getValue()`. All VERIFIED
against `lua/client/PZAPI/ModOptions.lua` stubs. Key code `0` = unbound (INFERRED; it is LWJGL `KEY_NONE`).

## Events

`Events.OnGameStart` (client, after scripts load) builds the index. `Events.OnKeyPressed` handles the
hotkey. Both VERIFIED in Umbrella `events.lua`.

## Files and translations

- 42.15+ translations: `media/lua/shared/Translate/EN/<Table>.json`, a flat JSON object of
  `key: text` in UTF-8 (VERIFIED from PhobosLib 42.15). Files used here: `IG_UI.json` for `IGUI_` keys and
  `UI.json` for `UI_` keys (mod options).
- Layout: `SkillTags/mod.info` + `SkillTags/42/mod.info` + `SkillTags/42/media/...` + `SkillTags/common/`.

## Mutie's Tooltips detection

GUESSED. I could not find its mod id. The mod checks `getActivatedMods()` for
`MutiesTooltips`, `MutieTooltips`, `Muties_Tooltips` (each with and without a leading `\`). If you
know the real id, add it to `MUTIE_IDS` in `Compat.lua`.

## Glyphs

The vanilla fonts may lack `✓ ✗ ─ –`. The mod measures each glyph with `getTextManager():MeasureStringX` and
falls back to ASCII (`+`, `x`, `-`) when the width is 0. INFERRED: a missing glyph measures 0.
