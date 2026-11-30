# Unified Conveniences

A lightweight WoW: Forever QoL addon.

## Features

- **Craft Timer** Shows total craft times in the create buttons and crafting cast bar.
    - `Create [0:03]` and `Create All [17][0:51]`.
- **Transport Destinations** Shows fixed routes for Zeppelin Masters, boat and skycutter staff, Druid flight masters, and Sanath Lim-yo on mouseover tooltips and available nameplates.
	
<p align="center">
  <img src="/.previews/zeppelin-destinations-12136.png" alt="Snurk Bucksquick with zeppelin master destination."/>
</p>

- **Friendly Indicators** Marks party members ▼, favourite friends ★, friends ●, and guildmates ■ with configurable colours.
- **Loot Sparkles** Highlights nearby quest objects, gathering nodes, and other interactables with configurable colours. Uses WoW's Interact Key targeting.
- **Tooltips** Follows the cursor with screen-edge clearance and optionally shows selected IDs for items, spells, NPCs, and more.
- **Tracking Manager** reapplies tracking while alive and out of combat. Choose **Off**, **Smart**, or an available tracking spell. Smart prioritises gathering and falls back to tracking the current target’s creature type. Dwarves can enable **Find Treasure** independently.
- Left-click the minimap button for quick tracking settings. Right-click to open the addon options.

## Installation

- Copy `UnifiedConveniences/` into `~/World of Warcraft/_forever_/Interface/AddOns/`

## Known Bugs
- Tooltip flicker when hovering over Questie icons.
    - **Fix:** Reopen the map.
