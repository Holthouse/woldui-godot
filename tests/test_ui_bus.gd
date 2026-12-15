extends "res://addons/woldui/tests/wold_test_base.gd"
## The WoldUI bus (mute, volume, layout swaps), the tick on key steps, and on
## Godot 4.8 the theme sounds: what gets filled, what must stay empty so nothing
## plays twice, and that they come out on the bus.

var ui: WoldUIRuntime
var stage: Control
var new_engine := WoldUIRuntime.has_theme_sounds()


func _run() -> void:
	ui = WoldUIRuntime.instance()
	get_root().size = Vector2i(800, 600)
	stage = Control.new()
	stage.size = Vector2(800, 600)
	get_root().add_child(stage)
	await process_frame
	_bus()
	await _layout_swap()
	await _stepper_ticks()
	if new_engine:
		_filled()
		_buttons_stay_empty()
		_switches()
		await _engine_plays_on_bus()
	else:
		await _old_slider_tick()
	finish(27 if new_engine else 15)


func _bus_index() -> int:
	return AudioServer.get_bus_index(WoldUIRuntime.BUS)


func _bus() -> void:
	check(_bus_index() >= 0, "the runtime makes a WoldUI bus")
	check(AudioServer.get_bus_send(_bus_index()) == &"Master", "which sends into woldui/sound_bus (Master here)")
	check(ui._voices.all(func(v): return v.bus == WoldUIRuntime.BUS), "WoldUI's own voices play on it")
	ui.sound_enabled = false
	check(AudioServer.is_bus_mute(_bus_index()), "sound off mutes the bus, so engine sounds go quiet too")
	ui.sound_enabled = true
	check(not AudioServer.is_bus_mute(_bus_index()), "and on unmutes it")
	ui.sound_volume_db = -9.0
	check(is_equal_approx(AudioServer.get_bus_volume_db(_bus_index()), -9.0), "sound_volume_db is the bus volume")
	ui.play("click")
	var voice: AudioStreamPlayer = ui._voices[(ui._next_voice + ui._voices.size() - 1) % ui._voices.size()]
	check(is_equal_approx(voice.volume_db, WoldSounds.builtin().volume_db), "so a voice only carries the set's volume, not the game's twice")
	ui.sound_volume_db = 0.0


func _layout_swap() -> void:
	AudioServer.set_bus_layout(AudioBusLayout.new())
	await process_frame
	check(_bus_index() >= 0, "loading another bus layout gets the WoldUI bus back")
	var named := 0
	for i in AudioServer.bus_count:
		if AudioServer.get_bus_name(i) == String(WoldUIRuntime.BUS):
			named += 1
	check(named == 1, "just one of it (%d)" % named)
	# adding the bus fires bus_layout_changed again, before it has its name
	check(AudioServer.bus_count == 2, "and no stray buses next to Master (%d)" % AudioServer.bus_count)


func _press(action: StringName) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	get_root().push_input(e)
	await process_frame


func _stepper_ticks() -> void:
	var s: WoldStepper = load("res://addons/woldui/components/wold_stepper/wold_stepper.tscn").instantiate()
	s.options = PackedStringArray()
	s.max_value = 3
	s.value = 0
	stage.add_child(s)
	await process_frame
	s.grab_focus()
	ui.last_sound = ""
	await _press(&"ui_right")
	check(s.value == 1.0 and ui.last_sound == "tick", "a key step on a stepper ticks (%s, value %s)" % [ui.last_sound, s.value])
	s.value = 3
	ui.last_sound = ""
	await _press(&"ui_right")
	check(ui.last_sound == "error", "pushing past the end knocks instead (%s)" % ui.last_sound)
	check(WoldSounds.builtin().tick != null and WoldSounds.builtin().type != null, "tick and type have built-ins")
	s.queue_free()


# 4.7 has no theme sounds; WoldFeedback ticks the slider itself
func _old_slider_tick() -> void:
	var fb := WoldFeedback.new()
	stage.add_child(fb)
	var sl := HSlider.new()
	sl.max_value = 10
	sl.size = Vector2(200, 20)
	stage.add_child(sl)
	await process_frame
	sl.grab_focus()
	ui.input_mode = WoldUIRuntime.InputMode.KEYBOARD
	ui.last_sound = ""
	sl.value = 4
	check(ui.last_sound == "tick", "a keyboard step on a slider ticks (%s)" % ui.last_sound)
	ui.input_mode = WoldUIRuntime.InputMode.MOUSE
	ui.last_sound = ""
	sl.value = 5
	check(ui.last_sound == "", "a mouse change doesn't (%s)" % ui.last_sound)
	fb.queue_free()
	sl.queue_free()


