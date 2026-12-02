extends "res://ui/chapter_audio.gd"
## Source-timed entrance, selection and combat WAV playback for tactical sessions.
var session: RefCounted
var audio_seed := 1
var entrance_voices: Array = []


func start_session(next: RefCounted, scene: int) -> String:
	stop_all()
	session = next
	audio_seed = randi()
	var tracks: Array = catalog.scenes.get(str(scene),[])
	var issue := ""
	if not tracks.is_empty():
		issue = request_music(int(tracks[_audio_draw() % tracks.size()]))
	session.unit_voice_event.connect(unit_event)
	for unit in session.controlled_units(): unit_event(unit,25)
	return issue


func stop_all() -> void:
	if session != null and session.unit_voice_event.is_connected(unit_event):
		session.unit_voice_event.disconnect(unit_event)
	session = null
	entrance_voices.clear()
	super()


func selected(unit: Dictionary) -> void:
	if session != null and int(unit.get("source_state",1)) in [0,1,2]:
		unit_event(unit,151)


func _audio_draw() -> int:
	audio_seed = (audio_seed * 214013 + 2531011) & 0xffffffff
	return (audio_seed >> 16) & 32767


func advance_voices(delta: float) -> void:
	if session == null or session.paused: return
	for waiting in entrance_voices.duplicate():
		waiting.ticks -= delta * 60.0
		if waiting.ticks > 0.000001: continue
		entrance_voices.erase(waiting)
		if waiting.unit.get("source_state",1) == 1 and waiting.unit.limits.hp > 0:
			unit_event(waiting.unit,waiting.event)


func unit_event(unit: Dictionary,event: int) -> void:
	var character := int(unit.get("character_id",0))
	if character < 1 or character > 12 or unit.get("side",0) != 0: return
	if event in [1,25]:
		var ticks := int(catalog.entrance_ticks.get(str(unit.job),0))
		if ticks > 0: entrance_voices.append({"unit":unit,"ticks":float(ticks),"event":event+100})
		if event == 1: return
	var kind := int(catalog.event_types.get(str(event),-1))
	if kind < 0: return
	var threshold := 50
	match event:
		3,112,113,150: threshold = 0
		106: threshold = 80
		108,109,110: threshold = 40
		125: threshold = 60
		148,149: threshold = 70
		151: threshold = 55
	if _audio_draw() % 100 < threshold: return
	var variant := _audio_draw() % 100
	match kind:
		6: if variant < 40: kind = 47
		9: if variant < 50: kind = 8
		38: if variant < 50: kind = 39
		39: if variant < 50: kind = 38
		47: if variant < 60: kind = 6
	var slots := {2:4,4:5,6:0,7:1,8:2,31:6,32:6,34:8,36:7,47:3}
	if slots.has(kind): play_unit(character,slots[kind])
