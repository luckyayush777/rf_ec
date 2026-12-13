# Visitor authoring

`models/visitor.blend` is the kit the neighbourhood's customers are made from: everyone who
walks a card up to the delivery hatch or comes back to collect one. Godot loads its export,
`godot/assets/visitor.glb`, in `godot/scripts/visitor.gd`. Solo customers use `roll_person`.
The first customer and selected households keep a parent and child across jobs.

## Contents

| Object | What it is |
| --- | --- |
| `VisitorRig` | The armature. Deform bones: `root`, `hips`, `spine`, `chest`, `neck`, `head`, `shoulder`/`upper_arm`/`forearm`/`hand` and `thigh`/`shin`/`foot` (`.L`/`.R`), and `carry`, whose head is the bottom centre of whatever they carry. Helpers that are not exported: `foot_ik`, `knee_pole`, `hand_ik` (children of `carry`) and `elbow_pole`, driving IK on the shins and forearms and a copy-rotation on the feet. |
| `Head` | Head, ears, nose, eyes and neck. Always shown. |
| `Body_M`, `Body_F` | The two builds on the same bones: broad shoulders, or a narrower waist, wider hips and slimmer arms. One is shown. |
| `Hair_short`, `Hair_buzz`, `Hair_bald`, `Hair_long`, `Hair_bob`, `Hair_ponytail`, `Hair_bun`, `Hair_curly`, `Hair_spiky` | Hairdos; one is shown. Long hair and the ponytail follow the chest below the neck. |
| `Beard`, `Lashes` | Chin, jaw, sideburns and moustache for some men; lashes for women. |
| `Face_sad`, `Face_happy`, `Face_neutral`, `Face_grumpy` | Brows, mouth and blush on the happy face. One is shown. |
| `SchoolKit` | Child's hoodie, shoulder straps and backpack. The child uses a second instance with a larger head relative to the body. |

Each character has roughly 2,100 to 3,200 flat-shaded faces. Most geometry follows a single
bone. The mouth blends between its centre and corners. Godot recolours `Skin`, `Hair`, `Shirt`,
`Pants` and `Shoes` per person (`visitor.PALETTE`, `HAIR_COLOURS`) and shades `Lid` a touch
darker than the skin; the others keep their colours.

Keep the upright `eye.L/R`, `brow.L/R`, `lip.L/R` and `smile` controls under the head.
After sampling each action, `perform` uses local Y for blinks and lip movement, rotates
the brows and layers gaze and speaking nods over the head pose.

## Actions

| Action | Frames (24 fps) | Godot use |
| --- | --- | --- |
| `walk_carry`, `idle_carry` | 0-24, 0-48, loop | Sad, with the parcel in both hands, shoulders dropped and rolled forward, head hung; at the ledge they look in through the window. A grumpy collector also leaves this way. |
| `hand_over` | 0-60 | Lean in, set what they carry on the outer ledge, push it, let go at frame 30, sigh. |
| `walk_empty`, `idle` | 0-24, 0-48, loop | Sad and empty-handed: leaving after a drop-off. |
| `walk_upright`, `idle_upright` | 0-24, 0-48, loop | Upright and hopeful, bigger arm swing: coming to collect. |
| `walk_carry_upright`, `idle_carry_upright` | 0-24, 0-48, loop | Upright, carrying: their card on the way out. |
| `take_back` | 0-48 | Lean in, close the hands on the parcel on the ledge at frame 20, lift it and straighten up. |
| `child_walk` | 0-24, loop | Short, quick steps driven by distance travelled, including on turns. |
| `wave` | 0-48 | Child greeting the player on a happy collection. |

Walk cycles are in place; Godot moves the visitor along the stepping stones at `WALK_SPEED`
(0.95 m/s). These numbers are shared with `visitor.gd`: `WALK_SPEED`, the release and grab
frames and action lengths (`RELEASE_TIME`, `HAND_OVER_TIME`, `GRAB_TIME`, `TAKE_BACK_TIME`), and
the ledge 0.52 m ahead of and 0.88 m above the visitor's feet (`STAND`, `GROUND_Y`). Change them
together.

## Coordinates

Metres, Blender Z up. The visitor faces -Y (Godot +Z) and their left is +X. Godot scales the
model by 5 into world units (1 unit = 0.2 m).

## Edit and export

Edit the saved file directly in Blender (shapes, colours, keys), then export and sync:

```powershell
$blenderExe = 'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe'
& $blenderExe --background models/visitor.blend --python scripts/blender/export_visitor.py
python godot/tools/sync_assets.py
python godot/tools/check.py --suite outside --import --capture
```

The export writes every mesh of the kit skinned to the one rig and samples every action,
baking the IK and copy-rotation constraints into plain bone keys; only deform bones are
written. `godot/assets/visitor.glb.import` keeps constant tracks
(`remove_immutable_tracks=false`) so switching animations never leaves a bone in the previous
pose. A new mesh needs a name `visitor.gd` knows (`BODIES`, `STYLES`, `MOODS`, `Beard`,
`Lashes`); a new material a name in `PALETTE` if it should change per person.

`scripts/blender/build_visitor.py` regenerates the whole file: kit, rig, IK (it solves each pole
angle) and actions. It refuses to overwrite the existing file unless you pass `-- --force`,
which discards manual edits:

```powershell
& $blenderExe --background --factory-startup --python scripts/blender/build_visitor.py -- --force
```
