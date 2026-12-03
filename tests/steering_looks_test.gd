extends Node3D

## Drives the Twin Nose in a hard turn and checks its wings stay over the
## front wheels as they steer and ride up and down.

var track: Node3D
var kart: Kart
var tick := 0
var failures := 0
var most_off := 0.0
var bob_low := INF
var bob_high := -INF
var gaps := {}


func _ready() -> void:
	track = TestTrack.new()
	add_child(track)
	kart = Kart.new()
	kart.build(KartDesign.load_file("res://data/karts/stock/twin_nose.json"))
	kart.transform = Transform3D(Basis.IDENTITY, Vector3(50.0, 0.05, 120.0))
	add_child(kart)


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _physics_process(_delta: float) -> void:
	tick += 1
	kart.controls.throttle = 1.0 if tick > 30 else 0.0
	kart.controls.steer = sin(tick * 0.05) if tick > 120 else 0.0
	var by_index := {}
	for w in kart.wheels:
		by_index[w.index] = w
	var wings := 0
	for turning in kart._turning:
		if turning[3] < 0 or not by_index.has(turning[3]):
			continue
		wings += 1
		var w: Kart.Wheel = by_index[turning[3]]
		# The wing's place seen from the wheel, turned back by the steering.
		var look: Node3D = turning[0]
		var turn := Basis(Vector3.UP, -kart.shown_steer())
		var gap: Vector3 = turn.inverse() * (look.position - w.visual.position)
		if not gaps.has(look):
			gaps[look] = gap
		most_off = maxf(most_off, gap.distance_to(gaps[look]))
		var up: float = w.visual.position.y - w.rest.y
		bob_low = minf(bob_low, up)
		bob_high = maxf(bob_high, up)
	if tick == 1:
		check(wings == 2, "the Twin Nose has two wings that steer (%d)" % wings)
	if tick == 600:
		check(bob_high - bob_low > 0.005, "its front wheels ride up and down (%.3f m)" % (bob_high - bob_low))
		check(most_off < 0.002, "and the wings stay in the same place over them (%.4f m off at most)" % most_off)
		print("steering looks: %s" % ("passed" if failures == 0 else "%d failed" % failures))
		get_tree().quit(1 if failures > 0 else 0)
