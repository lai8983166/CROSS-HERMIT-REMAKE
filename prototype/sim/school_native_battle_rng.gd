extends RefCounted
## Tactical controller 467DB0/467E00. The return value uses the pre-update state.
var state := 0x87654321
var count := 0

func randi() -> int:
	var value := (state >> 16) & 32767
	state = (state*0x48d159e1+1) & 0xffffffff
	count+=1
	return value
