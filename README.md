# Voidwright

A prototype about building ships from beams, plates and devices, and breaking them apart.
Made with Godot 4.8. Open `project.godot` in the Godot editor and press F5 to play.

- `loading.tscn`, `scripts/loading.gd`: the first screen: a ship sketched while `main.tscn` loads behind it. `icon.png` and `icon.ico` show the same ship and come from `textures/make_icon.py`.
- `scripts/parts.gd`: the part list. Change sizes, strength, mass and thrust here.
- `scripts/part.gd`: one part: its material, how it cracks or burns, and where it touches others.
- `scripts/convex.gd`: solid pieces with flat faces, cut into jagged shards by crashes and overloads.
- `scripts/chunk.gd`: fine voxels, made only where a weapon hits.
- `scripts/beam_mesh.gd`: what beams look like, whole or damaged: four rods around an open zigzag core.
- `scripts/beads.gd`: draws the welds of a ship in blocks of 6 m, with fewer triangles further away. After a hit it works out only the blocks that changed, on a worker thread.
- `scripts/far_ship.gd`: the one simple mesh that stands in for all parts of a ship from 260 m on (further for large ships). It is made again when the ship has changed. The distance, and what it leaves out, are at the top.
- Speed: what a hit does is spread over several steps in `scripts/ship.gd` (`_step_work()`, `_lose()`, `_after_loss()`). Give things that a fight calls often the `soon` argument (`refresh(true)`, `draw_welds(true)`), and test with a ship of a thousand parts. Small scrap and too many wrecks are cleared away by `Flight._clear_wrecks()`.
- `scripts/wreck.gd`: how devices such as engines lose pieces with their hit points and shatter at the end, by cutting their meshes. How many bites, how large and how hot is at the top. `tests/wreck_tests.gd` tests it, `tests/play_wreck.gd` takes pictures.
- `scripts/ship.gd`: a body made of parts and welds, how it flies and comes apart.
  Weapon damage is worked out on a worker thread: see `_step_work()`.
