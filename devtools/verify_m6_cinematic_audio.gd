extends SceneTree
## Collect the actual Godot audio bus mix for independent comparison with the original files.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Expected original DATA and a temporary output directory")
		quit(1)
		return
	var destination: String = args[1]
	DirAccess.make_dir_recursive_absolute(destination)
	var film := preload("res://ui/original_cinematic.gd").new()
	root.add_child(film)
	var bus := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(bus,"MovieReview")
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 4.0
	AudioServer.add_bus_effect(bus,capture)
	film.music.bus = "MovieReview"
	film.speech.bus = "MovieReview"
	var report := {"rate":AudioServer.get_mix_rate(),"clips":[]}
	for movie in ["opening","demo","ending"]:
		if not film.start(args[0],movie):
			printerr("Could not start ",movie)
			quit(1)
			return
		film.set_process(false)
		film.music.seek(45.0)
		var bgm: String = "ENDING" if movie == "ending" else "OPENING"
		var track := "SOUND/BGM/%s.MP3" % bgm
		if not await _sample(film.music,capture,destination,args[0],movie,track,report):
			quit(1)
			return
		if movie=="ending":
			# The ten original voice calls begin after the 322.4s music track.
			film.music.stop()
			for tick in film.voices.keys():
				film._process((int(tick)+0.01)/60.0-film.elapsed)
				var path: String = film.voices[tick]
				if not await _sample(film.speech,capture,destination,args[0],path.get_file().get_basename(),path,report,int(tick)):
					quit(1)
					return
		film.stop()
	var out := FileAccess.open(destination.path_join("godot.json"),FileAccess.WRITE)
	out.store_string(JSON.stringify(report,"  "))
	out.close()
	film.free()
	AudioServer.remove_bus(bus)
	print("Cinematic bus review collected ",report.clips.size()," source-checked PCM samples")
	quit()


func _sample(player: AudioStreamPlayer,capture: AudioEffectCapture,directory: String,data_root: String,
	label: String,relative: String,report: Dictionary,tick := -1) -> bool:
	var original := FileAccess.get_file_as_bytes(data_root.path_join(relative))
	if not player.playing or player.stream.data != original:
		printerr("Source bytes differ: ",relative)
		return false
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(player.stream.data)
	capture.clear_buffer()
	var before := capture.get_discarded_frames()
	await create_timer(minf(2.0,player.stream.get_length())).timeout
	var count := capture.get_frames_available()
	var mixed := capture.get_buffer(count)
	var bytes := PackedByteArray()
	bytes.resize(2*count)
	for i in count:
		bytes.encode_s16(2*i,clampi(roundi((mixed[i].x+mixed[i].y)*16383.5),-32768,32767))
	var file := FileAccess.open(directory.path_join(label+".s16"),FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	report.clips.append({"label":label,"path":relative,"frame":tick,"track_sha256":hash_context.finish().hex_encode(),
		"frames":count,"discarded":capture.get_discarded_frames()-before})
	return count > 0 and capture.get_discarded_frames()==before
