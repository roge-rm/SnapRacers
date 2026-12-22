extends Node

## Throws stock karts at the walls, curbs and scenery of a course from random
## spots, speeds and angles, and reports each time one is thrown upward, with
## what its springs and contacts were doing on the frame it happened.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . res://tools/soak/launch_fuzz.tscn -- COURSE SEED ROUNDS [bare]

const KARTS_AT_ONCE := 10
const TIME := 150 # physics frames per throw
const LAUNCH := 5.0 # m/s of upward speed gained within WINDOW frames
const WINDOW := 3

class Probe:
	extends Kart
	var log_lines: Array = []
	var info := ""
	var was := Vector3.ZERO

	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		var before := state.linear_velocity
		var touching := {}
		for i in state.get_contact_count():
			var o: Object = state.get_contact_collider_object(i)
			var what := "?"
			if o is Kart: what = "kart"
			elif o != null:
				what = "kerb" if o.has_meta("kerb") else "tires" if o.get_meta("soft", false) else "scenery" if o.has_meta("breakable") else "road" if o.get_meta("surface", "") == "" and not o.get_meta("offroad", false) else "ground"
			var n := state.get_contact_local_normal(i)
			var key := "%s%s" % [what, "^" if n.y > 0.5 else "|" if n.y > -0.5 else "v"]
			touching[key] = touching.get(key, 0.0) + state.get_contact_impulse(i).length()
		super(state)
		var load_up := 0.0
		var most := 0.0
		for w in wheels:
			load_up += w.load
			most = maxf(most, w.load / maxf(w.standing_load, 1.0))
		# What the springs alone add to its speed this step, in m/s.
		log_lines.append({"v": before, "spring": load_up / mass * state.step, "most": most, "touch": touching})
		if log_lines.size() > 8:
			log_lines.pop_front()


func _ready() -> void:
	_go.call_deferred()


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var course: String = args[0]
	seed(int(args[1]))
	var rounds := int(args[2])
	var world := Node3D.new()
	add_child(world)
	var track := TrackPath.load_file("res://data/tracks/%s.json" % course)
	var builder := TrackBuilder.new(track)
	builder.sky = false
	if args.has("bare"):
		builder.scenery = "none"
	world.add_child(builder)
	for i in 3:
		await get_tree().physics_frame
	var stock: Array[String] = []
	for f in DirAccess.get_files_at("res://data/karts/stock"):
		if f.ends_with(".json"):
			stock.append(f)
	var throws := 0
	var launches := 0
	var by_cause := {}
	for r in rounds:
		var karts: Array[Probe] = []
		var data := []
		for n in KARTS_AT_ONCE:
			var offset := randf() * track.length
			var at := track.frame_at(offset)
			if at.basis.y.y < 0.97:
				continue
			var side := 1.0 if randf() < 0.5 else -1.0
			var angle := deg_to_rad(randf_range(5.0, 80.0))
			var speed := randf_range(12.0, 38.0)
			var frame := at
			frame.origin += at.basis.x * side * randf_range(0.0, track.width * 0.4) + at.basis.y * 0.35
			frame.basis = frame.basis.rotated(at.basis.y, -side * angle)
			var kart := Probe.new()
			var file: String = stock[randi() % stock.size()]
			kart.build(KartDesign.load_file("res://data/karts/stock/" + file))
			kart.transform = frame
			world.add_child(kart)
			kart.linear_velocity = -frame.basis.z * speed
			kart.controls.throttle = 1.0
			karts.append(kart)
			data.append({"kart": file.get_basename(), "at": offset, "angle": rad_to_deg(angle), "speed": speed, "fired": false, "top": 0.0, "y": frame.origin.y})
			throws += 1
		for f in TIME:
			await get_tree().physics_frame
			for n in karts.size():
				var k := karts[n]
				var d: Dictionary = data[n]
				if d.fired:
					d.top = maxf(d.top, k.global_position.y - d.y)
					continue
				if f < 8 or k.log_lines.size() <= WINDOW:
					continue
				var now: Dictionary = k.log_lines[-1]
				var then: Dictionary = k.log_lines[-1 - WINDOW]
				if now.v.y - then.v.y < LAUNCH or now.v.y < LAUNCH:
					continue
				d.fired = true
				d.y = k.global_position.y
				d.top = 0.0
				d.gain = now.v.y - then.v.y
				var spring := 0.0
				var most := 0.0
				var touch := {}
				for back in range(1, WINDOW + 2):
					var l: Dictionary = k.log_lines[-back]
					if back > 1:
						spring += l.spring
						most = maxf(most, l.most)
					for key in l.touch:
						touch[key] = maxf(touch.get(key, 0.0), l.touch[key])
				d.spring = spring
				d.most = most
				d.touch = ",".join(touch.keys())
				d.wheel = touch.keys()
		for n in karts.size():
			var d: Dictionary = data[n]
			if d.fired:
				launches += 1
				var cause := "spring" if d.spring > d.gain * 0.6 else "contact"
				by_cause[cause] = by_cause.get(cause, 0) + 1
				print("LAUNCH %s %s at %.0f, %.0f deg %.0f m/s: +%.1f m/s up, rose %.1f m, springs %.1f m/s (peak %.0fx load) touching [%s] %s" % [course, d.kart, d.at, d.angle, d.speed, d.gain, d.top, d.spring, d.most, d.touch, cause])
			karts[n].queue_free()
		await get_tree().physics_frame
	print("TOTAL %s throws %d launches %d %s" % [course, throws, launches, by_cause])
	get_tree().quit()
