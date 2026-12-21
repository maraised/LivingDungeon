class_name NhSfx
extends Node
## Small sound effects player for Living Dungeon.
## Sounds are short Ogg Vorbis recordings in res://assets/audio (real recorded
## foley and voices, no generated tones; see CREDITS.md for the CC0 sources):
##   step    footsteps, 10 variations          Kenney "RPG Audio" (CC0)
##   pickup  handling an item, 3 variations    Kenney "RPG Audio" (CC0)
##   coin    coins, 2 variations (gold)        Kenney "RPG Audio" (CC0)
##   hit     weapon hit, 3 variations          Kenney "RPG Audio" (CC0)
##   hurt    the hero is hurt, 3 variations    rubberduck "80 CC0 creature SFX" (CC0)
##   door    door opens / closes / creak (5)   Kenney "RPG Audio" (CC0)
##   death   the hero dies, 3 variations       rubberduck "80 CC0 creature SFX", Kenney (CC0)
## nh_main.gd triggers them from the NetHack state and message line. One
## variation of a sound is picked at random. A missing file is skipped silently
## (the game never depends on a sound). The on/off choice of the main menu is
## kept in user://settings.cfg.

const DIR := "res://assets/audio/"
const SOUNDS := {
	"step": ["step_0.ogg", "step_1.ogg", "step_2.ogg", "step_3.ogg", "step_4.ogg",
		"step_5.ogg", "step_6.ogg", "step_7.ogg", "step_8.ogg", "step_9.ogg"],
	"pickup": ["pickup_0.ogg", "pickup_1.ogg", "pickup_2.ogg"],
	"coin": ["coin_0.ogg", "coin_1.ogg"],
	"hit": ["hit_0.ogg", "hit_1.ogg", "hit_2.ogg"],
	"hurt": ["hurt_0.ogg", "hurt_1.ogg", "hurt_2.ogg"],
	"door": ["door_0.ogg", "door_1.ogg", "door_2.ogg", "door_3.ogg", "door_4.ogg"],
	"death": ["death_0.ogg", "death_1.ogg", "death_2.ogg"],
}
const PLAYERS := 8
const SETTINGS := "user://settings.cfg"

var enabled := true
var _streams: Dictionary = {}        # sound name -> Array of AudioStream
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last_variant: Dictionary = {}   # sound name -> last variation picked


func _ready() -> void:
	for s in SOUNDS.keys():
		var list: Array = []
		for f in SOUNDS[s]:
			var path: String = DIR + str(f)
			if ResourceLoader.exists(path):
				var st = load(path)
				if st != null:
					list.append(st)
		if not list.is_empty():
			_streams[str(s)] = list
	for i in PLAYERS:
		var p := AudioStreamPlayer.new()
		p.name = "Voice%d" % i
		add_child(p)
		_players.append(p)
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		enabled = bool(cfg.get_value("audio", "enabled", true))


## True when at least one recording for `sound` was loaded.
func has_sound(sound: String) -> bool:
	return _streams.has(sound)


## Number of loaded variations of `sound` (0 when missing).
func variant_count(sound: String) -> int:
	return (_streams[sound] as Array).size() if _streams.has(sound) else 0


## Play `sound` on the next free voice. `volume_db` in dB, `pitch` 1.0 = normal.
## Does nothing when sound is off or the recording is missing.
func play(sound: String, volume_db := -4.0, pitch := 1.0) -> void:
	if not enabled or _players.is_empty():
		return
	if not _streams.has(sound):
		return
	var list: Array = _streams[sound]
	var idx: int = randi() % list.size()
	if list.size() > 1 and idx == int(_last_variant.get(sound, -1)):
		idx = (idx + 1) % list.size()      # never the same variation twice in a row
	_last_variant[sound] = idx
	var p: AudioStreamPlayer = _players[_next % _players.size()]
	_next += 1
	p.stream = list[idx]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


## Remember the on/off choice.
func save_setting() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("audio", "enabled", enabled)
	cfg.save(SETTINGS)
