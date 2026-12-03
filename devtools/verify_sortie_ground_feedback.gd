extends SceneTree
## Verify one world marker per click on a real MAP01, independent of per-unit command acceptance.
const Common := preload("res://ui/player_sortie_battle.gd")
var view: Common
var failures := 0

func _initialize() -> void: call_deferred("_run")

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures+=1
		printerr(detail)

func mouse(at: Vector2, which: MouseButton, ctrl:=false) -> void:
	var e:=InputEventMouseMotion.new()
	e.position=root.get_final_transform()*at
	root.push_input(e,false)
	for down in [true,false]:
		var b:=InputEventMouseButton.new()
		b.position=e.position
		b.pressed=down
		b.button_index=which
		b.button_mask=(1<<(which-1)) if down else 0
		b.ctrl_pressed=ctrl
		root.push_input(b,false)

func ticks(count: int) -> void:
	for i in count:view.session.tick()
	view._sync()

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or FileAccess.get_sha256(args[0])!="f933414d2be1d2ab575480e760986283cc8906742f34293c379f4b50583a0e96":quit(2);return
	root.content_scale_size=Vector2i(1024,768)
	root.size=Vector2i(1024,768)
	var entry=preload("res://game_entry.tscn").instantiate()
	root.add_child(entry)
	entry._load_slot(args[0])
	entry._depart()
	view=entry.current
	if entry.screen!="sortie" or not view:quit(1);return
	view.set_process(false)
	await process_frame
	for i in 100:
		if view.stage=="active":break
		mouse(Vector2(702,487),MOUSE_BUTTON_LEFT)
	check(view.stage=="active","MAP01 did not open")
	var field=view.field
	# EFCT 1:41 advances every five clocks, including odd half-frames.
	var start_clock: int=field.animation_clock()
	for offset in 40:
		check(field.animation_clock()==start_clock+offset,"Missing presentation clock %d"%offset)
		check(field.selection_frame()==((start_clock+offset)/5)%8,"Selection marker phase")
		view._process(1.0/60.0)
	var center:=Vector2i(1008,360)
	var target:=view.field_point(Vector2i(31,22))+Vector2(6,2)
	var base: Array=view.session.battle_trace().commands
	check(view.selected_members.is_empty(),"Expected no selected students")
	mouse(target,MOUSE_BUTTON_RIGHT)
	check(field.ground_center==center and field.ground_frame==0 and view.session.battle_trace().commands==base,"Unselected click should show the cell center without orders")
	for i in 3:mouse(Vector2(24,52+57*i),MOUSE_BUTTON_LEFT,i>0)
	check(view.selected_members==[3,4,9],"Expected all three students")
	mouse(target,MOUSE_BUTTON_RIGHT)
	var issued: Array=view.session.battle_trace().commands.slice(base.size())
	check(issued.size()==3 and issued.all(func(r):return r[1]==3 and r.slice(3)==[31,22]),"Group movement was not recorded once per student")
	for frame_index in 5:
		check(field.ground_frame==frame_index,"Source bitmap %d not active"%(1522+frame_index))
		ticks(2)
		check(field.ground_frame==frame_index,"Early frame change")
		ticks(1)
	check(field.ground_center==center and field.ground_frame==-1,"The final six ticks must be blank")
	ticks(3)
	check(field.ground_center==Vector2i(-1,-1) and field.ground_frame==-1,"Animation did not expire at tick 36")
	mouse(target,MOUSE_BUTTON_RIGHT)
	ticks(4)
	var original_camera:=view.camera
	mouse(view.mini_point(Vector2i(30,25)),MOUSE_BUTTON_LEFT)
	check(view.camera!=original_camera and field.ground_center==center and field.ground_frame==1,"Pan moved or restarted the world marker")
	var redirect:=Vector2i(28,20)
	var at:=view.field_point(redirect)
	check(field.pick_unit(at-view.BATTLEFIELD.position).is_empty(),"Redirect fixture is not empty")
	mouse(at,MOUSE_BUTTON_RIGHT)
	check(field.ground_center==redirect*Vector2i(32,16)+Vector2i(16,8) and field.ground_frame==0,"Early redirect did not replace the marker")
	var started:int=field.ground_started
	var picked:Dictionary=view.session.find_unit(3)
	var body:Vector2=field.hit_rect(picked).get_center()
	check(not field.pick_unit(body).is_empty(),"Unit fixture not visible")
	mouse(body+view.BATTLEFIELD.position,MOUSE_BUTTON_RIGHT)
	check(field.ground_started==started and field.ground_center==redirect*Vector2i(32,16)+Vector2i(16,8),"Unit click replaced the ground marker")
	var before_edges: Array = view.session.battle_trace().commands
	for x in [0,1023]:
		mouse(Vector2(x,400),MOUSE_BUTTON_RIGHT)
	check(view.session.battle_trace().commands==before_edges,"Edge-scroll strip issued a unit order")
	check(field.ground_center==redirect*Vector2i(32,16)+Vector2i(16,8),"Edge-scroll strip started a ground marker")
	view.session.paused=true
	mouse(view.field_point(Vector2i(29,20)),MOUSE_BUTTON_RIGHT)
	ticks(4)
	check(field.ground_center==redirect*Vector2i(32,16)+Vector2i(16,8) and field.ground_frame==0,"Paused input replaced or advanced the marker")
	view._leave()
	check(field.ground_center==Vector2i(-1,-1) and field.ground_frame==-1,"Closed field retained a ground marker")
	entry.audio.stop_all()
	entry.queue_free()
	# The mixer releases a stopped MP3 on its own update.
	await create_timer(0.2).timeout
	print("MAP01 ground marker frames 1522-1526, 30 visible/36 total ticks, input, restart and camera: ",failures," failures")
	quit(1 if failures else 0)
