extends "res://ui/player_story.gd"
## MAP01 uses the same text boards as ADV. T0001 keeps the board operations
## in its instruction stream, while its translated lines are in the sortie catalog.
const Reader := preload("res://sim/school_ybc_player.gd")
var program := PackedByteArray()


func _ready() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_process(false)
	chapter_card = false
	reader = Reader.new()
	reader.source()
	reader.status = "page"


func present(session, pages: Array, block: int, sub: int, index: int) -> void:
	var block_start := program.decode_u32(8 + block * 4)
	var sub_start := block_start + program.decode_u32(block_start + 8 + sub * 4)
	var ip := sub_start + program.decode_u32(sub_start + 4)
	var texts := {}
	for page: Array in session._pages(sub,block):
		for line: Dictionary in page: texts[int(line.offset)] = line.text
	var end: int = pages[index].back().offset
	reader.panels.clear()
	reader.boards.clear()
	reader.panel_text.clear()
	reader.expressions.clear()
	reader.entering_panels.clear()
	reader.active = -1
	while ip <= end:
		var op := program.decode_u16(ip)
		var length := program.decode_u16(ip+2)
		if length < 4 or ip+length > program.size(): break
		var slot := (program.decode_u32(ip+4) & 0x0fffffff) if length>=8 else -1
		var value := (program.decode_u32(ip+8) & 0x0fffffff) if length>=12 else -1
		match op:
			17:
				if texts.has(ip) and reader.active >= 0:
					if not reader.panel_text.has(reader.active):reader.panel_text[reader.active]=[]
					reader.panel_text[reader.active].append(texts[ip])
			21:
				reader.panels.clear()
				reader.panel_text.clear()
			22,27,29,30,33:
				reader.boards[slot]=value
				reader.expressions[slot]=program.decode_u32(ip+12)&0x0fffffff
				if op in [27,29,30]:reader._open_panel(slot)
				elif op==22:reader.panels.erase(slot);reader.panel_text.erase(slot)
			24:
				if value==1:reader._open_panel(slot)
				elif value==2:reader.panels.erase(slot)
			26:
				reader.boards[value]=program.decode_u32(ip+12)&0x0fffffff
				reader.expressions[value]=program.decode_u32(ip+16)&0x0fffffff
				var previous: Array=reader.panel_text.get(slot,[])
				reader.panels.erase(slot)
				reader.panel_text.erase(slot)
				reader._open_panel(value)
				reader.panel_text[value]=previous
			28,31,32:
				reader.panels.erase(slot)
				reader.panel_text.erase(slot)
			35:
				if reader.panels.has(slot):reader.panels[slot]=value!=2
			40:reader.expressions[slot]=value
			43:reader.active=slot
			44:reader.panel_text[reader.active]=[]
		ip += length
	panel_order=reader.panels.keys()
	panel_order.sort_custom(func(a,b):return layout.boards[a].layer<layout.boards[b].layer)
	page_age=1.0
	queue_redraw()


func _draw() -> void:
	if reader==null:return
	for slot: int in panel_order:
		if layout.boards[slot].body:_actor(slot)
	for slot: int in panel_order:_board(slot)
