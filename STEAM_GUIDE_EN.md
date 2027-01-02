<!-- 指南網址：https://steamcommunity.com/sharedfiles/filedetails/?id=3830047545 -->
<!-- Steam guide source (English). The full description lives in this guide; the Workshop page only has a summary. Format and sync: pz-family-docs/release.md "完整說明：Steam 指南" -->
<!-- 標題：📖 Minidoracat Build Anything Mod Guide: Build Window, Blueprints, Materials, Wiring and Dismantling -->
<!-- 摘要：A picture guide to Minidoracat Build Anything: searching, tabs, sub-kinds, sources and favorites in the build window, the eyedropper and picking a tile with a right-click, full sets, build recipes from vanilla and other mods, placing, dragging rows and batches, turning to all four edges of a tile, the quick pick bar and placing keys, the rules for walls, posts, doors and windows, garage and double doors, curtains, stairs, ramps, roofs, basements (including filling them back in), furniture, lights and containers, materials, tools and XP, the hardcore options (skill levels and vanilla recipe materials), switches and wiring, dismantling, blueprints (planning, the Roof Helper, placing, the blueprint panel, building from a blueprint with supply boxes, the library, share codes and import, capturing a building) and gamepad controls, plus the admin panel, the sandbox options, how to turn off other mods' facilities, the API for mod authors, known limitations and what to do before removing the mod. -->
<!-- Screenshots: docs/screenshots/steam/en/ -->
=== 🚀 Quick start
[b]中文版：[/b] [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3830047491]Minidoracat Build Anything MOD 完整說明[/url]
https://steamcommunity.com/sharedfiles/filedetails/?id=3830045886
📺 [b]Video tutorial (5 episodes):[/b] [url=https://www.youtube.com/playlist?list=PLCnfX1vOMSsA]Project Zomboid Build Anything Mod Complete Tutorial[/url]
Build with any loaded tile, including other mods' tile packs; you pay for what you build with materials.
{{img:01-overview-en.jpg}}
[olist]
[*] [b]Open the window[/b]: click the Build Anything button on the family toolbar (a hammer and a handsaw).
[*] [b]Find something[/b]: search by name, or narrow it down with the tabs and kinds.
[*] [b]Check the details[/b]: select an item, and the right side lists materials, tools and how it is removed.
[*] [b]Get the materials[/b]: keep them in your bags, on the ground next to you or in containers right around you.
[*] [b]Place it[/b]: press Build or double-click the item, then click the ground, and your character walks over and builds.
[*] [b]Drag a row[/b]: hold the left button and drag for walls, posts, floors, fences or roofs.
[*] [b]Build a whole house from a blueprint[/b]: press Plan and draw it, press Done to open the blueprint panel, then press Build from blueprint, see Blueprints: planning.
[/olist]
[h3]Requirements[/h3]
[list]
[*] [b]Required[/b]: [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3789836701]Minidoracat UI Library[/url]
[*] [b]Optional[/b]: [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3819478078]Minidoracat Safehouse[/url], whose safehouse permissions decide where you can build.
[*] [b]Optional[/b]: [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3827762894]Minidoracat Quests & Achievements[/url] (a version that supports this): each thing you pay materials for counts as 1 build.
[*] [b]Not counted for build quests[/b]: build cheat, builds that took no materials, and in-place replacements.
[/list]
[h3]Where it works[/h3]
[list]
[*] [b]Single player and multiplayer[/b]: in multiplayer the server must enable this mod, and it decides what can be built and what it costs.
[*] [b]Split screen[/b]: only the first player can open Build Anything.
[*] [b]Adding mid-save[/b]: fine.
[*] [b]Removing mid-save[/b]: everything you built stays, but a few things change, so read Before removing this mod first.
[/list]
[h3]Other ways to open the window[/h3]
[list]
[*] [b]Hotkey[/b]: none by default, so set Open or close the build window under Minidoracat Build Anything in OPTIONS > KEY BINDINGS.
[*] [b]Hide the toolbar button[/b]: untick Show toolbar button in OPTIONS > MODS > Build Anything, then use the hotkey.
[*] [b]Window opacity[/b]: drag the Opacity slider at the top of the window, 30% to 100% in steps of 5% (100% by default); only the background fades. You can also change it in OPTIONS > MODS > Build Anything.
[*] [b]First time[/b]: while the window shows Cataloging tiles N%, you can already search what is done so far.
[*] [b]Sort the tile catalog on first use[/b]: an option in OPTIONS > MODS > Build Anything, off by default. With it on, sorting starts the first time you use Build Anything, takes a few seconds and the game may feel less smooth; loading a save doesn't get faster. It applies the next time you enter the game.
[/list]
[h3]Roof display[/h3]
Roofs fade out while you build. Change that with Roof display at the top of the Build Anything window and the roof helper, or in OPTIONS > MODS > Build Anything.
[table]
[tr][th]Option[/th][th]Default[/th][th]What it does[/th][/tr]
[tr][td]Show roofs on your level while building[/td][td]Off[/td][td]While you hold a Build Anything cursor, eaves and porch roofs on your level stay solid[/td][/tr]
[tr][td]Always show roofs on your level[/td][td]Off[/td][td]They stay solid whether or not you hold a tool[/td][/tr]
[tr][td]Roofs above you[/td][td]See-through[/td][td]Inside a building, in a basement or under a player-built structure, roofs upstairs are Hidden, drawn as a faint outline (See-through) or drawn the normal way (Real roofs)[/td][/tr]
[/table]
[list]
[*] [b]Roofs above you follows the first two options[/b]: with only the first on, it works while you hold a Build Anything cursor; with the second on, it works without one too. With both off, it does nothing.
[*] [b]Real roofs cover things[/b]: zombies under them get covered too; only the few squares in front of you stay see-through.
[*] [b]When Real roofs switches to See-through[/b]: in a basement, under a structure that isn't enclosed as a room yet, in split screen, or while you hold another tool's cursor (moving furniture, for example).
[*] [b]How far up Real roofs draws[/b]: 7 floors at most.
[*] [b]While you sleep and in split screen[/b]: without a Build Anything cursor, roofs fade the vanilla way.
[*] [b]Hotkey[/b]: bind Toggle: always show roofs on your level on the same KEY BINDINGS page; there is no key by default.
[*] [b]Only your screen[/b]: other players see no change. For other limits, see Known limitations.
[/list]
=== 🧰 The build window
{{img:build-one-en.gif}}
[i]Search for "chair", pick one and press Build, then click the ground. Your character puts it together there (sped up).[/i]
[h3]Finding things[/h3]
[list]
[*] [b]Search[/b]: by name, tileset, source mod, kind or sub-kind (Fence, Street Lights or Graffiti, for example).
[*] [b]Full tile names[/b]: search a full name (blends_street_01_101, for example) to select that item, whichever tab or source you're on; Only what I can build and the material filter still apply. An open door or a broken window selects the item it belongs to; if it can't be built, you're told why.
[*] [b]Sub-kinds[/b]: kinds such as Wall, Floor, Fence and Container split one level further, for example Wooden Walls, House Exterior Walls and Interior Walls. Containers are grouped by name: the 8 biggest groups are listed, the rest are under Other.
[*] [b]Finding light switches[/b]: Lights tab, pick Light on the left, then Light Switches; or just search "switch".
[*] [b]Switch names[/b]: the 8 vanilla ones say which wall they sit on and which end (for example "N wall, east").
[*] [b]Only what I can build[/b]: lists only items you have the materials and tools for. Materials count from your inventory, bags, the ground next to you and containers beside you; tools must be on you. If the server requires skill levels, items above your level are hidden too.
[*] [b]Material[/b]: lists only items whose cost includes that material, whether or not you carry it. Items that use no planks, metal, brick or stone, glass or logs are under Other; hardware such as nails and screws doesn't count.
[*] [b]Facings[/b]: the facings of one object are one item. Some mods' photocopiers and the like list each facing separately, and you can still rotate them while placing.
[*] [b]Nothing found[/b]: try a shorter word, switch to All sources and the All tab, or clear Only what I can build and the material filter.
[*] [b]Kinds the admin turned off[/b]: you can't see or build them, and the status line says the admin turned off N kinds. If every kind on a tab is off, you can't open that tab.
[*] [b]Kinds that are off by default[/b]: Wells and Hand Pumps, Water, Basements and Trees; they are not counted in N.
[*] [b]Narrow window[/b]: select an item and press Details for its materials; Back to list or Esc returns without clearing your search.
[*] [b]Short screens[/b]: a drop-down replaces the tabs, and filters such as source and material move into Filters & view.
[/list]
[h3]Eyedropper and Pick tile[/h3]
{{img:15-pick-en.jpg}}
[list]
[*] [b]Eyedropper[/b]: press the eyedropper button left of the search bar, the window hides, and clicking something in the world selects it. If it can't be built, a list pops up and tells you why. Right-click to cancel.
[*] [b]Several images on one square[/b]: a list pops up to choose from.
[*] [b]Pick tile with a right-click[/b]: right-click the ground and choose Build Anything > Pick tile to list every image on that square.
[*] [b]Red names[/b]: these can't be built, and hovering one tells you why.
[*] [b]Gamepad[/b]: there is no eyedropper button, so use Pick tile from the right-click menu.
[/list]
[h3]Sources[/h3]
{{img:13-mods-en.jpg}}
[list]
[*] [b]Show one mod only[/b]: pick it in the source menu, and the kind counts and tilesets only count that source.
[*] [b]Sources the admin turned off[/b]: not in the menu; hover the source menu to see which ones.
[/list]
=== 🧰 The build window: grid, details and full sets
[h3]The grid[/h3]
[list]
[*] [b]Tiles per row[/b]: the Per row slider under the search bar sets 2 to 10.
[*] [b]Double-click[/b]: starts placing right away, the same as selecting an item and pressing Build.
[*] [b]Dimmed name with a warning[/b]: you lack materials, or your skill is too low when the server turns on Require vanilla skill levels. You can still select it for a preview, except paint, wallpaper and plaster.
[*] [b]Lock[/b]: admins only or turned off.
[*] [b]Favorites[/b]: select an item and press Add to favorites; they are kept across servers.
[*] [b]Old favorites gone after the game updated to 42.23[/b]: open the Favorites category and it asks once whether to add them back. If it doesn't ask, or you pressed No thanks and changed your mind, paste them back yourself. Close the game, open Zomboid/Lua/MinidoracatBuilder/favorites.txt, copy every line above #end, paste them at the very top of Zomboid/mod_storage/minidoracatbuilderfor42/MinidoracatBuilder/favorites.txt and save. Keep what was already in that file; its last line must still be #end.
[*] [b]Recently used[/b]: items you pressed Build on, up to 30, kept after you restart the game.
[/list]
[h3]Blueprints, Remove area, Plan, Undo last build[/h3]
[list]
[*] [b]Blueprints[/b]: opens the blueprint panel when a blueprint is on the ground, or the blueprint library when there is none; see Blueprints: placing and the blueprint panel, and Blueprints: library, sharing and import.
[*] [b]Remove area[/b]: the same as right-click Build Anything > Dismantle an area..., see Dismantling. Hidden when you use a gamepad.
[*] [b]Plan[/b]: while it is lit, what you place is only added to the blueprint and not built; press again to stop. See Blueprints: planning.
[*] [b]Undo last build[/b]: takes down the last batch you placed, see Quick pick bar and placing keys.
[*] [b]FAQ[/b]: four short answers, and a button that opens this guide.
[*] [b]Manage[/b]: always there in single player, admins only in multiplayer, see Admin panel.
[*] [b]Icons only[/b]: the window is too narrow for the names; hover to see which is which.
[/list]
[h3]Details[/h3]
{{img:03-detail-en.jpg}}
[list]
[*] [b]Tools (carry them)[/b]: tools you must carry while building. Building tiles doesn't wear them out; digging or filling a basement wears the shovel.
[*] [b]Consumables[/b]: the sack uses for dirt, grass, gravel and sand floors are shown as have / need uses; so are clay cement, torch fuel and welding rods when the server turns on Vanilla recipe materials, and any material an admin charges by uses.
[*] [b]Durability[/b]: how much it has once built. Not shown for floors, door frames, roofs and other things zombies don't attack.
[*] [b]Capacity[/b]: what it holds once built, using the server's container capacity setting. With the Organized or Disorganized trait, the capacity you see when you open it is in brackets.
[*] [b]With items[/b]: a button at the bottom right of the big preview that shows the container full. It is still empty when built, and the full look depends on the room.
[*] [b]Flagged with a warning[/b]: permanently locked windows and things that can only be smashed for no materials.
[*] [b]Tiles from other mods[/b]: the materials are estimated from the tile and may differ from that mod's recipe; when an admin has changed the item, it says the server admin set it.
[*] [b]Experience[/b]: the amount before XP Boost.
[*] [b]Sloped roofs[/b]: the preview shows the set on a 5×4 sample house. The main button is Roof helper; press Build piece by piece to place one piece at a time.
[*] [b]Tile name[/b]: when you report a problem, copy the text after Tile:.
[/list]
[h3]Full set[/h3]
{{img:16-set-en.jpg}}
[list]
[*] [b]How[/b]: select a wall, post, window frame or door frame and press Full set above Build to list only that set.
[*] [b]Back to your list[/b]: press the ✕ on the filter button above the search bar.
[*] [b]When the button reads Same tileset[/b]: it lists the walls, posts, frames, fences and wall overlays of that tileset.
[*] [b]When it can't be pressed[/b]: the item isn't a wall piece, or the set has fewer than two items.
[/list]
=== 🧰 Build recipes
[list]
[*] [b]What's listed[/b]: every recipe you can see in the vanilla build menu, including ones other mods add, for example rain collectors, forges, wooden walls and stairs.
[*] [b]Where[/b]: marked Recipe in the bottom-left corner and listed after the tiles on that tab; Build recipes on the left follows the vanilla build menu's categories.
[*] [b]Building[/b]: press Build or double-click the item. Materials, tools, skills and time all work as in vanilla. Right-click (B on a gamepad) to go back to Build Anything.
[*] [b]Paint, wallpaper and plaster[/b]: finish planning first. The placing cursor only opens when you have the materials, tools, skill and light.
[*] [b]Dragging a row[/b]: wall, fence and post recipes, and floor or roof recipes other mods add, can be dragged if they take up one tile in every direction.
[*] [b]Dragging too many at once[/b]: recipes aren't split into batches. Anything past Most items at once turns red and needs another drag.
[*] [b]Squares you can't walk to[/b]: are skipped and the rest go on. Skipped squares cost nothing.
[*] [b]When the row stops halfway[/b]: clear that square, gather the materials and drag again.
[*] [b]Dragging another recipe row[/b]: cancels what the last row hadn't built and any tiles still queued; the cursor tells you how many before you release.
[*] [b]Gamepad[/b]: you place one at a time.
[*] [b]Recipes you haven't learned[/b]: they follow the vanilla sandbox option See Not Known Recipes and are listed while it is on (the default).
[*] [b]Too dark[/b]: as in vanilla, recipes can't be built in the dark. A lit flashlight or lamp held in your hands or attached to you is enough.
[*] [b]Recipes that change with skill[/b]: wooden walls and the like show only your tier.
[*] [b]Kinds the admin turned off[/b]: their recipes are hidden too; source and tileset switches don't apply to recipes.
[*] [b]Recipes other mods hide[/b]: Neat Building's wall variants, for example, aren't listed; build them from that mod's own menu.
[*] [b]With Neat Building[/b]: while its build window is open, right-clicking doesn't cancel placing. Press Esc, or close its window first. Neat Crafting, from the same series, hasn't been tested on its own.
[*] [b]Recipe floors[/b]: if a tile is available, only the tile is listed. Turning off its source or tileset can reveal a recipe that uses vanilla costs, unaffected by the material multiplier.
[*] [b]Removing what a recipe built[/b]: dismantle it the vanilla way; Build Anything > Dismantle doesn't remove it.
[/list]
=== 🧰 Placing and dragging
[h3]The cursor[/h3]
{{img:04-cursor-en.jpg}}
[list]
[*] [b]Ghost colours[/b]: white can be built, red can't, yellow replaces what is there.
[*] [b]The box by the mouse[/b]: shows the name, tile count, why it can't be built and the key hints; if you rebound a key, go by these.
[*] [b]Rotate[/b]: press the Rotate Building key (R by default), which only cycles through the facings that object has. Items you can rotate show a rotate icon at the top left of their tile in the window.
[*] [b]Turning to all four edges[/b]: walls, fences, door frames, window frames, doors and windows step through the North, East, South and West edge of the tile as you press the rotate key; a dragged row moves as a whole.
[*] [b]Stairs and sloped roofs[/b]: stairs switch between the west-going and north-going sets, sloped roofs to the mirrored piece.
[*] [b]Warnings that don't block[/b]: a window whose shape doesn't match the frame (the wall will show behind it), or a wall or window at the top exit of a ramp (people can't walk up).
[*] [b]Cancel[/b]: right-click, and the window comes back.
[*] [b]Pick something else[/b]: click a slot in the bar at the bottom of the screen, see Quick pick bar and placing keys.
[/list]
[h3]Dragging a row or an area[/h3]
{{img:drag-room.gif}}
[i]Drag diagonally for a ring of walls: the ghosts queue up and your character builds them one by one (sped up).[/i]
[list]
[*] [b]What you can drag[/b]: floors, floor overlays, water, walls, posts, fences, roofs and Dig Basement Tile. For items marked Recipe, see Build recipes.
[*] [b]How[/b]: hold the left button, drag, and release to queue them. A straight drag builds a row, a diagonal one a rectangle.
[*] [b]Inside a rectangle[/b]: floors, floor overlays, water and roofs fill it; walls and fences go around its edges; posts go on every square of the edges.
[*] [b]Two sides turn red[/b]: the tileset has no piece for the other direction, so those sides aren't built.
[/list]
{{img:05-drag-en.jpg}}
[list]
[*] [b]Not enough materials[/b]: the box says what is still missing, and only the tiles you can afford are built.
[*] [b]Batch size[/b]: 32 items by default, and the admin can change it. A longer drag is split into batches built one after another, 512 tiles at most. Items marked Recipe aren't split.
[*] [b]Dragging another row while building[/b]: it is queued after the last row and doesn't cancel it.
[*] [b]After closing the cursor[/b]: your character keeps building.
[*] [b]What cancels the queue[/b]: walking away, pressing Esc (B on a gamepad) or getting interrupted; dragging a recipe row or dismantling cancels queued tiles too.
[*] [b]While Build from blueprint is running[/b]: it pauses, and its queued tiles wait.
[/list]
[h3]Distance and where you stand[/h3]
[list]
[*] [b]Maximum distance[/b]: 3 tiles by default, at most one level up or down, and the admin can change it.
[*] [b]Things on a square's edge[/b]: walls, doors, windows, fences and wall overlays can be built from either side.
[*] [b]Places you can't reach[/b]: through a wall or a closed door or window, furniture and the like can't be placed. When you drag a row, those tiles are skipped and the rest go on.
[*] [b]Someone standing there[/b]: things that block movement are not placed on a square where a player or zombie stands.
[*] [b]In a vehicle[/b]: you can't build.
[*] [b]With the build cheat on[/b]: you build and dismantle from where you stand, at any distance, and actions still take their usual time. Area dismantles that use vanilla Disassemble are still walked to.
[/list]
[h3]Refusals and stops[/h3]
{{img:11-refused-en.jpg}}
[list]
[*] [b]Read the notice[/b]: it says why and what to do.
[*] [b]When you pay[/b]: only once it is placed, so tiles that weren't built cost nothing; drag again to continue.
[*] [b]Tiles you can't walk to[/b]: are skipped when you drag a row or build from a blueprint, and the rest go on. The notice says how many and why. Once you can get there, drag over the same area again (or press Build from blueprint again) to fill them in.
[*] [b]The whole row stops[/b]: when you walk away, press Esc or are interrupted, or when materials run out or a tool is missing partway.
[*] [b]Digging, filling and placing water[/b]: tiles you can't walk to are skipped too, with no shovel wear. When digging, skipped tiles you can reach later are dug automatically; when filling or placing water they aren't, so drag over the same area again. Filling leaves the path to a skipped tile open.
[*] [b]Building settings have changed[/b]: the admin changed a sandbox option, so just reopen the window.
[/list]
=== 🧰 Replacing in place, same tile and on surface
[h3]Replacing in place[/h3]
{{img:replace-floor.gif}}
[i]Wooden floors turn into grey tiles without being dismantled first (sped up).[/i]
[list]
[*] [b]How[/b]: build another style of the same kind over a floor, wall, fence, solid furniture or similar that you built with Build Anything. Tiles that turn yellow will be replaced, and dragging works too.
[*] [b]Walls and frames swap too[/b]: walls, door frames and window frames on the same edge swap with each other, so you can put a window in a wall without taking the wall down.
[*] [b]Materials[/b]: you only pay what the new one needs beyond the old one. What the old one had left over comes back at your feet, 1 to all of each material.
[*] [b]XP[/b]: only for the materials you pay.
[*] [b]Durability[/b]: the new material and the skill of the player doing the swap set the maximum; the share of damage stays, so swapping doesn't repair it.
[*] [b]Before replacing[/b]: empty containers, and take doors, windows or boards off frames.
[*] [b]Not replaced[/b]: lights, stairs, doors, windows, curtains, floor overlays, multi-tile furniture and anything movable.
[*] [b]Movable floor tiles[/b]: wooden tiles, carpets and floor tiles can be replaced, but only 1 Plank and 1 Nails are credited back; the material fee (Sheets, Ceramic Tiles, etc.) is not refunded and the old tile is not returned. Pick it up as usual first if you want to keep it.
[*] [b]Movable floor tiles laid before 1.10.0[/b]: on the ground floor and in basements they aren't replaced in place, and the new one is charged in full.
[*] [b]Right-click Build Anything > Replace with...[/b]: shows only styles of the same kind that use the same materials and tools.
[/list]
[h3]Same tile[/h3]
[list]
[*] [b]What it's for[/b]: tile-pack pieces meant to share a tile with another piece, such as a cooktop drawn at counter height, lockers drawn as bottom, middle and top, or clothes on a rack.
[*] [b]Height[/b]: each piece shows at the height it's drawn at; to raise one, use On surface.
[*] [b]Turning it on[/b]: select furniture, a container or a solid object and press Same tile below the details, or press Shift+O while placing. It stays on until you turn it off.
[*] [b]While it is on[/b]: nothing is replaced in place.
[*] [b]Limit[/b]: up to 3 blocking objects and containers per tile; admins can change it (see Sandbox options and defaults).
[*] [b]Tiles you can't use[/b]: no floor (trim on outside walls upstairs is an exception, see Walls from the second floor up), stairs or a stair landing, water, someone standing there, or the same tile already there.
[*] [b]Not needed for[/b]: small things that sit on tables, and crates vanilla lets you stack (see Stacking crates under Furniture and containers).
[*] [b]Removing the middle piece[/b]: the one above stays where it was.
[/list]
[h3]On surface[/h3]
[list]
[*] [b]What it's for[/b]: raising furniture, a container or a solid object onto a table or counter, such as a small fridge on a counter or a crate on a table. Microwaves and other things vanilla already puts on tables don't need it.
[*] [b]Turning it on[/b]: press On surface next to Same tile below the details. Only one of the two can be on, and it stays on until you turn it off.
[*] [b]One piece per surface[/b]: nothing more goes on when the surface is taken or the stack gets too tall.
[*] [b]No surface[/b]: an empty tile takes it on the floor as usual; a tile that holds something but no table or counter refuses it.
[*] [b]When the one below goes[/b]: if the table or counter is dismantled, picked up or smashed, what was on it drops to the floor.
[*] [b]Planning blueprints[/b]: it works there too; when building from the blueprint, the table or counter has to be built first.
[*] [b]Blueprints you give away[/b]: files and share codes with such pieces can't be read by older Build Anything.
[*] [b]After removing the mod[/b]: raised pieces stay at their height, and they don't drop when the one below is taken away; picking them up and putting them down the vanilla way fixes it.
[/list]
=== 🧰 Quick pick bar and placing keys
{{img:17-hotbar-en.jpg}}
[h3]Quick pick bar[/h3]
[list]
[*] [b]Two rows[/b]: recently used items on top, the full set of the current item below (see Full set).
[*] [b]Switching[/b]: click a slot to switch without closing the cursor; the facing, level, Same tile and On surface stay as they were.
[*] [b]Short screens[/b]: there is one row with tabs to switch; on a gamepad, use LB/RB.
[*] [b]Collapse[/b]: press Collapse at the right end of the title bar, and Expand to open it again. Drag the title to move the bar.
[*] [b]Gamepad[/b]: while placing, press the right stick (R3) to move into the bar, A to switch to that item, B to go back to the cursor; press R3 again in the bar to fold it.
[/list]
<!-- 圖：快選列收合成一條「Quick pick: 目前項目」 -->
{{img:27-hotbar-collapsed-en.jpg}}
[h3]Placing keys[/h3]
[table]
[tr][th]Name in key bindings[/th][th]Default[/th][th]What it does[/th][/tr]
[tr][td]Build cursor: eyedropper (hold, then click something)[/td][td]Shift+Z[/td][td]Hold it and click something on the ground or a wall to switch to that item; when it matches several items, you pick one[/td][/tr]
[tr][td]Build cursor: toggle same-tile placing[/td][td]Shift+O[/td][td]Turns Same tile on or off[/td][/tr]
[tr][td]Build cursor: toggle on surface[/td][td]None[/td][td]Turns On surface on or off[/td][/tr]
[tr][td]Build cursor: next recent item[/td][td]Shift+N[/td][td]Steps through Recently used[/td][/tr]
[tr][td]Build cursor: undo last build[/td][td]Ctrl+Z[/td][td]See below[/td][/tr]
[tr][td]Build cursor: one level up / this level[/td][td]PgUp/PgDn[/td][td]Builds floors, roofs, and walls, fences, posts, door frames, window frames, doors and windows one level up or on this level[/td][/tr]
[/table]
[list]
[*] [b]Rebinding[/b]: Minidoracat Build Anything in OPTIONS > KEY BINDINGS. Hover the buttons in the window to see the keys bound now.
[*] [b]Only while placing[/b]: they do nothing when you aren't placing.
[/list]
[h3]Undo last build[/h3]
[list]
[*] [b]How[/b]: press Ctrl+Z while placing, or Undo last build in the build window.
[*] [b]What it takes down[/b]: the last batch you clicked or dragged yourself, with materials back as for dismantling; anything still queued is cancelled too.
[*] [b]What it leaves[/b]: things you can pick up, things you can only smash (including a window you just built) and curtains; the notice says which vanilla action to use.
[*] [b]Stopping halfway[/b]: bring the tool or move closer, then press it again to continue.
[*] [b]Only one batch[/b]: it's forgotten when you restart the game; build recipes and building from a blueprint don't count.
[*] [b]While planning[/b]: Ctrl+Z undoes the last planning step and never takes down anything real.
[/list]
=== 🧰 Rules for each kind: walls, posts and fences
[h3]Walls, posts and fences[/h3]
[list]
[*] [b]Durability[/b]: depends on the material and your skill when you build; the details show it. Glass walls, posts and window frames are always 450, and glass railings 300.
[*] [b]Repair[/b]: right-click and choose Build Anything to repair a damaged wall, post, window frame or fence built with this mod. With a mouse, you can also choose Repair an area..., drag a rectangle and confirm.
[*] [b]What a repair needs[/b]: all the building tools, plus a share of the materials and consumable uses based on the damage, rounded up for each item. It restores the original maximum.
[*] [b]No Repair in the menu[/b]: the server has Zombies can't break builds turned on.
[*] [b]Stair openings[/b]: walls, fences, door frames and fence gates can't block them.
[*] [b]The gap after walling off a rectangle[/b]: the south-east corner (the one lowest on screen) shows a gap. Put a post from the same set on the square just outside that corner; select the wall and press Full set to find it.
[*] [b]Posts and zombies[/b]: zombies don't attack a post as if it were a wall, and it blocks moving diagonally past that corner.
[*] [b]Fences that alternate[/b]: the tall wooden fence with a slanted top, the low wooden fence, the black iron railing, the tall green barbed fence, construction fences and crowd barriers alternate between two tiles by position, as on the map, whichever one you pick.
[*] [b]Mall shutters[/b]: on the Walls tab, and what you build is a regular wall. A window on the same square can't be opened, closed or climbed through.
[/list]
[h3]Walls from the second floor up[/h3]
[list]
[*] [b]Build them from downstairs[/b]: press PgUp to build one level up and PgDn for this level; your character walks to that edge on the level below.
[*] [b]With a floor underneath[/b]: you can build.
[*] [b]Walls without a floor[/b]: they also go up when the square right below has a wall on the same edge, or when the square on either side of that edge has a roof piece on the same level (gable walls, for example).
[*] [b]Fences, posts, door frames and window frames[/b]: need a floor on this square or on the square across that edge.
[*] [b]Wall corner posts[/b]: also fit without a floor where two walls meet at that corner.
[*] [b]Trim on the outside of a wall[/b]: window trim, sign letters and wall lines that can't be moved, take one tile and don't block the way only need a wall, window or railing on the side they attach to, so you don't have to lay a floor outside first. You can add and remove them from indoors, through the wall.
[*] [b]Walls from build recipes[/b]: work as in vanilla and can't change level.
[/list]
[h3]Wall overlays[/h3]
Baseboards, grime, graffiti and other pictures that go on a wall.
[list]
[*] [b]Where they go[/b]: on the wall, window or garage door on that side of the square; with no wall there they are placed on their own.
[*] [b]When the wall is dismantled or destroyed[/b]: overlays on it go with it, without refund.
[*] [b]Replacing the wall in place[/b]: they move onto the new piece; if it can't hold them, such as a low fence, their materials are refunded in full.
[*] [b]Remove Graffiti and Clean Blood[/b]: these wash them off too, without refund.
[/list]
[h3]With Basement Building[/h3]
[list]
[*] [b]Walls on the dirt wall edge[/b]: with [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3806513504]Basement Building[/url] installed, the edge of a basement's outer dirt wall takes solid walls only: no windows, doors, fences, door frames, window frames, or walls with the same tile as the dirt wall.
[*] [b]Building and dismantling[/b]: the dirt wall is replaced, and comes back by itself when the wall is dismantled.
[*] [b]Its wooden and log walls can be swapped directly[/b]: the old wall gives no materials back. Replacing only one side of a corner wall leaves a single wall of the same style and tier on the other side.
[*] [b]Before you expand or fill in with it[/b]: dismantle what you built there with Build Anything first. Otherwise that mod removes it too, with nothing refunded.
[/list]
=== 🧰 Rules for each kind: floors and floor overlays
[h3]Floors[/h3]
[list]
[*] [b]Ground floors[/b]: dismantling one turns the square back into dirt.
[*] [b]Floors one level up[/b]: press PgUp to build one level up and PgDn for this level.
[*] [b]What holds up a floor one level up[/b]: a wall right below it, or a floor beside it on the same level. Not allowed right above stairs.
[*] [b]Can't be replaced with someone on them[/b]: upper-level floors, and ground-floor floors over a basement (plus the tile east or south of it), while a person, zombie or animal stands there; they would fall and get hurt. When you drag an area, only those tiles are skipped. Once they're clear, drag over the same area again to fill them in.
[*] [b]Can't be dismantled either[/b]: ground-floor floors over a basement with someone on them.
[*] [b]Standing on it yourself[/b]: it still works, and your character steps aside first. With no free tile around, or with the build cheat on, move off yourself.
[*] [b]Tile-pack rugs[/b]: rugs from some tile packs (UMCTP and Constown, for example) go on top of the floor and don't replace it. Movable ones are listed under Furniture, the others under Floor overlay.
[*] [b]Rugs built as floors in 0.5.0 or earlier[/b]: remove them with Build Anything > Dismantle.
[/list]
[h3]Floor overlays[/h3]
Road markings, curbs, cracks, grime and other pictures on the ground.
[list]
[*] [b]They need a floor[/b]: the same overlay can't go on the same floor twice, and the map's own count too.
[*] [b]They go when the floor goes[/b]: replacing or dismantling the floor, digging the ground or fire removes them, without refund.
[*] [b]When they stay[/b]: when you replace a floor you built with Build Anything in place.
[*] [b]Half-tile (triangle) floors[/b]: triangle sidewalk tiles and the like count as floor overlays and sit on that square's floor.
[*] [b]Half tiles with a black half[/b]: lay a full floor on that square, then place the half tile again.
[/list]
=== 🧰 Rules for each kind: doors, windows and curtains
{{img:window-and-door.gif}}
[i]Build the window frame first, then the window; the door frame first, then the door (sped up).[/i]
[h3]Doors and windows[/h3]
[list]
[*] [b]What the catalog shows[/b]: only closed doors and whole windows; once placed they open and close as in vanilla.
[*] [b]Fence gates[/b]: need no door frame and go on any empty edge, so leave a gap first.
[*] [b]Permanently locked windows[/b]: can't be opened but can be smashed, so they work as fixed windows; the details say so.
[*] [b]Unbreakable windows[/b]: not listed, and neither are window frames, posts and wall overlays that make a window unbreakable.
[*] [b]A door frame wall with a window in it[/b]: a door can't go in.
[*] [b]Removing a window frame[/b]: take the window out first.
[/list]
[h3]Sliding glass doors[/h3]
[list]
[*] [b]Where they fit[/b]: in a door frame, or under a wall-top trim piece. Under a trim, no frame wall shows behind the glass, and an enclosed room still counts as indoors.
[*] [b]Finding the trim[/b]: with a sliding glass door selected, press Find frames in the details to list only the ones that fit (you can also search for walls_exterior_house_06_15).
[*] [b]Order[/b]: place the trim on that edge, click the chip above the search box to go back to the door, then install the door.
[*] [b]Removing them[/b]: Build Anything can't dismantle this door. Smash it first (no materials back), then take the trim down.
[*] [b]When it won't fit[/b]: a west-facing trim shares its square with a corner post, or the door would cut through multi-tile furniture.
[/list]
[h3]Garage doors and double doors[/h3]
[list]
[*] [b]Garage doors[/b]: in the Door kind. Hold the left button and drag along the edge; the length you drag is the door's width, from 2 tiles up to the admin's Most items at once (2 tiles still work when it is set to 1).
[*] [b]A single click or a gamepad[/b]: places the shortest garage door, 2 tiles.
[*] [b]Double doors[/b]: one click places the whole set of 4 pieces.
[*] [b]No door frame needed[/b]: they go on empty edges; if one tile is blocked, nothing is built or charged.
[*] [b]Garage door materials[/b]: every piece added together. The details price 2 tiles, and the cursor shows the price for your width.
[*] [b]Double door materials[/b]: the planks, nails and the like of two doors, plus 8 Door Hinge and 4 Doorknob; they come back when dismantled.
[*] [b]Dismantling[/b]: any piece takes down the whole set, and materials come back once. A set missing a piece can't be dismantled with Build Anything.
[*] [b]Broken by zombies[/b]: a garage door goes all at once. On a double door the inner pieces break one at a time, but an outer piece takes the inner piece next to it with it. The pieces left behind can't be dismantled with Build Anything.
[*] [b]Keep Build Anything when you remove a tile pack[/b]: it swaps the doors built from that pack for the matching vanilla doors, keeping their lock, key and open state. [b]Putting the pack back doesn't swap them back[/b], so decide before removing it.
[*] [b]Removing both the tile pack and Build Anything[/b]: first dismantle the doors built from that pack, take down its curtains, and save. Otherwise that area may fail to save, and things left there can be gone the next time you load.
[*] [b]What becomes a row of single wooden doors[/b]: a double door missing either end piece, and double or garage doors not built with Build Anything.
[*] [b]Wall decorations on a garage door[/b]: they move to the new doors; if the decoration's tiles are gone too, its materials drop on the spot.
[/list]
[h3]Windows that need no frame[/h3]
[list]
[*] [b]Which ones[/b]: windows drawn together with their frame, and the full-glass windows of shops and diners; the details say No window frame needed.
[*] [b]Placing them[/b]: straight on an empty wall edge, not where there is already a window frame, wall or window.
[*] [b]Materials[/b]: a window frame plus a window, see Materials.
[*] [b]Locking[/b]: the vanilla ones are all permanently locked; for tile packs, check the details.
[*] [b]Removing and replacing[/b]: like windows, they can only be smashed, and they can't be replaced in place.
[*] [b]Building above them[/b]: they hold up a wall on the same edge and the floor or roof right above.
[/list]
[h3]Full-height windows[/h3]
[list]
[*] [b]Frame first[/b]: vanilla has no window frame wall for them. With a full-height window selected, press Find frames in the details, place the frame on that edge, then come back and install the window.
[*] [b]The two wider than a door[/b]: go into a double-door frame wall; Find frames lists the ones that fit.
[/list]
[h3]Curtains[/h3]
[list]
[*] [b]Where[/b]: on the indoor side of a window frame, on a square inside a house or under a roof. In your own house, build the roof or the floor above first.
[*] [b]Materials[/b]: 1 sheet, 2 for long curtains, with no tools and no XP.
[*] [b]Use[/b]: opening, closing and taking them down for the sheet back all work as in vanilla.
[*] [b]After a tile pack is removed[/b]: as long as Build Anything stays, curtains from that pack turn into 1 sheet on the floor. If you're removing both, see Garage doors and double doors above.
[/list]
=== 🧰 Rules for each kind: stairs, ramps and roofs
[h3]Stairs[/h3]
[list]
[*] [b]All three steps at once[/b]: one action builds the set, and you can go up and down right away.
[*] [b]Landing[/b]: if the level above has no floor at the top, one is added.
[*] [b]Where[/b]: all three steps need a floor under them (the ground on the first floor counts).
[*] [b]Where not[/b]: on water, tall grass, trees or anything that blocks, or below an existing floor.
[*] [b]Durability[/b]: 450 per step.
[*] [b]Dismantled or destroyed[/b]: any step removes the whole set, and materials come back only once.
[/list]
[h3]Ramps[/h3]
<!-- 圖：並排四組坡道，車停在坡道上 -->
{{img:26-ramp-en.jpg}}
[list]
[*] [b]Where[/b]: the Ramp kind on the Stairs & ramps tab, one item per direction; press R (gamepad LB/RB) while placing to change direction.
[*] [b]A 20-tile set[/b]: the whole ramp goes down and is paid for at once, 20 tiles long and rising one level. If the level above has no floor at the top, a landing is added.
[*] [b]For vehicles, build two or more side by side[/b]: a set is one tile wide, and a vehicle half over the side gets stuck at the bottom.
[*] [b]The landing is one tile deep[/b]: lay more floor behind it first, so the front of the vehicle doesn't hang past it and you can keep driving.
[*] [b]When it can't be placed[/b]: a wall, vehicle, person, another ramp, furniture, a container or an unloaded tile is in the way. The box points out which tile.
[*] [b]A wall, window or door at the top exit[/b]: blocks it too, even an open door. Place the ramp first and add the door afterwards.
[*] [b]Once it is built[/b]: don't put a wall or window on the top exit edge (on the same level or the one above), or people can't walk up. The cursor warns you but doesn't stop you.
[*] [b]What can go on a ramp[/b]: only edge pieces such as walls, fences, posts, door and window frames, doors, windows, curtains and things hung on walls.
[*] [b]Dismantling[/b]: any piece takes down the whole set, and materials come back once. It can't be dismantled while a piece is unloaded.
[*] [b]Nothing comes back for[/b]: a set with a missing piece, and a ramp that has been burned.
[*] [b]When the landing goes[/b]: it stays while something is on it or another ramp or stairs still lead up to it, and goes with the last set.
[*] [b]Ramp pieces built as floors in older versions[/b]: stay floors and are dismantled as floors.
[*] [b]Not listed[/b]: ramp tiles in tile packs that can be disassembled or picked up as in vanilla, since they don't form a set.
[/list]
Ramps inside a house whose roof was taken down, or where a house used to stand:
[list]
[*] [b]The vehicle hits a ceiling halfway up[/b]: once someone reaches the second-floor height, the game puts a ceiling over that whole room. Take down the tiles in the way with a sledgehammer; a room only gets this once. Or build the ramp outside the room.
[*] [b]The vehicle vanishes near the top[/b]: only on the driver's own screen, and also with a second floor right beside the upper part of the ramp. Keep driving or back down and it shows again.
[/list]
[h3]Roofs[/h3]
{{img:07-roof-en.jpg}}
[list]
[*] [b]On the ground floor too[/b]: eaves, roof trims and other roof pieces can go on the level of the walls, with no support check. Not allowed in basements.
[*] [b]From the second floor up, something has to hold it up[/b]: a wall or roof piece right below, a roof piece diagonally below (beside it one level down), or a floor or roof on that tile or beside it on the same level.
[*] [b]What doesn't count[/b]: only a floor or ceiling right below.
[*] [b]Above stairs[/b]: not allowed directly above stairs.
[*] [b]Which level[/b]: one level up by default; PgUp/PgDn switches, and the hint says which level you'd build on.
[*] [b]Dragging a row[/b]: start from the supported end, since each tile holds up the next.
[*] [b]Keeping rain out isn't the same as indoors[/b]: under a rain-proof roof you are no longer outdoors, but to count as indoors (temperature) the level above also needs a floor, see Does this count as indoors?.
[*] [b]Roof pieces that let rain in[/b]: eaves and many roof pieces never kept rain out, and the details point them out.
[*] [b]A whole roof at once[/b]: see Blueprints: Roof Helper.
[*] [b]Sets that can't form a whole roof[/b]: the military tent, for example. Place it piece by piece, then right-click Does this count as indoors? to fill the ceiling.
[*] [b]Roofs fading out[/b]: three options turn it off, see Roof display under Quick start.
[/list]
=== 🧰 Does this count as indoors?
{{img:close-gap.gif}}
[i]Does this count as indoors? marks the gap with a red wall outline; build that wall and the room is enclosed (sped up).[/i]
[h3]How to check[/h3]
[list]
[*] [b]Opening it[/b]: right-click the floor inside a room and choose Build Anything > Does this count as indoors?.
[*] [b]What it shows[/b]: whether the area is enclosed, how many tiles the level above covers, whether the tile you stand on counts as indoors, and whether crops planted here get rain or die.
[*] [b]How much has to be covered[/b]: at least half in single player; every tile on multiplayer servers and for rooms attached to map buildings.
[*] [b]In multiplayer, read the server's line[/b]: rain and body temperature follow it.
[*] [b]When it isn't enclosed[/b]: the window lists each gap with its coordinates, the north or west side and how to close it. After closing them, press Recheck.
[*] [b]These count as gaps too[/b]: an open door, a door that doesn't count as a wall even when closed, a post that stops the wall on the same tile from counting, and a post-only tile.
[*] [b]When it says no gap was found[/b]: stand within 38 tiles of the tile you checked and try again. The room has to be within 20 tiles of that tile; an opening wider than 8 tiles, or no walls nearby, also finds nothing.
[*] [b]Areas over 1,000 tiles[/b]: aren't checked tile by tile, so split them with walls first.
[*] [b]Tall rooms and rooms upstairs[/b]: when tiles are missing on a higher level, check on that level, or just lay a floor.
[/list]
[h3]Fill Ceiling[/h3]
[list]
[*] [b]What a ceiling is[/b]: an invisible floor on the level above that you can walk on, the same as the ceilings the Roof Helper adds. It isn't in the catalog.
[*] [b]How[/b]: press Fill Ceiling (N) to add the missing tiles to the blueprint. Materials are used only when you build from it (1 plank and 1 nail each), and Undo takes them all back.
[*] [b]Close the gaps first[/b]: if the area isn't enclosed, it can't tell which tiles are missing.
[*] [b]Lay the floor first[/b]: tiles with no floor can't get a ceiling.
[*] [b]Dismantling ceilings[/b]: tiles from Fill Ceiling can be dismantled from the floor below too. If a roof piece sits on the same tile, dismantle the roof first, or use Dismantle an area from downstairs to take both in one go. For ceilings the roof helper added, go up to that level.
[/list]
[h3]The map's own buildings[/h3]
[list]
[*] [b]Their original footprint always counts as indoors[/b]: even with the walls, floor and roof torn down, and this can't be changed in game. For an outdoor spot, go outside that footprint.
[*] [b]Building onto one[/b]: put a door frame between the extension and the original building and each side counts as its own area.
[*] [b]Lights in an extension[/b]: it has no vanilla ceiling light, so use Build Anything lights on a generator.
[/list]
=== 🧰 Rules for each kind: basements
{{img:dig-basement.gif}}
[i]Place a basement entrance on the ground floor; once it's dug, you can walk down (sped up).[/i]
[h3]Turning it on and where to find it[/h3]
[list]
[*] [b]Off by default[/b]: an admin turns on Basements in the sandbox page "what can be built" or in the Manage panel before anyone can dig.
[*] [b]Where[/b]: the Basements kind on the Stairs & ramps tab.
[*] [b]Entrances[/b]: go on the ground floor and lead down south or east; press R while placing to switch.
[*] [b]Dig Basement Tile[/b]: use it on the level below. There is only one level down.
[*] [b]Fill Basement Tile[/b]: fills it back in, see Filling back in.
[*] [b]With Basement Building installed[/b]: the entrances and Dig Basement Tile can't be used, so dig with that mod. Basements dug earlier with Build Anything still count as indoors and can still be filled; tiles dug by that mod can't be.
[*] [b]Permissions[/b]: the usual building rules apply (Enable building, Who can build, Where players can build, safehouses).
[/list]
[h3]Opening an entrance[/h3]
[list]
[*] [b]How much room it takes[/b]: a wooden staircase plus a 3×2 space beyond its foot, 3×5 in all (5×3 for the east entrance).
[*] [b]Clear the 3 tiles over the stairs first[/b]: no furniture, rugs, floor overlays, dropped items, people or vehicles.
[*] [b]The floor on those 3 tiles[/b]: floor and grass are removed; floors placed with Build Anything are refunded as when dismantled.
[*] [b]Top of the stairs[/b]: the tile you stand on before walking down needs a floor or ground and can't be other stairs. Between it and the stairs there can't be a wall, window frame or fence; a door frame or door is fine.
[*] [b]Other underground spaces[/b]: you can't dig within one tile of a basement from the map or another mod's underground room.
[*] [b]Joining another basement you dug[/b]: keep the whole new staircase at least one tile away from it, then dig through from inside with Dig Basement Tile.
[*] [b]Extra entrances[/b]: over a basement you already dug, the 3 stair tiles and the tile in front of the stairs' foot must be dug first and connect to the rest of the basement.
[*] [b]Work time[/b]: about 35 seconds for an entrance and about 6 seconds per dug tile.
[*] [b]Zombies[/b]: can walk down, as on any stairs.
[/list]
[h3]Digging outward[/h3]
[list]
[*] [b]How[/b]: on the level below, stand on a dug tile, choose Dig Basement Tile and click the tile next to you (north, south, east or west), or hold the left button and drag an area.
[*] [b]Size limit[/b]: one connected basement can have at most 400 tiles, and two can't be joined if together they go over. To dig more, open a new entrance at least one tile away.
[*] [b]Something on a dirt wall[/b]: a dirt wall with a picture, switch, wall decoration or paint on it can't be dug through; take it down or remove it first.
[*] [b]The dug-out dirt[/b]: doesn't turn into items.
[*] [b]Digging into someone else's area[/b]: the dirt walls in between are removed, so you also need permission to dismantle on the dug tiles next to it.
[*] [b]Floors right above a basement[/b]: can't be replaced or dismantled with a person, zombie or animal on them, see Rules for each kind: floors and floor overlays.
[/list]
[h3]Materials and tools[/h3]
[list]
[*] [b]Digging a tile[/b]: only a shovel, no materials and no XP; the shovel wears down as you dig.
[*] [b]An entrance[/b]: also takes the materials and tools for wooden stairs, scaled by the material multiplier, and gives the same XP as wooden stairs.
[*] [b]No skill needed[/b]: even when the server turns on Require vanilla skill levels.
[/list]
=== 🧰 Rules for each kind: basement rooms, filling and dismantling
[h3]Dirt walls, rooms and lights[/h3]
[list]
[*] [b]Dirt walls[/b]: form around what you dig; the ground is dirt, and it counts as indoors.
[*] [b]Replacing a dirt wall[/b]: build a solid wall on the outer edge with Build Anything; walls from the vanilla build menu can't go there. Dismantle that wall and the dirt wall comes back by itself.
[*] [b]The one you can't replace[/b]: the dirt wall behind the top step of the entrance stairs.
[*] [b]No openings on the outer edge[/b]: no door frames, window frames, see-through walls, low walls or fences, and no wall with the same tile as the dirt wall.
[*] [b]Paint and signs[/b]: the vanilla ones can be painted on dirt walls.
[*] [b]Inside[/b]: walls, doors and furniture between dug tiles follow the usual rules.
[*] [b]Rooms[/b]: walls and doors divide a basement into separate rooms, and each needs its own switch or light. A room without one stays dark, and lights need power.
[*] [b]When a room is divided[/b]: about 10 seconds after you stop, for walls built with Build Anything; walls from the vanilla build menu or another mod wait for the next check while someone is nearby (every 10 game minutes).
[*] [b]When nothing is wired automatically[/b]: part of that basement is too far away to be loaded, so wire by hand, see Switches and wiring.
[*] [b]When it counts as indoors[/b]: about 10 seconds after you stop; if you keep digging, about once a minute.
[/list]
[h3]Filling back in[/h3]
[list]
[*] [b]How[/b]: choose Fill Basement Tile in the Basements kind, stand on a dug tile next to it and click the tile to fill, or hold the left button and drag an area.
[*] [b]Order[/b]: start from the end farthest from the entrance and do the entrance last.
[*] [b]Stairs turn red and won't fill[/b]: filling them would cut other tiles off from the entrance. Fill the other tiles first, or use Fill Whole Basement below.
[*] [b]What can be filled[/b]: only tiles dug with Build Anything.
[*] [b]Clear it first[/b]: tiles with furniture, walls, a floor or floor overlay you built, things hung on the dirt walls, items on the ground or corpses aren't filled.
[*] [b]After picking up a rug or floor tile[/b]: a wooden floor is left underneath. Dismantle it and pick up the materials, then the tile can be filled.
[*] [b]Grass another mod grows on basement dirt[/b]: no need to clear it; it goes away when you fill the tile.
[*] [b]Materials from dismantling[/b]: drop at your feet, so pick them up too.
[*] [b]Lamps and other movable furniture[/b]: Dismantle an area leaves them alone, so take them with vanilla Pick Up.
[*] [b]Entrances[/b]: stand on the ground beside the opening and click it, or click the stairs from below. The whole staircase is filled and the opening is patched with dirt; lay the old floor again yourself.
[*] [b]No menu when you right-click the opening from the ground[/b]: click the opening with Fill Basement Tile, or go down and right-click in the basement.
[*] [b]Fill Whole Basement[/b]: right-click inside the basement and choose Build Anything > Fill Whole Basement (N tiles); after you confirm, it fills from far to near in one go.
[*] [b]When the whole basement can't be filled[/b]: if any tile can't be filled at the start, nothing is touched and the reason is shown. After that, tiles you can't walk to are skipped and the path to them is left open; anything else in the way stops it there, and tiles already filled stay filled.
[*] [b]The batch you just dug[/b]: Undo last build fills it back in; dismantle extra entrance stairs separately. After restarting the game, use Fill Basement Tile.
[*] [b]Materials[/b]: only time and shovel wear, with nothing back; the entrance stairs refund like dismantling.
[*] [b]Who can fill[/b]: the sandbox option Who can fill basements: Same as dismantling (default), Admins only or No one. It applies even when basement digging is off.
[*] [b]Loading in on a filled tile[/b]: you're moved to a nearby tile you can stand on.
[/list]
[h3]Dismantling and blueprints[/h3]
[list]
[*] [b]Entrance stairs[/b]: dismantled like regular stairs, with materials back; the dug area stays.
[*] [b]The last entrance[/b]: can't be dismantled while someone is below; the opening is patched with dirt afterwards.
[*] [b]Someone who logged off in the basement[/b]: isn't seen by that check, and is shut in when they come back.
[*] [b]Blueprints[/b]: basement items can't go into a blueprint. Loading a blueprint file or capturing an existing building skips them too, entrance stairs inside a basement included.
[/list]
=== 🧰 Rules for each kind: furniture, containers and lights
[h3]Furniture and containers[/h3]
[list]
[*] [b]Zombies can break them[/b]: everything that blocks movement can be broken, including furniture, crates, rocks, and blocking wall-mounted objects, rugs and tabletop items. Server owners can turn on Zombies can't break builds in the sandbox.
[*] [b]Ordinary furniture durability[/b]: the same as when moved and placed in vanilla, tougher the heavier it is and the harder its material.
[*] [b]Small blocking things[/b]: wall-mounted objects, rugs and tabletop items have 100 durability, and break more slowly when fewer than 8 zombies are attacking.
[*] [b]Things that don't block[/b]: zombies leave them alone.
[*] [b]Movable things[/b]: pick them up and move them as in vanilla. After moving, Container capacity multiplier and Zombies can't break builds still apply (exceptions in Known limitations).
[*] [b]Cots and gurneys[/b]: listed under Furniture by their vanilla tile names, Cot and Single Bed with Green Metal Frame.
[*] [b]Not listed[/b]: tents, sleeping bags, radios, propane tanks and other things that turn into a special item when picked up.
[*] [b]Stacking crates[/b]: military crates, cardboard boxes, wooden crates and the other crates vanilla lets you stack go on top of each other as in vanilla, the same crate included. Pick them up from the top.
[*] [b]How high they stack[/b]: the details show the stacking limit in layers, 3 for the military crate. Very low crates stop at 8 per tile.
[*] [b]Container capacity[/b]: the same as the vanilla piece; server owners can set Container capacity multiplier in the sandbox, up to 100.
[*] [b]Fireplaces[/b]: you can add fuel and light them. Ones built in 0.6.1 or earlier can't be lit; dismantle them with Build Anything > Dismantle and build them again.
[*] [b]Stoves and ovens from tile packs[/b]: are built the way the map builds them.
[*] [b]Rain collector barrels[/b]: pick the item marked Recipe, which uses the vanilla recipe and collects rain. Rain collector and metal drum tiles can't collect rain, so they aren't listed.
[*] [b]Rain collectors and drums built from tiles earlier[/b]: pick them up as in vanilla if they're movable; the immovable one can only be smashed with a sledgehammer, for no materials.
[/list]
[h3]Sinks, toilets and bathtubs[/h3]
[list]
[*] [b]No running water[/b]: as when moved in vanilla, you connect your own source.
[*] [b]Connecting water[/b]: plumb them inside a closed room with a pipe wrench, and they draw from a rain collector barrel or other water container one floor up, right above or one square around.
[*] [b]Rain collectors indoors[/b]: get no rain, so right-click it and use Transfer Liquid to pour water in yourself.
[*] [b]A hand pump on the floor above[/b]: once plumbed, the fixtures below get clean water that never runs out.
[*] [b]Finite pumps don't count[/b]: see Wells with finite water.
[*] [b]You can't chain them down floor by floor[/b]: a plumbed fixture on the floor above isn't a water source.
[/list]
[h3]Wells and hand pumps[/h3]
[table]
[tr][th]Item[/th][th]Materials[/th][th]Tools to carry[/th][/tr]
[tr][td]Well[/td][td]40 Stone + 8 Large Smooth Flat Stone + 1 Rope + 1 Bucket (empty)[/td][td]Shovel or spade + Mason's Trowel[/td][/tr]
[tr][td]Hand pump[/td][td]6 Iron Pipe + 4 Steel Sheet - Small + 6 Screws[/td][td]Welding Torch + Welder Mask[/td][/tr]
[/table]
[list]
[*] [b]Off by default[/b]: they appear on the Furniture tab once an admin turns them on in the sandbox page "what can be built" or in the Manage panel.
[*] [b]The water never runs out[/b]: it is clean, and keeps working after the water shuts off.
[*] [b]450 durability[/b]: they block the square, and zombies can break them.
[*] [b]Taking them down[/b]: use Build Anything > Dismantle.
[/list]
[h3]Wells with finite water[/h3]
[list]
[*] [b]Which wells are finite[/b]: wells and hand pumps built after an admin turns on the sandbox option Finite water in new wells (off by default).
[*] [b]Where the water comes from[/b]: each has a 400 L tank that starts empty and slowly collects rain outdoors.
[*] [b]Boil or filter it[/b]: once rain gets in, the whole tank counts as tainted.
[*] [b]How to tell[/b]: their cards are marked Finite in the bottom-left corner, and their name in the right-click Dismantle menu ends in (Finite water).
[*] [b]Dismantling one with water in it[/b]: works, and the water is lost.
[*] [b]Not affected[/b]: wells already built and the map's own wells keep endless water.
[*] [b]When they can't be built[/b]: another mod took the same tile file number (5887) first, and the well row on the Kinds page of the Manage panel says why.
[/list]
[h3]Lights[/h3]
[list]
[*] [b]Power needed[/b]: they are switched on when built and, as in vanilla, only light up with power. Your own houses are off the grid, so hook up a generator.
[*] [b]Street lights and some signs[/b]: the ones whose details say only at night light up only at night, and also run on a generator or solar power.
[*] [b]Switch them directly[/b]: even outside the map's own houses.
[*] [b]Movable lights[/b]: switch them, change the bulb or convert them to batteries as in vanilla.
[*] [b]Furniture, signs and floor lights with a built-in light[/b]: glow whenever there is power, with no switch.
[*] [b]Switches[/b]: a switch in a closed room tries to wire itself to the lights in that room, see Switches and wiring.
[/list]
=== 🧰 Rules for each kind: plants, trees and water
[h3]Plants[/h3]
[list]
[*] [b]Where[/b]: the Plants kind on the Decor tab, split into Ornamental Plants and Grass and Wildflowers. All decoration only: nothing grows and nothing can be harvested.
[*] [b]Ornamental plants[/b]: potted plants, hedges, flower beds and the like; pick them up and move them the vanilla way.
[*] [b]Hedges, flower beds and bushes[/b]: need a digging tool (Spade, Gardening Trowel, Garden Hoe, Pickaxe and the like), and only go on grass, dirt and other squares without a built floor.
[*] [b]Potted plants[/b]: need no tool and go anywhere.
[*] [b]Grass and wildflowers[/b]: need no tools, don't block the square, and zombies ignore them.
[*] [b]Clearing grass[/b]: Build Anything > Dismantle gives materials back. Anyone can also use the vanilla right-click Remove Grass, which doesn't refund what you paid and only gives Grass Cuttings the vanilla way.
[*] [b]Floors clear them[/b]: grass, a hedge or a bush on the square is removed, with no refund.
[*] [b]Not listed[/b]: crops, and bushes that can be cut down.
[/list]
[h3]Trees[/h3]
[list]
[*] [b]Off by default[/b]: they show up on the Decor tab once an admin turns them on in the sandbox page "what can be built" or in the Manage panel.
[*] [b]Where you can plant[/b]: only on natural outdoor grass or dirt at ground level.
[*] [b]Where you can't[/b]: paved floors, grass placed with Build Anything, clay, sand, squares with crops, upper levels and indoors.
[*] [b]What it costs[/b]: a digging tool, plus wood by tree size, see the table. No XP, no skill, and a material multiplier below 1 still charges 1×.
[*] [b]Chopping[/b]: use a vanilla axe for vanilla wood drops. Build Anything doesn't dismantle or refund it.
[*] [b]A tree is not a wall[/b]: people and zombies can walk through it; vehicles crash into it.
[*] [b]Build cheat and blueprints[/b]: planting trees is disabled while Build Cheat is on; capturing a building into a blueprint skips trees.
[*] [b]Seasonal leaves[/b]: deciduous trees offer them, and the leaves stay in the season you picked. Evergreens have none.
[/list]
[table]
[tr][th]Tree size[/th][th]Log[/th][th]Large Branch[/th][th]Sapling[/th][th]Tree Branch[/th][th]Twigs[/th][th]Wood Splinters[/th][/tr]
[tr][td]1–2[/td][td]-[/td][td]-[/td][td]-[/td][td]3[/td][td]1[/td][td]1[/td][/tr]
[tr][td]3[/td][td]2[/td][td]-[/td][td]1[/td][td]2[/td][td]2[/td][td]1[/td][/tr]
[tr][td]4[/td][td]3[/td][td]-[/td][td]-[/td][td]3[/td][td]3[/td][td]1[/td][/tr]
[tr][td]5[/td][td]4[/td][td]-[/td][td]-[/td][td]4[/td][td]4[/td][td]1[/td][/tr]
[tr][td]6[/td][td]5[/td][td]1[/td][td]1[/td][td]5[/td][td]5[/td][td]1[/td][/tr]
[tr][td]7[/td][td]6[/td][td]2[/td][td]2[/td][td]6[/td][td]6[/td][td]1[/td][/tr]
[tr][td]8[/td][td]8[/td][td]4[/td][td]4[/td][td]8[/td][td]8[/td][td]1[/td][/tr]
[/table]
[h3]Water[/h3]
{{img:dig-water.gif}}
[i]Drag a row, and your character digs from the farthest square; each dug square turns into water (sped up).[/i]
[list]
[*] [b]Off by default[/b]: it shows up on the Floors tab once an admin turns it on in the sandbox page "what can be built" or in the Manage panel.
[*] [b]Where you can dig[/b]: only on the map's own natural ground at ground level, such as grass, dirt or sand. Grass, dirt and sand laid with Build Anything don't count.
[*] [b]What it costs[/b]: just carry a shovel or spade. No materials, no XP and no skill.
[*] [b]Cleared for you[/b]: wild grass, grass overlays and bushes, with no refund.
[*] [b]Clear these first[/b]: trees, furniture, items on the ground, corpses, and plants and floor overlays built with Build Anything. If a person, zombie, animal or vehicle is on it, wait until it moves.
[*] [b]Drag from outside the area[/b]: if you stand inside it, the whole area turns red and nothing is dug.
[*] [b]Digging a large area[/b]: one drag queues up to 512 squares, dug from the farthest one. Drag again over any that were left out.
[*] [b]Once dug[/b]: it blocks people and zombies; you can take water from it (tainted, so boil or purify it before drinking) and fish there.
[*] [b]Filling it back[/b]: with a shovel or spade, right-click Build Anything > Dismantle. The ground goes back to what it was, with nothing refunded. Water with no record of the old ground fills back to dirt.
[*] [b]Building a floor on water[/b]: replaces the water; dismantling that floor later turns the square into dirt.
[*] [b]No regrowth[/b]: a square you dug no longer grows grass or plants on its own, even after you fill it back.
[*] [b]The map's own rivers and lakes[/b]: can't be filled with Build Anything.
[/list]
=== 🧰 Materials
[h3]What it costs[/h3]
[list]
[*] [b]The details decide[/b]: Materials (have / need) shows the exact amounts.
[*] [b]Tiles with vanilla dismantle materials[/b]: cost what dismantling them gives, never less than you could get back.
[*] [b]Tiles without[/b]: cost the same as the matching vanilla build, see the table below.
[*] [b]Items marked Recipe[/b]: cost what the vanilla recipe costs; the material multiplier doesn't apply.
[*] [b]Material multiplier[/b]: every amount is multiplied by the admin's multiplier and rounded up.
[*] [b]Multiplier below 1[/b]: some things still cost 1×, see Sandbox options and defaults.
[*] [b]Consumables[/b]: when the server turns on Vanilla recipe materials, clay cement, torch fuel and welding rods are also used, see Hardcore options.
[*] [b]Build cheat[/b]: no materials and no tools. For how to turn it on, see Sandbox options and defaults.
[/list]
Tiles without dismantle materials cost this, by material (multiplier 1):
[table]
[tr][th]Kind[/th][th]Wood[/th][th]Masonry[/th][th]Metal[/th][/tr]
[tr][td]Floor[/td][td]1 Plank + 1 Nails[/td][td]4 Ceramic Tile[/td][td]1 Steel Sheet - Small[/td][/tr]
[tr][td]Wall, window frame[/td][td]4 Plank + 6 Nails[/td][td]4 Brick[/td][td]3 Steel Rod + 3 Steel Sheet - Small[/td][/tr]
[tr][td]Door frame[/td][td]4 Plank + 4 Nails[/td][td]4 Brick[/td][td]4 Steel Rod[/td][/tr]
[tr][td]Fence[/td][td]2 Plank + 2 Nails[/td][td]2 Brick[/td][td]2 Steel Rod[/td][/tr]
[tr][td]Post[/td][td]1 Plank + 1 Nails[/td][td]2 Brick[/td][td]2 Steel Rod[/td][/tr]
[tr][td]Door[/td][td]4 Plank + 4 Nails + 2 Door Hinge + 1 Doorknob[/td][td]As wood[/td][td]3 Steel Sheet - Small + 2 Door Hinge + 1 Doorknob[/td][/tr]
[tr][td]Window[/td][td]4 Glass Pane + 2 Plank + 4 Nails[/td][td]As wood[/td][td]As wood[/td][/tr]
[tr][td]Window that needs no frame (drawn together with its frame, or full glass)[/td][td]4 Glass Pane + 6 Plank + 10 Nails (frame plus window)[/td][td]Frame plus window[/td][td]Frame plus window[/td][/tr]
[tr][td]Stairs (whole set)[/td][td]13 Plank + 8 Nails[/td][td]As wood[/td][td]4 Steel Rod + 6 Steel Sheet - Small[/td][/tr]
[tr][td]Roof[/td][td]1 Plank + 2 Nails per tile, eaves 1 + 1[/td][td]As wood[/td][td]As wood[/td][/tr]
[tr][td]Furniture, containers[/td][td]By vanilla carry weight: up to 2 kg 1 Plank + 1 Nails, up to 5 kg 2 + 2, heavier 4 + 4[/td][td]As wood[/td][td]2 Steel Sheet - Small[/td][/tr]
[tr][td]Solid objects[/td][td]2 Plank + 2 Nails[/td][td]2 Brick[/td][td]2 Steel Sheet - Small[/td][/tr]
[tr][td]Other small things (wall-mounted, window fittings, overlays and the like)[/td][td]1 Plank + 1 Nails[/td][td]As wood[/td][td]As wood[/td][/tr]
[/table]
[h3]Things with their own price[/h3]
[table]
[tr][th]What[/th][th]Materials[/th][th]Notes[/th][/tr]
[tr][td]Lights[/td][td]1 Scrap Electronics + 1 Electrical Wire; every light also takes 1 Light Bulb[/td][td]No XP for the bulb[/td][/tr]
[tr][td]Street lights that can't be moved[/td][td]2 extra Iron Pipe[/td][td][/td][/tr]
[tr][td]Electrical things[/td][td]1 extra Scrap Electronics[/td][td]One per tile for multi-tile ones, not refunded[/td][/tr]
[tr][td]Carpets and fabric floors you can pick up[/td][td]1 Plank + 1 Nails, plus 1 Sheet[/td][td]The Sheet isn't refunded[/td][/tr]
[tr][td]Ceramic and brick floor tiles you can pick up[/td][td]1 Plank + 1 Nails, plus 4 Ceramic Tile[/td][td]Needs a Hammer + Mason's Trowel; the Ceramic Tile isn't refunded[/td][/tr]
[tr][td]Wooden floor tiles you can pick up, and the rest[/td][td]2 Plank + 2 Nails[/td][td]1 Plank + 1 Nails of that isn't refunded[/td][/tr]
[tr][td]Curtains[/td][td]1 Sheet, 2 for long curtains[/td][td]No tools, no XP[/td][/tr]
[tr][td]Furniture rugs, carpet floors that can't be moved, drapes and valances[/td][td]1 Sheet[/td][td]No tools, no XP[/td][/tr]
[tr][td]Fabric furniture that vanilla scraps into nothing[/td][td]Up to 2 kg 1 Sheet, up to 5 kg 2 Sheet, heavier 2 Plank + 2 Nails + 2 Sheet[/td][td]No XP for Sheets[/td][/tr]
[tr][td]Stone walls[/td][td]6 Stone Block, window frames 5, door frames 4[/td][td]Needs a Mason's Trowel[/td][/tr]
[tr][td]Stone statues, pedestals, rock floors and concrete floors that can't be moved[/td][td]4 Stone[/td][td]Needs a Mason's Trowel, no XP[/td][/tr]
[tr][td]Ceramic floors that can't be moved[/td][td]4 Ceramic Tile[/td][td]Needs a Mason's Trowel[/td][/tr]
[tr][td]Dirt, grass, gravel and sand floors[/td][td]1 use of a sack (Sack of Dirt, Sack of Gravel or Sack of Sand, 4 uses each)[/td][td]Partly used sacks work, no tools, not refunded[/td][/tr]
[tr][td]Clay floors[/td][td]1 full Sack of Clay[/td][td]No tools, not refunded[/td][/tr]
[tr][td]Metal grate floors (floors with metal footsteps)[/td][td]1 Steel Sheet - Small[/td][td]Needs a Welding Torch + Welder Mask[/td][/tr]
[tr][td]Grass, wildflowers and wall vines[/td][td]3 Grass Cuttings[/td][td]No tools, no XP[/td][/tr]
[tr][td]Ornamental plants you can move[/td][td]Up to 2 kg 3 Grass Cuttings, up to 5 kg 1 Tree Branch + 1 Twigs, heavier 2 Tree Branch + 2 Twigs[/td][td]Potted plants over 2 kg also take 1 Sack of Dirt; no XP[/td][/tr]
[tr][td]Thin wall-detail posts (walls_detailing_02_0–7)[/td][td]1 Plank + 1 Nails[/td][td]Stand on the floor and don't block[/td][/tr]
[tr][td]Porch beams (carpentry_03_16–39)[/td][td]1 Plank + 1 Nails[/td][td]Don't block; refund uses vanilla dismantle chance[/td][/tr]
[tr][td]Bathroom glass panels (fixtures_bathroom_01_34, 35)[/td][td]1 Glass Pane + 1 Steel Rod[/td][td]Needs a Welding Torch + Welder Mask; you can walk through[/td][/tr]
[tr][td]Industrial water pipes (industry_02_20, 21, 232–263)[/td][td]Red horizontal pipes, joints and valves 1 Iron Pipe; upright pipes 2 Iron Pipe[/td][td]Needs a Welding Torch + Welder Mask; don't block[/td][/tr]
[/table]
Trees, water, wells and hand pumps have their materials in their own sections.
[h3]Doors and hardware[/h3]
[list]
[*] [b]Every door costs at least 2 Door Hinge + 1 Doorknob[/b]: each double door piece too, garage doors excepted. Doors priced by dismantle output get these added when short, with no XP for the added ones.
[*] [b]Things that only scrap into Doorknobs, Door Hinges or Screws[/b]: also cost the main material below, which isn't refunded and gives XP.
[*] [b]Most vanilla wooden doors[/b]: scrap into a few planks or nails and are topped up to the amount below; those planks or nails keep their normal vanilla dismantle chance.
[/list]
[table]
[tr][th]What[/th][th]Main material added[/th][/tr]
[tr][td]Glass doors[/td][td]4 Glass Pane[/td][/tr]
[tr][td]Other doors[/td][td]4 Plank + 4 Nails, half for each double door piece[/td][/tr]
[tr][td]Metal ladders[/td][td]2 Steel Rod[/td][/tr]
[tr][td]Furniture and containers[/td][td]Planks and Nails by weight[/td][/tr]
[tr][td]Glowing signs that scrap into no electrical parts[/td][td]1 Scrap Electronics + 1 Electrical Wire[/td][/tr]
[/table]
=== 🧰 Materials: read from the tile name
These tiles don't say what they are made of, so they cost by the material their tile name shows (multiplier 1):
[table]
[tr][th]What[/th][th]Materials[/th][th]Tools[/th][th]Skill (when required)[/th][/tr]
[tr][td]Glass roofs: all of roofs_30_04, and the glass roofs in roofs_02 and roofs_shallow_01[/td][td]1 Glass Pane + 2 Nails per tile, eaves and the flat piece 1 Glass Pane + 1 Nails[/td][td]Hammer[/td][td]Carpentry 2[/td][/tr]
[tr][td]Street light poles: the 5 metal poles without a lamp in lighting_outdoor_01[/td][td]2 Steel Sheet - Small[/td][td]Welding Torch + Welder Mask[/td][td]Welding 3[/td][/tr]
[tr][td]Mall (location_shop_mall_01) glass railings[/td][td]1 Glass Pane + 1 Steel Rod[/td][td]Welding Torch + Welder Mask[/td][td]Welding 3[/td][/tr]
[tr][td]Mall brick low walls and planters[/td][td]2 Brick[/td][td]Mason's Trowel[/td][td]Masonry 5 for low walls, Masonry 3 for planters[/td][/tr]
[tr][td]Mall door frames[/td][td]4 Brick[/td][td]Mason's Trowel[/td][td]Masonry 2[/td][/tr]
[tr][td]Shopfront and escalator glass walls (30 tiles)[/td][td]3 Steel Rod + 4 Glass Pane[/td][td]Welding Torch + Welder Mask[/td][td]Welding 3[/td][/tr]
[tr][td]Log wall gables (36 tiles in walls_logs)[/td][td]4 Log[/td][td]Hammer[/td][td]None[/td][/tr]
[tr][td]All-metal railings (7 tiles in fixtures_railings_01)[/td][td]2 Steel Rod[/td][td]Welding Torch + Welder Mask[/td][td]Welding 3[/td][/tr]
[tr][td]Log fences (3 tiles in crafted_04)[/td][td]2 Log[/td][td]None[/td][td]None[/td][/tr]
[tr][td]Log fence corner post (crafted_04_119)[/td][td]1 Log[/td][td]None[/td][td]Carpentry 2[/td][/tr]
[tr][td]Metal-framed windows (fixtures_windows_metal)[/td][td]4 Glass Pane + 2 Steel Rod[/td][td]Welding Torch + Welder Mask[/td][td]Welding 3[/td][/tr]
[tr][td]Construction site metal pipe railings (12 tiles in construction_01)[/td][td]2 Steel Rod[/td][td]Welding Torch + Welder Mask[/td][td]Welding 3[/td][/tr]
[/table]
[list]
[*] [b]Priced as wooden posts[/b]: posts such as railing posts and mall glass posts.
[*] [b]Dismantling these[/b]: ones already built also need the tools above; what comes back follows what was paid. Metal grate floors too.
[*] [b]Hardcore skills follow the main material[/b]: objects that mainly scrap into metal, brick or stone (damaged chain-link fences, metal counters, toilets, sinks, baths, some fridges, stone statues) need Welding or Masonry when Require vanilla skill levels is on, and their cost stays the same.
[*] [b]Hardcore consumables do too[/b]: with Vanilla recipe materials on, walls, fences, doors and the like switch to that material's consumables; furniture, containers and solid objects take none extra.
[*] [b]Tile floors you can pick up[/b]: with hardcore options on, they need no skill and take 1 use of concrete.
[/list]
=== 🧰 Materials: where they come from
[list]
[*] [b]Order[/b]: your inventory (bags included), the ground next to you, then nearby containers. Vehicles, corpses and bags on the ground aren't searched.
[*] [b]Nearby containers[/b]: crates and cabinets on the tiles right around you, on the same level, reachable and not locked. Consumables come out of them too.
[*] [b]Tools[/b]: must be on you.
[*] [b]Behind a wall[/b]: nothing behind a wall or a closed door or window is taken.
[*] [b]Safehouses[/b]: vanilla's looting rules apply, so containers and ground items vanilla won't let you take aren't used.
[*] [b]Building from a blueprint[/b]: nearby containers don't count when checking what's short, so put what it needs in a supply box.
[*] [b]Partly used items don't count as whole ones[/b]: such as the Sack of Clay for clay floors. Dirt, grass, gravel and sand floors are charged by uses, so partly used sacks work.
[*] [b]Box of Nails[/b]: when you are short of nails, a Box of Nails in your inventory is opened and the leftovers go back into your inventory.
[*] [b]Prices set by the server[/b]: the details say "The server admin set this item's materials or skill.", and tools and parts set this way must be brand new (full condition, head and sharpness), see Admin panel.
[/list]
=== 🧰 Tools and XP
[h3]Tools[/h3]
[list]
[*] [b]The details decide[/b]: Tools (carry them) lists exactly what to carry.
[*] [b]Tiles with dismantle materials[/b]: carry the main tool vanilla uses to dismantle the first material, for example a hammer for brick. When that tool is the Welding Torch, you also need a Welder Mask.
[*] [b]Tiles without dismantle materials[/b]: see the table.
[/list]
[table]
[tr][th]Tiles without dismantle materials[/th][th]Tools to carry[/th][/tr]
[tr][td]Wood, and anything costed as wood[/td][td]Hammer[/td][/tr]
[tr][td]Brick, stone, concrete, ceramic and similar materials[/td][td]Mason's Trowel[/td][/tr]
[tr][td]Metal[/td][td]Welding Torch + Welder Mask[/td][/tr]
[tr][td]Lights[/td][td]Screwdriver[/td][/tr]
[tr][td]Dirt, grass, gravel, sand and clay floors, curtains, grass and wildflowers, wall vines, fabric that only takes Sheets[/td][td]None[/td][/tr]
[/table]
[list]
[*] [b]Furniture-style tiles[/b]: don't need the tools vanilla needs to move them.
[*] [b]Building tiles doesn't wear out tools[/b]: just carry them. Only digging and filling a basement wear the shovel.
[*] [b]Welding Torch[/b]: uses no fuel, unless the server turns on Vanilla recipe materials.
[/list]
[h3]XP[/h3]
[list]
[*] [b]Skill levels[/b]: none needed by default; only when the server turns on Require vanilla skill levels, see Hardcore options.
[*] [b]5 XP per item[/b]: each material used gives 5 XP, then vanilla's XP Boost and XP multiplier apply, so a skill with no XP Boost gets 1/4. The details show the number before these.
[*] [b]Things that scrap into parts[/b]: XP goes to the skill vanilla uses to decide whether that material comes back. Scrap Electronics and Electrical Wire give Electrical, Steel Sheet - Small gives Welding, Brick gives Masonry, Plank and Nails give Carpentry.
[*] [b]Everything else goes by material[/b]: wood gives Carpentry, masonry gives Masonry, metal gives Welding.
[*] [b]Higher skill, less XP[/b]: for things vanilla dismantling can give back, a higher level means a better chance of getting the material back, so building gives less XP, and none once you would always get everything back.
[*] [b]Things you dismantle with Build Anything[/b]: skill level doesn't matter; paying N of a material gives 5×(N−1)÷2, and paying 1 gives none.
[*] [b]The extra Scrap Electronics for electrical things[/b]: never comes back, so it always gives XP.
[*] [b]Materials that give no XP[/b]: Stone, the Sheets that fabric things cost, what dirt, grass, gravel, sand and clay floors take, and any material two skills share in vanilla dismantling.
[*] [b]The extra Sheet for a carpet floor you can pick up[/b]: gives Carpentry.
[*] [b]Things that always come back in full[/b]: no XP, for example sandbag walls.
[*] [b]Nothing paid[/b]: no XP, for example with the build cheat on.
[/list]
=== 🧰 Hardcore options
Two sandbox options, both off by default, and you can turn on just one. Change them on the Minidoracat Build Anything page of the sandbox settings, or in game on the Rules page of the Manage panel.
[h3]Require vanilla skill levels[/h3]
[list]
[*] [b]Which level[/b]: each item needs the skill level of the matching vanilla recipe, see the table.
[*] [b]Which skill[/b]: follows the kind of material it is costed as, so anything costed as wood needs Carpentry and anything made of metal needs Welding.
[*] [b]Appliances[/b]: go by their main material. Metal ones need Welding 3, and the rest follow furniture.
[*] [b]No skill needed[/b]: wall-mounted objects, window fittings, overlays, curtains, fabric that only takes Sheets, lights, floor overlays (half-tile floors included), water and basements (entrances and Dig Basement Tile).
[*] [b]Wells and hand pumps[/b]: a well needs Masonry 4, a hand pump Welding 5.
[*] [b]Ornamental plants you can move[/b]: plants in the ground need the Agriculture level vanilla asks to move them (level 1 for most vanilla plants, 2 for a few larger ones). Potted plants need none.
[*] [b]Skill too low[/b]: the item is dimmed with a warning, the cursor square turns red, and the details say which skill and level you need.
[*] [b]Build cheat[/b]: not affected.
[*] [b]Dismantling[/b]: still needs no skill.
[/list]
[table]
[tr][th]Kind[/th][th]Wood[/th][th]Masonry[/th][th]Metal[/th][/tr]
[tr][td]Floor[/td][td]Carpentry 1[/td][td]None[/td][td]None[/td][/tr]
[tr][td]Wall, post, window frame, door frame[/td][td]Carpentry 2 (none for log walls)[/td][td]Masonry 2[/td][td]Welding 3[/td][/tr]
[tr][td]Fence[/td][td]Carpentry 3 (none for log fences)[/td][td]Masonry 5[/td][td]Welding 3[/td][/tr]
[tr][td]Door[/td][td]Carpentry 3[/td][td]As wood[/td][td]Welding 3[/td][/tr]
[tr][td]Window[/td][td]Carpentry 5[/td][td]As wood[/td][td]Welding 3 for metal-framed windows that need a separate window frame, others as wood[/td][/tr]
[tr][td]Stairs (whole set)[/td][td]Carpentry 6[/td][td]As wood[/td][td]Welding 5[/td][/tr]
[tr][td]Ramp (whole set)[/td][td]Carpentry 1[/td][td]As wood[/td][td]As wood[/td][/tr]
[tr][td]Roof[/td][td]Carpentry 2[/td][td]As wood[/td][td]As wood[/td][/tr]
[tr][td]Furniture, containers[/td][td]By carry weight: up to 2 kg Carpentry 1, up to 5 kg 3, heavier 5[/td][td]Mainly scraps into brick or stone: Masonry 1, 3 or 5 by carry weight; otherwise as wood[/td][td]Welding 3[/td][/tr]
[tr][td]Solid objects[/td][td]By carry weight, Carpentry 1, 3 or 5[/td][td]By carry weight, Masonry 1, 3 or 5[/td][td]Welding 3[/td][/tr]
[/table]
[h3]Vanilla recipe materials[/h3]
[list]
[*] [b]Extra consumables[/b]: items also use up the consumables of the matching vanilla recipe, counted in uses, see the table. Wood needs none.
[*] [b]Masonry[/b]: clay cement or concrete, 4 uses per bucket.
[*] [b]Metal[/b]: Welding Torch fuel (10 uses per torch) and Welding Rods (20 uses per pack).
[*] [b]Stone walls[/b]: take Stone Block in both modes (see Materials). With this option on they also take clay cement or concrete as in the table.
[*] [b]Where they come from[/b]: your inventory first, then the ground next to you, then nearby containers.
[*] [b]Empty buckets[/b]: turn back into empty buckets as in vanilla.
[*] [b]Material multiplier[/b]: applies to uses too, rounded up.
[*] [b]Not refunded[/b]: consumables don't come back when dismantled and give no extra XP.
[*] [b]Build cheat[/b]: nothing to pay.
[/list]
[table]
[tr][th]Kind[/th][th]Masonry: clay cement or concrete[/th][th]Metal: torch fuel + welding rods[/th][/tr]
[tr][td]Floor[/td][td]1 use[/td][td]1 + 1 uses[/td][/tr]
[tr][td]Wall[/td][td]2 uses[/td][td]5 + 6 uses[/td][/tr]
[tr][td]Window frame[/td][td]2 uses[/td][td]5 + 2 uses[/td][/tr]
[tr][td]Door frame[/td][td]2 uses[/td][td]4 + 4 uses[/td][/tr]
[tr][td]Fence[/td][td]1 use[/td][td]2 + 2 uses[/td][/tr]
[tr][td]Post[/td][td]1 use[/td][td]2 + 2 uses[/td][/tr]
[tr][td]Door[/td][td]None[/td][td]4 + 4 uses (double doors: 2 + 2 per section)[/td][/tr]
[tr][td]Metal-framed windows that need a separate window frame[/td][td]None[/td][td]2 + 2 uses[/td][/tr]
[tr][td]Stairs (whole set)[/td][td]None[/td][td]4 + 4 uses[/td][/tr]
[tr][td]Shopfront and escalator glass walls[/td][td]None[/td][td]1 + 2 uses[/td][/tr]
[tr][td]Well[/td][td]4 uses[/td][td]None[/td][/tr]
[tr][td]Hand pump[/td][td]None[/td][td]4 + 4 uses[/td][/tr]
[/table]
=== 🧰 Switches and wiring
{{img:bp-wire.gif}}
[i]Flip the switch and every light in the room comes on. In wiring mode, click a street light: its outline turns from white to yellow once it's wired.[/i]
[h3]Automatic wiring[/h3]
[list]
[*] [b]A switch in a closed room[/b]: tries to wire the lights in that room, and a notice says how many.
[*] [b]Closed room[/b]: an enclosed area of at most 400 squares.
[*] [b]Which lights[/b]: lights on the same level within 16 tiles of the switch.
[*] [b]Two-way[/b]: place a second switch in the same room and the two share one circuit, so either one switches the whole row of lights. This only happens if the circuit has room for more switches and lights, it's close enough, and you have permission.
[*] [b]The circuit already has all the lights it can take[/b]: the new switch stays separate. For lights you place later, right-click a switch with room left and choose Build Anything > Wiring... to wire them by hand.
[*] [b]Lights placed later[/b]: wired too when possible, if the room has only one group of switches.
[*] [b]When it doesn't wire[/b]: several groups of switches in the room, a full circuit, too far from the switch, or no permission. A notice says why. Wiring by hand also needs permission and the same range.
[*] [b]Too big or not closed[/b]: placing a switch there gives a This isn't a closed room notice, so wire it by hand.
[*] [b]When there is no notice[/b]: a light placed somewhere not closed, or with no switch within 16 tiles on the same level, is not wired and no notice appears.
[*] [b]Basements[/b]: ones dug with this tool, ones from the map and ones dug with Basement Building all wire lights automatically like regular rooms.
[*] [b]Other underground tiles with no room[/b]: don't wire automatically, so wire them by hand.
[/list]
[h3]Wiring by hand[/h3]
{{img:08-wiring-en.jpg}}
[list]
[*] [b]Open wiring mode[/b]: right-click the switch and choose Build Anything > Wiring...
[*] [b]Outline colours[/b]: green is this switch, yellow a wired light, white a light you can wire, grey a light on another switch or too far away to wire.
[*] [b]Click a light[/b]: adds or removes it.
[*] [b]Drag a box[/b]: hold the left mouse button and drag. The label by the box says whether it will wire or unwire, and how many lights; release to do it. If any light in the box can be wired, it only wires. It unwires only when all of them are already wired.
[*] [b]Not enough room on the circuit[/b]: a box wires from the light you started on outwards. Lights that don't fit turn grey, and the label says how many.
[*] [b]What a box leaves alone[/b]: switches, lights on another level, lights on another circuit, and lights too far away or without permission.
[*] [b]Cancel a box[/b]: right-click while dragging. Wiring mode stays open.
[*] [b]Click a light on another circuit[/b]: moves it over.
[*] [b]Click another switch[/b]: makes it two-way, and its whole circuit joins.
[*] [b]Click a wired switch[/b]: takes it off.
[*] [b]Several on one square[/b]: click again for the next one.
[*] [b]Unwire all[/b]: asks first. Once unwired you have to wire the lights back one by one, and it can't be undone.
[*] [b]Leave[/b]: Done, Esc or right-click.
[*] [b]Lights you can wire[/b]: lights built with Build Anything, and movable lights.
[*] [b]Switches you can wire[/b]: only those built with Build Anything.
[/list]
[h3]From the light's side[/h3]
{{img:09-light-menu-en.jpg}}
[list]
[*] [b]Which switches control it[/b]: right-click a light, choose Build Anything > Circuit, then hover Switches controlling it: N to outline them.
[*] [b]Unwire[/b]: the light switches on its own again.
[/list]
[h3]Limits and permissions[/h3]
[list]
[*] [b]Switches on one circuit[/b]: up to 4.
[*] [b]Lights on one circuit[/b]: the limit is set by the server (16 by default, up to 64), and a two-tile light counts as two.
[*] [b]When the limit is lowered[/b]: circuits already wired still switch and can be unwired, but take no new lights until they're under the limit.
[*] [b]Distance[/b]: switches and lights must be within 16 tiles across and 2 levels of each other.
[*] [b]Build permission[/b]: needed on every square the wiring touches, and if any square fails, nothing is wired.
[*] [b]Which squares count[/b]: each tile of a two-tile light, and the other switch's whole circuit when you join two switches.
[*] [b]Someone else's safehouse[/b]: lights there can't be wired or unwired.
[*] [b]A circuit with no switches left[/b]: is deleted, and its lights stay as they are.
[*] [b]With Enable building off[/b]: nobody can wire, but built lights and switches still work.
[*] [b]With Admins only[/b]: ordinary players can't wire, but lights and switches still work.
[/list]
=== 🧰 Dismantling
{{img:10-dismantle-en.jpg}}
[h3]Right-click Build Anything > Dismantle[/h3]
[list]
[*] [b]How[/b]: right-click and choose Build Anything > Dismantle: name. Your character walks over, and a notice says what came back.
[*] [b]Roofs[/b]: right-click the piece you want and it comes first in the Dismantle list. If you can't see the roof from downstairs, turn on Always show roofs on your level and point at it, or right-click the floor right below the piece. Two or more levels away is too far and marked "can't dismantle".
[*] [b]What it removes[/b]: walls, floors, floor overlays, roofs, stairs, ramps, garage doors and double doors built with Build Anything, plus furniture and lights that can't be moved.
[*] [b]Water you dug[/b]: it fills it back in.
[*] [b]What isn't listed[/b]: things built in vanilla or other ways, and what the map already had. Pick those up, disassemble them or smash them as in vanilla, or use Dismantle an area below.
[*] [b]"(can't dismantle)" after the name[/b]: that one is picked up or disassembled the vanilla way, and hovering says how.
[*] [b]Tools[/b]: the same as for building.
[*] [b]Materials back[/b]: between 1 and all of each material, dropped at your feet.
[*] [b]What doesn't come back[/b]: clay cement, torch fuel and welding rods used by Vanilla recipe materials, materials an admin charges by uses, and anything built with the build cheat.
[*] [b]Skill and XP[/b]: it needs no skill and gives no XP.
[*] [b]Removed as a set, materials back once[/b]: stairs, ramps, garage doors and double doors.
[*] [b]Multi-tile furniture[/b]: goes as one piece.
[*] [b]A piece isn't loaded yet[/b]: ramps, garage doors and double doors can't be dismantled.
[*] [b]A piece is missing[/b]: garage doors and double doors can't be dismantled. A ramp still comes down but returns nothing.
[*] [b]Tools for garage and double doors[/b]: go by the pieces that are actually there.
[*] [b]Landings added with stairs and ramps[/b]: go too, unless something is on them or another ramp or stairs still lead up to them.
[*] [b]Ground floors[/b]: turn back into dirt.
[*] [b]Light bulbs[/b]: an immovable light returns its bulb only if it is still in the light. Lights built in 0.5.0 or earlier never charged a bulb, so none comes back.
[*] [b]Lights taken apart with vanilla Disassemble[/b]: as in vanilla, the bulb doesn't come back.
[/list]
[h3]Dismantle an area[/h3]
[list]
[*] [b]How[/b]: right-click any square and choose Build Anything > Dismantle an area..., then hold the left button and drag a rectangle. Nothing happens until you press Dismantle (N) in the confirmation panel.
[*] [b]Range[/b]: the level you stand on, plus the roof and any Fill Ceiling tiles right above it. To include ceilings the roof helper added, stand on the roof's level.
[*] [b]Built with Build Anything[/b]: listed by kind with counts, and you can untick any of them.
[*] [b]Built in vanilla or other ways, or already on the map[/b]: tick Vanilla disassemble or Sledgehammer. Both are unticked by default.
[*] [b]Vanilla disassemble[/b]: your character disassembles each one the vanilla way, with vanilla time, tools, skills and returns. Things you built whose details say "Vanilla dismantle" go this way too.
[*] [b]Sledgehammer[/b]: needs a sledgehammer, smashes as in vanilla and returns nothing. Single doors, windows and curtains you built with Build Anything are queued here too.
[*] [b]Server limits on sledgehammers[/b]: when they aren't allowed, or only inside your own safehouse, those pieces are skipped.
[*] [b]What the sledgehammer can't reach[/b]: as in vanilla, only tiles you can see are smashed. Things behind a wall aren't listed, so walk closer until you can see them and select again.
[*] [b]A window in a wall[/b]: the window is smashed first, so select the area again for the wall.
[*] [b]Parts lying on a floor after a disassembly[/b]: pick them up, then select that floor again.
[*] [b]Someone else's safehouse[/b]: vanilla rules apply, so you can't disassemble or smash things there.
[*] [b]Order[/b]: hanging things and furniture first, then walls, then roofs and floors last.
[*] [b]At most[/b]: both parts together share the same limit as building (32 by default), so select again for the rest.
[*] [b]What can't be dismantled[/b]: is skipped and the next one goes ahead, and the final notice says why. That includes anything your character can't walk to.
[*] [b]Dismantling a nearby roof from a terrace[/b]: many pieces will say there's no room to stand. Go to the level right below the roof and dismantle it from there.
[*] [b]Stopping[/b]: walking away, pressing Esc or being interrupted stops it. Select the area again to continue.
[/list]
[h3]Before you dismantle[/h3]
[list]
[*] [b]Containers[/b]: empty them first.
[*] [b]Door and window frames[/b]: take off the door, window or boards first.
[*] [b]Upper floors[/b]: move what is on them first.
[*] [b]A floor the stairs lead up to[/b]: dismantle the stairs first.
[*] [b]Safehouses[/b]: you can't dismantle in someone else's safehouse. If you're a member without build rights, the Dismantle line is greyed out.
[*] [b]Not a member of the safehouse[/b]: the game doesn't let you interact with things in there, so the right-click menu has no Build Anything entry.
[/list]
[h3]Removal line in the details[/h3]
[table]
[tr][th]Details say[/th][th]How it comes off[/th][/tr]
[tr][td]Pick it up as usual (it can be moved)[/td][td]Pick it up as in vanilla[/td][/tr]
[tr][td]Vanilla dismantle, returns part of the materials[/td][td]Disassemble it as in vanilla[/td][/tr]
[tr][td]Right-click "Build Anything > Dismantle", which returns between 1 and all of each material[/td][td]Dismantle it with Build Anything[/td][/tr]
[tr][td]Vanilla "Remove curtains", returns 1 sheet[/td][td]Take the curtain down as in vanilla. With Sledgehammer ticked, Dismantle an area smashes it for nothing[/td][/tr]
[tr][td]Only by smashing with a sledgehammer. No materials back.[/td][td]For example doors and windows that can't be moved (not garage or double doors, see above). With Sledgehammer ticked, Dismantle an area queues them too[/td][/tr]
[tr][td]Removal: fill dug ground back in with "Fill Basement Tile". Plain dug tiles give no materials back; the entrance stairs refund like dismantling.[/td][td]Basements, see Filling back in under Rules for each kind: basement rooms, filling and dismantling[/td][/tr]
[/table]
=== 🧰 Blueprints: planning
Draw a whole building on the ground as a blueprint first (only a ghost, nothing is charged), then build from it, save it or share it with friends. A blueprint only shows on your own screen, so other players can't see it.
{{img:18-plan-en.jpg}}
[h3]Start planning[/h3]
[list]
[*] [b]Open[/b]: press Plan in the build window, or New blank blueprint in the library.
[*] [b]Draw[/b]: pick items and click or drag rows as usual. What you place is only added to the blueprint. The quick pick bar and the eyedropper work too.
[*] [b]A whole roof[/b]: add it in one go with the Roof Helper, see Blueprints: Roof Helper.
[*] [b]Finish[/b]: press Done on the toolbar, or Plan in the window again. The blueprint is saved and the blueprint panel opens.
[*] [b]One at a time[/b]: only one blueprint can be on the ground.
[*] [b]Floors in one cell[/b]: a cell holds only one floor per level, and the later one replaces the earlier one.
[*] [b]Build recipes[/b]: drawing ignores materials, tools and skill. Only the terrain, someone standing there and someone else's safehouse get in the way.
[*] [b]Can't be added to a blueprint[/b]: wall paint, wallpaper, plaster, basement entrances, digging or filling basement tiles, and buildings that another mod places itself (such as Bunker Gate's gates and towers).
[/list]
[h3]Toolbar[/h3]
[list]
[*] [b]Undo, Redo[/b]: Ctrl+Z and Ctrl+Y by default, up to 50 steps.
[*] [b]Floors[/b]: Floor down and Floor up, or PgUp/PgDn, change the floor you draw on.
[*] [b]Hide/Show[/b]: hides the ghost on the ground without saving. It can also have a key (Blueprint: hide/show, unbound by default).
[*] [b]Done[/b]: saves and opens the blueprint panel. Closing the toolbar with its X does the same.
[*] [b]Cancel[/b]: leaves planning and drops unsaved changes, asking first if there are any.
[*] [b]After you cancel[/b]: a saved blueprint goes back to how and where it was last saved. One that was never saved is gone.
[*] [b]If the last saved version can't be read back[/b]: your changes stay, and you can press Done to save them.
[/list]
[h3]Select and erase[/h3]
[list]
[*] [b]Select[/b]: hold the left button and drag a box. The toolbar gets another row: Move, Rotate 90°, Copy, Delete, Save as new.
[*] [b]Select on every floor[/b]: hold Shift while you drag.
[*] [b]Multi-tile objects[/b]: touching one tile counts as the whole object, for both selecting and erasing.
[*] [b]Move, Copy[/b]: the selected pieces follow the mouse. Click to drop, R to rotate 90°, right-click to cancel.
[*] [b]Copy in a row[/b]: after pressing Copy, hold the left button and drag sideways to line up copies, then release to drop them all. One Undo removes the whole row.
[*] [b]What can't turn[/b]: wall corners, stairs climbing north and things with no other facing keep their facing, and a notice says how many.
[*] [b]Stairs climbing west[/b]: turn to climb north. The game has no stairs climbing east or south.
[*] [b]Delete[/b]: the Delete button or the Delete key.
[*] [b]Save as new[/b]: saves the selected pieces as a new blueprint in the same place.
[*] [b]Erase[/b]: hold the left button and drag a box to erase the pieces in it. Right-click to stop.
[/list]
[h3]Limits and saving[/h3]
[list]
[*] [b]Size[/b]: up to 64 tiles per side, 4 floors and 4,096 pieces. A row of copies is cut down to the number that fits. Anything else over the limit isn't added, and a notice says why.
[*] [b]When it saves[/b]: on Done, Save, Put away and when you place it. A blueprint that was never saved also saves when you press Move in the panel.
[*] [b]If the game crashes[/b]: the unsaved part is lost.
[*] [b]If it can't save[/b]: the blueprint stays and a notice asks you to check your disk space. Put away, Done, Move and swapping blueprints wait until it can save.
[*] [b]A saved blueprint you changed[/b]: Done, Save, Move, Put away and replacing the one on the ground first ask Overwrite, Save as new or Cancel.
[*] [b]Save as new[/b]: saves a new blueprint, which becomes the one on the ground. The original is left as it was.
[*] [b]Cancel[/b]: does nothing, and you stay in planning.
[*] [b]If you erased everything[/b]: only Overwrite and Cancel are offered.
[/list]
=== 🧰 Blueprints: Roof Helper
Pick a sloped roof, drag over the house's footprint on the ground, and the whole roof is added to the blueprint at once. Then build from the blueprint or follow it yourself.
{{img:bp-roof.gif}}
[i]With the walls up, the whole roof goes down as a ghost first, then gets built from the blueprint. The triangles at both ends are gable walls.[/i]
[h3]Opening it[/h3]
[list]
[*] [b]How[/b]: select a sloped roof piece in the build window and press Roof helper in the details (icon only in a narrow window). It starts planning if you aren't already.
[*] [b]To place pieces one at a time[/b]: press Build piece by piece.
[*] [b]Which roofs[/b]: 30-degree and 45-degree sloped roofs that can be recognized as a full set.
[*] [b]The button is greyed out[/b]: the set can't form a whole roof, or the server disabled tiles it needs (for example 30-degree sets with ceilings off). The details say why.
[*] [b]Right after you join a game[/b]: the button may take a moment to appear.
[*] [b]Using ShowRoof[/b]: leave it on to select vanilla sloped roofs and build from existing blueprints. If only the ceiling was built, build from the same blueprint again.
[*] [b]What you see with ShowRoof[/b]: nearby sloped roofs on your level stay visible except in split-screen, where they fade as usual. Your settings still control roofs above you.
[/list]
[h3]The panel[/h3]
<!-- 圖：拖到一半的 30 度雙斜 4×5 預覽，右上是屋頂助手面板 -->
{{img:24-roof-helper-en.jpg}}
[list]
[*] [b]Shape[/b]: Gable, Hip or Shed. 45-degree sets also have Flat.
[*] [b]Direction[/b]: which way the ridge runs for Gable, which way the low side faces for Shed. 45-degree Shed roofs only face south or east.
[*] [b]Gable walls[/b]: pick a wall set from Gable Walls to close the triangles at both ends of the roof. The default is None, and only Gable and Shed roofs can have them.
[*] [b]Gable walls went back to None[/b]: that set isn't complete or its pitch doesn't match the roof, and the panel says so.
[*] [b]Full walls under the gable[/b]: the middle of a 45-degree roof spanning 7 tiles or more, and the sides of a Shed roof where it steps up a level, copy the house wall one level down on that edge.
[*] [b]No wall to copy[/b]: if no house wall is found along the whole edge, those tiles are left empty and you wall them yourself.
[*] [b]Floor[/b]: one level above the one you stand on by default. On a taller house, use + and - to go one level above the top walls.
[*] [b]What holds the roof up[/b]: the walls right below it, see "Roofs" under Rules for each kind: stairs, ramps and roofs.
[*] [b]Drag an area[/b]: hold the left mouse button and drag over the house's footprint. Let go to add the whole roof to the blueprint, not built yet.
[*] [b]Walls all around[/b]: if that level has walls all around the area, letting go first asks whether to Move to the level above or Keep on this level.
[*] [b]If the Roof Helper started the planning[/b]: letting go saves the blueprint and ends planning. If the blueprint was empty before, press Build from blueprint in the panel to pay and build right away.
[*] [b]Blueprint already had pieces[/b]: letting go opens the blueprint panel, and you decide there whether to build the whole blueprint.
[*] [b]Already planning[/b]: you stay in planning.
[*] [b]To be able to take the whole roof back[/b]: press Plan first, then open the Roof Helper. After letting go, press Undo (Ctrl+Z by default).
[*] [b]Check that you're still planning before pressing Ctrl+Z[/b]: once planning has ended, the same keys while placing are Undo last build, which takes down what you really built.
[/list]
[h3]Rules[/h3]
[list]
[*] [b]Area size[/b]: at least 2 tiles per side. 30-degree Gable and Hip roofs span up to 11 tiles, and 45-degree sets without flat tops span up to 6.
[*] [b]Ceilings[/b]: sloped roofs get a ceiling tile under every tile, which an enclosed room needs to count as indoors and stay dry. Tiles that already have a floor on the roof's level or in the blueprint get none.
[*] [b]More materials[/b]: ceilings count as pieces, so a 30-degree 6×8 Gable has 96 (not counting gable walls), a 45-degree 6×4 Gable 36 and a 45-degree 5×5 Hip 40.
[*] [b]45-degree roofs[/b]: only the south and east slopes are drawn, so add gable walls to close the sides.
[*] [b]45-degree Hip roofs[/b]: for sets without half tiles, the short side must be even, or 7 tiles or more.
[*] [b]When it can't be added[/b]: going past the blueprint limits or needing tiles the server turned off shows a notice with the reason, and nothing is added.
[*] [b]Gamepad[/b]: dragging an area needs a mouse.
[/list]
=== 🧰 Blueprints: placing and the blueprint panel
{{img:bp-place-en.gif}}
[i]The whole blueprint follows the mouse. Press R to rotate it 90° and click to place it. A yellow frame means you're missing materials or tools.[/i]
[h3]Placing on the ground[/h3]
[list]
[*] [b]From the library[/b]: pick one and press Place, click to put it down, right-click to cancel.
[*] [b]Outline of the whole blueprint[/b]: a large blueprint only draws the pieces near the mouse, so the outline shows how much ground it takes.
[*] [b]Back to original spot[/b]: on the toolbar when the saved position is within 100 tiles.
[*] [b]Another one already on the ground[/b]: you're asked first. The old one is saved and put away, and what's built stays.
[*] [b]Move[/b]: Move in the blueprint panel picks the blueprint up to place it again. Right-click puts it back where it was.
[*] [b]Unsaved changes in the one on the ground[/b]: you're asked how to save them before it's replaced or moved, see Limits and saving under Blueprints: planning.
[*] [b]Frame colours[/b]: pale purple can be built, yellow is missing materials or tools, red can't be built and gets a warning mark. Pieces waiting for nearby pieces are drawn as buildable.
[*] [b]Coming back[/b]: the blueprint is still there when you return. Every save and every server keeps its own, stored on your computer.
[*] [b]If the blueprint file can't be opened this time[/b]: it's hidden but its spot is kept, and it's read again next time you load. It's only removed when the file was deleted or damaged.
[/list]
[h3]Blueprint panel[/h3]
{{img:19-plan-panel-en.jpg}}
[list]
[*] [b]Open[/b]: press Blueprints in the build window while a blueprint is on the ground.
[*] [b]Edit[/b]: goes back to planning this one.
[*] [b]Put away[/b]: asks first, saves, then removes the blueprint from the ground. What's built stays in the world, and you can place it again from the library.
[/list]
[h3]Materials tab[/h3]
[list]
[*] [b]Materials list[/b]: what the unbuilt pieces need together. On hand is what you carry plus the ground nearby. With supply boxes there's also a Boxes column, and Short is what's still missing after both. Names ending in "(uses)" are counted in uses.
[*] [b]"The materials are in your supply boxes, not picked up yet"[/b]: you're not short. Press Build from blueprint and your character fetches them. If you can't carry more, drop a few things first.
[*] [b]Enough for the whole thing?[/b]: each piece's frame only checks itself, so go by this list.
[*] [b]Pieces that can't be built[/b]: grouped by reason. Press Show and those pieces flash in the world.
[*] [b]"Waiting for nearby pieces to be built first"[/b]: needs no action. Once the nearby pieces are in place, Build from blueprint carries on with them.
[/list]
[h3]Floor plan tab[/h3]
[list]
[*] [b]What it shows[/b]: one block per tile, coloured by the worst state on it, with your own position marked. Very large blueprints switch to one block per 2×2 tiles.
[*] [b]Click a tile[/b]: its pieces flash in the world.
[/list]
[h3]When a mod is updated or removed[/h3]
[list]
[*] [b]Notice[/b]: when a mod the blueprint on the ground uses isn't enabled, lost tiles in an update, or the server turned some items off, a notice says why when you join. Open the blueprint panel to see which pieces.
[*] [b]Only once[/b]: it only appears when more pieces can't be built than last time.
[/list]
=== 🧰 Blueprints: building from a blueprint and supply boxes
{{img:bp-autobuild.gif}}
[i]Sped up: floors and walls turn from ghosts into the real thing, piece by piece.[/i]
[h3]Build from blueprint[/h3]
[list]
[*] [b]Start[/b]: press Build from blueprint in the blueprint panel, and your character walks over and builds batch by batch.
[*] [b]Same as by hand[/b]: you pay materials and get XP, and the server checks distance, safehouse, materials and skill for every piece.
[*] [b]Server owners can turn it off[/b]: with the sandbox option Allow building from blueprints off it can't start, but planning, the library and the materials list still work.
[*] [b]Order[/b]: floors first, then walls, posts, door frames, window frames and fences, then stairs, doors, windows and curtains, roofs, and finally furniture and everything else.
[*] [b]Where it starts[/b]: lower floors first within each step. Floors go row by row from the corner nearest to you, in one pass even when several kinds alternate. Walls, stairs, doors, windows and roofs carry on with whichever piece is closest.
[*] [b]Furniture and everything else[/b]: placed one kind at a time.
[*] [b]Upstairs floors[/b]: wait until the walls below them are built.
[*] [b]Things laid on a floor[/b]: rugs, half-tile floors and the like wait for that square's floor. If the floor can't be built, they wait too.
[*] [b]Build recipes[/b]: built square by square as in vanilla, and skipped when materials, tools or skill are missing or it's too dark.
[*] [b]What can't be built this round[/b]: is skipped, including pieces you can't walk to, while the rest go on, and a summary at the end says how many are left and why. Fix that and press Build from blueprint again to build only the rest.
[*] [b]Pieces two or more floors away from you[/b]: are skipped this round. Go up or down to that floor and press it again.
[*] [b]Wall paint, wallpaper and plaster[/b]: can't be built from a blueprint and are skipped.
[*] [b]All built[/b]: the blueprint on the ground is put away by itself.
[*] [b]All built but it can't save[/b]: the blueprint stays on the ground. Check your disk space, then press Put away in the blueprint panel.
[*] [b]A piece of a set taken down[/b]: when a ramp, garage door or double door loses a piece while you're nearby, the blueprint marks it as not built again within 5 seconds.
[/list]
[h3]Pausing and stopping[/h3]
[list]
[*] [b]It pauses[/b]: when you press Pause, press Esc, walk away, attack or aim, build or dismantle something yourself (including recipes placed one at a time such as stairs, and paint, wallpaper or plaster), start editing or moving the blueprint on the ground, a zombie chases you, the game is paused, or the server refuses a whole batch. A notice says why.
[*] [b]Carry on[/b]: once that's dealt with, press Resume to continue with the rest.
[*] [b]While planning[/b]: Build from blueprint can't be pressed, so press Done first.
[*] [b]Finish what you're doing first[/b]: while something you're building or dismantling yourself is still going, it says "Already building." Let it finish, then press Build from blueprint.
[*] [b]Recipes placed one at a time, such as stairs[/b]: pressing Build from blueprint halfway through may cancel that item without a warning. Wait until it's finished.
[*] [b]It stops[/b]: when you get in a vehicle, fall asleep, die, the blueprint is put away or replaced, or an admin turns building from blueprints off. Press Build from blueprint again to start on the rest.
[*] [b]What's built stays[/b]: pausing or stopping never takes anything down.
[/list]
[h3]Supply boxes[/h3]
[list]
[*] [b]Pick one[/b]: with a blueprint on the ground, right-click a crate, cupboard or other container and choose Build Anything > Use as blueprint supply box. You can pick several, up to 100 per save.
[*] [b]How it takes things[/b]: your character builds with what they're carrying first, then fetches more and comes back to build. One box per trip, nearest first, up to your carry limit.
[*] [b]Several kinds per trip[/b]: for floors, walls, doors, windows and roofs, they also take what the next pieces on that floor need. For furniture, only the kind being placed.
[*] [b]It also takes[/b]: boxes of nails when nails run short, and part-used dirt, gravel and sand sacks.
[*] [b]Containers you didn't pick[/b]: your character makes no trips to them.
[*] [b]Before moving, replacing, adding or removing containers[/b]: stop using the supply boxes on that tile, then pick them again when you're done. The game remembers them as "container number N on this tile", so if the order changes, materials come from the wrong one.
[*] [b]Stop using one[/b]: right-click it and choose Build Anything > Stop using as blueprint supply box, or press Remove on the Materials tab. Nothing inside is touched.
[*] [b]Boxes it can't use[/b]: too far or not loaded, gone, in someone else's safehouse, locked, or no free spot next to it. They're skipped this round, and the Materials tab shows why under that box. A box with no free spot next to it still counts in the Boxes column; ones that can't be opened don't.
[*] [b]Not enough in the boxes[/b]: if together they don't have everything a piece needs, nothing is taken for that piece.
[*] [b]Carrying too much[/b]: if you can't carry even one piece's worth, those pieces wait, and it goes back for more once you carry less.
[*] [b]Bring these yourself[/b]: tools, plus the clay cement, concrete, torch fuel and welding rods the hardcore options use up. They're never fetched from supply boxes.
[*] [b]No materials are fetched for[/b]: pieces missing a tool, and pieces marked Recipe.
[*] [b]Where it's kept[/b]: the boxes you picked are kept with the blueprint on the ground, on your computer, separately for every save.
[/list]
=== 🧰 Blueprints: library, sharing and import
{{img:21-library-en.jpg}}
[h3]Blueprint library[/h3]
[list]
[*] [b]Open[/b]: press Blueprints in the build window when no blueprint is on the ground. The Plan Blueprint toolbar and the blueprint panel have Library too.
[*] [b]For each blueprint[/b]: select it in the list to show Place, Share, Rename, Duplicate and Delete under its details.
[*] [b]Narrow screens[/b]: Details opens the selected one, and Back to list or Esc returns.
[*] [b]Names[/b]: up to 40 characters.
[*] [b]New blank blueprint[/b]: if a blueprint is on the ground it asks first, saves and puts that one away (built pieces stay), then opens a blank one.
[*] [b]Renaming the one on the ground[/b]: it's renamed there too.
[*] [b]Deleting the one on the ground[/b]: it becomes an unsaved blueprint that gets a new file name when saved.
[*] [b]Placing a file again after its contents changed[/b]: the file's version replaces the one on the ground, if that one isn't being planned.
[*] [b]Placing the one you're planning again[/b]: just moves the one on the ground. It asks about swapping only when you place it from Import with items swapped.
[/list]
[h3]Blueprint files[/h3]
[list]
[*] [b]Where they are kept[/b]: each blueprint is a file on your computer, shared by every save and every server, with no limit on how many.
[*] [b]Folder[/b]: Zomboid/mod_storage/minidoracatbuilderfor42/MinidoracatBuilder/plans
[*] [b]Folder for game 42.22 and earlier[/b]: Zomboid/Lua/MinidoracatBuilder/plans. Both are listed. The first wins when a name is in both, and an old one you save again goes to the first.
[*] [b]File names[/b]: the same as the blueprint, such as "Test house.txt", and renaming changes both. Characters the system can't use are dropped, and a 2, 3 and so on is added when the name is taken.
[*] [b]Names turned into plain letters and numbers[/b]: only when this computer can't keep names in other scripts (such as Chinese).
[*] [b]Backups[/b]: the .cfg file with the same name is a backup. If saving or renaming is cut off halfway, the blueprint still comes back next time you load.
[*] [b]Files you put in the folder yourself[/b]: names can use letters in any script, numbers, spaces and - _ ( ). Names with a full stop or other symbols, or that are too long, aren't listed, and the title row says how many files weren't listed.
[/list]
[h3]Sharing[/h3]
[list]
[*] [b]Share code[/b]: pick one and press Share. The share code is copied to the clipboard, so just paste it to your friend.
[*] [b]Include the position?[/b]: blueprints with a saved position ask first. With it, a friend on the same map and within 100 tiles of that spot can put it back there.
[*] [b]Keeping your location private[/b]: Leave it out only removes the coordinates from the share code. A .txt file with a saved position still has them, so don't send the file.
[*] [b]Share codes that are too long[/b]: chat apps may cut off codes over 2,000 characters, and the game doesn't copy ones over 60,000. Send the file instead.
[*] [b]Sending the file[/b]: send the .txt file from your blueprint folder, and your friend puts it in theirs (the mod_storage one). The .cfg is a backup and isn't needed.
[*] [b]Your friend sees "This was saved by a newer version of Build Anything."[/b]: the blueprint has On surface pieces. It reads fine once your friend updates the mod.
[/list]
[h3]Import[/h3]
<!-- 圖：匯入框貼上分享碼、按「檢查」後的結果 -->
{{img:22-import-en.jpg}}
[list]
[*] [b]Paste a share code[/b]: copy the share code, press Import in the library, then press Paste from clipboard. Pressing it again replaces the code.
[*] [b]What you just copied doesn't show up[/b]: switch to another window and back to the game, then press it again.
[*] [b]Codes that are too long[/b]: can't be pasted, so use the blueprint file instead.
[*] [b]Paste or type into the box[/b]: the "Paste or type a share code here" box needs the newer Minidoracat UI Library. A complete share code is read right away.
[*] [b]From a file[/b]: put your friend's blueprint file in the blueprint folder and pick it under Or pick a file from the folder.
[*] [b]Your folder already has a file with that name[/b]: rename the one you received before putting it in, so it doesn't overwrite your own blueprint.
[*] [b]Check[/b]: press Check to see how many pieces can be built here. A share code that's incomplete or was edited says why.
[*] [b]Pieces you can't build here[/b]: listed by reason. A missing mod shows its name and Workshop ID, with an Open Workshop page button.
[*] [b]Swap for...[/b]: swaps every copy of a missing item for one available here. If you leave them, you can still save and place it, and those pieces are marked as unbuildable.
[*] [b]Keep it[/b]: Save to library, or Place it on the ground straight away.
[*] [b]Share codes[/b]: Save to library asks about overwriting only if exactly one blueprint in the library has the same name and it isn't being planned or moved. In every other case, and with Place, the code becomes a new blueprint.
[*] [b]Blueprint files with items swapped[/b]: both buttons ask about overwriting first. Overwrite replaces that file, and the same blueprint on the ground changes with it.
[*] [b]While the original is being planned[/b]: it doesn't ask, and the one with swapped items becomes a separate blueprint.
[*] [b]While the original is being moved[/b]: Save to library saves a new blueprint by itself, and Place still asks.
[*] [b]Blueprint files with nothing swapped[/b]: aren't rewritten.
[/list]
=== 🧰 Blueprints: capturing a building
{{img:bp-capture-en.gif}}
[i]Press Capture a building in the library, hold the left button and drag a rectangle around the house, then name it and save it as a blueprint.[/i]
[list]
[*] [b]What you can capture[/b]: buildings from the map and ones anyone built.
[*] [b]Area[/b]: up to 64 tiles per side, reading 4 floors up from your floor.
[*] [b]Choosing floors[/b]: when two or more floors in the area have something on them, the result lists each one. Only the ticked floors are saved, and all are ticked by default.
[*] [b]Keeping only upper floors[/b]: the lowest ticked floor becomes floor 1 of the blueprint, and unticked floors in between stay empty.
[*] [b]Tiles left out[/b]: things turned off on this server, fixtures with special functions, trees, plants and crops, natural ground (grass, dirt), multi-tile objects sticking out of the area, and tiles Build Anything can't build.
[*] [b]Things left out[/b]: items on the ground, what's inside containers, vehicles and corpses.
[*] [b]Landings from ramps and stairs[/b]: aren't kept separately when the whole set is inside the area, because building from the blueprint adds them again. When only the top part is inside, the landing is kept as a regular floor.
[*] [b]Over 4,096 pieces[/b]: only part is kept. Select a smaller area and save it in parts to keep everything.
[*] [b]Garage doors that are too wide[/b]: kept anyway. If they're wider than this server allows in one build they can't be built here, but servers with a higher limit can build them.
[*] [b]Reading goes wrong[/b]: a notice says so and nothing is saved. Select a different area and try again.
[*] [b]Gamepad[/b]: selecting an area needs a mouse.
[/list]
=== 🧰 Gamepad
[h3]Build window[/h3]
[list]
[*] [b]Tabs[/b]: LB/RB.
[*] [b]Pick[/b]: move with the D-pad, A selects, A again starts building.
[*] [b]Favorite[/b]: Y adds it to favorites.
[*] [b]Scroll the details[/b]: right stick.
[*] [b]Details in a narrow window[/b]: press A to select, then D-pad down to highlight Details and A to open it. B returns to the tile.
[*] [b]Close[/b]: B.
[/list]
[h3]Placing[/h3]
[list]
[*] [b]Rotate[/b]: LB/RB.
[*] [b]Build[/b]: A.
[*] [b]Cancel[/b]: B.
[*] [b]Changing level[/b]: for roofs, floors, and walls, fences, posts, door frames, window frames, doors and windows, X switches between one level up and this level.
[*] [b]Rows, areas and Dismantle an area[/b]: mouse only. With a gamepad you build one tile and dismantle one piece at a time, and garage doors are 2 tiles wide.
[*] [b]Quick pick bar[/b]: while placing, press the right stick (R3) to move into the bar, A to switch to that item, and B to go back to the cursor.
[*] [b]Folding the quick pick bar[/b]: press R3 again while you're in the bar. It folds and you're back at the cursor.
[/list]
[h3]Blueprints[/h3]
[list]
[*] [b]Select and erase in planning[/b]: A sets the first corner, A again sets the other, B stops.
[*] [b]Placing on the ground[/b]: LB/RB rotate 90°, A places, X goes back to the original spot, B cancels.
[*] [b]Copy in planning[/b]: one copy at a time, and it can't be dragged into a row.
[*] [b]Blueprint panel[/b]: LB/RB switch tabs. On the floor plan, move with the D-pad and press A to see where that tile's pieces are.
[*] [b]Mouse only[/b]: Capture a building, and dragging an area with the Roof Helper.
[/list]
[h3]Wiring mode[/h3]
[list]
[*] [b]Add or remove[/b]: A.
[*] [b]Select several lights[/b]: RB sets the first corner, move to the other corner and press A to confirm, or B to drop the box.
[*] [b]Wire this room[/b]: X.
[*] [b]Unwire all[/b]: LB. It asks first.
[*] [b]Leave[/b]: B.
[/list]
=== ⚙️ Admin panel
{{img:14-admin-en.jpg}}
Players who can change sandbox options can decide in game what every player can build. The panel changes the sandbox options in the next chapter.
[h3]Opening it[/h3]
[list]
[*] [b]Who sees it[/b]: you in singleplayer, the host in co-op, and players allowed to change sandbox options.
[*] [b]Where[/b]: the Manage button in the Build Anything window.
[/list]
[h3]Five pages[/h3]
[list]
[*] [b]Kinds[/b]: set each of the 27 kinds to Everyone, Admins only or Off.
[*] [b]Default kinds[/b]: Wells and Hand Pumps, Water, Basements and Trees are off, and the others are Everyone.
[*] [b]Label on the well row[/b]: Endless water or Finite water, following the switch on the Rules page.
[*] [b]Sources[/b]: set all tiles from a mod to Everyone, Admins only or Off.
[*] [b]Tilesets[/b]: set each tileset to Everyone, Admins only or Off. Ones you don't change follow Other tilesets (Everyone / Admins only) at the top.
[*] [b]Per item[/b]: settings for a single tile, see Per item below.
[*] [b]Rules[/b]: the sixteen rules from the sandbox page. Sandbox options and defaults says what each one does.
[*] [b]Server records[/b]: at the bottom of the Rules page, how many entries, files and how much space each of the server's five records uses.
[*] [b]Counts differ from the build window[/b]: the admin panel includes disabled tiles. The build window counts available tiles from the selected source plus recipes visible to this player.
[/list]
[h3]Who can build[/h3]
[list]
[*] [b]Everyone[/b]: as usual.
[*] [b]Admins only[/b]: only players allowed to use the build cheat can build it, and they don't need to have it on. Other players still see it in the catalog, dimmed with a lock.
[*] [b]Off[/b]: nobody can build it.
[*] [b]Which one wins[/b]: anything set to Off stays off. Otherwise Who can build on the Per item page comes first, then the strictest of kind, source and tileset.
[*] [b]Opening only a few tilesets[/b]: set Other tilesets to Admins only, then set the ones you want to Everyone. Tile packs installed later aren't opened to players automatically.
[*] [b]Building only inside safehouses[/b]: set Where players can build on the Rules page to Own safehouses only.
[*] [b]You don't see three choices[/b]: update Minidoracat UI Library. Older versions show only a switch, and per-item materials must be typed as item IDs.
[/list]
[h3]Per item[/h3]
[list]
[*] [b]Adding one[/b]: type a name, tile name or tileset in "Search for a tile to add or change" and click a result. Entries you've set are listed below, and you can click one to change or delete it.
[*] [b]Who can build[/b]: No separate setting (follows kind, source and tileset), Everyone, Admins only or Off. A tile set to Off is dimmed with a lock in the players' catalog.
[*] [b]Skill[/b]: Automatic, or one skill and a level (0–10), required only with Require vanilla skill levels on.
[*] [b]Materials[/b]: press Change materials, up to 6 kinds at 1–100 each, using Pick from the item list or typing the full item ID (for example Base.Plank). Amounts are multiplied by the material cost multiplier.
[*] [b]Items or uses[/b]: for things with several uses (wire, welding rods, duct tape and so on) you can pick "uses" instead of "items" next to the amount. Wire at 3 uses is three tenths of a spool, and the line below shows how many uses one item has. Uses aren't refunded when dismantled and give no XP. Prices stay as they were unless you change them.
[*] [b]Whole items only[/b]: single-use things like planks and nails, the Welding Torch, buckets of concrete and other mortar, and anything dismantling gives back whole, such as a Sack of Clay.
[*] [b]Minimum materials[/b]: no less than what is charged even at multiplier 0 (mostly what dismantling gives back, and the sack for clay floors).
[*] [b]Tools and consumables[/b]: stay automatic.
[*] [b]Dirt, grass, gravel and sand floors[/b]: the materials can't list that same sack, because it's charged by uses.
[*] [b]When the materials are ignored[/b]: if an item isn't loaded or an amount is wrong (out of range, too many kinds, below the minimum), the automatic price applies. Who can build and the skill still apply.
[*] [b]When the skill is ignored[/b]: if you removed the mod that adds the skill, or the level is wrong, Admins only and Off still apply and just the skill is dropped. Entries set to Everyone or No separate setting are skipped.
[*] [b]Any other mistake[/b]: the server skips the whole entry.
[*] [b]Room left[/b]: the top shows about how many more entries fit, up to 32,000 bytes in total.
[*] [b]Multi-tile items[/b]: multi-tile furniture, stairs and door sets can only be set on the tile the catalog lists, and other facings follow that tile.
[/list]
[h3]Applying[/h3]
[list]
[*] [b]Change, then apply[/b]: nothing changes until you press Apply. Your changes stay when you close and reopen the panel, and Revert drops them.
[*] [b]After applying[/b]: the server saves them, and every player's Build Anything follows within a few seconds.
[*] [b]Two admins press Apply at almost the same time[/b]: the later one overwrites the earlier one.
[*] [b]If the server doesn't apply them[/b]: the panel says why, and Try again sends them again.
[*] [b]Kinds, sources or tilesets set to Off[/b]: players can't see or build them. Things already built stay, and whoever could dismantle them still can.
[*] [b]Tiles set to Off under Per item[/b]: still show in the catalog, dimmed with a lock, but can't be built.
[*] [b]Enable building turned off[/b]: nobody, admins included, can build, dismantle, fill basements or wire with this mod.
[*] [b]The three basement digging items[/b]: aren't affected by sources and tilesets, only by the Basements kind on the Kinds page.
[*] [b]The base game[/b]: can't be turned off as a whole, so turn off its tilesets or kinds instead.
[/list]
[h3]Shortcuts in the details[/h3]
[list]
[*] [b]Where[/b]: when an admin selects an item, Turn off this tileset and Turn off this source appear above Build in the details. They're hidden in a narrow window.
[*] [b]Confirm first[/b]: a confirmation says how many items it turns off, and pressing Turn off applies it for every player.
[*] [b]Turning it back on[/b]: use the admin panel.
[/list]
=== ⚙️ Sandbox options and defaults
{{img:12-sandbox-en.jpg}}
On the Minidoracat Build Anything page of the sandbox settings, or in game with the Manage panel.
[table]
[tr][th]Option[/th][th]Default[/th][th]Range[/th][th]What it does[/th][/tr]
[tr][td]Enable building[/td][td]On[/td][td]On/off[/td][td]When off, nobody (admins included) can build, dismantle, fill basements or wire with this mod. Things already built stay[/td][/tr]
[tr][td]Who can build[/td][td]Everyone[/td][td]Everyone / Admins only[/td][td]Admins only: only players allowed to use the build cheat can build[/td][/tr]
[tr][td]Where players can build[/td][td]Like vanilla[/td][td]Like vanilla / Own safehouses only[/td][td]Like vanilla: unclaimed land and safehouses where the player may build. Own safehouses only: nothing on public roads or unclaimed land[/td][/tr]
[tr][td]Maximum build distance (tiles)[/td][td]3[/td][td]2–8[/td][td]From the player to the nearest square of the item, at most one floor above or below[/td][/tr]
[tr][td]Most items at once[/td][td]32[/td][td]1–64[/td][td]The most items in one batch. Dragging more than this builds them in batches one after another, and Undo last build also removes in batches. Dismantling an area takes at most this many items at once. Also the widest garage door (2 when set lower)[/td][/tr]
[tr][td]Most pieces per tile[/td][td]3[/td][td]1–5[/td][td]With Same tile or On surface on, how many blocking objects and containers one tile can hold. 1 turns both off. Only affects new builds, and pieces already built stay[/td][/tr]
[tr][td]Material cost multiplier[/td][td]1.0[/td][td]0–10[/td][td]Multiplies every material amount, rounded up. 0 = no ordinary materials, but tools are still needed. What is still charged below 1 is listed under the table[/td][/tr]
[tr][td]Require vanilla skill levels[/td][td]Off[/td][td]On/off[/td][td]Each item needs the skill level of the matching vanilla recipe, for example a wooden wall needs Carpentry 2. See Hardcore options for the levels[/td][/tr]
[tr][td]Vanilla recipe materials[/td][td]Off[/td][td]On/off[/td][td]Items also use up consumables: masonry uses clay cement or concrete, metal uses Welding Torch fuel and Welding Rods. They aren't refunded when dismantled. See Hardcore options for the uses[/td][/tr]
[tr][td]Zombies can't break builds[/td][td]Off[/td][td]On/off[/td][td]Zombies don't attack walls, fences, posts, stairs, wells and hand pumps, furniture, containers, solid objects or blocking appliances and lights built with this mod, and don't path through them. Player weapons can't break them either, but sledgehammers and dismantling still work. Zombies still climb over low fences like vanilla, and crawling zombies still bang on them but can't break them. Windows and boards nailed over them still break like vanilla. Things already built need a reload, see under the table[/td][/tr]
[tr][td]Zombies can't break doors[/td][td]Off[/td][td]On/off[/td][td]Zombies still bang on doors built with this mod but can't break them. Doors built before this option existed aren't recognized and break like vanilla. Doors already built need a reload, see under the table[/td][/tr]
[tr][td]Container capacity multiplier[/td][td]1.0[/td][td]1–10[/td][td]Multiplies the capacity of containers built with this mod, rounded, up to 100 (the game's limit), fridge freezers too. When it goes down, the items inside stay, but no more fit. Containers marked Recipe don't use it, and ones upgraded by Customizable Containers or Upgradeable Storage keep their own capacity. At 1 this mod leaves capacity alone. Containers already built need a reload, see under the table[/td][/tr]
[tr][td]Finite water in new wells[/td][td]Off[/td][td]On/off[/td][td]Wells and hand pumps built from then on each have a 400 L tank that starts empty and slowly collects rain outdoors (rainwater is tainted). Wells already built and the map's own wells keep endless water. Dismantling a well that still holds water loses that water[/td][/tr]
[tr][td]Allow building from blueprints[/td][td]On[/td][td]On/off[/td][td]Lets players have their character build a placed blueprint, see Blueprints: building from a blueprint and supply boxes. When off, it can't start, but planning, the library and the materials list still work[/td][/tr]
[tr][td]Who can fill basements[/td][td]Same as dismantling[/td][td]Same as dismantling / Admins only / No one[/td][td]Who can fill dug basement tiles back in. Same as dismantling: anyone allowed to dismantle there (Who can build and safehouse rules). Admins only: only players allowed to use the build cheat. No one: filling is turned off. Applies even when basement digging is off[/td][/tr]
[tr][td]Most lights per circuit[/td][td]16[/td][td]16–64[/td][td]A two-tile light counts as two, and a change applies from the next wiring. Higher values mean more lights updated per switch press, so more work for the server and nearby players. Lowering it doesn't remove existing wiring[/td][/tr]
[/table]
[list]
[*] [b]Options that need a reload[/b]: Zombies can't break builds, Zombies can't break doors and Container capacity multiplier. For things already built, restart the server in multiplayer or reload the save in singleplayer.
[*] [b]Bringing container capacity back to normal[/b]: at the old multiplier, walk through every place with your containers and save, then set it to 1.
[*] [b]Every other option[/b]: applies from the next placement, and open windows follow within a few seconds.
[*] [b]Build cheat[/b]: with it on, regular tiles need no materials or tools, and like vanilla your character doesn't walk over and there is no distance limit.
[*] [b]Planting trees[/b]: always costs materials and doesn't work with build cheat on, so turn it off first.
[*] [b]Build cheat in multiplayer[/b]: only counts Build Cheat mode in Edit your Admin Powers.
[*] [b]Debug mode in singleplayer[/b]: already counts as build cheat. Items marked Recipe only count Build Cheat mode ticked in the debug menu's Cheats window with Save pressed.
[*] [b]Safehouse[/b]: with Minidoracat Safehouse installed, every square follows its safehouse permissions.
[/list]
[h3]Still charged with a material multiplier below 1[/h3]
[list]
[*] [b]Charged as if at 1[/b]: tiles with dismantle materials (most furniture, containers and fences), the extra Scrap Electronics for electrical things, curtains, light bulbs, grass, wildflowers, wall vines, trees and the wooden subfloor of floor tiles and carpets you can pick up.
[*] [b]Dirt, grass, gravel and sand floors[/b]: still use 1 use of a bag, not given back when dismantled.
[*] [b]Clay floors[/b]: still take a full bag, not given back when dismantled.
[*] [b]Doors other than garage doors[/b]: at least 2 Door Hinge + 1 Doorknob a piece, plus 2 Plank without dismantle materials.
[*] [b]Items marked Recipe[/b]: cost what vanilla asks and ignore the multiplier.
[/list]
=== ⚙️ Sandbox options: who can build what
Also on the Minidoracat Build Anything page. You can change them on the Sources, Tilesets, Kinds and Per item pages of the Manage panel too, see Admin panel.
[table]
[tr][th]Option[/th][th]Default[/th][th]Range[/th][th]What it does[/th][/tr]
[tr][td]Disabled sources (mod IDs)[/td][td]MinidoracatKnoxPassFor42;MinidoracatEconomyFor42;Machinery;Neat_Building;zodi_cisterns;LifestyleHobbies;TableSaw[/td][td]Mod IDs separated by semicolons[/td][td]Tiles from these mods can't be built. By default the Minidoracat family mods, mods whose tiles belong to their own build menus, and Lifestyle: Hobbies and TableSaw, which give functions by tile name, are off. The default only applies to new worlds, and existing worlds keep the setting in their save[/td][/tr]
[tr][td]Disabled tilesets[/td][td]Empty[/td][td]Tileset names separated by semicolons[/td][td]Tiles from these tilesets can't be built, for example walls_exterior_house_01[/td][/tr]
[tr][td]Admin-only kinds / Admin-only sources (mod IDs) / Admin-only tilesets[/td][td]Empty[/td][td]Kind IDs, mod IDs or tileset names separated by semicolons[/td][td]Only admins can build these; players still see them in the catalog with a lock. See Admin panel[/td][/tr]
[tr][td]Open tilesets[/td][td]Empty[/td][td]Tileset names separated by semicolons[/td][td]Everyone can build these even when Other tilesets is Admins only[/td][/tr]
[tr][td]Other tilesets[/td][td]Everyone[/td][td]Everyone / Admins only[/td][td]Who can build tilesets not listed in the two options above[/td][/tr]
[tr][td]Per-item settings[/td][td]Empty[/td][td]One entry per tile, separated by semicolons[/td][td]Who can build, skill and materials for single tiles, for example fixtures_railings_01_24|Woodwork:6|Base.Plank:3+Base.Nails:2; add -use after an item to charge uses (Base.Wire-use:3 = 3 uses of wire); easiest to edit on the admin panel's Per item page. A bad entry is skipped (only its materials if they just have unloaded items or wrong amounts; only its skill if the skill doesn't exist or the level is wrong but the entry says admin or off) and logged in the server's console.txt; up to 32,000 bytes[/td][/tr]
[/table]
=== ⚙️ Sandbox options: what can be built
The other page, Minidoracat Build Anything: what can be built, has 27 checkboxes, all on by default except Wells and Hand Pumps, Water, Basements and Trees. A kind that is off can't be seen or built by players, and things already built stay and can still be dismantled.
[table]
[tr][th]Option[/th][th]Covers[/th][/tr]
[tr][td]Floor[/td][td]Floors, including flat roof floors[/td][/tr]
[tr][td]Floor overlay[/td][td]Rugs, road markings, half-tile (triangle) floors and other overlays laid on a floor[/td][/tr]
[tr][td]Water[/td][td]Water dug into natural ground at ground level, off by default[/td][/tr]
[tr][td]Wall[/td][td]Walls, including corner walls that cover two sides. Corner posts are under Post[/td][/tr]
[tr][td]Fence[/td][td]Fences and railings you can climb over[/td][/tr]
[tr][td]Post[/td][td]Corner posts and fence posts[/td][/tr]
[tr][td]Wall overlay[/td][td]Decorative pieces laid over a wall[/td][/tr]
[tr][td]Door[/td][td]Doors. They go into a door frame; garage doors and double doors count here too (no frame needed)[/td][/tr]
[tr][td]Window[/td][td]Windows. They go into a window frame; windows that need no frame (drawn together with their frame, or full glass) go straight on a wall edge[/td][/tr]
[tr][td]Door frame[/td][td]Door frames[/td][/tr]
[tr][td]Window frame[/td][td]Window frames[/td][/tr]
[tr][td]Window fitting[/td][td]Blinds, shutters and other fittings hung on a window[/td][/tr]
[tr][td]Curtain[/td][td]Curtains hung on the indoor side of a window[/td][/tr]
[tr][td]Roof[/td][td]Roof pieces and eaves[/td][/tr]
[tr][td]Stairs[/td][td]Three-piece stairs[/td][/tr]
[tr][td]Ramps[/td][td]A 20-tile ramp that rises one level; people and vehicles can use it[/td][/tr]
[tr][td]Basements[/td][td]A level below ground, dug from an entrance opened at ground level, off by default[/td][/tr]
[tr][td]Furniture[/td][td]Furniture and objects that can be picked up[/td][/tr]
[tr][td]Container[/td][td]Containers you can store items in, such as cabinets, fridges and crates[/td][/tr]
[tr][td]Wells and Hand Pumps[/td][td]Wells and hand pumps with water that never runs out, off by default. Admins can make new ones finite[/td][/tr]
[tr][td]Solid object[/td][td]Objects that block the whole square and can't be picked up[/td][/tr]
[tr][td]Light[/td][td]Lights, light switches, street lights and lit signs[/td][/tr]
[tr][td]Wall-mounted[/td][td]Things hung on a wall, such as pictures, shelves and signs[/td][/tr]
[tr][td]Attached object[/td][td]Objects attached to the side of a wall or to a ceiling[/td][/tr]
[tr][td]Overlay[/td][td]Other overlay pieces[/td][/tr]
[tr][td]Plants[/td][td]Ornamental plants you can move, grass and wildflowers. Decoration only[/td][/tr]
[tr][td]Trees[/td][td]Real vanilla trees planted on outdoor ground-level grass or dirt, chopped with an axe, off by default[/td][/tr]
[/table]
=== ⚙️ For server admins: other mods' facilities
Some mods give a tile its function by name (an ATM or a propane refill station, for example), so building one with Build Anything would hand out that facility. Those facilities are meant to be obtained the way their mod intends, so they are kept out of the catalog.
[h3]Already left out[/h3]
[table]
[tr][th]Facility[/th][th]Mod[/th][th]When left out[/th][/tr]
[tr][td]Solar panels and battery banks[/td][td]PSR, Immersive Solar Arrays[/td][td]Always[/td][/tr]
[tr][td]Table saws[/td][td]TableSaw[/td][td]Off by default in new worlds[/td][/tr]
[tr][td]Propane refill stations, including 12 tiles of the vanilla industrial propane tank[/td][td]Arcadia Refillable Propane Tanks[/td][td]When that mod is installed[/td][/tr]
[tr][td]ATMs[/td][td]Minidoracat Economy[/td][td]When that mod is installed[/td][/tr]
[tr][td]Elevators[/td][td]Elevators[/td][td]When that mod is installed[/td][/tr]
[tr][td]Hydraulic presses[/td][td]Machinery[/td][td]When that mod is installed[/td][/tr]
[tr][td]Hobby facilities: easels, carving stations, invention workbenches, over a thousand paintings and the like[/td][td]Lifestyle: Hobbies[/td][td]Off by default in new worlds[/td][/tr]
[/table]
[list]
[*] [b]Lifestyle: Hobbies[/b]: building those tiles directly would skip hobby progress.
[*] [b]TableSaw[/b]: its own recipe needs a circular saw blade, a motor, metal sheets and Welding 5, while Build Anything only charges planks and nails estimated from the tile. Once it's on, you can set its materials on the Per item page.
[*] [b]Existing worlds[/b]: keep the setting in their save, and admins can turn it on or off on the Sources page of the Manage panel.
[/list]
These are not in the catalog either:
[list]
[*] [b]Tiles vanilla rewrites[/b]: for example feeding troughs and traps.
[*] [b]Build recipe facilities[/b]: listed as recipe items instead, see Build recipes.
[*] [b]Tiles that never run dry[/b]: except wells and hand pumps, and natural water, each a separate kind that is off by default. See Wells and hand pumps, and Water.
[*] [b]Others[/b]: unbreakable windows, stacked crate tiles (the game swaps them for another tile when a save loads), and the hidden floors and underground blocks the game uses internally.
[*] [b]Things that turn into a special item when picked up[/b]: tents, sleeping bags, radios, propane tanks and the like (cots and gurneys are the exception, listed under Furniture).
[/list]
[h3]When another mod on your server has such facilities[/h3]
[olist]
[*] [b]Find the tileset[/b]: select the facility in Build Anything, and the first line of the details reads Source: mod name (tileset).
[*] [b]Turn it off in game[/b]: with the facility selected, press Turn off this tileset or Turn off this source in the details, or turn it off on the Tilesets or Sources page of the Manage panel.
[*] [b]Or in the sandbox[/b]: add the tileset name to Disabled tilesets, or the mod ID to Disabled sources (mod IDs), several separated by semicolons.
[*] [b]Keep the defaults[/b]: when editing Disabled sources (mod IDs), keep the default mod IDs.
[/olist]
[list]
[*] [b]Only a few tiles[/b]: ask that mod's author to call the API in the next chapter.
[/list]
=== ⚙️ For mod authors
[h3]Show custom build recipe durability[/h3]
Register the exact, case-sensitive OnCreate name from the recipe script on the client. No hard dependency is needed. This example assumes a gate with a fixed maximum of 800:
[code]
local function gateHealth(recipe, player)
    return 800, false
end
Events.OnGameStart.Add(function()
    local r = MinidoracatBuilder and MinidoracatBuilder.Recipes
    if r and type(r.addHealth) == "function" then
        r.addHealth("MyMod.Gate.onCreate", gateHealth)
    end
end)
[/code]
The callback receives the CraftRecipe and the player viewing it. Return [b]hp, false[/b] with a positive integer for hp. Return [b]nil, true[/b] for an indestructible object or [b]nil[/b] if unknown. Read only: do not change objects or use materials. Errors and invalid results hide the line. Builder queries each viewer separately and refreshes open details on registration. Actual construction is unchanged.
Registration returns true for a new name or the same name and function again. Invalid arguments, built-in names and names taken by another function return false without replacing anything.

[h3]Exclude special tiles[/h3]
If your mod gives tiles a function by name and you don't want players building them with Build Anything, take them out of the catalog:
[code]
Events.OnGameBoot.Add(function()
    if MinidoracatBuilder and MinidoracatBuilder.Rules and MinidoracatBuilder.Rules.addLuaSprites then
        MinidoracatBuilder.Rules.addLuaSprites({ "mymod_tiles_01_0", "mymod_tiles_01_1" })
    end
end)
[/code]
[list]
[*] [b]Argument[/b]: an array of full tile names (tileset_number), listed one by one.
[*] [b]Items with several facings[/b]: list the tile for every facing. If you list only some, the item stays in the catalog and just can't be turned to the listed facings.
[*] [b]Put it in shared[/b]: the client catalog and the server's build check both read this list, so both sides must call it.
[*] [b]When to call it[/b]: Build Anything catalogs tiles when the game starts, and OnGameBoot fires before that.
[*] [b]Dedicated servers[/b]: OnGameBoot fires there too.
[*] [b]Without Build Anything[/b]: the check above skips the call.
[*] [b]A whole tileset[/b]: server admins can also turn it off in the Manage panel or the sandbox option Disabled tilesets.
[/list]
=== ⚠️ Known limitations
[h3]Lights and power[/h3]
[list]
[*] [b]Your own houses are off the grid[/b]: as in vanilla, lights need a generator.
[*] [b]Vanilla lights that can't be moved[/b]: can't be switched where there is no room (for example your own houses in multiplayer), as in vanilla. Lights built with Build Anything aren't affected.
[/list]
[h3]Building and dismantling[/h3]
[list]
[*] [b]Split screen[/b]: only the first player can open Build Anything, and the keys and quick pick bar are only for them too.
[*] [b]Some furniture can't rotate[/b]: when the game doesn't link the facings into one object (the vanilla office desk, for example), each tile is its own item with one facing. Pick the item with the facing you want.
[*] [b]Garage door prices[/b]: the catalog and details price the shortest, 2 tiles. The box by the cursor shows the price for your width.
[*] [b]Key hints[/b]: the box by the mouse doesn't show combinations with Shift or Ctrl, but the key bindings page does.
[*] [b]Full-height windows[/b]: can't take curtains.
[*] [b]Undo last build[/b]: only remembers the last batch you placed yourself in this session, and forgets it when you restart the game.
[*] [b]Vanilla Disassemble on a container that can't be moved[/b]: loses what is inside, the same for vanilla-built ones. Empty it first, or use Build Anything > Dismantle.
[*] [b]Multi-tile containers moved as one item[/b]: a few of them (mostly other mods' tiles) are back to vanilla capacity, without the multiplier, after being picked up and moved the vanilla way.
[*] [b]Moved lights and a few blocking pieces of furniture[/b]: with Zombies can't break builds on, lights and a few wall-mounted or tabletop pieces that block movement can be broken by zombies after being picked up and moved the vanilla way.
[/list]
[h3]After a server crash[/h3]
[list]
[*] [b]Something is still there but Build Anything can't dismantle it[/b]: this can only happen to things built after the last save, when the map was saved but the build records weren't.
[*] [b]Ramps[/b]: not even a sledgehammer can remove the ground-level pieces. Back up the save as it is now, then ask the server owner whether there's a complete backup from before the crash.
[*] [b]Immovable lights, fireplaces and immovable stoves[/b]: smash them with a sledgehammer.
[*] [b]Floor and wall overlays[/b]: go away when that square's floor or that wall is removed.
[/list]
[h3]Blueprints[/h3]
[list]
[*] [b]Deleted blueprints leave tiny files[/b]: deleting or renaming leaves a marker file of about 20 bytes and its .cfg backup in the blueprint folder, and the library doesn't list them.
[*] [b]Don't delete marker files yourself[/b]: a blueprint with the same name saved by an older game version would come back. Delete blueprints in the library instead.
[*] [b]The server's address changed[/b]: place the blueprint on the ground again from the library. Blueprint files aren't affected.
[*] [b]The Roof Helper pauses the game briefly[/b]: the first time you pick a given roof or gable wall set, once per set.
[*] [b]Adding a roof or pressing Fill Ceiling while a blueprint is still following the mouse[/b]: you're told the blueprint isn't open and nothing was added, and the blueprint in hand is cancelled. Put the blueprint down first.
[/list]
[h3]Roofs above you[/h3]
[list]
[*] [b]Not drawn[/b]: large flat-topped buildings roofed with ordinary floor tiles (schools, for example), anything farther than 20 tiles, and anything past 400 pieces.
[*] [b]Roofs from other mods[/b]: only sloped pieces are recognized, so flat roofs and gable boards may not be drawn.
[*] [b]While you move[/b]: only the buildings the game is hiding right now are drawn, catching up within about half a second.
[*] [b]With Real roofs[/b]: some eaves or roof edges are drawn dim or black, which See-through doesn't do. If the game feels slower, switch back to See-through too.
[/list]
=== ⚠️ Known limitations: basements
[list]
[*] [b]Freshly dug basement tiles[/b]: if you keep dragging without stopping, newly dug tiles can take up to about 1 minute to count as indoors.
[*] [b]Rooms after filling in multiplayer[/b]: other players nearby see basement rooms update about 10 seconds after filling stops (at most about 1 minute), and until then lights may reach tiles just filled in.
[*] [b]Hitches while digging and filling[/b]: a short hitch (under 0.2 s) when you pause for over 10 seconds after filling in multiplayer, or about once a minute while digging or filling without a break.
[*] [b]A dig that half failed[/b]: a notice says part of this dig wasn't finished, and the materials are still used. Digging another tile next to it fills in the dirt walls around there, and for anything else tell an admin when it happened.
[*] [b]Basement digging unavailable[/b]: it turns itself off when another mod uses the same tile file number, and basements already dug still count as indoors. Admins can check the digging is off line in console.txt.
[*] [b]Multiplayer: wall switches in basements[/b]: a wired switch you just put up on a corner tile goes back to off after that area unloads and reloads, so press it once. It stops happening after a server restart.
[*] [b]Multiplayer: wall switches placed in a basement by other mods[/b]: remember their state once that room's light has been switched once.
[*] [b]Two circuits' wall switches in one room[/b]: when a room has two or more wall switches wired to different circuits, after pressing one the other may need two presses to switch.
[*] [b]Together with Basement Building[/b]: its switches may affect lights in basements dug with this tool before it was installed.
[*] [b]Basement console messages[/b]: invalid room metaID and invalid building metaID appearing in pairs where there are basements when loading, and duplicate BuildingDef.metaID ERROR after expanding a basement, are expected. The basements still count as indoors.
[*] [b]Vanilla actions underground[/b]: moving the vanilla Dig Graves cursor past the dirt walls, or moving multi-tile furniture past a wall underground, prints vanilla errors in the console without affecting the game.
[*] [b]Areas outside the map[/b]: digging basements inside mods that open areas outside the map, such as RV interiors, hasn't been tested.
[*] [b]Safehouses[/b]: if the server turns on SafehouseAllowNonResidential (off by default), a basement can be claimed as a safehouse. A vanilla safehouse covers the building plus 2 tiles around it on every level, so it also covers the ground right above the basement.
[/list]
=== ⚠️ Before removing this mod
You can add the mod mid-save. What you built stays after you remove it, but a few things change. If you only want to stop players from digging basements, turn off Basements in the sandbox options instead of removing the mod.
[h3]Before removal, in this order[/h3]
[olist]
[*] [b]Back up first[/b]: shut the server down (in singleplayer, go back to the main menu) and back up the whole save. Then go back in for the steps below.
[*] [b]You raised container capacity and want it back to normal[/b]: leave Container capacity multiplier as it is for now. At that multiplier, walk through every place with your containers and save.
[*] [b]Turn capacity and zombie-proofing back[/b]: to make what you built vanilla again, set Container capacity multiplier to 1 and switch off Zombies can't break builds and Zombies can't break doors. Keep this mod on, restart the server (reload the save in singleplayer), walk through every place you built again and save. This can't be changed after removal.
[*] [b]Dismantle finite-water wells[/b]: wells and hand pumps built while Finite water in new wells was on turn invisible while the mod is removed but still block the square. If you won't add it back, dismantle the ones you don't need with Build Anything > Dismantle first.
[*] [b]Remove ramps you don't want[/b]: dismantle them with Build Anything > Dismantle. After removal, not even a sledgehammer can remove the ground-level pieces.
[*] [b]Remove ground floors you don't want[/b]: dismantle them with Build Anything > Dismantle, since after removal neither vanilla Disassemble nor a sledgehammer can remove them.
[*] [b]Remove lights, fireplaces and stoves you don't want[/b]: fireplaces, immovable lights and immovable stoves built with Build Anything can only be smashed with a sledgehammer after removal, for no materials.
[*] [b]Remove floor overlays and wall overlays you don't want[/b]: road markings, cracks, and baseboards or graffiti stuck to walls, built with Build Anything, can't be removed after removal.
[*] [b]Replace the dirt walls of basements[/b]: after removal, basements count as outdoors and are no longer rooms, and the dirt walls are still drawn but no longer block movement. Replace the outer ones with regular walls using Build Anything first, and those edges still block after removal.
[*] [b]Removing only Build Anything[/b]: keep the mods that your door and curtain tiles come from.
[*] [b]Removing a tile pack too[/b]: while both mods are still on, take down the doors and curtains made with its tiles first, or later changes in that area may not be saved.
[*] [b]Switch lights off[/b]: turn off the lights you want off. After removal in multiplayer, switches and immovable lights built with Build Anything inside houses you built yourself don't respond.
[*] [b]Street lights in singleplayer[/b]: switch off street lights and signs that are lit at night before you save, or after removal their heads keep looking lit (without giving light).
[*] [b]Last step, multiplayer server[/b]: shut the server down, remove MinidoracatBuilderFor42 from Mods= and this mod's Workshop ID from WorkshopItems= in the server settings, then start it again.
[*] [b]Last step, singleplayer[/b]: save and go back to the main menu, remove this mod from that save's mod list, then load it.
[/olist]
[h3]What you built, after removal[/h3]
[list]
[*] [b]Walls, fences and stairs[/b]: walls still block, fences can be climbed over as in vanilla, and stairs can be climbed.
[*] [b]Zombies[/b]: can still break walls and fences. What had become zombie-proof before removal stays that way.
[*] [b]Doors, windows and curtains[/b]: open and close as in vanilla.
[*] [b]Containers[/b]: the items inside are still there, and the capacity stays as it was before removal.
[*] [b]Movable lights[/b]: switch them on and off directly, or pick them up as in vanilla.
[*] [b]Loading[/b]: the save loads as usual, as long as the mods your tiles come from are still there.
[*] [b]Basements[/b]: the dug area, the entrance stairs and the opening above them stay, and this mod's basement record files (gos_MinidoracatBuilderBasements_*.bin) stay in the save folder.
[/list]
[h3]Switches and lights[/h3]
[list]
[*] [b]Your own house, singleplayer[/b]: a switch built with Build Anything works the vanilla way and switches all lights in its room together, movable ones included.
[*] [b]Your own house, multiplayer[/b]: switches and immovable lights built with Build Anything don't respond, and lights stay as they were when the game was saved.
[*] [b]Houses from the map, singleplayer and multiplayer alike[/b]: a switch built with Build Anything switches together with the room's own switch, the vanilla way, but the lights wired to it don't follow. Immovable lights built with Build Anything can be switched directly.
[/list]
[h3]Removing things after removal[/h3]
[list]
[*] [b]Walls[/b]: vanilla Disassemble or a sledgehammer.
[*] [b]Immovable lights, fireplaces and immovable stoves[/b]: only by smashing with a sledgehammer.
[*] [b]Ground floors[/b]: can't be removed.
[*] [b]Ground-level ramp pieces[/b]: not even a sledgehammer removes them.
[*] [b]Floor overlays[/b]: can't be removed, but they go away when that square's floor is replaced.
[*] [b]Wall overlays[/b]: can't be removed, but they go away when the wall is dismantled or smashed.
[/list]
[h3]Adding the mod back[/h3]
[list]
[*] [b]Restored[/b]: wiring and Build Anything > Dismantle work again.
[*] [b]Lights picked up while it was removed[/b]: are no longer wired.
[*] [b]Basements[/b]: they all count as indoors again, the outer dirt walls block again, and you can keep digging.
[*] [b]Finite-water wells and hand pumps[/b]: show up again with their water. If another mod has taken tile file number 5887, they only come back after that is fixed and the save is loaded again.
[/list]
=== ❓ FAQ: tiles and placing
[h3]A tile looks wrong (black holes, see-through, a missing side). Who fixes it?[/h3]
[list]
[*] [b]Vanilla tiles[/b]: tell us which tile and where. If we can fix or work around it on the Build Anything side, we will.
[*] [b]Other mods' tiles[/b]: if it also goes wrong when you place it the original way, please report it to that mod's author. Build Anything doesn't modify other people's tiles.
[*] [b]It only goes wrong when placed with Build Anything, or you can't tell which side it is[/b]: please report it. Include the tile name, the source mod, single or multiplayer, and screenshots of both placements from the same angle.
[/list]
[h3]Why can't R rotate to all four directions?[/h3]
[list]
[*] The Rotate Building key (R by default, rebindable) only cycles through the facings the object already has art for. Many furniture pieces and wall hangings were only drawn facing one or two ways, and stairs only come in west-going and north-going sets.
[*] Some things are listed as a separate item for each facing, so pick the item with the facing you want.
[*] If vanilla moving can turn it to a side that Build Anything can't, please report it with the tile name and screenshots of both placements.
[/list]
[h3]I can't find what I want to build[/h3]
[list]
[*] Set the source back to All sources, the tab to All, and untick Only what I can build.
[*] Use the eyedropper to click it in the world, or right-click the ground and choose Build Anything > Pick tile. Tiles you can't build tell you why.
[*] Tents, sleeping bags, metal drums, ore veins and the like are never in the catalog, see For server admins: other mods' facilities. Rain collectors and other things from the vanilla build menu are the items marked Recipe.
[/list]
[h3]All sources is slow[/h3]
[list]
[*] With many tile packs installed the list gets very long, and the open window gets slower.
[*] Pick the source you're using in the source menu (Vanilla or one mod), or narrow the list with the tabs, kinds or search.
[/list]
[h3]An item is dimmed. Can I still build it?[/h3]
[list]
[*] Not if it has a lock: the server owner turned it off or you aren't allowed to build it, and more materials won't help.
[*] Without a lock, you're missing materials or tools, and Materials (have / need) in the details shows how many. When dragging a row, only the tiles you can afford are built.
[*] When the server turns on Require vanilla skill levels, a skill that's too low dims it too, and you can build it once you reach the level in the details.
[/list]
[h3]Where is Find frames?[/h3]
[list]
[*] Select a sliding glass door or full-height window that needs a separate frame. The details have Find frames (icon only in a narrow window), and pressing it lists only the frames it fits.
[*] Place the frame on that edge first, then come back for the door or window. See Rules for each kind: doors, windows and curtains.
[*] No button? Check whether the window comes with its own wall, since that kind needs no frame. If it doesn't, ask the server owner whether Wall overlay, Door frame and the frames' tilesets are open to you.
[/list]
[h3]Where is the Roof helper, and why is it disabled?[/h3]
[list]
[*] Select a sloped roof piece in Build Anything and press Roof helper in the details (icon only in a narrow window). See Blueprints: Roof Helper.
[*] Sets that can't form a whole roof (the military tent, for example) can't use it, and the details say you can place them piece by piece.
[/list]
[h3]Why do stairs only go up from the level I'm on?[/h3]
[list]
[*] Unlike walls and floors, PgUp/PgDn don't switch the level of stairs. To build stairs from Level 2 to Level 3, go up to Level 2 first.
[*] Check the cursor before placing: it says "Climbs from Level 1 to Level 2".
[/list]
[h3]My walls and roof are up. Why isn't it indoors?[/h3]
[list]
[*] For a room to count as indoors (temperature), the level above also needs a floor. Sloped roofs from the Roof Helper add it for you.
[*] Right-click inside the room and choose Build Anything > Does this count as indoors? to see which tiles are missing, then press Fill Ceiling to add them to the blueprint. See Does this count as indoors?
[*] If a house from an older version has all its walls and ceiling but still isn't indoors, update, load the game and go back to it. It's checked again automatically, with no need to rebuild. If a wall or ceiling tile really is missing, you still need to add it.
[/list]
=== ❓ FAQ: other questions
[h3]My fireplace can't be lit[/h3]
[list]
[*] Fireplaces built with this mod in 0.6.1 or earlier can't be lit. Dismantle them with Build Anything > Dismantle and build them again, and then you can add fuel and light them.
[/list]
[h3]Why doesn't my light turn on?[/h3]
[list]
[*] It needs power, and your own houses are off the grid, so hook up a generator.
[*] Street lights and some signs only light up at night, and their details say so.
[*] If it is wired to a switch, check whether the switch is off. Right-click the light and choose Build Anything > Circuit to see how many switches control it.
[/list]
[h3]Why didn't my switch wire the lights?[/h3]
[list]
[*] Automatic wiring only works in closed rooms of at most 400 squares, within the circuit limits and permissions.
[*] With several groups of switches in a room, lights placed later aren't wired automatically.
[*] If it doesn't wire, right-click the switch and choose Build Anything > Wiring... to wire it by hand.
[/list]
[h3]Why do I get little or no XP?[/h3]
[list]
[*] The higher your skill, the better your chance of getting the materials back when dismantling, so building gives less XP.
[*] Things that always come back in full give no XP.
[*] Dirt, grass, gravel, sand and clay floors, and materials you didn't actually pay, give no XP.
[/list]
[h3]Can I dismantle things built in vanilla or other ways?[/h3]
[list]
[*] Yes, with Dismantle an area: box them, then tick Vanilla disassemble or Sledgehammer in the confirmation panel.
[*] The single right-click Build Anything > Dismantle only removes what Build Anything built.
[/list]
[h3]How do I give a house I built to a friend?[/h3]
[list]
[*] Press Capture a building in the library and save it as a blueprint, then press Share and send the share code.
[*] Your friend copies it, presses Import in their library, then Paste from clipboard and Check, then saves it to the library or places it straight away.
[*] If the share code is too long, send the blueprint file instead (it contains the saved coordinates), see Blueprints: library, sharing and import.
[/list]
[h3]Why did building from a blueprint stop?[/h3]
[list]
[*] The notice says why. A chasing zombie, walking away or building something yourself pauses it. Deal with that and press Resume.
[*] Getting in a vehicle, sleeping, or the blueprint being put away or replaced stops it, so press Build from blueprint again.
[*] Pieces you can't walk to are skipped, and the summary says how many. Clear a way there, then press Build from blueprint again.
[*] Pieces missing materials or tools are skipped. Bring the tools yourself. For materials, gather them or right-click a crate to pick it as a supply box, then press Build from blueprint.
[/list]
[h3]Can I add it to an existing save?[/h3]
[list]
[*] Yes, install it and it works in your existing save.
[/list]
[h3]What should I do before removing this mod?[/h3]
[list]
[*] Back up the whole save first, then follow Before removing this mod in order. It covers what to dismantle, which lights to switch off and what changes afterwards.
[/list]
=== 💬 Reporting issues
[list]
[*] [b][url=https://github.com/Minidoracat/MinidoracatBuilderFor42/issues]GitHub Issues[/url][/b]
[*] [b][url=https://discord.gg/Gur2V67]Discord[/url][/b]: please include
[list]
[*] Game mode (singleplayer / multiplayer)
[*] What happened and the steps to reproduce it
[*] Error messages (if any)
[*] console.txt, when a notice asks for it
[/list]
[*] [b]Translations[/b]: please report translation issues.
[/list]
