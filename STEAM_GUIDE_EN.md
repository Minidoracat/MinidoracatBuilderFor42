<!-- 指南網址：https://steamcommunity.com/sharedfiles/filedetails/?id=3830047545 -->
<!-- Steam guide source (English). The full description lives in this guide; the Workshop page only has a summary. Format and sync: pz-family-docs/release.md "完整說明：Steam 指南" -->
<!-- 標題：📖 Minidoracat Build Anything Mod Guide: Build Window, Blueprints, Materials, Wiring and Dismantling -->
<!-- 摘要：A picture guide to Minidoracat Build Anything: searching, tabs, sub-kinds, sources and favorites in the build window, the eyedropper and picking a tile with a right-click, full sets, build recipes from vanilla and other mods, placing, dragging rows and batches, turning to all four edges of a tile, the quick pick bar and placing keys, the rules for walls, posts, doors and windows, garage and double doors, curtains, stairs, ramps, roofs, basements (including filling them back in), furniture, lights and containers, materials, tools and XP, the hardcore options (skill levels and vanilla recipe materials), switches and wiring, dismantling, blueprints (planning, the Roof Helper, placing, the blueprint panel, building from a blueprint with supply boxes, the library, share codes and import, capturing a building) and gamepad controls, plus the admin panel, the sandbox options, how to turn off other mods' facilities, the API for mod authors, known limitations and what to do before removing the mod. -->
<!-- Screenshots: docs/screenshots/steam/en/ -->
=== 🚀 Quick start
[b]中文版：[/b] [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3830047491]Minidoracat Build Anything MOD 完整說明[/url]
https://steamcommunity.com/sharedfiles/filedetails/?id=3830045886
Build with any loaded tile, including other mods' tile packs; you pay for what you build with materials. Recipes from the vanilla build menu (rain collectors, forges and the like) are listed too and built with the vanilla recipe.
{{img:01-overview-en.jpg}}
[olist]
[*] [b]Open the window[/b]: click the Build Anything button on the family toolbar (a hammer and a handsaw).
[*] [b]Find something[/b]: search by name, narrow it down with the tabs, kinds, tilesets and sources, or use the eyedropper left of the search bar to click something in the world.
[*] [b]Check the details[/b]: select an item, and the right side lists materials, tools, XP and how it is removed.
[*] [b]Place it[/b]: press Build or double-click the item, then click the ground.
[*] [b]Drag a row[/b]: hold the left button and drag to build a row of walls, posts, floors, fences or roofs.
[*] [b]Pay for it[/b]: keep the materials in your bags, on the ground next to you or in containers right around you, and your character walks over and builds.
[*] [b]Build a whole house from a blueprint[/b]: press Plan in the window to draw a blueprint on the ground first, then press Build from blueprint and your character builds it piece by piece, see Blueprints: planning.
[/olist]
[h3]Requirements[/h3]
[list]
[*] [b]Required[/b]: [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3789836701]Minidoracat UI Library[/url]
[*] [b]Optional[/b]: [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3819478078]Minidoracat Safehouse[/url], whose safehouse permissions decide where you can build.
[*] [b]Optional[/b]: [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3827762894]Minidoracat Quests & Achievements[/url] (a version that supports this): each thing you pay materials for counts as 1 build. Build cheat, builds that took no materials, and in-place replacements do not count.
[/list]
[h3]Where it works[/h3]
[list]
[*] [b]Singleplayer and multiplayer[/b]: in multiplayer the server must enable this mod.
[*] [b]The server decides[/b]: what can be built and what it costs are checked by the server.
[*] [b]Split screen[/b]: only the first player can open Build Anything.
[*] [b]Adding mid-save[/b]: fine.
[*] [b]Removing mid-save[/b]: everything you built stays, but a few things change, so read Before removing this mod first.
[/list]
[h3]Other ways to open the window[/h3]
[list]
[*] [b]Hotkey[/b]: none by default, so set Open or close the build window under Minidoracat Build Anything in OPTIONS > KEY BINDINGS.
[*] [b]Placing keys[/b]: the eyedropper, toggle same-tile placing, toggle on surface, next recent item and undo last build are on the same page, see Quick pick bar and placing keys.
[*] [b]Hide the toolbar button[/b]: untick Show toolbar button in OPTIONS > MODS > Build Anything, then use the hotkey.
[*] [b]Window opacity[/b]: Window opacity (30–100) in OPTIONS > MODS > Build Anything is a slider from 30% to 100% in steps of 5%, 100% by default. Only the background of the Build Anything window fades; text and icons stay the same, and a change applies right away while the window is open. The Build Anything window has the same Opacity slider at the top; changing either one changes both.
[*] [b]Show roofs on your level while building[/b]: off by default in OPTIONS > MODS > Build Anything. Tick it and, while you hold a Build Anything cursor, eaves and porch roofs on your level stay solid instead of fading out; they fade again when you put the cursor away. Only your own level counts; for the floors above, see Roofs above you below. It changes only your own screen.
[*] [b]Always show roofs on your level[/b]: off by default on the same page. Tick it and eaves and porch roofs on your level stay solid whether or not you hold a Build Anything tool, and while holding one too. You can bind Toggle: always show roofs on your level under Options, Key Bindings, "Minidoracat Build Anything" (no key by default). While you sleep and in split-screen they fade as usual; it changes only your own screen.
[*] [b]Roofs above you[/b]: Hidden, See-through or Real roofs on the same page, See-through by default. Inside a building, in a basement or under a player-built structure, the game hides the floors above you. See-through draws their roofs as a faint outline so you can see the building's shape; only roofs are drawn, not the walls and floors upstairs. Real roofs draws them the normal way, solid and lit like the rest of the world: whatever is under them, such as zombies, gets covered, only the few roof squares in front of you stay see-through so you can still see yourself, and antennas and satellite dishes on the roof show up too. Real roofs switches to See-through by itself in a basement, under a structure that isn't enclosed as a room yet, or while you hold another tool's cursor (moving furniture, for example), and draws at most 7 floors up. It works only when one of the two roof options above is on, and follows its timing; both darken at night. Limits are under Known limitations.
[*] [b]Roof display button[/b]: Roof display at the top of the Build Anything window and the roof helper opens a small window with the three roof options above, so you don't have to go back to the options page. It's the same setting as the options page and saves right away. While the small window is open, that button shows no tooltip, so nothing covers the window. In split-screen, Always show roofs on your level has no effect.
[*] [b]First time[/b]: after you enter the game the tiles are cataloged and the window shows Cataloging tiles N%, but you can already search what is done so far.
[*] [b]Sort the tile catalog on first use[/b]: off by default in OPTIONS > MODS > Build Anything. Tick it and nothing is sorted when you enter the game; sorting starts the first time you open the build window (or pick up a build cursor, open the roof helper, the blueprint tile picker or the admin panel), taking a few seconds during which the game may feel less smooth. If you never use Build Anything in a session, nothing is sorted; this does not shorten the loading screen, and takes effect the next time you enter the game.
[/list]
=== 🧰 The build window
{{img:02-search-en.jpg}}
[h3]Finding things[/h3]
[list]
[*] [b]Short screens[/b]: use the drop-down instead of the tabs. Open Filters & view for source, material, buildable items only, tiles per row and opacity. Choose Back to list when done.
[*] [b]Details[/b]: in a narrow window, select an item and press Details to scroll through all warnings, requirements and the preview. Back to list or Esc returns to the same tile without clearing your search.
[*] [b]Search[/b]: by name, tileset, source mod, full tile name, or the name of a kind or sub-kind (Fence, Street Lights, Graffiti, for example), which lists that whole group. Vanilla tileset names are translated, and both the translated and the English names work.
[*] [b]Full tile names[/b]: search a full name (blends_street_01_101, for example), and if it is in the list, that item is selected.
[*] [b]Tabs and kinds during a full-name search[/b]: when a full name is found, the tab, kind and source all show All; clear the search or type something else and they go back to what you had.
[*] [b]Leaving a full-name search[/b]: switching to another tab, kind, tileset or source clears the full name from the search bar and lists by the new choice.
[*] [b]Other looks of a tile[/b]: an open door, a smashed window, a closed curtain, one square of a multi-square object and the like select the item they belong to.
[*] [b]Tiles you can't build[/b]: searching a full name tells you why, for example which build recipe it belongs to or which kind the admin turned off.
[*] [b]Tabs[/b]: All, Floors, Walls, Doors & windows, Roofs, Stairs & ramps, Furniture, Lights, Decor.
[*] [b]Left side[/b]: Mine (Favorites, Recently used), Kinds, Build recipes and Tilesets, with item counts in parentheses. With the newer Minidoracat UI Library, hover over a cut-off name to see it in full.
[*] [b]Sub-kinds[/b]: picking the Wall, Floor, Door, Window, Roof, Door frame, Window frame, Wall overlay, Fence, Post, Light, Furniture, Container, Plants, Floor overlay, Wall-mounted, Attached object or Solid object kind splits it one level further, again with item counts. Wall: Wooden Walls, House Exterior Walls, Interior Walls, Commerce and Industry, Gable Walls, Other. Floor: Indoor Floors, Outdoor Ground, Flat Roofs, Other. Door: Standard Doors, Gates, Commerce and Industry, Other. Window: Wood-Frame Windows, White-Frame Windows, Metal-Frame Windows, Church Windows, Commerce and Industry, Other. Roof: 30-Degree, 45-Degree, Low Pitch, Other. Door frame, Window frame and Wall overlay: the same as Wall, leaving out groups with no items. Fence: Wooden Fences, Metal and Wire, Low Walls, Railings, Barricades, Damaged and Burnt, Other. Post: Fence Posts, then the same as Wall. Light: Light Switches, Lamps, Street Lights, Signs. Furniture: Wall Art and Posters, Rugs, Tables, Beds and Seating, Tabletop Items, Other. Container: by name (for example Cupboard, Shelves, Fridge), one row for each of the 8 largest groups and Other for the rest. Plants: Ornamental Plants, Grass and Wildflowers. Floor overlay: Curbs and Edging (curb stones and the edge strips where two ground types meet), Road Markings, Cracks and Grime, Debris and Junk, Other. Wall-mounted: Wall Trim, Damage and Grime, Graffiti and Posters, Vines, Commerce and Industry, Other. Attached object: Roof and Wall, Doors and Windows, Commerce and Industry, Signs, Other. Solid object: Industrial Equipment, Landscaping, Street Clutter, Counters and Parts, Commerce and Industry, Other.
[*] [b]Finding light switches[/b]: Lights tab, pick Light on the left, then Light Switches; or just search "switch". The 8 vanilla switches are named by the wall they sit on and which end (for example "N wall, east").
[*] [b]Only what I can build[/b]: lists only items you have the materials and tools for, counting your inventory, bags and items on the ground next to you.
[*] [b]Material[/b]: pick planks, metal, brick and stone, glass or logs to list only items whose cost includes that material; Other is everything that uses none of them, such as cloth or electronics. It doesn't look at what you carry, and it works together with Only what I can build. Hardware such as nails and screws doesn't count.
[*] [b]One item per object[/b]: the facings of one object are one item.
[*] [b]Different objects with the same name[/b]: each is listed separately.
[*] [b]Same name, one tile per facing[/b]: tiles in one tileset with the same name and exactly one tile per facing (some mods' photocopiers, for example) are listed separately, and you can rotate between them while placing.
[*] [b]Order[/b]: items from the same tileset are sorted by number.
[*] [b]Nothing found[/b]: an empty list tells you why, for example try a shorter word, or switch to All sources and the All tab.
[*] [b]Kinds the admin turned off[/b]: you can't see or build them, the status line says the admin turned off N kinds, and a tab whose kinds are all off can't be selected (with the newer Minidoracat UI Library, hovering over it tells you why). Wells and Hand Pumps, Water and Basements are off by default and are not counted in N.
[*] [b]When the admin changes settings[/b]: an open window follows within a few seconds, so there is no need to reopen it.
[/list]
[h3]Eyedropper and Pick tile[/h3]
{{img:15-pick-en.jpg}}
[list]
[*] [b]Eyedropper[/b]: press the eyedropper button left of the search bar (Pick from the world), the window hides, and clicking something in the world selects it.
[*] [b]Tall things[/b]: click the image of a wall or a light to pick the square it stands on, with no need to find the ground at its foot.
[*] [b]Several images on one square[/b]: a list pops up to choose from.
[*] [b]Cancel the eyedropper[/b]: right-click, and the window comes back.
[*] [b]Pick tile with a right-click[/b]: right-click the ground and choose Build Anything > Pick tile.
[*] [b]What it lists[/b]: every image on that square, including overlays on the floor and on walls; ones you can build show readable names such as "kind: name", hover one to see its full tile name.
[*] [b]Pick one[/b]: Build Anything opens with that item selected.
[*] [b]Tiles you can't build[/b]: shown in red by tile name with "(can't build)" after it, and hovering one tells you why.
[*] [b]Gamepad[/b]: there is no eyedropper button, so use Pick tile from the right-click menu as before.
[/list]
[h3]Sources[/h3]
{{img:13-mods-en.jpg}}
[list]
[*] [b]Source menu[/b]: All sources, Vanilla, and every mod with tiles.
[*] [b]After picking a source[/b]: the kind counts and tilesets on the left only count that source.
[*] [b]Sources the admin turned off[/b]: not in the menu, and hovering the source menu shows which ones are off.
[/list]
=== 🧰 The build window: grid, details and full sets
[h3]The grid[/h3]
[list]
[*] [b]Tiles per row[/b]: the Per row slider under the search bar sets 2 to 10, saved on your computer.
[*] [b]Window size[/b]: on a screen 1920 wide (1080p) or more it opens in the wide layout by default; widen the window and the cells widen with it.
[*] [b]Names[/b]: up to two lines, showing the tileset and number.
[*] [b]Double-click[/b]: double-clicking an item starts placing it, the same as selecting it and pressing Build; a single click only selects it and shows the details.
[*] [b]Items you can't afford[/b]: the name is dimmed with a warning in the top right, and you can still select and build them.
[*] [b]Items your skill is too low for[/b]: when the server turns on Require vanilla skill levels, they are dimmed with a warning too, and you can build them once you reach that level.
[*] [b]Status bar legend[/b]: the status bar explains ⚠ (missing materials or skill, preview still works) and the lock (admins only or turned off) when it fits.
[*] [b]Favorites[/b]: select an item and press Add to favorites, saved on your computer and kept across servers.
[*] [b]Recently used[/b]: items you pressed Build on are listed under Recently used, up to 30, saved on your computer and kept after you restart the game.
[/list]
[h3]Blueprints, Remove area, Plan, Undo last build[/h3]
[list]
[*] [b]Blueprints[/b]: opens the blueprint panel when a blueprint is on the ground, or the blueprint library when there is none; see Blueprints: placing and the blueprint panel, and Blueprints: library, sharing and import.
[*] [b]Remove area[/b]: the same as right-click Build Anything > Dismantle an area..., see Dismantling. Hidden when you use a gamepad.
[*] [b]Plan[/b]: while on, what you place is only added to the blueprint and not built; press again to stop planning. See Blueprints: planning. The button stays lit while planning.
[*] [b]Undo last build[/b]: takes down the last batch you placed, see Quick pick bar and placing keys. Greyed out when there is nothing to take down.
[*] [b]FAQ, Manage[/b]: always at the right end of this row; Manage is for admins only.
[*] [b]Narrow window[/b]: when the row doesn't fit, the whole row becomes icons (FAQ shows "?"), and hovering tells you which is which.
[/list]
[h3]Details[/h3]
{{img:03-detail-en.jpg}}
[list]
[*] [b]Before you pick anything[/b]: the details show Getting started in four steps: search by name, or pick a kind, then a tile; its materials and tools are listed there, press Build; click the ground to place it, or hold and drag to place a row (with a gamepad: move the cursor with the D-pad, A places, LB/RB turn, B cancels); for a whole building, press Plan to draw a blueprint first, then Build from blueprint. Not shown in a narrow window.
[*] [b]FAQ[/b]: opens a small window with four short answers; Open the full guide opens this guide in Steam, or copies its link to your clipboard when the Steam overlay can't open.
[*] [b]Missing first[/b]: the first line under the name says "Still missing: N. You can preview it anyway." or "Skill too low. You can preview it anyway."; then materials, tools and skill, the big picture, and below it the source, tile name, footprint, durability and capacity.
[*] [b]Buttons below[/b]: only the ones the item can use; walls, for example, have no Same tile or On surface.
[*] [b]Source[/b]: Source: mod name (tileset), and a long tileset name wraps instead of being cut off.
[*] [b]Tile name[/b]: Tile: shows the full tile name, ready to copy when you report a problem or search.
[*] [b]Footprint[/b]: how many squares it covers and how many facings it has.
[*] [b]Durability[/b]: walls, fences, furniture, doors, windows and recipes show durability and any server protection from zombies. Floors, door frames and roofs omit it. If a recipe replaces the object (e.g. vanilla glass windows), only the author's data can supply a value or mark it indestructible.
[*] [b]Capacity[/b]: fridges, cabinets, crates and other containers show their capacity once built, using the server's container capacity setting; furniture with a container on several tiles shows the capacity per tile and the number of tiles. With the Organized or Disorganized trait, the capacity you see when you open it is added in brackets. Containers built from build recipes show it too.
[*] [b]With items[/b]: containers that have a look with items get a With items button at the bottom right of the big preview. Press it to see the container full of items, and again for the empty look; picking another item goes back to empty. It is still empty when built. The real look with items depends on the room, and in some places it does not change; some map or furniture mods don't register a look with items, so their containers have no button.
[*] [b]Flagged first[/b]: permanently locked windows and things that can only be smashed for no materials are listed before the materials, with a warning.
[*] [b]Removal[/b]: how it is removed later and what you get back, see Dismantling.
[*] [b]Materials (have / need)[/b]: how many of each material you have and need.
[*] [b]Tools (carry them)[/b]: tools you must carry while building, which don't wear out.
[*] [b]Skill[/b]: when the server turns on Require vanilla skill levels, an extra line such as Skill: Carpentry 2, with your level and a warning when it's too low.
[*] [b]Consumables[/b]: the sack uses for dirt, grass, gravel and sand floors are shown as have / need uses; so are clay cement, torch fuel and welding rods when the server turns on Vanilla recipe materials.
[*] [b]Tiles from other mods[/b]: an extra line says the materials are estimated from the tile. Each mod keeps its own recipes in its own format, which can't be read automatically, so the cost may differ from that mod's; when an admin has changed the item, it says the server admin set it instead.
[*] [b]Experience[/b]: which skill gets how much XP, before XP Boost, or Experience: none.
[*] [b]Notes[/b]: kinds with extra rules, such as stairs, roofs, lights and curtains, get a note.
[*] [b]Roofs[/b]: for a sloped roof whose set is recognized, the preview shows that set on a 5×4 sample house; the main button is Roof helper, and Build becomes Build piece by piece for placing one piece at a time. Pick the shape in the Roof Helper panel.
[*] [b]Scrolling[/b]: when the details are taller than the window, scroll with the mouse wheel or the scroll bar.
[*] [b]Admin shortcuts[/b]: see Admin panel.
[/list]
[h3]Full set[/h3]
{{img:16-set-en.jpg}}
[list]
[*] [b]How[/b]: select a wall, post, window frame or door frame, and press Full set above Build in the details.
[*] [b]Roofs[/b]: when you select a sloped roof piece, this button becomes Roof helper (icon only in a narrow window), see Blueprints: Roof Helper. For sets that can't form a whole roof (the military tent, for example) it's disabled, and the details say you can place it piece by piece, then right-click Does this count as indoors? to seal the gaps; when tiles it needs are disabled by the server it's disabled too, with the reason in the details.
[*] [b]What it lists[/b]: only the walls, posts, window frames and door frames of the same set.
[*] [b]Cells show the position[/b]: for example Wall W, Wall N, Corner, Post, Window W, Door N.
[*] [b]Back to your list[/b]: press the ✕ on the filter button above the search bar.
[*] [b]Changing tab, source or search[/b]: leaves the set.
[*] [b]Same tileset[/b]: when the tile sheet isn't laid out like vanilla walls, the button reads Same tileset and lists the walls, posts, frames, fences and wall overlays of that tileset.
[*] [b]When it can't be pressed[/b]: the item isn't a wall piece, or the set has fewer than two items.
[/list]
=== 🧰 Build recipes
[list]
[*] [b]What's listed[/b]: every recipe you can see in the vanilla build menu, including ones other mods add, for example rain collectors, forges, wooden walls and stairs.
[*] [b]Where[/b]: on the tab and kind that match their look, with Recipe in the bottom-left corner of the cell, listed after the tiles on that tab. Build recipes on the left lists them by the vanilla build menu's categories, for example Recipe: Carpentry.
[*] [b]Details[/b]: the source and the vanilla category, then materials, tools (kept) and skills, counted the same way as in the vanilla build menu.
[*] [b]Building[/b]: press Build or double-click the item to open the vanilla placing cursor. Materials, tools, skills and time all work as in vanilla.
[*] [b]Dragging a row[/b]: wall, fence and post recipes (and floor or roof recipes other mods add) drag like tiles of the same kind: hold the left button to drag a row, or drag diagonally for a rectangle. After you release, the squares are built one after another, each one a normal vanilla build. When materials only cover some squares, only those are white. If you're interrupted or can't get there, the row stops and a notice says how many were built and to clear that square, gather the materials and drag again; if you run out of materials, tools or skill it stops and says what's missing. Dragging another recipe row cancels the squares the last one hadn't built, and the cursor tells you how many before you release; starting a recipe row also cancels tiles still queued. With a controller you place one at a time.
[*] [b]Wall paint, wallpaper and plaster[/b]: as in the vanilla build menu, the cursor doesn't open while materials, tools or skills are missing, and a notice says the details show what's missing.
[*] [b]After placing[/b]: the cursor stays so you can place another, and it blocks when you run out of materials. Right-click (B on a gamepad) to go back to Build Anything.
[*] [b]Recipes you haven't learned[/b]: they follow the vanilla sandbox option See Not Known Recipes. When it's on (the default) they're listed, and the cell and details say you haven't learned them yet; when it's off they appear once you learn them.
[*] [b]Too dark[/b]: as in vanilla, recipes can't be built in the dark; the cell is marked missing and the details say it's too dark. A lit flashlight or lamp held in your hands or attached to you is enough.
[*] [b]Recipes that change with skill[/b]: wooden walls and others that change with your skill level show only your tier, as in vanilla.
[*] [b]Admin switches[/b]: kinds the admin turned off hide their recipes too; source and tileset switches don't apply to recipes.
[*] [b]Recipes other mods hide[/b]: recipes another mod hides from the build menu (Neat Building's wall variants, for example) aren't listed; searching the full tile name tells you which recipe it is and which mod hides it. If that mod has its own build menu, build it from there.
[*] [b]Recipe floors[/b]: if a tile is available, only the tile is listed. Turning off its source or tileset can reveal a recipe that uses vanilla costs, unaffected by the material multiplier. Disabling the individual tile or its kind still blocks it.
[*] [b]Removing what a recipe built[/b]: dismantle it the vanilla way; Build Anything > Dismantle doesn't remove it.
[*] [b]Eyedropper and search[/b]: clicking with the eyedropper, Pick tile from the right-click menu, or searching a full tile name selects the recipe when the tile belongs to one.
[/list]
=== 🧰 Placing and dragging
{{img:04-cursor-en.jpg}}
[h3]The cursor[/h3]
[list]
[*] [b]After pressing Build[/b]: the window hides and a ghost appears on the ground.
[*] [b]Ghost colours[/b]: white can be built; red can't, with a warning on that square; yellow with a swap mark replaces what is there.
[*] [b]Multi-tile objects[/b]: when blocked, the square causing the problem gets a red frame and the others a grey one.
[*] [b]The box by the mouse[/b]: shows the name, facing, tile count while dragging, why it can't be built and the key hints; also the level when stacking crates, the piece number on this tile with Same tile on, "On surface: on" with On surface on, and the skill and level you lack.
[*] [b]Warnings that don't block[/b]: when a window's shape doesn't match the frame on that edge (the wall will show behind it), or a wall or window goes on the exit edge at the top of a ramp (people can't walk up), the box adds a warning line and you can still build. Building walls from build recipes warns too.
[*] [b]Rotate[/b]: press the Rotate Building key (R by default), which only cycles through the facings that object has; tiles with the same name and one tile per facing rotate too (see Finding things). Stairs switch between the west-going and north-going sets; sloped roofs switch to the mirrored piece. Items you can rotate show a rotate icon at the top left of their tile in the window.
[*] [b]Turning to all four edges[/b]: walls, fences, door frames, window frames, doors and windows step through the North, East, South and West edge of the tile as you press the rotate key, and the box by the mouse shows the name and which edge. The game only draws walls on the north and west edges of a tile, so East and South really go on the west or north edge of the next tile over, and the ghost is drawn there; a dragged row moves as a whole. When there is no art for the other side, it only switches between this edge and the opposite one.
[*] [b]Rebound keys[/b]: go by the key hints in the box by the mouse.
[*] [b]Clicking on the UI doesn't build[/b]: a click on the window or other UI never builds on the square underneath.
[*] [b]Keep building[/b]: the cursor stays after you build.
[*] [b]Cancel[/b]: right-click to cancel, and the window comes back. Right-clicking while placing no longer opens the vanilla right-click menu.
[*] [b]Pick something else[/b]: click a slot in the quick pick bar at the bottom of the screen without closing the cursor, or reopen the window from the toolbar; see Quick pick bar and placing keys.
[/list]
[h3]Dragging a row or an area[/h3]
{{img:05-drag-en.jpg}}
[list]
[*] [b]What you can drag[/b]: floors, floor overlays, water, walls, posts, fences, roofs and Dig Basement Tile: hold the left button, drag, and release to queue them. Recipe walls, fences and posts too.
[*] [b]Drag straight[/b]: builds a row.
[*] [b]Drag diagonally[/b]: makes a rectangle. Floors, floor overlays, water and roofs fill it; walls and fences go around its edges, using the piece for the right direction on each side; posts go on every square of the edges.
[*] [b]A ring missing two sides[/b]: when the tileset has no piece for the other direction, those two sides turn red and aren't built.
[*] [b]Summary in the box[/b]: N tiles: A buildable, B skipped, with one line per reason for the skipped ones.
[*] [b]When short[/b]: the box says what those tiles still need together.
[*] [b]Materials for only the first few[/b]: only the tiles you can afford are built, and the rest are skipped.
[*] [b]Batch size[/b]: 32 items by default, and the admin can change it. Drag more than that and it is split into batches built one after another; the box says "built in N batches". One drag covers at most 512 tiles.
[/list]
{{img:06-queued-en.jpg}}
[list]
[*] [b]Queued tiles[/b]: after you release, tiles not built yet keep a faint ghost and a blue frame, one fewer each time a tile is done.
[*] [b]After closing the cursor[/b]: your character keeps building.
[*] [b]Dragging another row while building[/b]: it is queued after the last row instead of cancelling it, and before you release the box says "Queued after your last row (N tiles still ahead)".
[*] [b]While Build from blueprint is running[/b]: dragging with the build cursor shows a warning in the box before you release: "Pauses Build from blueprint (N queued tiles won't be built for now)".
[*] [b]Stopping halfway[/b]: if you walk away, press Esc (B on a gamepad) or get interrupted, everything queued is cancelled, between batches too, and one notice says how many were built.
[*] [b]Dragging a recipe row or dismantling[/b]: cancels tiles still queued, and you're told how many before you release or choose.
[/list]
[h3]Distance and where you stand[/h3]
[list]
[*] [b]Maximum distance[/b]: 3 tiles by default, at most one level up or down, and the admin can change it.
[*] [b]Your character walks over[/b]: it walks next to each tile before building.
[*] [b]Things on a square's edge[/b]: walls, doors, windows and fences can be built from either side. So can wall overlays stuck on a wall (baseboards, grime, graffiti and the like): build or dismantle them from either side of the wall.
[*] [b]Places you can't reach[/b]: through a wall or a closed door or window, furniture and the like can't be placed.
[*] [b]With the build cheat on[/b]: your character doesn't walk over: it builds and dismantles from where it stands, at any distance, even unreachable places. Actions still take their usual time. Area dismantles that use vanilla Disassemble are still walked to.
[*] [b]Someone standing there[/b]: things that block movement are not placed on a square where a player or zombie stands.
[*] [b]When you can't build[/b]: in a vehicle or dead.
[/list]
[h3]Refusals and stops[/h3]
{{img:11-refused-en.jpg}}
[list]
[*] [b]The server tells you why[/b]: missing materials, a missing tool, too low a skill, too far, unreachable, blocked, or inside someone else's safehouse, with a notice saying what to do.
[*] [b]Stopping halfway[/b]: when interrupted or the way is blocked, a notice says how many tiles were built.
[*] [b]Tiles not built[/b]: used no materials, so drag again to continue.
[*] [b]No room to stand[/b]: when a tile has no free square beside it, the notice says which one.
[*] [b]Building settings have changed[/b]: the admin changed a sandbox option, so reopen the window, and no materials were used.
[*] [b]When you pay[/b]: the server checks everything before placing and takes the materials only once it is placed, so a failure costs nothing.
[/list]
=== 🧰 Replacing in place, same tile and on surface
[h3]Replacing in place[/h3]
[list]
[*] [b]How[/b]: build another style of the same kind over a floor, wall, fence, solid furniture or similar that you built with Build Anything, and it's replaced in place; no need to dismantle first. Dragging a row or area works too; those tiles turn yellow.
[*] [b]What swaps with what[/b]: things of the same kind; walls, door frames and window frames also swap with each other, so you can put a window in a wall without taking the wall down. They must be on the same edge of the square.
[*] [b]Materials[/b]: you only pay what the new one needs beyond the old one; the old one's leftovers come back like dismantling (1 to all of each material) at your feet. Same materials cost nothing extra. The box shows what you pay and what comes back.
[*] [b]XP[/b]: only for the materials you pay.
[*] [b]Durability[/b]: the new material and the skill of the player doing the swap set the maximum. A half-damaged wall stays half-damaged. Swapping doesn't repair it.
[*] [b]Swapping floors[/b]: floor overlays you added with Build Anything, such as road markings, stay on the new floor.
[*] [b]Things that fit together[/b]: when both fit on the square, such as hangings facing different ways, they stay together and nothing is replaced.
[*] [b]Before replacing[/b]: empty containers, and take doors, windows or boards off frames.
[*] [b]Not replaced[/b]: lights, stairs, doors, windows, curtains, floor overlays, multi-tile furniture and anything movable (except movable floor tiles, carpets and tiles, see below).
[*] [b]Movable floor tiles[/b]: wooden tiles, carpets and floor tiles built with Build Anything can be replaced in place, but only the wooden subfloor (1 Plank, 1 Nails) is credited back; the material fee (sheets, clay tiles, etc.) is not refunded and the old tile is not returned. Pick it up as usual first if you want to keep it. Ground-floor and basement tiles built before this update are not replaced in place and still charge full cost.
[*] [b]Right-click Build Anything > Replace with...[/b]: opens the build window showing only styles of the same kind that use the same materials and tools; click the filter above the search box to go back to the full catalog.
[/list]
[h3]Same tile[/h3]
[list]
[*] [b]What it's for[/b]: tile-pack pieces meant to share a tile with another piece, such as a cooktop drawn at counter height, lockers drawn as bottom, middle and top, or clothes on a rack. Each piece shows at the height it's drawn at and isn't raised onto a table or cabinet; to raise it, use On surface below.
[*] [b]Turning it on[/b]: select furniture, a container or a solid object, press Same tile below the details so it lights up, then press Build; while placing, Shift+O toggles it too. It stays on until you turn it off.
[*] [b]When on[/b]: you can build on a tile that already holds something, and the box by the mouse shows "Same tile: 2 / 3 on this tile". Nothing is replaced in place.
[*] [b]When off[/b]: the usual rules apply: an occupied tile blocks the build, and building over your own piece replaces it.
[*] [b]Limit[/b]: up to 3 blocking objects and containers per tile; admins can change it (see Sandbox options).
[*] [b]Tiles you can't use[/b]: no floor, stairs or a stair landing, water, someone standing there, or the same tile already there.
[*] [b]Still vanilla rules[/b]: small things that sit on tables and crates vanilla lets you stack (see Stacking crates) don't need Same tile; two table-like pieces can't share a tile through Same tile.
[*] [b]Removing the middle piece[/b]: each piece is drawn at its own height, so if you remove the one in the middle, the one above stays where it was.
[*] [b]Other kinds[/b]: walls, floors, lights and the rest have their own rules for sharing a tile, so Same tile and On surface are greyed out.
[/list]
[h3]On surface[/h3]
[list]
[*] [b]What it's for[/b]: raising furniture, a container or a solid object onto a table or counter, such as a small fridge on a counter or a crate on a table. Small things vanilla already puts on tables, such as microwaves, don't need it.
[*] [b]Turning it on[/b]: press On surface next to Same tile below the details. Only one of the two can be on, both are off by default, and it stays on until you turn it off. The toggle key has no default; bind Build cursor: toggle on surface in key bindings.
[*] [b]Height[/b]: worked out the way vanilla puts things on tables, raised to the top surface on that tile; when the stack gets taller than vanilla allows, it can't be placed.
[*] [b]One piece per surface[/b]: when something is already on the surface, nothing more goes on it, and the box says "Something is already on this surface." It shares the per-tile limit with Same tile.
[*] [b]No surface[/b]: an empty tile takes it on the floor as usual; a tile that holds something but no table or counter refuses it, and the box says "There's no surface here to put it on."
[*] [b]When the one below goes[/b]: if the table or counter is dismantled, picked up or smashed, what was on it drops to the floor.
[*] [b]Planning blueprints[/b]: it works while planning, and the blueprint remembers which pieces sit on a surface; when building from the blueprint, the table or counter has to be built first. Blueprint files and share codes with such pieces can't be read by older Build Anything, see Blueprints: library, sharing and import.
[*] [b]After removing the mod[/b]: raised pieces stay at their height; if the one below is taken away later they don't drop, and picking them up and putting them down the vanilla way fixes it.
[/list]
=== 🧰 Quick pick bar and placing keys
{{img:17-hotbar-en.jpg}}
[h3]Quick pick bar[/h3]
[list]
[*] [b]Where[/b]: while placing, the Quick pick bar appears at the bottom of the screen, first just above the vanilla hotbar; it goes away when the cursor closes.
[*] [b]First row[/b]: recently used items, newest first; the row takes no space while you have none.
[*] [b]Second row[/b]: the full set of the current item (see Full set).
[*] [b]Switching[/b]: click a slot to switch to that item without closing the cursor; the facing, level, Same tile and On surface stay as they were.
[*] [b]Build recipes[/b]: the recipe cursor has the bar too.
[*] [b]Width[/b]: follows whichever row has more items, and never goes past the edge of the screen.
[*] [b]Slot names[/b]: short names; when two slots in the rows share a name, the tile number is added (for example "Wall 0" and "Wall 1"). Hover a slot for the full name.
[*] [b]Short screens[/b]: when two rows don't fit, the bar shows one row with tabs to switch between Recently used and the same set, the set first; on a gamepad, LB/RB switch tabs.
[*] [b]Collapse[/b]: press Collapse at the right end of the title bar (or click an empty part of the title) to fold it into one line, "Quick pick: current item"; while folded the button reads Expand. Dragging the title still moves the bar without folding it. Folded or open is saved on your own computer and stays after restarting the game.
[*] [b]Gamepad[/b]: while placing, press the right stick (R3) to move into the bar (it opens first if folded), A to switch to that item, B to go back to the cursor; press R3 again in the bar to fold it and go back to the cursor.
[/list]
<!-- 圖：快選列收合成一條「Quick pick: 目前項目」 -->
{{img:27-hotbar-collapsed-en.jpg}}
[h3]Placing keys[/h3]
[table]
[tr][th]Name in key bindings[/th][th]Default[/th][th]What it does[/th][/tr]
[tr][td]Build cursor: eyedropper (hold, then click something)[/td][td]Shift+Z[/td][td]Hold it and click something on the ground or a wall, then release the left button to switch to that item; when it matches several items, the window opens so you can pick[/td][/tr]
[tr][td]Build cursor: toggle same-tile placing[/td][td]Shift+O[/td][td]Turns Same tile on or off; while on, the box says "Same tile: on"[/td][/tr]
[tr][td]Build cursor: toggle on surface[/td][td]None[/td][td]Turns On surface on or off; while on, the box says "On surface: on"[/td][/tr]
[tr][td]Build cursor: next recent item[/td][td]Shift+N[/td][td]Steps through Recently used, back to the start after the last[/td][/tr]
[tr][td]Build cursor: undo last build[/td][td]Ctrl+Z[/td][td]See below[/td][/tr]
[tr][td]Build cursor: one level up / this level[/td][td]PgUp/PgDn[/td][td]Builds floors, roofs, and walls, fences, posts, door frames, window frames, doors and windows one level up or on this level[/td][/tr]
[/table]
[list]
[*] [b]Rebinding[/b]: Minidoracat Build Anything in OPTIONS > KEY BINDINGS.
[*] [b]Shortcuts in button tooltips[/b]: hovering the eyedropper, Same tile, On surface, undo last build and Roof display in the Build Anything window, and the planning toolbar buttons that have a key, shows the key bound now; unbound ones say "(Set a shortcut in Key Bindings)". It follows your changes right away.
[*] [b]Only while placing[/b]: they do nothing when you aren't placing.
[*] [b]Combinations[/b]: in the box by the mouse, only rebound level keys show combinations with Shift or Ctrl; for the rest, see the key bindings page or the button tooltips.
[/list]
[h3]Undo last build[/h3]
[list]
[*] [b]How[/b]: press Ctrl+Z while placing, or Undo last build in the build window.
[*] [b]What it takes down[/b]: the last batch you clicked or dragged yourself that built at least one piece, newest first, with materials back as for Build Anything > Dismantle; furniture and containers that dismantle the vanilla way are taken down too, and so are road markings, rugs, wall overlays and other things laid on something else (what's underneath stays). There's no count limit: above the server's Most items at once it goes request after request. Anything still queued is cancelled too.
[*] [b]What it leaves[/b]: things you can pick up, things you can only smash (including a window you just built; the notice points to the sledgehammer), and curtains; the notice says which vanilla action to use. Anything someone else took down and built again on the same tile is left alone too.
[*] [b]Stopping halfway[/b]: if you walk away, press Esc (B on a gamepad), start building or dismantling something else, or some pieces can't be taken down right now (no tool, no free spot to stand, not loaded), what wasn't taken down stays; bring the tool or move closer, then press Undo last build again to continue.
[*] [b]Only one batch[/b]: it's forgotten once all of it is taken down, and pressing again says "Nothing you just built to take down." It's also forgotten when you restart the game; build recipes and building from a blueprint don't count.
[*] [b]While planning[/b]: Ctrl+Z undoes the last planning step and never takes down anything real.
[/list]
=== 🧰 Rules for each kind: walls, posts and fences
[h3]Walls, posts and fences[/h3]
[list]
[*] [b]Durability[/b]: new walls, posts, window frames and fences use the material and your skill at the time you build them. Select an item to see the value. Glass walls, posts and window frames stay at 450, and glass railings at 300. Existing builds keep their original maximum.
[*] [b]Repair[/b]: right-click and choose Build Anything to repair a damaged wall, post, window frame or fence built with this mod. With a mouse, you can also choose Repair an area..., drag a rectangle and confirm. Bring all the building tools. Each repair restores the original maximum and costs a fraction of the materials and consumable uses based on the damage when work finishes, rounded up separately for each item. Repair is hidden when Zombies can't break builds is on.
[*] [b]Stair openings[/b]: walls, fences, door frames and fence gates can't block the way onto or off stairs.
[*] [b]Walls from the second floor up[/b]: a floor underneath is enough; without one, a wall can still go up when the square right below has a wall on the same edge (stacked on the wall below), or when the squares on both sides of that edge have roof pieces on the same level (gable walls, for example). Otherwise it still needs a floor first.
[*] [b]Walls one level up[/b]: walls, fences, posts, door frames, window frames, doors and windows can also switch between one level up and this level with PgUp/PgDn; they start on this level. You can build second-floor walls while standing downstairs: your character walks to that edge on the level below. What holds them up: walls follow the line above; fences, posts, door frames and window frames need a floor on this square or on the square across that edge; whether a door or window needs a frame is unchanged (see the door and window entries below). Walls from building recipes work as in vanilla and can't change level.
[*] [b]Posts[/b]: the Post kind on the Walls tab has corner posts from wall corners, fence posts, and the corner posts wall recipes use. After you wall off a rectangle, the south-east corner (the one lowest on screen) shows a gap between the two walls: put a post from the same set on the square just outside that corner. Select the wall and press Set to find it; the tool doesn't add it for you.
[*] [b]Posts and zombies[/b]: like the corner posts vanilla adds when you build walls, zombies don't attack a post as if it were a wall, and it blocks moving diagonally past that corner.
[*] [b]Corner posts built earlier[/b]: those built in 0.1.0 and 0.1.1 become the same as new posts when the save loads, and zombies still attack the walls on that square.
[*] [b]Railing ends[/b]: railing ends that block only one side of a square are not listed (zombies would not come to break them), and a search tells you why.
[*] [b]Fences that alternate[/b]: vanilla fences that come as a pair of tiles (the tall wooden fence with a slanted top, the low wooden fence, the black iron railing, the tall green barbed fence, construction fences and crowd barriers, both directions) alternate between their two tiles by square position (ABAB), as on the map. Fences from other mods' tile packs use the tile you picked.
[*] [b]How they alternate[/b]: dragging a row, going around a rectangle and placing a single square all go by position, so a square always gets the same tile, whichever of the two you pick.
[*] [b]Other fences[/b]: chain-link fences and tile-pack fences still use the tile you picked.
[*] [b]Mall shutters[/b]: on the Walls tab, and what you build is a regular wall. As in vanilla, a window on the same square can't be opened, closed or climbed through with the interact key.
[*] [b]Wall overlays[/b]: baseboards, grime, graffiti and other pictures that go on a wall stick to the wall (or window, or garage door) on that side of the square, the same way the map does it; with no wall there they are placed on their own. Signs and pictures you can pick up are still normal objects.
[*] [b]When the wall is dismantled or destroyed[/b]: wall overlays on it go with it, without refund. Replacing the wall in place with Build Anything puts them on the new piece (tall wooden fences and other pieces with a wall edge hold them too); if the new piece can't hold them, such as a low fence, their materials are refunded in full. Vanilla Clean Graffiti and Clean Blood also wash them off, without refund.
[*] [b]Wall overlays placed on their own before[/b]: ones built with 0.8.0 or earlier move onto the wall when their area loads, if that side has a wall, and dismantling them with Build Anything still refunds what you paid; ones without a wall stay as they are. If you build a wall on that side later, the overlay moves onto it the next time the area loads.
[*] [b]Other recipe pieces[/b]: walls, fences and anything else with its own functions are the items marked Recipe, built with the vanilla recipe; see Build recipes.
[/list]
[h3]With Basement Building[/h3]
[list]
[*] [b]Walls on the dirt wall edge[/b]: with [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3806513504]Basement Building[/url] installed, you can build a wall on the edge of a basement's outer dirt wall.
[*] [b]Solid walls only[/b]: following that mod's rules, no windows, doors, fences, door frames, window frames, or walls with the same tile as the dirt wall.
[*] [b]Building and dismantling[/b]: the dirt wall on that edge is replaced when the wall is built, and comes back by itself when the wall is dismantled.
[*] [b]Its wooden and log walls can be swapped directly[/b]: the walls it places around a basement can be replaced by building another wall over them; the old wall gives no materials back. Replacing only one side of a corner wall leaves a single wall of the same style and tier on the other side.
[/list]
=== 🧰 Rules for each kind: floors and floor overlays
[h3]Floors[/h3]
[list]
[*] [b]Ground floors[/b]: dismantling one turns the square back into dirt.
[*] [b]Floors one level up[/b]: while placing a floor, PgUp/PgDn switches between one level up and this level; it starts on this level.
[*] [b]What holds up a floor one level up[/b]: a wall right below it, or a floor beside it on the same level; when dragging a row, each tile holds up the next. Not allowed right above stairs. In basements it works as in vanilla and needs a floor beside it.
[*] [b]Floors with someone on them[/b]: an upper-level floor, or a ground-floor floor over a basement (plus the tile east or south of it), can't be replaced while a person, zombie or animal stands on it: the tile turns red. A floor over a basement can't be dismantled then either. The tile would be briefly floorless, and they'd fall and get hurt. On your own tile it still works, even when dragging: you step aside first; with no free tile around, that tile is skipped and uses no materials. With build cheat you don't step aside, so move off yourself. Other ground floors and floors inside a basement aren't affected.
[*] [b]Floors from build recipes[/b]: vanilla and modded floors and floor overlays (including Neat Building) use this mod's rules when listed as tiles. Items marked Recipe use vanilla costs.
[*] [b]Tile-pack rugs[/b]: some tile packs (UMCTP and Constown, for example) also mark their rugs as floors. These rugs are laid on top of the floor as in vanilla and don't replace it.
[*] [b]Where those rugs are listed[/b]: movable ones under Furniture, the others under Floor overlay.
[*] [b]Swapping the floor under them[/b]: those rugs stay.
[*] [b]Rugs built as floors in 0.5.0 or earlier[/b]: dismantle them like floors, with Build Anything > Dismantle.
[/list]
[h3]Floor overlays[/h3]
[list]
[*] [b]Floor overlays[/b]: road markings, curbs, cracks, grime and other pictures on the ground are hung on that square's floor, the same way the map does it. The square needs a floor, and the same overlay can't go on the same floor twice (the map's own count too).
[*] [b]Replacing or dismantling a floor, digging the ground or fire[/b]: overlays on it go with it, without refund. Rugs, ground clutter and rocks are still separate things.
[*] [b]Half-tile (triangle) floors[/b]: triangle sidewalk tiles and other floors drawn on half a square count as floor overlays. Like the map's own, they sit on that square's floor and the other half shows the floor below, so the square needs a floor first.
[*] [b]Half tiles with a black half[/b]: half tiles built before replaced the whole floor, leaving the other half black; lay a full floor on that square first, then place the half tile again. Half tiles built before can still be removed with Build Anything > Dismantle, refunding the floor materials you paid.
[/list]
=== 🧰 Rules for each kind: doors, windows and curtains
[h3]Doors and windows[/h3]
[list]
[*] [b]Doors[/b]: only the closed tile is listed, and once placed it opens and closes as in vanilla.
[*] [b]Sliding glass doors[/b]: besides a door frame, they also fit under a wall-top trim piece. With a sliding glass door selected, press Find frames in the details and the list shows only the trims that fit (you can also search for walls_exterior_house_06_15). Place the trim on that edge first, click the chip above the search box to go back to your list (the door is selected again), then install the door: no frame wall shows behind the glass, and an enclosed room still counts as indoors. While the door is there, Build Anything won't dismantle that trim, and it can't dismantle the door either: smash the door first (Build Anything gives no materials back), then take the trim down. The door won't fit when a west-facing trim shares its square with a corner post, or when the door would cut through multi-tile furniture.
[*] [b]Fence gates[/b]: need no door frame and go on any empty edge; they can't go where there is already a wall, fence, door or window, so leave a gap first.
[*] [b]Garage doors[/b]: in the Door kind. While placing, hold the left button and drag along the edge where it goes; the length you drag is the door's width, from 2 tiles up to the admin's Most items at once (2 when that is set lower). A single click places the shortest, 2 tiles. The box by the mouse shows the width and the price.
[*] [b]Double doors[/b]: one click places the whole set of 4 pieces.
[*] [b]Built as a set[/b]: garage doors and double doors need no door frame and go on empty edges; if one tile is blocked, nothing is built or charged. They open and close as a set, as in vanilla.
[*] [b]Materials[/b]: a garage door costs every piece added together; the details and catalog price the shortest, 2 tiles, and the cursor shows the price for your width. A double door set has four pieces: planks, nails and the like cost two doors, plus 2 Door Hinge and 1 Doorknob for each piece (8 hinges and 4 doorknobs a set, as many as each piece drops when broken), which come back when dismantled. A whole door takes as long to build as one single door.
[*] [b]Dismantling[/b]: Build Anything > Dismantle or Dismantle an area on any piece takes down the whole set, and materials come back once. If a tile with a piece on it isn't loaded yet, it can't be dismantled and asks you to move closer; a set missing a piece can't be dismantled with Build Anything.
[*] [b]Broken by zombies[/b]: as in vanilla, a garage door goes all at once; a double door breaks piece by piece, and when an end piece breaks, the piece next to it goes with it. The pieces left behind can't be dismantled with Build Anything.
[*] [b]Sets not listed[/b]: garage and double doors missing a piece or their open tile can't form a whole set and are not listed; searching the full tile name tells you why.
[*] [b]After a tile pack is removed[/b]: doors built from another tile pack turn into vanilla wooden doors once that pack is removed, keeping their lock, key and open state. A double door missing either end piece, and double or garage doors not built with Build Anything, become a row of single wooden doors. Wall decorations hung on a garage door with Build Anything move to the new doors; if the decoration's tiles are gone too, their materials drop on the spot. Players nearby see a notice saying how many spots were swapped; spots swapped with no player nearby also reach players later, when they join, walk into another distant area, or build, dismantle or wire with Build Anything (until the server next restarts). [b]Decide before removing the pack[/b]: putting it back doesn't swap the doors back.
[*] [b]Gamepad[/b]: garage doors can't be dragged, so they are 2 tiles wide.
[*] [b]Windows[/b]: open, smashed and glass-removed tiles are not listed, so you always place a whole window.
[*] [b]Unbreakable windows[/b]: not in the catalog, and neither are window frames, posts and wall overlays that make a window unbreakable (walls such as mall shutters are listed).
[*] [b]Permanently locked windows[/b]: listed, and the details say Permanently locked.
[*] [b]What permanently locked means[/b]: it can't be opened but can be smashed, so it works as a fixed window.
[*] [b]Windows that need no frame[/b]: windows drawn together with their frame, and the full-glass windows of shops and diners, are a whole wall by themselves and go straight on an empty wall edge, with no window frame first; the details say No window frame needed.
[*] [b]When the edge is taken[/b]: they can't go where there is already a window frame, wall or window.
[*] [b]Locking[/b]: the vanilla ones are all permanently locked, so they can't be opened but can be smashed; for windows from tile packs, check whether the details say Permanently locked.
[*] [b]Their cost[/b]: a window frame plus a window, see Materials.
[*] [b]Removing and replacing[/b]: like windows, they can only be smashed, and they can't be replaced in place.
[*] [b]Building above them[/b]: on the second floor, a wall on the same edge and the floor or roof right above hold up on these windows, just like on a wall.
[*] [b]Ordinary windows[/b]: still go into a window frame.
[*] [b]Full-height windows[/b]: vanilla has no window frame wall for them. With a full-height window selected, press Find frames in the details and the list shows only the frames with the right shape (wall overlays with a full-height opening, or double-door frame walls). Place the frame on that edge first, then come back and install the window.
[*] [b]The two wider than a door[/b]: go into a double-door frame wall; Find frames lists the ones that fit.
[*] [b]Which one to place first[/b]: the details say so when you pick one of these windows.
[*] [b]On a frame that doesn't match[/b]: it still builds, but the wall shows behind it, and the cursor warns you.
[*] [b]Removing the piece that frames it[/b]: take the window out first; when two pieces are stacked on that edge, only the last one is held back.
[*] [b]A door frame wall with a window in it[/b]: a door can't go in.
[/list]
[h3]Curtains[/h3]
[list]
[*] [b]Where[/b]: on the indoor side of a window frame, and that square must be inside a house or have a roof.
[*] [b]In your own house[/b]: build the roof or the floor above first.
[*] [b]Cost[/b]: 1 sheet, 2 for long curtains, with no tools and no XP.
[*] [b]Use[/b]: opening, closing and taking them down for the sheet back all work as in vanilla.
[*] [b]After a tile pack is removed[/b]: curtains from another tile pack come down as 1 sheet on the floor once that pack is removed, and players nearby see a notice.
[/list]
=== 🧰 Rules for each kind: stairs, ramps and roofs
[h3]Stairs[/h3]
[list]
[*] [b]All three steps at once[/b]: one action builds the set, and you can go up and down right away.
[*] [b]Which level[/b]: the cursor says "Climbs from Level 1 to Level 2", marks the bottom step "Go up from here", and draws only the outline of the landing above, marked "To Level 2".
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
[*] [b]Where[/b]: the Ramp kind on the Stairs & ramps tab, one item per direction; press R (gamepad LB/RB) while placing to change direction. Ramp tiles in tile packs that can be disassembled or picked up as in vanilla don't form a set and aren't listed.
[*] [b]A 20-tile set[/b]: the whole ramp goes down at once, 20 tiles long and rising one level; if the level above has no floor at the top, a landing is added.
[*] [b]Who can use it[/b]: people and vehicles; a vehicle can drive up onto the landing and back down.
[*] [b]Driving up[/b]: a ramp set is one tile wide and vehicles are wider. A vehicle half over the side gets stuck at the bottom, so build two or more sets side by side. The landing is one tile deep and the front of the vehicle hangs past it; lay more floor behind the landing first, which also lets you keep driving up there.
[*] [b]Ramps inside a roofless room[/b]: such as a house whose roof was taken down, or where one used to stand. Once someone reaches the second-floor height, the game itself puts a ceiling over that whole room, which can end up above the upper half of the ramp and block vehicles. Those tiles weren't built with Build Anything: dismantle them with a sledgehammer; a room only gets this once. Or build the ramp outside the room. In such places, or with a second floor built right beside the upper part of the ramp, the vehicle may briefly vanish from the driver's own screen just below the top; keep driving or back down and it shows again. That is the game's own display rule.
[*] [b]When it can't be placed[/b]: a wall, vehicle, person, another ramp or an unloaded tile in the way blocks it; so does furniture, a container or the like already on a tile of its path (floors, floor overlays and wall overlays don't count), and a wall, window or door on the edge between the top piece and the landing, even an open door (placing the ramp first and adding the door afterwards works). The box points out which tile. Once the ramp is built, a wall or window on that top exit edge (on the same level or the one above) keeps people from walking up; the cursor warns you but doesn't stop you.
[*] [b]What can go on a ramp[/b]: only edge pieces such as walls, fences, posts, door and window frames, doors, windows, curtains and things hung on walls; floors, furniture, containers and stairs can't.
[*] [b]Materials[/b]: the whole set is paid at once; the details show the price.
[*] [b]Dismantling[/b]: any piece takes down the whole set and materials come back once. The landing stays while something is on it or another ramp or stairs still lead up to it; it goes with the last set. It can't be dismantled while a piece is unloaded; a set with a missing piece still comes down, but returns nothing, and so does a ramp that has been burned.
[*] [b]Ramp pieces built as floors in older versions[/b]: stay floors and are dismantled as floors.
[/list]
[h3]Roofs[/h3]
{{img:07-roof-en.jpg}}
[list]
[*] [b]On the ground floor too[/b]: eaves, roof trims and other roof pieces can go on the level of the walls, as on the vanilla map, with no support check. Not allowed in basements.
[*] [b]From the second floor up[/b]: something has to hold it up: a wall or roof piece right below, a roof piece diagonally below (beside it one level down), or a floor or roof beside it on the same level. A floor or ceiling right below doesn't count. That's why roof pieces and flat tops that step up a level can be built in order.
[*] [b]Above stairs[/b]: not allowed directly above stairs.
[*] [b]Which level[/b]: the cursor builds one level up at the same spot on screen by default.
[*] [b]Changing level[/b]: PgUp/PgDn switches between one level up and this level, and the hint says which level you'd build on, for example "PgDn: build on Level 1". If your keyboard has no such keys, rebind them under Options, Key Bindings, "Minidoracat Build Anything".
[*] [b]Dragging a row[/b]: start from the supported end, since each tile holds up the next.
[*] [b]Keeping rain out[/b]: once a rain-proof roof is built, the square below is no longer outdoors.
[*] [b]Counting as indoors (temperature)[/b]: the level above also needs a floor. In single player an enclosed room counts as indoors once at least half of it is covered; on multiplayer servers, and for rooms attached to map buildings, every cell must be covered. Right-click Does this count as indoors? shows which tiles are missing; see the next section.
[*] [b]Roof pieces that let rain in[/b]: eaves and many roof pieces never kept rain out, and the details point them out.
[*] [b]Roofs fading out[/b]: OPTIONS > MODS > Build Anything has three roof options that keep roofs on your level and above you from fading; see Other ways to open the window.
[/list]
=== 🧰 Does this count as indoors?
[h3]Does this count as indoors? and Fill Ceiling[/h3]
[list]
[*] [b]How to check[/b]: right-click the floor inside a room and choose Build Anything > Does this count as indoors?.
[*] [b]What it shows[/b]: whether the area is enclosed by walls, door frames and window frames, how many tiles the level above covers, whether the tile you stand on counts as indoors, and whether crops planted here get rain or die; tiles still uncovered are listed.
[*] [b]Multiplayer[/b]: it shows two lines, what you see and what the server works out; rain and body temperature follow the server's line. The server only accepts rooms with every tile covered, and when the lines differ it says how many more tiles to cover.
[*] [b]Finding gaps when it isn't enclosed[/b]: the window lists each gap with its coordinates, the north or west side, and how to close it: missing wall, open door, a door that doesn't count as a wall even when closed, a post that stops the wall on the same tile from counting, a post-only tile, or an opening into another area. Red and orange wall outlines mark those edges on the ground; toggle them with Ground marks: On. After closing them, press Recheck.
[*] [b]When no gap is found[/b]: the server finds the gaps, so stand within 38 tiles of the tile you checked; the room has to be within 20 tiles of that tile, and an opening wider than 8 tiles or no walls nearby shows no gap found. Edges where a wall stands but the game hasn't counted it yet are sent for recalculation and checked again automatically.
[*] [b]Fill Ceiling[/b]: press Fill Ceiling (N) to add the missing tiles to the blueprint, marked on the level above; materials are used only when you build from the blueprint (1 plank and 1 nail each), and Undo takes them all back.
[*] [b]What a ceiling is[/b]: an invisible floor you can walk on from upstairs, the same as the ceilings the Roof Helper adds. It isn't in the catalog; only Fill Ceiling puts it in a blueprint.
[*] [b]Dismantling ceilings[/b]: possible from the floor below too; if a roof piece sits on the same tile, dismantle the roof first. Standing downstairs, Dismantle an area takes the roof and the ceiling in one go.
[*] [b]When it can't tell[/b]: if the area isn't enclosed it can't tell which ceiling tiles are missing, so close the gaps above first; tiles with no floor can't get a ceiling, so lay a floor first; tiles missing on a higher level (a tall room or a room upstairs) need checking on that level, or just lay a floor; areas over 1,000 tiles aren't checked tile by tile, so split them with walls first.
[*] [b]The map's own buildings[/b]: their original footprint always counts as indoors, even with the walls, floor and roof torn down, and this can't be changed in game; the box adds a line saying so. To find an outdoor spot, go outside that footprint.
[*] [b]Joined to a map building[/b]: put a door frame between the extension and the original building and each side counts as its own area.
[*] [b]Extensions[/b]: have no vanilla ceiling light; use Build Anything lights on a generator.
[/list]
=== 🧰 Rules for each kind: basements
[h3]Turning it on and where to find it[/h3]
[list]
[*] [b]Off by default[/b]: an admin turns on Basements in the sandbox page "what can be built" or in the Manage panel before anyone can dig.
[*] [b]Where[/b]: the Basements kind in the Stairs & ramps tab, with three items: South Basement Entrance, East Basement Entrance and Dig Basement Tile, plus Fill Basement Tile for filling back in (see Filling back in); while placing an entrance, press R to switch between south and east.
[*] [b]One level down only[/b]: place the entrance on the ground floor, and use Dig Basement Tile on the level below.
[*] [b]With Basement Building installed[/b]: the three items are still listed but can't be used, so dig with that mod; basements dug earlier with this tool still count as indoors and can still be filled back in with Fill Basement Tile (tiles dug by that mod can't be).
[*] [b]Permissions[/b]: the usual building rules apply (Enable building, Who can build, Where players can build, safehouses).
[/list]
[h3]Opening an entrance[/h3]
[list]
[*] [b]What it opens[/b]: a wooden staircase down, and a 3×2 space beyond the foot of the stairs; with the stairs it covers 3×5 (5×3 for the east entrance).
[*] [b]The 3 tiles over the stairs[/b]: their floor and grass are removed; floors placed with this tool are refunded as when dismantled, dropped at your feet.
[*] [b]Clear them first[/b]: furniture, a rug, a floor overlay or dropped items on those 3 tiles block the entrance, so move or remove them; a person or a vehicle standing there blocks it too.
[*] [b]Top of the stairs[/b]: the tile you stand on before walking down needs a floor or ground and can't be other stairs or blocked; its edge toward the stairs can't have a wall, window frame or fence, but a door frame or door is fine.
[*] [b]Other underground spaces[/b]: you can't dig within one tile of a basement from the map or another mod's underground room.
[*] [b]New entrances[/b]: the whole staircase must be at least one tile away from other basements; to connect them, dig through from inside with Dig Basement Tile.
[*] [b]Extra entrances[/b]: to add an entrance over a basement you already dug, the 3 stair tiles and the tile in front of the stairs' foot must already be dug; the preview shows only the tiles it will actually open. If walls or the side of a staircase cut that tile off from the rest of the basement, the entrance can't be placed, so you never get stairs you can't get out from.
[*] [b]Work time[/b]: about 35 seconds for an entrance and about 6 seconds per dug tile.
[*] [b]Zombies[/b]: like any stairs, zombies can walk down the entrance stairs.
[/list]
[h3]Digging outward[/h3]
[list]
[*] [b]How[/b]: on the level below, choose Dig Basement Tile and click a tile, or hold the left button and drag an area.
[*] [b]Where you stand[/b]: on a dug tile right next to it (north, south, east or west); when you drag an area, your character walks over and digs it tile by tile.
[*] [b]Outward from what's dug[/b]: the tile must have at least one already dug tile to its north, south, east or west.
[*] [b]Size limit[/b]: one connected basement can have at most 400 tiles; two basements can't be joined if together they go over the limit, so to dig more, open a new entrance at least one tile away.
[*] [b]Something on a dirt wall[/b]: you can't dig through a dirt wall with a picture, switch, wall decoration or paint on it; take it down or remove it first.
[*] [b]The dug-out dirt[/b]: doesn't turn into items.
[*] [b]Digging into someone else's area[/b]: digging a tile removes the dirt walls between it and the dug tiles next to it, so you also need permission to dismantle on those tiles.
[*] [b]Floors right above a basement[/b]: can't be replaced or dismantled while a person, zombie or animal stands on them; see "Floors with someone on them" under Floors and floor overlays.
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
[*] [b]Dirt walls[/b]: dirt walls form around what you dig, the ground is dirt, and it counts as indoors.
[*] [b]Replacing the outer dirt walls[/b]: build a solid wall on an outer edge (the side against undug earth) with Build Anything and the dirt wall there moves aside; dismantle that wall later and the dirt wall comes back by itself.
[*] [b]Beside the entrance stairs[/b]: the outer dirt walls along both sides of the stairs can be replaced the same way; the one behind the top step still can't.
[*] [b]No openings on the outer edge[/b]: door frames, window frames, see-through walls, and things you can climb over such as low walls and fences can't go on an outer edge; the cursor turns red. A wall with the same tile as the dirt wall says This tile already has the same piece, because that edge already is that dirt wall.
[*] [b]Vanilla build menu and paint[/b]: walls from the vanilla build menu can't go on an outer edge, so use Build Anything to replace a dirt wall; vanilla paint and signs can be painted on dirt walls.
[*] [b]Corner posts[/b]: an inward corner of an L-shaped basement gets a dirt-colored corner post by itself; when you build a wall beside that corner, the post moves aside.
[*] [b]Inside[/b]: walls, doors and furniture between dug tiles follow the usual rules.
[*] [b]Rooms[/b]: walls and doors divide a basement into separate rooms. Placing a switch or light, or choosing Wire this room, divides it by the current walls before wiring; if part of that basement is too far away to be loaded yet, its rooms can't be told apart, so nothing is wired automatically and you wire by hand. Pressing a switch with no lights wired also divides it by the current walls first, and uses the last division if the rooms can't be told apart; a switch with wired lights follows its circuit. Otherwise, a wall built with Build Anything divides it about 10 seconds after you stop; a wall from the vanilla build menu or another mod waits for the next check while someone is nearby (every 10 game minutes).
[*] [b]Each room needs light[/b]: each room needs its own switch or light, and a room without one stays dark; as above ground, lights need power.
[*] [b]Switches[/b]: a switch placed in a basement wires the lights in its room by the rules in Switches and wiring.
[*] [b]When it counts as indoors[/b]: about 10 seconds after you stop, the tiles you just dug count as indoors together; if you keep digging, this happens about once a minute. Pressing a switch or light in that area before then makes it count as indoors first, then switches.
[/list]
[h3]Filling back in[/h3]
[list]
[*] [b]Fill Basement Tile[/b]: in the Basements kind. Stand on a dug tile next to it and click the tile to fill, or hold the left button and drag an area, to fill ground dug with this tool back in.
[*] [b]Order[/b]: start from the end farthest from the entrance and do the entrance last; if a tile would cut other dug areas off from the entrance (an entrance that is blocked for now still counts), you're told to fill the far end first.
[*] [b]Clear it first[/b]: tiles with furniture, walls, a built floor, things hung on the dirt walls, items on the ground or corpses aren't filled. Only tiles dug with this tool can be filled. Dismantling in the basement drops the materials at your feet, so pick them up too; Dismantle an area leaves lamps and other movable furniture alone, so take them with vanilla Pick Up.
[*] [b]Entrances[/b]: clicking the entrance stairs or their opening on the ground fills the whole staircase and patches the opening with dirt; lay the old floor again yourself.
[*] [b]Right-clicking from the ground[/b]: right-clicking the opening from the ground shows no menu (vanilla opens no menu on an empty tile). Click the opening with Fill Basement Tile, or go down and right-click in the basement.
[*] [b]Fill Whole Basement[/b]: right-click inside the basement and choose Build Anything > Fill Whole Basement (N tiles). A confirmation first shows how many tiles will be filled; press Fill in to fill everything from far to near. If any tile can't be filled when you start, nothing is touched and the reason is shown; once started, a blocked tile stops it there, and tiles already filled stay filled.
[*] [b]The batch you just dug[/b]: Undo last build fills it back in, only the tiles that batch actually dug; extra entrance stairs added inside a dug basement aren't taken back, so dismantle them. Only the last batch from this session is remembered; after restarting the game use Fill Basement Tile.
[*] [b]Materials[/b]: only time and shovel wear, with nothing back (digging took none); the entrance stairs refund like dismantling.
[*] [b]Who can fill[/b]: the sandbox option Who can fill basements: Same as dismantling (default), Admins only or No one. It applies even when basement digging is off, so basements already dug can still be filled.
[*] [b]Standing where it was filled[/b]: if you load in standing on a filled tile, you're moved to a nearby tile you can stand on.
[/list]
[h3]Dismantling and blueprints[/h3]
[list]
[*] [b]Entrance stairs[/b]: can be dismantled like regular stairs, with materials back; the dug area stays. The last entrance can't be dismantled while someone is below; with nobody there you're asked once (only online players are checked, so anyone who logged off in the basement is shut in when they come back), and the opening is patched with dirt afterwards.
[*] [b]Not in blueprints[/b]: none of the basement items can go into a blueprint, and while planning the cursor says Basements can't go into a blueprint. Leave planning, then dig directly.
[*] [b]Capture and blueprint files[/b]: loading a blueprint file or capturing an existing building skips them, along with entrance stairs inside a basement.
[/list]
=== 🧰 Rules for each kind: furniture, containers and lights
[h3]Furniture and containers[/h3]
[list]
[*] [b]Zombies can break them[/b]: everything that blocks movement can be broken, including furniture, crates, rocks, and blocking wall-mounted objects, rugs and tabletop items. Server owners can turn on Zombies can't break builds in the sandbox.
[*] [b]Ordinary furniture durability[/b]: the same as when moved and placed in vanilla, tougher the heavier it is and the harder its material.
[*] [b]Small blocking things[/b]: wall-mounted objects, rugs and tabletop items have 100 durability, and break more slowly when fewer than 8 zombies are attacking.
[*] [b]Things that don't block[/b]: zombies leave them alone.
[*] [b]Movable things[/b]: once placed, pick them up and move them as in vanilla. After moving, Container capacity multiplier and Zombies can't break builds still apply (exceptions in Known limitations; movable floor tiles, carpets and tiles can also be replaced in place, see Replacing in place).
[*] [b]Cots and gurneys[/b]: listed under Furniture by their vanilla tile names, Cot and Single Bed with Green Metal Frame; once built they are ordinary beds.
[*] [b]Things that turn into a special item when picked up[/b]: tents, sleeping bags, radios, propane tanks and the like are still not listed.
[*] [b]Stacking crates[/b]: military crates, cardboard boxes, wooden crates and the other crates vanilla lets you stack go on top of other crates as in vanilla, the same crate included, up to the vanilla height limit; very low crates (such as the Daisy County military box) stop at 8 per tile, because the game only tracks 8 heights per tile. Pick them up from the top as in vanilla. The details show the stacking limit in layers (3 for the military crate); if the piece below can't hold anything on top, the cursor says so.
[*] [b]Sinks, toilets and bathtubs[/b]: as when moved in vanilla, they have no running water. Plumb them inside a closed room with a pipe wrench, and they draw water from a rain collector barrel or other water container one floor up, right above or one square around. A rain collector indoors gets no rain, so right-click it and use Transfer Liquid to pour water in yourself. You can also build a hand pump on the floor above (turn it on first, see Wells and hand pumps below); once plumbed, the fixtures below get clean water that never runs out (not from pumps built after the server turns on Finite water in new wells, see the same section). Another plumbed fixture on the floor above doesn't count as a water source, so you can't chain them down floor by floor.
[*] [b]Containers[/b]: hold items right away.
[*] [b]Wells and hand pumps[/b]: off by default; they appear in the Furniture tab once an admin turns them on in the sandbox page "what can be built" or in the Manage panel. The water never runs out, is clean, and keeps working after the water shuts off. A well costs 40 Stone + 8 Large Smooth Flat Stone + 1 Rope + 1 Bucket and needs a shovel or spade plus a Mason's Trowel; a hand pump costs 6 Iron Pipe + 4 Steel Sheet - Small + 6 Screws and needs a Welding Torch + Welder Mask. They block the square, have 450 durability and can be broken by zombies. Take them down with Build Anything > Dismantle.
[*] [b]Wells with finite water[/b]: once an admin turns on the sandbox option Finite water in new wells (off by default), wells and hand pumps built from then on no longer have endless water: each has a 400 L tank that starts empty and slowly collects rain outdoors. Rainwater is tainted, and once rain gets in the whole tank counts as tainted, so boil or filter it before drinking. Their cards are marked Finite in the bottom-left corner, and their name in the right-click Dismantle menu ends in (Finite water). You can dismantle one that still holds water; the water is lost. Wells already built and the map's own wells keep endless water. If another mod takes the same tile file number (5887) first and the finite-water tiles don't load, they can't be built, and the well row on the Kinds page of the Manage panel says why.
[*] [b]Fireplaces[/b]: work like the ones on the map once built, so you can add fuel and light them; stoves, ovens and similar appliances from tile packs are built the way the map builds them too.
[*] [b]Fireplaces built in 0.6.1 or earlier[/b]: can't be lit; dismantle them with Build Anything > Dismantle and build them again.
[*] [b]Rain collector barrels and metal drums[/b]: not listed as tiles, because built by this mod's rules they can't collect rain. For rain collectors, pick the item marked Recipe: it uses the vanilla recipe and collects rain. Ones built before this update can be picked up as in vanilla if they're movable; the immovable one can only be smashed with a sledgehammer, for no materials.
[*] [b]Container capacity[/b]: the same as the vanilla piece; server owners can set Container capacity multiplier in the sandbox, up to 100.
[/list]
[h3]Lights[/h3]
[list]
[*] [b]Power needed[/b]: lights that glow are switched on when built and, as in vanilla, only light up with power.
[*] [b]Your own houses are off the grid[/b]: hook up a generator.
[*] [b]Street lights and some signs[/b]: the ones whose details say only at night light up only at night, as in vanilla, and also run on a generator or solar power.
[*] [b]Switch them directly[/b]: lights built with Build Anything can be switched by hand even outside the map's own houses.
[*] [b]Movable lights[/b]: switch them, change the bulb or convert them to batteries as in vanilla.
[*] [b]Furniture, signs and floor lights with a built-in light[/b]: like lights, they only glow with power, but they have no switch.
[*] [b]Switches[/b]: a switch in a closed room tries to wire itself to the lights in that room, see Switches and wiring.
[/list]
=== 🧰 Rules for each kind: plants, trees and water
[h3]Plants[/h3]
[list]
[*] [b]Where[/b]: the Plants kind in the Decor tab, split into Ornamental Plants and Grass and Wildflowers. All of it is decoration only: nothing grows and nothing can be harvested.
[*] [b]Ornamental plants[/b]: potted plants, hedges, flower beds and other plants vanilla lets you move; you pick them up and move them the vanilla way. They cost the twigs and branches vanilla gives when you remove a plant, with no XP; see Materials.
[*] [b]Plants in the ground need a digging tool[/b]: hedges, flower beds and bushes need one of the digging tools vanilla uses to move plants (Spade, Gardening Trowel, Garden Hoe, Pickaxe and the like), and you dig while building. Potted plants need no tool.
[*] [b]Hedges, flower beds and bushes need natural ground[/b]: as in vanilla, they only go on grass, dirt and other squares without a built floor; on a built floor the cursor tells you why. Potted plants go anywhere.
[*] [b]Grass and wildflowers[/b]: 3 Grass Cuttings per square, no tools, no XP. They don't block the square and zombies ignore them.
[*] [b]Clearing grass[/b]: Build Anything > Dismantle gives materials back; anyone can also use the vanilla right-click Remove Grass, which does not refund what you paid and gives Grass Cuttings the vanilla way.
[*] [b]Floors clear them[/b]: building a floor on a square with grass, a hedge or a bush removes them, as in vanilla, with no refund.
[*] [b]Not listed[/b]: crops, and bushes that can be cut down; for planting trees, see Trees below.
[*] [b]Gravestones, road signs, mailboxes and the like[/b]: 0.9.0 and earlier treated them as plants and refused them; they are now listed as ordinary furniture or containers.
[/list]
[h3]Trees[/h3]
[list]
[*] [b]Where[/b]: the Trees kind in the Decor tab. Off by default; it shows up once an admin turns it on in the sandbox page "what can be built" or in the Manage panel.
[*] [b]Where you can plant[/b]: only on natural outdoor grass or dirt at ground level; paved floors, grass placed with Build Anything, clay, sand, squares with crops, upper levels and indoors are refused.
[*] [b]What it costs[/b]: a digging tool and wood materials by tree size (1–8): size 1–2 costs 3 Tree Branch + 1 Twigs + 1 Splinters; size 3 costs 2 Log + 1 Sapling + 2 Tree Branch + 2 Twigs + 1 Splinters; size 4 costs 3 Log + 3 Tree Branch + 3 Twigs + 1 Splinters; size 5 costs 4 Log + 4 Tree Branch + 4 Twigs + 1 Splinters; size 6 costs 5 Log + 1 Large Branch + 1 Sapling + 5 Tree Branch + 5 Twigs + 1 Splinters; size 7 costs 6 Log + 2 Large Branch + 2 Sapling + 6 Tree Branch + 6 Twigs + 1 Splinters; size 8 costs 8 Log + 4 Large Branch + 4 Sapling + 8 Tree Branch + 8 Twigs + 1 Splinters. No XP, no skill, and a material multiplier below 1 still charges 1×.
[*] [b]Chopping[/b]: places a real tree; chop it down with a vanilla axe for vanilla wood drops. Build Anything doesn't dismantle or refund it. A tree is not a wall: people and zombies can walk through it, and small trees only slow down people passing through. Vehicles do crash into it.
[*] [b]Build cheat and blueprints[/b]: planting trees is disabled while Build Cheat is on; capturing a building into a blueprint skips trees.
[*] [b]Seasonal leaves[/b]: deciduous trees offer seasonal leaf options; once planted, the leaves stay in the season you picked and do not change with the seasons. Evergreens have no seasonal leaves.
[/list]
[h3]Water[/h3]
[list]
[*] [b]Where[/b]: the Water kind in the Floors tab. Off by default; it shows up once an admin turns it on in the sandbox page "what can be built" or in the Manage panel.
[*] [b]Where you can dig[/b]: only on natural ground at ground level, meaning grass, dirt, sand and other squares without a built floor. Built floors, floors built with Build Anything and upper levels don't work, and the cursor tells you why.
[*] [b]What it costs[/b]: just carry a shovel or spade. No materials (the material multiplier doesn't change that), no XP and no skill.
[*] [b]What's on the square[/b]: wild grass, grass overlays and bushes are cleared with no refund. Squares with a tree, furniture, items on the ground or a corpse can't be dug; clear them first. Plants built with Build Anything and floor overlays you hung on the ground must be dismantled first too. Not with someone standing there or a vehicle on it either.
[*] [b]Dragging an area[/b]: digging starts at the square farthest from you and works back toward you, so the squares you need to stand on are not dug first. Drag from outside the area: if you are standing inside it, the whole area turns red and nothing is dug, so you can't end up surrounded by water. If you drag more squares than the per-drag limit, the ones left out are the squares nearest to you.
[*] [b]No regrowth[/b]: a square you dug no longer grows grass or plants on its own, even after you fill it back.
[*] [b]Once dug[/b]: like water on the map, it blocks people and zombies; you can take water from it (tainted, so boil or purify it before drinking) and fish there.
[*] [b]Filling it back[/b]: right-click Build Anything > Dismantle with a shovel or spade. It fills back to the ground that was there before, with nothing refunded. Water with no record of the old ground fills back to dirt.
[*] [b]Building a floor on water[/b]: replaces it like any other floor and the water is gone; dismantling that floor later turns the square into dirt.
[*] [b]The map's own rivers and lakes[/b]: can't be filled with Build Anything.
[/list]
=== 🧰 Materials
[h3]What it costs[/h3]
[list]
[*] [b]Tiles with vanilla dismantle materials[/b]: cost what dismantling them gives, never less than you could get back.
[*] [b]Tiles without[/b]: cost the same as the matching vanilla build, see the table below.
[*] [b]Electrical things[/b]: 1 extra Scrap Electronics (one per tile for multi-tile ones), which you don't get back when dismantling.
[*] [b]Light bulbs[/b]: every light costs 1 extra Light Bulb, with no XP.
[*] [b]Street lights that can't be moved[/b]: 2 extra Iron Pipe (tilesets lighting_outdoor_01 and lighting_outdoor_tk_01).
[*] [b]Floor tiles and carpets you can pick up[/b]: the wooden subfloor under them costs 1 plank and 1 nail, plus an amount by material: 1 sheet for carpets and other fabric floors; 4 Clay Tile and a Mason's Trowel for ceramic and brick tiles; 1 more plank and 1 more nail for wooden floor tiles and the rest. The by-material part is not refunded, and the details list it as "Not returned on removal".
[*] [b]Material multiplier[/b]: every amount is multiplied by the admin's multiplier and rounded up.
[*] [b]Exceptions below 1[/b]: tiles with dismantle materials (most furniture, containers and fences), the extra Scrap Electronics for electrical things, curtains, light bulbs, grass, wildflowers, wall vines, trees and the wooden subfloor of floor tiles and carpets you can pick up still cost at least 1×; for ground floors and door hardware see below. Even at 0, these costs stay at 1×. Check the item details for quantities.
[*] [b]Items marked Recipe[/b]: cost what the vanilla recipe costs; the material multiplier doesn't apply.
[*] [b]Build cheat[/b]: no materials and no tools. In multiplayer an admin turns on Build Cheat mode in Edit your Admin Powers. In singleplayer with debug mode on, tile items are already free (on by default, as in vanilla); items marked Recipe need Build Cheat mode ticked in the debug menu's Cheats window and then Save: the box already shows ticked when the window opens, but nothing changes until you press Save.
[*] [b]Consumables[/b]: when the server turns on Vanilla recipe materials, clay cement, torch fuel and welding rods are also used, see Hardcore options.
[*] [b]Exact amounts[/b]: Materials (have / need) in the details is what counts.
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
[tr][td]Window[/td][td]4 Glass Pane + 2 Plank + 4 Nails. A window that needs no frame (drawn together with its frame, or full glass) costs the frame plus the window: 4 Glass Pane + 6 Plank + 10 Nails in wood[/td][td]As wood[/td][td]As wood[/td][/tr]
[tr][td]Stairs (whole set)[/td][td]13 Plank + 8 Nails[/td][td]As wood[/td][td]4 Steel Rod + 6 Steel Sheet - Small[/td][/tr]
[tr][td]Roof[/td][td]1 Plank + 2 Nails per tile, eaves 1 + 1[/td][td]As wood[/td][td]As wood[/td][/tr]
[tr][td]Furniture, containers[/td][td]By vanilla carry weight: up to 2 kg 1 Plank + 1 Nails, up to 5 kg 2 + 2, heavier 4 + 4[/td][td]As wood[/td][td]2 Steel Sheet - Small[/td][/tr]
[tr][td]Solid objects[/td][td]2 Plank + 2 Nails[/td][td]2 Brick[/td][td]2 Steel Sheet - Small[/td][/tr]
[tr][td]Other small things (wall-mounted, window fittings, overlays and the like)[/td][td]1 Plank + 1 Nails[/td][td]As wood[/td][td]As wood[/td][/tr]
[/table]
[list]
[*] [b]Lights[/b]: 1 Scrap Electronics + 1 Electrical Wire.
[*] [b]Curtains[/b]: 1 Sheet, 2 for long curtains.
[*] [b]Fabric[/b]: rugs (any weight, laid flat on the floor too), carpet floors that can't be moved, drapes and valances cost 1 Sheet. Furniture whose first dismantle material is fabric and that vanilla scraps into nothing goes by weight: up to 2 kg 1 Sheet, up to 5 kg 2 Sheet, heavier 2 Plank + 2 Nails + 2 Sheet. Sheets need no tools and give no XP. Trash piles and tent walls are unchanged.
[*] [b]Stone, concrete and ceramic[/b]: stone walls cost 6 Stone Block (window frames 5, door frames 4), whether Vanilla recipe materials is on or not; stone statues, pedestals and other solid objects, rock floors and concrete floors that can't be moved cost 4 Stone, with no XP; ceramic floors that can't be moved cost 4 Clay Tile. All need a Mason's Trowel.
[*] [b]Doors[/b]: every door except garage doors, each double door piece too, costs at least 2 Door Hinge + 1 Doorknob, as much as it drops when broken; doors priced by dismantle output get these added when short, with no XP for the added ones. With the material multiplier below 1 this hardware isn't reduced, and doors without dismantle materials also cost at least 2 Plank; garage doors follow the multiplier.
[*] [b]Things that only scrap into hardware[/b]: tiles priced by dismantle output that only give Doorknobs, Door Hinges or Screws also cost their main material: 4 Glass Pane for glass doors, 4 Plank + 4 Nails for other doors (half for each double door piece), 2 Steel Rod for metal ladders, Planks and Nails by weight for furniture and containers; glowing signs that scrap into no electrical parts cost 1 Scrap Electronics + 1 Electrical Wire. Doors that also scrap into a few planks or nails (most vanilla wooden doors) are topped up to the same amount; those planks or nails keep their normal vanilla dismantle chance. This extra part is not refunded, follows the material multiplier and gives XP.
[*] [b]Dirt, grass, gravel, sand and clay floors[/b]: dirt, grass, gravel and sand use 1 use of a bag like vanilla (Sack of Dirt, Sack of Gravel or Sack of Sand; a full sack has 4, and a partly used one works), clay takes 1 full Sack of Clay, no tools. Still 1 use or 1 sack with the material multiplier below 1; not refunded when dismantled.
[*] [b]Metal grate floors[/b] (floors with metal footsteps): cost like a metal floor, 1 Steel Sheet - Small, and need a Welding Torch + Welder Mask.
[*] [b]Grass, wildflowers and wall vines[/b]: 3 Grass Cuttings, no tools; still 3 when the material multiplier is below 1.
[*] [b]Ornamental plants you can move[/b]: by vanilla carry weight, up to 2 kg 3 Grass Cuttings, up to 5 kg 1 Tree Branch + 1 Twigs, heavier 2 Tree Branch + 2 Twigs; potted plants over 2 kg also take 1 Sack of Dirt. Plants in the ground need a digging tool, potted plants don't. No XP. Plants whose tile has dismantle materials that vanilla can scrap cost their dismantle output instead.
[*] [b]Trees[/b]: wood materials by tree size (from 3 Tree Branch + 1 Twigs + 1 Splinters up to 8 Log + 4 Large Branch + 4 Sapling + 8 Tree Branch + 8 Twigs + 1 Splinters), never less than chopping gives; needs a digging tool, no XP, and stays at least 1× when the multiplier is below 1, see Trees.
[*] [b]Well[/b]: 40 Stone + 8 Large Smooth Flat Stone + 1 Rope + 1 Bucket (empty; a bucket with water in it doesn't count). [b]Hand pump[/b]: 6 Iron Pipe + 4 Steel Sheet - Small + 6 Screws.
[*] [b]Water[/b]: no materials, whatever the material multiplier.
[*] [b]Thin wall-detail posts[/b] (walls_detailing_02_0–7): 1 Plank + 1 Nails; they stand on the floor and don't block.
[/list]
=== 🧰 Materials: read from the tile name
These tiles don't say what they are made of. They used to cost as wood, and now cost by the material their tile name shows (multiplier 1):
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
[*] [b]Unchanged[/b]: log window frames and door frames, wooden and painted railings; posts such as railing posts and mall glass posts cost as wooden posts.
[*] [b]Hardcore follows the main material[/b]: objects that mainly scrap into metal, brick or stone (damaged chain-link fences, metal counters, toilets, sinks, baths, stone statues) cost the same, but Require vanilla skill levels asks for Welding or Masonry, even when the tile also lists plastic, glass or concrete. With Vanilla recipe materials on, kinds that take consumables (walls, fences, doors) switch to that material's, torch fuel and Welding Rods for metal; furniture, containers and solid objects take none extra. Tile floors you can pick up need no skill and take 1 use of concrete.
[*] [b]Already built[/b] (metal grate floors too): dismantling them also needs the new tools, a Welding Torch and Welder Mask for metal and a Mason's Trowel for brick; what comes back follows what was paid.
[/list]
=== 🧰 Materials: where they come from
[list]
[*] [b]Bags or the ground next to you[/b]: your inventory, bags and the ground beside you all count.
[*] [b]Nearby containers[/b]: when those run short, crates, cabinets and other containers on the tiles right around you (same level, reachable, not locked) are used too, consumables included; tools must be on you.
[*] [b]Order[/b]: inventory, then the ground next to you, then nearby containers. Vehicles, corpses and bags on the ground aren't searched.
[*] [b]Where it comes from[/b]: under the materials, the details show Carried, Ground and Nearby containers counts, and the cursor says "Will use from nearby containers: …"; a narrow window doesn't split them.
[*] [b]Safehouses[/b]: vanilla's looting rules apply, so containers and ground items vanilla won't let you take aren't used.
[*] [b]Building from a blueprint[/b]: the blueprint's materials tab and Build from blueprint don't count nearby containers when checking what's short, so put what it needs in a supply box.
[*] [b]Behind a wall[/b]: nothing behind a wall or a closed door or window is taken.
[*] [b]Only whole items count[/b]: materials that are charged as whole items don't count when partly used, such as the Sack of Clay for clay floors (dirt, grass, gravel and sand floors are charged by uses, so partly used sacks work); tools and parts an admin sets on the Per item tab must be brand new (full condition, head and sharpness). Ordinary materials such as Planks and Steel Rods count as usual.
[*] [b]Prices set by the server[/b]: admins can set a tile's materials and skill, and the details say "The server admin set this item's materials or skill.", see Admin panel.
[*] [b]Box of Nails[/b]: when you are short of nails, a Box of Nails in your inventory is opened and the leftovers go back into your inventory.
[/list]
=== 🧰 Tools and XP
[h3]Tools[/h3]
[list]
[*] [b]Tiles with dismantle materials[/b]: carry the main tool vanilla uses to dismantle the first material, for example a hammer for brick.
[*] [b]When that tool is the Welding Torch[/b]: you also need a Welder Mask.
[*] [b]Tiles without dismantle materials[/b]: see the table.
[/list]
[table]
[tr][th]Tiles without dismantle materials[/th][th]Tools to carry[/th][/tr]
[tr][td]Wood, and anything costed as wood[/td][td]Hammer[/td][/tr]
[tr][td]Brick, stone, concrete, ceramic and similar materials[/td][td]Mason's Trowel[/td][/tr]
[tr][td]Metal[/td][td]Welding Torch + Welder Mask[/td][/tr]
[tr][td]Lights[/td][td]Screwdriver[/td][/tr]
[tr][td]Well[/td][td]Shovel or spade + Mason's Trowel[/td][/tr]
[tr][td]Water[/td][td]Shovel or spade[/td][/tr]
[tr][td]Basement digging[/td][td]Shovel or spade (an entrance also needs the wooden stairs' tools)[/td][/tr]
[tr][td]Dirt, grass, gravel, sand and clay floors, curtains, grass and wildflowers, wall vines, fabric that only takes Sheets[/td][td]None[/td][/tr]
[/table]
[list]
[*] [b]The details decide[/b]: Tools (carry them) in the details lists exactly what to carry.
[*] [b]Furniture-style tiles[/b]: don't need the tools vanilla needs to move them.
[*] [b]Nothing wears out[/b]: tools only need to be on you, except the shovel for digging a basement, which wears down as you dig.
[*] [b]Welding Torch[/b]: uses no fuel, unless the server turns on Vanilla recipe materials.
[/list]
[h3]XP[/h3]
[list]
[*] [b]Skill levels[/b]: none needed by default; only when the server turns on Require vanilla skill levels, see Hardcore options.
[*] [b]5 XP per item[/b]: each material used gives 5 XP; then, as in vanilla, XP Boost from your occupation and traits and the XP multiplier apply, so a skill with no XP Boost gets 1/4. The details show the number before these.
[*] [b]Things that dismantle into parts[/b]: XP goes to the skill that decides in vanilla whether that material comes back.
[*] [b]Examples[/b]: Scrap Electronics and Electrical Wire give Electrical, Steel Sheet - Small gives Welding, Brick gives Masonry, Plank and Nails give Carpentry; materials that vanilla dismantling ties to a passive skill such as Strength or Fitness (Stone, for example) give none.
[*] [b]Everything else goes by material[/b]: wood gives Carpentry, masonry gives Masonry, metal gives Welding.
[*] [b]Dirt, grass, gravel, sand and clay floors, Stone, and the Sheets that rugs, fabric furniture and other fabric things cost[/b]: no XP. The extra Sheet a carpet floor tile you can pick up costs still gives Carpentry.
[*] [b]Higher skill, less XP[/b]: for things vanilla dismantling can give back, the higher your level in that skill, the better your chance of getting the material back, so building gives less XP, and none once you would always get everything back.
[*] [b]Things you dismantle with Build Anything[/b]: skill level doesn't matter, and XP follows the average number of items you don't get back.
[*] [b]How it's counted[/b]: paying N of a material gives 5×(N−1)÷2, and paying 1 gives none.
[*] [b]The extra Scrap Electronics for electrical things[/b]: never comes back, so it always gives XP.
[*] [b]Things that always come back in full[/b]: no XP, for example sandbag walls.
[*] [b]Materials two skills share[/b]: a material that two skills share in vanilla dismantling gives no XP.
[*] [b]Nothing paid[/b]: no XP for materials you didn't actually pay, for example with the build cheat on.
[/list]
=== 🧰 Hardcore options
Two sandbox options, both off by default, and you can turn on just one. Change them on the Minidoracat Build Anything page of the sandbox settings, or in game on the Rules page of the Manage panel.
[h3]Require vanilla skill levels[/h3]
[list]
[*] [b]Which level[/b]: each item needs the skill level of the matching vanilla recipe, see the table.
[*] [b]Which skill[/b]: follows the kind of material it is costed as, so anything costed as wood needs Carpentry and anything made of metal needs Welding; appliances count as furniture and need Carpentry by weight.
[*] [b]No skill needed[/b]: wall-mounted objects, window fittings, overlays, curtains, fabric that only takes Sheets, lights, floor overlays (half-tile floors included), water and basements (entrances and Dig Basement Tile).
[*] [b]Wells and hand pumps[/b]: a well needs Masonry 4, a hand pump Welding 5.
[*] [b]Ornamental plants you can move[/b]: plants in the ground need the Agriculture level vanilla asks to move them (level 1 for most vanilla plants, 2 for a few larger ones); potted plants need none.
[*] [b]Skill too low[/b]: the cursor square turns red, and the box by the mouse and the notice say which skill and level you need.
[*] [b]Details[/b]: an extra line such as Skill: Carpentry 2, with your level and a warning when it's too low.
[*] [b]The grid[/b]: items your skill is too low for are dimmed with a warning, like items you can't afford.
[*] [b]Only what I can build[/b]: hides them too.
[*] [b]After you level up[/b]: the window updates, so there is no need to reopen it.
[*] [b]Build cheat[/b]: not affected.
[*] [b]Dismantling[/b]: still needs no skill.
[/list]
[table]
[tr][th]Kind[/th][th]Wood[/th][th]Masonry[/th][th]Metal[/th][/tr]
[tr][td]Floor[/td][td]Carpentry 1[/td][td]None[/td][td]None[/td][/tr]
[tr][td]Wall, post, window frame, door frame[/td][td]Carpentry 2[/td][td]Masonry 2[/td][td]Welding 3[/td][/tr]
[tr][td]Fence[/td][td]Carpentry 3[/td][td]Masonry 5[/td][td]Welding 3[/td][/tr]
[tr][td]Door[/td][td]Carpentry 3[/td][td]As wood[/td][td]Welding 3[/td][/tr]
[tr][td]Window[/td][td]Carpentry 5[/td][td]As wood[/td][td]As wood[/td][/tr]
[tr][td]Stairs (whole set)[/td][td]Carpentry 6[/td][td]As wood[/td][td]Welding 5[/td][/tr]
[tr][td]Roof[/td][td]Carpentry 2[/td][td]As wood[/td][td]As wood[/td][/tr]
[tr][td]Furniture, containers[/td][td]By carry weight: up to 2 kg Carpentry 1, up to 5 kg 3, heavier 5[/td][td]Mainly scraps into brick or stone: Masonry 1, 3 or 5 by carry weight; otherwise as wood[/td][td]Welding 3[/td][/tr]
[tr][td]Solid objects[/td][td]By carry weight, Carpentry 1, 3 or 5[/td][td]By carry weight, Masonry 1, 3 or 5[/td][td]Welding 3[/td][/tr]
[/table]
[h3]Vanilla recipe materials[/h3]
[list]
[*] [b]Extra consumables[/b]: items also use up the consumables of the matching vanilla recipe, counted in uses, see the table; wood needs none.
[*] [b]Masonry[/b]: clay cement or concrete, 4 uses per bucket.
[*] [b]Metal[/b]: Welding Torch fuel (10 uses per torch) and Welding Rods (20 uses per pack).
[*] [b]Stone walls[/b]: take Stone Block in both modes (see Materials); with this option on they also take clay cement or concrete as in the table.
[*] [b]Where they come from[/b]: your inventory first, then the ground next to you, then nearby containers.
[*] [b]Empty buckets[/b]: turn back into empty buckets as in vanilla.
[*] [b]Details[/b]: consumables are shown as have / need uses.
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
[tr][td]Door[/td][td]None[/td][td]4 + 4 uses[/td][/tr]
[tr][td]Stairs (whole set)[/td][td]None[/td][td]4 + 4 uses[/td][/tr]
[tr][td]Shopfront and escalator glass walls[/td][td]None[/td][td]1 + 2 uses[/td][/tr]
[tr][td]Well[/td][td]4 uses[/td][td]None[/td][/tr]
[tr][td]Hand pump[/td][td]None[/td][td]4 + 4 uses[/td][/tr]
[/table]
=== 🧰 Switches and wiring
[h3]Automatic wiring[/h3]
[list]
[*] [b]A switch in a closed room[/b]: when the conditions are met it tries to wire the lights in that room, and a notice says how many.
[*] [b]Closed room[/b]: an enclosed area of at most 400 squares.
[*] [b]Which lights[/b]: lights on the same level within 16 tiles of the switch.
[*] [b]Two-way[/b]: place a second switch in the same room and the two share one circuit, so either one switches the whole row of lights.
[*] [b]Full room circuit[/b]: a new switch isn't added to it, and a notice says why; wire lights placed later by hand (right-click a switch, Wiring...).
[*] [b]Lights placed later[/b]: when the room has only one group of switches, lights placed in it later are wired too when possible.
[*] [b]When it doesn't wire[/b]: several groups of switches in the room, a full circuit, too far from the switch, or no permission, with a notice saying why.
[*] [b]Too big or not closed[/b]: placing a switch there gives a This isn't a closed room notice, so wire it by hand.
[*] [b]Below ground[/b]: basements dug with this tool, basements from the map and basements dug with Basement Building wire lights automatically like regular rooms (up to 400 tiles per room). Other underground tiles with no room don't, and placing a switch there gives the same This isn't a closed room notice; right-click the switch, choose Build Anything > Wiring... and click the lights one by one in wiring mode.
[*] [b]When there is no notice[/b]: a light placed somewhere not closed, or with no switch within 16 tiles on the same level, is not wired and no notice appears.
[*] [b]If it doesn't wire[/b]: wire it by hand, see the next section.
[/list]
[h3]Wiring by hand[/h3]
{{img:08-wiring-en.jpg}}
[list]
[*] [b]Open wiring mode[/b]: right-click the switch and choose Build Anything > Wiring...; the wiring panel opens on the right side of the screen.
[*] [b]Outline colours and icons[/b]: green is this switch, yellow a wired light, white a light you can wire, grey a light on another switch. Each also gets an icon: a plug for this switch, a tick for wired, a plus for one you can wire, a lock for another circuit. The panel legend shows the same icons.
[*] [b]Which one is picked[/b]: point at the image of a light or switch (a lamp head or a wall light counts) to pick it, and its square lights up; when you aren't pointing at anything you can wire, the square under the mouse is grey.
[*] [b]Click a light[/b]: adds or removes it.
[*] [b]Lights on another circuit[/b]: clicking one moves it over.
[*] [b]Click another switch[/b]: makes it two-way, and its whole circuit joins.
[*] [b]Click a wired switch[/b]: takes it off.
[*] [b]Several on one square[/b]: when their images overlap, or you point at that square's floor, click again for the next one; the panel shows which one of how many.
[*] [b]Panel buttons[/b]: Wire this room, Unwire all, Done. Unwire all is red and asks "Unwire every light on this circuit (N)?" first; once unwired you have to wire them back one by one, and it can't be undone.
[*] [b]Leave[/b]: Esc or right-click.
[*] [b]Lights you can wire[/b]: lights built with Build Anything, and movable lights.
[*] [b]Switches you can wire[/b]: only those built with Build Anything.
[/list]
[h3]From the light's side[/h3]
{{img:09-light-menu-en.jpg}}
[list]
[*] [b]Right-click a light[/b]: choose Build Anything > Circuit, and the submenu says Switches controlling it: N or Not wired to a switch.
[*] [b]Which switches[/b]: hover Switches controlling it: N to outline them.
[*] [b]Unwire[/b]: the light switches on its own again. When the light isn't wired, the options show "(unavailable)".
[*] [b]Open wiring mode[/b]: also available in the submenu.
[/list]
[h3]Limits and permissions[/h3]
[list]
[*] [b]One circuit[/b]: up to 4 switches; the light limit is set by the server (16 by default, up to 64), and a two-tile light counts as two.
[*] [b]When the limit is lowered[/b]: circuits already wired still switch and can be unwired, but take no new lights until they're under the limit.
[*] [b]Distance[/b]: switches and lights must be within 16 tiles across and 2 levels of each other.
[*] [b]Build permission[/b]: needed on every square the wiring touches, and if any square fails, nothing is wired.
[*] [b]Which squares count[/b]: each tile of a two-tile light, and the other switch's whole circuit when you join two switches.
[*] [b]Someone else's safehouse[/b]: lights there can't be wired or unwired.
[*] [b]A circuit with no switches left[/b]: is deleted, and its lights stay as they are.
[*] [b]With Enable building off[/b]: nobody can wire, but built lights and switches still work.
[*] [b]With Admins only[/b]: ordinary players can't wire, but admins can.
[/list]
=== 🧰 Dismantling
{{img:10-dismantle-en.jpg}}
[h3]Right-click Build Anything > Dismantle[/h3]
[list]
[*] [b]What it removes[/b]: walls, floors, floor overlays, roofs, stairs, ramps, garage doors and double doors built with Build Anything, plus furniture and lights that can't be moved; it also fills back water you dug.
[*] [b]What it can't remove[/b]: things built in vanilla or other ways, and what the map already had, aren't listed under Dismantle: name. Pick those up, disassemble them or smash them as in vanilla, or box them with Dismantle an area below to queue them in one go.
[*] [b]How[/b]: right-click and choose Build Anything > Dismantle: name. The piece lights up while you hover the option; your character walks over, and a notice says what came back.
[*] [b]Things for vanilla removal[/b]: things you built with Build Anything that vanilla picks up or disassembles still show in the menu with "(can't dismantle)" after the name, and hovering says how to remove them.
[*] [b]Tools[/b]: the same as for building.
[*] [b]Materials back[/b]: between 1 and all of each material, dropped at your feet.
[*] [b]Consumables[/b]: clay cement, torch fuel and welding rods used by Vanilla recipe materials don't come back.
[*] [b]Skill[/b]: dismantling needs no skill, even with Require vanilla skill levels on.
[*] [b]XP[/b]: dismantling gives none.
[*] [b]Stairs[/b]: all three steps go together, and materials come back once.
[*] [b]Garage doors and double doors[/b]: the whole set goes together, and materials come back once; not while a piece isn't loaded yet or is missing. The tools needed go by the pieces that are actually there.
[*] [b]Stair landing[/b]: the landing added with the stairs goes too, unless something is on it or a ramp leads up to it.
[*] [b]Ramps[/b]: the whole set goes and materials come back once; the landing stays while something is on it or another ramp or stairs still lead up to it. It can't be dismantled while a piece is unloaded; a set with a missing piece still comes down but returns nothing.
[*] [b]Multi-tile furniture[/b]: goes as one piece.
[*] [b]Ground floors[/b]: turn back into dirt.
[*] [b]Built with the build cheat[/b]: no materials back.
[*] [b]Light bulbs[/b]: dismantling an immovable light with Build Anything returns the bulb only if it is still in the light.
[*] [b]Lights built in 0.5.0 or earlier[/b]: no bulb was charged then, so none comes back.
[*] [b]Lights taken apart with vanilla Disassemble[/b]: as in vanilla, the bulb doesn't come back.
[/list]
[h3]Dismantle an area[/h3]
[list]
[*] [b]How[/b]: right-click any square and choose Build Anything > Dismantle an area..., hold the left button and drag a rectangle, then release to get a confirmation panel; right-click cancels.
[*] [b]Range[/b]: the level you stand on, plus the roof and ceilings right above it.
[*] [b]Two levels at once[/b]: standing downstairs, box the roof and ceilings, or box a second-floor floor and the things on it that Build Anything dismantles, and it all comes down in one go. Furniture taken apart the vanilla way drops its parts on the floor, so box that floor tile again after picking them up.
[*] [b]Confirmation panel[/b]: two parts. The top lists what Build Anything built, how many of each kind, with boxes you can untick; the bottom covers things built in vanilla or other ways and what the map already had, with two boxes, Vanilla disassemble and Sledgehammer, both unticked by default. It also shows how many will be skipped and why, and how many need vanilla Pick Up. Nothing happens until you press Dismantle (N). When the text and boxes don't fit, that part scrolls, and Cancel and Dismantle (N) stay at the bottom.
[*] [b]Vanilla disassemble[/b]: your character walks over and disassembles each one the vanilla way, with vanilla time, tools, skills and returns; the panel lists missing tools. Things you built whose details say "Vanilla dismantle" go this way too.
[*] [b]Sledgehammer[/b]: needs a sledgehammer, smashes as in vanilla and returns nothing. Single doors, windows and curtains you built with Build Anything are queued here too. When the server doesn't allow sledgehammers, or only inside your own safehouse, the panel says so and those are skipped. As in vanilla, only tiles you can see are smashed: things behind a wall aren't listed, so walk closer until you can see them and select again.
[*] [b]A window in a wall[/b]: when the box takes a wall and a window in it, the window is smashed first and the wall waits; the notice says part of it is left, so select the area again to continue.
[*] [b]Vanilla things and safehouses[/b]: vanilla rules apply, so you can't disassemble or smash things in someone else's safehouse.
[*] [b]Order[/b]: hanging things and furniture first, then walls, then roofs and floors last.
[*] [b]At most[/b]: both parts together share the same limit as building (32 by default); select again for the rest.
[*] [b]What can't be dismantled[/b]: is skipped and the next one goes ahead; the final notice says how many were dismantled, what came back and what was kept and why.
[*] [b]Stopping[/b]: walking away, pressing Esc or being interrupted stops it, and the notice says how many were done; select the area again to continue.
[/list]
[h3]Before you dismantle[/h3]
[list]
[*] [b]Containers[/b]: empty them first.
[*] [b]Door and window frames[/b]: take off the door, window or boards first.
[*] [b]Upper floors[/b]: move what is on them first.
[*] [b]A floor the stairs lead up to[/b]: dismantle the stairs first.
[*] [b]Safehouses[/b]: you can't dismantle in someone else's safehouse. If you're a member without build rights, the Dismantle line is greyed out and hovering it says why; if you're not a member, the game doesn't let you interact with things in there, so the right-click menu has no Build Anything entry.
[/list]
[h3]Removal line in the details[/h3]
[table]
[tr][th]Details say[/th][th]How it comes off[/th][/tr]
[tr][td]Pick it up as usual (it can be moved)[/td][td]Pick it up as in vanilla[/td][/tr]
[tr][td]Vanilla dismantle, returns part of the materials[/td][td]Disassemble it as in vanilla[/td][/tr]
[tr][td]Right-click "Build Anything > Dismantle", which returns between 1 and all of each material[/td][td]Dismantle it with Build Anything[/td][/tr]
[tr][td]Vanilla "Remove curtains", returns 1 sheet[/td][td]Take the curtain down as in vanilla; with Sledgehammer ticked, Dismantle an area smashes it for nothing[/td][/tr]
[tr][td]Only by smashing with a sledgehammer. No materials back.[/td][td]For example doors and windows that can't be moved (not garage or double doors, see above); with Sledgehammer ticked, Dismantle an area queues them too[/td][/tr]
[tr][td]Removal: fill dug ground back in with "Fill Basement Tile". Plain dug tiles give no materials back; the entrance stairs refund like dismantling.[/td][td]Basements, see Filling back in under Basements[/td][/tr]
[/table]
=== 🧰 Blueprints: planning
Draw a whole building on the ground as a blueprint first (only a ghost, nothing is charged), then build from it, save it or share it with friends. A blueprint only shows on your own screen; other players can't see it.
{{img:18-plan-en.jpg}}
[h3]Start planning[/h3]
[list]
[*] [b]Open[/b]: press Plan in the build window, or New blank blueprint in the library. The Plan Blueprint toolbar appears at the top of the screen, and you can drag it elsewhere. Starting from Edit in the blueprint panel or from New blank blueprint opens the build window for you, so you can pick items.
[*] [b]Draw[/b]: pick items in the window and click or drag rows as usual; what you place is only added to the blueprint as a pale purple ghost, not built and not charged. The box by the mouse says "Planning: release to add N pieces to the blueprint".
[*] [b]Pick something else[/b]: the quick pick bar and the eyedropper work as usual.
[*] [b]Build recipes[/b]: recipes can be drawn in too, ignoring materials, tools and skill; only the terrain can block them. Recipe facilities show whether they can be built while you plan: any blocked square shows can't build, someone standing there shows Occupied, and inside someone else's safehouse shows can't build; when building from the blueprint, it only counts as built once every square is there. Wall paint, wallpaper and plaster can't be added to a blueprint.
[*] [b]Multi-tile things[/b]: multi-tile recipe facilities (drying racks, charcoal kilns and so on), multi-tile furniture, double doors and garage doors are drawn whole in the plan.
[*] [b]Finish[/b]: press Done on the toolbar, or Plan in the window again; the blueprint is saved and the blueprint panel opens. If a saved blueprint was changed, you're asked how to save it first, see Limits and saving. To drop this round of changes, press Cancel.
[*] [b]One at a time[/b]: only one blueprint can be on the ground.
[*] [b]Floors in one cell[/b]: a cell holds only one floor per level; the later one replaces the earlier one, with a notice saying how many were removed. Older blueprints keep only the later floor when loaded.
[*] [b]A whole roof[/b]: select a sloped roof and press Roof helper, then drag an area to add the whole roof to the blueprint, see Blueprints: Roof Helper.
[/list]
[h3]Toolbar[/h3]
[list]
[*] [b]Draw, Select, Erase[/b]: switch the tool; the one in use is lit.
[*] [b]Undo, Redo[/b]: Ctrl+Z and Ctrl+Y by default, up to 50 steps.
[*] [b]Floors[/b]: Floor down and Floor up, or PgUp/PgDn, change the floor you draw on, shown as "Level N"; floors below are faded and floors above aren't drawn.
[*] [b]Piece count[/b]: shows "N/4,096 pieces".
[*] [b]Library[/b]: opens the blueprint library.
[*] [b]Hide/Show[/b]: hides the blueprint ghost on the ground, only hides it and doesn't save; it can also have a key (Blueprint: hide/show, unbound by default).
[*] [b]Cancel[/b]: leaves planning and drops unsaved changes. A saved blueprint goes back to how and where it was last saved; one that was never saved is gone. If anything changed you're asked "Discard these changes?" first: Discard drops them, Keep planning takes you back. If the last saved version can't be read back, your changes stay and you can press Done to save them.
[*] [b]Done[/b]: saves, closes the toolbar and opens the blueprint panel; if a saved blueprint was changed, you're asked how to save it first. Closing the toolbar with its X does the same.
[/list]
[h3]Select and erase[/h3]
[list]
[*] [b]Select[/b]: hold the left button and drag a box; selected pieces turn cyan and the toolbar gets another row: Move, Rotate 90°, Copy, Delete, Save as new. Hold Shift to include every floor. Catching any square of a multi-tile thing selects the whole thing.
[*] [b]Move, Copy[/b]: the selected pieces follow the mouse; click to drop, R to rotate 90°, right-click to cancel. What you drop matches the ghost; if some pieces can't turn, a notice says so as soon as you press R.
[*] [b]Copy in a row[/b]: after pressing Copy, hold the left button where you want the copy and drag sideways; copies line up one after another along whichever way you dragged further (east-west or north-south), spaced by the width of the selection. Every copy shows a ghost, and the tooltip shows how many copies and pieces.
[*] [b]Dropping the row[/b]: release to drop them all at once as one step; one Undo removes the whole row. The number of copies is capped to what fits (64 tiles per side, 4,096 pieces); a single click still drops one copy.
[*] [b]Rotate 90°[/b]: turns around the area the selection actually covers, and four turns bring it back where it was. Walls, doors and windows (including recipe-built walls, doors and double doors) move to the matching edge; furniture with only two facings switches between them; stairs climbing west turn to climb north. Wall corners, stairs climbing north (the game has no stairs climbing east or south) and things with no other facing can't turn and keep their facing, and a notice says how many.
[*] [b]Delete[/b]: the Delete button or the Delete key.
[*] [b]Save as new[/b]: type a name to save the selected pieces as a new blueprint in the same place.
[*] [b]Erase[/b]: hold the left button and drag a box to erase the pieces in it, again as often as you like; right-click to stop.
[/list]
[h3]Limits and saving[/h3]
[list]
[*] [b]Size[/b]: up to 64 tiles per side, 4 floors and 4,096 pieces. Going over shows a notice with the reason when you release, and nothing is added.
[*] [b]When it saves[/b]: on Done, Save, Put away and when you place it; a blueprint that was never saved also saves first when you press Move in the panel while planning. If the game crashes in between, the unsaved part is lost. If it can't save, the blueprint stays and a notice asks you to check your disk space; Put away, Done, Move and swapping blueprints wait until it can save.
[*] [b]Overwrite or save as new[/b]: when a blueprint already in your library was changed while planning (changing something and undoing it back still counts), pressing Done, closing the toolbar, pressing Plan in the build window or Save in the blueprint panel first asks: Overwrite, Save as new or Cancel. Save as new asks for a name and saves a new blueprint; the one on the ground becomes the new one, and the original is left as it was.
[*] [b]Halfway through[/b]: while a saved blueprint has unsaved changes, pressing Move or Put away in the blueprint panel, Place in the library or Import, or New blank blueprint asks first: Overwrite, Save as new, or Cancel. The first two save and then carry on; Cancel does nothing and you stay in planning. Put away, swapping the one on the ground and New blank blueprint already ask once whether to go ahead; the save question comes after you confirm. If you erased everything, only Overwrite and Cancel are offered; if it can't save, it doesn't carry on.
[/list]
=== 🧰 Blueprints: Roof Helper
Pick a sloped roof, drag over the house's footprint on the ground, and the whole roof is added to the blueprint at once. Then build from the blueprint or follow it yourself.
[h3]Opening it[/h3]
[list]
[*] [b]How[/b]: select a sloped roof piece in the build window; the Full set button in the details becomes Roof helper and is the main button (icon only in a narrow window). Press it to open the Roof Helper panel. To place pieces one at a time, press Build piece by piece.
[*] [b]Which roofs[/b]: any sloped roof has the button, but only 30-degree and 45-degree sets that can be recognized as a full set can use it. For sets that can't form a whole roof, or whose tiles are disabled by the server (for example 30-degree sets when the server turns ceilings off), it's greyed out and the details say why. Right after you join a game, the button may take a moment to appear.
[*] [b]Using ShowRoof[/b]: leave it on to select vanilla sloped roofs and build from existing blueprints. If only the ceiling was built, build from the same blueprint again. Nearby sloped roofs on your level stay visible except in split-screen, where they fade as usual. Your settings still control roofs above you.
[*] [b]Planning turns on[/b]: if you aren't planning yet, pressing it starts planning, and the roof goes one level above the one you stand on by default.
[/list]
[h3]The panel[/h3]
<!-- 圖：拖到一半的 30 度雙斜 4×5 預覽，右上是屋頂助手面板 -->
{{img:24-roof-helper-en.jpg}}
[list]
[*] [b]Shape[/b]: a row of shape buttons: Gable, Hip or Shed; 45-degree sets also have Flat. The shape is picked only here.
[*] [b]Direction[/b]: for Gable, pick Ridge east-west or Ridge north-south; for Shed, pick which way the low side faces: all four for 30-degree sets, only south or east for 45-degree sets.
[*] [b]Gable walls[/b]: pick a wall set from Gable Walls to close the triangles at both ends of the roof; the default is None. Only Gable and Shed roofs get gable walls: with Hip or Flat the list is disabled, and your pick is kept for when you switch back. If that set isn't a complete gable set or its pitch doesn't match the roof, it goes back to None and says why; while the gable tiles are still loading, the panel asks you to wait before dragging.
[*] [b]Full walls under the gable[/b]: with gable walls on, the middle of a 45-degree roof spanning 7 tiles or more, and the sides of a Shed roof where it steps up a level, get full walls copied from the house wall one level down on that edge, in the same color as the house. Where no house wall can be found along the whole edge, those tiles are left empty, and the panel and a notice say how many you need to wall yourself.
[*] [b]Layout[/b]: the level and Roof display are at the top, the shape, direction, gable walls and notes in the middle (they scroll on a short screen), and the buttons that act, such as Build from blueprint, stay at the bottom.
[*] [b]Floor[/b]: the top of the panel says "Roof on Level N"; change it with + and -. Roof pieces rest on the walls right below them, so on a taller house raise it to one level above the top walls (support rules: "Roofs" under Rules for each kind: stairs, ramps and roofs).
[*] [b]Three steps[/b]: the panel lists them: drag over the house's footprint; let go to add it to the blueprint as one batch (not built yet, one Undo removes it); press Build from blueprint to pay and build.
[*] [b]Drag an area[/b]: hold the left mouse button and drag over the house's footprint; every roof piece is drawn as a ghost, and the box by the mouse shows the shape, size, piece count and level. If the whole roof is already in the blueprint, it says so instead.
[*] [b]Walls all around[/b]: if that level has walls all around the area, letting go first asks whether to Move to the level above or Keep on this level; a gamepad can pick too.
[*] [b]Build from blueprint[/b]: planning started by the Roof Helper ends when you let go, and the panel shows Build from blueprint; once building starts, the panel closes. The button builds only the blueprint you just added; if it was swapped, changed or moved, it says why and goes away.
[*] [b]Blueprint already had pieces[/b]: letting go ends planning, the panel gives the blueprint's total piece count, and the blueprint panel opens so you decide there.
[*] [b]Already planning[/b]: you stay in planning, and a notice gives the piece count and what to do next: put the materials in a supply box and press Build from blueprint.
[*] [b]Taking it back[/b]: one planning Undo (Ctrl+Z) removes the whole roof.
[/list]
[h3]Rules[/h3]
<!-- 圖：照圖蓋完成的雙斜屋頂加山牆 -->
{{img:25-roof-result-en.jpg}}
[list]
[*] [b]Area size[/b]: at least 2 tiles per side. 30-degree Gable and Hip roofs span up to 11 tiles; 45-degree sets without flat tops span up to 6.
[*] [b]Ceilings[/b]: 30-degree and 45-degree sloped roofs get a ceiling tile under every tile, which an enclosed room needs to count as indoors and stay dry; tiles that already have a floor on the roof's level, or a floor in the blueprint, get none. That means more pieces and materials: a 30-degree roof has twice as many pieces as tiles (for example 96 for a 6×8 Gable, not counting gable walls), and a 45-degree 6×4 Gable has 36 and a 5×5 Hip 40.
[*] [b]45-degree roofs[/b]: only the south and east slopes are drawn; add gable walls to close the sides.
[*] [b]45-degree Hip roofs[/b]: for sets without half tiles, the short side must be even, or 7 tiles or more.
[*] [b]When it can't be added[/b]: going past the blueprint limits (64 tiles per side, 4 floors, 4,096 pieces) or needing tiles the server turned off shows a notice with the reason, and nothing is added.
[*] [b]Gamepad[/b]: dragging an area needs a mouse.
[/list]
=== 🧰 Blueprints: placing and the blueprint panel
{{img:19-plan-panel-en.jpg}}
[h3]Placing on the ground[/h3]
[list]
[*] [b]From the library[/b]: pick one and press Place; the build window closes and the whole blueprint follows the mouse; R (LB/RB on a gamepad) rotates 90°, a click places it, right-click (B) cancels.
[*] [b]Outline of the whole blueprint[/b]: while placing, a line around the whole blueprint shows its extent, counting multi-tile furniture, garage doors and build recipes, and it turns when you rotate. A large blueprint only draws the pieces near the mouse, so the outline shows how much ground it takes.
[*] [b]Back to original spot[/b]: when the saved position is within 100 tiles, the toolbar has Back to original spot (X on a gamepad).
[*] [b]Another one already on the ground[/b]: you're asked first; the old one is saved and put away, and what's built stays. If the old one has unsaved changes from planning, after you confirm you're asked Overwrite or Save as new, and it swaps once that's saved.
[*] [b]Move[/b]: Move in the blueprint panel picks the blueprint up to place it again; right-click puts it back where it was. While planning, a blueprint that was never saved is saved first and stays in planning if it can't save; a saved blueprint with unsaved changes asks Overwrite or Save as new first, and moves once that's saved.
[*] [b]After moving[/b]: placing it or right-clicking to cancel takes you back to where you were. Moved while planning (Move in the blueprint panel, or Place in the library on the one already on the ground) goes back to planning, and the build window reopens if pressing Blueprints closed it; Move in the blueprint panel when not planning reopens the panel. Picking up another tool halfway doesn't pull you back.
[*] [b]Ghost colours[/b]: built pieces aren't drawn; the others keep their own tile colours, and the frame on the square under each piece shows its state: pale purple can be built, yellow is short on materials, red can't be built and gets a warning mark. Selected pieces are still tinted whole. Pieces waiting for nearby pieces to be built first (a roof for its walls, a door for its frame) are drawn as buildable.
[*] [b]Coming back[/b]: the blueprint is still there when you return. Every save and every server keeps its own, stored on your computer. If the blueprint file can't be opened this time, it's hidden but its spot is kept and it's read again next time you load; it's only removed when the file was deleted or damaged.
[/list]
[h3]Blueprint panel[/h3]
[list]
[*] [b]Open[/b]: press Blueprints in the build window while a blueprint is on the ground, and the build window closes; it also opens after Done or Cancel in planning.
[*] [b]Status line[/b]: pieces built out of the total, what building from the blueprint is doing, the item being built, and the reason when it stops.
[*] [b]Buttons[/b]: Build from blueprint (Pause while building, Resume once paused), Move, Edit (back to planning, and the build window opens too; while planning it works as Done), Save (asks Overwrite or Save as new when a saved blueprint was changed while planning), Library, Put away.
[*] [b]Put away[/b]: asks first, saves, then removes the blueprint from the ground; what's built stays in the world, and you can place it again from the library. If it can't save, the blueprint stays; with unsaved changes from planning, after you confirm you're asked Overwrite or Save as new, and it's put away once that's saved.
[/list]
[h3]Materials tab[/h3]
[list]
[*] [b]Materials list[/b]: what the unbuilt pieces need together, with Need, Have and Short, short ones first; tools (marked Yes or No) and build recipe materials are listed too. The header says "Counts what you carry and what is on the ground nearby, not supply boxes." With build cheat on it says no materials are used.
[*] [b]Pieces that can't be built[/b]: grouped by reason, for example short on materials, blocked, tile not available here or turned off by the server; press Show on a group and those pieces flash in the world. The grey group "Waiting for nearby pieces to be built first" needs no action: once the nearby pieces are in place, Build from blueprint carries on with them.
[*] [b]Supply boxes[/b]: lists the boxes you picked, and Remove stops using one, see Blueprints: building from a blueprint and supply boxes.
[*] [b]Enough for the whole thing?[/b]: each piece only checks itself; the materials list shows what the whole blueprint needs.
[/list]
[h3]Floor plan tab[/h3]
[list]
[*] [b]What it shows[/b]: one block per tile, coloured by the worst state on it; tiles that are short or can't be built get a frame, and your own position is marked.
[*] [b]Legend[/b]: how many pieces are built, buildable, not checked, short and can't build.
[*] [b]Levels[/b]: Level up, Level down.
[*] [b]Click a tile[/b]: its pieces flash in the world; on a gamepad, move with the D-pad and press A.
[*] [b]Very large blueprints[/b]: switch to one block per 2×2 tiles when drawing gets slow.
[/list]
[h3]When a mod is updated or removed[/h3]
[list]
[*] [b]Notice[/b]: when a mod the blueprint on the ground uses isn't enabled, lost tiles in an update, or the server turned some items off, you get one notice with the reason when you join; open the blueprint panel to see which pieces.
[*] [b]Only once[/b]: it only appears when more pieces can't be built than last time.
[/list]
=== 🧰 Blueprints: building from a blueprint and supply boxes
{{img:20-autobuild-en.jpg}}
[h3]Build from blueprint[/h3]
[list]
[*] [b]Start[/b]: press Build from blueprint in the blueprint panel, and your character walks over and builds batch by batch. Materials and XP work as when you build by hand, and the server still checks distance, safehouse, materials and skill for every piece.
[*] [b]Server owners can turn it off[/b]: with the sandbox option Allow building from blueprints off it can't start; planning, the library and the materials list still work. See Sandbox options and defaults.
[*] [b]Order[/b]: floors first, then walls, posts, door frames, window frames and fences, then stairs, doors, windows and curtains, roofs, and finally furniture and everything else; within each step, lower floors first, and apart from floors, closer pieces first. A floor one level up waits until the walls below it are built.
[*] [b]Floors row by row[/b]: starting from the corner of the blueprint area nearest to you, one row is finished before the next, going back and forth. If it stops and you press Build from blueprint again, it starts over from whichever corner is nearest to you then.
[*] [b]Very large blueprints[/b]: when sorting thousands of floor pieces takes more than 3 seconds, a short stretch near you is built first, then it goes back to the corner and continues row by row.
[*] [b]Things laid on a floor[/b]: rugs, half-tile floors and the like on the same square wait until that square's floor is built; if the floor is short on materials or can't be built, they wait too.
[*] [b]A batch[/b]: the next pieces of the same item on the same floor in the order above, up to Most items at once; each garage door is a batch of its own.
[*] [b]Build recipes[/b]: built square by square as in vanilla; skipped when materials, tools or skill are missing or it's too dark. If your character stands on any square of a multi-tile recipe facility (including the squares that only block movement and have no tile), they step aside first, then build.
[*] [b]All built[/b]: a notice says it's done, and the blueprint on the ground is put away by itself. If the blueprint can't be saved, it stays on the ground and the notice asks you to check your disk space, then press Put away in the blueprint panel.
[*] [b]What can't be built this round[/b]: pieces short on materials or skill, blocked, too far or not available here are skipped and the rest go on; when nothing more can be built, one summary says how many are left and why. Fix that and press Build from blueprint again to build only the rest.
[*] [b]Pieces two or more floors away from you[/b]: count as too far and are skipped this round; go up or down to that floor and press it again.
[*] [b]Wall paint, wallpaper and plaster[/b]: can't be built from a blueprint and are skipped.
[*] [b]A piece of a set taken down[/b]: when a ramp, garage door or double door in the blueprint is already built and one of its pieces is taken down (for example smashed with a sledgehammer) while you are nearby, the blueprint marks that piece as not built again within 5 seconds.
[*] [b]Checking a big blueprint[/b]: when you place a blueprint, get materials, the server settings change or you move away, checking which pieces can be built is spread over several frames, starting with the pieces around you. Pressing Build from blueprint right after getting materials waits for the nearby pieces to be checked instead of saying there is nothing to build.
[*] [b]Sending too fast[/b]: building from a blueprint slows itself down based on the build and dismantle requests sent in the last few seconds, counting the ones you send by hand. If the server still says it's too frequent, it waits and resends by itself, and only pauses after about 15 seconds of that.
[/list]
[h3]Pausing and stopping[/h3]
[list]
[*] [b]It pauses[/b]: when you press Pause, press Esc, walk away, attack or aim, build or dismantle something yourself (including recipes placed one at a time such as stairs, and paint, wallpaper or plaster), start editing or moving the blueprint on the ground, a zombie chases you, the game is paused, or the server refuses a whole batch. A notice says why. While planning, Build from blueprint can't be pressed; press Done first. While something you started yourself is still going, Build from blueprint doesn't start and says it's already building.
[*] [b]Carry on[/b]: once that's dealt with, press Resume to continue with the rest.
[*] [b]It stops[/b]: when you get in a vehicle, fall asleep, die, the blueprint is put away or replaced, or an admin turns building from blueprints off. Press Build from blueprint again to start on the rest.
[*] [b]What's built stays[/b]: pausing or stopping never takes anything down.
[/list]
[h3]Supply boxes[/h3]
[list]
[*] [b]Pick one[/b]: with a blueprint on the ground, right-click a crate, cupboard or other container and choose Build Anything > Use as blueprint supply box. You can pick several.
[*] [b]How it takes things[/b]: when a batch runs short, your character fetches what that batch lacks from your supply boxes. A piece's materials are taken only if the boxes together have all of them and you can carry them, piece by piece up to your carry limit; then it comes back to build. One box per trip, nearest first; boxes of nails are taken too when nails run short; dirt, gravel and sand sacks are taken by the uses needed, part-used ones too.
[*] [b]Containers you didn't pick[/b]: are never touched.
[*] [b]Stop using one[/b]: right-click it and choose Build Anything > Stop using as blueprint supply box, or press Remove on the Materials tab. Nothing inside is touched.
[*] [b]Boxes it can't use[/b]: too far or not loaded, gone, in someone else's safehouse, locked, or no free spot next to it: skipped this round. If the boxes together don't have everything a piece needs, nothing is taken for that piece. If you're carrying too much for even one piece's worth, those pieces wait; once other pieces are built and you carry less, it goes back for more. The summary says which box and why.
[*] [b]Build recipes[/b]: recipe pieces don't fetch materials from supply boxes, nor missing tools.
[*] [b]Where it's kept[/b]: the boxes you picked are kept with the blueprint on the ground, on your computer, separately for every save.
[/list]
=== 🧰 Blueprints: library, sharing and import
{{img:21-library-en.jpg}}
[h3]Blueprint library[/h3]
[list]
[*] [b]Open[/b]: press Blueprints in the build window when no blueprint is on the ground (the build window closes); the Plan Blueprint toolbar and the blueprint panel have Library too.
[*] [b]Where they are kept[/b]: each blueprint is a file on your computer, shared by every save and every server, with no limit on how many. The top of the library shows the folders: Zomboid/mod_storage/minidoracatbuilderfor42/MinidoracatBuilder/plans for yours, Zomboid/Lua/MinidoracatBuilder/plans for ones from game 42.22 and earlier. Both are listed; the first wins when a name is in both, and an old one you save again goes to the first.
[*] [b]Backups[/b]: every blueprint has a .cfg backup with the same name next to it; if saving is cut off halfway, you still get a whole version back next time you load. If a rename is cut off halfway (a disconnect or crash), the blueprint is still found next time you load.
[*] [b]File names[/b]: the file is named after the blueprint, so "Test house" is saved as "Test house.txt", and the selected blueprint shows its file name below. Characters the system can't use are dropped, and a 2, 3 and so on is added when the name is taken; if this computer can't keep names in other scripts (such as Chinese), only letters and numbers are used. Renaming renames the file too; files saved before keep their names and still load.
[*] [b]Files you put in the folder yourself[/b]: names can use letters in any script, numbers, spaces and - _ ( ); names with a full stop or other symbols, or that are too long, aren't listed, and the title row says how many files weren't listed.
[*] [b]Layout[/b]: whole-library buttons on top (New blank blueprint, Import, Capture a building) with the blueprint folders below them; the list on the left, the selected one on the right.
[*] [b]The list[/b]: Name, Pieces, Last used (plus Size and Can't build on its own page); search by name, sort by Recently used, Name or Pieces.
[*] [b]For each blueprint[/b]: select it to show Place, Share, Rename, Duplicate, Delete (asks first, with the name and piece count).
[*] [b]Narrow screens[/b]: list and details take turns: Details opens one, Back to list (or Esc, gamepad B) returns.
[*] [b]Names[/b]: up to 40 characters.
[*] [b]New blank blueprint[/b]: if a blueprint is on the ground it asks first, saves and puts that one away (built pieces stay), then opens a blank one along with the build window. If the one on the ground has unsaved changes from planning, after you confirm you're asked Overwrite or Save as new, and the blank one opens once that's saved.
[*] [b]The file of the one on the ground[/b]: renaming it renames the one on the ground; deleting it turns the one on the ground into an unsaved blueprint that gets a new file name when saved. Placing the same file again after its contents changed: if the one on the ground isn't being planned, the file's version replaces it and right-click leaves it where it was; while planning, placing it from the library moves the one on the ground (with unsaved changes you're asked Overwrite or Save as new first); placing it from Import does the same when no items were swapped, and with items swapped it asks first, and if you swap, the one on the ground is saved and put away and the new one is later saved under another file name.
[/list]
[h3]Sharing[/h3]
[list]
[*] [b]Share code[/b]: pick one and press Share; the share code is copied to the clipboard, so just paste it to your friend.
[*] [b]Share codes older versions can't read[/b]: when a blueprint has On surface pieces, its share code and file use a new format, and an older Build Anything says "This was saved by a newer version of Build Anything." Once your friend updates the mod, it reads fine. Blueprints without such pieces are unchanged and older versions still read them.
[*] [b]Include the position?[/b]: blueprints with a saved position ask first; with it, a friend on the same map can put it back in the same spot.
[*] [b]Long share codes[/b]: over 2,000 characters chat apps may cut it off, so you're told to send the file instead, with the blueprint folders shown.
[*] [b]Sending the file[/b]: send the .txt file (named after the blueprint) from your blueprint folder, and your friend puts it in theirs (the mod_storage one); the .cfg is a backup and isn't needed.
[/list]
[h3]Import[/h3]
<!-- 圖：匯入框貼上分享碼、按「檢查」後的結果 -->
{{img:22-import-en.jpg}}
[list]
[*] [b]Open[/b]: press Import in the library.
[*] [b]Paste a share code[/b]: copy the share code, then press Paste from clipboard; it says "Share code read (N characters)," and pressing it again replaces the code. If what you just copied doesn't show up, switch to another window and back to the game, then press it again. Codes that are too long can't be pasted; use the blueprint file instead.
[*] [b]Paste or type into the box[/b]: with the newer Minidoracat UI Library, the first row has a "Paste or type a share code here" box with Paste from clipboard to its right. A complete share code pasted or typed into it is read right away; a half-typed one shows no error until you press Check. A code read with Paste from clipboard also shows in the box: in full up to 200 characters, otherwise the first 60 characters followed by "...". Pasting another code after one that's already in the box switches to the new one; editing the box switches to what you type. Picking a file from the folder clears the box. Older versions of the library don't have the box.
[*] [b]From a file[/b]: put your friend's blueprint file in the blueprint folder and pick it under Or pick a file from the folder, which clears any share code read. File names follow the same rules as the library: names with a full stop or other symbols, or that are too long, aren't listed, and it says how many weren't.
[*] [b]Check[/b]: press Check to see how many pieces can be built here; a share code that's incomplete or was edited says why.
[*] [b]Pieces you can't build here[/b]: listed by reason: a mod isn't enabled (with the mod name and Workshop ID, and Open Workshop page), a mod is enabled but some tiles are gone, turned off by the server, not buildable; mods updated since the blueprint was saved are listed with both versions. Each list shows up to 30, then says how many more weren't listed.
[*] [b]Swap for...[/b]: each missing item can be swapped for one available here, all at once. Or leave them: you can still save and place it, and those pieces are marked as unbuildable.
[*] [b]Keep it[/b]: Save to library, or Place it on the ground straight away. If the one on the ground has unsaved changes from planning, Place first asks whether to Overwrite that one or Save it as new.
[*] [b]Asked before a library file is replaced[/b]: when a blueprint read from a file had items swapped with Swap for... (both Save to library and Place ask), or a share code you save to the library has the same name as exactly one blueprint there, you're asked Overwrite, Save as new or Cancel; Overwrite replaces that file, Save as new asks for a name. Otherwise it doesn't ask: an unchanged file is already in your library and isn't rewritten, and Place puts down the library's current version of it; a share code becomes a new blueprint; and a file that's being planned on the ground isn't asked about either, because it's never overwritten (see the next point).
[*] [b]When the one on the ground uses the same file[/b]: with Save to library on a blueprint whose items you swapped, if the one on the ground is fixed in place, choosing Overwrite replaces it with what you saved; if it's being planned or being moved, you aren't asked and this is saved as a new blueprint instead, and the notice gives the new name. An unchanged file follows the previous point: no file is rewritten. For Place, see The file of the one on the ground above.
[/list]
=== 🧰 Blueprints: capturing a building
{{img:23-capture-en.jpg}}
[list]
[*] [b]How[/b]: press Capture a building in the library, then hold the left button and drag a rectangle, up to 64 tiles per side; on release it reads 4 floors up from your floor. Buildings from the map and ones anyone built both work.
[*] [b]Result[/b]: how many pieces of how many kinds can be kept, and how many were left out and why; type a name and press Save Blueprint, then place it from the library.
[*] [b]Choosing floors[/b]: when two or more floors in the area have something on them, the result lists each floor with how many pieces were read, all ticked. Untick one and the piece count and reasons update right away; only the ticked floors are saved.
[*] [b]Keeping only upper floors[/b]: the lowest ticked floor becomes floor 1 of the blueprint, and unticked floors in between stay empty; with only upper floors ticked, the landing at the top of the stairs is kept as a regular floor.
[*] [b]Left out[/b]: things turned off on this server, fixtures with special functions, trees, plants and crops, natural ground (grass, dirt), multi-tile objects sticking out of the area, and tiles Build Anything can't build; items on the ground, what's inside containers, vehicles and corpses aren't kept either.
[*] [b]Landings from ramps and stairs[/b]: when a whole ramp or staircase is inside the area, its landing isn't kept separately, and the ramp or stairs add it again when built from the blueprint; when only the top part is inside, the landing is kept as a regular floor.
[*] [b]Over 4,096 pieces[/b]: only part is kept; select a smaller area and save it in parts to keep everything.
[*] [b]Garage doors that are too wide[/b]: kept anyway, but if they are wider than this server allows in one build they can't be built here; servers with a higher limit can build them.
[*] [b]Reading goes wrong[/b]: a notice says so and nothing is saved; select a different area and try again.
[*] [b]Gamepad[/b]: selecting an area needs a mouse.
[/list]
=== 🧰 Gamepad
[h3]Build window[/h3]
[list]
[*] [b]Tabs[/b]: LB/RB.
[*] [b]Pick[/b]: move with the D-pad, A selects (the cell gets a yellow frame and a tick), A again starts building.
[*] [b]Favorite[/b]: Y adds it to favorites.
[*] [b]Scroll the details[/b]: right stick. In a narrow window, press A to select a tile, then D-pad down to highlight Details and A to open it. Scroll with up/down. B returns to the tile; press B again to close.
[*] [b]Close[/b]: B.
[/list]
[h3]Placing[/h3]
[list]
[*] [b]Rotate[/b]: LB/RB.
[*] [b]Build[/b]: A.
[*] [b]Cancel[/b]: B.
[*] [b]Changing level[/b]: for roofs, floors, and walls, fences, posts, door frames, window frames, doors and windows, X switches between one level up and this level.
[*] [b]Rows, areas and Dismantle an area[/b]: mouse only; with a gamepad you build one tile and dismantle one piece at a time, and garage doors are 2 tiles wide. The build window hides the Remove area button when you use a gamepad.
[*] [b]Quick pick bar[/b]: press the right stick (R3) to move into the bar (it opens first if folded), A to switch to that item, B to go back to the cursor; press R3 again in the bar to fold it and go back to the cursor.
[/list]
[h3]Blueprints[/h3]
[list]
[*] [b]Select and erase in planning[/b]: A sets the first corner, A again sets the other; B stops.
[*] [b]Placing on the ground[/b]: LB/RB rotate 90°, A places, X goes back to the original spot, B cancels.
[*] [b]Copy in planning[/b]: one copy at a time; it can't be dragged into a row.
[*] [b]Blueprint panel[/b]: LB/RB switch tabs; on the floor plan, move with the D-pad and press A to see where that tile's pieces are.
[*] [b]Capture a building[/b]: mouse only.
[*] [b]Roof Helper[/b]: dragging an area needs a mouse.
[/list]
[h3]Wiring mode[/h3]
[list]
[*] [b]Add or remove[/b]: A.
[*] [b]Wire this room[/b]: X.
[*] [b]Leave[/b]: B.
[/list]
=== ⚙️ Admin panel
{{img:14-admin-en.jpg}}
Players who can change sandbox options can decide in game what every player can build. The panel changes the sandbox options in the next chapter.
[h3]Opening it[/h3]
[list]
[*] [b]Who sees it[/b]: players who can change sandbox options, that is admins in multiplayer and the host of a game hosted from the game, and you yourself in singleplayer.
[*] [b]Where[/b]: the Manage button at the far right of the Blueprints / Remove area row in the Build Anything window.
[/list]
[h3]Five pages[/h3]
[list]
[*] [b]Kinds[/b]: set each of the 27 kinds, such as floors, walls, posts, ramps and furniture, to Everyone, Admins only or Off. Wells and Hand Pumps, Water, Basements and Trees are off by default; the others are Everyone. The well row ends in Endless water or Finite water, following the switch on the Rules page.
[*] [b]Why do the counts differ?[/b] The admin panel includes disabled tiles so you can re-enable them. The build window counts available tiles from the selected source plus recipes visible to this player. Open the category list or hover over a shortened kind name to see the breakdown.
[*] [b]Sources[/b]: set all tiles from a mod to Everyone, Admins only or Off.
[*] [b]Tilesets[/b]: set each tileset to Everyone, Admins only or Off, and filter the list with the box at the top; tilesets you don't change follow Other tilesets (Everyone / Admins only) at the top.
[*] [b]Per item[/b]: settings for a single tile, see Per item below.
[*] [b]Rules[/b]: the sixteen rules from the sandbox page: Enable building, Who can build, Where players can build, Who can fill basements, Maximum build distance, Most items at once, Most pieces per tile, Material cost multiplier, Require vanilla skill levels, Vanilla recipe materials, Zombies can't break builds, Zombies can't break doors, Container capacity multiplier, Finite water in new wells, Allow building from blueprints and Most lights per circuit.
[*] [b]Server records[/b]: at the bottom of the Rules page, how many entries, files and how much space each of the server's five records uses (Floors and water; Floor and wall overlays; Lights, appliances, stair landings, garage doors and double doors; Circuits; Basements). When a file gets too big, the server moves on to the next one by itself.
[/list]
[h3]Who can build[/h3]
[list]
[*] [b]Everyone[/b]: as usual.
[*] [b]Admins only[/b]: only players allowed to use the build cheat can build it; other players still see it in the catalog, dimmed with a lock, and the details say only admins can build it.
[*] [b]Off[/b]: nobody can build it.
[*] [b]Which one wins[/b]: anything set to Off stays off; otherwise Who can build on the Per item page comes first, then the strictest of kind, source and tileset.
[*] [b]Opening only a few tilesets[/b]: set Other tilesets to Admins only, then set the ones you want to Everyone; tile packs installed later aren't opened to players automatically.
[*] [b]Strict servers[/b]: set Where players can build on the Rules page to Own safehouses only, and players can build only inside their own safehouses, not on public roads or unclaimed land.
[*] [b]UI framework[/b]: the three choices on Kinds and Sources, and picking from the item list on Per item, need the latest Minidoracat UI Library; older versions show only a switch, and materials must be typed as item IDs.
[/list]
[h3]Per item[/h3]
[list]
[*] [b]Adding one[/b]: type a name, tile name or tileset in "Search for a tile to add or change" and click a result; entries you've set are listed below, click one to change or delete it.
[*] [b]Who can build[/b]: No separate setting (follows kind, source and tileset), Everyone, Admins only or Off. A tile set to Off is dimmed with a lock in the players' catalog.
[*] [b]Skill[/b]: Automatic, or one skill and a level (0–10), required only with Require vanilla skill levels on.
[*] [b]Materials[/b]: press Change materials, up to 6 kinds at 1–100 each, using Pick from the item list or typing the full item ID (for example Base.Plank). Amounts are multiplied by the material cost multiplier and can't be less than what is charged even at multiplier 0 (mostly what dismantling gives back; the sack for clay floors); tools and consumables (including the sack use for dirt, grass, gravel and sand floors) stay automatic; for those four floors the materials can't list that same sack (it's charged by uses, never as a whole sack on top). If an item isn't loaded or the amount is below that, the materials of that entry are ignored and the automatic price applies; who can build and the skill still apply.
[*] [b]Mistakes[/b]: shown with the reason as you type; the server skips a bad entry entirely, except that unloaded items or wrong amounts in the materials (out of range, too many kinds, below the minimum) are handled as above.
[*] [b]Room left[/b]: the top shows about how many more entries fit. All per-item settings are stored in one sandbox option, up to 32,000 bytes.
[*] [b]Multi-tile items[/b]: multi-tile furniture, stairs and door sets can only be set on the tile the catalog lists; other facings follow that tile.
[*] [b]What players see[/b]: the details say "The server admin set this item's materials or skill."
[/list]
[h3]Applying[/h3]
[list]
[*] [b]Change, then apply[/b]: your changes stay in the panel until you press Apply, and Revert drops changes not applied yet; when there are any, Revert asks first and says how many.
[*] [b]Closing and reopening[/b]: changes not applied yet are kept until you press Revert.
[*] [b]After applying[/b]: the server saves them, and every player's Build Anything follows within a few seconds.
[*] [b]Changes by other admins[/b]: changes you have already received are kept; if two admins press Apply at almost the same time, the later one overwrites the earlier one.
[*] [b]If the server doesn't apply them[/b]: the panel says why, and Try again sends them again.
[*] [b]Kinds turned off[/b]: players can't see or build them, and things already built stay and can still be dismantled.
[*] [b]Sources and tilesets turned off[/b]: players can't see or build those tiles. The three basement digging items aren't affected by these two pages; only the Basements kind on the Kinds page counts.
[*] [b]The base game[/b]: can't be turned off as a whole, so turn off its tilesets or kinds instead.
[/list]
[h3]Shortcuts in the details[/h3]
[list]
[*] [b]Where[/b]: when an admin selects an item, Turn off this tileset and Turn off this source appear above Build in the details. Both are grayed out for the three basement digging items; turn off Basements on the Kinds page of the admin panel instead.
[*] [b]Confirm first[/b]: a confirmation says how many items it turns off, and pressing Turn off applies it for every player.
[*] [b]Turning it back on[/b]: use the admin panel.
[*] [b]Narrow window[/b]: the two buttons are hidden.
[/list]
=== ⚙️ Sandbox options and defaults
{{img:12-sandbox-en.jpg}}
On the Minidoracat Build Anything page of the sandbox settings, or in game with the Manage panel.
[table]
[tr][th]Option[/th][th]Default[/th][th]Range[/th][th]What it does[/th][/tr]
[tr][td]Enable building[/td][td]On[/td][td]On/off[/td][td]When off, the server refuses every build request from this mod. Things already built stay[/td][/tr]
[tr][td]Who can build[/td][td]Everyone[/td][td]Everyone / Admins only[/td][td]Admins only: only players allowed to use the build cheat can build[/td][/tr]
[tr][td]Where players can build[/td][td]Like vanilla[/td][td]Like vanilla / Own safehouses only[/td][td]Like vanilla: unclaimed land and safehouses where the player may build. Own safehouses only: only inside safehouses where the player may build, so nothing on public roads or unclaimed land; for stricter servers[/td][/tr]
[tr][td]Maximum build distance (tiles)[/td][td]3[/td][td]2–8[/td][td]From the player to the nearest square of the item, at most one floor above or below[/td][/tr]
[tr][td]Most items at once[/td][td]32[/td][td]1–64[/td][td]The most items one build or dismantle request can take. Dragging more than this builds them in batches one after another, and Undo last build also removes in batches; dismantling an area still takes at most this many items at once. Also the widest garage door (2 when set lower)[/td][/tr]
[tr][td]Most pieces per tile[/td][td]3[/td][td]1–5[/td][td]With Same tile or On surface on, how many blocking objects and containers one tile can hold. 1 turns both off. Only affects new builds; pieces already built stay[/td][/tr]
[tr][td]Material cost multiplier[/td][td]1.0[/td][td]0–10[/td][td]Multiplies every material amount, rounded up. 0 = no ordinary materials, but tools are still needed. Tiles with dismantle materials (most furniture, containers and fences), the extra Scrap Electronics for electrical things, curtains, light bulbs, grass, wildflowers, wall vines, trees and the wooden subfloor of floor tiles and carpets you can pick up never go below 1; dirt, grass, gravel and sand floors still use 1 use of a bag and clay floors still take a full bag, neither given back when dismantled; doors other than garage doors always cost at least 2 Door Hinge + 1 Doorknob a piece, plus 2 Plank without dismantle materials. Items marked Recipe cost what vanilla asks and ignore the multiplier[/td][/tr]
[tr][td]Require vanilla skill levels[/td][td]Off[/td][td]On/off[/td][td]Each item needs the skill level of the matching vanilla recipe, for example a wooden wall needs Carpentry 2, a wooden window Carpentry 5, wooden stairs Carpentry 6, a brick wall Masonry 2 and a metal wall Welding 3. Furniture and containers have no vanilla recipe, so they need Carpentry 1, 3 or 5 by carry weight; metal ones and ones that mainly scrap into metal need Welding 3, and ones that mainly scrap into brick or stone need Masonry 1, 3 or 5 by carry weight. Plants in the ground need the Agriculture level vanilla asks to move them; potted plants need none. Wall hangings, overlays, curtains and lights need no skill. The build cheat isn't affected, and dismantling still needs no skill. See Hardcore options[/td][/tr]
[tr][td]Vanilla recipe materials[/td][td]Off[/td][td]On/off[/td][td]Items also use up the consumables of the matching vanilla recipe: masonry uses clay cement or concrete (4 uses per bucket), metal uses Welding Torch fuel (10 uses per torch) and Welding Rods (20 uses per pack). Consumables come from your inventory, the ground next to you and nearby containers, aren't refunded when dismantled and give no extra XP. The material cost multiplier applies to uses too. See Hardcore options[/td][/tr]
[tr][td]Zombies can't break builds[/td][td]Off[/td][td]On/off[/td][td]Zombies don't attack walls, fences, posts, stairs, wells and hand pumps, furniture, containers, solid objects or blocking appliances and lights built with this mod, and don't path through them. Player weapons can't break them either; sledgehammers and dismantling still work. Zombies still climb over low fences like vanilla, and crawling zombies still bang on them but can't break them. Windows and boards nailed over them still break like vanilla. Things already built change only when their area loads again: restart the server in multiplayer, reload the save in singleplayer[/td][/tr]
[tr][td]Zombies can't break doors[/td][td]Off[/td][td]On/off[/td][td]Doors built with this mod get very high durability: zombies still bang on them but can't break them. Doors built before this option existed aren't recognized and break like vanilla. Doors already built change only when their area loads again: restart the server in multiplayer, reload the save in singleplayer[/td][/tr]
[tr][td]Container capacity multiplier[/td][td]1.0[/td][td]1–10[/td][td]Multiplies the capacity of containers built with this mod, rounded, up to 100 (the game's limit), fridge freezers too. When it goes down, the items inside stay, but no more fit. At 1 this mod leaves capacity alone, so containers upgraded by other mods keep theirs; to bring enlarged ones back, let their area load once at the old multiplier, then set it to 1. Containers already built change only when their area loads again: restart the server in multiplayer, reload the save in singleplayer[/td][/tr]
[tr][td]Finite water in new wells[/td][td]Off[/td][td]On/off[/td][td]When on, wells and hand pumps built from then on each have a 400 L tank that starts empty and slowly collects rain outdoors (rainwater is tainted). Wells already built and the map's own wells keep endless water; dismantling a well that still holds water loses that water[/td][/tr]
[tr][td]Allow building from blueprints[/td][td]On[/td][td]On/off[/td][td]When on, players can have their character build a placed blueprint piece by piece, and fetch materials from supply boxes they pick. Every piece is still checked for distance, safehouse, materials and skill, just like building by hand. When off, building from blueprints can't start; planning blueprints, the library and the materials list still work[/td][/tr]
[tr][td]Who can fill basements[/td][td]Same as dismantling[/td][td]Same as dismantling / Admins only / No one[/td][td]Who can fill dug basement tiles back in. Same as dismantling: anyone allowed to dismantle there (Who can build and safehouse rules). Admins only: only players allowed to use the build cheat. No one: filling is turned off. Applies even when basement digging is off[/td][/tr]
[tr][td]Most lights per circuit[/td][td]16[/td][td]16–64[/td][td]The most lights one circuit can control; a two-tile light counts as two. A change applies from the next wiring. Higher values mean more lights updated per switch press, so more work for the server and nearby players. Lowering it doesn't remove existing wiring, but those circuits take no new lights until they're under the limit[/td][/tr]
[/table]
[list]
[*] [b]Build cheat[/b]: with the build cheat on you never pay and need no tools, and like vanilla your character doesn't walk over and there is no distance limit. Multiplayer only counts Build Cheat mode in Edit your Admin Powers. In singleplayer, debug mode counts as on (as in vanilla), but items marked Recipe only count Build Cheat mode ticked in the debug menu's Cheats window with Save pressed.
[*] [b]After changing settings[/b]: the server checks the current settings on every placement.
[*] [b]Open windows[/b]: follow the new settings within a few seconds, so there is no need to reopen them.
[*] [b]With Enable building off[/b]: nobody can wire, but built lights and switches still work.
[*] [b]With Admins only[/b]: ordinary players can't wire, admins can, and lights and switches still work.
[*] [b]Safehouse[/b]: with Minidoracat Safehouse installed, every square follows its safehouse permissions.
[/list]
=== ⚙️ Sandbox options: who can build what
Also on the Minidoracat Build Anything page; you can change them on the Sources, Tilesets, Kinds and Per item pages of the Manage panel too, see Admin panel.
[table]
[tr][th]Option[/th][th]Default[/th][th]Range[/th][th]What it does[/th][/tr]
[tr][td]Disabled sources (mod IDs)[/td][td]MinidoracatKnoxPassFor42;MinidoracatEconomyFor42;Machinery;Neat_Building;zodi_cisterns;LifestyleHobbies;TableSaw[/td][td]Mod IDs separated by semicolons[/td][td]Tiles from these mods can't be built. By default the Minidoracat family mods, mods whose tiles belong to their own build menus, and Lifestyle: Hobbies and TableSaw, which give functions by tile name, are off. The default only applies to new worlds, and existing worlds keep the setting in their save[/td][/tr]
[tr][td]Disabled tilesets[/td][td]Empty[/td][td]Tileset names separated by semicolons[/td][td]Tiles from these tilesets can't be built, for example walls_exterior_house_01[/td][/tr]
[tr][td]Admin-only kinds / Admin-only sources (mod IDs) / Admin-only tilesets[/td][td]Empty[/td][td]Kind IDs, mod IDs or tileset names separated by semicolons[/td][td]Only admins can build these; players still see them in the catalog with a lock. See Admin panel[/td][/tr]
[tr][td]Open tilesets[/td][td]Empty[/td][td]Tileset names separated by semicolons[/td][td]Everyone can build these even when Other tilesets is Admins only[/td][/tr]
[tr][td]Other tilesets[/td][td]Everyone[/td][td]Everyone / Admins only[/td][td]Who can build tilesets not listed in the two options above[/td][/tr]
[tr][td]Per-item settings[/td][td]Empty[/td][td]One entry per tile, separated by semicolons[/td][td]Who can build, skill and materials for single tiles, for example fixtures_railings_01_24|Woodwork:6|Base.Plank:3+Base.Nails:2; easiest to edit on the admin panel's Per item page. A bad entry is skipped (only its materials if they just have unloaded items or wrong amounts) and logged in the server's console.txt; up to 32,000 bytes[/td][/tr]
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
[tr][td]Wells and Hand Pumps[/td][td]Wells and hand pumps with water that never runs out (admins can make new ones finite), off by default[/td][/tr]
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
[tr][td]Propane refill stations[/td][td]Arcadia Refillable Propane Tanks[/td][td]When that mod is installed[/td][/tr]
[tr][td]ATMs[/td][td]Minidoracat Economy[/td][td]When that mod is installed[/td][/tr]
[tr][td]Elevators[/td][td]Elevators[/td][td]When that mod is installed[/td][/tr]
[tr][td]Hydraulic presses[/td][td]Machinery[/td][td]When that mod is installed[/td][/tr]
[tr][td]Hobby facilities: easels, carving stations, invention workbenches, over a thousand paintings and the like[/td][td]Lifestyle: Hobbies[/td][td]Off by default in new worlds[/td][/tr]
[/table]
[list]
[*] [b]Lifestyle: Hobbies[/b]: it gives hobby functions by tile name, so building those tiles directly would skip hobby progress. That's why Disabled sources (mod IDs) includes LifestyleHobbies by default in new worlds.
[*] [b]TableSaw[/b]: it gives the table saw its function by tile name. Its own recipe needs a circular saw blade, a motor, metal sheets and Welding 5, while Build Anything estimates planks and nails from the tile, so it's off by default in new worlds. Once it's on, you can set its materials on the Per item page.
[*] [b]Existing worlds[/b]: keep the setting in their save, and admins can turn it on or off on the Sources page of the Manage panel.
[/list]
These are not in the catalog either:
[list]
[*] [b]Tiles vanilla rewrites[/b]: tiles vanilla Lua changes when the map loads, for example feeding troughs and traps.
[*] [b]Build recipe facilities[/b]: facility tiles meant to be built from a build recipe are not listed as tiles; they are listed as recipe items instead, see Build recipes.
[*] [b]Tiles that never run dry[/b]: natural water and the like. Wells and hand pumps are the exception: they are a separate kind that is off by default, see Furniture and containers. The natural water floor tiles are another exception, listed as Water, off by default and only dug into natural ground, see Water.
[*] [b]Others[/b]: unbreakable windows, stacked crate tiles (the game swaps them for another tile when a save loads), and the hidden floors and underground blocks the game uses internally.
[*] [b]Things that turn into a special item when picked up[/b]: tents, sleeping bags, radios, propane tanks and the like (cots and gurneys are the exception, listed under Furniture).
[/list]
[h3]When another mod on your server has such facilities[/h3]
[olist]
[*] [b]Find the tileset[/b]: select the facility in Build Anything, and the first line of the details reads Source: mod name (tileset).
[*] [b]Turn it off in game[/b]: with the facility selected, press Turn off this tileset or Turn off this source in the details, or turn it off on the Tilesets or Sources page of the Manage panel, see Admin panel.
[*] [b]Or in the sandbox: turn off the tileset[/b]: add the tileset name to the sandbox option Disabled tilesets, several separated by semicolons.
[*] [b]Or in the sandbox: turn off the whole mod[/b]: add its mod ID to Disabled sources (mod IDs), and none of its tiles can be built.
[*] [b]Keep the defaults[/b]: when editing Disabled sources (mod IDs), keep the default mod IDs.
[*] [b]On the players' side[/b]: the tiles you turned off can no longer be built, and open windows follow the change.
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
[list]
[*] [b]Your own houses are off the grid[/b]: as in vanilla, lights need a generator.
[*] [b]Vanilla lights that can't be moved[/b]: lights that can't be moved and weren't built with Build Anything can't be switched where there is no room (for example your own houses in multiplayer), as in vanilla.
[*] [b]Lights built with Build Anything[/b]: are not affected by the previous point.
[*] [b]Garage door prices[/b]: the catalog and details price the shortest, 2 tiles; the box by the cursor shows the price for your width.
[*] [b]No dragging rows with a gamepad[/b]: a gamepad places one item at a time.
[*] [b]Some furniture can't rotate[/b]: when the game doesn't link the facings into one object, and the tiles share a name with several versions or are pieces the game doesn't group into one object (the vanilla office desk, for example), each tile is its own item with one facing; pick the item with the facing you want.
[*] [b]Split screen[/b]: only the first player can open Build Anything.
[*] [b]Disassembling containers the vanilla way[/b]: vanilla Disassemble on a container that can't be moved loses what is inside, the same for vanilla-built ones.
[*] [b]Before removing a container[/b]: empty it first, or use Build Anything > Dismantle, which asks you to empty it.
[*] [b]After a server crash[/b]: lights that can't be moved and were built after the last save can't be dismantled with Build Anything, only smashed with a sledgehammer.
[*] [b]Floor overlays after a server crash[/b]: overlays built after the last save, if still there, can't be dismantled with Build Anything; they go away when that square's floor is replaced. Wall overlays stuck to a wall behave the same: they go away when that wall is replaced or dismantled.
[*] [b]New keys and the quick pick bar[/b]: only for the first player. The key hints in the box by the mouse don't show combinations with Shift or Ctrl; check the key bindings page.
[*] [b]Undo last build[/b]: only remembers the last batch you placed yourself in this session, and forgets it when you restart the game.
[*] [b]Blueprint size[/b]: up to 64 tiles per side, 4 floors and 4,096 pieces.
[*] [b]When planning saves[/b]: only on Done, Save, Put away and placing (and Move while planning: a blueprint that was never saved is saved straight away; a saved one with changes is saved the way you choose, Overwrite or Save as new); Hide doesn't save, and Cancel drops unsaved changes. If the game crashes in between, the unsaved part is lost.
[*] [b]Deleted blueprints leave tiny files[/b]: the game can't really delete files, so deleting or renaming leaves a marker file of about 20 bytes and its .cfg backup in the blueprint folder; the library doesn't list them, and a new blueprint with the same name reuses them. Delete blueprints in the library, not by removing marker files from the folder yourself: an older blueprint with the same name saved by an older game version would come back.
[*] [b]A share code you just copied won't paste[/b]: switch to another window and back to the game, then press Paste from clipboard again.
[*] [b]Skipped when building from a blueprint[/b]: wall paint, wallpaper and plaster; pieces two or more floors away from you (go there and press it again).
[*] [b]Build recipes from a blueprint[/b]: don't fetch materials from supply boxes, nor missing tools.
[*] [b]Pieces that can't turn when rotating 90°[/b]: wall corners, stairs climbing north and furniture with no other facing keep their facing.
[*] [b]The server's address changed[/b]: place the blueprint on the ground again from the library; blueprint files aren't affected.
[*] [b]No area selection with a gamepad[/b]: Capture a building needs a mouse.
[*] [b]Roof Helper[/b]: roof styles that can't form a whole roof can't use the button; 45-degree roofs only draw the south and east slopes; dragging an area needs a mouse; the first time you pick a given roof or gable wall set, the game pauses briefly, once per set; tiles under the gable with no house wall to copy need walls built by hand.
[*] [b]Adding roofs or ceilings while placing a blueprint[/b]: if you add a roof with the Roof Helper or press Fill Ceiling while a blueprint is still following the mouse, you're told the blueprint isn't open and nothing was added, and the blueprint in hand is cancelled; put the blueprint down first.
[*] [b]Roofs above you[/b]: large flat-topped buildings roofed with ordinary floor tiles (schools, for example) aren't drawn; only the buildings the game is hiding right now are drawn, catching up within about half a second after you move; at most 400 pieces, none farther than 20 tiles; roof tiles from other mods are only recognized as sloped pieces, so flat roofs and gable boards may not be drawn. With Real roofs, a few stretches of eaves or roof edges on some houses are drawn dim or black (See-through doesn't do this). Testing showed no measurable frame-rate difference; if the game feels slower, switch back to See-through.
[*] [b]Full-height windows can't take curtains[/b]: curtains can't be hung on full-height windows.
[*] [b]Multi-tile containers moved as one item[/b]: a few multi-tile containers (mostly other mods' tiles) become a single item when picked up the vanilla way, and after moving they're back to vanilla capacity, without the multiplier.
[*] [b]Moved lights and a few blocking pieces of furniture[/b]: with Zombies can't break builds on, lights and a few wall-mounted or tabletop pieces that block movement (69 tiles) can be broken by zombies after being picked up and moved the vanilla way.
[/list]
=== ⚠️ Known limitations: basements
[list]
[*] [b]Freshly dug basement tiles[/b]: if you keep dragging without stopping, newly dug tiles can take up to about 1 minute to count as indoors.
[*] [b]Rooms after filling in multiplayer[/b]: other players nearby see basement rooms update about 10 seconds after filling stops (at most about 1 minute), and until then lights may reach tiles just filled in.
[*] [b]Hitches while filling[/b]: in multiplayer, each pause of over 10 seconds while filling causes a short hitch (about 0.15 s), or about once a minute if you never pause; in single player and on servers, continuous digging or filling hitches about every 37–60 seconds (about 0.18 s).
[*] [b]A dig that half failed[/b]: if the entrance opening or the outer dirt walls occasionally aren't finished, the materials are still used and you get a notice that part of this dig wasn't finished; digging another tile next to it fills in the dirt walls around there, and for anything else tell an admin when it happened.
[*] [b]Basement digging unavailable[/b]: when another mod uses the same tile file number, basement digging turns itself off and basements already dug still count as indoors; admins can check the digging is off line in console.txt.
[*] [b]Multiplayer: wall switches in basements[/b]: a wall switch wired to a circuit that you just put up on a basement's corner tile goes back to off after that area unloads and reloads, so press it once; it stops happening after a server restart. Wall switches placed in a basement by other mods remember their state once that room's light has been switched once.
[*] [b]Two circuits' wall switches in one room[/b]: when a room has two or more wall switches wired to different circuits, after pressing one the other may need two presses to switch.
[*] [b]Together with Basement Building[/b]: its switches may affect lights in basements dug with this tool before it was installed.
[*] [b]Basement console messages[/b]: invalid room metaID and invalid building metaID appearing in pairs where there are basements when loading, and duplicate BuildingDef.metaID ERROR after expanding a basement, are expected; the basements still count as indoors.
[*] [b]Vanilla actions underground[/b]: moving the vanilla Dig Graves cursor past the dirt walls, or moving multi-tile furniture past a wall underground, prints vanilla errors in the console without affecting the game.
[*] [b]Areas outside the map[/b]: digging basements inside mods that open areas outside the map, such as RV interiors, hasn't been tested.
[*] [b]Safehouses[/b]: if the server turns on SafehouseAllowNonResidential (off by default), a basement can be claimed as a safehouse. A vanilla safehouse covers the building plus 2 tiles around it on every level, so it also covers the ground right above the basement.
[/list]
=== ⚠️ Before removing this mod
You can add the mod mid-save. When you remove it, everything you built stays, but a few things change.
[h3]Do this first[/h3]
[olist]
[*] [b]Dismantle finite-water wells[/b]: wells and hand pumps built while Finite water in new wells was on turn invisible while the mod is removed but still block the square; they come back, water included, when you add Build Anything again. If you won't add it back, dismantle the ones you don't need with Build Anything > Dismantle first.
[*] [b]Switch lights off[/b]: turn off the lights you want off. After removal in multiplayer, switches and immovable lights built with Build Anything inside houses you built yourself don't respond.
[*] [b]Street lights in singleplayer[/b]: switch off street lights and signs that are lit at night before you save, or after removal their heads keep looking lit (without giving light).
[*] [b]Remove ground floors[/b]: dismantle ground floors you don't want with Build Anything > Dismantle, since after removal neither vanilla Disassemble nor a sledgehammer can remove them.
[*] [b]Remove lights you don't want[/b]: immovable lights built with Build Anything can only be smashed with a sledgehammer after removal, for no materials.
[*] [b]Remove fireplaces and stoves you don't want[/b]: fireplaces and immovable stoves built with Build Anything can only be smashed with a sledgehammer after removal, for no materials.
[*] [b]Remove floor overlays and wall overlays you don't want[/b]: road markings, cracks, and baseboards or graffiti stuck to walls, built with Build Anything, can't be removed after removal.
[*] [b]Saves with dug basements[/b]: after removal, basements count as outdoors and are no longer rooms; the dirt walls are still drawn but no longer block movement. Before removing it, replace the outer dirt walls with regular walls using Build Anything; edges you replaced still block after removal. If you only want to stop players from digging, turn off Basements in the sandbox options instead.
[*] [b]Zombie-proof builds and container capacity[/b]: to turn what you built back to vanilla, switch off Zombies can't break builds and Zombies can't break doors, set Container capacity multiplier back to 1, restart the server (reload the save in singleplayer), then visit every place you built so the area loads again. This can't be changed after removal.
[*] [b]Multiplayer server[/b]: shut the server down, back up the save, remove MinidoracatBuilderFor42 from Mods= and this mod's Workshop ID from WorkshopItems= in the server settings, then start it again.
[*] [b]Singleplayer[/b]: back up the save, remove this mod from that save's mod list, then load it.
[/olist]
[h3]What you built, after removal[/h3]
[list]
[*] [b]Walls, fences and stairs[/b]: walls still block, fences can be climbed over as in vanilla, and stairs can be climbed.
[*] [b]Zombies[/b]: can still break walls and fences; what had become zombie-proof before removal stays that way.
[*] [b]Doors, windows and curtains[/b]: open and close as in vanilla.
[*] [b]Containers[/b]: the items inside are still there, and the capacity stays as it was before removal.
[*] [b]Movable lights[/b]: switch them on and off directly, or pick them up as in vanilla.
[*] [b]Loading[/b]: the save loads without errors.
[*] [b]Basements[/b]: the dug area, the entrance stairs and the opening above them stay, and this mod's basement record files (gos_MinidoracatBuilderBasements_*.bin) stay in the save folder.
[/list]
[h3]Switches and lights[/h3]
[list]
[*] [b]Your own house, singleplayer[/b]: a switch built with Build Anything works the vanilla way and switches all lights in its room together, movable ones included.
[*] [b]Your own house, multiplayer[/b]: switches and immovable lights built with Build Anything don't respond, and lights stay as they were when the game was saved.
[*] [b]Houses from the map[/b]: a switch built with Build Anything switches together with the room's own switch, the vanilla way, but the lights wired to it don't follow. Immovable lights built with Build Anything can be switched directly. Same in singleplayer and multiplayer.
[*] [b]What was tested[/b]: these results come from a small house built with Build Anything and a bedroom that came with the map.
[/list]
[h3]Removing things after removal[/h3]
[list]
[*] [b]Walls[/b]: vanilla Disassemble or a sledgehammer.
[*] [b]Immovable lights, fireplaces and immovable stoves[/b]: only by smashing with a sledgehammer.
[*] [b]Ground floors[/b]: can't be removed.
[*] [b]Floor overlays[/b]: can't be removed, like the map's own road markings; they go away when that square's floor is replaced. Wall overlays stuck to a wall can't be removed either; they go away when the wall is dismantled or sledgehammered.
[/list]
[h3]Adding the mod back[/h3]
[list]
[*] [b]Restored[/b]: wiring and Build Anything > Dismantle work again.
[*] [b]Lights picked up while it was removed[/b]: are no longer wired.
[*] [b]Basements[/b]: they all count as indoors again, the outer dirt walls block again, and you can keep digging.
[*] [b]Finite-water wells and hand pumps[/b]: show up again and block as before, with their water. If another mod has taken tile file number 5887, they only come back after that is fixed and the save is loaded again.
[/list]
=== ❓ FAQ: tiles and placing
[h3]A tile looks wrong (black holes, see-through, a missing side). Who fixes it?[/h3]
[list]
[*] Build Anything lets you build tiles the game has already loaded. The tile's art and properties come from vanilla or from each mod.
[*] [b]Vanilla tiles[/b]: tell us which tile and where. If we can fix or work around it on the Build Anything side, we will.
[*] [b]Other mods' tiles[/b]: if it also goes wrong when you place it the original way, the problem is in the tile itself; please report it to that mod's author. Build Anything doesn't modify other people's tiles or follow every mod update.
[*] [b]It only goes wrong when placed with Build Anything[/b], or you can't tell which side it is: please report it. Include the tile name, the source mod, single or multiplayer, and screenshots from the same angle of the original placement and the Build Anything placement.
[/list]
[h3]Why can't R rotate to all four directions?[/h3]
[list]
[*] The Rotate Building key (R by default, rebindable) only cycles through the facings the object already has art for. The game can't turn one picture into another facing.
[*] Many furniture pieces, wall hangings and stairs were only drawn facing one or two ways, so they only turn that far; stairs only come in west-going and north-going sets.
[*] Some objects have one picture per facing, but the game doesn't treat them as one object. When a design has exactly one picture per facing, Build Anything pairs them into a set; when several designs share a name and we can't tell which picture goes with which, we don't force a pairing, so it doesn't turn into a different piece of furniture.
[*] We don't keep a mapping for every tile pack, because it would have to follow all their updates. If vanilla moving can turn it to a side that Build Anything can't, please report it with the tile name and screenshots of both placements.
[/list]
[h3]I can't find what I want to build[/h3]
[list]
[*] Set the source back to All sources, the tab to All, and untick Only what I can build.
[*] Search its full tile name, use the eyedropper to click it in the world, or right-click the ground and choose Build Anything > Pick tile. Tiles you can't build tell you why, for example the admin turned off their kind, source or tileset.
[*] Some things are never in the catalog, such as tents, sleeping bags and other things that turn into a special item when picked up, metal drums, and ore veins and boulders you can mine for ore; Lifestyle: Hobbies tiles are off by default in new worlds. See For server admins: other mods' facilities. Rain collectors and other things from the vanilla build menu are the items marked Recipe.
[/list]
[h3]All sources is slow[/h3]
[list]
[*] All sources lists the tiles from vanilla and every mod, so with many tile packs installed the open window gets slower.
[*] Pick the source you're using in the source menu (Vanilla or one mod), or narrow the list with the tabs, kinds or search; a shorter list runs smoother.
[/list]
[h3]An item is dimmed. Can I still build it?[/h3]
[list]
[*] Yes, you can select and build it, and dimmed means you lack materials or tools.
[*] Materials (have / need) in the details shows how many.
[*] When the server turns on Require vanilla skill levels, a skill that's too low dims it too, and you can build it once you reach the level in the details.
[*] When dragging a row, only the tiles you can afford are built.
[/list]
[h3]Where is Find frames?[/h3]
[list]
[*] Select a sliding glass door or a full-height window; the details have Find frames, and pressing it lists only the frames it fits.
[*] Place the frame on that edge first, then come back for the door or window. See Rules by kind: doors, windows and curtains.
[/list]
[h3]Where is the Roof helper, and why is it disabled?[/h3]
[list]
[*] Select a sloped roof piece in Build Anything; the Full set button in the details becomes Roof helper (icon only in a narrow window). Press it to open the panel. See Blueprints: Roof Helper.
[*] Sets that can't form a whole roof (the military tent, for example) can't use it, and the details say you can place them piece by piece.
[/list]
[h3]Why do stairs only go up from the level I'm on?[/h3]
[list]
[*] A flight of stairs is built on the level you're on and leads up to the level above. Unlike walls and floors, PgUp/PgDn don't switch its level.
[*] To build stairs from Level 2 to Level 3, go up to Level 2 first.
[*] Check the cursor before placing: it says "Climbs from Level 1 to Level 2", marks the bottom step "Go up from here", and marks the landing above "To Level 2".
[/list]
[h3]My walls and roof are up. Why isn't it indoors?[/h3]
[list]
[*] Once a rain-proof roof is built, the square below is no longer outdoors.
[*] For the room to count as indoors (temperature), the level above also needs a floor. In single player an enclosed room counts as indoors once at least half of it is covered; on multiplayer servers, and for rooms attached to map buildings, every cell must be covered.
[*] [b]Right-click Build Anything > Does this count as indoors?[/b]: shows whether the area counts as indoors and which tiles are missing; Fill Ceiling adds them to the blueprint. See Does this count as indoors? and Fill Ceiling under stairs, ramps and roofs.
[*] Sloped roofs from the Roof Helper, 30-degree and 45-degree, get a ceiling tile under every tile (except tiles that already have a floor on the roof's level or in the blueprint). Once built from blueprint, an enclosed room counts as indoors and you stay dry inside when it rains; this holds for Gable, Hip and Shed alike.
[*] Houses built in older versions sometimes didn't count as indoors even when enclosed and roofed. After updating, they fix themselves when you load the game and return to the house; no need to rebuild.
[/list]
=== ❓ FAQ: other questions
[h3]My fireplace can't be lit[/h3]
[list]
[*] Fireplaces built with this mod in 0.6.1 or earlier can't be lit. Dismantle them with Build Anything > Dismantle and build them again, and then you can add fuel and light them.
[/list]
[h3]Why doesn't my light turn on?[/h3]
[list]
[*] It needs power, and your own houses are off the grid, so hook up a generator.
[*] Street lights and some signs only light up at night; their details say so.
[*] If it is wired to a switch, check whether the switch is off.
[*] Right-click the light and choose Build Anything > Circuit to see how many switches control it.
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
[*] Yes, with Dismantle an area: box them, then tick Vanilla disassemble or Sledgehammer in the confirmation panel, and your character does the vanilla action on each one, with vanilla time, tools and returns (the sledgehammer returns nothing). The single right-click Build Anything > Dismantle still only removes what Build Anything built.
[/list]
[h3]How do I give a house I built to a friend?[/h3]
[list]
[*] Press Capture a building in the library, select it and save it as a blueprint, then press Share and send the share code; your friend copies it, presses Import in their library, then Paste from clipboard and Check, then saves it to the library or places it straight away.
[*] If the share code is too long, send the file instead: find the .txt file in the blueprint folder shown in the library (it's named after the blueprint; the .cfg with the same name is a backup and isn't needed), and your friend puts it in their blueprint folder and picks it in Import.
[*] If your friend lacks a mod you used, Import lists which one, and the missing items can be swapped for others.
[/list]
[h3]Why did building from a blueprint stop?[/h3]
[list]
[*] The notice says why. A chasing zombie, walking away, Esc, or building or dismantling yourself pauses it; deal with that and press Resume.
[*] Pieces short on materials are skipped: gather them, or right-click a crate or other container to pick it as a supply box, then press Build from blueprint.
[*] Getting in a vehicle, sleeping, or the blueprint being put away or replaced stops it; press Build from blueprint again.
[/list]
[h3]Can I add it to an existing save?[/h3]
[list]
[*] Yes, install it and it works in your existing save.
[/list]
[h3]What should I do before removing this mod?[/h3]
[list]
[*] Switch lights off, then dismantle ground floors, floor overlays and immovable lights you don't want, as Before removing this mod explains.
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