- `scripts/weld.gd`: weld beads. No beam, no weld. Where seams run, what damage leaves of them, how they look.
- `scripts/welder.gd`: the weld gun, in the shipyard and in the hand: the ball, drawing, and lines between two points.
- `scripts/structure.gd`: the load and stress calculation for joints, beams and plates.
- `scripts/load_test.gd`: the shipyard's structure test (B): which cases it tries, the safety factor and the margin. `scripts/load_view.gd` paints the ship for it, `scripts/load_panel.gd` is the box with its buttons and numbers. What a full tank or crate weighs there is in `Parts.payload()`; in flight the contents weigh nothing yet.
- `scripts/astronaut.gd`: the person: floating, walking, sitting in a seat.
- `scripts/tools.gd`: what the person holds: the laser, the pickaxe (`hammer` in the code and in saved games), the pistol, the welder, the grinder, and the wire and pipe tools. Their models are in `models/tools.glb` (the grinder's in `models/grinder.glb`) and their pictures in `textures/tools/`.
- `scripts/grinder.gd`: grinding pieces down, with the grinder in the hand and with the one on a ship: how long a piece takes, what it gives (`Market.salvage()`, the components in it) and where that goes. The ship's model comes from `models/source/grinder_ship.py`.
- `scripts/lines.gd`: cables and pipes, and what their ends can be: in a port, on another line, or loose. `Ship.cut_section()` and `Ship.lose_end()` take one section away. `scripts/line_tool.gd` lays them by hand, `scripts/plumber.gd` in the shipyard, `scripts/router.gd` finds the way.
- `scripts/connections.gd`: the balls and the glow that show what there is to connect to while the wire or pipe tool is in hand.
- `scripts/magnet_hand.gd`: the bare hand (0): carrying loose pieces, their main points and where they snap on.
- `scripts/overlap.gd`: whether parts share space. `clashes()` says what is in the way of new parts on a ship; `ALLOWED` is how deep they may be in each other. Everything that places parts asks it first.
- `scripts/auto_weld.gd`: welding a whole piece on by holding the button. `TIME` is how long that takes.
- `scripts/field_builder.gd`: building outside the shipyard: holograms, and making them real. `scripts/field_screen.gd`: the parts list and bars for that (second tab of I), and the welder's clock.
- `scripts/repair_plan.gd`: the blueprint that every ship carries. Parts remember their place in it (`Part.slot`), so it knows what is missing or damaged and puts it back, by hand (holograms while the welder is in hand: blue is missing, gold is damaged) or by the robots.
- `scripts/sound.gd`: what is heard, and whether it comes through a hull or through space.
- `scripts/hud.gd`: what is on screen while building and flying. `scripts/ui_look.gd`: the colours, letters and boxes all screens share.
- `scripts/gauge.gd`: the bars for propellant and cargo, at the bottom left while flying.
- `scripts/item_bar.gd`: the inventory at the bottom. Its slots follow `Parts.PALETTE` and `Tools.NAMES`; a new tool also needs a line in `TOOL_MODELS` and `TOOL_TILT` in `hud.gd`.
- `release.sh`: packs a version. Always release with it, `sh release.sh 16.13 <folder>`: it writes the number that the window title and the start screen show.
- `scripts/pause_menu.gd`: the Esc menu. The scene tree is paused behind it. `scripts/options.gd` keeps what is set there.
- `scripts/start_menu.gd`: the first screen, survival or creative. The tests skip it with `main.menu_first = false` and begin in the shipyard, from where Tab still leads to the old test range.
- `scripts/ship_menu.gd`: the ship screen (F9). `scripts/ship_library.gd`: the saved ships, in `user://ships`.
- `scripts/pictures.gd`: takes the pictures of ships, parts and tools.
- `scripts/sound_menu.gd`: the volume sliders. They are saved in `user://sound.cfg`.
- `sounds/make_real.py`: cuts most of the files in `sounds/` out of recordings, one for each, and sets how loud they are. `CREDITS.md` lists the recordings.
- `sounds/make.py`: the older, calculated sounds. Only the groaning of the hull (`creak`) still comes from it, so do not run it over `sounds/`.
- `scripts/selector.gd`: the select tool of the shipyard (Q): boxes, moving, copying and mirroring what is selected. `scripts/part_group.gd` does the geometry and keeps welds, cables and pipes right; `PartGroup.flip_line` is the only place that mirrors the ends of a line. `scripts/select_bar.gd`: its buttons.
- `scripts/builder.gd`: the shipyard. `scripts/flight.gd`: the test range, shots and drones.
- `scripts/faction_ships.gd`: the six ships of the red and the blue faction, built with the tools in `scripts/frame_yard.gd` (hulls, decks, walls and doors). That takes seconds, so the game reads them ready-made from `ships/` through `scripts/factions.gd`. After a change to one, or to how parts look, run `godot --headless --path . -s tests/bake_ships.gd`. `scripts/crew.gd` is who sits in them. A hit on the seat kills them (`Crew.LIFE`). Then the controls are let go and the throttle is 0 (`Pilot.drop_controls()`), and the ship stays whole for whoever pulls them out and sits down. `tests/crew_tests.gd` tests it.
- `scripts/lights/`: `ship_light.gd` (the kinds of light, colours, blinking), `light_set.gd` (all lights of a ship, which button works which), `light_models.gd` (their shapes and the antenna, made in code), `light_page.gd` (their page on the arm screen), `room_light.gd` (closed rooms are dark: how much light from space gets into each corner of a ship) and `ship_lights.gd` (`ShipLights.fit(ship)` puts plane lights and lamps on a finished ship, clear of its doors). `tests/light_tests.gd` tests them, `tests/play_lights.gd` takes pictures.
- `scripts/coat.gd`: paint on beams and plates. `FINISHES` go with those in `shaders/structure.gdshaderinc`. `scripts/paint_gun.gd` puts it on, `scripts/paint_menu.gd` chooses it.
- `scripts/encounters.gd`: ships that turn up at random, what they do and when they notice you, and more of them in the Hive (`HIVE_NEXT`). A battle is two groups that are each other's `foe`. `REWARDS` is what beating a ship pays. `KINDS` and the times and distances are at the top. `scripts/pilot.gd` flies and aims each of them, and the drone.
- `scripts/radio.gd`: talking to other ships. It holds the contacts and the log and draws nothing. An antenna reaches `RANGE` metres; ships that see you talk to you without one. What the others say and how they answer is in `scripts/radio_mind.gd`; anything with the same `reply()` and `line()` can take its place (`flight.radio.mind`). What a group may do after talking is in `Encounters.decide()`. How long they wait before they shoot is `PATIENCE` in `encounters.gd`. The page is `scripts/controls/radio_page.gd`, the lines on the screen are `scripts/radio_lines.gd`.
- `scripts/docks.gd`: connectors between ships (P): drawing them together, holding on, who flies, and passing on ore and fuel. Reach, speed and amounts are at the top. The ships stay separate bodies.
- `scripts/feet.gd`: magnetic landing feet (L): pulling the ship in, holding on, and the lamps. Reach and speeds are at the top. A foot is a plate with `Part.foot` set.
- `scripts/controls/hinge.gd`: one hinge: how it turns, stalls, and stops at things in the way. The ship stays one body; everything on one side of the pin is moved within it. Strength and speed are in `Parts.DEFS`.
- `scripts/controls/hinge_set.gd`: all hinges and buttons of a ship: what is wired to what, and drawing and colliding while parts move.
- `scripts/controls/push_button.gd`: what a button does and looks like. A new kind of button starts here.
- `scripts/controls/panels.gd`: the panels buttons and screens sit on: where one may go (the seat, beams, plates, the edge of another panel), and what holds on to what. They weigh nothing and carry nothing for the hull (`Panels.light()`). `RAIL` is the bracket on the seat; the models come from `models/source/panels.py`, which has the same numbers.
- `scripts/controls/commands.gd`: what a button does besides working what is wired to it: flying, firing, throttle, dampers, connector, drones, lights. A new command is a line in `ALL`.
- `scripts/controls/panel_screen.gd`: the 2×2 screen: the messages of the radio, or speed, fuel and power.
- `scripts/markers.gd`: places marked on the screen, your own and the known ones. What other ships do is never marked.
- `scripts/controls/arm_screen.gd`: the screen on the astronaut's arm (G: at a component or in the seat it opens there, elsewhere at the page about you).  `suit_pages.gd`: its row of tabs, and the player and GPS pages. `ship_pages.gd`: its tabs, and the page most components have; new options for a component go there. `arm_pages.gd`: the pages of hinges and buttons.
- `scripts/starters.gd`: the ships a player can begin with: Kestrel, the Talon, a miner with two drills and stairs for a door, and the Mole, a small miner. It loads them ready-made from `ships/white-*.json`. Their designs are in `scripts/white_ships.gd`; after a change to one run `tests/bake_ships.gd`, `--import` and `tests/bake_pictures.gd`.
- `scripts/capital_ship.gd`: the design of the Meridian, the white capital ship (44 m), and of the drone that rides on it. It is also in `Starters.NAMES`, after the `Starters.SMALL` that fit into the ship printer.
- `scripts/pdc.gd` and `scripts/gunnery.gd`: point defence guns, and the targeting computers that aim them. One computer follows two ships. How far off they aim is in `Gunnery.STRAY` and `SCATTER`. The arm screen page is `scripts/controls/target_page.gd`.
- `scripts/swivel.gd`: the autocannon, railgun and laser on a ball joint, which turn towards the pilot's mouse (`Ship.mouse_point`) or towards `aim_point` for other pilots. `Swivel.kind()` is the fixed gun whose shots they fire. `scripts/gun_mark.gd` draws where they aim. Their models come from `models/source/swivels.py`, which cuts them out of the fixed guns.
- `scripts/carriers.gd`: drones that ride on connectors. K launches them and calls them back; they fly with `Pilot` and attack whoever the PDCs of their ship may shoot at. A connector with `setup.drone` comes with one. The fighters of a faction ride on its frigate in the same way until somebody shoots.
- `scripts/tight_yard.gd`: the tools those designs use, on top of `frame_yard.gd`: hulls whose rooms keep their air, walls and doors that press against their frames. `tight_door()` makes a door out of beams, plates and two hinges, with a button on either side. Every weld needs a beam, and a long plate pulls at the middle of its weld, so hulls hold better with their plates in short pieces. `tests/ship_tests.gd` works every door, walks through every room and flies the ships as hard as they go.
- `scripts/shipyard.gd`: the drone's ship, the frigate, the derelict and the asteroids.
- `scripts/ore.gd`: the ten kinds of ore and the veins in an asteroid. The shader does the same sum to draw them. What each kind looks like is in `shaders/ores.gdshaderinc`, in the same order.
- `scripts/items.gd`, `scripts/inventory.gd`: what can be carried, and the slots it lies in (the suit, or a storage part).
- `scripts/loot.gd`: things that float free. `scripts/inventory_screen.gd`: the suit and storage screen (I, or F at a storage part).
- `scripts/space.gd`: stars, Earth, Moon, sun and the light they give.
- `scripts/looks.gd`: materials for everything modelled in Blender (`models/*.glb`). `models/source/engines.py` makes `models/engines.glb` (extra large engine, cold gas thruster, connector), with Blender as a Python module. `models/source/works.py` makes `models/works.glb` and `models/components.glb`; it needs `outpost.py`, `kit.py`, `export.py` and `storage.py`, the scripts of the outpost and the storage rooms, beside it.
- `shaders/structure.gdshaderinc`: how beams, plates, armor, glass and rock are drawn.

## Survival mode

- `scripts/survival/survival.gd`: the game itself: money, stores, trading, orders and saving, in `user://survival.json`. Holes in the asteroid are not saved, and damaged ships come back whole.
- Creative mode is `Survival.start(true)`: the same world, but everything is free, and nothing is saved. `scripts/survival/spawn_screen.gd` is its F10 menu, `spawner.gd` makes the ships and finds room for them. `ship_clip.gd` copies, cuts and pastes whole ships there (Ctrl + C, X, V), `tests/clip_tests.gd` tests it. The pictures of ships in `textures/ships` are made by `tests/bake_pictures.gd`.
- `scripts/survival/market.gd`: all prices, the money you begin with, the 20 components (`COMPONENTS`: their ore and seconds) and what every ship piece and tool is made of (`make`). A new part needs a line here, with a `make` list; then the crafting table offers it by itself. The components of a piece have to sell for less than the piece costs. `build_from()` works out what a ship takes: ready pieces first, then components (20% more than at the table), then raw ore (50% more than through the refinery).
- `scripts/survival/works.gd`: the refinery and the crafting table of a station. They are modules (`add(kind, level)`) that stand side by side in `SLOTS` and share one tray; two of the same kind share the work, and a higher level works faster. So far every station has one of each at level 1, and nothing in the game adds or upgrades them yet. They work on their own time and are saved for each station. `works_screen.gd` is their screen.
- `scripts/survival/survival_world.gd`: puts Ceres, the larger asteroids and the stations in place.
- `scripts/survival/belt.gd`: the asteroid belt, 6 to 100 km out from Ceres, in four regions (`REGIONS`: where, how thick, how many rocks, how large). Rocks lie in loose groups (`GROUP`, `APART`), each within one ring, with empty space between them. `ZONES` says which ore each has, and `LARGE` lists the larger asteroids, three of them with a station of their own and a ring of small moons. `HIVE` is a dense, rich spot in the last region, marked on the screen, where `encounters.gd` sends more and larger groups. The stations are in `survival.outposts`, with their `id` and `name` as metas.
- `scripts/survival/specks.gd`: the particles of the belt, grit close to the eye and haze further off. Both are moved by their shaders, and `Options.grit` and `Options.haze` switch them.
- How the belt moves: it is made of rings around Ceres, and all of a ring goes round at one pace, slower further out (`scripts/survival/orbits.gd`: `PACE`). A rock stays inside its ring, so rocks that are left alone never meet. Real rocks are pushed back to their orbit when something knocks them out (`BACK`, `DRAWN`). `Orbits.flow(place)` is the velocity that counts as standing still at a place: dampers, the suit, speeds on screen and other pilots go by it, so use it for anything new that floats or flies in the belt. The larger asteroids go round without turning, and what `Belt.carry()` was given goes with them. `Belt.clock` is saved with the game.
- `scripts/speed_match.gd`: Ctrl + Z. What a ship or a suit keeps level with (`reference`) instead of `Orbits.flow()`: use `still()` of the ship or the astronaut for the velocity that counts as standing still for them. Switching the dampers ends it.
- Ships follow the mouse (`Options.mouse_aim`): `Flight.look` is how the pilot looks and wants the ship to lie, `_follow_look()` turns it there, `scripts/aim_marks.gd` draws the circle and the cross. With the option off the mouse moves `Flight.stick`, which is what tests that set the stick need.
- `scripts/survival/gravity.gd`: the weak pull of Ceres, up to 20 m above its ground and not in the hangar. It is the real one, 0.28 m/s². Dampers hold a ship up against it, unless it stands on the ground with nobody at the controls.
- `scripts/survival/fixed.gd`: a body too big to push or break, with a grid to find what is near. One in the belt goes its way (`moves()`, `go_to()`) and carries what stands on it.
- `scripts/survival/station.gd`: the outpost. `PLACES` lists its separate pieces and where they stand. Models are in `models/outpost.glb`, collision in `survival/collision.json` (boxes as corner and size, hulls as planes), materials in `survival/looks.json`. The cargo containers there hold things (`containers`), and they are saved with the game.
- `scripts/survival/storage_room.gd`: the storage room at each outer station. `KINDS` says what is in every box and which card opens the vault, `BOXES` where they stand. Models are in `models/storage.glb`, collision in `survival/storage.json`, the things found there in `models/loot.glb`. What was taken is saved with the game.
- `scripts/survival/tether.gd`: the yellow tether from the landing pad. The station only reaches the storage and tanks of the ship it is plugged into.
- `scripts/survival/big_rock.gd`: Ceres and the larger asteroids of the belt. Their ground becomes real rock near people, ships and drills. `_dig_caves()` lays out the caves. `survival/make_asteroid.py` makes the shapes, Ceres out of NASA's maps (needs numpy, scipy and pillow).
- `scripts/survival/deep_caves.gd`: the great caves of Ceres, one net of triangles made by `survival/make_caves.py` (run that again after a new Ceres). `BigRock._dig_shafts()` makes the ways in. They can't be dug.
- `scripts/survival/deposits.gd`: the ore of Ceres, clusters on the walls of its caves. `cluster()` has the shape of each kind.
- `scripts/survival/printer.gd`: the hologram and the four robots on two bridges that print a ship, all of it at once from the bottom up.
  It also repairs a ship that stands in the hangar, see `mend()`.
- `scripts/survival/shelter.gd`: the space inside the hangars where nothing gets damaged. If the hangar of the station changes, change `INSIDE` too.
- `scripts/survival/station_piece.gd`: the pieces a station is made of: what each costs, what belongs to it and where the first ones stand. `Station.put()`, `move()` and `remove()` change them, `Station.trouble()` says why one doesn't fit. `scripts/survival/planner_screen.gd` is the station desk at home, where the player does it. Use `Station.shift()`, `to_hangar()` and `spots` for places in a station, because pieces may have been moved.
- `scripts/survival/visitors.gd`: the ships that visit the home station, from landing to leaving, and what their people came for. `visitor.gd` is one such person, `station_paths.gd` finds their way around the pieces of the station (also after it was changed), and `talk_screen.gd` is what you see when you talk to one (F).
- `scripts/survival/trade_screen.gd`, `hangar_screen.gd`, `survival_panel.gd`: what is on screen.
- `sounds/make_station.py`: makes the station's sounds from recordings, see `CREDITS.md`. `cash`, `hose`, `release` and `joint1` now come from `make_real.py`; run that one last.

## Tests

- `godot --headless --fixed-fps 60 --path . -s tests/run_tests.gd`
- `godot --headless --fixed-fps 60 --path . -s tests/orbit_tests.gd`: the belt, and what has to keep level with it.
- `godot --headless --fixed-fps 60 --path . -s tests/build_tests.gd`: the hand, welding and building by hand. `tests/play_build.gd` takes pictures of them.
- `godot --headless --fixed-fps 60 --path . -s tests/select_tests.gd`: selecting, moving, copying and mirroring parts. `tests/play_select.gd` takes pictures.
- `godot --headless --fixed-fps 60 --path . -s tests/hinge_tests.gd`: hinges, buttons and the arm screen. `tests/play_hinges.gd` takes pictures of them.
- `godot --headless --fixed-fps 60 --path . -s tests/panel_tests.gd`: control panels, their screens and the orders of buttons. `tests/play_panels.gd` takes pictures of them.
- `godot --headless --fixed-fps 60 --path . -s tests/screen_tests.gd`: the arm screen's motor, dragging parts into the bar, the pick-up line and the ship's bars.
- `godot --headless --fixed-fps 60 --path . -s tests/marker_tests.gd`: the tabs of the arm screen, the player and GPS pages, and markers on the screen and in the saved game.
- `godot --headless --fixed-fps 60 --path . -s tests/connect_tests.gd`: branches on cables and pipes, the seat's pipe, and the tabs of the arm screen, the general one included. `tests/play_connect.gd` takes pictures.
- `godot --headless --fixed-fps 60 --path . -s tests/dock_tests.gd`: connectors, the extra large engine and the cold gas thruster, with the two ships in `tests/dock_ships.gd`. `tests/play_docks.gd` takes pictures.
- `godot --headless --fixed-fps 60 --path . -s tests/feet_tests.gd`: the landing feet on a pad, on Ceres, on an asteroid and on a deck that moves.
- `godot --headless --fixed-fps 60 --path . -s tests/grinder_tests.gd`: both grinders, and the cargo containers on ships and at the stations. `tests/play_grinder.gd` takes pictures.
- `godot --headless --fixed-fps 60 --path . -s tests/load_tests.gd`: the structure test. `tests/play_loads.gd` takes pictures of it.
- `godot --headless --fixed-fps 60 --path . -s tests/encounter_tests.gd`: who the others aim at, and what they do when they see you.
- `godot --headless --fixed-fps 60 --path . -s tests/radio_tests.gd`: warnings, answers, the antenna and the radio page. `SEED=3` in front tries another case. `tests/play_radio.gd` takes pictures.
- `godot --headless --fixed-fps 60 --path . -s tests/faction_tests.gd`: flies the red and blue ships, opens their doors, and tests paint. `-- red` or `-- blue` tests one side. `tests/play_factions.gd` takes pictures.
- `godot --headless --fixed-fps 60 --path . -s tests/storage_tests.gd`: walks through and loots every storage room. `tests/play_storage.gd` takes pictures of them.
- `godot --headless --fixed-fps 60 --path . -s tests/surface_tests.gd`: ship parts that share a plane are in different layers (`scripts/part_layers.gd`), so they don't flicker, and a ship can fly through the hangar.
- `godot --headless --fixed-fps 60 --path . -s tests/works_tests.gd`: the refinery, the crafting table, recipes and the three ways to pay. `tests/parts_tests.gd`: the button at the hangar's desk that orders all parts of a ship at once. `tests/play_works.gd` takes pictures.
- `godot --headless --fixed-fps 60 --path . -s tests/repair_tests.gd`: no damage in hangars, and repairs by blueprint. `tests/play_repair.gd` takes pictures.
- `godot --headless --fixed-fps 60 --path . -s tests/creative_tests.gd`: the start screen, creative mode and its F10 menu. `tests/play_creative.gd` takes pictures of them.
- `godot --headless --fixed-fps 60 --path . -s tests/capital_tests.gd`: the Meridian, its drones, and fighters on frigates (`-- ship`, `-- drones` or `-- riders` for one of them).
- `godot --headless --fixed-fps 60 --path . -s tests/wreck_tests.gd`: how devices lose pieces and shatter.
- `godot --headless --fixed-fps 60 --path . -s tests/pdc_tests.gd`: PDCs and targeting computers.
- `godot --headless --fixed-fps 60 --path . -s tests/swivel_tests.gd`: the guns that swivel. `tests/play_swivels.gd` takes pictures of them.
- `godot --headless --fixed-fps 60 --path . -s tests/survival_tests.gd`: plays survival mode through.

Pictures and data made by others are listed in `CREDITS.md`.
