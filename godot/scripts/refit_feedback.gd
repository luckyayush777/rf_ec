extends Node
## Feedback as a detached assembly goes back on the card: a Lego-style snap when the work that
## part needs is done, the plain set-down thud when it is not. "Done" is read from the part's
## live state, never from the job's fault list, so a part that was never broken passes and a
## part opened and left unfinished (old paste back on, a dry bearing) does not. Dust does not
## count yet: the blower can still clean an assembled card.
## - Heatsink: seated paste that is not the old dried compound, with contact at the debug
##   status overlay's good-repaste bar (`repair_status.GOOD_CONTACT`).
## - Fan: the bearing no longer dry (clean shaft, oil, rotor back in).
## The debug reassembly seats parts silently.
signal judged(id: String, good: bool)

const AudioMix = preload("res://scripts/audio_mix.gd")
const RepairStatus = preload("res://scripts/repair_status.gd")
const SNAP_SOUND = preload("res://assets/sounds/part_snap.wav")
const SNAP_GAIN_DB := -4.0

var bench: Node3D
var snap_audio: AudioStreamPlayer
var muted := false
## The last verdict for each assembly id, for the debug status and tests.
var verdicts: Dictionary = {}

func configure(world: Node3D) -> void:
	bench = world
	snap_audio = AudioStreamPlayer.new()
	snap_audio.name = "PartSnapSound"
	snap_audio.stream = SNAP_SOUND
	snap_audio.volume_db = SNAP_GAIN_DB
	snap_audio.bus = AudioMix.PART_SNAP
	add_child(snap_audio)
	bench.service.assembly_seated.connect(seated)

func seated(id: String) -> void:
	if bench.service.debug_seating: return
	# Judged after this signal's other handlers: the paste spreads and is scored in its own.
	judge.call_deferred(id)

func judge(id: String) -> void:
	var good := part_done(id)
	verdicts[id] = good
	if good: play_snap()
	else: bench.inspection.play_set_down()
	judged.emit(id, good)

func part_done(id: String) -> bool:
	match id:
		"cooler-assembly":
			var paste: Node = bench.paste
			return paste.seated and not paste.dried and paste.quality >= RepairStatus.GOOD_CONTACT
		"fan-assembly":
			return not bench.bearing.dry and bench.bearing.opened.is_empty()
	return true

func play_snap() -> void:
	if muted: return
	snap_audio.pitch_scale = randf_range(0.97, 1.03)
	snap_audio.play()

func set_muted(value: bool) -> void:
	muted = value
	if muted: snap_audio.stop()

## A one-shot still playing at exit would outlive the scene.
func _exit_tree() -> void:
	if snap_audio != null: snap_audio.stop()
