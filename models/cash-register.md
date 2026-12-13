# Cash register

`cash-register.blend` is the editable source for the retro till on the hatch counter;
`cash-register.glb` is its export. It is a static prop: a walnut cash drawer on brass bun
feet, a brass body with a sloped bed of round cream keys (a red no-sale key and a tall total
bar), a pop-up amount display readable from both sides, an arched crest with a BENCH sign and
a crank on the right side.

It is authored in Godot world units (1 unit = 0.2 m), origin at the bottom centre, keys facing
Blender -Y (glTF +Z). Everything exported sits under the `CashRegister` empty; the preview
floor, lights and camera stay in the source. The mesh stays static. Godot registers it
with the interaction picker in `delivery_window.gd` and opens the interactive drawer or
card reader in `register.gd`. Denominations live in `repair_jobs.gd`.

## Edit and export

Open `models/cash-register.blend`, edit and save it, then from the repository root:

```powershell
$blenderExe = 'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe'
& $blenderExe --background models/cash-register.blend --python scripts/blender/export_cash_register.py
python godot/tools/sync_assets.py
```

`scripts/blender/build_cash_register.py` generated the first version (and renders
`artifacts/cash-register-preview.png`). It refuses to overwrite the saved source unless
`-- --force` is passed, which discards manual edits.

## In Godot

`scripts/delivery_window.gd` (`build_register`) instances `godot/assets/cash-register.glb` on
the back bay of the hatch counter at `REGISTER_SPOT`, turned so the keys face the room and the
display shows through the window. It has no collision and is never picked.