func _theme() -> Theme:
	return ThemeDB.get_project_theme() if ThemeDB.get_project_theme() else ThemeDB.get_default_theme()


func _filled() -> void:
	var th := _theme()
	var tick: Variant = th.call(&"get_sound", "value_changed_sound", "Slider")
	check(tick is AudioStreamRandomizer and tick.resource_name == "tick", "slider steps get the tick slot (%s)" % tick)
	var inner: Variant = tick.get_stream(0) if tick is AudioStreamRandomizer else null
	check(inner is AudioStreamSynchronized and inner.get_sync_stream(0) == WoldSounds.builtin().tick, "wrapping the built-in tick")
	check(is_equal_approx(inner.get_sync_stream_volume(0), WoldSounds.builtin().volume_db) if inner else false, "at the set's volume")
	check(is_equal_approx(tick.random_pitch, 1.0 + WoldSounds.builtin().pitch_jitter), "with the set's pitch jitter")
	var missing := []
	for item in WoldUIRuntime.THEME_SOUNDS:
		if not th.call(&"has_sound", item[0], item[1]):
			missing.append("%s.%s" % [item[1], item[0]])
	check(missing.is_empty(), "every listed item is filled (%s)" % [missing])
	check(String(ProjectSettings.get_setting("audio/buses/gui_theme_bus")) == String(WoldUIRuntime.BUS), "the engine's gui bus is pointed at WoldUI")


# WoldFeedback plays the buttons; a theme sound on them would double every click
func _buttons_stay_empty() -> void:
	var doubled := []
	for b: BaseButton in [Button.new(), CheckBox.new(), CheckButton.new(), OptionButton.new(), MenuButton.new(), LinkButton.new(), TextureButton.new()]:
		stage.add_child(b)
		for item in ["hover_sound", "pressed_sound", "pressed_disabled_sound", "focus_sound"]:
			if b.call(&"has_theme_sound", item, ""):
				doubled.append("%s.%s" % [b.get_class(), item])
		b.free()
	check(doubled.is_empty(), "no button type gets a theme sound (%s)" % [doubled])


func _switches() -> void:
	var th := _theme()
	var saved := ui.tokens
	var t: WoldTokens = saved.duplicate()
	ui.tokens = t
	ui.apply_theme_sounds()
	check(not th.call(&"has_sound", "text_changed_sound", "LineEdit"), "typing is quiet by default")
	t.typing_sound = true
	ui.apply_theme_sounds()
	check(th.call(&"get_sound", "text_changed_sound", "LineEdit").resource_name == "type", "typing_sound fills keystrokes with the type slot")
	t.hover_sound = false
	ui.apply_theme_sounds()
	check(not th.call(&"has_sound", "item_hovered_sound", "PopupMenu") and th.call(&"has_sound", "item_activated_sound", "PopupMenu"), "hover_sound off empties only the hover items")
	t.feedback_sounds = false
	ui.apply_theme_sounds()
	var left := 0
	for item in WoldUIRuntime.THEME_SOUNDS + WoldUIRuntime.TYPING_SOUNDS:
		if th.call(&"has_sound", item[0], item[1]):
			left += 1
	check(left == 0, "feedback_sounds off empties all of them (%d left)" % left)
	ui.tokens = saved
	ui.apply_theme_sounds()
	check(th.call(&"has_sound", "value_changed_sound", "Slider"), "back on with the game's tokens")


func _players() -> Array:
	return get_root().get_children(true).filter(func(n): return n is AudioStreamPlayer)


func _engine_plays_on_bus() -> void:
	var sl := HSlider.new()
	sl.max_value = 10
	sl.size = Vector2(200, 20)
	stage.add_child(sl)
	await process_frame
	sl.grab_focus()
	var before := _players().size()
	var e := InputEventKey.new()
	e.keycode = KEY_RIGHT
	e.physical_keycode = KEY_RIGHT
	e.pressed = true
	get_root().push_input(e)
	await process_frame
	var fresh := _players().slice(before)
	check(sl.value == 1.0 and fresh.size() == 1, "a key step on a plain slider plays one engine sound (%d)" % fresh.size())
	check(not fresh.is_empty() and fresh[0].bus == WoldUIRuntime.BUS, "on the WoldUI bus")
	sl.queue_free()
