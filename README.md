# Living Dungeon — a realistic 3D frontend for NetHack 3.6.7

The real **NetHack 3.6.7** runs inside this Godot 4.7.2 game. Its own map, rules
and turn logic build a 3D dungeon: NetHack's remembered map becomes rooms,
corridors, doors and stairs, the hero, the pet and the monsters walk on it cell
by cell, items on the floor are small 3D models, lighting follows NetHack's own
lit squares, and every step or command is resolved by NetHack itself. Models are
static GLB files animated only by code; every NetHack monster species uses a
real WeAreHack model.

![VoxHack (default): free walk, no dots or highlight](screenshots/03_voxhack_third_person.png)
![Turn-based mode: centre dots and the aim highlight](screenshots/04_turn_based_third_person.png)
![Pull-up map: the whole 79x21 level, dark squares are unexplored](screenshots/05_map_full_tiles.png)
![Pull-up map in ASCII mode](screenshots/07_map_ascii.png)
![Pull-up map with a selected cell and its actions](screenshots/06_map_selected.png)
![Map travel cursor](screenshots/08_map_travel_cursor.png)
![Popup keyboard, ABC layer](screenshots/09_keyboard_abc.png)
![Mobile command menu](screenshots/13_commands_menu.png)
![NetHack's inventory as tappable entries (no map fragments)](screenshots/14_inventory_window.png)
![Full message history: start story and all messages](screenshots/17_message_history.png)
![Minimap zoomed in (x2.5) with the − x1 + buttons](screenshots/18_minimap_zoomed.png)
![Pull-up map zoomed in (x2) around the hero with the − x2 + buttons](screenshots/19_map_zoomed.png)
![NetHack's character picker as Yes / No / All / Quit buttons](screenshots/01_character_picker.png)

More in [`screenshots/`](screenshots): `02` VoxHack first person, `10`–`12`
keyboard symbol, Meta and Ctrl layers, `15` third person after a step, `16`
first person after the step. The shot tour also takes `00_main_menu.png` (the
main menu), `01_name_entry.png` (the "Who are you?" name entry page with the
popup keyboard) and `02_character_picker.png`. The images in `screenshots/`
were not re-rendered after the model port, the feature props, the saves
system, the main menu and the sound effects; the main menu, the name entry
page, the status effect line, the coloured ASCII map, the minimap ASCII /
Tiles button and the item appearance models have no screenshot yet.

## Play it now

Test builds are attached to **GitHub Releases**:

- **[Latest test build](../../releases/latest)** - the newest Android APK, and Linux / Windows builds when exported.
- **[All releases](../../releases)** - every build shipped so far, newest first.

| Build | File in the release | Notes |
| --- | --- | --- |
| Linux | `LivingDungeon.x86_64` (+ `libnhhost.linux.so` next to it) | The full game. Used for the self tests and the screenshots. |
| Android | `LivingDungeon-debug.apk` | Debug-signed, arm64-v8a only, package `com.livingdungeon.looktest`. Contains the arm64 NetHack engine (`lib/arm64-v8a/libnhhost.android.so`, 16 KB page aligned) and all models and keyboard code. **Not yet tried on a phone.** |
| Windows | `LivingDungeon.exe` | Built, but there is no Windows NetHack library yet, so it starts the old look test scene (see below). Not run here. |
| From source | open `game/` in **Godot 4.7.2** | `godot --path game`. If the 3D assets are not imported yet: `godot --headless --path game --import`. |

`builds/` is generated locally with the Godot export presets (`Linux`, `Windows Desktop`, `Android`) and is listed in `.gitignore`, so exported binaries are never committed. Each exported build is uploaded to a GitHub Release as an asset (see [Releases and test builds](#releases-and-test-builds)).

## What is real NetHack and what the frontend adds

**From NetHack (everything about the game):**
- Character picker, role/race/alignment rolls, intro text, the whole game loop,
  combat, HP, experience, turns, monster AI, doors, searching, items, shops,
  prayers, level change (`>` / `<`), death and the end prompts.
- The map: `src/nh_sonde.c` (our probe) writes the 79×21 terrain row by row from
  NetHack's own map memory (glyphs) before every command, plus 21 rows of lit
  squares, the player's inventory, seen items and seen monsters. Only what the
  hero knows is in it: unknown cells stay dark rocks in 3D too.
- Monsters, items and stats come from the same probe: seen monsters (with the
  tame flag for pets), seen items, hero cell, HP/Pw/AC/Xp/Gold, weapon, branch
  number and depth.
- Input is a real terminal: NetHack's tty window port runs on an 80×24 pseudo
  terminal with a tiny termcap backend of our own (`win/tty/nh_termcap.c`, no
  ncurses). `game/scripts/nh_term.gd` emulates the screen, and
  `game/scripts/nh_session.gd` feeds keys and reads the probe.

**From the 3D frontend:**
- Level geometry, themed walls/floors, doors, stairs, water, lava, ice, the
  knight avatar, blood, monster hit/death effects, and the minimap + pull-up map
  (drawn from the probe: walls, floors, corridors, doors, stairs, water, lava,
  ice, altars, fountains, items, seen monsters, pet, hero arrow, aimed square,
  farlook/travel cursor). The pull-up map always shows the **whole 79×21 level
  grid** - dark unexplored squares included - and has an **ASCII mode** (button
  in the map header, and the corner minimap has its own **ASCII / Tiles**
  switch that flips both maps) that is NetHack's exact terminal map: each
  square shows the probe's `tty` glyph (from `mapglyph(glyph_at(x, y))`, the
  call the tty port uses) in **NetHack's own colour** - hero `@`, monster
  letters, items, traps and terrain. The colours are real: NetHack's `color`
  option is on (`BASE_OPTIONS` in `nh_session.gd`), so `mapglyph()` returns
  the CLR_* colour code of every glyph (before, every cell came back as
  NO_COLOR); `map_view.gd` maps NetHack's colour codes (0-15) to a readable
  terminal palette. The corner minimap stays cropped to the known cells.
- **Main menu (launch screen)**: the app opens on a main menu instead of a
  running game. It holds **Continue** (only with a save: the latest character
  with name/title, level, turns, HP and save time), **New character** (its own
  name entry page titled **Who are you?** — NetHack's own question: type the
  hero name with the popup keyboard or a real keyboard, then **Start game**),
  the list of **saved characters** (each row **Load** and **Delete**),
  **Tutorial** (a scrollable page with every control, gesture and rule),
  **Sound: on/off**, **Wizard mode: off/on** and **Quit**. Saves are loaded
  and deleted **only** here.
  Inside a game the button bar has **Menu** (saves quietly, then opens the main
  menu); there is no Save button, no saves list and no New game button in a
  running game, and no autosave while you play. The game saves only when you
  leave it: Menu, the app going to the background (it reloads that save when
  it comes back), closing the window, or NetHack's own `S` + `y` save. The main
  menu hides the in-game HUD (status, chips, buttons, minimap).
- **Wizard mode (NetHack's debug mode)**: the main menu switch **Wizard
  mode: off/on** (kept in `user://settings.cfg`, section `debug`, key
  `wizard_mode`) makes new characters start with NetHack's own debug option
  `playmode:debug`: `Ctrl+W` wishes for any item, `Ctrl+T` teleports, the
  `#wiz...` commands exist and death asks `Die? [yn]` first. The frontend
  waits for that answer before it shows any death state: **No** (or Esc)
  revives the hero (NetHack's `OK, so you don't die.` and `You survived that
  attempt on your life.`) with no death banner and no red tint, and play goes
  on; only **Yes** is the real death (death banner, end prompts, save slot
  removed). The menu status
  line says what the switch does. NetHack names the hero `wizard` itself in
  this mode, so wizard games save under the name `wizard`. The shipped
  `sysconf` lists `WIZARDS=*` (that list only says who *may* use debug mode;
  debug mode itself is off unless NetHack is started with `playmode:debug`,
  which only this switch does). Wizard mode is NetHack's own testing mode;
  game rules behave differently in it by design.
- **Status box (top left)**: holds only NetHack's own two status rows (name,
  title, attributes; Dlvl, `$`, HP, Pw, AC, Xp, T) and the `Status:` line
  below them - no title, no weapon, no controls text. All controls and rules
  are in the main menu's **Tutorial** page.
- **Status effects from NetHack's status row**: NetHack's own conditions
  (`Hungry`, `Weak`, `Fainting`, `Confused`, `Blinded`, `Hallucinating`,
  `Levitating`, `Stunned`, `Deaf`, `Burdened` ... `Overloaded`, `FoodPois`,
  `Strngl`, `Slimed`, `Stone`, `TermIll`) are read from row 23 of NetHack's
  screen and shown in the status panel as a `Status: ...` line (words as in
  NetHack, e.g. `Status: Hungry Confused`). It is hidden while no condition is
  active. NetHack itself resolves every effect; 3D visuals for them are still
  to come.
- **Sound effects**: 29 short Ogg Vorbis **recorded** sounds
  (`game/assets/audio/`, played by `game/scripts/nh_sfx.gd`, sources in
  [CREDITS.md](CREDITS.md)): footsteps for every new hero square (10
  variations), pickup (3), coins for gold (2), a hit (3), the hero getting hurt
  (3), a door opening, closing or creaking (5) and the hero's death (3). They
  are real foley / voice recordings (Kenney "RPG Audio", CC0, and rubberduck
  "80 CC0 creature SFX", CC0); no generated tones. One variation is picked at
  random for each sound (never the same twice in a row). They come from the
  NetHack state and message line (`You hit ...`, `The door opens.`, the
  `a - ...` pickup line ...). Sound is on by default and switches off in the
  main menu (kept in `user://settings.cfg`). No music.
- **Minimap zoom**: **− / +** buttons under the corner minimap (x1, x1.5, x2,
  x2.5), mouse wheel over the minimap, or a pinch on touch screens. Zooming
  keeps the minimap's footprint and shows a smaller crop centred on the hero with
  bigger cells, so it stays readable on a phone.
- **Pull-up map zoom and pan**: **− / +** buttons in the pull-up map header (x1,
  x1.5, x2, x2.5), the mouse wheel over the map, or a pinch on touch screens.
  Zooming keeps the map footprint and shows a smaller crop with bigger cells,
  centred on the hero (or on the farlook / travel cursor while it is active),
  so the map stays readable on a phone. At x1.5 and closer you can drag the map
  to pan; it follows the hero again as soon as the hero moves. A tap without a
  drag still selects a cell.
- **Messages and history**: NetHack's last 3 messages sit in a small log at the
  top centre. Tap it to open the **full scrollable history** of the game: the
  start story and welcome text, every text page and every later message, so
  nothing is cut off. The intro pages stay open (scrollable, with a **More**
  button) until you tap More or press Space. During play, plain `--More--` text
  pages - such as the result of picking up a single item - do **not** open a
  popup: NetHack's page is dismissed at once and its lines go to the log.
  A page stays open only before the game starts, in the welcome text, in
  farlook/travel cursor mode, while typing, or when the hero dies. NetHack's
  status rows (the character's stats and the `Dlvl/$/HP/Pw/AC/Xp/T` line) are
  never copied into a text page or the message log, even when a `--More--`
  page covers the whole screen.
- **Doors follow NetHack in place**: a closed door shows the wooden leaf, an open
  door swings it on its hinge, a doorway (`+`) is only the frame. The level is
  not rebuilt when a door opens or closes.
- **Lighting from NetHack's lit squares**: every connected lit area (rooms and
  lit corridors) is covered evenly with shadowless ceiling fill lights, so no
  lit room is darker than its neighbour; dark areas get no fill light and stay
  dark beside the hero's lantern. (Fill lights: energy 3.1, range 17 m, at
  most 18 per area; ambient light 0.85; lantern: energy 1.9, range 11.5 m.)
  A closed door glows softly until it opens; a
  few decorative wall torches sit only in lit areas.
- **Hero and monsters**: **all WeAreHack models are ported**: all 400 GLB monster
  and pet models of WeAreHack's three sets are in the game; 399 NetHack species
  map to 388 of them (`game/scripts/species_data.gd`, generated by
  `tools/gen_species_data.py` from WeAreHack's monster list, its curated sizes
  and `KIPPEN` straightening angles; NetHack's size class is kept as `size`),
  including all
  pets, all dungeon folk, blobs,
  eyes, plants, reptiles, insects, spiders, undead and demons, and the three
  humanoid werecreatures (`WERECREATURE_HUMAN`: `NH_At_Wer*.glb` when the
  probe reports the human form with map letter `@`, the animal model otherwise).
  NetHack's unique monsters carry a capital first letter in `monst.c` (`Angel`,
  `Archon`, `Aleax`, `Death`, `Orcus`, `Wizard of Yendor`, ...; 62 of the 390
  names) while the SpeciesData keys are lower case: `species_def_for_probe()`
  in `nh_main.gd` folds the probe's `mname` to lower case before the lookup, so
  these monsters too get their real WeAreHack model (the winged
  Angel/Archon/Aleax figures, the Ki-rin, Death, ...) instead of the plain
  capsule stand-in that showed as a floating blob. The hero avatar is WeAreHack's
  knight model (`NH_At_Ritter.glb`). The port (`tools/port_models.gd`, run for
  all 400 files by `tools/port_all_models.sh`) keeps the finest Godot mesh LOD
  (about 20k triangles; the old port kept ~8-10k and looked visibly decimated),
  writes the base colour at 512 px with **dilated texture gutters** (the
  black atlas gaps around the UV charts are filled with chart colours, so
  mipmaps no longer pull dark blotches onto the models - the old 320 px port
  showed black spots), and keeps the original 256 px normal and roughness/AO
  maps. Each monster is animated in code (idle, hop, hit flash, death topple).
  Monsters turn to face the hero's real position when close.
  **Monsters use WeAreHack's own curated sizes.** The height comes from
  WeAreHack's `grafik/monster.gd` rules (`tools/gen_species_data.py`):
  `GROESSE_PETER` wins, Rogue-set models use `NH_ROGUE_GROESSE` then
  `MONSTER_GROESSE`, and every other model uses its `monster_namen.txt` height
  capped at 3.0 m and at least 0.8 m (`GROESSE_PETER` can be lower: baby
  crocodile 0.35 m, newt 0.40 m). So a newt is 0.40 m, a killer bee 0.80 m,
  a kobold 1.20 m, a goblin 1.30 m, a gnome 1.50 m, a hobgoblin 1.60 m, an
  Angel 1.80 m, a knight 2.40 m, an Archon or ki-rin 2.60 m, and a red dragon,
  storm giant or Orcus 3.00 m (under the 3.6 m dungeon ceiling); the animal
  werewolf stays 1.00 m while its human form (`WERECREATURE_HUMAN`) is 1.80 m.
  NetHack's size class (`MZ_TINY` ... `MZ_GIGANTIC` from `src/monst.c`) is
  still stored as `size` in `SpeciesData.SPECIES`; `SIZE_HEIGHT` is the class
  reference table (medium = the 1.80 m hero and human werecreatures), and
  `ALIAS_SIZE` still gives the class of the ten alias keys (centaur, demon,
  dragon, mimic, nymph, piercer, unicorn, violet fungi, zombie and the long
  worm tail segment). Hop heights, floater/jelly flags and `KIPPEN` angles are
  kept. A giant beetle no longer floats (WeAreHack's word list matched "bee"
  in "beetle").
  "bee" in "beetle").
- **Dungeon features**: WeAreHack ships no models for dungeon features (its
  placeholders are plain cylinders with labels), so they are built in code
  (`game/scripts/feature_models.gd`): fountains (stone basin, water, jet),
  altars (dais, block, bowl, candles), thrones (chair, cushions, gold knobs),
  graves (headstone, earth mound), sinks (pedestal, basin, tap), trees (trunk,
  branches, foliage), drawbridges (plank deck, iron bands), iron bars (a cage
  that fills the cell and blocks it) and traps (WeAreHack's own
  `k_floor_tile_big_spikes.glb` spike tile, fitted flat on the square).
  Fountains, altars, thrones, graves, sinks, traps and drawbridges are
  walkable floor: the VoxHack body and the walk path go over them; only trees
  (`T`) and iron bars (`B`) are built cells that block the body.
- **Item models on the floor: built from NetHack's own description.** The
  probe writes for every floor item NetHack's displayed name (`xname()`), its
  **appearance description** (`OBJ_DESCR(objects[otyp])`: potion colour, scroll
  label, wand material, ring metal, amulet shape, gem colour) and its
  **colour** (`oc_color`). NetHack shuffles potion/scroll/wand/ring/amulet/gem
  descriptions and colours together at game start, and the tileset remaps the
  tile by description, so the 3D model follows the description and colour only
  and **never spoils identification**: a white potion is white (a bubbly potion
  bubbles, a smoky one is dull), every bag and sack uses the same bag model, a
  towel is folded cloth with a stripe (not a key), a worthless gray glass gem is
  cut like a real gem, a scroll is a rolled parchment whose label colour comes
  from its label text, and a ring, wand or amulet follows its metal, shape and
  stone colour. Unknown appearance words fall back to colour and class.
  Floor items are drawn larger than life so they read from a few cells away in
  the 3D view (`ItemModels.size_for()`): boulder 1.75 m (fills a corridor,
  near hero height), chest 1.15 m, large box 1.05 m, statue 1.75 m, long sword
  1.3 m, wand 0.52 m (short 0.44, long 0.64), scroll 0.46 m, towel 0.42 m,
  potion 0.38 m (bottle filled with its liquid colour), ring 0.22 m, amulet
  0.24 m, gem 0.20 m (gray stone 0.22 m, rock 0.26 m), sack 0.62 m, key 0.28 m,
  coin stack 0.28-0.52 m; weapons, armor and tools are scaled up by about a
  quarter. Every item rests on the floor and stays still (no
  bobbing, no floating, no spinning); weapons, wands and brooms lie flat.
  `game/scripts/item_models.gd` builds all of it: weapon and armor GLBs from
  `game/assets/items/` plus procedural models (potions, scrolls, wands, rings,
  amulets, gems, gray stones, tools, food, chests, boxes, boulders, statues).
  **Weapons and projectiles have an explicit table of all 67 NetHack weapon,
  projectile and weapon-tool names** (58 + 6 + 3 from `objects.c`): the probe
  reports singular floor item names (`xname_flags(otmp, CXN_SINGULAR)`), and
  `ItemModels.weapon_key()` resolves plural floor stacks ("darts", "arrows",
  "worm teeth"), unidentified descriptions ("throwing star", "bamboo arrow",
  "runed broadsword", "broad pick", "thonged club", "iron hook") and erosion
  prefixes. A single dart is a 0.55 m dart model (slim shaft, point, three
  flights), never a sword or an arrow bundle; arrows, crossbow bolts, shurikens,
  boomerangs, worm teeth, rubber hoses, bullwhips, maces, morning stars, flails,
  clubs, unicorn horns and all 16 polearm types are built in code, and no
  unknown weapon falls back to a sword. `arrow_bundle.gltf` is a listed spare
  in `REPLACED_MODELS`.
  **Every comestible has its own model**: the model is built from the food
  name the player reads (never a hidden identity): a corpse is a carcass with a
  rib cage and a leg bone, a slime mold is a wet green mound with darker spots,
  tripe is a ridged slab, an egg an ovoid, meatballs and meat sticks are
  separate shapes, every fruit and vegetable has its colour and form (apple,
  orange, pear, melon with stripes, banana bunch, carrot with leaves, garlic
  bulb, strawberry, kelp frond, eucalyptus leaf, sprig of wolfsbane), pies,
  pancakes, candy bars, fortune cookies, lembas wafers, cram, food ration
  packets, K-ration and C-ration boxes, tins and the pudding globs (gray,
  brown, green, black) all differ; the two generic plate-of-food GLBs are no
  longer used. **The built models are textured**: 128 px grey tiles made once
  in code (grain, wavy wood grain, mottled stone with cracks, twill cloth,
  brushed metal with scratches, lumpy food with pores) are mapped triplanar
  and multiply each material's colour (plus a roughness tile), and boulders,
  statues, books, tins, armor bits and food use the matching kind, so the
  fillers show detail at close range instead of one flat colour; the built
  cylinders, spheres and rings use finer meshes (20-sided cylinders, 18×9
  spheres, 24×10 rings). `model_info`
  reports how many materials carry a texture (`tex`). The look test checks
  that every item model file is either used or listed in
  `ItemModels.REPLACED_MODELS` (old fixed-colour bottle GLBs, a wand, a
  necklace, a key, a parchment and the two plate-of-food models that the
  appearance models replaced); `k_floor_tile_big_spikes.glb` is the trap model
  on `^` squares.
- **Two movement modes (F2 or the Mode button switches any time)**:
  - **VoxHack (default)**: real-time free walk like VoxHack's player model. Hold
    the arrow keys (Up/Down walk forward / back, Left/Right strafe left / right,
    relative to the view), or **click / tap a square in the 3D view to walk
    there**, and the body moves freely in any direction at 5.2 m/s
    (about 0.46 s per 2.4 m cell; a gentle joystick tilt walks slower), with
    smooth wall sliding and no stops at cell borders. The NetHack hero square
    follows the body cell by cell: the step key goes out as the body crosses a
    cell border, the body walks on while NetHack answers, and the next step
    follows at once. Closed doors open as you walk against them, in horizontal
    and vertical walls alike (the door jambs only block at the sides of the
    opening); if the body pushes at a doorway off the centreline (shoulder
    against the wall) the **doorway funnel** slides it along the jamb into the
    opening, so it never gets stuck in a doorway; locked doors stay shut. A refused step (locked door, unseen
    monster, boulder) stops the body at the cell border until you change
    direction. **Release stops at
    once**: when you let go of the stick or key the body stops on the same
    frame. The mouse looks and turns the view. **No centre dots and no
    highlight.** **Time stands still completely while the hero stands still**:
    NetHack gets no command and no turn passes until you move again. On touch screens drag the lower left of
    the 3D view as a **joystick** (tilt = speed, release = stop) or **tap a
    square to walk there**; the 8-way pad is hidden in VoxHack, as it was in
    the look test. PC uses the arrow keys, the mouse and **left click to move**.
    **W A S D are never movement keys**: they go to NetHack as its own commands.
    A click / tap-to-move walk follows a path over the known map around walls,
    opens doors like a normal step, and stops at the clicked square, at a
    refused step or as soon as you use the arrows, the stick or a key. A seen
    hostile monster next to the hero is attacked; a farther monster is walked up
    to. **Pets do not block the free walk**: stepping into a tame pet's square
    swaps places with it, as NetHack does ("You swap places with your little
    dog."); the click / tap-to-move path crosses a pet's square too and goes
    around hostile monsters.
  - **Turn-based**: one step per tap (the 8-way pad appears again / arrow Up),
    Left/Right aim 45° for free, Down steps back; **click / tap a square** and
    the hero steps along the path there (one step at a time, ~130 ms apart)
    until it arrives or you give another input. Yellow centre dots and
    the gold highlight on the aimed square are shown (red = monster there, blue
    = stairs). Time stands still while you wait.
- **Interactive pull-up map**: the whole 79×21 level at x1 (dark squares are
  unexplored); a click or tap anywhere on the corner minimap (or **Map**) opens
  it. Android sends an emulated mouse click for every touch; the mouse press
  that belongs to the tap that opened the map is swallowed, so it cannot hit
  the map and close it again.
  It has an **ASCII** button that switches to NetHack's exact terminal map
  (the probe's `tty` glyphs and colours) and **− / +** zoom buttons in the
  header (x1, x1.5, x2, x2.5; wheel
  or pinch also work) that zoom in on the hero or cursor; drag the zoomed map
  to pan. The grid, doors, pet, hero arrow, farlook and travel cursors are live.
  Tap any cell, then **Look here** (`;` farlook, full description with
  `--More--`) or **Travel here** (`_` travel). The cursor also moves with the
  arrows, the stick or a tap on the map while it is open. **The map stays open while you
  walk**, so you can travel, watch the arrow move, then tap again. `Esc` cancels
  a cursor, `M` or the dimmed backdrop closes the map.
- **Prompts on screen (touch and desktop)**: NetHack's yes/no questions get
  named buttons (**Yes / No / Quit / All**), the default answer highlighted, and
  no extra Enter/Esc buttons; Esc is only offered where it does something
  (menus, item lists, direction prompts, typed answers). Direction questions get
  a 3×3 direction pad of **drawn arrows** (no text labels; tooltips say
  "Ahead on your screen", "Left on your screen", "Behind-right on your
  screen", ...) **relative to the view**, around a centre button **Here [.]**:
  with the camera turned (it
  follows the hero in VoxHack) the up arrow still means the map direction ahead on
  screen, the same as the walk controls, and the physical arrow keys answer a
  direction question too. **Here [.]** sits in the centre and sends NetHack's
  `.` (self), so `#chat` talks to your own square and a kick or `#loot` on your
  own square is accepted. So `#chat` toward a creature beside you on screen
  works beside a turned camera. `#chat` with a direction where no creature
  stands adds the note "Nothing happens: there is no creature in that
  direction to talk to." (NetHack itself stays silent there), and its prompt
  says that a direction needs a creature; menus, item lists and pick-up lists
  become tappable rows.
  The text and rows of a prompt sit in a **scrollable** body, so long pages and
  long menus scroll inside the panel instead of being cut off. On touch screens
  a finger drag scrolls the prompt rows, the Commands menu and the message
  history (a tap still picks a row). An open prompt
  dims and blocks the screen behind its opaque panel, and in-game menu info
  shows only the category headings read from the menu column - map fragments
  never appear in a menu any more. The popup keyboard closes by itself when a
  typed prompt ends.
- **Mobile commands**: 2×8 quick chips for the most-used commands, a full
  Commands menu (87 commands: every normal NetHack 3.6.7 `extcmdlist[]` entry
  except `shell`, `suspend` and `exploremode`, plus the frontend's Save, Quit,
  Help and Extended entries; including **Kick** `^D`, **Loot / open container**
  `#loot`, **Force a lock** `#force`, **Take off all armor** `A`, **Dungeon
  overview** `^O`, ...; while the main menu's **Wizard mode** switch is on, the
  menu also lists NetHack 3.6.7's 20 wizard-mode commands below them - the six
  `WIZMODECMD` control keys `^W` Wish for something, `^G` Create a monster,
  `^I` Identify all items, `^E` Reveal hidden things (detect), `^F` Map the
  level, `^V` Teleport to another level, and the 14 `#wiz...` extended commands
  `#wizintrinsic`, `#polyself`, `#levelchange`, `#wizwhere`, `#wizsmell`,
  `#lightsources`, `#wmode`, `#timeout`, `#vanquished`, `#seenv`, `#vision`,
  `#wizmakemap`, `#stats`, `#wizrumorcheck` - as purple-tinted buttons under a
  "WIZARD MODE COMMANDS" heading; the fatal crash test `#panic` and the
  `#ifdef DEBUG` wizbury/migratemons entries are left out), and a popup
  **gurr-style keyboard** with four layers
  (ABC, `?123`, Meta, Ctrl) that opens by itself for text prompts. The **ABC
  layer has a wide Space bar** (3 units, row 4) and the `?123` layer has `:`,
  so names and wishes take spaces without switching layers. Every key on
  the **Ctrl** and **Meta** layers sends its NetHack key (`^D` kick, `^O`
  dungeon overview, `^P` previous messages, `^R` redraw, `^T` teleport, `^X`
  attributes; `M-a` adjust, `M-c` chat, ...). NetHack's `#` extended command
  line is recognized as a text prompt too, so a command typed with the popup
  keyboard (`#` then `loot`) shows NetHack's autocomplete and its Enter answer.
  All 87 commands of the list and all 20 wizard-mode commands work through the
  real UI path, extended commands such as `#chat`, `#name` and `#loot` included.
  The popup keyboard layout also honors the display's left/right safe-area
  insets, so keys are not clipped by a notch or rounded screen corners.
- **Android Back button**: in the main menu it goes Back from the name entry
  page, otherwise it leaves the app; in a game it closes the topmost open
  panel (message history, Commands menu, map cursor, pull-up map, popup
  keyboard) first. If the popup keyboard is closed and a NetHack prompt is
  open, Back cancels the prompt with Esc and keeps the game running (it no
  longer saves and exits from a prompt). With nothing open it saves and
  leaves the app.
- **Pickup and item questions**: picking up a single item is one step -
  NetHack picks it up at once and prints its pickup line (`a - a +1 long
  sword.`). That line is a plain message: it goes to the log and **no popup,
  no "Choose an entry" list and no follow-up question** appears. NetHack's
  message line (row 0, text from column 0) is never read as a menu; only real
  indented menu rows (a question line, `(end)`, headings) become buttons. When
  several things lie on one square, NetHack's `Pick up what?` menu is
  multi-select (tap rows to toggle, Select all, "Take all selected [Enter]");
  a "You pick up: ..." line joins the message log. Inline item prompts
  (`[abcde or ?*]`) list your inventory items by name as a one-tap list (no
  checkboxes, no confirm step); NetHack's compacted letter ranges
  (`[f-jp or ?*]` = f, g, h, i, j, p) are expanded; `*` opens an inventory
  pick list; `$` (gold) in a prompt like `[$a-m or ?*]` is listed too.
- **Inventory window (`i`)**: shown as a scrollable list titled **Inventory**
  (not "Menu"). NetHack's class headings (Coins, Amulets, Weapons, Armor,
  Comestibles, ...) are small gold labels between the item buttons, in screen
  order. A long inventory is paged by NetHack (`(1 of 2)` on row 23) and fills
  the item row 22 too: both rows are read, and the top-left status box keeps
  the hero's real status (window rows never replace it).
- **Chests, loot and containers**: use **Loot / open container** (`#loot`) in
  the Commands menu (or apply a container from the inventory). `Do what with
  the chest?` is a one-tap menu (`: - Look inside the chest`, `o - take
  something out`, `i - put something in`, ...). The take out / put in lists
  (`Take out what type of objects?`, `Take out what?`, `Put in what?`) are
  multi-select: tap rows to toggle `[x]`, **Select all**, **Take all selected
  [Enter]**. `$` (gold) rows and `:` rows are tappable, `#` counts as selected
  like `+`, and any NetHack menu that stays open with a toggled mark after a
  tap is learned as multi-select too.
- An aim highlight on the square the camera points at: gold = floor, red = a
  seen monster is there, blue = stairs. Up/W steps or walks into that square
  (and attacks a monster there), Left/Right turn the aim 45° for free, Down
  steps backwards. Click / the Attack button also attacks the monster in the
  lit square.

**Not yet (on purpose, for later):**
- Audio: no music; only the small set of recorded sound effects above.
- NetHack status effects in 3D: the conditions themselves work and are shown
  as text in the status panel (`Status: ...`), but they have no visual effect
  yet (no blur for hallucination, no darkening for blindness, ...). Lighting
  follows NetHack's lit/dark field plus the hero's lantern.
- Windows (and any platform without `libnhhost`): there is no Windows
  `libnhhost` library yet (`nhhost.gdextension` lists Linux x86_64 and Android
  arm64 only), so `LivingDungeon.exe` starts the old look test scene
  (`game/main.tscn`) and cannot play NetHack. The models, the item appearance
  models and the UI features are the same files and scripts on every platform
  - nothing is simplified for phones. The mobile-friendly controls (quick
  chips, bottom button bar, 8-way turn pad, drag joystick, popup keyboard,
  touch scroll) are plain Godot UI, and **on a desktop window (Windows, Linux,
  macOS) they start hidden** so the screen shows only the 3D view, the status
  panel, the message log and the minimap. The main menu has an **On-screen
  controls: on / off** switch (next to the Sound and Wizard mode switches) to
  turn the touch UI on or off at any time; the choice is saved in
  `user://settings.cfg` (`[display] touch_controls`). A touch device
  (Android, iOS) and the headless self tests start with the controls on.
  Status panel, message log and the prompt panel (with its named buttons)
  stay on screen in both cases. The renderer is `mobile` (Vulkan) on every
  platform. A Windows build needs `libnhhost.windows.dll` and an entry in
  `nhhost.gdextension` before it can play NetHack; neither exists yet.
- **On a phone** the **On-screen controls** switch stays on: the app refuses
  to hide the touch controls (with a note) because a phone has no hardware
  keyboard to replace them. The 3D viewport also keeps clear of display
  cutouts and gesture bars through `DisplayServer.get_display_safe_area()`
  (mobile only).

## How to play

The app opens on the **main menu**. **New character** opens the name entry
page titled **Who are you?** (NetHack's own question at the start): type the
hero's name (letters, digits and `_`, up to 16 characters) with the popup
keyboard (it opens by itself) or a real keyboard and tap **Start
game** / press Enter; **Back** returns to the menu. The name goes to NetHack as
its `name:` option, so NetHack does not ask its own "Who are you?" a second time
and its own screens appear as a panel at the bottom centre with tappable
buttons: first the
character question (Yes / No / All / Quit), then the rolled character
(`y + Yes; start game` ...), then the intro pages. **Continue** loads the
latest save; a row in the **saved characters** list loads that save, **Delete**
removes it. Each intro page stays open until you tap **More** or press Space; the
whole text is in a scrollable area and is also kept in the message history
(tap the message log at the top centre to read it again at any time). After
that the map is on screen. The game starts in **VoxHack** mode; press **F2** or
the **Mode** button for turn-based mode.

- **Prompts, menus, pick-lists**: every NetHack menu line (`a - long sword`,
  `y + Yes; start game`) becomes a button.
  - **Multi-select menus** (like `Pick up what?`, `Take out what?`, `Put in
    what?`, `What would you like to drop?`): tap a row to toggle it (selected
    rows show `+`), use **Select all**, then **Take all selected [Enter]**
    (sends Enter). The log then says what was picked up.
  - `[ynq]` / `[yn]` style questions become named answer buttons (Yes, No,
    Quit, All …; `[ynq] (n)` highlights the default answer). Esc is only added
    for menus, item lists, direction prompts and typed answers.
    Direction questions ("In what direction?") get the 3×3 view-relative pad
    (Up = ahead on screen; the arrow keys work too). A plain `--More--` page
    gets a single **More** button; during play
    such pages are dismissed for you and only go to the message log.
  - **Item questions** (`What do you want to eat? [b or ?*]`) show your
    inventory items as buttons with their names; `*` opens the full pick list.
  - **Text prompts** (wishes, genocide, names, annotations): the prompt stays
    visible, its own input field inside the panel shows the typed text live
    (with a `_` cursor, or "Type here ..." before typing), and the popup
    keyboard opens by itself. Tapping the field brings the keyboard back if
    the player hid it for this prompt. If the keyboard is closed, Back cancels
    the prompt instead of leaving the game.
- **Popup keyboard (`Keys` button)**: lays out the keys after gurr's Android
  NetHack keyboard: ABC layer `q w e r t y u i o p` / `a s d f g h j k l` /
  Shift `z x c v b n m` DEL / `?123 Ctrl Space < > , Enter`. `?123` has the
  digits and symbols, `Meta` sends `ESC`+key for NetHack's `M-` commands
  (NetHack runs with `altmeta` so these arrive as Meta), `Ctrl` has the
  control keys (`^A`, `^D` kick, `^E`, `^I`, `^O` overview, `^P` previous
  messages, `^R` redraw, `^T` teleport, `^X` attributes, `^V`). Shift shows
  capitals on the letter key caps and is one-shot: it clears itself after the
  next letter or after DEL, Enter, Esc, Space, a symbol, a digit, Ctrl or a
  layer switch. Tap "Hide keys" or swipe down to close it. Typing an extended
  command with the
  keyboard works: tap `#` on the `?123` layer, type `loot` (NetHack's
  autocomplete shows `# loot` on the top line while you type) and tap Enter -
  the panel keeps the typed text visible as a prompt.
- **Quick bar**: 2 rows of 8 chips: Pick up, Inv, Eat, Quaff, Read, Wield, Drop,
  Wear / Open, Search, Look, Rest, Down `>`, Up `<`, Travel, Zap.
- **Commands button (or F1)**: a scrollable menu of 87 commands (all normal NetHack commands except shell, suspend and explore mode, plus Save/Quit/Help/Extended) with
  their keys (Pick up `,`, Kick `^D`, Eat `e`, Quaff `q`, Read `r`, Wield `w`,
  Wear `W`, Zap `z`, Throw `t`, Inventory `i`, Open `o`, Search `s`, Rest `.`,
  Look `;`, Travel `_`, Down/Up stairs `>` `<`, Force a lock `#force`, Loot
  `#loot`, Pray `#pray`, Offer, Turn undead, Dip, Rub, Invoke, Tip, Chat, Untrap,
  Ride, Sit, Wipe, Adjust, Enhance, Name, Annotate, Jump, Attributes, Dungeon
  overview `^O`, Conduct, Help `?`, Options `O`, ...). Tap one; it closes the
  menu and sends the keys. Then answer NetHack's prompts in the panel. A finger
  drag scrolls the list.
- **Farlook**: press `;` (or the Look chip): a look bar opens **without the
  map** and shows NetHack's own farlook description of the square (the probe's
  `do_screen_description` text, e.g. "a trap (arrow trap)", "a fountain").
  **Ahead** moves the cursor to the square in front of the hero, a tap / click
  on the 3D view moves it to that square, arrows / the stick move it, **Look
  here** confirms (NetHack's `getpos`: full description with `--More--`),
  **Open map** opens the big map with the same cursor, **Cancel** / Esc leaves
  the cursor mode.
- **Travel**: press `_` (or the Travel chip): the map opens with a cursor and
  a footer: **Travel here** / **Clear** (on the map, tapping the pet's or
  another cell shows its description and the actions right away). NetHack
  remembers its last travel destination after an interrupted travel
  (`iflags.travelcc`), so the next travel cursor could start on the old
  destination and call an explored cell "unexplored"; the frontend sends `@`
  with every travel cursor request (getpos: start on the hero), so a new
  travel always describes the newly tapped cell. Move the
  cursor with the arrows / stick / pad or a tap on the map; **Travel here**
  walks the hero there; **Cancel** or Esc leaves the cursor.
- **Keyboard (desktop)**: every letter key goes straight to NetHack, like a
  terminal: **W A S D are NetHack's own commands** (`w` wield, `a` apply, `s`
  search, `d` drop; **Shift+W / A / S / D** give the uppercase commands `W`
  wear, `A` take off all armor, `S` save, `D` drop item type), plus
  `h j k l y u b n`, `e eat`, `q quaff`, `i inventory`, `,` pick up, `>`
  stairs, `#pray` Enter, and so on. Enter, Esc, Backspace, Ctrl keys and Alt
  (Meta) keys work too: **Ctrl+letter** sends the control code (`Ctrl+D` kick,
  `Ctrl+O` dungeon overview, `Ctrl+P` previous messages, `Ctrl+R` redraw,
  `Ctrl+T` teleport, `Ctrl+X` attributes) and **Alt+key** sends NetHack's `M-`
  command (`ESC`+key). Only the frontend keys stay with the frontend: the
  **arrow keys** move (hold to walk/strafe in VoxHack, step/aim in turn-based),
  **left click** walks to the square under the crosshair (with a free mouse
  pointer: under the pointer; a monster next to the hero is attacked), and
  **Tab, M, F1, F2** are the view, map, command and mode keys. `h j k l` also
  step in VoxHack.
- **Main menu, character name, saves and bones (all real NetHack, `game/scripts/nh_saves.gd`)**:
  - **Launch shows the main menu** (no game auto-starts, no process runs until
    you pick something). It has **Continue** (only when a save exists, with the
    latest character's name/title, level, turns, HP and save time), **New
    character**, the saved characters (rows with **Load** and **Delete**),
    **Sound: on/off** and **Quit**, plus a status line ("Saved ... at turn N.",
    "Deleted the save of ...").
  - **New character: own name entry page, titled "Who are you?"** (NetHack's
    own question at the start). Type the hero name with the popup
    keyboard (opens by itself, hides above the menu) or a physical keyboard;
    the field shows the name and a cursor. Allowed: `A-Z a-z 0-9 _`, up to 16
    characters (other keys are ignored, DEL removes the last letter, the
    message line tells why). Empty name: "Type a name first.". A name that
    already has a save is refused ("... already exists. Load it from the list
    or type another name."). **Start game** (or Enter) passes the name to
    NetHack as its `name:` option, so NetHack goes **straight to the character
    picker** and does not ask its own "Who are you?" again - on Android
    `getlogin()` returned a name, NetHack skipped its name question and the
    player could not name the hero. **Back** (or Esc / Android Back) returns to
    the menu.
  - **Saves only on the main menu, and only when you leave**: a running game
    has **Menu** in the button bar (it stops the walk, closes an open prompt,
    saves quietly with NetHack's own save command and opens the main menu
    with "Saved <name> at turn N."). There is no Save button, no saves list,
    no Load and no Delete inside a game. A game that has ended (death, quit)
    goes to the main menu; its prompt has a **Main menu** button. A dead
    character's save is deleted as soon as the death is reported: the main menu
    offers no Continue for it and the save list has no row left to load the
    dead hero again. NetHack's own save file of the dead hero is deleted too.
  - **Death screen**: NetHack's questions during the death ("You die...",
    "Do you want your possessions identified? [ynq] (n)", attributes, conduct)
    stay in the prompt panel. The frontend's own **You die...** line is one
    compact line in a band under the message log and above the prompt panel,
    so it covers nothing. The end prompt reads "This character's game is
    over. Open the main menu to start a new character." (the earlier "Open the
    main menu to continue" wording was wrong: a dead character cannot
    continue).
  - **No autosave while playing**: NetHack's save is save-and-exit (it prints
    "Be seeing you..." and exits), so saving every few turns stopped and
    restarted the game and interrupted play. The frontend never saves during
    play now; it saves only when you leave the game:
    - **Menu** (as above).
    - **The app goes to the background** (Android Home, app switch,
      `NOTIFICATION_APPLICATION_PAUSED`): the game is saved quietly into its
      slot (no menu); when the app comes back
      (`NOTIFICATION_APPLICATION_RESUMED`) that save is loaded again at the
      same turn and cell, with no "Loaded" note in the log.
    - **Closing the window** (or Android Back with no panel open): the game is
      saved quietly, then the app quits.
    - **NetHack's own save command** (`Shift+S`, then `y`): NetHack saves and
      exits, the frontend stores the save in the slot and opens the main menu
      ("Saved <name> at turn N."), so the progress is kept.
    If the save cannot start right now, nothing is lost: the game keeps running
    (Menu says so in a short log line, background / close stay silent).
  - **Load / Continue**: copies the slot's save file back into NetHack's save
    folder and starts NetHack with `name:<character>`; NetHack restores level,
    stats, inventory and turns itself. The log says "Loaded <name> (turn N)".
    A save that cannot be loaded (damaged / other version) returns to the main
    menu with a message. A wizard-mode save also starts with `playmode:debug`
    and is stored with `"wizard": true` in `meta.json`. NetHack asks wizard
    games "Do you want to keep the save file? [yn]"; the frontend answers No
    itself (the slot already holds the save), so no copy stays in
    `user://nethack/save` and the next save works without an overwrite prompt.
  - One slot per character name: `user://nethack/save` is NetHack's save folder
    (created on every start; the file is `<uid><name>`), a slot holds
    `save.bin` (the save file byte for byte) and `meta.json`.
  - **Bones files**: NetHack writes them itself (`bonD0.<depth>`, `bonM0.T` ...)
    into `user://nethack` next to its score files (`record`, `logfile`,
    `xlogfile`), so a later character can find the remains of an earlier one on
    the same device.
  - Starting or loading a game stops the old engine process and removes stale
    NetHack lock files (`nh_session.gd`): `alock.<n>` (otherwise NetHack
    refuses to start after a few restarts: "Too many hacks running now.") and
    the per-character `<uid><name>.<n>` lock that a killed game process leaves
    behind; without the second cleanup the next game with that name stops at
    "There is already a game in progress under your name.  Destroy old
    game? [yn]".

| Input | Action |
| --- | --- |
| **F2** | Switch VoxHack (hold to walk, time stands still when you stop) ↔ turn-based (dots + highlight, 8-way pad, one step per tap) |
| **W / A / S / D** | NetHack commands as typed: `w` wield, `a` apply, `s` search, `d` drop. Never movement |
| **Shift+W / A / S / D** | NetHack commands as typed: `W` wear, `A` take off all armor, `S` save, `D` drop item type |
| **Arrow Up / Down** | VoxHack: hold to walk forward / back (free walk at 5.2 m/s, one NetHack step per crossed cell), relative to the view. Turn-based: step into the aimed square / one step backwards |
| **Arrow Left / Right** | VoxHack: hold to strafe left / right. Turn-based: aim 45° left / right (free, no turn) |
| Mouse | Look / turn the view (aim snaps to the nearest of 8 directions on steps); mouse wheel over the minimap or the pull-up map zooms that map |
| Left click | Walk to the square under the crosshair (with a free mouse pointer: under the pointer); a monster next to the hero is attacked. Both modes; recaptures the mouse |
| Tap a square on the 3D view | Walk there (VoxHack: free walk; turn-based: steps along the path). A tap on the hero's square stops the walk; a drag looks around |
| **Tab** | First person ↔ third person |
| **M** | Pull-up map |
| **F1** | Command menu |
| **; / _** | Farlook: look bar without the map (Ahead, tap the 3D view, Look here, Open map). Travel: opens the map with a cursor |
| **Esc** | Close the message history, popup keyboard, cursor, pull-up map or command menu (main menu: Back from the name entry page); otherwise sent to NetHack (cancels its prompts) |
| **Ctrl+letter / Alt+key** | Sent to NetHack as control codes (`Ctrl+D` kick, `Ctrl+O` overview, `Ctrl+P` previous messages, `Ctrl+R` redraw, `Ctrl+T` teleport, `Ctrl+X` attributes) / meta keys (`Alt+a` adjust, `Alt+c` chat) |
| All other keys | Sent to NetHack (`h j k l ...`, Enter, Backspace, Shift+W / A / S / D, `#pray` Enter) |
| Direction prompt (Kick, `#chat`, …) | 3×3 pad relative to the view (Up = ahead on screen, Here [.] = your own square); the arrow keys also answer a direction prompt (Up = ahead on screen) |
| Android Back | Main menu: Back from the name entry page, otherwise leave the app. In a game: close the topmost panel (history, Commands, map cursor, map, popup keyboard); with the keyboard closed, cancel an open NetHack prompt (Esc, game keeps running); otherwise save and leave the app |
| Touch pad (bottom left) | Turn-based only: 8-way step relative to the camera, one step per tap. Hidden in VoxHack |
| Drag joystick (lower-left 3D view) | VoxHack on touch screens: touch and drag; direction = way to walk, tilt = speed, release = stop |
| Drag on the 3D view | Look / aim (mouse look on PC) |
| Tap minimap / **Map** | Open the pull-up map (whole level at x1; **ASCII** / **Tiles** button); a tap anywhere on the minimap works (the emulated mouse click of the same touch is swallowed) |
| Minimap **ASCII / Tiles** | Switch the minimap and the pull-up map between tiles and NetHack's exact ASCII map with its real colours |
| Minimap **− / +** (or wheel / pinch) | Zoom the corner minimap out / in (x1, x1.5, x2, x2.5) |
| Pull-up map **− / +** (or wheel / pinch) | Zoom the pull-up map out / in around the hero (x1, x1.5, x2, x2.5) |
| Drag the zoomed pull-up map | Pan the map; it follows the hero again when the hero moves (a tap still selects a cell) |
| Tap the message log | Open the full message history (start story, every message); Esc or Close returns |
| Buttons (bottom right) | View [Tab], Map [M], Mode [F2], Attack, Keys, More (Space), Menu (save and open the main menu), Commands |

## What was changed in NetHack 3.6.7

All changes are small and live in `nethack/overlay/` (copied over a fresh source
tree by `tools/build_nethack.sh`):

| File | Change |
| --- | --- |
| `include/unixconf.h` | `TERMINFO` disabled (we use termcap-style calls only) |
| `sys/unix/unixmain.c` | `main()` renamed to `nh_main()` so the engine can run in-process |
| `sys/share/unixtty.c` | no `<curses.h>` include |
| `src/allmain.c` | calls `nh_sonde()` once per turn before the next command |
| `src/nh_sonde.c` | writes the probe file (atomic rename): level line, hero, weapon, 21 terrain rows, 21 lit rows, inventory, items (displayed name, appearance description, colour), monsters |
| `win/tty/nh_termcap.c` | small termcap backend: `tgetent`, `tgetstr`, `tgetflag`, `tgetnum`, `tgoto`, `tputs`, `has_colors`, `ospeed` for an 80×24 ANSI terminal |

`nethack/port/nh_host.c` is the GDExtension glue (`NHHost`: `start`, `feed`,
`poll`, `alive`, `stop`). It forks, opens a pseudo terminal, runs `nh_main` in
the child (no `exec`, so it also works on Android) and forwards bytes both ways.
`nh_host.c` also defines `__wrap_exit`: the libraries are linked with
`-Wl,--wrap=exit` (`tools/build_nethack.sh`), so NetHack's `exit()` calls end
the forked child at once with `_exit()`. Without the wrapper the child runs
Godot's inherited atexit / static destructors: it printed Godot engine errors
into the terminal after a save and could deadlock on locks of Godot threads
that do not exist in the child, so it never exited.
`nethack/port/gdextension_interface.h` is the generated Godot 4.7 interface
header. The probe format is described at the top of `src/nh_sonde.c`; the parser
is `game/scripts/nh_state.gd`.

The game's data (`dat/nhdat` with all levels and `sysconf`) is bundled as
`game/nethack/data/nhdat.txt` and `sysconf.txt` (the `.txt` names make the Godot
export include them). On first start `nh_session.gd` copies them to
`user://nethack/` (plus empty `perm`, `record`, `logfile`, `xlogfile`), which is
NetHack's HACKDIR.

## Project layout

```
game/                        Godot 4.7.2 project (Mobile renderer, Vulkan)
  project.godot              main scene res://nh_main.tscn; viewport 1280x720, canvas_items/expand, sensor landscape
  nh_main.tscn               the game: node with scripts/nh_main.gd
  main.tscn                  old look test scene (fallback + kept for reference)
  scripts/
    nh_main.gd               session -> 3D world, screen -> prompt panel, two movement modes (VoxHack hold-to-walk with no idle turns + turn-based), prose --More-- pages, map cursor, input routing, status condition line, save on leave (Menu, background, close, NetHack's own save), self test, screenshot tour
    nh_hud.gd                status-only panel (NetHack's status rows only), 3-message log + full message history overlay, Tutorial overlay, look bar (Ahead / Look here / Open map), quick chips, 8-way pad (turn-based only), buttons (incl. Mode), popup keyboard host, scrollable prompt/menu panel (dim, answer labels, direction pad with Here [.] relative to the view), command menu, main menu overlay (Continue, New character name entry, saved characters Load / Delete, Tutorial, Sound, Wizard mode, On-screen controls, Quit), touch controls visibility (off by default on a desktop window), minimap zoom buttons, pull-up map with zoom buttons, ASCII toggle and action bar
    species_data.gd          generated table: all 399 species -> WeAreHack GLB, NetHack size class, WeAreHack curated height, hop, tilt, werecreature human models (do not edit by hand)
    nh_keyboard.gd           popup keyboard: 4 layers copied from gurr's ForkFront-Android layout (ABC, ?123, Meta, Ctrl)
    nh_session.gd            NHHost wrapper: unpack data, start/stop, feed keys, pump terminal + probe, new game with the hero name (`name:` option) / restore a save file, stale lock cleanup, `start_new(name, wizard)` for the selftest's wizard-mode status effect test
    nh_saves.gd              save slots in user://saves (NHSaves): list, store, load, delete, uid file name, descriptions
    nh_sfx.gd                recorded sound effects: 29 Ogg Vorbis files in assets/audio (step, pickup, coin, hit, hurt, door, death), random variation, 8 voices, on/off in user://settings.cfg
    feature_models.gd        procedural 3D dungeon features: fountain, altar, throne, grave, sink, tree, drawbridge, bars; trap = WeAreHack spike tile
    nh_term.gd               24x80 terminal emulator (cursor moves, erase, CR/LF/BS)
    nh_state.gd              probe parser (NHState) + queries (terrain, tty glyph/colour, farlook text, lit rows, inventory, items, monsters, signature)
    dungeon.gd               builds a level from NetHack rows (themes, doors, stairs, torches, lit-area fill lights, doors in place, feature props on { _ \\ G s T ^ = B); test map kept
    door.gd                  hinged door: closed, open (swing) and doorway (frame only)
    map_view.gd              minimap (zoomable crop around the hero) and pull-up map (zoomable crop around the hero/cursor, drag to pan, whole level at x1), NetHack mode (setup_nh) and old test-map mode (setup), whole-level grid + NetHack tty ASCII renderer (probe tty glyphs and colours), cursor + selection outline
    item_models.gd           item appearance -> 3D model: explicit table of all 67 NetHack weapons/projectiles/weapon-tools (procedural single dart, arrow, shuriken, boomerang, polearms, ...), weapon/armor GLBs, procedural models built from NetHack's appearance word and colour (potions, scrolls, wands, rings, amulets, gems, tools, one model per food name, chests, boulders, statues), real sizes; procedural surface texture tiles (grain, wood, stone, cloth, metal, food) on the built materials; REPLACED_MODELS lists unused spares
    item_prop.gd             floor item node: static, rests on the floor (y = 0), contact shadow
    player.gd                camera rig: arrows/mouse/touch + drag joystick, 8-way aim, travel / turn-based glide path (nh_path, constant speed, freeze / settle helpers), free-walk moving flag, first/third person
    monster.gd               LivingMonster: WeAreHack GLB (all species) or proxy figure, tilt, idle/hop/hit/death tweens, hop to NetHack's cell, fade out
    themes.gd                theme table per NetHack branch (doom, mines, gehennom, sokoban, castle, medusa)
    hud.gd, main.gd, ...     the look test scene (freed movement, fake rules, 71-check selftest incl. feature props)
    fx.gd, model_util.gd, tex_util.gd, hud_overlay.gd
  nethack/
    nhhost.gdextension       GDExtension description (linux x86_64 + android arm64)
    bin/libnhhost.linux.so   NetHack 3.6.7 + NHHost (built by tools/build_nethack.sh)
    bin/libnhhost.android.so same for Android arm64-v8a
    data/nhdat.txt, sysconf.txt
  assets/
    models/                  400 GLB models: all WeAreHack monsters/pets/knight (HK_*, NH_*, RG_*), incl. the hero avatar NH_At_Ritter.glb (512 px dilated base colour, 256 px normal + roughness/AO)
    items/                   36 item models: Quaternius + KayKit GLB/glTF (CC0) and their textures (used: weapons, armor, coin stacks, bag, scroll base, broom staff, trap tile; the rest are unused spares listed in ItemModels.REPLACED_MODELS, the two plate-of-food GLBs included: every food is a procedural model now)
    audio/                   step_0..9.ogg, pickup_0..2.ogg, coin_0..1.ogg, hit_0..2.ogg, hurt_0..2.ogg, door_0..4.ogg, death_0..2.ogg — CC0 recordings (Kenney RPG Audio, rubberduck creature SFX)
    textures/                Poly Haven PBR textures + generated textures
nethack/
  overlay/                   our patched NetHack files (table above)
  port/nh_host.c             GDExtension + fork/pty host (also builds a standalone test host with -DNH_STANDALONE_MAIN)
  port/gdextension_interface.h
tools/
  build_nethack.sh           downloads NetHack 3.6.7, applies the overlay, builds nhdat and both .so files
  run_screenshots.sh         runs the scripted screenshot tour (needs a display + Vulkan)
  tests/nh_smoke.gd          minimal headless NHHost smoke test
  gen_species_data.py        regenerates game/scripts/species_data.gd from the WeAreHack files (curated heights) and NetHack's monst.c size classes
  port_models.gd             Godot script that ports the WeAreHack GLBs (finest LOD ~20k tris, 512 px base colour with dilated gutters, 256 px normal + roughness/AO)
  port_all_models.sh         runs port_models.gd for all 400 source models (source: /tmp/wah)
  gen_textures.py, tune_import_params.py, crop_image.gd
builds/linux, builds/windows, builds/android
screenshots/                 rendered from the exported Linux build
```

## Rebuilding the NetHack engine and data

```bash
tools/build_nethack.sh linux                     # Linux .so + nhdat.txt + sysconf.txt
tools/build_nethack.sh android --download-ndk    # + Android arm64 .so (NDK r27c, API 24)
ANDROID_NDK=/path/to/android-ndk-r27c tools/build_nethack.sh all
```

Needs `gcc`, `make`, `bison` (used as `bison -y`), `flex`, `curl` and `ar`; the
script downloads `nethack-367-src.tgz` once into the work directory
(`NH_WORK`, default `/tmp/nhwork-build`). It builds NetHack's host tools
(`makedefs`, `lev_comp`, `dgn_comp`, `dlb`), generates the level data and
`dat/nhdat` (reproducible: same size and md5 every time), compiles the 121 C
files with `-DNOTPARMDECL -DDLB` and links `nh_host.c` into
`libnhhost.<target>.so`. Tested for both `linux` and `android` targets.

## Checks and how this was verified

All checks run headless (no GPU, no display):

```bash
godot --headless --path game -- --selftest          # NetHack frontend: about 259 passes, 0 failures, 2-5 notes, SELFTEST OK, exit 0 (last run: 259 passes, 2 notes)
godot --headless --path game -- --selftest          # (a few checks skip with a note when the rolled level has no closed door / straight free run for the 3D body / tame pet next to the hero / seen trap / reachable travel square / hostile monster next to the hero, or when the hero's pack has only worn and wielded items: about 251-259 passes; a random level can also make the pet-swap check fail or a hostile monster kill the hero during the idle-turns check, so rerun from a clean user data folder)
./builds/linux/LivingDungeon.x86_64 --headless -- --selftest   # same checks against the exported build: about 251-259 passes, 0 failures, 2-5 notes (level-dependent skips), SELFTEST OK, exit 0 (last run: 256 passes, 3 notes)
godot --headless --path game res://main.tscn -- --selftest     # old look test: 71 checks, SELFTEST OK
```

The NetHack self test drives the real engine through the same signals the
buttons, keys, pad and map emit and checks: GDExtension present, NetHack child
starts, data unpacked; the character question appears as a prompt panel with
y/n buttons; the intro `--More--` pages; the map arrives through the probe (21
rows, lit rows); 3D cells are built from it; the hero stands on a built cell;
minimap is live and a click / tap on it opens the big map; **the top-left
status box shows only NetHack's two status rows (no title, weapon or controls
text), the main menu has a Tutorial button whose scrollable page holds the
controls, and Back closes it**; **VoxHack is the default with no centre dots and no highlight,
the 8-way pad is hidden (touch uses the drag joystick), the message history
keeps the start text in full and opens as a scrollable list, the minimap zooms
with + / − (x1 → x1.5 → … → x2.5) with the same footprint, and time stands
still completely while the hero stands still (turn counter and hero cell do not
change over 2.6 s), monsters track the player position for facing**; **the
VoxHack free walk is continuous (no stall frame between the start cell and
the second cell) and letting go of the walk input stops the body at once
(stays put while the last step resolves)**; the Mode
switch shows the centre dots, the 8-way pad, highlights the aimed square and
relabels the HUD; **all 400 GLB model files are present and
SpeciesData maps all 399 species to 388 real model files** (incl. jackal, little
dog, the knight hero avatar and the werecreatures); **NetHack's capitalised
unique monsters find their real models through `species_def_for_probe()`
(`Archon` -> NH_A_Archon.glb, `Angel` -> NH_A_Engel.glb, `ki-rin` ->
NH_A_KiRin.glb; Death, Famine, Pestilence, Orcus, Demogorgon, Asmodeus, Wizard
of Yendor, Mordor orc, King Arthur, Medusa, Vlad the Impaler, Keystone Kop,
Nazgul, Croesus, Charon, Arch Priest and Goblin King too), and human-form
werecreatures (probe letter `@`) use the humanoid models (werewolf `@` ->
NH_At_Werwolf.glb at person height, wererat `@` -> NH_At_Werratte.glb; the
animal letter keeps the animal model, at person height 1.80 m)**;
**monster models use WeAreHack's curated sizes (not one height per class):
`GROESSE_PETER` > `NH_ROGUE_GROESSE` > `MONSTER_GROESSE` > list height capped
at 3.0 m and at least 0.8 m (`GROESSE_PETER` may be lower: baby crocodile
0.35 m, newt 0.40 m); every species is within 0.35..3.00 m, with baby crocodile
0.35 m, newt 0.40 m, killer bee 0.80 m, kobold 1.20 m, goblin 1.30 m, gnome 1.50 m,
hobgoblin 1.60 m, Angel and Wizard of Yendor 1.80 m, knight 2.40 m, Archon and
ki-rin 2.60 m, storm giant / Orcus / red dragon 3.00 m, long worm tail 2.00 m,
and all three human-form werecreatures 1.80 m (probe keys resolve)**;
**the look test checks that
every dungeon feature builds a floor cell and a prop with a mesh (fountain,
altar, throne, grave, sink, tree, trap, drawbridge, bars), that bars `B` and
trees `T` block the body while fountains, drawbridges and plain floor stay
walkable, and that every item model file is referenced**; **item models build for all 16 item classes, big
items are drawn larger than life (boulder ~1.75 m, chest ~1.15 m, large box
~1.05 m, statue ~1.75 m), small floor items are enlarged enough to see from a
few cells away (ring ~0.22 m, potion ~0.38 m, long sword ~1.3 m, sack ~0.62 m,
amulet ~0.24 m, long wand ~0.64 m, scroll ~0.46 m, gem ~0.20 m, gray stone
~0.22 m, towel ~0.42 m) and all of them rest on the floor (y = 0); floor item
props do not float**; **all 67 NetHack weapons, projectiles and weapon-tools
(58 + 6 + 3) resolve to an explicit model and rest on the floor: a dart is a
0.55 m single-dart model, different from the sword (1.30 m), the arrow model
(0.85 m) and the old arrow bundle, and plural stacks ("darts", "arrows", "worm
teeth", "battle-axes", "rubber hoses", ...) and unidentified descriptions
("throwing star", "bamboo arrow", "runed broadsword", "broad pick", "vulgar
polearm", "thonged club", "iron hook") resolve to the right weapon type, while
an unknown name has no key (no sword fallback)**; **item
models follow NetHack's appearance (a white potion is white and a ruby potion
is red, a black potion is not white, worthless gray glass is cut like a real
gem, every bag is the same bag model, a towel is cloth and not a key, a scroll
of identify with the same label looks like the unidentified scroll with that
label, rings, wands and amulets differ by their metal, shape and stone colour,
a long wand is longer than a short wand)**; **ceiling fill lights
cover every explored lit cell of the level, dark cells get none, and lit rooms
are bright (fill lights energy 3.1 / range 17 m, ambient 0.85, lantern 1.9 /
11.5 m)**; **doors have the
right hinge axis, turn into a frame-only doorway for `+`, and open/close in
place without rebuilding the level**; the 8 direction keys map to NetHack's
`h j k l y u b n`; a pad tap moves the hero in NetHack (turn counter advances,
token slides there); **holding a walk direction (arrow / stick) takes
several NetHack turns in a row and stops at a wall; the 16 quick chips send
their keys**; **click / tap to move: the walk path goes around a wall instead
of through it, a tap on the 3D view maps the crosshair ray to the floor square
in front, the hero walks there and the walk stops; in turn-based mode the hero
steps along the path to the cell and stops**; rapid keys in one burst are all
processed; turning the aim is
free; **prompt parsing: `[ynq] (n)` gives Yes / No / Quit with default n,
`[yn]` gives Yes / No, `[gh or ?*]` lists letters g / h, `[f-jp or ?*]`
expands the range f..j plus p, `[$a-ci-k or ?*]` lists `$` and a, b, c, i, j, k,
map fragments like
`---------## Tools` are recognized as map, menu headings are read at the menu
column only; real chest screens: `Do what with the chest?` becomes tappable
one-tap rows (`:` included), `Take out what type of objects?` and `Take out
what?` are multi-select (`$ - 138 gold pieces` included), menu markers `+` and
`#` count as selected and a multi-select menu with an unknown title is learned
from a toggling tap; `[$a-m or ?*]` lists `$` and a..m; the HUD shows the named
answer buttons without extra Esc / Enter buttons, inline item prompts are a
one-tap item list (no multi-select confirm),
the 3×3 direction pad of drawn arrows and the prompt dim**; the command menu lists the commands (incl. Loot) and **all 87 commands of the
list work through the real UI path (a wizard-mode game: no unknown command, no
stuck prompt, every command gets a reaction from NetHack), and all 20
wizard-mode commands do too**; **with Wizard mode on the Commands menu lists
the 20 wizard commands below the 87 normal ones (purple-tinted, under the
"WIZARD MODE COMMANDS" heading) and with it off only the 87 normal commands**;
`#chat` opens
`Talk to whom? (in what direction)` with the direction pad and a **Here [.]**
button that talks to your own square ("Talking to yourself is a bad habit for
a dungeoneer."), and `#chat` into a direction with no creature adds the HUD
note "Nothing happens: there is no creature in that direction to talk to."; the direction pad always has **Here [.]**, which sends `.`
(kick on your own square: no keyboard, prompt closes, no turn), and `#loot`
with Here [.] on your own square is accepted (`You don't find anything here to
loot.`); **the prompt direction pad follows the view**: with the camera turned
(yaw 0.7) the Up button sends the map direction ahead on screen (`(-1,-1)` →
key `y`, not `k`), `#chat` toward a dog placed there gives no "no creature"
note while the same tap on an empty square gives it, and the pad is 8 drawn
arrows (tooltips: Ahead-left, Ahead, Ahead-right, Left, Right, Behind-left,
Behind, Behind-right "on your screen") around the text button Here [.];
`#attributes` lands in the message log; Inventory opens NetHack's
inventory as tappable entries, Esc closes it; the `#name` menu opens, and its
annotation entry opens a text prompt whose typed text NetHack accepts and whose
**popup keyboard opens and closes automatically**; the **multi-select pickup
menu** toggles rows, Select all and Enter, and the "You pick up" line appears;
**a touch on the minimap followed by Godot's emulated mouse click (Android
`emulate_mouse_from_touch`) keeps the big map open at four different tap
points, not only its centre**; **the pull-up map shows the whole 79×21 grid (968×272 px, dark unexplored
cells); its ASCII mode is NetHack's exact tty screen (the probe's `tty` rows
from `mapglyph()`, hero `@`, monsters their letters, real NetHack colours: the
`color` option is on and the test needs at least 10 coloured cells in 2 or
more colours), the corner minimap has its own **ASCII / Tiles** switch that
flips both maps, and every shown cell has NetHack's farlook description from the probe
(`do_screen_description`), a monster seen in the dark on an unexplored square
being named from the probe; its − / +
zoom (x1 → x1.5 → … → x2.5) keeps the footprint, shows a crop around the hero
(x1.5: 54×15 cells at 18 px), cell taps still hit the right cell, dragging pans
the zoomed map and x1 returns to the whole level**; the
**farlook cursor** on the map starts on the tapped cell, moves, confirms with `.`, shows the
description and dismisses `--More--`; **farlook (`;`) also starts without the
map (look bar with NetHack's description), Ahead moves the cursor to the
square in front of the hero, a tap / click on the 3D view moves the cursor
there, Open map opens the big map with the same cursor, and Select here lets
NetHack print its description and ends the cursor mode**; **travel** (`_`) starts, walks, and can be
started from a cell tapped on the map; **travel after an interrupted travel
starts NetHack's cursor on the hero (the `@` reset) and describes the newly
picked cell, not the cached old destination or an 'unexplored' cell**; **the map stays open while the hero walks**; the **popup keyboard** opens, sends `i` to open the inventory, and Esc
closes it; its **Ctrl layer sends ^D and its Meta layer sends M-c**; **the
letter page has a 3-unit Space bar that sends " " (every row of the four
layers fits the 10-unit keyboard width and the layout honors the display's
left/right safe-area insets)**; the
**Commands menu has Kick (`^D`)** and extended commands end with Enter;
**Ctrl+D from the popup keyboard asks NetHack's "In what direction?" and the
HUD shows the 3x3 direction pad; Esc cancels the kick**; the analyzer reads
"In what direction?" as the direction pad, the extended command line `# loot`
as a typed prompt, and a map row that starts with `#` is not a prompt; a
plain message ending in `?` (`Huh, What?  Where am I?`) opens no typing
prompt while a prompt that waits for an answer (`For what do you wish?`)
becomes a text prompt (NetHack writes the probe before every command: a
message is followed by a probe at once, a waiting prompt is not);
**door jambs are tested for a door in a horizontal wall (north-south passage)
and in a vertical wall (east-west passage)**: the body passes the opening and
bumps the side jambs; **the doorway funnel**: a body pushed off the centreline
(0.8 m to the side, against the wall) at a doorway is blocked by the jamb on
the straight line, and the funnel slides it along the jamb into the doorway
cell (body z 6.0 → 2.62, cell (2, 2) → (2, 1)); **desktop keys: Ctrl+D → `^D`, Alt+A → `M-a`, Esc → Esc,
W A S D → `w a s d` as typed, Shift+W / Shift+X → `W` / `X`; plain W opens
NetHack's wield prompt**; **drop and pickup: the first pack item is dropped with
NetHack's drop menu, `,` picks it up again and "no popup opens" (the prompt
panel stays empty); NetHack's pickup line `a - a +0 scalpel.` is a plain
message, not a menu**; **VoxHack: holding forward into the pet's square swaps
places with it (real NetHack message "You swap places ...", the body ends on
the pet's old cell; NetHack refuses the swap at random now and then - "You
stop.  <pet> is in the way!" - the test holds forward again then); a tame pet
does not block the free walk or the tap-to-move path while a hostile monster
still does**; **main menu: the app opens on the main menu with no NetHack
process running, the in-game controls (status, buttons, quick chips, minimap)
are hidden behind it, and the button bar of a running game has Menu but no
Save / Saves / New game; the main menu's **Wizard mode** switch toggles
NetHack's debug mode (`wizard_mode`), explains itself in the menu status line
and remembers the choice in `user://settings.cfg` (on and off again); the main
menu's **On-screen controls** switch turns the touch UI (quick chips, bottom
button bar, joystick layer, 8-way turn pad, popup keyboard) off (status panel,
message log and prompt panel stay) and on again, says so in the menu status
line and saves `[display] touch_controls` in `user://settings.cfg`; the touch
UI starts hidden on a desktop window (Windows, macOS, X11) and on for touch
devices and the headless tests; New
character opens the name entry page titled "Who
are you?" with the popup keyboard, Start game with an empty name is refused
("Type a name first."), typing shows in the name field, DEL deletes, invalid
keys are ignored, physical keys (letters, Backspace, Enter) work too, and
Enter starts the game: menu hidden, keyboard closed, NetHack goes straight to
the character question (its own "Who are you?" is not asked a second time; the
name goes in as the `name:` option) and the roll screen shows `name: <name>`**;
**saving when you leave, not while you play: playing 20 turns saves nothing
and never interrupts the game (no "Be seeing you...", no save started, no slot
written); Menu with the inventory prompt open closes the prompt, runs
NetHack's own save command, stores the real save file (level, turns, HP) in
`user://saves/<name>/` and opens the main menu with the old game stopped
(level cleared, no process, no in-game controls) and the line "Saved <name> at
turn N."; Continue shows the latest save (character, level, turns, HP, time)
and loads it back at the same turn, level and HP with the in-game controls
back; a name that already has a save is refused on the name entry page, typing
goes on and a free name starts a second character; the main menu lists both
characters, Continue shows the latest, Delete removes only that save, Load
restores the other save's turn and level; the app going to the background
(NOTIFICATION_APPLICATION_PAUSED) saves quietly into the slot, and
NOTIFICATION_APPLICATION_RESUMED loads that save again at the same turn and
cell without a "Loaded" note; NetHack's own save command (Shift+S, then y)
stores the save in the slot and opens the main menu ("Saved <name> at turn
N."); the test slots are removed again so the empty main menu shows no
Continue button**; **status effects and the wizard-mode flow in the real game
(the test game is started with the same `wizard_mode` flag the main menu
switch sets, so NetHack runs with `playmode:debug` and the shipped
`WIZARDS=*` sysconf): in the wizard game the Commands menu shows the 20 wizard
commands below the 87 normal ones and each of the 20 reaches NetHack; the
wizard game's inventory window opens with `i` and is
titled "Inventory", its headings (Weapons, Armor, Comestibles ...) are Labels
between the item buttons in screen order and the status box keeps `Dlvl:`;
Ctrl+W wishes a cockatrice corpse, Menu saves the game (slot `wizard`,
Continue offered), Continue loads it again (the frontend answers NetHack's
wizard question "Do you want to keep the save file? [yn]" with No itself and
the turn stays the same), saving again after the reload works and loads at
that new turn, the eat prompt
lists the cockatrice corpse from the probe inventory; eating it kills the
hero, wizard mode shows the "You die...--More--" page (More button) and then
asks "Die? [yn]" (Yes / No buttons): while the question is open there is no
death banner, no red tint and the hero is not dead; answering No revives the
hero (NetHack prints "OK, so you don't die." / "You survived that attempt on
your life.", the banner and the tint stay gone, the hero takes a turn again,
HP is back above 0); a second cockatrice corpse is wished (Ctrl+W) and eaten
and the question is answered Yes: only then the death banner reads "You
die..." with no "main menu" text and does not intersect the prompt panel's
rectangle, the end prompt "NetHack has
ended." says the game is over and that a new character starts from the main
menu, offers the Main menu button, the dead hero's save slot is gone
(`NHSaves.find` empty, `NHSaves.list` empty) and the main menu then shows no
Continue button and no saves; `prepare_dir` copies the shipped sysconf
(identical to `res://nethack/data/sysconf.txt`, with `WIZARDS=*`)**;
blessed potions of confusion, blindness, hallucination, levitation and sleeping
are wished (Ctrl+W) and quaffed (q); NetHack's status row shows Conf / Blind /
Hallu / Lev, the HUD status panel shows `Status: Confused`, `Blinded`,
`Hallucinating`, `Levitating`, turns still pass, the sleeping potion passes
the turns by itself and the game takes turns again afterwards; after leaving
the game the line is cleared**; the synthesized parser checks (`a - a +1 long sword.`,
`$ - 2 gold pieces.`, `You drop a +1 long sword.` at column 0 are messages and
open no popup; an indented inventory window without a question line is a list
titled "Inventory" with its headings between the items in screen order; a
paged inventory (`(1 of 2)` on row 23, item on row 22) lists every item of the
page under its heading, keeps headings out of the info text and leaves the
status lines untouched); Tab toggles third person (avatar + camera behind) and back.

(The check count varies by a few because some checks need something that may not
exist on the rolled level, such as a closed door, a straight free run for the 3D body, a tame pet next to the hero, a reachable travel square, no hostile
monster next to the hero for the travel check, or a free direction around the
hero for the pad / hold-to-walk checks. Combat `--More--` pages on a
random level are dismissed by the test helpers, and the hold-to-walk check
retries once if a monster blocks the way.)

Two NetHack host bugs found during this work are covered too:
- NetHack leaves `<letter>lock.N` files behind when its process is stopped
  abruptly, and after a few of those it exits with "Too many hacks running
  now.". It also leaves `<uid><name>.<n>` per-character locks, and the next
  game with that name then stops at "There is already a game in progress under
  your name.  Destroy old game? [yn]". `nh_session.gd` removes both kinds of
  stale lock files before each start.
- NetHack ends with `exit()`. The child is a fork of the Godot process and so
  had inherited Godot's atexit / static C++ destructors: after a save NetHack
  printed Godot engine errors ("BUG: Unreferenced static string ...", "Pages
  in use exist at exit ...") into the terminal and could hang in them, so the
  frontend never saw the game exit - the save looked stuck and the main menu
  did not open. `libnhhost.*.so` is now linked with `-Wl,--wrap=exit`: `exit()`
  in NetHack ends the child at once with `_exit()` (see `__wrap_exit` in
  `nethack/port/nh_host.c`). With the new libraries the self test's own-save
  check showed no such output, in the editor run and in the exported build.

The 19 screenshots in `screenshots/` were rendered with the **Mobile renderer on
Vulkan** (software Vulkan via Mesa llvmpipe under Xvfb) with
`tools/run_screenshots.sh` (`-- --shot <dir>`): `01` character picker, `02`
VoxHack first person, `03` VoxHack third person, `04` turn-based third person
(dots + highlight + 8-way pad), `05` pull-up map (whole level, tiles), `06` map
with a selected cell, `07` map in ASCII mode, `08` travel cursor on the map,
`09`–`12` keyboard layers (ABC, symbols, Meta, Ctrl), `13` command menu, `14`
inventory window, `15` third person after a step, `16` first person after the
step, `17` full message history, `18` zoomed minimap (x2.5), `19` zoomed
pull-up map (x2 around the hero, with the − / + zoom buttons). These images
predate the model port, the feature props, the saves system, the main menu, the
sound effects and the status effect line; the models, feature props, the main
menu, the "Who are you?" name entry page, the status effect line and the sound
effects were not viewed or listened to on a screen here. The later changes -
the status-only top-left box, the Tutorial page, the look bar without the map,
the Here [.] pad button, walkable fountains and other features, the brighter
fill lights, the ASCII map from the probe's `tty` glyphs and NetHack's farlook
texts, the coloured ASCII palette and the minimap ASCII / Tiles button, the
1.5 m boulder, and the new item appearance models (potions, scrolls, wands,
rings, amulets, gems, tools, food) - were not viewed on a screen either; the
headless self tests and the look test check them. The same holds for the
rounded inventory window with its heading labels, the compact death banner
with the end prompt below it, the deleted save after death, the main-menu
Wizard mode switch, the **On-screen controls** switch (the desktop view with
the touch UI hidden was never looked at on a screen), the **view-relative
direction pad of drawn arrows** (its tooltips and mapping are headless-checked;
the drawn arrows were not viewed), the **larger item sizes, 128 px surface
tiles and finer built meshes** (checks only; not viewed), the **popup
keyboard's Space bar** (headless key test only; not viewed), the **wizard
commands in the Commands menu** (headless only; not viewed), the **doorway
funnel** (headless walk only) and the **new
per-food comestible models with their procedural surface textures** (the look
test and the self test check that all 25 food names build distinct models, that
the slime mold differs from the corpse in shape and colours, and that built
models carry textured materials; nobody has looked at them on a screen here):
the headless self test builds every widget and checks
their texts and rectangles, but nobody looked at them on a screen here, and
the images in `screenshots/` predate these changes (the inventory image
still shows the old "Menu" layout).

**After the fresh-eyes review fixes:** the headless self test ran **252 passes,
0 failures, 3 notes** (notes are level-dependent skips: no tame pet next to the
hero, no seen trap, monster `--More--` pages during the search check). The
review fixes checked there: real monster GLB bodies no longer get a proxy
capsule and only missing models use the fallback; the popup keyboard Shift
shows capitals on the letter key caps and is one-shot; text prompts have their
own input field inside the panel (`Fido_` shown live) and the bracket hints
`[type the name]` / `[type the name or symbol]` / `[5 notes, A-G]` are not
mistaken for item pickers; Back hides the keyboard first and then cancels an
open prompt instead of saving/exiting; `altmeta` is on and Esc is sent once for
prompts and twice in NetHack's top-level command loop (the `Esc, S` bug that
produced `Unknown command 'M-S'`); the arrow cursor modes cancel with one Esc;
`;` and `_` typed during prompts reach NetHack; phone settings refuse to hide
the on-screen controls and the HUD respects the display safe area; the hero
avatar body is scaled by 1.345 so the 1.68 m eye height sits inside the head;
save-slot branch names follow `dungeon.def` (Mines 2, Sokoban 4, Vlad's Tower 6
and so on); and all 87 normal plus 20 wizard commands pass the real UI sweep.
The NetHack overlay fixes (probe preserves item knowledge flags, hides
disguised mimics, maps air/cloud to passable floor and raised drawbridges to
walls, and updates during multi-turn occupations) plus the `GENERICUSERS` and
`altmeta` sysconf/option changes are in the rebuilt libraries. Linux, Windows
and Android exports were rebuilt; the Android `.so` has `0x4000` LOAD
alignment and the APK passes `zipalign -c -P 16 4` and `apksigner verify`.

**After the final model, item, command and wizard pass:** the headless self
test ran **259 passes, 0 failures, 2 notes** (skips: no seen trap on the rolled
level, monster `--More--` pages during the search check), and the same self
test against the exported Linux build ran **256 passes, 0 failures, 3 notes**
(`SELFTEST OK`, exit 0). It checks that the
Commands menu reaches NetHack with all 87 normal commands through the real UI
path (and 20 wizard commands when Wizard mode is on); that all 67 NetHack
weapons, projectiles and weapon-tools resolve to an explicit model (58 + 6 + 3,
no sword fallback); that a dart is one slim 0.55 m dart and a floor stack of
darts (singular name `darts` from the probe, `cxname_singular`) uses the same
model, not a sword or `arrow_bundle.gltf`; that weapon plurals and NetHack
appearance descriptions resolve to the real weapon; that the 399 species use
WeAreHack's curated heights (0.35 m baby crocodile to 3.00 m storm giant,
Orcus and red dragon, with newt 0.40, goblin 1.30, Archon 2.60 m); and that in
wizard mode Ctrl+G creates a tame Archon and a red dragon, a monster-turn death
next to the dragon asks `Die? [yn]`, answering No revives the hero and the
game takes input again (every further `Die? [yn]` from a multi-attack monster
or another attacker can be answered No too), and a wizard level teleport away
from the dragon then takes a normal turn. A plain game message ending in `?`
that arrives together with the probe (`Huh, What?  Where am I?` after a
potion of confusion) is no longer mistaken for a text prompt; only the
message row is used when a probe did not come with it. All 400 models were
re-ported from WeAreHack to Godot's finest
LOD0 (average 20,235 triangles, range 17,938-29,998; 318.8 MB GLB). Linux,
Windows and Android exports were rebuilt at this state (Linux 506.6 MB, Windows
542.4 MB, Android debug APK 464.1 MB; the APK contains the rebuilt
`libnhhost.android.so` with the exported `cxname_singular` symbol and `0x4000`
LOAD alignment, passes `zipalign -c -P 16 4` and `apksigner verify` v2/v3).
The Windows build still has no `libnhhost.windows.dll`. Nobody looked at the
new model sizes, dart model, Commands menu or keyboard insets on a screen or an
Android device here.

**Not verified here:** running the Android APK on a phone or emulator, touch
feel on a real device (finger-drag scrolling of the lists, the popup keyboard
on the name entry page, the Android Back button and the save on
NOTIFICATION_APPLICATION_PAUSED / reload on NOTIFICATION_APPLICATION_RESUMED
are built from Godot's documented behaviour and checked in the code and in the
headless self test, where the test sends those notifications itself), the sound
effects (the 29 Ogg Vorbis files are loaded, the triggers and the random
variation are headless-checked; nobody has listened to them on a device), the
Android build of the new `libnhhost.android.so` (it is rebuilt from the same
sources and flags as the Linux one and checked with `file`, `md5sum` in the
APK, ELF LOAD alignment `0x4000`, `zipalign -c -P 16 4` and `apksigner verify`;
never installed or run on a phone), the Windows exe (no Windows machine here;
it still has no NetHack library and prints the GDExtension missing-library
warning), the new prompt input field, Shift key caps, safe-area insets and
scaled hero avatar on a screen (headless checks only; nobody looked at them),
the main menu, the name entry page and the status effect line on
a screen (headless checks and the self test only), long play sessions, and the
fork-in-a-threaded-process approach on Android (it works on Linux desktop and
the `--wrap=exit` fix removes one hazard of forking a threaded process; if
NetHack hangs on a phone this is still the first place to look). The reworked
3D models (dilated textures, normal and roughness maps), the procedural feature
props and the overlay layouts were checked headless only (load, mesh/texture
counts, parse and self tests); nobody has looked at them on a screen here.
The same holds for the item appearance models (their geometry, colours, sizes
and AABBs are checked headless), the NetHack ASCII colours (the probe rows are
checked headless; the palette is a terminal-style colour table) and the
minimap touch handling (the test pushes touch and emulated-mouse events into
the viewport; no phone was used). The Windows exe was not run at all: it has
no NetHack library, so it only starts the look test scene, and the models in
it are the same files as on Linux and Android. That
a new character dies and leaves a bones file (`bonD0.<depth>`) in `user://nethack`
is NetHack's own, unchanged behaviour (it writes bones files when a hero dies
and reads them on later games on the same level); the self test does not kill
a hero to watch the file appear.

## Exporting again

```bash
godot --headless --path game --import
godot --headless --path game --export-release "Linux"           "$PWD/builds/linux/LivingDungeon.x86_64"
godot --headless --path game --export-release "Windows Desktop" "$PWD/builds/windows/LivingDungeon.exe"
godot --headless --path game --export-debug   "Android"         "$PWD/builds/android/LivingDungeon-debug.apk"
```

Needs Godot 4.7.2 export templates. Android needs the Android SDK, JDK 17+ and a
debug keystore in Godot's Editor Settings; the preset enables `arm64-v8a` only.
The APK contains `lib/arm64-v8a/libnhhost.android.so` (the rebuilt library with
`__wrap_exit`), `assets/nethack/nhhost.gdextension`,
`assets/nethack/data/nhdat.txt` and `sysconf.txt`, the `.glb.import` /
`.gltf.import` entries for all models, the 29 sound effect `.ogg.import`
remaps under `assets/audio/` with their imported `.oggvorbisstr` samples under
`assets/.godot/imported/`, and the imported scenes and textures (verified with
`unzip -l`, `md5sum` of the packed library and `apksigner verify`).

### Releases and test builds

Git holds the source, tools, assets and docs. It does **not** hold `builds/`,
`apk-parts/` or `game/.godot/` (all are in `.gitignore`). Every build shipped
for testing is attached to a GitHub Release, so old APKs stay downloadable and
the repository stays small.

One-time setup in this workspace:

1. Create an empty repository on GitHub, for example `living-dungeon`.
2. Create a GitHub token for that repository. A fine-grained token needs
   **Contents: Read and write**; a classic token needs the `repo` scope.
3. Save the token in Freebuff under **Settings -> Project settings -> Secrets**
   as `GITHUB_TOKEN`. If no git remote named `origin` points at the GitHub
   repository, also save `GITHUB_REPO=owner/repo` there.

Publish a build (the files stay out of git):

```bash
tools/publish_build.sh android-2026-12-21-01 \
  builds/android/LivingDungeon-debug.apk \
  builds/android/LivingDungeon-debug.apk.idsig
```

The script creates a release for the tag (or adds the files to an existing
release with that tag), uploads every file as a release asset, and prints the
download links. Use a new tag for each build, for example
`android-2026-12-28-01`. Set `RELEASE_NOTES="..."` to add a description.
After upload, `builds/` can be deleted to free space. On GitHub, users open the
**Releases** page (or the **Latest test build** link above) and download the
newest APK. With a public repository, the APK downloads directly on a phone
without a GitHub login.

## NetHack 3.6.7 source parity check

The frontend was checked against the NetHack 3.6.7 source:

- **Monsters**: all 390 unique monster names of `src/monst.c` (lower-cased) are
  keys of `SpeciesData.SPECIES`; the other 9 keys are unused old Hack/generic
  aliases (`centaur`, `demon`, `dragon`, `mimic`, `nymph`, `piercer`,
  `unicorn`, `violet fungi`, `zombie`) that no NetHack monster maps to.
  Capitalised uniques are found through the lower-case lookup.
- **Commands**: every entry of `NHud.COMMANDS` (single keys, `#name` extended
  commands and `^O`) exists in `src/cmd.c extcmdlist[]`; the 20
  `WIZARD_COMMANDS` are the `WIZMODECMD` entries of that table, without the
  `#ifdef DEBUG` ones (`#wizbury`, `#migratemons`) and without `#panic` (the
  fatal crash test).
- **Overlay**: the files under `nethack/overlay/` differ from stock 3.6.7 only
  in what the PTY build needs: `unixconf.h` (TERMINFO off), `unixmain.c`
  (`main` renamed to `nh_main`), `unixtty.c` (curses include), `sysconf`
  (`WIZARDS=*`, so the Wizard mode switch can start `playmode:debug`),
  `allmain.c` (an `nh_sonde()` hook before each command), and the new files
  `win/tty/nh_termcap.c` (terminal screen emulation) and `src/nh_sonde.c`
  (the probe writer). No game rule is changed.

## Free realistic monster models

The "missing" monsters (archons, angels, ...) were not missing: their
capitalised `mname` missed the lower-case lookup. With that fixed, every
NetHack monster has a WeAreHack model. For better-looking free models:

- **Quaternius "Ultimate Monsters"** (<https://quaternius.com/packs/ultimatemonsters.html>):
  CC0, 50 animated monsters, glTF; stylised low poly, not realistic, and it has
  no NetHack-specific creatures (no archon, angel, ki-rin, mind flayer, ...).
- **Sketchfab** (<https://sketchfab.com>): CC0 and CC-BY creature models exist
  (download needs a free account); licences differ per model and they come in
  no common style, rig or scale.
- **grab3d.com, mint.gg, vinish.dev**: newer libraries of high-poly AI-made
  GLB models (hundreds of thousands of triangles, several MB each); not
  verified, no clear licence per file.

None of these were imported: they would not match the 400 WeAreHack models in
style or animation, and the WeAreHack models are already in the game for every
species.

## Credits and licence

See [CREDITS.md](CREDITS.md). This is a free, non-commercial fan project.
NetHack 3.6.7 is © the NetHack DevTeam and distributed under the NetHack
General Public License; its source and licence text are at
<https://www.nethack.org/>.
