extends RefCounted
## The player's game, or the developer's tools over it. Player mode is what a playtest build ships:
## a real wallet, and no debug menu sections, dev blower, scenarios or FPS readout. The tuning set
## in those sections (repair speeds, light, map turf) is saved into the project's `tuning/` and
## applies in both modes. Release exports, exports with the `player` feature (the playtest preset) and
## `-- --player` are always player mode; in a debug build the Escape menu's Saves section switches
## modes and the choice is remembered between runs. Scripted runs (the check suites) ignore that
## remembered choice, so they keep the developer tools unless a test sets `player_mode` itself.

const SETTINGS := "user://bench_debug.cfg"
## Resolved on first use and kept across scene reloads; a test may set it before adding the scene.
static var player_mode: Variant = null

static func dev() -> bool:
	return not player()

static func player() -> bool:
	if player_mode == null: player_mode = resolve()
	return player_mode

static func resolve() -> bool:
	if not OS.is_debug_build() or OS.has_feature("player") or "--player" in OS.get_cmdline_user_args(): return true
	if Engine.is_editor_hint() or Engine.get_main_loop().get_script() != null: return false
	var settings := ConfigFile.new()
	return settings.load(SETTINGS) == OK and settings.get_value("mode", "player", false)

## Debug builds only: remembers the mode for later runs. The caller reloads the scene to apply it.
static func remember(value: bool) -> void:
	if not OS.is_debug_build(): return
	player_mode = value
	var settings := ConfigFile.new()
	settings.load(SETTINGS)
	settings.set_value("mode", "player", value)
	settings.save(SETTINGS)
