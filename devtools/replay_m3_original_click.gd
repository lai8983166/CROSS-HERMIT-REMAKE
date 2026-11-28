extends SceneTree
## Reapply a captured original ground click through the sortie canvas.
const Campaign := preload("res://sim/school_native_campaign.gd")
const Trial := preload("res://ui/school_sortie_trial.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=3 or FileAccess.get_sha256(args[1])!=args[2]:
		quit(2)
		return
	var receipt: Dictionary = Campaign.Sortie.Limits._source_numbers(JSON.parse_string(FileAccess.get_file_as_string(args[1])))
	var campaign := Campaign.new()
	if FileAccess.get_sha256(args[0])!=receipt.departure_sha256 or not campaign.load_origin(args[0]):
		quit(2)
		return
	var trial := Trial.new()
	root.add_child(trial)
	if not trial.open_trial(campaign.departure(),{},{}):
		quit(1)
		return
	var battle = trial.session
	if battle.scene_id!=receipt.scene or battle.departure.date!=receipt.date:
		quit(1)
		return
	while battle._ending_phase=="opening":
		if not battle.advance_opening(battle.opening_snapshot().awaiting_confirmation):
			quit(1)
			return
	var clock := -1
	var packet := PackedByteArray()
	for sample in receipt.pending_during_click:
		if sample[3].has("dispatch"):
			var candidate := String(sample[3].dispatch).hex_decode()
			if candidate.size()==16 and candidate[1]==receipt.actor_slot:
				clock=sample[1]
				packet=candidate
				break
	if clock<0 or packet[0]!=1 or packet[2]!=255 or not battle.select(receipt.role):
		quit(2)
		return
	while battle.elapsed<clock and battle._ending_phase=="active":battle.tick()
	if battle.elapsed!=clock:
		quit(1)
		return
	trial._refresh()
	var event := InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_RIGHT
	event.pressed=true
	var pixel := Vector2(receipt.world_before_click[0],receipt.world_before_click[1])
	event.position=trial.canvas.origin+pixel*trial.canvas.zoom
	var before: int=battle.battle_trace().commands.size()
	trial.canvas._gui_input(event)
	var rows: Array=battle.battle_trace().commands.slice(before)
	var expected := [battle._trace_clock,3,receipt.role,packet[3],packet[4]]
	print(JSON.stringify({"original_clock":clock,"original_packet":packet.hex_encode(),"remake_commands":rows,"expected":expected,"status":trial.status.text}))
	quit(0 if rows==[expected] else 1)
