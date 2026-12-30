extends Node3D
## Small client-only bridge for presentation. Settings never enter a room or config hash.
const Audio = preload("res://presentation/ride_audio.gd")
const Effects = preload("res://presentation/forest_fx.gd")
const SETTINGS := "user://presentation.cfg"
var audio: Audio
var fx: Effects
var panel: PanelContainer
var toggle: Button
var mute_button: CheckButton
var weather_picker: OptionButton
var auto_weather := false
var weather_elapsed := 0.0
var ride_level := 0.8
var environment_level := 0.7
var muted := false
var weather := 0
var motion := true
var persist := true

func setup(trail: Node3D, forest: bool, read_preferences := true) -> void:
	persist = read_preferences
	if read_preferences:
		_load_settings()
	audio = Audio.new()
	audio.name = "RideAudio"
	add_child(audio)
	audio.setup(forest)
	if forest:
		fx = Effects.new()
		fx.name = "ForestEffects"
		add_child(fx)
		fx.setup(trail)
	_build_panel(forest)
	_apply()

func update_presentation(frame: Dictionary, riding: bool, focus: Vector3, dt: float) -> void:
	if auto_weather and fx != null and riding and not frame.get("done",false):
		weather_elapsed += dt
		if weather_elapsed >= 75.0:
			weather_elapsed = 0.0
			weather = (weather+1)%Effects.WEATHER_NAMES.size()
			_apply()
	audio.update_mix(frame,riding,focus,dt)
	if fx != null:
		fx.update_fx(frame,riding and audio.stale<0.45,focus,dt)

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		ride_level = clampf(float(cfg.get_value("audio","ride",0.8)),0.0,1.0)
		environment_level = clampf(float(cfg.get_value("audio","environment",0.7)),0.0,1.0)
		muted = bool(cfg.get_value("audio","mute",false))
		weather = clampi(int(cfg.get_value("effects","weather",0)),0,4)
		auto_weather = bool(cfg.get_value("effects","auto_weather",false))
		motion = bool(cfg.get_value("effects","motion",true))

func _save_settings() -> void:
	if not persist:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("audio","ride",ride_level)
	cfg.set_value("audio","environment",environment_level)
	cfg.set_value("audio","mute",muted)
	cfg.set_value("effects","weather",weather)
	cfg.set_value("effects","auto_weather",auto_weather)
	cfg.set_value("effects","motion",motion)
	if cfg.save(SETTINGS) != OK:
		push_warning("BigBike could not save local presentation settings")

func _apply() -> void:
	audio.set_levels(ride_level,environment_level,muted)
	audio.weather = weather
	if fx != null and (fx.weather != weather or fx.motion != motion):
		fx.apply_weather(weather,motion)
	if weather_picker != null:
		weather_picker.select(Effects.WEATHER_NAMES.size() if auto_weather else weather)
	if toggle != null:
		toggle.text = "F6 音画设置 · "+("静音" if muted else "声音开")
	if mute_button != null:
		mute_button.set_pressed_no_signal(muted)

func _changed() -> void:
	_apply()
	_save_settings()

func _build_panel(forest: bool) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 12
	add_child(layer)
	var root := Control.new()
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toggle = Button.new()
	root.add_child(toggle)
	toggle.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	toggle.offset_left = -208
	toggle.offset_top = -43
	toggle.offset_right = -12
	toggle.offset_bottom = -10
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.pressed.connect(_toggle_panel)
	panel = PanelContainer.new()
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.offset_left = -324
	panel.offset_right = -12
	panel.offset_bottom = -50
	panel.offset_top = -315 if forest else -220
	var style := StyleBoxFlat.new()
	style.bg_color = Color("10252ef5")
	style.border_color = Color("65858b")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 15
	style.content_margin_right = 15
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel",style)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation",9)
	panel.add_child(list)
	var title := Label.new()
	title.text = "声音与环境"
	title.add_theme_font_size_override("font_size",21)
	list.add_child(title)
	mute_button = CheckButton.new()
	mute_button.text = "静音 (M)"
	mute_button.button_pressed = muted
	mute_button.focus_mode = Control.FOCUS_NONE
	mute_button.toggled.connect(func(v: bool): muted=v; _changed())
	list.add_child(mute_button)
	_slider(list,"骑行音效",ride_level, func(v: float): ride_level=v; _changed())
	_slider(list,"环境音量",environment_level, func(v: float): environment_level=v; _changed())
	if forest:
		var row := HBoxContainer.new()
		list.add_child(row)
		var label := Label.new()
		label.text = "天气"
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var options := OptionButton.new()
		weather_picker = options
		for label_text in Effects.WEATHER_NAMES:
			options.add_item(label_text)
		options.add_item("自动变化")
		options.select(Effects.WEATHER_NAMES.size() if auto_weather else weather)
		options.focus_mode = Control.FOCUS_NONE
		options.item_selected.connect(_weather_selected)
		row.add_child(options)
		var effect := CheckButton.new()
		effect.text = "动态环境效果"
		effect.focus_mode = Control.FOCUS_NONE
		effect.button_pressed = motion
		effect.toggled.connect(func(v: bool): motion=v; _changed())
		list.add_child(effect)
		var hint := Label.new()
		hint.text = "天气仅改变本机音画，不影响抓地。"
		hint.add_theme_font_size_override("font_size",13)
		hint.modulate = Color("b7cdd0")
		list.add_child(hint)
	panel.hide()

func _weather_selected(v: int) -> void:
	auto_weather = v == Effects.WEATHER_NAMES.size()
	weather_elapsed = 0.0
	if not auto_weather:
		weather = v
	_changed()

func _slider(list: VBoxContainer, title: String, value: float, change: Callable) -> void:
	var row := HBoxContainer.new()
	list.add_child(row)
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 88.0
	row.add_child(label)
	var slider := HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = value
	slider.focus_mode = Control.FOCUS_NONE
	row.add_child(slider)
	var percent := Label.new()
	percent.text = "%d%%" % roundi(value*100)
	percent.custom_minimum_size.x = 42
	row.add_child(percent)
	slider.value_changed.connect(func(v: float): percent.text="%d%%" % roundi(v*100); change.call(v))

func _toggle_panel() -> void:
	panel.visible = not panel.visible

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F6:
			_toggle_panel()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_M:
			muted = not muted
			_changed()
			get_viewport().set_input_as_handled()
