extends SceneTree
## Reapply a captured original ground click through the sortie canvas.
const Campaign := preload("res://sim/school_native_campaign.gd")
const Trial := preload("res://ui/school_sortie_trial.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [3,5,6] or FileAccess.get_sha256(args[1])!=args[2]:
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
	var replay_clock := clock
	if args.size()==6:
		if args[3]!="return" or args[4] not in ["floor","ceil","exact"] or not DirAccess.dir_exists_absolute(args[5]) or not DirAccess.get_files_at(args[5]).is_empty():
			quit(2)
			return
		if clock%2==1:replay_clock+=-1 if args[4]!="ceil" else 1
	while battle.elapsed<replay_clock and battle._ending_phase=="active":battle.tick()
	if battle.elapsed!=replay_clock:
		quit(1)
		return
	var second_clock:bool=args.size()==6 and args[4]=="exact" and clock%2==1
	if second_clock:battle.advance(0.5/float(battle.catalog.interaction.logic_hz))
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
	if second_clock:expected.append(1)
	print(JSON.stringify({"original_clock":clock,"original_packet":packet.hex_encode(),"remake_commands":rows,"expected":expected,"status":trial.status.text}))
	if rows!=[expected]:
		quit(1)
		return
	if args.size()==6:
		var deadline:int=battle._trace_clock+maxi(0,battle.remaining_ticks)+4
		while battle._ending_phase=="active" and battle._trace_clock<deadline:battle.tick()
		for step in range(4):
			if battle._ending_phase=="summary":break
			battle.advance_exit()
		if battle._ending_phase!="summary" or not campaign.finish(battle,args[5]):
			quit(1)
			return
		print(JSON.stringify({"original_clock":clock,"replay_clock":replay_clock+int(second_clock),"returned_save":campaign.save_path,"result":battle.result_inputs()}))
		quit()
		return
	if args.size()==5:
		if FileAccess.get_sha256(args[3])!=args[4]:
			quit(2)
			return
		var original: Dictionary=Campaign.Sortie.Limits._source_numbers(JSON.parse_string(FileAccess.get_file_as_string(args[3])))
		if original.get("exported_school_sha256",original.get("departure_sha256",""))!=receipt.departure_sha256 or original.date!=receipt.date or original.scene!=receipt.scene:
			quit(2)
			return
		if original.has("credits"):
			var end_clock:int=original.clock+(int(original.clock)%2)
			var victim_slots := []
			for change in original.changes:
				if change[0]==original.clock and change[1]>=19 and change[2]!=null and change[2][1]>0 and change[3][1]==0:
					victim_slots.append(change[1])
			var victim_history := []
			for change in original.changes:
				if change[1] not in victim_slots:continue
				var checkpoint:int=change[0]+(int(change[0])%2)
				while battle.elapsed<checkpoint and battle._ending_phase=="active":battle.tick()
				if battle.elapsed!=checkpoint:break
				var target:Dictionary=battle.find_unit(1000+int(change[1]))
				victim_history.append({"original_clock":change[0],"remake_clock":checkpoint,"slot":change[1],
					"original_hp":change[3][1],"remake_hp":target.limits.hp if not target.is_empty() else null,
					"remake_cell":[target.cell.x,target.cell.y] if not target.is_empty() else null})
			while battle.elapsed<end_clock and battle._ending_phase=="active":battle.tick()
			if battle.elapsed!=end_clock or original.credits.is_empty():
				quit(2)
				return
			var credits := []
			for row in original.credits:
				var stats:Dictionary=battle._battle_stats[row[1]]
				credits.append({"role":row[1],"original":[row[4],row[5]],"remake":[stats.count_field_aa,stats.contribution_field_ac]})
			print(JSON.stringify({"native_clock":original.clock,"remake_clock":battle.elapsed,"credits":credits,"victim_history":victim_history}))
			quit()
			return
		if original.has("rows"):
			if original.role!=receipt.role or original.slot!=receipt.actor_slot:
				quit(2)
				return
			var checked_ticks := 0
			var first_difference := {}
			var last_equal := -1
			var first_hp_difference := {}
			var first_damage := {"original":-1,"remake":-1}
			var down := {"original":-1,"remake":-1}
			var initial_hp:int=battle.find_unit(receipt.role).limits.hp
			var first_route: Array=battle.find_unit(receipt.role).path.slice(0,6)
			for row in original.rows:
				var tick:int=row[0]
				if tick<battle.elapsed or tick%2!=0:continue
				while battle.elapsed<tick and battle._ending_phase=="active":battle.tick()
				if battle.elapsed!=tick:break
				checked_ticks+=1
				var actor:Dictionary=battle.find_unit(receipt.role)
				var remake:=[actor.cell.x,actor.cell.y,actor.limits.hp]
				for side in first_damage:
					var hp:int=row[3] if side=="original" else actor.limits.hp
					if hp<initial_hp and first_damage[side]<0:first_damage[side]=tick
					if hp==0 and down[side]<0:down[side]=tick
				if actor.limits.hp!=row[3] and first_hp_difference.is_empty():
					first_hp_difference={"clock":tick,"original":row[3],"remake":actor.limits.hp}
				if remake!=row.slice(1,4) and first_difference.is_empty():
					first_difference={"clock":tick,"original":row.slice(1,4),"remake":remake}
				if first_difference.is_empty():last_equal=tick
			print(JSON.stringify({"first_difference":first_difference,"last_equal":last_equal,"checked_ticks":checked_ticks,"remake_path":first_route,"first_hp_difference":first_hp_difference,"first_sample_below_initial_hp":first_damage,"first_sample_at_zero_hp":down}))
			quit(0 if checked_ticks>0 and first_difference.is_empty() else 1)
			return
		while battle.elapsed<original.elapsed and battle._ending_phase=="active":battle.tick()
		if battle.elapsed!=original.elapsed:
			quit(1)
			return
		var differences := []
		var checked := 0
		for unit in original.units:
			if unit.slot>=19:continue
			var actual: Dictionary=battle.find_unit(unit.role)
			var state := [actual.cell.x,actual.cell.y,actual.limits.hp,actual.limits.mp,actual.source_state]
			var reference := [unit.cell[0],unit.cell[1],unit.hp,unit.mp,unit.state]
			if state!=reference:differences.append({"role":unit.role,"original":reference,"remake":state})
			checked+=1
		print(JSON.stringify({"elapsed":battle.elapsed,"checked":checked,"differences":differences}))
		quit(0 if checked==19 and differences.is_empty() else 1)
		return
	quit(0)
