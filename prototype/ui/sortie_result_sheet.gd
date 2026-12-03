extends RefCounted
## TacticsResultTask 4BAE30, drawn from the current score packet and native school seats.
# 4BB520 spaces digit cells independently of their atlas extents. Mode bits
# suppress leading zeroes (1), reserve comma slots (2), and right-align (4).
const DIGITS := [Rect2(420,768,18,24),Rect2(618,768,14,20),Rect2(772,768,12,18)]
const COMMAS := [Rect2(604,769,8,20),Rect2(762,769,6,16),Rect2(893,769,6,15)]

static func _digits(view, value: int, point: Vector2, face: int, columns: int, mode: int, color_row := 0, comma_width := 3) -> void:
	var digit: Rect2=DIGITS[face]
	var comma: Rect2=COMMAS[face]
	var advance: int=[14,11,9][face]
	var comma_step:=comma_width+1
	var space:=columns*advance-1
	if mode&2:space+=(columns/3)*comma_step
	var x:=point.x-space if mode&4 else point.x
	var text:=str(value & 0xffffffff).pad_zeros(columns).right(columns)
	var writing:=not bool(mode&1)
	for i in columns:
		var number:=text.unicode_at(i)-48
		writing=writing or number!=0 or i==columns-1
		if writing:
			view.draw_piece(view.results[1],Vector2(x,point.y),Rect2(digit.position+Vector2(digit.size.x*number,color_row),digit.size))
		x+=advance
		if i+1<columns and (columns-i-1)%3==0 and writing:
			view.draw_piece(view.results[1],Vector2(x,point.y),Rect2(comma.position+Vector2(0,color_row),comma.size))
			x+=comma_step


static func draw(view) -> void:
	view.draw_rect(Rect2(0,0,1024,768),Color.BLACK)
	view.draw_piece(view.results[1],Vector2.ZERO,Rect2(0,0,1024,768))
	var score: Dictionary=view.session.native_score
	var facts: Dictionary=view.session.result_inputs()
	# 4BAE30 consumes the presentation rows at 61C320..61C410.
	view.draw_piece(view.results[1],Vector2(268,87),Rect2(0,806+score.grade_index*28,250,28))
	view.draw_piece(view.results[1],Vector2(346,119),Rect2(324,768+score.time_display*28,96,28))
	view.draw_piece(view.results[1],Vector2(323,148),Rect2(0,946+score.unit_display*24,142,24))
	var members := {}
	var gains := {}
	var tallies := [0,0,0]
	for member in facts.units:
		members[member.character_id] = member
		tallies[0] += int(member.count_field_aa)
		tallies[1] += int(member.contribution_field_ac)
		tallies[2] += int(member.status_field_ae)
	# 4BBD40 stores AA and AC as signed shorts, then clamps the AC sum.
	tallies[0] = ((tallies[0] + 32768) & 65535) - 32768
	tallies[1] = maxi(((tallies[1] + 32768) & 65535) - 32768, 0)
	for award in score.characters:gains[award.character_id] = award.staged_total
	# 4A95F0 retains the school class and all four seats. 4BBD40 populates
	# only the seats of participants, including holes inside a class.
	for i in 20:
		var id: int = view.result_slots[i]
		var x: int = 559+i%4*102
		var y: int = 74+i/4*126
		if not members.has(id):
			view.draw_rect(Rect2(x+1,y,97,118),Color8(1,1,1,160))
			continue
		var member: Dictionary = members[id]
		var index := id-1
		view.draw_piece(view.results[2],Vector2(x+17,y+18),Rect2((index/13)*64,(index%13)*78,64,78))
		view.draw_piece(view.results[2],Vector2(x+17,y+2),Rect2(256,index*16,64,16))
		view.draw_piece(view.results[1],Vector2(x+32,y+20),Rect2(904,784,12,18))
		_digits(view,member.count_field_aa,Vector2(x+32,y+20),2,3,7,16)
		_digits(view,member.contribution_field_ac,Vector2(x+39,y+20),2,5,3,16)
		_digits(view,member.status_field_ae,Vector2(x+95,y+74),2,3,7,32)
		_digits(view,gains[id],Vector2(x+96,y+100),2,9,7)
	# 4BBD40: +3C is the clamped new total, +40 the award, +44 the former total.
	_digits(view,score.total_after,Vector2(455,198),0,9,7)
	_digits(view,score.total_delta,Vector2(444,230),1,9,7)
	_digits(view,view.session.departure.initial_total,Vector2(444,258),1,9,7)
	_digits(view,facts.units.size(),Vector2(400,306),0,2,5,0,2)
	_digits(view,tallies[0],Vector2(371,340),1,4,5,20,2)
	_digits(view,tallies[1],Vector2(400,340),1,8,1,20,2)
	_digits(view,tallies[2],Vector2(400,368),1,4,5,40,2)
	for row in view.result_loot.size():
		for col in view.result_loot[row].size():
			var item:=int(view.result_loot[row][col])-1
			if item>=0:view.draw_piece(view.results[0],Vector2(171+col*36,445+row*36),Rect2((item%12)*36,(item/12)*36,36,36))
