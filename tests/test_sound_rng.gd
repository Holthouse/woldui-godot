extends "res://addons/woldui/tests/wold_test_base.gd"
## Playing a UI sound must not touch the global random stream, and the pitch
## jitter stays inside the bank's range.


func _run() -> void:
	var ui := WoldUIRuntime.instance()
	check(ui != null and ui.sound_enabled, "premise: the runtime is up with sound on")
	ui.sound_volume_db = 0.0
	seed(11)
	var expected := [randi(), randi(), randi()]
	seed(11)
	for i in 12:
		ui.play("click")
	var drawn := [randi(), randi(), randi()]
	check(ui.last_sound == "click", "premise: the sounds played")
	check(drawn == expected, "twelve sounds leave the global random stream where it was")
	var jitter := WoldSounds.builtin().pitch_jitter
	var spread := 0.0
	var lo := 10.0
	var hi := 0.0
	for i in 40:
		ui.play("click")
		var voice: AudioStreamPlayer = ui._voices[(ui._next_voice + ui._voices.size() - 1) % ui._voices.size()]
		lo = minf(lo, voice.pitch_scale)
		hi = maxf(hi, voice.pitch_scale)
	spread = hi - lo
	check(lo >= 1.0 - jitter - 0.0001 and hi <= 1.0 + jitter + 0.0001, "the pitch stays within the jitter (%.3f to %.3f)" % [lo, hi])
	check(spread > 0.0, "and still varies from sound to sound")
	finish(5)
