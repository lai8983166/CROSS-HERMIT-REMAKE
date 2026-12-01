extends RefCounted
## Replay the dated ADV control flow using the current battle grades and choices.
const Roles := preload("res://sim/all_result_role_replay.gd")
const PATH := "res://data/school_year_winter.json"
const SHA := "2194e641ca3753edd3bc94217ec8bd5b0e5b7eb1e384bcfe2ab9ad097624cbe8"
static var _data := {}


static func source() -> Dictionary:
	if _data.is_empty():
		var raw := FileAccess.get_file_as_string(PATH).replace("\r\n","\n")
		if raw.sha256_text()==SHA:
			_data=Roles._integers(JSON.parse_string(raw))
	return _data


static func departure(month: int, week: int) -> bool:
	return (month==12 and week in range(3,6)) or (month in [13,14] and week in range(1,6)) or (month==15 and week in range(1,5))


static func arrival(month: int, week: int) -> bool:
	return (month==12 and week in [4,5]) or (month in [13,14,15] and week in range(1,6))


const ChapterPlayer := preload("res://sim/school_ybc_player.gd")

static func ending_member(spending: Dictionary) -> int:
	return ChapterPlayer.ending_member(spending)


static func _section(section: Dictionary, grades: Dictionary, choices: Array, spending: Dictionary) -> Dictionary:
	var result := {"pages":[],"effects":section.effects.duplicate(true),"roster_steps":[],"choice_labels":[]}
	if section.chapter.is_empty():
		return result
	var player := ChapterPlayer.new()
	player.start(section.chapter,{"grades":grades,"spending":spending})
	var selected := 0
	var delivered := 0
	while player.status != "error":
		while delivered < player.events.size():
			var row: Array = player.events[delivered]
			delivered += 1
			var effect := {"opcode":row[2],"operands":row[3]}
			result.effects.append(effect)
			if row[2] in [144,145]:
				result.roster_steps.append({"page":result.pages.size(),"effect":effect})
		match player.status:
			"page":
				result.pages.append({"chapter":player.chapter,"speaker_id":player.speaker_id,
					"speaker":player.speaker,"text_indices":player.page_indices.duplicate(),
					"text":player.text,"source_offset":player.offset})
				player.advance()
			"menu":
				if selected == choices.size():
					result.choice_labels = player.options.duplicate()
					return result
				result.pages.clear()
				player.advance(choices[selected])
				selected += 1
			"end":
				return result
	return {}


# 49EE30 clears personal spending at new game. Current campaign commands do
# not purchase skills or goods, so their input to the ending selector is empty.
static func story(month: int, week: int, grades: Dictionary, choices: Array=[], spending: Dictionary={}) -> Dictionary:
	for row in source().get("arrivals",[]):
		if row.departure!=[month,week]:continue
		var result := {"supported":true,"winter":true,"terminal":row.terminal,"date_card":row.get("date_card",{}),
			"pre_week":[],"week_start":[],"school_entry":[],"effects":[[],[],[]],"roster_steps":[[],[],[]],"choice_labels":[]}
		if not row.terminal and FileAccess.get_sha256(row.date_card.image)!=row.date_card.png_sha256:
			return {"supported":false,"reason":"school_year_date_card_changed"}
		for i in range(row.sections.size()):
			var state := _section(row.sections[i],grades,choices if i==0 else [],spending)
			if state.is_empty():return {"supported":false,"reason":"invalid_winter_story_branch"}
			result[["pre_week","week_start","school_entry"][i]]=state.pages
			result.effects[i]=state.effects
			result.roster_steps[i]=state.roster_steps
			if i==0:result.choice_labels=state.choice_labels
		return result
	return {"supported":false,"reason":"missing_winter_story"}
