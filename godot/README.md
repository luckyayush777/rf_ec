# BENCH - GPU repair

Open [project.godot](project.godot) in Godot and press **F5**. If the Project Manager opens, choose **Import**, select this file, then **Import & Edit**. The main scene is [scenes/workbench.tscn](scenes/workbench.tscn).

Developed and checked with **Godot 4.7.2**, using **GDScript and the Compatibility renderer** for desktop play. No external Godot plugins are required.

## Implemented

- **Repair jobs**: play opens on an empty bench. Take a job on the shop computer's internal portal; someone from the customer's household walks the card up the garden path to the delivery hatch under the window (a different person every time), while a tech's parcel is immediately ready on the counter by the trade slot. When you return a customer's card, the same person comes back for it. Carry it to the repair desk, open it, diagnose and fix the card, then return it from the portal and take customer payments at the register. Every return gets a quality report; techs rate it (working, on time, late costs double) and good repairs build a shared tech reputation that brings a new tech shop into your network every five. Some customers want a mod instead: their fan shroud resprayed in the colour and finish they ask for, with a spray gun you load by clicking its cup (red, green, blue, white, black) and knob (matte or gloss). A tech's card needs only the tools for its tagged faults; a customer's needs a test bench, from the $150 budget rig up to the $400 testing station. See [Repair jobs](#repair-jobs), [Resprays](#resprays) and [Tech reputation](#tech-reputation).
- **The neighbourhood and the megacorp**: customers are households on a map. Each starts red with a broken card and turns yellow or green by how satisfied the repair left it (price against their quote, and how many days it took). Enough happy households open the next zone and its customers. Locked zones are turf of the megacorp CSI, which starts gluing its cards' screws shut; soften the glue with the heat gun and suck it off with the suction pen. N shows the map; a wall screen for it is sold in the shop. See [The neighbourhood and the megacorp](#the-neighbourhood-and-the-megacorp).
- **The view outside and the time of day**: the shop sits at the top of a flower meadow in a cozy alpine valley. A three-bay window in the right wall looks past soft pines and a wooden fence, down to a lake and a village on the far shore, over pine-forested hills to snow-capped mountains and a hazy skyline. The sky follows the shop clock: morning, a western sunset straight out of the window, then a night of stars, moon and lit village windows. Afternoon sun throws a window-shaped patch into the room; at night the room dims and the workshop lamps turn warmer. Leaving through the front door ends the day. See [Day and night](#day-and-night).
- Rounded, stylized 710 / 2GB DDR3 GPU with rounded fins and larger capacitors/screw heads, retaining its original component hierarchy and 12 separate worn-pad residue meshes. Delivered cards use one of three consistent brand palettes: **Lotac** (teal, cream and orange), **Vsus** (navy and mint), or **CSI** (charcoal, plum and red). Each brand has matching printed retail packaging; components, specifications and repair behaviour are shared.
- Imported workshop interior with a brick back wall, painted side wall, tiled floor, a delivery window in the right wall, background instrument bench, oscilloscope, labelled parts bins, soldering station, stool and trolley. The runtime is enclosed for first-person play; the editor keeps a cutaway overview. The props are scenery. See [room authoring](../models/shop-interior.md).
- Native, editable repair-desk scene with mat, holder jaws, tray, canvas tool roll, simplified lamp/spare-parts props, and floor.
- Imported second testing desk, aligned beside the repair desk using tabletop bounds.
- Native LCD test monitor with a physical power button, status LED and a visible signal cable to the testing board. The assembled GPU seats in the board and returns to its repair holder; the monitor runs a deterministic pseudo-3D racing demo whose simulated rate follows the card's core clock. The clock holds 1905 MHz below 70 degrees C and drops in 15 MHz bins to 600 MHz at the 105 degrees C limit (60 FPS at full clock, down to 8 FPS fully throttled); a throttling card also stutters with uneven frame pacing and hitches. Hot VRAM does not slow the feed; it shows memory errors as sparkling pixels, garbage blocks and torn rows. The testing station's monitor lists the lap time, core **MHZ** and **GPU °C**; the budget test rig's shows only the picture and frame rate. The game plays through the monitor speakers: an engine whose pitch follows the car's speed, road roar, tyre squeal in tight bends and a whoosh when passing. Its sound breaks up with the card: at low frame rates the engine pitch moves in steps, a hitched frame loops the last fraction of a second into a stuttering buzz, and hot VRAM adds crackles. Attachment and power-on sounds are included.
- The test-board GPU fan spins with its hub label while the housing stays fixed. Dustier cards run faster and blend in `loud_gpu.wav`; clean cards settle to `ambient_gpu.wav`. Speed and sound ease toward the current cleanliness, including live debug cleaning. Removing the card stops the loops and spins the rotor down to its authored pose. Monitor power controls only the display; the seated card keeps running. These are simulated cooling responses, not measured RPM or temperature.
- First-person-only play: WASD walking, captured mouse-look, capsule collision against the room/desks, a centred interaction prompt and distance-limited picking. Tab/Escape releases the mouse; focus loss pauses active holds. Orbit poses remain only for existing automated service fixtures.
- Handheld thermal camera on the repair desk. Buy it for **$175** from the PC shop; it appears on its stand at the right rear of the bench. It has a live low-resolution display and RMB viewfinder. Both display the aimed surface temperature in degrees C, its name, and a spot crosshair. The fixed 20-100 degrees C palette shows visible surface heat at 9 Hz, with a spot readout and an approximation warning for reflective metal. Separate memory/core/cooler temperatures warm under test-board power and cool gradually when disconnected. Internal fan/heatsink dust is the main fault. Existing front/rear memory packages have native U1-U10 / VRAM markings.
- Surface picking, animated whole-GPU lift/set-down, independent inspection rotation/zoom, and flip.
- Holder jaws open during inspection and close when the GPU returns.
- Metadata adapter that validates named parts and original parent relationships, records original transforms, and creates service definitions.
- Animated canvas tool bag pulled toward the front of the bench, clear of the screw tray, with five stitched pockets to start. In **F4 → Tools**, buy five more for $200 and the final five for $499. Held tools keep their slots. Stand tools use none. Press **Q** to put a tool away. Clicking it opens a large live 3D view over the blurred room and unrolls the fabric; click a visible tool or its keyboard-accessible label. Switching returns the previous tool, and closing rolls the bag shut. Purchased tools fill the empty pockets. The thermal camera stays on its stand and is also selectable from the footer after purchase.
- Screwdriver equip/return, automatic toolbox opening, and desk placement/retrieval with footprint and obstacle checks. Inspection can continue with the screwdriver equipped.
- The tools share rounded shapes, charcoal grips, ivory accents and beveled edges, with individual colours for the blowers, spudger, IPA bottle, paste syringe, fan oiler and thermal camera. Working tips and proportions are retained. The syringe has a finger rest and graduation marks, the wipe has folded edges, and the scraper/wipe shown on the paste face match the kit. See [tool-kit authoring](../models/tool-kit.md) and [screwdriver authoring](../models/screwdriver.md).
- Fan cable unplug/reconnect with plug animation, wire deformation and a connector click (lower as it unplugs). Cable handling requires empty hands; cooler screws require the cable unplugged.
- All eight screws support 1.5-second hold-to-turn removal/refit, independent paused progress, labeled tray slots, and exact original parent/transform restoration. Shallow screw seats remain visible when screws move to the tray; click an empty seat with the screwdriver to seat that screw immediately, then hold to tighten it in place. Released screws retain their progress and follow the GPU.
- Fan and heatsink/cooler assemblies can be lifted after their cable/screw requirements are met, rotated while held, placed on clear repair-table space, picked up again, stored, and refitted to their exact original mounts. The fan travels with the cooler if still attached.
- Part-owned dust masks on the PCB front/back, fan, heatsink, and screw heads. Each mask stores thickness: a dust job coats two of the card's three parts (board, fan, cooler), chosen when the job is posted and kept in saves; a grey film covers about 85% of each coated mesh (half that on the heatsink) in clumpy, randomized cloud, and builds into lighter, opaque felt where air and gravity deposit it: fin tops under the fan's blade sweep, fan blades toward the hub, upward faces, and the board just outside the cooler where fin exhaust spills. The lit dust shader adds fibre grain, relief and a soft sheen at grazing angles, and feathers patch edges. Fan dust is generated only on exposed upper faces, so it does not appear inside the housing or beneath blades. Cleaning one surface leaves the other parts and sides dirty, including after detachment or refit. Imported mesh winding is corrected so masks align with rendered and picked faces; decorative pieces over the fan hub do not block cleaning its cap.
- Focus works on the full card or a selected detached fan/heatsink. E picks up a detached part even with a tool equipped; R opens its focus view; E on the mat places the part while keeping your tool. Tools can be picked up or returned while holding the part. New metadata-defined assemblies share this inspection path. Detaching/refitting still requires empty hands. Holding a detached fan does not block screwdriver work on the remaining board; full, partially dismantled, and bare boards remain serviceable on the mat. After returning the tool in focus, click the cable to unplug it or a loosened assembly to lift it.
- **Flick the fan** in focus (R) with empty hands (Q to return a tool). Click a blade for a repeatable spin or drag it around the hub and release to choose direction and strength. Try the same click after cleaning. A clogged fan flutters and stops quickly, while a clean fan spins up faster under the blower and coasts with a fading whir. Works on the card or the detached fan. Use the shroud to lift a loosened fan.
- Focus cleaning: hold LMB and sweep over visible dust; RMB drag or Flip exposes the backplate. Only the selected part and its live dust masks appear in focus; watch the dust clear as you work. Choose **Put away** to return the tool and stay in focus.
- Shop **air blower** (electric duster) in the tool bag. It works in focus: hold LMB and sweep its narrow jet. Thick felt lifts quickly in clumps; the last thin film clings and needs steady air. Air also carries a little way past the aimed surface into faces turned toward it, such as fin gaps or the fins under the fan. Cleaned dust leaves as a soft cloud with falling flakes. Its motor (a synthesized placeholder until `assets/sounds/air_blower.wav` is supplied) winds up on the trigger and coasts down after release. Blowing on an idle fan's rotor freewheels it, then it coasts to a stop; a dry bearing grinds while it spins, and the rotor cannot be serviced until it stops.
- Development-only **Dev blower** in the toolbox. Its nozzle follows the crosshair and must point at a visible part to remove dust. Holding the trigger plays the supplied air recording, with its steady section looped. The Tab menu shows overall and per-part cleanliness. At 98% cleanliness, that part's remaining dust clears and its jingle plays once (unless sound is muted).
- The Escape menu opens with collapsed sections: **Dust & diagnostics**, **Assembly**, **Fault setup**, **Repair speeds**, **Lighting**, **Map** and **Sound**. Click a header to expand or collapse its subpanel; expanded groups scroll inside the menu when needed. The six debug sections appear only in debug builds. **Map** has opacity sliders for the neighbourhood map's green (your turf and influence) and the contested red, applied to the N map and the wall screen and saved into `tuning/map.cfg`.
- **Debug tuning ships with the build**: the Repair speeds, Lighting and Map values are saved into the project's `tuning/` folder (`repair_speeds.cfg`, `lighting.cfg`, `map.cfg`) when you change them in developer mode from the editor. Commit those files; play in either mode, and the playtest export, loads them. Player mode cannot change them. Automated fixtures ignore them and start at the authored values.
- **Lighting (debug)**: **Escape → Lighting → Scene light** scales the room lights and the light on the view outside together, from 0.2x to 1.6x. Without a saved level, play starts at 0.75x of the authored rig. The level persists in `tuning/lighting.cfg` and ships with the build; automated fixtures ignore it.
- The frame rate shows in the top-right corner.
- Debug builds have **Clean GPU**, **Advance clock 1 h** (to look at the evening and night sky) , **Fix card and return it (paid)** and **Kit out shop (buy and place everything)** under **Dust & diagnostics**. Kit-out buys every tool and upgrade and all three expansions at no cost (left of the room, behind it, and behind-left), then arranges the shop as a saved layout (`KIT_LAYOUT` in `scripts/shop_inventory.gd`, captured from a play session's build view): the PC near the front of the left square with the test station turned beside it, the queue display at the far left wall and the repair desk in the starter room's back corner. A spot that is not clear (you standing on it, a card on the desk) falls back to the clear floor nearest the repair desk, or leaves the desk or PC where it is. Hands must be empty and build view closed. The last one strips any glue, reassembles the card, clears every fault and returns it through the normal portal return, so the client pays (and a customer scores it) as usual; the card must be unboxed, set down and off the test board. Debug builds also have **Disassemble GPU** / **Reassemble GPU** under **Assembly**. Clean GPU clears every dust mask; a connected test monitor recovers as the card cools (dried paste still throttles it). Disassemble GPU unplugs the cable, moves all eight screws into their tray rows, and lays the heatsink and fan out on the mat just left of the card; normal refitting still works afterward. Disassembly is available when the GPU is set down and off the test board.
- Low-density dust remains visible until its mask is fully erased. In debug builds, the bottom **highlight dust** button toggles a magenta view of remaining dust through parts. If dust remains 30 seconds after equipping the Dev blower, this view turns on automatically. Rotate, flip or remove parts to expose dust before cleaning it.
- Pointer release, Escape and window focus loss pause active screw turns. Tool/cable/inspection changes are blocked during active service animations.
- Screwdriver, blowers and cleaning jingles share a sound toggle; see [asset credits](ASSET_CREDITS.md).
- **Repair status overlay** (debug builds, developer aid): expand **Escape → Dust & diagnostics** and switch on **Repair status overlay**; the choice is remembered. It lists the Job (including the rolled faults the customer only hints at, or the colour of a respray), then Dust, Thermal paste, Fan bearing, Respray (on a respray card), Assembly and the live Test run readout, each red (broken or untouched), yellow (in progress) or green (done), with hidden truth such as paste contact percentage. It stays visible during play and above focus views.
- **Repair speeds (debug)**: expand **Escape → Repair speeds** and adjust **Dust clearing**, **IPA wiping**, **Paste scraping** or **Glue suction**, and **Glue stays soft** (how many seconds heated megacorp glue stays soft, 10-180 s, default 60). Each multiplier ranges from 0.1x to 20x; 1x is the original speed and higher values remove material faster. Changes apply immediately and persist in `tuning/repair_speeds.cfg`. **Reset repair speeds to 1x** restores the baseline (and 60 s for the glue). Dust affects both blowers; IPA affects paste residue and fan-shaft gunk. Brush sizes, scrape-before-wipe rules and paste application stay the same. Player mode and exported builds use the saved rates. Automated fixtures start at 1x regardless of the saved tuning.
- **Sound mix**: expand **Escape → Sound** for a Master slider and one slider per sound (fan quiet/loud loops, bearing grind, air blower motor, Dev blower air, screwdriver, clean jingle, GPU seating, part reattached (work done), fan cable plug, monitor button, racing game, sticker peel, spudger scrape, IPA wipe, paste squeeze, bearing oil drop, heat gun, suction pen, spray paint hiss, payment ka-ching, card swipe, tip motif, unboxing, card set down, delivery hatch shutter, equipment placed, shop PC keys and mouse), from silent to 200%. Changes apply live. Run from the editor, they save into `default_bus_layout.tres`, so they can be committed and are also editable in the editor's bottom **Audio** tab; exported builds save them to user settings.
- Service-rule evaluator, exercised against 1,024 checked-in expected decisions and used by the live cable/screw controller.

## Controls

The top-right ticket shows your current repair and pay under the clock and wallet.
A **~** marks a customer quote. The ticket flags jobs due today or overdue.
The prompt below the crosshair shows what you can do. Use the corner shortcuts
to inspect a held part or swap tools. Escape > Controls has the full key list.

At the shop computer, point at a job on **F1** to read its note, deadline and
missing tools below the list. A padlock means you need equipment. **Accept**
takes the job. Open **F2** for the running bill. After a return, step away from
the computer to see the receipt.

| Action | Control |
| --- | --- |
| Walk / look | WASD / mouse; no third-person view or camera presets |
| Release/resume mouse | Tab or Escape; releasing also ends screw/blower holds |
| Interact / pick up | Aim the crosshair and press E (or click); move within reach |
| Build view | B with empty hands: top-down floor plan for expansions and arranging or stashing equipment; B to leave. See [Build view](#build-view). |
| Shop computer | E or click on the beige PC by the front wall (screen, cabinet or keyboard). The camera settles on the CRT and the cursor is freed: click tabs and buttons on the screen, or press F1 / F2 / F3 / F4 for the job board, bench, ledger and supply shop. Esc or Tab steps away. Set held parts down first. Sitting down types a quick burst on the clacky keyboard; page keys and stepping away clack too, and every mouse press and release clicks (recorded CC0 sounds, see [asset credits](ASSET_CREDITS.md)). |
| Fetch a parcel | E or click on the parcel on the counter under the window, by the delivery hatch or the trade slot (empty hands: set parts down and return the tool first). It is carried in both hands: aim at a clear spot on the repair desk (green ring) and press E or click to set it down; Q puts it back where you lifted it. |
| Open the delivery box | E or click on the box on the repair desk; the flaps open and the card slides out of its sleeve into its holder (recorded sounds, see [asset credits](ASSET_CREDITS.md)) |
| End the day | E or click on the front door (EXIT sign). Set held parts down first. The screen fades and the shop opens again at 09:00 the next day, with you back by the bench. |
| Return a card | Portal **My bench** tab: **Return card to customer**. The card must be reassembled with its fan cable connected and set down. |
| Inspect GPU | E on the card, including with a tool equipped; RMB + mouse rotates, F flips, wheel adjusts holding distance. With a part held, R opens focus; E on the mat places that part and keeps the equipped tool. |
| Place / return held card | GPU and detached parts sit in the left hand. Aim at the desk: a green ring marks a clear placement and red marks a blocked spot. E places the part while keeping your tool; Q returns the carried card to its repair holder. |
| Carry GPU to testing | With an assembled GPU and empty tool hand, E on the test board; a held card transfers directly |
| Remove tested card | E on the installed card or board; it returns to the holder |
| Wiggle test | Aim at the seated card, hold LMB and move the mouse side to side: the card rocks in its slot (the view stays put). Watch the monitor for dropouts. |
| Loupe | Take the loupe from the tool roll and click the GPU: focus opens on the gold fingers under a round lens. Click a spot to centre and double the magnification; the wheel zooms much deeper than other tools allow. |
| Monitor power | E on its physical button; monitor power does not disconnect board power |
| Switch tool (anywhere) | **T**: opens the tool bag from anywhere, including while holding a part or inside a service close-up. Pick a tool (or Empty hands) and you return to where you were; from a close-up it reopens on the same part, framed for the new tool. T or Esc closes the bag. |
| Select / switch tool | Click the tool bag or press E on it; wait for it to unroll, then click a tool or select its label with arrow keys + Enter. Esc rolls it closed. |
| Open GPU service window | With screwdriver, a blower or a paste tool equipped, click the GPU/backplate, screw or empty seat. E picks up the GPU instead; R while holding it opens focus. The room blurs behind the sharp GPU. RMB drag rotates the view; wheel zooms; Flip reveals the other side. Click Put away to put the tool away without closing focus. Esc closes. |
| Turn/refit screw | In focus, aim the screwdriver tip at a screw or empty seat and hold LMB. The handle turns with the screw on the manual driver. The electric driver spins just the bit and chuck. A refit screw seats immediately; holding turns it, releasing pauses. |
| Connect fan cable | With empty tool hand, E on plug/socket/wire |
| Lift assembly | E on fan/heatsink after removing its cable/screw dependencies |
| Rotate / place / refit assembly | RMB + mouse / E on clear repair tabletop / Q; cooler refits before fan |
| Clean dust | Equip the air blower, click a part for focus, hold LMB and sweep the jet over exposed surfaces; remove assemblies to reach internal dust. Debug builds also have the wide-footprint Dev blower. |
| Thermal camera | After buying it from F4 Shop: E on the orange camera on the repair desk; hold RMB for its larger viewfinder |
| Neighbourhood map | N toggles the map over the view (walking carries on underneath). The bought wall screen beside the window shows the same map. |
| Remove megacorp glue | After buying them: E on the heat gun on its stand at the right of the bench (or take the suction pen from the tool roll's last pocket), then click the GPU for focus. Heat gun: hold LMB and every glue blob facing you warms until it glows soft (flip the part for the other side). Suction pen: hold LMB on soft glue to suck it off. Q returns the gun to its stand and the pen to the roll. See [Megacorp warranty glue](#megacorp-warranty-glue). |
| Respray a fan shroud | Load the spray gun on its stand at the front right of the bench: click its paint cup for the next colour, its back knob for matte / gloss. Take the fan off the card (unplug its cable, unscrew its four screws, lift it). E on the gun's body, click the detached fan for focus, then hold LMB and sweep the spray over the shroud; RMB drag to reach the sides. In focus the **Colour** and **Finish** buttons reload the gun in hand. Q returns the gun to its stand. See [Resprays](#resprays). |
| Repaste | With the heatsink removed, equip spudger / IPA wipe / paste syringe and click the GPU or detached heatsink. Hold LMB on the framed die or base to scrape, wipe or squeeze. See [Repasting](#repasting). |
| Oil the fan bearing | In focus on the detached fan: click the hub sticker, then the hub to pull the rotor. Hold LMB along the shaft with the IPA wipe, then aim the oiler at the bearing and hold LMB until a drop falls from the needle. Click the rotor to refit it. See [Fan bearing](#fan-bearing). |
| Place / retrieve a tool | E on clear repair tabletop / E on placed tool |
| Return equipped tool | Q, also inside a service close-up (the part stays in hand and the close-up stays open). With a part in one hand and a tool in the other, Q returns the tool first; press Q again to return or refit the part. The thermal camera returns to its desk stand, other tools to the toolbox. |
| Debug clean/disassemble and dust highlight | Tab to release mouse and open the debug cleaning menu |
| Toggle sound | M |
| Save / load | F5 saves (quicksave), F9 loads it; works in build view, focus and at the PC. **Escape → Saves** also loads this morning's autosave, starts a new game or jumps to a scenario. See [Saves and scenarios](#saves-and-scenarios). |

This controller targets desktop keyboard/mouse. The centred ray is depth-tested:
hidden screws and memory cannot be picked through another surface. Most room props
are fixed scenery; the GPU, service assemblies and three tools are the supported
pickup objects. There is no jumping or free physics throwing.

## Player mode and playtest builds

**Player mode** is the game a playtester gets: the $100 starting wallet (no unlimited funds
and no switch for it), and no debug menu sections, Dev blower, kit-out, scenarios or FPS
readout. The Escape menu keeps Saves (save, load, new game), Controls and Sound. The repair
speeds, light level and map turf set in the debug sections are saved into `tuning/` and apply
in player mode and the export too. Elsewhere in this README, "debug builds" means developer mode.

- Exported builds are always player mode: a release export by definition, and the
  **Windows Playtest** preset (`export_presets.cfg`) also adds the `player` feature, so a
  debug export of it (for console logs) is player mode too.
- In the editor, **Escape → Saves → Play as a player (new game)** switches to player mode
  and starts a new game. The choice is remembered between runs (`user://bench_debug.cfg`);
  the same place has **Back to developer mode (new game)**. That button exists only in
  debug builds, never in an export.
- `-- --player` on the command line forces player mode for that run.
- The check suites ignore the remembered choice, so they always have the developer tools.
- Loading a developer save in player mode keeps the real wallet and drops the Dev blower.

To build the playtest: install the Godot 4.7.2 export templates once (**Editor → Manage
Export Templates → Download and Install**), then **Project → Export → Windows Playtest →
Export Project** (untick *Export With Debug* for a release build). From the command line:

```powershell
& 'C:\Users\user\Desktop\ayush.dev\godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path godot --export-release "Windows Playtest" build/playtest/BENCH.exe
```

The preset writes one self-contained `godot/build/playtest/BENCH.exe` (the pack is
embedded) and leaves out `tests/`, `tools/` and `scenarios/`. A tester's saves go to
`%APPDATA%\Godot\app_userdata\BENCH - GPU Repair\saves\`.

## Saves and scenarios

Saving works the same in the editor's Play as in an exported game: no build is needed.
Saves are files in the user data folder (`user://saves/`; on Windows
`%APPDATA%\Godot\app_userdata\BENCH - GPU Repair\saves\`), so they survive stopping
the game and changing the code.

- **F5** writes the quicksave and **F9** loads it. Saving waits until nothing is moving
  (a lift, a screw turn, unboxing, the end-of-day fade).
- Walking out of the front door writes the **autosave**: each morning is a restore point.
- **Escape → Saves** shows both slots, **New game**, and the **scenarios**: set moments to jump
  straight into for playtesting (a tight budget, a dried-paste card on the bench, a
  three-fault card in a kitted-out shop, a glued CSI card, one return from Old Town, one
  good repair from a new tech, closing time, a respray on the bench).

Loading restarts the scene and applies the file to a fresh shop, so anything a file leaves
out keeps a new game's value. A save keeps the shop exactly: money, clock, labour rate, the
board, the bench card, the ledger, households, tech reputation, purchases, expansions,
where every piece of equipment stands, your position and the job RNG (a seeded board carries
on where it was). The card on the bench keeps its **coarse** repair state: which parts are
off and where they lie, screws in the tray, the cable, which parts are dust-free, the paste
cell by cell, the bearing's shaft and oil, the glue still on, and whether a respray is
done. Dust patterns, half-finished strokes, softened glue, a half-sprayed shroud and an
opened fan reset to the start of that step;
tools go back in the roll, and a held or tested card goes back in its holder. A boxed card
waits in its box on the desk.

Scenarios are partial saves in `scenarios/*.cfg` (Godot's ConfigFile text): only what differs
from a new game, plus shortcuts a real save never writes: `[shop] kit_out=true` (the debug
kit-out), `owned=[...]` (equipment without a saved spot is set beside the repair desk) and a
`[jobs] card={"faults": [...], "source": "tech"|"customer", "brand": "CSI", "glued": "fan"|"all",
"stage": "boxed"|"bench"}` recipe (a respray is `{"mod": "repaint", "paint": "blue", "finish": "matte",
"source": "customer", "stage": ...}`, with a colour from `COLOURS` and a finish from `FINISHES`
in `scripts/gpu_paint.gd`). A household needs only `stars` for its colour. To make a
new one, copy a scenario, or press F5 at the moment you want and copy the quicksave from the
user folder into `scenarios/`, trimming what does not matter. `--suite save` loads every
scenario, so a code change that breaks one fails the checks.

Launch straight into a save with user args after `--`: `--load=quicksave` (or `autosave`) or
`--scenario=02_paste_job`. In the editor, set them under **Project Settings → Editor → Run →
Main Run Args**.

## Repair jobs

Play opens in a small, worn workshop with an air blower and a basic screwdriver. A budget test rig stands in the free first expansion to the left. In developer mode **unlimited funds is enabled**; turn it off on the PC shop page to use the $100 starting wallet and job earnings. Player mode always uses the wallet.

**The first customer.** A new game (not a loaded one) skips the job board for its first job:
at 09:00 you stand facing the delivery hatch while someone from Lakeside Lane comes up the
garden path with a dusty card, rings the bell and says what is wrong (the fan roars and is
caked in dust). It is already accepted. Carry it to the desk, open it and blow the fan clean
with the air blower; only its outside is dusty. Once it is spotless the status line says how it
goes back (the shop computer's **My bench** page, **Return**). It is a fixed **$30** with no
diagnosis or labour, and a same-day return always tips, so they come back smiling. The
notice then points at the board's respray and the tools it needs. After that the loop is the
usual one:

1. **Take a job.** Walk to the shop computer, a beige 486 with a green-phosphor CRT on
   the desk by the front wall, and click its screen. The internal **BENCHWORKS REPAIR-NET**
   portal has four pages (F1-F4): **Job board** (open requests), **My bench** (the
   accepted card, its status, the customer's running bill and the return button) and
   **Ledger** (balance, customer rating and returned jobs), and **Shop** (tools, equipment and room upgrades). The header shows the shop
   clock. **Accept** puts the request on your bench. Locked requests list the equipment you need: a tech's card needs only the tools for its tagged faults, while a customer's card also needs a placed test bench (the budget rig or the testing station) and the thermal camera. Requests come from two kinds of client
   (see [Clients, bills and satisfaction](#clients-bills-and-satisfaction)):
   - **Techs** have already diagnosed the card. They describe the symptoms, pay a posted
     price, and tag the box with the faults they found. They want it right and fast; good
     repairs build your [tech reputation](#tech-reputation).
   - **Customers** are households on the [neighbourhood map](#the-neighbourhood-and-the-megacorp)
     and only leave a note such as "fix it". You diagnose the card and bill them; the board
     shows their quote and when they want it back, and their satisfaction colours their home.
     Some customers want a [respray](#resprays) instead of a repair.
2. **Fetch and unbox it.** Your first customer arrives with their child. Some families
   return together on future jobs. Other households send a different visitor each time.
   The child gets a turn to speak and waves on a happy collection. The adult comes through
   the yard gate with the box in both hands and trudges up the stepping stones, shoulders dropped
   and looking sad. The roller shutter on the delivery hatch under the right-wall window
   rattles up as they come through the gate. They ring the counter bell, say what is wrong in
   a speech bubble, set the box on the outer ledge and push it in onto the counter, sigh, and
   head off round the side of the shop. A household that has been before is a regular: the
   board says who came last time and how that went, and they say hello at the window. The shutter's opening and closing have distinct recorded sounds (see
   [asset credits](ASSET_CREDITS.md)). As soon as you accept a tech's job, the box is ready
   on the counter by the **trade slot** beside the hatch. It never waits for the shutter,
   even while someone is collecting at the hatch. Carry the box to the repair desk and
   set it down on a clear spot (see [Controls](#controls)). Its lid carries the paperwork, handwritten: a tech's fault tag in
   marker (green tag for one fault, yellow tag for two, red card for three or more, signed),
   or a customer's yellow sticky note in ballpoint. One click breaks the seal, opens the hinged lid and lifts the
   card out of its foam cradle and silver anti-static sleeve into the holder. The open,
   empty package slides to a clear spot beside the mat and stays until the job is returned.
3. **Diagnose and repair** with the existing tools. A tech's symptoms and tag teach the
   signs: runs hot, roars and shows coloured sparkles: dust. Slows down after warming
   up, with no artifacts: dried paste. Grinding: the fan bearing. A customer's note says
   nothing useful, so you diagnose the card yourself.
4. **Return it** from **My bench** once it is reassembled, plugged back together and
   set down. A tech pays the posted price immediately for a working card and uses the
   courier. A customer comes back to the hatch. A faulty card earns no payment.
5. **Take payment.** Leave the computer and click the cash or card on the counter.
   You can also aim at the register to the left of the hatch and press **E**.
   The total includes the tip. The bill stays fixed while the customer waits.
   - **Cash** — Click the matching slot for each bill in hand. The drawer holds
     **$1, $2, $5, $10, $20 and $50** bills. Once the customer's money is filed,
     click those same stacks to count out change. Right-click or **Undo** returns
     the last bill. **Clear** puts all the change back. Click **Give change**.
   - **Card** — Drag the card all the way to the right through the reader. Enter
     the whole-dollar total with the keypad or keyboard and press **Charge** or **Enter**.
   - **Esc** lets you step away. Reopen the register to resume, including after a save
     and load. The customer waits until the change or charge is exact.
6. **Hand back the GPU.** After payment, the register rings and the carton slides
   onto the ledge for collection. The wallet, receipt and rating update together.
   A three-star job gets a neutral face and four or five stars a smile. A card still
   broken goes straight to an unpaid collection and earns a complaint.

The bench holds **one card** at a time (`MAX_QUEUE` in `scripts/repair_jobs.gd`). The
**job-queue display**, available for $120 in the PC shop, shows each slot with its
customer, branded model, pay, status (in the box / on the bench) and complaint, plus the balance and
the last result. While a customer owes payment, the display shows their name and the amount due. The slot opens again when you settle the bill at the register.

Jobs choose brands from a shuffled bag of Lotac, Vsus and CSI, so the board starts with
one of each. Brand palettes are fixed: another Lotac card always uses the same complete
scheme. Brand changes recolour the PCB, housing, blades, hub, screw heads, chips,
capacitors, cable and heatsink; gold contacts and repair residue keep their diagnostic colours.

**How many faults a card has.** With *n* fault types (three for now: dust, dried paste,
dry bearing), a card has *k* faults with probability

P(k) = (1 − r) · r^(k−1) / (1 − r^n),  for k = 1 … n,

so each extra fault is *r* times as likely as one fewer. Choosing
r = (1 + √37) / 18 ≈ 0.3935 puts three faults at exactly 10 in 100:

| Faults | 1 | 2 | 3 |
| --- | --- | --- | --- |
| Chance | 64.6% | 25.4% | 10.0% |

Which faults is uniform. Adding a fault type keeps the same *r*, so many-fault cards
get rarer still (with four types: 62.1 / 24.5 / 9.6 / 3.8%). Every card has at least
one fault, and everything not rolled starts healthy: clean, freshly pasted, oiled.
A tech pays $40 for dust, $60 for paste and $45 for the bearing they diagnosed.
An exterior-fan-cleaning referral always remains available for $25 and needs only the air blower; its internal surfaces start clean. The opening board also shows a tech's repaste card (its tools alone unlock it) and a customer's respray. The board holds three requests, plus one more for each further zone of the neighbourhood the shop has opened. Progress, purchases and equipment positions are kept in saved games (F5, and each morning's autosave; see [Saves and scenarios](#saves-and-scenarios)). More bench slots are pending.

### Buying and arranging equipment

Use the PC and press **F4** for **Bench Supply**, or click its Shop tab. Scroll the page; Tools, Equipment and Workshop select departments. In developer mode **Unlimited funds** starts on. Switch it off to have purchases subtract from your wallet; player mode has no switch and always pays. Prices are provisional; purchases are kept in saved games.

- Tools: air blower $35 (already owned), screwdriver $30 (already owned), electric screwdriver $150 (three times faster, does every screwdriver job), magnetic screw plate $600 (removes or refits four screws together), spudger $12, wide scraper $36, IPA kit $18, Veil drops $100, paste syringe $25, fan oiler $20, loupe $45, thermal camera $175, heat gun $40, suction pen $30, spray gun $15, and Dev blower $500 in development builds. Hand tools fill their roll pockets; the thermal camera, heat gun and spray gun arrive on their own bench stands. Consumable refills (and every paint) are included for now.
Every item has a card with a product shot; hover a card to turn the item on its turntable.

- Equipment: budget test rig $150 (included in new games, the test board on an old tabletop over two plywood crates; its monitor shows the picture and frame rate but no temperature or clock), testing station $400 (compact table, board and a monitor with the sensor readout), and queue display $120. The two test benches are one piece: buying the station over the rig **UPGRADES** it where it stands (legs instead of crates, the full readout), and the rig's card then shows **UPGRADED**. Bought equipment waits in storage. **PLACE** (or **MOVE** once placed) opens build view holding it.
- Workshop: lighting $150 and paint/bench refinishing $250 improve the starter room. The neighbourhood map screen ($90) goes up on the window wall beside the window, between it and the front corner. **Shop expansion** (first included in new games, then $300 and $600) is bought in build view: **BUILD** opens it ready to plop one down.

### Build view

Press **B** with empty hands (or use BUILD / PLACE / MOVE on the website) to look straight down on the shop's floor plan. Ceilings hide, the cursor is free and a grid marks the buildable lot; the amber dot is you.

- **Expansions:** click **PLOP DOWN EXPANSION** in the side panel. A 5.2 x 5.2 m square (as wide as the starter room is long) follows the mouse, snapping flush against the existing floor behind or left of the shop and to its corners. Green means it fits; click to buy and build it. The wall between is knocked through under a lintel, and the new floor has its own walls, ceiling and lamp. Squares stay behind the front wall and left of the window, one row deep behind the shop.
- **Equipment:** click a placed piece (or **MOVE** in the panel) to pick it up. The repair desk and shop computer move the same way but stay in the shop (no stash); clear the desk first (card refitted, tools put away, test station empty) and everything on it rides along. Each workstation keeps standing room clear in front of it. Move the mouse to a clear spot, **R** rotates and click places it on a green footprint. **X** (or **STASH**) puts it back in storage; stored pieces are listed with **PLACE**. The door, hatch, other furniture, you and the station's working aisle must remain clear. Empty the test station before moving it.
- **WASD** / middle drag pans, the wheel zooms, **Esc**, **Q** or right-click steps back, and **B** returns to first person.

**Magnetic screw plate** opens in focus when you click the GPU with the tool equipped. Click the fan shroud to remove all four fan screws. For the rear screws, first unplug the fan cable by hand. Equip the plate, use **Flip** to see the back, then click the back plate to place the tool. Hold the left mouse button on either end of the tool and drag outward until it clicks. All four screws come out automatically. Release early to retract and try again. Clear any glue first. To refit, seat the assembly by hand and repeat the same action with all four screws in the tray. Use a screwdriver for individual screws or mixed sets.

Start with the **$25 exterior fan clean**; it needs only the blower and always replenishes. A tech has already tested their card and tagged its faults, so it needs only the tools for those: the screwdriver for an internal dust clean ($40), the IPA kit and oiler for a dry bearing ($45), the spudger, IPA kit and syringe for dried paste ($60). A respray needs the screwdriver and spray gun. Customers' cards are diagnosed here, on a placed test bench (rig or station) with the thermal camera. A megacorp card glued shut also needs the heat gun and suction pen. Buying a bench without placing it does not unlock its jobs.

### Clients, bills and satisfaction

Half of all repair requests come from techs (`TECH_SHARE`); in a new game one in five
requests (`MOD_SHARE`) is a customer's [respray](#resprays) instead. The opening board always starts with one,
so the first card arrives tagged with its faults, which acts as a soft tutorial. Techs rate
the repair, not the bill (see [Tech reputation](#tech-reputation)). A customer request comes
from a red household in the shop's zone that has no card on the board or bench yet; when none
is free, the request goes to a tech instead.

Every returned card gets a **quality report**: a list of checks, each passed or failed. For
now there are two: the card works, and it went back on time (by the end of the day after you
accepted it). A repair is **good** when every check passes. The report is the foundation for
later checks (paste, thermals, damage), which will feed into it without changing how clients
read it.

### Resprays

Not every customer has a broken card. Some want it modded: their fan shroud resprayed in the
paint they name in the note, a colour (red, green, blue, white or black) and a finish (gloss
or matte), such as "matte blue". The board marks it **MOD / RESPRAY** with a **$40 quote**,
about what a tech pays for a dust job, and it needs only the screwdriver and the **spray gun**
($15), so it is early work that sends you into the card. Nothing is broken and nothing is
glued: the card arrives clean, freshly pasted and oiled.

1. **Load the gun.** It stands on its cradle at the front right of the bench. Aim at it and
   its two controls light up, the one under the crosshair brightest: the paint cup glows and a
   ring pulses round the small knob at the back. Click the cup once for the next colour (red,
   green, blue, white, black, then red again): the paint shakes in the cup, which rocks on its
   neck and flashes the new colour, and its band and label show it. Click the knob to switch
   matte and gloss: it clicks round a quarter turn for matte and back for gloss. With the gun in
   hand, the focus view's **Colour** and **Finish** buttons do the same, with the same sounds.
2. Unbox the card, unplug the fan cable, take out the four fan screws and lift the fan
   assembly onto the mat. The gun refuses to spray a fan still on the card: the overspray
   would coat the board.
3. Take the gun (E on its body) and click the detached fan for focus. The status line shows
   what the gun holds and what they asked for. Hold LMB and sweep: paint lands where you aim
   and wraps a little onto the faces turned toward the gun, with a coloured mist and a hiss.
   A thin coat shows as speckled droplets over the old plastic; keep going and they merge into
   smooth paint, shiny for gloss, flat for matte. RMB drag turns the fan to reach the sides and
   the inner ring. The underside is never seen, so it is neither painted nor counted.
4. At 96% the last thin patches fill in, the jingle plays and the bar reads 100%. Refit the
   fan, screw it down, plug the cable back in and return the card.

Sprayed the wrong paint? A coat still wet cannot be switched: load the gun with that paint
again and finish it. A finished coat in the wrong paint can be sprayed over with the right one;
it shows through until the new coat closes up. The bill is labour at your rate plus the paint
used (including any wasted coat), with no diagnosis fee, so a quick respray comes in under the
quote. A card returned half-painted or in the wrong paint is not paid, and the customer says
it isn't the paint they asked for. The household remembers the respray when it next calls.

### Tech reputation

Techs post a fixed price, so the bill does not matter to them; they care about quality. They
rate each card out of 5: full marks for a working card on time, minus **two** for each day
late (a customer loses one), and one for a card still broken. Their stars show on the ledger
but never count toward your customer rating.

Every **good repair** (working and on time) adds one point to a tech reputation pool shared by
every tech. Other repairs earn nothing (nothing is taken away for now). Two techs send work at
the start (Ravi and Dana). Every 5 points another tech shop joins the network (Kofi, then Ines,
then Hal) and posts its first referral on a new job-board slot. Techs never leave. The map's
side panel and the ledger show the pool, the progress toward the next tech and who is in the
network.

**Shop clock.** Play time runs at half a shop minute per second (30 shop minutes per real
minute) from 09:00 on day 1, so the 09:00-21:00 working day takes 24 real minutes. The
portal header shows it. At 21:00 a notice reminds you to close; leaving through the front
door skips to 09:00 the next day. Cards and parcels carry over, and a customer's days keep
counting overnight.

**Customer bills** are itemised on **My bench** while you work:

- a $20 diagnosis fee;
- labour from unboxing to return, billed in started quarter hours at the shop's **labour
  rate** ($20/h by default; the **-**/**+** buttons beside the bill change it in $5 steps,
  from $10 to $150);
- the card's **bill of materials**: everything used on it, at catalogue prices. For now that
  is consumables: thermal paste per gram from the syringe, one IPA pad per fresh pad
  (paste faces) or per shaft-wipe press, and one oil drop per drop. The catalogue in
  `scripts/bill_of_materials.gd` is ready for spare parts once they exist.

The customer pays the total in whole dollars. Every paid return rings a cash register ka-ching; a tip adds a short happy motif just after it (recorded CC0 sounds, see [asset credits](ASSET_CREDITS.md)).

**Satisfaction.** A customer's satisfaction (out of 5) is their price satisfaction plus their
time satisfaction (`rate` in `scripts/repair_jobs.gd`). There is no repair-quality score: a
card that still has a problem simply goes back unpaid at one of five.

- **Price:** their *quote* is what they expect to pay: the $20 diagnosis fee plus the fault
  prices a tech would pay. Every full 10% billed over the quote costs one point
  (`OVERCHARGE_STEP`); a bill at or under it costs nothing.
- **Time:** shop days from accepting the job to returning it. A customer expects the card back
  by the end of the next day (`EXPECTED_DAYS`); each day later costs one point. The board and
  bench page show the quote and "by end of tomorrow", "by end of today" or how many days late.
- **Same day:** a card returned on the day it was accepted earns, half the time, a tip of 10-25%
  of the bill (at least $2), and otherwise one or two extra points (`SAME_DAY_*`, `TIP_SHARE`),
  which can make up for an overcharge. Satisfaction stays between one and five.

The ledger shows each customer's satisfaction and the shop's average; the queue display shows
the average too. Satisfaction colours the customer's household on the neighbourhood map.

## The neighbourhood and the megacorp

The shop works for the households of a small valley (`scripts/neighbourhood.gd`), drawn on the
neighbourhood map: press **N** anywhere for it, or buy the wall screen. Every household owns one
card and starts **red** (a broken card, and an unhappy home). A customer job comes from a red
household; when its card goes back, the household turns **green** at a satisfaction of 4 or 5,
**yellow** at 3, and stays **red** below that (an unhappy household can call again).

The shop's zone starts as **Lakeside Lane** (five households). Locked zones are megacorp turf.
The map is one continuous low-poly valley, a turf map in the manner of San Andreas: every
scrap of land is tinted by who holds it (your zones green, each megacorp's turf in its own
colour: CSI's is purple, its campus round the tower always theirs), and the next zone is a
steady red as contested. Households are not drawn on the map. Your influence spreads into the
contested zone as a green circle from its land nearest the shop, one ring wider for each happy
repair counted toward opening it (green or happy, whichever is further along), with a faint
ring per repair inside it. A zone opens once the zones already open hold either enough
green households or enough happy ones (yellow or green), and it is then green all over:

| Zone | Households | Opens at |
| --- | --- | --- |
| Lakeside Lane | 5 | start |
| Old Town | 6 | 2 green or 3 happy |
| Hillside | 7 | 5 green or 7 happy |

Opening a zone brings its households onto the job board, which also grows by one request. The
map's side panel counts each zone's red/yellow/green homes, the progress toward the next zone,
and what the megacorp is up to. The land itself loses its grey wash as more of the
shop's households turn happy.

**The megacorp** is the GPU maker **CSI** for now. In progression play its cards can arrive with
warranty glue over their screws: half its cards with one zone open, 75% with two and every card
with three, when the cooler screws are glued too. Exterior cleaning jobs are never glued. A
glued card says so on the board and bench page and needs the heat gun and suction pen.

### Megacorp warranty glue

Plum blobs of hard glue cover the glued screws, and the screwdriver cannot turn them until the
glue is off (`scripts/gpu_glue.gd`):

1. **Heat gun** (its stand at the right of the bench): click the GPU for focus and hold LMB.
   Its motor winds up with the recorded hot-air loop and the hot air covers the whole side of
   the part you are looking at: every blob facing you warms at once (squarely facing ones
   fastest), and about 2.5 s turns them soft and glossy, glowing hot. Blobs on the far side stay
   cold; flip the part for those.
2. **Suction pen**: hold LMB on a soft blob; it shrinks away in about 1.6 s with a slurping
   loop. Hard glue refuses ("rock hard"). Soft glue cools and hardens again after 60 s, so heat
   the side, swap tools (T) and suck the blobs off one by one.
3. With the glue gone, the screwdriver works as usual. The focus bar shows how much glue is off.

Debug builds have **Glue screws shut (megacorp)** under **Escape → Fault setup**, **Glue
suction** (a speed multiplier) and **Glue stays soft** (10-180 s) under **Escape → Repair
speeds**, and a Warranty glue row in the repair status overlay.

## Day and night

The shop clock drives the light (`scripts/day_cycle.gd`). The sun rises at 06:00 behind the
shop, crosses the south and sets at 19:30 out of the west-facing window; the moon and stars
take over after dusk. The sky, haze, clouds and the lighting on the scenery follow a table
of hour keys (`KEYS`). The workshop is lit evenly by its own lights at every hour, toned down to
the Scene light level (0.75x by default); the lighting upgrade brightens it a little.

The landscape is a static model authored in Blender, `models/outdoor-scenery.blend`, exported
to `assets/outdoor-scenery.glb` (see [outdoor scenery authoring](../models/outdoor-scenery.md)).
Near to far: the lawn yard with stepping stones, boulders, soft clump-canopy pines and round
broadleaf trees; a rustic fence and gate; a wildflower meadow and dirt path falling to a lake
with a pier and rowboats; a village on terraces up the far shore with a church; pine-forested
hills; and a snow-capped range. Colours are painted into vertex colours.
`scripts/outdoor_scenery.gd` gives each mesh its material: soft two-tone light from the sun or
moon, distance haze that keeps the valley clear and fades the range toward the sky, gently
swaying foliage, a water shader with sky reflection and sun glint, and village windows that
glow at night. A skyline of three distant ridge layers, the sun, moon, stars and puffy clouds
are drawn by view direction inside a sky dome (`shaders/sky_backdrop.gdshader`).
None of it collides or takes clicks.

## Thermal investigation loop

Seat the dirty, assembled GPU in the test board and give it about 6 seconds to
warm. Before buying the thermal camera, read the monitor's **GPU °C**, MHZ and
artifacts. After purchasing it, take the orange thermal camera and walk around to the exposed rear VRAM
packages. Hold RMB and note their surface readings and the fixed colour scale.
Front memory covered by the cooler is occluded, just as it is in the ordinary view.

Return the camera with Q, remove the GPU, disassemble and clean internal parts,
reassemble, then repeat the **same powered test**. Fan/heatsink cleaning reduces
memory heat even if PCB dust remains. An unpowered card also cools, so a cold reading
immediately after servicing is not proof of repair. Reconnect it to compare under
load. The card retains heat for a while after removal, allowing inspection during
cooldown. The test board supplies power whenever the card is seated, independently
of the monitor switch.

This is a gameplay simulation: ambient is 24 degrees C; model memory targets are 48 degrees C clean
and 94 degrees C fully dusty, approached gradually. Surface readings differ from those
internal model values. Emissivity is simplified (0.95 for packages, lower for shiny
GPU metal); real camera calibration, reflections, per-texel heat diffusion and
hardware-specific safe limits are not simulated. Bad pads and electrical faults are
not implemented. Fan sound still follows cleaning progress. The racing feed follows the model:
the core clock (and so FPS) drops from 70 degrees C, and VRAM above 80 degrees C shows memory
errors that are fully visible by 92 degrees C.

### Dried die paste

A card can arrive with dried thermal paste between the GPU die and heatsink. The
die sits under the heatsink, so the thermal camera cannot see it; its sensor reading
appears as **GPU °C** on the powered test monitor. Compare that reading with the
heatsink on the thermal camera. Dust heats both. Dried paste traps heat in the die,
so the core runs hot (throttling at 105 degrees C) while the heatsink stays *cooler*
than healthy. Model targets with clean parts are core 53 / heatsink 38 degrees C with
fresh paste, and about 80 / 33 with dried paste. VRAM heat is unaffected by paste, so
a paste fault throttles the racing feed (lower MHZ/FPS) without memory errors, while
dust near the VRAM adds artifacts.
Debug builds have **Dry paste** and **Fresh paste** under **Escape → Fault setup**.

### Repasting

Remove the heatsink (cable, fan screws, fan, cooler screws). The die is under the
heatsink, and the old compound is split between the die and the heatsink base.

The old compound is uneven, like real pumped-out paste. It is thin in the middle,
ridged toward the die edges and lumpy, with fissures and torn peaks where the
heatsink pulled it apart; the base carries the matching half. Each spot is a stack
of layers:

- **Glaze**: a hard, darker skin, thickest on the dried-out rim. It resists the
  blade until you get under an exposed edge (a gap, fissure or the die edge), then
  chips away quickly in small grey flakes.
- **Crust**: the chalky dried body, pared down steadily.
- **Gum**: a pasty, glossy base, wettest in the middle. The blade lifts some and
  ploughs the rest ahead of the stroke, so push it off the face rather than back
  and forth. Held still, it spreads outward.
- **Film**: the residue under everything.

Both surfaces need the same two stages:

1. **Spudger** or **wide scraper** (2.5× wider blade). Click the GPU or the detached heatsink to open focus. The
   view frames the exposed contact face. Hold and drag to work down the stack;
   thick ridges take several strokes. A grey film and a few gum smears stay behind.
2. **IPA wipe**: hold and rub to lift the film and dissolve leftover gum. Alcohol
   only smears glaze and crust, so scrape first. At about 95% the face clears with
   a jingle. Alternatively, click once with **Veil drops** on each scraped face.
   Watch the shimmering edge sweep away the residue. Fan shafts still need IPA.
3. **Paste syringe** (die only): hold to squeeze. The bead spreads outward from each press as you hold. You can
   drag to lay a line. Dot, line or X patterns come from how you move. The bar is
   the amount squeezed; half-full is one die dose (0.06 g in about 0.73 seconds).
4. Refit the heatsink. It presses the paste: the bond line over the die fills
   outward from where you placed paste, and excess squeezes onto the package. A
   Lego-style snap means the repaste is good (old paste gone, fresh paste pressed to
   at least 90% contact); the plain set-down thud means it is not (old paste back on,
   a bare die or a thin spread).
5. Optionally lift the heatsink again for a **lift test**. The imprint splits between
   the die and base and the status reports contact, dry patches or squeeze-out.
   Refitting presses the paste again, and the IPA wipe can remove squeeze-out.

**Feedback while working.** In focus, the equipped tool is drawn on the face under the
pointer: hovering, it floats just above; holding LMB presses it down. Each press is one
stroke. Right after pressing, the blade is still being aimed: circle the mouse near where
you pressed and it turns to point from that spot toward the pointer. Once the pointer moves
about three paste cells away, the heading locks until release, so the blade can follow a
curve but never turns around mid-stroke (moving back is ignored; release and press again
to scrape the other way). Gum is pushed along that heading. Pasty compound
beads along the blade's edge until a clump drops off, chalky crust crumbs get pushed off
ahead of it, and glaze throws grey chips. The IPA pad lies flat and turns grey as it
lifts film.

Sounds: drop a seamless loop at `assets/sounds/spudger_scrape.wav` and/or
`assets/sounds/ipa_wipe.wav` (16-bit PCM WAV). Each loops over its whole length while its
tool is on the face, louder with stroke speed and removal, fading out on release. Without
the file the tool is silent. Each has its own mixer slider (**Spudger scrape**, **IPA wipe**).
The paste syringe loops recorded toothpaste squeezes (`assets/sounds/paste_squeeze.wav`,
**Paste squeeze** slider) for as long as it is held on the die.

A single central dot of the right amount leaves the corners dry (about 92% contact).
An X of the same volume reaches them (about 95%). Too little paste leaves most of the
die dry, and a heatsink seated on a bare die with no paste is worse than the old
dried compound. Refitting over any paste state is allowed; the monitor's **GPU °C**
and the thermal camera show the result under load. Paste thickness, mounting pressure
and screw-tightening order are not modelled yet.

### Fan bearing

The 710's cheap sleeve-bearing fan can arrive dry and gummed up, so it grinds whenever it
spins on the test board (a synthesized placeholder until `assets/sounds/fan_grind.wav`
is supplied). The fix happens in focus on the detached fan:

1. **Peel the hub sticker**: click it (bare hands, spudger, IPA wipe or fan oiler). It
   peels slowly over the length of the supplied crackle recording (about 2 s).
2. **Pull the rotor**: click the hub. The rotor lifts out and rests face down beside the
   housing with its shaft up; the bearing boss and its three struts are exposed.
3. **IPA wipe** on the shaft: hold and drag along it. The wipe wraps round the thin
   shaft, so a stroke cleans every side, with the same IPA wipe loop as the paste faces;
   it clears with a jingle at about 95%.
4. **Fan oiler** (last tool-roll pocket) on the bearing: hold for drops, the first
   shortly after pressing and then one every 0.4 s, each with a dropper squirt. One or
   two drops is enough.
5. **Refit the rotor**: click it. The sticker presses back on with it. A clean, oiled
   bearing spins quietly; a skipped step leaves it grinding, and the notice says which.
   Mounting the fan then snaps if the bearing is serviced and thuds if it is still dry.

The fan cannot be mounted while its rotor is out. A fan mounted with only its sticker
peeled gets the sticker pressed back on. Debug builds have **Dry bearing** and
**Oil bearing** under **Escape → Fault setup**. Worn (wobbly) bearings, over-oiling and fan replacement are
not modelled yet, and the bearing does not affect temperatures.

### Edge connector (diagnosis only, debug for now)

The card's PCIe edge connector can be damaged in three ways. There is no repair yet, so
the job board never rolls it; in debug builds **Escape → Fault setup → Cycle edge connector damage** cycles clean →
oxidised → lifted finger → torn finger → clean. Each has its own signature:

| Damage | Test monitor | Wiggle test | Under the loupe |
| --- | --- | --- | --- |
| Oxidised fingers | `PCIe x8`, capped at 34 FPS; the picture drops out at random (`LINK LOST`, then retrains) | Rocking makes dropouts far likelier | Patchy brown-green tarnish on a dozen fingers, both faces |
| Lifted finger | `PCIe x16`, normal | Rocking past a small angle cuts the picture until the card settles | One fan-side finger (contact 17) peels up at its tip |
| Torn finger | `PCIe x4`, capped at 18 FPS, steady | No change | Contact 24 is missing: a stub, bare fibreglass and a curl of trace |

The tell is **slow but cool**: a narrow link caps the frame rate while the core stays
cool at the full 1905 MHz, unlike dried paste (hot core, falling clock) or dust
(heat and memory artifacts). A card returned with connector damage is not paid. The
rocking card tilts about its connector line on a damped spring; the monitor goes blank
and silent while the link is down.

## Pending gameplay

Customers who train models on their cards, more neighbourhood zones and nastier megacorp tricks, households whose fixed cards break again, a repair-quality part of satisfaction, edge-connector repairs (cleaning, re-gluing, bodge wires) and rolling connector faults in jobs, paste thickness/mounting pressure, directional pad scraping, comparison view, further progression (more bench slots, more expansion slots or shapes), volumetric dust (shell layers or detachable felt clumps), fan wear from overspinning and general interaction highlights are pending. Outside, there is nothing to do yet beyond the view: the door only ends the day, parcels arrive by the hatch with no modelled courier, and there is no weather, seasons or night-time event. Imported pad remnants are geometry only. Replacement pads have no gameplay yet. The racing feed simulates GPU performance; it does not measure actual rendering FPS or diagnose electrical faults.

No deployment workflow is configured. The **Windows Playtest** export preset builds a
player-mode executable; see [Player mode and playtest builds](#player-mode-and-playtest-builds).

## Where to edit

For request-to-owner navigation, see [the task router](../AGENTS.md#task-router),
[the detailed ownership map](ARCHITECTURE.md) and [behavior contracts](CONTRACTS.md).

| File | Responsibility |
| --- | --- |
| `scenes/workbench.tscn` | Main composition, asset instances, camera, lighting, environment, and controller nodes. |
| `scenes/repair_desk.tscn` | Editable desk/mat/holder/tray and prop meshes. |
| `scripts/gpu_connector.gd`, `shaders/loupe_lens.gdshader` | Edge-connector damage (oxidised, lifted, torn) drawn on the imported gold contacts, PCIe link width, dropouts and retraining, debug cycle; the loupe's lens overlay. |
| `scenes/toolbox.tscn` | Instances the rounded tool scenes; tool_roll.gd builds the canvas bag, pockets, straps and rolling geometry and places tools from its `POCKETS` table. |
| `tools/import_tool_kit.gd`, `scenes/work_tool_shapes.tscn` | Bakes the Blender tool set into native scenes, preserving labels and the thermal display UV quad; includes the working scraper/wipe meshes used in close-up. |
| `scenes/screwdriver.tscn`, `tools/import_screwdriver.gd` | Rounded screwdriver mesh scene and Blender-to-native scene bake. Source: `models/screwdriver.blend`; intermediate: `assets/screwdriver.glb`. |
| `scenes/test_monitor.tscn`, `scripts/test_monitor.gd` | Editable LCD housing, power button, sound, deterministic pseudo-3D racing display driven by core clock and capped by PCIe link width, link-lost dropouts, VRAM error artifacts and GPU core sensor/clock readout. |
| `scripts/testing_station.gd` | PCIe fixture interaction, GPU transfer, rocking the seated card (wiggle test), monitor connection, signal cable, fan animation (powered or air-blown), cleanliness-driven fan audio and dry-bearing grind. |
| `scripts/gpu_bearing.gd`, `shaders/shaft_gunk.gdshader` | Fan sleeve bearing: runtime bearing boss, struts and shaft, hub-sticker peel, rotor pull/refit, shaft gunk wipe, oil drops and the dry/serviced state. |
| `scenes/shop_interior.tscn`, `scripts/shop_interior.gd` | Imported workshop shell and props, editor-visible layout conversion and cutaway visibility; in play, the right-wall window (wall pieces, frame, glazing, hatch counter, trade slot opening) and the clickable front door. |
| `scripts/delivery_window.gd` | The delivery hatch: roller shutter, recorded opening and closing sounds, and the parcel's arrival onto the counter, carried up by the customer; the trade slot where tech parcels are ready immediately; the retro cash register (`models/cash-register.md`) on the counter's back bay. |
| `scripts/visitor.gd` | The neighbours at the hatch: choosing solo visitors or a returning parent and child, dressing them from the low-poly kit in `assets/visitor.glb` (see [visitor authoring](../models/visitor.md)), their faces (sad, happy, neutral, grumpy), the walk up the stepping stones, the speech bubble, handing a parcel over and taking a parcel back, and leaving round the side; lit by the day cycle. |
| `scripts/outdoor_scenery.gd`, `shaders/scenery.gdshader`, `shaders/water.gdshader`, `shaders/sky_backdrop.gdshader` | The alpine valley view: loads the Blender landscape (`assets/outdoor-scenery.glb`), assigns its materials and day/night lighting; sky dome with skyline, sky, sun, moon, stars and clouds. |
| `scripts/day_cycle.gd` | Time of day from the shop clock: sky and scenery lighting, the window sunbeam, room dimming at night, and the end-of-day fade to 09:00 the next morning. |
| `scripts/workbench.gd` | Startup, controller wiring, input arbitration, desk alignment, placement obstacles and jaw motion. |
| `scripts/bench_closeup.gd`, `scripts/tool_roll.gd` | Live GPU/tool-bag viewing windows, isolated mesh proxies, mouse picking, orbit/zoom and segmented fabric animation. |
| `scripts/workbench_tools.gd` | Table-driven exclusive tool locations (`TOOLS`), roll/tool animations and placement guards. |
| `scripts/gpu_cleaning.gd`, `shaders/dust_overlay.gdshader`, `shaders/dust_highlight.gdshader` | Airflow-weighted dust thickness masks, lit felt shading, Dev blower spot and air blower jet cleaning, visible low-density residue, debug highlight, air loop, motor and per-part jingles. |
| `scripts/dust_puffs.gd`, `shaders/dust_puff.gdshader` | Pooled dust cloud and flakes lifted by the blowers, one MultiMesh shared with the focus view. |
| `scripts/held_part_pose.gd` | Shared left-hand framing for carried GPU and detached assemblies. |
| `scripts/gpu_service.gd` | Cable state/deformation, screw progress, assembly handling/placement, exact refit and screwdriver audio. |
| `scripts/interaction_picker.gd` | Cached triangle picking, live-transform tracking, depth-tested screw/plug targets, cleaning rays through fan-hub decoration, surface normals and action routing. |
| `scripts/first_person.gd` | Runtime walking body, collision generation, mouse capture/look and reach. `orbit_camera.gd` supplies only legacy test poses. |
| `scripts/gpu_thermal.gd` | Dust- and paste-dependent heating/cooling (about 6 s powered warm-up), core throttle limit and boost-clock bins, VRAM error rate, surface temperature/emissivity and VRAM markings. |
| `scripts/contact_loop.gd` | Plays a supplied loop (spudger scrape, IPA wipe) while its tool is on the face; silent without the file. |
| `scripts/gpu_paste.gd`, `shaders/paste_layer.gdshader` | Per-stroke contact report (sound, blade load, pad soil, crumbs and clumps); die and heatsink-base paste layers (uneven glaze/crust/gum stack, film and fresh paste per cell, with height relief), layered scrape with glaze chipping and gum smearing, wipe/squeeze brushes, pressure spread on seating, lift imprint, contact quality and debug dry/fresh. |
| `scripts/thermal_camera.gd`, `shaders/thermal_surface.gdshader`, `scenes/thermal_camera.tscn` | Pickup instrument, separate depth-tested thermal world, display, spot readout and fixed palette. |
| `scripts/gpu_inspection.gd` | Whole-GPU inspection state and exact home-transform restoration. |
| `scripts/repair_status.gd` | Debug-only repair status rows (job and rolled faults or respray colour, dust, paste, bearing, respray, assembly, test run) for the Escape-menu overlay. |
| `scripts/repair_jobs.gd` | Job offers from techs and customers (households), customers' respray requests, fault-count odds and rolling, megacorp glue rolls, the one-card queue, delivery with box paperwork (through the hatch in play) and unboxing, per-job fault setup, shop clock and next-day rollover, bill of materials recording, customer bills at the labour rate, quotes and satisfaction (price + time, same-day tips), return checks, quality reports, tech ratings and reputation, payment, zone unlocks and techs joining. |
| `scripts/repair_quality.gd` | The quality report every returned card gets: pass/fail checks (working, on time) and whether it was a good repair. New quality checks go here. |
| `scripts/tech_reputation.gd` | The tech network and the shared tech reputation pool: tech ratings (late costs double), good repairs earning points, and a new tech every five. |
| `scripts/neighbourhood.gd` | Households, zones and their unlock thresholds, green/yellow/red from satisfaction, picking the next customer, and the megacorp's glue odds. |
| `scripts/neighbourhood_map.gd`, `scripts/map_display.gd` | The turf map shared by the N overlay and the wall screen (generated low-poly terrain, territory tints and borders, the influence circle in the contested zone; tint opacities shared through `our_alpha`/`war_alpha`); the bought wall screen beside the window. |
| `scripts/gpu_paint.gd`, `shaders/paint_layer.gdshader`, `scenes/spray_gun.tscn` | Customer resprays of the fan shroud: the spray gun's loaded colour and finish (clicked on its cup and knob), the requested paint versus the coat on the shroud, per-mesh coat masks on the dust masks' mapping, the spray jet and mist, the speckle-to-paint shader with gloss or matte roughness, the hiss, and the spray gun scene on its desk stand (model: `models/spray-gun.blend`, see [spray gun authoring](../models/spray-gun.md)). |
| `scripts/gpu_glue.gd`, `scenes/heat_gun.tscn`, `scenes/suction_pen.tscn` | Megacorp warranty glue over the screws (heat, cool-down, suction, screw guard, recorded loops) and the two native tool scenes (the heat gun on its desk stand, the suction pen in the tool roll). |
| `scripts/save_game.gd`, `scenarios/` | Saved games and scenarios: quicksave/autosave slots, versioned ConfigFile sections written and read by each owner, loading by scene reload, the object guard and the scenario list. |
| `scripts/bill_of_materials.gd` | Per-job bill of materials: catalogue (consumables now, spare parts later), quantities and costs in cents. |
| `scenes/shop_computer.tscn`, `scripts/shop_computer.gd`, `shaders/crt_screen.gdshader` | Retro shop PC (CRT, beige 486 cabinet, keyboard, ball mouse); green-phosphor portal page in a SubViewport drawn through the curved CRT shader, camera settle and in-world click routing that follows the glass curvature. |
| `scenes/job_queue_monitor.tscn`, `scripts/job_queue_monitor.gd` | Job-queue display on a floor stand behind the repair desk. |
| `scripts/screen_ui.gd` | Shared helpers for pages drawn on in-world screens. |
| `scripts/delivery_box.gd` | Procedural carton (flaps, tape, label, foam cradle) for deliveries and the sealed thermal camera box; where a parcel is (outside, on the hatch counter, carried, on the desk) and carrying/setting it down. |
| `scripts/audio_mix.gd`, `default_bus_layout.tres` | Named mixer buses (one per sound plus Master), levels, reset and saving. |
| `scripts/hud.gd` | Native UI and signals; Escape menu with collapsible diagnostic, assembly, fault, speed, lighting, map and sound subpanels and bounded scrolling. Closeup provides the tool selection view, and workbench owns switching guards. |
| `scripts/asset_contract.gd` | Map source part names to imported nodes, validate parents, capture transforms. |
| `scripts/service_rules.gd` | Pure dependency/tool checks, plus `check_surface` for paste-face and bearing reach and tool choice, and `check_opening` for the fan's sticker/rotor order. Invalid graphs fail closed with errors. |
| `assets/gpu-parts.json` | Generated part metadata and source asset SHA-256 hashes. |
| `tools/sync_assets.py` | Copies Blender GLBs and extracts part metadata using Python standard library. |
| `tests/fixtures/service-rules.json` | Checked-in expected service decisions; no generation step or external toolchain. |
| `tests/smoke.gd` | Rule parity, malformed graphs, metadata/hierarchy, picking, camera, inspection, test-board/monitor flow, randomized dust coverage, fan mask orientation/hub cleaning, mounted-fan dust reachability, per-part completion and debug shortcut checks. |
| `tests/air_blower_flow.gd` | Dust deposition and thickness, air blower from the bag, narrow jet, sweep cleaning, dust cloud, motor wind-up/coast, air-spun fan grind and coast-down. |
| `tests/service_flow.gd` | Called by smoke: tool lifecycle/busy guards, cable deformation/reset, front/rear/tray picking, pause/resume/cancel, assembly placement/refit/storage, blower aim/audio/cleaning, debug highlight timing/button, and eight screw round trips. |

Godot uses ordinary imported GLB scenes; the sidecar avoids reliance on importer-specific handling of custom extras. The asset adapter preserves part metadata and captures original parents and transforms. Rule acceptance and missing-dependency lists are checked against frozen regression cases; malformed graphs fail closed.

## Asset updates

Blender exports in `../models/` are the model sources. After changing `gpu.glb`, `repair-shop.glb` or `shop-interior.glb`, run from the repository root:

```powershell
python godot/tools/sync_assets.py
```

Python 3 needs no third-party packages. Audio, including screwdriver and completion sounds, is maintained directly in `assets/`.

Godot reimports the copies in `assets/`. The supplied fan recordings `assets/sounds/ambient_gpu.wav` and `assets/sounds/loud_gpu.wav`, plus `assets/sounds/compressed_air.wav`, `assets/sounds/clean_jingle.wav`, `assets/sounds/gpu_sounds/gpu_attach_short.wav` and `assets/button_press.ogg` live directly in Godot and are not overwritten by this sync script. Commit copied assets, generated JSON, `.import` settings and `.gd.uid` files; do not commit `.godot/` caches or `build/` captures. Do not hand-edit generated metadata or copy only one of the GPU/metadata pair. Existing asset/license notes remain in [the repository README](../README.md), [the model workflow](../models/README.md) and [the Godot asset credits](ASSET_CREDITS.md).

## Command-line checks

For focused groups of existing checks, run `python godot/tools/check.py --list`
from the repository root, then choose a suite such as `--suite paste` or
`--suite tools --capture`. Add `--import` after substantial GDScript changes.
Run `python godot/tools/check.py --suite all --import` to import once and run every distinct test flow once.
See [local tools and validation](tools/LOCAL_ENVIRONMENT.md) for verified paths,
overrides and UTF-8 test reports. The individual commands remain below.

### Reproducible job boards

Job rolls are random by default. To get the same board every time, launch with user args
after `--`:

- `--seed=N` seeds every job roll: the board, faults, brands, symptoms, notes, households,
  customers, tips and the dust each card arrives with.
- `--ladder` posts the job ladder first, then rolls as usual (seed 1041 unless `--seed` is
  given). The ladder's steps are dust (tech), dust + paste (tech), all three faults (tech),
  then all three on a customer's CSI card with its fan screws glued shut.

In play, the Escape menu's debug **Post job ladder (seeded board)** button reposts the board
the same way while the bench is empty. `--suite ladder` (`tests/job_ladder_flow.gd`) checks
that a seed reproduces its board and works through every ladder step in order.

From the repository root, point PowerShell at the downloaded executable (adjust its location if needed):

```powershell
$godotExe = 'C:\Users\user\Desktop\ayush.dev\godot\Godot_v4.7.2-stable_win64_console.exe'

# Import assets and check scripts.
& $godotExe --headless --editor --path godot --import

# Run acceptance checks using the checked-in regression fixture.
& $godotExe --headless --path godot --script res://tests/smoke.gd
& $godotExe --headless --path godot --script res://tests/first_person_flow.gd
& $godotExe --headless --path godot --script res://tests/thermal_flow.gd
& $godotExe --headless --path godot --script res://tests/scale_toolbox_flow.gd
& $godotExe --headless --path godot --script res://tests/tool_art_flow.gd
& $godotExe --headless --path godot --script res://tests/closeup_flow.gd
& $godotExe --headless --path godot --script res://tests/placement_flow.gd
& $godotExe --headless --path godot --script res://tests/tool_inspection_flow.gd
& $godotExe --headless --path godot --script res://tests/part_focus_flow.gd
& $godotExe --headless --path godot --script res://tests/staged_disassembly_flow.gd
& $godotExe --headless --path godot --script res://tests/repaste_flow.gd
& $godotExe --headless --path godot --script res://tests/fan_bearing_flow.gd
& $godotExe --headless --path godot --script res://tests/audio_mix_flow.gd
& $godotExe --headless --path godot --script res://tests/repair_status_flow.gd
& $godotExe --headless --path godot --script res://tests/repair_speed_flow.gd
& $godotExe --headless --path godot --script res://tests/tool_hotkey_flow.gd
& $godotExe --headless --path godot --script res://tests/air_blower_flow.gd
& $godotExe --headless --path godot --script res://tests/repair_jobs_flow.gd
& $godotExe --headless --path godot --script res://tests/gpu_brand_flow.gd
& $godotExe --headless --path godot --script res://tests/edge_connector_flow.gd
& $godotExe --headless --path godot --script res://tests/outside_flow.gd
& $godotExe --headless --path godot --script res://tests/neighbourhood_flow.gd
& $godotExe --headless --path godot --script res://tests/save_flow.gd
& $godotExe --headless --path godot --script res://tests/respray_flow.gd
& $godotExe --headless --path godot --script res://tests/first_customer_flow.gd

# Run the game, or open the editor.
& $godotExe --path godot
& $godotExe --editor --path godot
```

The first-person flow checks walking/collision, mouse release, proximity and pickup/return. The thermal flow checks physical camera pickup, placement, exclusivity, occlusion, internal cleaning under equal load, the dried-paste core/heatsink gap, the monitor's core readout, debug repaste and cooldown; append `-- --capture` without `--headless` for player/dirty/clean thermal PNGs. The repaste flow checks paste reach rules, tool exclusivity, scrape-then-wipe on both faces, the squeeze rate, seat spread, lift imprint and dot/X/scant/flood coverage, and prints the measured pattern contact and spread time. With `-- --capture` it writes `paste-*.png` for each stage.

Optional legacy rendered acceptance run: append `-- --capture` to the test command and omit `--headless`. It runs the same checks, writes repair/overview/front/back/service-tray, screw-hole and testing-monitor PNGs to ignored `build/`, then exits. Service tests tick hold progress explicitly for reproducibility and run real tool/cable/tray animations. The automated tests do not certify audible sound quality; check that manually.

The next gameplay milestone is paste thickness/mounting pressure, pad-residue scraping and the remaining cleaning/job controls.

The GPU uses a 0.25 scene scale (about 30 cm wide at the room's five units per
meter). Inspection, rotation, detached assemblies, tray screws and test-board
attachment preserve that physical scale. The holder is resized to fit and aligned beneath the GPU near the front of the mat. The test
desk footprint is 25% smaller, and the test board is resized independently;
the desk height and monitor size stay unchanged. `scale_toolbox_flow.gd -- --capture`
also captures the holder, held card, test station and tool bag (open and unrolling) under `build/`. `closeup_flow.gd -- --capture` adds enlarged front/rear GPU views and verifies real GUI mouse routing; headless runs exercise the same picking/controller actions directly.

Tool-roll visual reference: [Ergodyne Arsenal roll-up organizer](https://www.ergodyne.com/arsenal-5874-roll-up-tool-bag-zipper-pockets) (pockets, webbing and cinch straps). Geometry is native procedural Godot geometry; no product imagery is bundled.
