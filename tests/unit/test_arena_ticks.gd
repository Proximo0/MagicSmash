extends TestCase
## A host draws the World once a drawn frame (Arena._host_step each physics tick, Arena._show_world each frame): a slow
## frame that runs several ticks applies one snapshot, the last tick's, then hands the arena every tick's events once,
## in order, as a LAN client gets them with its snapshots (docs/performance.md, pass 5).

const DT: float = 1.0 / 60.0
const IDLE := [0, 0, 0, 0, 0, 0]
## An event code no World emits: the test marks each tick with one (its x is the tick's number).
const MARK := -77


## Counts what the arena is given: the snapshots applied (kept), the events handled (kept, not shown) and how many
## snapshots had been applied when each batch of events came.
class CountingArena extends Arena:
	var snaps: Array[Dictionary] = []
	var handled: Array = []
	var applied_before: Array[int] = []

	func _apply_snapshot(snap: Dictionary, instant: bool) -> void:
		snaps.append(snap)
		super(snap, instant)

	func _handle_events(evs: Array) -> void:
		applied_before.append(snaps.size())
		handled.append_array(evs)


## Plays nothing while a test arena lives (test_minute_banner's way); _free_arena gives the sounds back.
var _sounds := {}


func _arena() -> CountingArena:
	if _sounds.is_empty():
		_sounds = Sfx._streams
		Sfx._streams = {}
	var a := CountingArena.new()
	a.fx = Fx.new()
	a.fx.calm = true
	a.hud = Node2D.new()
	a.is_host = true
	a.world = World.new([0, 1], 7, Tuning.new())
	return a


func _free_arena(a: Arena) -> void:
	for prop: Dictionary in a.get_property_list():
		var v: Variant = a.get(prop["name"])
		if is_instance_valid(v) and v is Node and v != a and (v as Node).get_parent() == null:
			(v as Node).free()
	a.free()
	if not _sounds.is_empty():
		Sfx._streams = _sounds
		_sounds = {}


## `n` host ticks with no drawn frame between them, each marked; the same ticks on `twin` (the same seed and inputs).
## Returns the events the twin made in them, marks included: what the arena must be handed.
func _ticks(a: Arena, twin: World, n: int, from: int) -> Array:
	var inputs := {0: PackedFloat32Array(IDLE), 1: PackedFloat32Array(IDLE)}
	var made: Array = []
	for i: int in range(n):
		a.world.emit(MARK, from + i)
		twin.emit(MARK, from + i)
		a._host_step(DT, inputs)
		twin.step(DT, inputs)
		made.append_array(twin.take_events())
	return made


func _marks(evs: Array) -> Array[int]:
	var out: Array[int] = []
	for ev: Array in evs:
		if int(ev[0]) == MARK:
			out.append(int(ev[1]))
	return out


func test_a_slow_frame_applies_one_snapshot_then_every_tick_event_once() -> void:
	var a := _arena()
	var twin := World.new([0, 1], 7, Tuning.new())
	var made := _ticks(a, twin, 4, 0)
	assert_eq(a.snaps.size(), 0, "a tick applies no snapshot of its own")
	assert_true(a.handled.is_empty(), "and shows none of its events")
	a._show_world()
	assert_eq(a.snaps.size(), 1, "four ticks in one frame: one snapshot")
	assert_eq(var_to_str(a.snaps[0]), var_to_str(twin.snapshot()), "the last tick's")
	assert_eq(a.applied_before, [1] as Array[int], "the events come after it, in one batch")
	assert_eq(_marks(a.handled), [0, 1, 2, 3] as Array[int], "every tick's events, in order")
	assert_eq(var_to_str(a.handled), var_to_str(made), "all of them, each once")
	assert_true(made.size() > 4, "the World's own events are there too (the first minute's)")
	assert_eq(a.vp[0].pos, a.world.players[0].pos, "the view stands where the World does")
	_free_arena(a)


func test_a_frame_without_a_tick_applies_nothing_again() -> void:
	var a := _arena()
	var twin := World.new([0, 1], 7, Tuning.new())
	var made := _ticks(a, twin, 3, 0)
	a._show_world()
	a._show_world() # a fast machine draws twice in one tick
	assert_eq(a.snaps.size(), 1, "no new tick: no new snapshot")
	assert_eq(var_to_str(a.handled), var_to_str(made), "and no event twice")
	made.append_array(_ticks(a, twin, 1, 3))
	a._show_world()
	assert_eq(a.snaps.size(), 2, "the next tick's frame applies its own")
	assert_eq(var_to_str(a.snaps[1]), var_to_str(twin.snapshot()))
	assert_eq(_marks(a.handled), [0, 1, 2, 3] as Array[int], "its events once, after the earlier ones")
	assert_eq(var_to_str(a.handled), var_to_str(made))
	assert_eq(a.applied_before, [1, 2] as Array[int])
	_free_arena(a)


func test_one_tick_a_frame_shows_each_tick() -> void:
	var a := _arena()
	var twin := World.new([0, 1], 7, Tuning.new())
	var made: Array = []
	for i: int in range(5):
		made.append_array(_ticks(a, twin, 1, i))
		a._show_world()
		assert_eq(var_to_str(a.snaps[i]), var_to_str(twin.snapshot()), "frame %d shows tick %d" % [i, i])
	assert_eq(a.snaps.size(), 5, "a tick a frame: a snapshot a frame, as before")
	assert_eq(var_to_str(a.handled), var_to_str(made))
	_free_arena(a)
