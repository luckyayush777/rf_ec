# Spray gun

`spray-gun.blend` is the editable source for the gravity-feed spray gun used for customer
resprays; its export is `godot/assets/spray-gun.glb`, instanced by
`godot/scenes/spray_gun.tscn`. It follows `references/spraygun_ref.webp`: a satin-nickel HVLP
gun with a large stainless cup tilted back on its neck (rolled lid and flat lid strap), a
knurled retaining ring and brass air cap with horns, a long curved trigger hung from side arms,
a slanted grip with an index-finger spur and ridges down the back, the fluid-needle and fan
knobs at the rear, a side knob, and an air fitting with a ribbed hose barb under the grip. A
paint band round the cup is tinted in Godot with the paint the gun is loaded with.

It is authored in the tool scene's units (the desk stand shows it at 0.45 scale; there,
1 unit = 0.2 m), nozzle along +X, up +Z, the readable side facing Blender -Y (glTF +Z). Each
part's origin is at its own centre. Everything exported sits under the `SprayGun` empty; the
preview floor, lights and camera stay in the source.

## Edit and export

Open `models/spray-gun.blend`, edit and save it, then from the repository root:

```powershell
$blenderExe = 'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe'
$godotExe = 'C:\Users\user\Desktop\ayush.dev\godot\Godot_v4.7.2-stable_win64_console.exe'
& $blenderExe --background models/spray-gun.blend --python scripts/blender/export_spray_gun.py
& $godotExe --headless --path godot --editor --import --quit
python godot/tools/check.py --suite respray --capture
```

The export writes straight into Godot (like the tool kit); `sync_assets.py` does not copy it.
`scripts/blender/build_spray_gun.py` generated the first version and renders
`artifacts/spray-gun-preview.png`. It refuses to overwrite the saved source unless
`-- --force` is passed, which discards manual edits.

## In Godot

Keep these object names; `scripts/gpu_paint.gd` finds them by name:

- `Cup`, `CupLid`, `CupStrap`, `PaintBand`: a click loads the next colour. `PaintBand` takes the
  loaded paint as its material.
- `FinishKnob` (the upper rear knob): a click swaps matte and gloss. It turns a quarter turn
  about its thinnest extent, through the middle of its bounds, so keep it a round knob whose
  axis is its thinnest dimension.
- `CupNeck` (the cup rocks about its top when it loads a colour) and `StrapBolt` (rocks with the
  cup).

Both controls glow in Godot (`press_highlight.gdshader`, plus a ring round the knob) while the gun
is aimed at out of hand; the glow is a runtime overlay, so the model needs no highlight geometry.

`scenes/spray_gun.tscn` adds the `ColourLabel` on the band (tilted with the cup) and the
`FinishLabel` on the grip; move them if the cup or grip moves. The desk stand stands the gun on
its lowest point (the hose barb, `workbench_tools.STAND_NODES`), and `respray_flow.gd` checks
that it rests on the plinth with the cup on top.
