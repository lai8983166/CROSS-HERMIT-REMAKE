extends "verify_map02_patrol.gd"
## Sparse original reads bracket HP changes. Compare their order separately from timing.
const CONTACT := "da59910b08078fd14cde23f152f0258c7d69de652505fe27fa50a828aa695440"
const PARTY := [3,4,9]

func losses(rows: Array) -> Array:
	var events: Array=[]
	for i in range(1,rows.size()):
		for j in PARTY.size():
			var delta: int=rows[i-1][1][j]-rows[i][1][j]
			if delta>0:events.append([PARTY[j],delta,rows[i-1][0],rows[i][0]])
	return events

func compare(c: Campaign,report: Dictionary,standby: bool) -> void:
	var s:=open_battle(c)
	if not s:check(false,"Open MAP02");return
	var original: Array=report.contact.map(func(row):return [row[0],row[1].map(func(u):return u[12])])
	var local: Array=[]
	var team:=PARTY.map(func(id):return s.find_unit(id))
	for step in 6000:
		if s._ending_phase=="event20":
			s.advance_event()
			continue
		if s._ending_phase!="active":break
		if standby and s.elapsed==100:
			for id in PARTY:check(s.command_student_ai(id,3),"Standby")
		if s.elapsed==report.order_clock-1:
			for id in PARTY:check(s.command_move(id,Vector2i(32,118)),"Exit")
		local.append([s.elapsed,team.map(func(u):return u.limits.hp)])
		s.tick()
	local.append([s.elapsed,team.map(func(u):return u.limits.hp)])
	check(not s._terminal_choice.is_empty(),"No terminal choice")
	# A sparse read can hide recovery between hits. Also compare the absolute
	# HP against both surrounding updates, without interpolating damage.
	var first:={}
	var cursor:=0
	for row in original:
		while cursor+1<local.size() and local[cursor+1][0]<row[0]:cursor+=1
		if cursor+1>=local.size():break
		for j in PARTY.size():
			var id: int=PARTY[j]
			var hp: int=row[1][j]
			var bounds: Array=[local[cursor][1][j],local[cursor+1][1][j]]
			if hp not in bounds and not first.has(id):first[id]=[row[0],hp,bounds]
	var a:=losses(original)
	var b:=losses(local)
	var n:=0
	while n<mini(a.size(),b.size()) and a[n].slice(0,2)==b[n].slice(0,2):n+=1
	print(JSON.stringify({"version":c.save_version,"assumed_standby":standby,"matching_net_loss_prefix":n,"first_hp_outside_pair":first,
		"original_near_difference":a.slice(maxi(0,n-1),n+2),"remake_near_difference":b.slice(maxi(0,n-1),n+2),
		"original_last":original.back(),"original_states":report.contact.back()[1].map(func(u):return u[2]),
		"remake_last":local.back(),"remake_states":team.map(func(u):return u.source_state),"ending":s._terminal_choice}))
	s.close()

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	var c:=Campaign.new()
	var z:=ZIPReader.new()
	if args.size()!=2 or FileAccess.get_sha256(args[0])!=SOURCE or FileAccess.get_sha256(args[1])!=CONTACT or not c.load_origin(args[0]) or z.open(args[1])!=OK:
		printerr("Pass returned.sav and nativeContact.zip")
		quit(2)
		return
	var report: Dictionary=Record.Roles._integers(JSON.parse_string(z.read_file("report.json").get_string_from_utf8()))
	z.close()
	if not report.completed or report.before!=report.after or report.save_sha256!=SOURCE or report.order_clock!=123:
		quit(2)
		return
	for standby in [false,true]:compare(c,report,standby)
	quit(1 if failures else 0)
