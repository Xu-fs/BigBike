extends Node3D
## Small client-only bridge for presentation. Settings never enter a room or config hash.
const Audio = preload("res://presentation/ride_audio.gd")
const Effects = preload("res://presentation/forest_fx.gd")
var settings_path := preload("res://ride/profile_path.gd").file("presentation.cfg")
var audio: Audio
var fx: Effects
var panel: PanelContainer
var toggle: Button
var desktop := preload("res://presentation/desktop_options.gd").new()
var main_settings := VBoxContainer.new()
var mute_button: CheckButton
var weather_picker: OptionButton
var auto_weather := false
var weather_elapsed := 0.0
var ride_level := 0.8
var environment_level := 0.7
var muted := false
var weather := 0
var motion := true
var shake := false
const TIERS := ["流畅","均衡","精细"]
var quality := 1
var quality_picker: OptionButton
var current_quality := -1
var vegetation: Node
var sunlight: DirectionalLight3D
var shake_button: CheckButton
signal shake_changed(enabled: bool)
var persist := true

func setup(trail: Node3D, forest: bool, read_preferences := true) -> void:
	persist = read_preferences and not settings_path.is_empty()
	if persist:
		_load_settings()
	for child in trail.get_children():
		if child is DirectionalLight3D:
			sunlight = child
	if forest:
		vegetation = trail.land.get_node("Vegetation")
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
	if cfg.load(settings_path) == OK:
		ride_level = clampf(float(cfg.get_value("audio","ride",0.8)),0.0,1.0)
		environment_level = clampf(float(cfg.get_value("audio","environment",0.7)),0.0,1.0)
		muted = bool(cfg.get_value("audio","mute",false))
		weather = clampi(int(cfg.get_value("effects","weather",0)),0,4)
		auto_weather = bool(cfg.get_value("effects","auto_weather",false))
		quality = clampi(int(cfg.get_value("display","quality",1)),0,2)
		shake = bool(cfg.get_value("camera","shake",false))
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
	cfg.set_value("display","quality",quality)
	cfg.set_value("camera","shake",shake)
	if cfg.save(settings_path) != OK:
		push_warning("BigBike could not save local presentation settings")

func _apply_quality() -> void:
	if current_quality == quality:
		return
	current_quality = quality
	var view := get_viewport()
	view.msaa_3d = [Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][quality]
	if sunlight:
		sunlight.directional_shadow_max_distance = [38.0,70.0,105.0][quality] if vegetation else 35.0
		sunlight.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality==2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	if vegetation:
		# Only visual MultiMeshes are culled. Keep matching trunk/crown distances.
		for plant: MultiMeshInstance3D in vegetation.get_children():
			var kind: StringName = plant.get_meta(&"plant_kind")
			var distances := [165.0,285.0,0.0]
			if kind==&"grass":
				distances = [44.0,66.0,80.0]
			elif kind==&"rock":
				distances = [115.0,195.0,0.0]
			plant.visibility_range_end = distances[quality]
			plant.visibility_range_end_margin = 12.0 if plant.visibility_range_end>0 else 0.0
	if quality_picker:
		quality_picker.select(quality)

func _select_quality(index: int) -> void:
	quality = index
	_changed()

func _apply() -> void:
	_apply_quality()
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

	if shake_button != null:
		shake_button.set_pressed_no_signal(shake)
	shake_changed.emit(shake)

func set_shake(enabled: bool) -> void:
	shake = enabled
	_changed()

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
	panel.offset_top = -465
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
	var list := main_settings
	list.add_theme_constant_override("separation",9)
	panel.add_child(list)
	var title := Label.new()
	title.text = "音画设置"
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
	shake_button = CheckButton.new()
	shake_button.text = "落地镜头震动 (C)"
	shake_button.focus_mode = Control.FOCUS_NONE
	shake_button.toggled.connect(set_shake)
	list.add_child(shake_button)
	var display := HBoxContainer.new()
	list.add_child(display)
	var quality_label := Label.new()
	quality_label.text = "画质"
	quality_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	display.add_child(quality_label)
	quality_picker = OptionButton.new()
	quality_picker.focus_mode = Control.FOCUS_NONE
	for tier in TIERS:
		quality_picker.add_item(tier)
	quality_picker.item_selected.connect(_select_quality)
	display.add_child(quality_picker)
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
	var open := Button.new()
	open.text = "窗口与按键  →"
	open.focus_mode = Control.FOCUS_NONE
	open.pressed.connect(_show_desktop.bind(true))
	list.add_child(open)
	panel.add_child(desktop)
	desktop.setup(get_parent().local_input,get_parent().room)
	desktop.back.pressed.connect(_show_desktop.bind(false))
	desktop.hide()
	panel.hide()

func _show_desktop(enabled: bool) -> void:
	main_settings.visible = not enabled
	desktop.visible = enabled
	if enabled:
		desktop.refresh()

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
	if not panel.visible:
		_show_desktop(false)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F6:
			_toggle_panel()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_M:
			muted = not muted
			_changed()
			get_viewport().set_input_as_handled()
