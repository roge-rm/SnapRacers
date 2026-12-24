class_name Kart
extends RigidBody3D

## A kart built from the parts in a KartDesign.
##
## The whole kart is one rigid body, and every part adds its own collision box,
## mass and drag. Each wheel casts a ray down to the ground, pushes up like a
## spring and grips like a tire, which is steadier than wheels on joints and
## easier to keep in sync online.
##
## A part hit harder than its strength breaks off as a loose piece, along with
## anything only held on through it, and the kart drives on with what's left. A
## reset puts it all back.

signal was_reset
signal parts_lost(indices: Array[int])
signal gadget_used(kind: String)
## It's thrown a tow rope onto this kart (see TowRope), so others can show it.
signal towed(to: Kart)
## It broke some scenery (see WorldDamage), so other devices can too.
signal broke_scenery(group: int, at: Vector3, velocity: Vector3)
## It broke barrier arm `arm` of level crossing `crossing` (see LevelCrossing).
signal broke_barrier(crossing: int, arm: int, velocity: Vector3)
## Its lost parts are back on, after a reset or from a repair kit.
signal repaired
## Its shield slid a dropped patch away: [drop key, place, slide].
signal shoved_trap(move: Array)
## It drove into deep water (see sink()), so others can see the splash, or
## the smoke for lava and slime. `kind` is what DeepWater.kind said it was.
signal splashed(kind: String)
## It took power-up box `box` (see PowerupField), so it's gone on every screen.
signal took_box(box: int)

const SUSPENSION_TRAVEL := 0.12 # metres up or down from where the wheel was built
const SUSPENSION_DAMPING := 0.55 # fraction of critical damping
const SUSPENSION_STIFFNESS := { "soft": 0.7, "medium": 1.0, "hard": 1.4 }
## Past this much of its travel a spring gets much stiffer, like a bump stop,
## so hard landings and loops (where the kart is pressed down at three times
## its weight) don't bottom it out onto its chassis.
const BUMP_START := 1.5
const BUMP_STIFFNESS := 14.0
## The bump stop is damped too, or the kart bounces off it going around a loop.
const BUMP_DAMPING := 3.0
## The most a spring can push, as a multiple of what its wheel carries standing
## still. A wheel that meets the edge of a curb or a wall top squashes its
## spring all in one step, which would fire the kart into the air.
const MOST_LOAD := 8.0
## How much upward speed the body can pick up from bumping into things, in
## m/s, and how fast that comes back, in m/s a second. Landing isn't counted,
## and the springs and ramps still lift it as far as they like.
const MOST_RISE := 2.0
const RISE_BACK := 4.0
const MAX_STEER := deg_to_rad(30.0)
## How far the front wheels look turned at full lock. At speed they really
## turn only a degree or two, which nobody could see, so they show how much of
## the steering there is instead, the way the steering wheel does.
const SHOWN_LOCK := deg_to_rad(25.0)
## A motorbike's fork is right in front of you, so its bars turn with the
## front wheel instead, just more so, since at speed it turns only a few
## degrees: this many times as far, eased over at BARS_RATE (radians a
## second) so a key doesn't snap them round.
const BARS_SHOWN := 3.0
const BARS_RATE := 1.5
const HIGH_SPEED_STEER := 0.35 # how much of the steering is left at full speed
## Full lock turns the front wheels this much past where the tires run out of
## grip, so the whole stick does something.
const SLIDE_MARGIN := 0.95
## A slide smaller than this is just a kart cornering hard (see steer_limit()).
const SMALL_SLIDE := deg_to_rad(3.0)
const STEER_RATE := 4.0 # how fast the wheels turn, in full locks per second
## Stability control (see _steady()). It starts working above this speed, in
## metres a second.
const STEADY_SPEED := 8.0
## How much faster than its front wheels point it the kart can turn before
## stability control steps in, as a share of the turn plus a little, in radians
## a second.
const STEADY_LEEWAY := 0.3
const STEADY_SLACK := 0.15
## How quickly it takes the extra turn away, per second.
const STEADY_RATE := 6.0
const BRAKE_FORCE := 2800.0
const REVERSE_FRACTION := 0.45
## A jet has no push through the wheels to reverse with, so every kart gets
## at least this much push backward, like a little starter motor.
const REVERSE_PUSH := 1000.0
const REVERSE_TOP_SPEED := 6.0
const ROLL_HELP := 0.6 # lifts the cornering forces toward the centre of mass so it doesn't flip in every corner
const RESET_LIFT := 1.0
## A slide starts with a kick: gas and brake together above SLIDE_SPEED while
## steering lock the back wheels, so the tail steps out. Then it's held on the
## gas: as long as you keep the gas on and steer into the bend, the back
## wheels slide with only some of their grip, the engine drives, and the kart
## holds its tail out at a steady angle, more the harder you steer, so it
## won't spin. Straighten up or let go of the gas and it grips again over
## SLIDE_RECOVER seconds. It ends at once when the driven wheels leave the
## road: both of them with two driven wheels, more than half with more. A
## driven wheel in the air counts as off the road. A wheel that isn't driven
## can go off and the slide keeps going.
##
## A held slide keeps its speed, losing slide_scrub a second, and corners up
## to slide_corner times as hard as gripping, so it's quicker round a hairpin
## than braking for it, but the longer it's held the more it loses, so it's
## slower round a gentle bend.
const SLIDE_SPEED := 6.0
const SLIDE_REAR_GRIP := 0.2
static var slide_hold_grip := 0.5
const SLIDE_RECOVER := 0.4
## How far the tail's held out, from the least steering into the bend to full.
const SLIDE_ANGLE := [deg_to_rad(15.0), deg_to_rad(32.0)]
## How hard the angle's held, per second.
const SLIDE_HOLD := 7.0
## How long steering straight (or the other way) can last before the slide
## ends, so the thumb can wobble.
const SLIDE_LET_GO := 0.2
## How far into the bend the front wheels point, past the way it's going,
## while a slide's held.
const SLIDE_FRONT := deg_to_rad(8.0)
static var slide_corner := 1.3
static var slide_scrub := 1.0
## How fast a held slide gets back to its speed when the tires drag it down.
const SLIDE_CARRY := 10.0
## Once it's going, a slide keeps going down to this speed.
const SLIDE_KEEP_SPEED := 4.0
static var slide_brake := 1.0
## A slide held on the gas charges a boost, given when it's finished by
## straightening up. It reaches level 1, 2 and 3 (blue, orange, purple) once
## held SLIDE_LEVELS seconds, and the boost grows steadily with the time held,
## through SLIDE_BOOSTS seconds at each level, and no more past the last.
## Time held is counted in physics steps, so it's the same on every machine.
const SLIDE_LEVELS := [0.6, 1.3, 2.1]
const SLIDE_BOOSTS := [0.6, 1.0, 1.5]
## Scales every slide boost.
static var slide_boost := 1.0
## After a reset the kart drives at RESET_SLOWDOWN power for
## RESET_SLOWDOWN_TIME seconds.
const RESET_SLOWDOWN_TIME := 3.5
const RESET_SLOWDOWN := 0.5
## In deep water it sinks for SINK_TIME seconds before it's reset, through
## the ground to SINK_DEPTH metres under the surface and at least SINK_SPEED
## m/s, while SINK_DRAG (per second) slows it.
const SINK_TIME := 0.8
const SINK_DEPTH := 1.6
const SINK_SPEED := 1.0
const SINK_DRAG := 3.0

const LAYER_WORLD := 1
const LAYER_KARTS := 2
const LAYER_DEBRIS := 4
## Things karts crash into that aren't the track, like fired bricks and
## dropped piles. Wheels don't ride on them.
const LAYER_HAZARD := 8
## Loose bricks knocked off the scenery (see WorldDamage). Karts push them
## about, and wheels don't ride on them.
const LAYER_RUBBLE := 16
## How fast a kart has to be going into scenery to break it, in metres a
## second, how much of its speed it keeps going through something small it
## broke, and how soon after a break it can break something else.
const BREAK_SPEED := 7.0
const PLOUGH := 0.7
const BREAK_EVERY := 0.25

# Power-ups (see Powerups).
const TURBO_TIME := 1.6
const BIG_TURBO_TIME := 2.8
## Each of a triple turbo's three goes.
const TRIPLE_TURBO_TIME := 1.2
const TURBO_FORCE := 1000.0
const TURBO_TOP_SPEED := 1.3 # how much further past its usual top speed a turbo can push
## A shockwave shoves karts this far away from it, up to this hard (as a
## change in speed, in m/s) nearest, and closer than KNOCK_REACH knocks a
## part loose. The hop is extra upward speed, in m/s.
const SHOCK_REACH := 12.0
const SHOCK_SHOVE := 16.0
const SHOCK_KNOCK_REACH := 6.0
const SHOCK_HOP := 5.0
## A cannonball knocks this many parts off, this often taking a wheel or the
## steering as one of them, and shoves the kart this hard (m/s) along the ball
## with this hop.
const CANNON_PARTS := 3
const CANNON_WHEEL_CHANCE := 0.5
const CANNON_SHOVE := 14.0
const CANNON_HOP := 4.0
## A homing brick knocks one part off, this often a wheel.
const HOMING_WHEEL_CHANCE := 0.75
## A train knocks this many parts off, sometimes a wheel or the steering, and
## shoves the kart this hard (m/s) off the rails, along with the train, and up.
const TRAIN_PARTS := 2
const TRAIN_WHEEL_CHANCE := 0.25
const TRAIN_SHOVE := 14.0
const TRAIN_ALONG := 8.0
const TRAIN_HOP := 5.0
## The first wheel onto a spike trap faster than this pops, spike_pop_chance
## of the time, and no other wheel can pop for SPIKE_EVERY seconds, so a kart
## loses one tire a trap at most.
const SPIKE_SPEED := 10.0
const SPIKE_EVERY := 1.0
const SHIELD_TIME := 4.0
## How far the bubble reaches. A brick or trap inside it is shoved aside, and
## one a little further out is ignored so the kart meets it already clear.
const SHIELD_REACH := 2.6
const SHIELD_LOOK := 4.6
## How hard a brick is thrown, in m/s, and the extra upward speed so it tumbles
## and lands instead of sliding along under the kart.
const SHIELD_SHOVE := 7.0
const SHIELD_HOP := 1.2
## How long a ghost goes through karts, bricks and traps, after a ghost
## power-up or a reset.
const GHOST_TIME := 3.0
const RESET_GHOST_TIME := 3.0
## A ghost and its driver fade to half see-through over this many seconds at
## the start, and back at the end.
const GHOST_FADE := 0.35
## A ghost that ran out of time inside another kart keeps this much ghost time
## and checks again each step. Only karts this close (metres) are checked.
const GHOST_WAIT := 0.05
const OVERLAP_RANGE := 8.0
const GHOST_SEE_THROUGH := 0.5
## Lightning takes this share of a kart's speed off at once, then slows it
## for ZAP_TIME seconds: it keeps ZAP_DRIVE of its push and can't drive past
## ZAP_TOP of its top speed. Its user gets a ZAP_BURST second boost.
const ZAP_CUT := 0.25
const ZAP_TIME := 4.0
const ZAP_DRIVE := 0.25
const ZAP_TOP := 0.7
const ZAP_BURST := 1.0
## Push fades to nothing over this share of top speed below the zapped cap.
const ZAP_FADE := 0.05
## A repair kit gives a boost after it repairs, or a turbo with nothing to
## repair.
const REPAIR_BURST := 1.0
## Off a marble patch, a kart's tires keep marbles in them for this many
## seconds, starting at this much of their grip and easing back.
const MARBLE_STICK := 2.5
const MARBLE_AFTER_GRIP := 0.35
## Slowing on a marble patch with every wheel on it, in m/s², less with fewer.
const MARBLE_SLOW := 16.0
## How much harder a ram plate hits. A knock from one counts this many times
## over, and a solid one (more than RAM_HIT) knocks a part straight off, since
## a ram usually lands on the chassis and that's too strong to break.
const RAM_KNOCK := 2.5
const RAM_HIT := 250.0
const RAM_EVERY := 0.5
const GADGET_COOLDOWN := 0.6

## A part's knocks add up over a few frames, because one crash lands over
## several physics steps. After that they fade away.
const IMPACT_FADE := 0.5
## Tire stacks give, so a knock against nothing but them counts this much.
const SOFT_KNOCK := 0.35
## Wheels collide through a cylinder a bit smaller than the tire. It only
## touches the ground when the suspension is squashed hard, like a bump stop,
## but it still catches walls from the side.
const WHEEL_BODY := 0.55
## In a puddle as deep as it gets, a tire grips this much of the wet road's,
## and the water holds a wheel back by this much of its load, plus this
## much more for every m/s it's going, less in shallower water. Nothing,
## however slippery, grips less than LEAST_GRIP, except a tire that's
## hydroplaning.
## Slipstream: right behind another kart going the same way, its air drag
## is cut by up to SLIP_MOST, less the further back it is up to SLIP_REACH
## metres from bumper to bumper, and the further to the side up to
## SLIP_WIDE of the kart ahead's width. Below SLIP_SPEED m/s there's none.
const SLIP_MOST := 0.12
const SLIP_REACH := 14.0
const SLIP_WIDE := 1.5
const SLIP_SPEED := 10.0
const WATER_GRIP := 0.8
const WATER_PUSH := 0.033
const WATER_DRAG := 0.033
const LEAST_GRIP := 0.25
## Hydroplaning: a tire in water rides up on it above HYDRO_DEEP m/s in the
## deepest water, rising to HYDRO_SHALLOW in a film, and its grip falls away
## over the next HYDRO_SPAN m/s to HYDRO_GRIP of what it had. It takes
## HYDRO_RISE seconds to ride all the way up, so a short splash barely
## does it, and HYDRO_FALL to come back down.
const HYDRO_DEEP := 16.0
const HYDRO_SHALLOW := 34.0
const HYDRO_SPAN := 4.0
const HYDRO_GRIP := 0.15
const HYDRO_RISE := 0.5
const HYDRO_FALL := 0.15
## In a snow drift as deep as it gets, the grip is this much of the snowy
## road's, and the snow holds a wheel back by this much of its load, plus
## this much more for every m/s it's going. That goes with the square of the
## depth, so a dusting is barely felt. Ploughing into deeper snow takes this
## share of the wheel's speed for going from none to full (also by the
## square), so crossing a drift costs about the same however wide it is,
## and rolling on through it costs less. The snow also pulls a wheel
## sideways toward the drift's middle line by this much of its load, in
## full once the kart's going DRIFT_PULL_SPEED in m/s (see Drifts).
const DRIFT_GRIP := 0.8
const DRIFT_PUSH := 0.03
const DRIFT_DRAG := 0.045
const DRIFT_PLOUGH := 0.35
const DRIFT_PULL := 0.15
const DRIFT_PULL_SPEED := 8.0
## Off the road the ground also drags with speed, so the engine can't hold
## racing speed there the way rolling resistance alone would let you.
const OFFROAD_DRAG := 0.01
## How likely a power-up hit is to take a wheel or the steering, instead of
## only bodywork (see knock_off_a_part()). Tests set it.
static var wheel_knock_chance := 0.2
## How likely a wheel driven fast over spikes is to pop (see SPIKE_SPEED).
## Tests set it.
static var spike_pop_chance := 0.9
## Karts' wheels slide off each other instead of hooking together (see
## _keep_wheels_apart()). Other karts this close, middle to middle, are
## looked at, and wheels this much further apart than touching already
## count. Overlapping more than this share of the way across, they're nose
## to tail and just bump. The push is in metres a second squared for each
## metre of overlap, with a damping on how fast they're closing.
const WHEELS_NEAR := 6.0
const WHEEL_ROOM := 0.12
const WHEEL_SQUARE := 0.7
const WHEEL_PUSH := 60.0
const WHEEL_PUSH_DAMP := 4.0
## On loops and wall rides the road is sticky. With two wheels on it and going
## at least this fast, gravity pulls you toward the road instead of down. Any
## slower and you drop off. Hanging upside down near the top of a loop takes
## more speed than riding a wall.
const STICK_SPEED := 5.0
const STICK_SPEED_OVERHEAD := 9.0
## A short grace period, so a bump that lifts a wheel doesn't drop you.
const STICK_HOLD := 0.4
## While it's sticking, the kart is held flat against the road, or on a wall
## ride it rolls past the road and slides off. These set how hard it's turned
## back and how much its roll and pitch are damped.
const STICK_ALIGN := 90.0
const STICK_ALIGN_DAMP := 13.0
const STICK_PITCH_DAMP := 4.0
## A little extra pull onto sticky road to keep all four wheels planted over
## bumps. On a loop the kart's own speed presses it down far harder than this.
const STICK_PULL := 0.1
## Curbs have ridges this far apart. Each ridge a wheel rolls over kicks it up
## by this much for every m/s, more for small wheels than big ones (KERB_WHEEL
## is the size that gets the kick as it is). Slowly they rumble, and at racing
## speed the wheels skip into the air and lose their grip.
## Wheels this close to the middle of the kart from side to side are in a
## line, like a bike's.
const IN_LINE := 0.2
## How hard a trike, with one wheel in the middle, is held upright, against a
## bike.
const TRIKE_HOLD := 0.8
## How strongly a bike is turned back upright, and how much its rolling is
## damped, and how much of that it keeps in the air.
const HOLD_ALIGN := 140.0
const HOLD_DAMP := 24.0
const HOLD_IN_AIR := 1.0
## In the air a bike levels out front to back too, this much as hard as it
## holds its roll, so it lands on its wheels instead of going over the front.
const AIR_PITCH := 0.5
## Rolled over further than this, a bike has crashed, and isn't held up.
const HOLD_LETS_GO := deg_to_rad(65.0)
## How far a bike leans into a bend, at most, and how quickly. It only leans
## for a real turn: below LEAN_FROM of sideways pull (in g) it stays up, and
## it eases over to MOST_LEAN by LEAN_FULL. The pull is smoothed over about a
## third of a second first, so quick little corrections don't tip it.
const MOST_LEAN := deg_to_rad(42.0)
const LEAN_RATE := 1.4
const LEAN_FROM := 0.3
const LEAN_FULL := 1.1
const LEAN_SMOOTH := 3.0
## A quad stays flat, but its rider leans into the bend this much of the way
## a bike would.
const QUAD_RIDER_LEAN := 0.33
const KERB_RIDGE := 0.6
const KERB_KICK := 0.024
const KERB_WHEEL := 0.3
## The sound each power-up makes when it's used (see sound/fx). The turbos
## sound as boosts (see KartSound).
const GADGET_SOUNDS := {
	"tow": "fx/rope", "wall": "fx/wall", "shockwave": "fx/shockwave", "spikes": "fx/spikes",
	"dropper": "fx/drop", "marbles": "fx/marbles",
	"cannon": "fx/cannon", "homing": "fx/cannon", "repair": "fx/repair", "shield": "fx/shield",
	"ghost": "fx/ghost", "lightning": "fx/lightning",
}


class Wheel:
	var index := 0 # which part of the design this is
	var part: Dictionary
	var rest := Vector3.ZERO # the wheel's centre as built, in kart space
	var radius := 0.3
	var width := 0.25
	var grip := 1.0
	var rolling := 0.015
	## How much of the grip it loses on grass and dirt it keeps anyway.
	var offroad := 0.0
	var steered := false
	var driven := false
	var spring := 0.0
	var damper := 0.0
	var standing_load := 0.0
	## Preload keeps the wheel at its built height with each spring rate.
	var spring_offset := 0.0
	var length := SUSPENSION_TRAVEL # from the top of its travel down to the wheel centre
	var grounded := false
	var load := 0.0
	var spin := 0.0
	## How far it's rolled along curbs, for counting the ridges.
	var kerb_travel := 0.0
	## Where it touched the ground last step, the "surface" it was on and
	## how deep the snow was there, for the tire smoke (see DriftFx).
	var contact := Vector3.ZERO
	var surface := "asphalt"
	var snow := 0.0
	## How deep the water was there, for the spray, and how far it's ridden
	## up on it, 0 to 1 (see HYDRO_RISE).
	var water := 0.0
	var planing := 0.0
	## How deep it's in shallows, which only throws spray: their grip and
	## drag come from the surface, and they never hydroplane.
	var wade := 0.0
	## Whether it was on ground tagged off the road last step.
	var off := false
	var visual: Node3D
	## Its ray down to the road, kept and reused each step.
	var ray: PhysicsRayQueryParameters3D


var design: KartDesign
## Its place on the starting grid, the same on every machine online.
var grid_slot := 0
## How many walls, bricks and traps it's dropped, which seeds how they look.
var drops := 0
## How many cannonballs and homing bricks it's fired, counted the same way.
var shots := 0
## Driven by a person on this device, so a homing brick after it beeps.
var hears_warnings := false
## Who's driving. Their weight goes into the kart, and their model sits in
## the seat holding the steering wheel.
var driver: CharacterDesign
var stats: KartStats
var controls := KartControls.new()
## While locked (before a race starts) the kart holds its brakes on and
## ignores the throttle.
var locked := false
## Where a reset puts the kart, given where it is now. A race points this at
## the nearest bit of track. If it's left empty the kart just flips itself
## upright where it is.
var reset_to: Callable
var wheels: Array[Wheel] = []
## Parts that have broken off, by their index in the design.
var lost := {}

# What the parts add up to, worked out in build().
var power := 0.0
var max_force := 0.0
## Push from jet engines, straight through the middle of the kart.
var thrust := 0.0
var drag_area := 0.0
var lift_area := 0.0

var steer_angle := 0.0
var forward_speed := 0.0
## From the front wheels to the back ones, in metres.
var wheelbase := 1.2
## How hard it's held upright: 1 for a bike, with its wheels in a line, less
## for a trike with one wheel in the middle, and nothing for anything else.
## Bikes and trikes would fall over on their own.
var upright := 0.0
## How far a bike's looks lean into a bend, in radians, right positive. The
## body itself stays upright, so this is only in how it looks, and it's
## worked out from the steering and speed, so remote bikes lean the same.
var lean := 0.0
## How far a quad's rider leans into a bend, in radians, right positive, the
## same way as `lean`. Only the rider tips; the quad stays flat.
var rider_lean := 0.0
## How the weather changes the grip and drag of the ground, and the puddles
## on the road, if any. The race sets them (see Conditions).
var weather_grip := 1.0
var weather_drag := 1.0
## How much of gravity pulls it down once it's off the ground, from the
## course's theme (see Scenery.gravity_of()), 1 everywhere but the Moon. On
## the ground it's always whole, so it grips and steers the same. Things it
## throws and drops fall the same way. The race sets it.
var air_gravity := 1.0
var puddles: Puddles
var drifts: Drifts
## The course's painted ground, for the grip and drag of mud, gravel, sand
## and ice off the road (see PaintedAreas.TYPES). The race sets it.
var paint: PaintedAreas
## Whether its lights are on. The race turns them on when it's dark (see
## Conditions.dark()).
var lights_on := false:
	set(value):
		lights_on = value
		_show_lights()
## Whether its headlights light the road when they're on. The race turns
## this off by day, when the beam hardly shows (see Conditions.beams()).
var beams := true:
	set(value):
		beams = value
		_show_lights()
## Its lamp lenses' material, if it has any lights, and whether they're
## showing the brake.
var _lamps: ShaderMaterial
var _pool: HeadlightPool
var _braking_shown := false
## The sideways pull it's leaning for, smoothed (see LEAN_FROM).
var _lean_pull := 0.0
var _looks: Node3D
## Parts that turn with a steered wheel, like a bike's front fork, as
## [node, its basis going straight].
var _turning := []
## Each part's box with its index, for part_at(), and the stats they came
## from, so they're made again when the parts change.
var _part_boxes := []
var _part_boxes_for: KartStats
static var _karts: Array = []
static var _karts_frame := -1
## How far a motorbike's bars look turned (see BARS_SHOWN).
var _bars := 0.0
var _ground_y := 0.0
## How far the front wheels turn at full lock right now (see steer_limit()).
var full_lock := MAX_STEER
## How wide it is (see width()), or -1 until it's worked out again.
var _width := -1.0
## Its nose and tail along z (see bumper_point() and tail_length()), or NAN
## until they're worked out again. Slipstream asks every step.
var _nose := NAN
var _tail := NAN
## Whether the kart is stuck to the road on a loop or a wall ride right now.
var sticking := false
## Which way is up off the road while it's sticking.
var stick_up := Vector3.UP
var _stick_left := 0.0
## How fast the sticky road under the kart is turning over, from how its up
## moved last step, so a kart rolling round a corkscrew is only damped
## against the road and not held back from rolling with it.
var _road_spin := Vector3.ZERO
var _last_stick_up := Vector3.ZERO
## How much of its air drag the slipstream is cutting right now, 0 to
## SLIP_MOST (see _slipstream()).
var slipstream := 0.0

## The power-ups on the two gadget buttons, "" for none, and how many goes
## each has left.
var held: Array[String] = ["", ""]
var held_uses: Array[int] = [0, 0]
## Identifies a new pickup even when a button receives the same kind again.
var held_revision: Array[int] = [0, 0]
## Every power-up picked up this race.
var pickups := 0
var boost_left := 0.0
var ghost_left := 0.0
## The materials swapped for see-through copies while a ghost, each as
## [mesh, surface or -1 for its override, the original, the copy].
var _ghost_looks: Array = []
## See-through copies of materials, by the original, shared between meshes.
var _ghost_copies: Dictionary = {}
## How far a ghost has faded in, 0 to 1.
var _ghost_fade := 0.0
var zapped_left := 0.0
var shield_left := 0.0
## Brick walls and dropped bricks the shield is letting this kart through,
## and the ones it has already shoved so a brick is thrown once.
var _shield_clear: Array = []
var _shield_shoved: Array = []
var _shield_reach: SphereShape3D
## The tow rope it's on the end of, if any (see TowRope).
var tow: TowRope
## A shove from a shockwave, to be added to its speed next step, and a spin.
var _shove := Vector3.ZERO
var _spin := Vector3.ZERO
var _spike_wait := 0.0
## Whether it's sliding right now (see SLIDE_SPEED), whether that's still the
## kick, which way round (1 right, -1 left), and how far into the slide it
## still is, from 1 while sliding down to 0 once it's gripping again.
var sliding := false
var slide_kick := false
var slide_way := 0.0
var slide_amount := 0.0
var _slide_straight := 0.0
var _slide_speed := 0.0
## Current marble grip averaged across the wheels, for the handling assists.
var _marble_grip := 1.0
## Seconds left of marbles stuck in the tires (see MARBLE_STICK).
var _marble_tires := 0.0
## Set by a lightning strike, so the speed's cut in the next physics step.
var _zap_cut := false
## How many physics steps the slide's been held on the gas, past the kick,
## and the boost level that's charged so far, 0 to 3 (see SLIDE_LEVELS).
var _slide_steps := 0
var slide_level := 0
## Whether the driven wheels are off the road (see SLIDE_SPEED).
var _drive_off_road := false
## The boost going now: its level for the colour of the flames (1 to 3, see
## SLIDE_LEVELS), how long it was when it started, and a count of boosts
## started, so the looks can tell a new one from the same one.
var boost_level := 0
var boost_given := 0.0
var boost_count := 0
var _last_flat_velocity := Vector3.ZERO
var _repair_asked := false
var _gadget_held: Array[bool] = [false, false]
var _gadget_wait: Array[float] = [0.0, 0.0]
var _bubble: MeshInstance3D
var _zap: ZapFx
var _steering: SteeringVisual
var _rig: CharacterRig
## The baked meshes of the kart's body (see _bake_body()).
var _body: Array[MeshInstance3D] = []
## For each part on the kart, by index: its own nodes (collision shapes and
## looks that aren't baked), and where its look is in the baked body, so a
## part knocked off goes without building the kart again (see _drop_lost()).
var _part_nodes := {}
var _body_spans := {}
## Where the parts were when the kart was last built, by index, and the baked
## spans of those since knocked off, so a repair can put them back (see
## _restore_lost()).
var _built_at := {}
var _hidden_spans := {}
## Where the headlight pool was made for, as (front, ground).
var _pool_at := Vector2.ZERO
## Which parts are joined to which (see KartDesign.links()), and the design
## that's for.
var _design_links := []
var _links_for: KartDesign
## A kart driven on another device, or the host's AI seen on a player's device.
## It isn't simulated here. It's moved to where its updates say (see NetRace),
## and only its looks, sound and wreckage happen here.
var remote := false:
	set(value):
		remote = value
		freeze_mode = FREEZE_MODE_KINEMATIC
		freeze = value
## How fast a remote kart is going, from its updates, for its wheels and sound.
var remote_velocity := Vector3.ZERO
## What the kart sounds like. It stays when the kart's rebuilt.
var sound: KartSound
## Its tire smoke, sparks and boost flames. It stays too.
var fx: DriftFx
## How much of the kart's weight is on grass or dirt right now, 0 to 1, for
## its rumble.
var rough := 0.0
## How much of it is off the road, 0 to 1. A slide can't start or hold there.
var off_road := 0.0
## A kart the race says is close by, which the driver turns to look at.
var alongside: Kart
var _rammed_wait := 0.0
var slowdown_left := 0.0
## Whether every wheel was on the ground on the road (not off it) last step.
var on_road := false
## Time left sinking in deep water before it's reset (see sink()).
var sinking_left := 0.0
var _sunk := false
var _sink_to := 0.0
## Whether it's said a force or speed came out as nonsense (see _ok()).
var _said_bad := false
## The render layer the driver's head is drawn on (see RaceCamera), or 0.
var head_layer := 0:
	set(value):
		head_layer = value
		if _rig != null:
			_rig.head_layer = value
## How hard the engine pushes compared with usual. The AI's difficulty uses it
## to catch up or ease off (see Difficulty).
var push := 1.0
## Set by the race when a reset is putting the kart back at the run up to a
## loop or a wall ride, so it doesn't get the reset slowdown.
var run_up_reset := false

## How many times it's been reset, up to date before `was_reset` is sent.
var resets := 0
var _reset_held := false
var _reset_asked := false
var _repair_pending := false
var _driven_count := 0
var _steered_count := 0
var _full: KartStats # the kart as built, before anything broke
var _wheel_setup := {} # part index -> [steered, driven, spring, damper, standing load, preload]
var _impact := {} # part index -> recent knocks, in newton seconds
var _breaking: Array[int] = []
var _last_velocity := Vector3.ZERO
var _last_applied := Vector3.ZERO
var _rise_left := MOST_RISE # upward speed it can still pick up from bumps
var _break_wait := 0.0
## The grip the driven wheels had left for driving last step, for each
## newton of weight they carry standing still, taking the one with least.
var _drive_room := INF


func _init() -> void:
	# The crowd looks for karts to cheer at (see Crowd).
	add_to_group("karts")
	collision_layer = LAYER_KARTS
	collision_mask = LAYER_WORLD | LAYER_KARTS | LAYER_HAZARD | LAYER_RUBBLE
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	continuous_cd = true
	can_sleep = false
	angular_damp = 0.5
	contact_monitor = true
	max_contacts_reported = 16
	# Slippery plastic, so when the body scrapes the road or a wall it slides
	# instead of grinding to a halt.
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.3


## Builds the whole kart. The wheels' jobs and springs are set up from the
## complete kart and stay the same when parts break off, so a kart that loses a
## wheel sags onto that corner.
func build(new_design: KartDesign, who: CharacterDesign = null) -> void:
	driver = who
	design = new_design
	_links_for = null
	lost.clear()
	_impact.clear()
	_breaking.clear()
	_full = KartStats.compute(design, {}, null, _driver_mass())
	_wheel_setup.clear()
	# Ready for when parts break off.
	_links()

	var com := _full.center_of_mass
	var steered := []
	var driven := []
	for info in _full.wheels:
		if info.centre.z < com.z - 0.05:
			steered.append(info.index)
		elif info.centre.z > com.z + 0.05:
			driven.append(info.index)
	# Each spring is tuned for the weight its own wheel carries, so the kart
	# sits level with every wheel where it was built, halfway through its
	# travel, however the weight is spread.
	var shares := _weight_shares(_full)
	for n in _full.wheels.size():
		var info: KartStats.PartInfo = _full.wheels[n]
		var share: float = shares[n] * _full.mass
		var spring := share * KartStats.gravity() / SUSPENSION_TRAVEL
		var standing := spring * SUSPENSION_TRAVEL
		var stiffness: float = SUSPENSION_STIFFNESS[KartDesign.suspension_of(design.parts[info.index])]
		var spring_offset := spring * (1.0 - stiffness) * SUSPENSION_TRAVEL
		spring *= stiffness
		# A kart with only one axle steers and drives with it. A quad drives
		# all four wheels, since its light back end can't grip enough alone.
		var steers := steered.is_empty() or steered.has(info.index)
		var drives := driven.is_empty() or driven.has(info.index) or _full.is_quad()
		_wheel_setup[info.index] = [steers, drives, spring, 2.0 * SUSPENSION_DAMPING * sqrt(spring * share), standing, spring_offset]
	upright = 0.0
	var in_line := _full.wheels.filter(func(info: KartStats.PartInfo) -> bool: return absf(info.centre.x - com.x) < IN_LINE).size()
	if _full.wheels.size() >= 2 and in_line == _full.wheels.size():
		upright = 1.0
	elif _full.wheels.size() == 3 and in_line == 1:
		upright = TRIKE_HOLD
	var front := _average_z(_full.wheels, steered)
	var back := _average_z(_full.wheels, driven)
	if not steered.is_empty() and not driven.is_empty() and back - front > 0.2:
		wheelbase = back - front
	_assemble()


static func _average_z(infos: Array, indices: Array) -> float:
	var total := 0.0
	for info in infos:
		if indices.has(info.index):
			total += info.centre.z
	return total / maxf(indices.size(), 1)


## How far the front wheels turn at full lock at this speed, in radians. At low
## speed it's MAX_STEER. Faster, the tires run out of grip at a smaller angle,
## so full lock stops just past that point and the whole stick means something
## at any speed.
##
## `slide` is how far the kart is going sideways from where it's pointing, when
## you're steering into it. Full lock gets that much extra for a real slide, so
## you can catch it, but nothing for the small slide of a hard corner.
func steer_limit(speed: float, slide := 0.0) -> float:
	var limit := MAX_STEER * lerpf(1.0, HIGH_SPEED_STEER, clampf(speed / 28.0, 0.0, 1.0))
	if speed > 1.0 and stats != null:
		var grip := stats.cornering() * KartStats.gravity() * SLIDE_MARGIN
		var catch_slide := maxf(absf(slide) - SMALL_SLIDE, 0.0)
		limit = minf(limit, atan(wheelbase * grip / (speed * speed)) + catch_slide)
	return limit


## How much of the kart's weight each wheel carries standing still, as
## fractions that add up to one. The loads have to hold the kart up and
## balance around its centre of mass both ways, and of all the ways to do
## that this is the most even one. No wheel is ever left carrying nothing.
static func _weight_shares(full: KartStats) -> Array[float]:
	var n := full.wheels.size()
	var out: Array[float] = []
	if n == 0:
		return out
	var com := full.center_of_mass
	# The rows of the balance are the total, then the moments along z and x.
	var rows := [[], [], []]
	for info in full.wheels:
		rows[0].append(1.0)
		rows[1].append(info.centre.z - com.z)
		rows[2].append(info.centre.x - com.x)
	var target := Vector3(1.0, 0.0, 0.0)
	# The minimum norm answer is loads = Aᵀ (A Aᵀ)⁻¹ b.
	var m := Basis()
	for r in 3:
		for c in 3:
			var dot := 0.0
			for k in n:
				dot += rows[r][k] * rows[c][k]
			m[c][r] = dot
	var y := Vector3.ZERO
	if absf(m.determinant()) >= 1e-6:
		y = m.inverse() * target
	else:
		# With the wheels all in a line, like a bike's, only the total and
		# the balance front to back can be met.
		var det := m[0][0] * m[1][1] - m[1][0] * m[0][1]
		if absf(det) < 1e-6:
			for k in n:
				out.append(1.0 / n)
			return out
		y = Vector3(m[1][1], -m[0][1], 0.0) / det
	var total := 0.0
	for k in n:
		var share := maxf(rows[0][k] * y.x + rows[1][k] * y.y + rows[2][k] * y.z, 0.05 / n)
		out.append(share)
		total += share
	for k in n:
		out[k] /= total
	return out


## Puts together whatever parts are still on.
func _assemble() -> void:
	if sound == null:
		sound = KartSound.new(self)
		add_child(sound)
	if fx == null:
		fx = DriftFx.new(self)
		add_child(fx)
	for child in get_children():
		if child == _bubble or child == sound or child == _zap or child == fx:
			continue
		remove_child(child)
		child.queue_free()
	wheels.clear()
	_steering = null
	_rig = null
	_turning.clear()
	_part_nodes.clear()
	_body_spans.clear()
	_built_at.clear()
	_hidden_spans.clear()
	# Everything you see goes in here, so a bike can lean it.
	_looks = Node3D.new()
	add_child(_looks)

	stats = KartStats.compute(design, lost, _full.origin_cell, _driver_mass())
	_width = -1.0
	_nose = NAN
	_tail = NAN
	power = stats.power
	max_force = stats.max_force
	thrust = stats.thrust
	drag_area = stats.drag_area
	lift_area = stats.lift_area

	# Everything but the wheels and steering is drawn as one mesh.
	var looks: Array[Node3D] = []
	var look_parts: Array[int] = []
	for info in stats.parts:
		_built_at[info.index] = Transform3D(info.basis, info.centre)
		if info.def.kind == "wheel":
			wheels.append(_add_wheel(info))
			continue
		_add_bodies(info)
		var look := PartVisuals.make_turned(info.def, info.extent, info.basis)
		look.position = info.centre
		if not _add_loose_look(info, look):
			looks.append(look)
			look_parts.append(info.index)
	_lamps = null
	_body.clear()
	_bake_body(looks, look_parts)
	# Lamps on the parts that turn, like a bike's fork, which aren't baked in.
	for lamp in _looks.find_children("*", "MeshInstance3D", true, false):
		if lamp.has_meta("light"):
			if _lamps == null:
				_lamps = KartMesh.material("lamp").duplicate()
			lamp.material_override = _lamps
	_show_lights()

	if stats.has_seat:
		_rig = CharacterRig.new(driver if driver != null else default_driver(), true)
		_rig.recline = stats.recline
		_rig.astride = stats.astride
		_rig.feet_forward = stats.feet_forward
		_rig.head_layer = head_layer
		_rig.lively = true
		_rig.position = stats.seat_top
		_looks.add_child(_rig)
		# The driver takes hits too, so a rollover lands on something.
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.4, 0.7, 0.3)
		shape.shape = box
		shape.position = stats.seat_top + Vector3(0.0, 0.4, 0.0)
		add_child(shape)

	_ground_y = 0.0
	for w in wheels:
		_ground_y = minf(_ground_y, w.rest.y - w.radius)
	# Headlights throw light on the road ahead.
	_pool = null
	if stats.parts.any(func(info: KartStats.PartInfo) -> bool: return info.def.get("light", "") == "head"):
		_pool_at = Vector2(bumper_point().z, _ground_y)
		_pool = HeadlightPool.new(_pool_at.x, _pool_at.y)
		_looks.add_child(_pool)
		_show_lights()
	sound.refit(stats)
	mass = maxf(stats.mass, 1.0)
	center_of_mass = stats.center_of_mass
	_driven_count = 0
	_steered_count = 0
	for w in wheels:
		if w.driven:
			_driven_count += 1
		if w.steered:
			_steered_count += 1
	if ghost_left > 0.0:
		_find_ghost_looks()


## Makes the wheel for this part, with its look and collision ball.
func _add_wheel(info: KartStats.PartInfo) -> Wheel:
	var w := Wheel.new()
	w.index = info.index
	w.part = info.def
	w.rest = info.centre
	w.radius = info.def.get("radius", 0.3)
	w.width = info.def.get("width", 0.25)
	w.grip = info.def.get("grip", 1.0)
	w.rolling = info.def.get("rolling", 0.015)
	w.offroad = info.def.get("offroad", 0.0)
	var setup: Array = _wheel_setup[info.index]
	w.steered = setup[0]
	w.driven = setup[1]
	w.spring = setup[2]
	w.damper = setup[3]
	w.standing_load = setup[4]
	w.spring_offset = setup[5]
	w.visual = PartVisuals.make_wheel(info.def, info.basis)
	w.visual.position = info.centre
	_looks.add_child(w.visual)
	var body := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = w.radius * WHEEL_BODY
	body.shape = ball
	body.position = info.centre
	add_child(body)
	_part_nodes[info.index] = [w.visual, body]
	return w


## Adds a part's look that moves by itself, a fork that turns with its wheel
## or a steering wheel, to the kart. False for any other look, which goes in
## the baked body.
func _add_loose_look(info: KartStats.PartInfo, look: Node3D) -> bool:
	var at_axle: bool = info.def.get("steers_at_axle", false)
	var wheel := _nearby_steered_wheel(info) if at_axle or info.def.get("steers", false) else null
	if wheel != null:
		_looks.add_child(look)
		# It turns about its wheel's centre. A wing or guard also rides up and
		# down with the wheel so it stays over the tire; a fork holds the axle
		# and stays put while the wheel moves in it.
		var holds_axle: bool = info.def.get("connectors", []).any(func(c: Dictionary) -> bool: return c.type == "axle")
		_turning.append([look, look.transform, wheel.centre, -1 if holds_axle else wheel.index])
	elif look is SteeringVisual:
		_looks.add_child(look)
		if _steering == null:
			_steering = look
	else:
		return false
	_part_nodes[info.index].append(look)
	return true


## Bakes these part looks, of these parts, into the kart's body and frees
## them.
func _bake_body(looks: Array[Node3D], parts: Array[int]) -> void:
	for node in _body:
		node.queue_free()
	_body.clear()
	if looks.is_empty():
		return
	var spans := []
	var baked := KartMesh.bake(looks, spans)
	for i in parts.size():
		_body_spans[parts[i]] = spans[i]
	_looks.add_child(baked)
	_body.append(baked)
	# Its own lamp lenses, so its lights go on and off by themselves.
	for i in baked.mesh.get_surface_count():
		if baked.mesh.surface_get_material(i) == KartMesh.material("lamp"):
			if _lamps == null:
				_lamps = KartMesh.material("lamp").duplicate()
			baked.set_surface_override_material(i, _lamps)
	for look in looks:
		look.free()


## Racing uses a convex hull where supplied, or boxes for each solid bit
## of a part with gaps, like a motorbike's fork.
func _add_bodies(info: KartStats.PartInfo) -> void:
	if info.def.has("racing_hull"):
		var middle := PartCatalog.fine_size(info.def.id) * 0.5
		var points := PackedVector3Array()
		for point in info.def.racing_hull:
			points.append((point - middle) * Grid.FINE)
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		var shape := CollisionShape3D.new()
		shape.shape = hull
		shape.transform = Transform3D(info.basis, info.centre)
		add_child(shape)
		_part_nodes[info.index] = [shape]
		return
	var boxes: Array[AABB] = []
	if info.def.has("solids"):
		var middle := PartCatalog.fine_size(info.def.id) * 0.5
		for solid in info.def.solids:
			var b: AABB = Transform3D(info.basis, Vector3.ZERO) * AABB((solid as AABB).position - middle, (solid as AABB).size)
			boxes.append(AABB(info.centre + b.position * Grid.FINE, b.size * Grid.FINE))
	else:
		boxes.append(AABB(info.centre - info.extent * 0.5, info.extent))
	_part_nodes[info.index] = []
	for b in boxes:
		if b.size.x < 0.01 or b.size.y < 0.01 or b.size.z < 0.01:
			continue
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = b.size
		shape.shape = box
		shape.position = b.get_center()
		add_child(shape)
		_part_nodes[info.index].append(shape)


## The wheel nearest this part, if it steers.
func _nearby_steered_wheel(part: KartStats.PartInfo) -> KartStats.PartInfo:
	var nearest: KartStats.PartInfo = null
	for info in stats.wheels:
		if nearest == null or info.centre.distance_to(part.centre) < nearest.centre.distance_to(part.centre):
			nearest = info
	return nearest if nearest != null and _wheel_setup.has(nearest.index) and _wheel_setup[nearest.index][0] else null


## Where the driver's eyes are, in world space, for a first person camera.
func eye_point() -> Vector3:
	if _rig != null and _rig.is_inside_tree():
		return _rig.eye_point()
	return to_global(stats.seat_top + Vector3.UP * 0.6 if stats != null else Vector3.UP)


## Just in front of the nose of the kart and low down, in the kart's space,
## for a bumper camera.
func bumper_point() -> Vector3:
	if is_nan(_nose):
		_nose = 0.0
		if stats != null:
			for info in stats.parts:
				_nose = minf(_nose, info.centre.z - info.extent.z * 0.5)
	return Vector3(0.0, 0.3, _nose - 0.05)


## The same just behind its tail, for the bumper camera looking back.
func rear_bumper_point() -> Vector3:
	var back := 0.0
	if stats != null:
		for info in stats.parts:
			back = maxf(back, info.centre.z + info.extent.z * 0.5)
	return Vector3(0.0, 0.3, back + 0.05)


## Just outside the windshield, at the driver's eye height, in the kart's
## space, for the hood camera.
func hood_point() -> Vector3:
	var height := 0.7
	var front := bumper_point().z + 0.2
	if stats != null:
		var eye := stats.seat_top + CharacterRig.rest_eye(stats.recline, stats.astride)
		height = eye.y
		var seat_z := stats.seat_top.z
		var glass_z := seat_z
		var found := false
		for info in stats.parts:
			if info.def.kind == "wheel":
				continue
			var z0: float = info.centre.z - info.extent.z * 0.5
			var z1: float = info.centre.z + info.extent.z * 0.5
			var top: float = info.centre.y + info.extent.y * 0.5
			if z1 < seat_z + 0.1 and top > height - 0.25:
				found = true
				glass_z = minf(glass_z, z0)
		if found:
			front = glass_z - 0.08
	return Vector3(0.0, height, front)


## The same height at the tail, behind wings and anything else in the way,
## for the hood camera looking back.
func rear_hood_point() -> Vector3:
	return Vector3(0.0, hood_point().y, rear_bumper_point().z + 0.05)


## Every kart in the race, fetched once a physics step for all of them.
func _all_karts() -> Array:
	var frame := Engine.get_physics_frames()
	if frame != _karts_frame:
		_karts_frame = frame
		_karts = get_tree().get_nodes_in_group("karts")
	return _karts


## How much of its air drag to cut for the slipstream of the kart closest
## in front, 0 to SLIP_MOST. That kart has to be going the same way at
## much the same speed or faster, so a kart it's catching quickly gives
## little. Works off what every device sees, so it works online too.
func _slipstream(state: PhysicsDirectBodyState3D) -> float:
	if ghost_left > 0.0 or not is_inside_tree():
		return 0.0
	var forward := -state.transform.basis.z
	var going := state.linear_velocity.dot(forward)
	if going < SLIP_SPEED:
		return 0.0
	var front := maxf(-bumper_point().z, 0.5)
	var best := 0.0
	for body in _all_karts():
		if body == self or not is_instance_valid(body):
			continue
		var other: Kart = body
		if other.ghost_left > 0.0:
			continue
		var gap: Vector3 = other.global_position - state.transform.origin
		if gap.length_squared() > (SLIP_REACH + 10.0) * (SLIP_REACH + 10.0):
			continue
		var ahead := gap.dot(forward) - front - other.tail_length()
		if ahead < -0.5 or ahead > SLIP_REACH:
			continue
		var side := absf(gap.dot(state.transform.basis.x)) / (other.width() * SLIP_WIDE)
		if side >= 1.0 or absf(gap.dot(state.transform.basis.y)) > 2.0:
			continue
		var velocity: Vector3 = other.remote_velocity if other.remote else other.linear_velocity
		if (-other.global_basis.z).dot(forward) < 0.9 or velocity.dot(forward) < going - 4.0:
			continue
		var near := 1.0 - clampf(ahead, 0.0, SLIP_REACH) / SLIP_REACH
		best = maxf(best, near * (1.0 - side * side))
	return SLIP_MOST * best


## Pushes the kart sideways away from any other kart whose wheels are about
## to meet its own while they're only partly side by side, which is how
## wheels hook together. The push grows the further they overlap, so the
## wheels slide past each other instead. Two karts squarely nose to tail are
## left to bump. Each kart only moves itself, so it works online too.
## Returns the force.
func _keep_wheels_apart(state: PhysicsDirectBodyState3D) -> Vector3:
	if remote or ghost_left > 0.0 or wheels.is_empty():
		return Vector3.ZERO
	var me := state.transform
	var right := me.basis.x.normalized()
	var forward := -me.basis.z.normalized()
	var push := 0.0
	for other in _all_karts():
		if other == self or not is_instance_valid(other) or other.ghost_left > 0.0 or other.wheels.is_empty():
			continue
		var apart: Vector3 = other.global_position - me.origin
		if apart.length_squared() > WHEELS_NEAR * WHEELS_NEAR:
			continue
		var place: Transform3D = other.global_transform
		var their_wheels: Array[Wheel] = other.wheels
		for mine in wheels:
			var at: Vector3 = me * mine.rest
			for theirs in their_wheels:
				var gap: Vector3 = place * theirs.rest - at
				var along := absf(gap.dot(forward))
				var across := gap.dot(right)
				var reach: float = (mine.width + theirs.width) * 0.5 + WHEEL_ROOM
				if along > mine.radius + theirs.radius + WHEEL_ROOM or absf(across) > reach:
					continue
				# Squarely behind each other, it's a bump, not a hook.
				var overlap := reach - absf(across)
				if overlap > reach * WHEEL_SQUARE:
					continue
				push -= signf(across) * overlap
	if push == 0.0:
		return Vector3.ZERO
	# Firmer the further in, and steadied by how fast they're closing.
	var closing := state.linear_velocity.dot(right) * signf(push)
	var force := right * (push * WHEEL_PUSH - minf(closing, 0.0) * WHEEL_PUSH_DAMP * signf(push)) * mass
	state.apply_central_force(_ok(force))
	return force


## How wide the kart is, in metres, wheels and all.
func width() -> float:
	# The AI asks for every kart's width each step, so it's kept until the
	# parts change.
	if _width < 0.0:
		var most := 0.0
		if stats != null:
			for info in stats.parts:
				most = maxf(most, absf(info.centre.x) + info.extent.x * 0.5)
		_width = most * 2.0 if most > 0.0 else 2.0
	return _width


## How far the back of the kart is behind its middle, in metres, for the chase
## cameras.
func tail_length() -> float:
	if is_nan(_tail):
		_tail = 0.0
		if stats != null:
			for info in stats.parts:
				_tail = maxf(_tail, info.centre.z + info.extent.z * 0.5)
	return _tail


## Resets the kart on the next physics step, just as if the driver had
## pressed reset. The race uses this when a kart falls off the track.
func request_reset() -> void:
	_reset_asked = true


## Knocks these parts off, along with anything only held on through them. It's
## its own step so that in a network game the host can decide what broke and
## tell everyone.
func lose_parts(indices: Array[int]) -> void:
	var newly: Array[int] = []
	for i in indices:
		if i < 0 or i >= design.parts.size() or lost.has(i):
			continue
		if PartCatalog.get_part(design.parts[i].id).get("kind", "") == "seat":
			continue
		lost[i] = true
		newly.append(i)
	if newly.is_empty():
		return
	var seat := design.seat_index()
	if seat != -1:
		for i in design.detached_after(lost, seat, _links()):
			lost[i] = true
			newly.append(i)

	# Throw the pieces off from where they were, moving the way that bit of
	# the kart was moving.
	var com := global_transform * center_of_mass
	for info in stats.parts:
		if not newly.has(info.index):
			continue
		var at := global_transform * info.centre
		var piece := Debris.make(info.def, info.extent, Transform3D(global_basis, at), info.basis)
		piece.linear_velocity = linear_velocity + angular_velocity.cross(at - com)
		piece.angular_velocity = angular_velocity
		piece.gravity_scale = air_gravity
		get_parent().add_child(piece)

	var keep_linear := linear_velocity
	var keep_angular := angular_velocity
	if not _drop_lost(newly):
		_assemble()
	linear_velocity = keep_linear
	angular_velocity = keep_angular
	react("surprised", 1.2)
	Sounds.play_at("fx/bricks", sound)
	parts_lost.emit(newly)


## Which parts of the design are joined to which, worked out once for it.
func _links() -> Array:
	if _links_for != design or _design_links.size() != design.parts.size():
		_design_links = design.links()
		_links_for = design
	return _design_links


## Takes these lost parts off as they are, without building the kart again:
## their collision shapes and looks go and their bit of the baked body is
## hidden, then everything worked out from the parts left is updated as
## _assemble() does. False when it can't, and the kart has to be built again.
func _drop_lost(newly: Array[int]) -> bool:
	if _looks == null or stats == null or _body.size() > 1:
		return false
	for i in newly:
		if not _part_nodes.has(i) and not _body_spans.has(i):
			return false
	var now := KartStats.compute(design, lost, _full.origin_cell, _driver_mass())
	# The driver sits on the seat, which never comes off, so that stays put.
	if now.has_seat != stats.has_seat or now.seat_top != stats.seat_top or now.recline != stats.recline or now.astride != stats.astride or now.feet_forward != stats.feet_forward:
		return false
	# The parts left have to be where they were built, for the baked body.
	var was := {}
	for info in stats.parts:
		was[info.index] = info
	for info in now.parts:
		if not was.has(info.index) or was[info.index].centre != info.centre or was[info.index].basis != info.basis:
			return false
	stats = now
	var gone := {}
	for i in newly:
		for node: Node in _part_nodes.get(i, []):
			gone[node] = true
			node.get_parent().remove_child(node)
			node.queue_free()
		_part_nodes.erase(i)
		if _body_spans.has(i):
			for span: Array in _body_spans[i]:
				KartMesh.hide_span(_body[0].mesh, span[0], span[1], span[2])
			_hidden_spans[i] = _body_spans[i]
		_body_spans.erase(i)
	for n in range(wheels.size() - 1, -1, -1):
		if newly.has(wheels[n].index):
			wheels.remove_at(n)
	_turning = _turning.filter(func(turning: Array) -> bool: return not gone.has(turning[0]))
	_ghost_looks = _ghost_looks.filter(func(look: Array) -> bool: return not gone.has(look[0]))
	if gone.has(_steering):
		# The next steering left takes over, as it would on a kart built
		# without the lost one.
		_steering = null
		for info in stats.parts:
			for node: Node in _part_nodes.get(info.index, []):
				if _steering == null and node is SteeringVisual:
					_steering = node
	_refit()
	return true


## Puts every lost part back on as it was built, without building the kart
## again: their collision shapes, wheels and loose looks are made and their
## spans of the baked body drawn again, then everything worked out from the
## parts is updated as _assemble() does. Only for parts taken off by
## _drop_lost() since the kart was built. False when it can't.
func _restore_lost() -> bool:
	if _looks == null or stats == null or _body.size() > 1:
		return false
	# With nothing lost it's the whole kart, worked out when it was built.
	var now := _full
	if now.has_seat != stats.has_seat or now.seat_top != stats.seat_top or now.recline != stats.recline or now.astride != stats.astride or now.feet_forward != stats.feet_forward:
		return false
	var on := {}
	for info in stats.parts:
		on[info.index] = true
	for info in now.parts:
		if not _built_at.has(info.index) or _built_at[info.index] != Transform3D(info.basis, info.centre):
			return false
	stats = now
	var had := {}
	for w in wheels:
		had[w.index] = w
	var turning := {}
	for turn in _turning:
		turning[turn[0]] = turn
	wheels.clear()
	_turning.clear()
	_steering = null
	var added: Array[Node] = []
	for info in stats.parts:
		if on.has(info.index):
			if had.has(info.index):
				wheels.append(had[info.index])
			for node: Node in _part_nodes.get(info.index, []):
				if turning.has(node):
					_turning.append(turning[node])
				elif _steering == null and node is SteeringVisual:
					_steering = node
			continue
		if info.def.kind == "wheel":
			var w := _add_wheel(info)
			wheels.append(w)
			added.append(w.visual)
			continue
		_add_bodies(info)
		if _hidden_spans.has(info.index):
			for span: Array in _hidden_spans[info.index]:
				KartMesh.show_span(_body[0].mesh, span[0], span[1], span[2])
			_body_spans[info.index] = _hidden_spans[info.index]
			_hidden_spans.erase(info.index)
			continue
		var look := PartVisuals.make_turned(info.def, info.extent, info.basis)
		look.position = info.centre
		if _add_loose_look(info, look):
			added.append(look)
			# Lamps on it light with the rest.
			for lamp in look.find_children("*", "MeshInstance3D", true, false):
				if lamp.has_meta("light"):
					if _lamps == null:
						_lamps = KartMesh.material("lamp").duplicate()
					lamp.material_override = _lamps
		else:
			# A baked part always has a span, so this one had nothing to draw.
			look.free()
			_body_spans[info.index] = []
	if ghost_left > 0.0:
		for node in added:
			_add_ghost_looks(node)
	_refit()
	return true


## Updates everything worked out from the parts on the kart, after some came
## off or went back on, as _assemble() does.
func _refit() -> void:
	_width = -1.0
	_nose = NAN
	_tail = NAN
	power = stats.power
	max_force = stats.max_force
	thrust = stats.thrust
	drag_area = stats.drag_area
	lift_area = stats.lift_area
	_ground_y = 0.0
	for w in wheels:
		_ground_y = minf(_ground_y, w.rest.y - w.radius)
	var lit := stats.parts.any(func(info: KartStats.PartInfo) -> bool: return info.def.get("light", "") == "head")
	var at := Vector2(bumper_point().z, _ground_y)
	if _pool != null and (not lit or at != _pool_at):
		_pool.get_parent().remove_child(_pool)
		_pool.queue_free()
		_pool = null
	if lit and _pool == null:
		_pool_at = at
		_pool = HeadlightPool.new(at.x, at.y)
		_looks.add_child(_pool)
		if ghost_left > 0.0:
			_add_ghost_looks(_pool)
	_show_lights()
	sound.refit(stats)
	mass = maxf(stats.mass, 1.0)
	center_of_mass = stats.center_of_mass
	_driven_count = 0
	_steered_count = 0
	for w in wheels:
		if w.driven:
			_driven_count += 1
		if w.steered:
			_steered_count += 1


func _physics_process(delta: float) -> void:
	_ghost_tick(delta)
	if remote:
		# Only the shield's bubble shows, from the kart's updates.
		shield_left = maxf(shield_left - delta, 0.0)
		if _bubble != null:
			_bubble.visible = shield_left > 0.0
		_shield_blocks()
		return
	zapped_left = maxf(zapped_left - delta, 0.0)
	boost_left = maxf(boost_left - delta, 0.0)
	_rammed_wait = maxf(_rammed_wait - delta, 0.0)
	shield_left = maxf(shield_left - delta, 0.0)
	for slot in 2:
		_gadget_wait[slot] = maxf(_gadget_wait[slot] - delta, 0.0)
	for slot in 2:
		var pressed: bool = controls.gadget[slot] if slot < controls.gadget.size() else false
		if pressed and not _gadget_held[slot]:
			use_gadget(slot)
		_gadget_held[slot] = pressed
	if _bubble != null:
		_bubble.visible = shield_left > 0.0

	if _repair_asked:
		# A repair kit puts everything back on with no slowdown, then gives a
		# short boost, or a turbo when there was nothing to repair.
		_repair_asked = false
		var had_lost := not lost.is_empty()
		repair_now()
		if had_lost:
			start_boost(maxf(boost_left, REPAIR_BURST), 1)
		else:
			start_boost(maxf(boost_left, TURBO_TIME), 2)
	elif _repair_pending:
		_repair_pending = false
		repair_now()
	elif not _breaking.is_empty():
		var breaking := _breaking.duplicate()
		_breaking.clear()
		lose_parts(breaking)
	_shield_blocks()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step
	var applied := Vector3.ZERO
	# Sinking, it only slows and drops, then it's reset.
	if sinking_left > 0.0 and not _reset_asked:
		sinking_left = maxf(sinking_left - dt, 0.0)
		if sinking_left > 0.0:
			var flat := state.linear_velocity
			flat.y = 0.0
			var drop := maxf(SINK_SPEED, (state.transform.origin.y - _sink_to) / sinking_left)
			state.linear_velocity = flat * exp(-SINK_DRAG * dt) + Vector3.DOWN * drop
			state.angular_velocity *= exp(-SINK_DRAG * dt)
			# Gravity's added after this, so it's taken back off to hold the
			# sinking speed steady.
			state.apply_central_force(Vector3.UP * KartStats.gravity() * mass)
			_last_velocity = state.linear_velocity
			_last_applied = Vector3.ZERO
			return
		_reset_asked = true
	if (controls.reset and not _reset_held) or _reset_asked:
		_reset_asked = false
		_reset(state)
	_reset_held = controls.reset
	_hold_down(state)
	slowdown_left = maxf(slowdown_left - dt, 0.0)
	# Locked before the start, it brakes and won't drive.
	var held := locked
	_spike_wait = maxf(_spike_wait - dt, 0.0)
	if _shove != Vector3.ZERO:
		state.linear_velocity += _ok(_shove)
		_shove = Vector3.ZERO
	if _zap_cut:
		# Lightning takes a share of its speed along the ground at once.
		_zap_cut = false
		var kart_up := state.transform.basis.y
		var along := state.linear_velocity - kart_up * state.linear_velocity.dot(kart_up)
		state.linear_velocity -= along * ZAP_CUT
	if _spin != Vector3.ZERO:
		state.angular_velocity += _ok(_spin)
		_spin = Vector3.ZERO
	if tow != null and is_instance_valid(tow):
		var pull := tow.pull_on(self)
		state.apply_central_force(_ok(pull))
		applied += pull

	var basis := state.transform.basis
	var up := basis.y
	var origin := state.transform.origin
	var com := origin + state.center_of_mass
	var speed := state.linear_velocity.length()
	forward_speed = state.linear_velocity.dot(-basis.z)

	# If the steering wheel has been knocked off there's no steering. The
	# front wheels just follow along until a reset puts it back.
	var slide := 0.0
	var flat_velocity := state.linear_velocity - up * state.linear_velocity.dot(up)
	if flat_velocity.length() > 2.0:
		# Which way it's going, from where it's pointing. Positive is off to
		# the left.
		var toward := (-basis.z).signed_angle_to(flat_velocity, up)
		# Going backwards isn't a slide, and the extra lock only comes when you
		# steer into the slide. Steering the other way, more lock would only
		# make the tail step out further.
		if absf(toward) < PI * 0.5 and controls.steer * toward < 0.0:
			slide = absf(toward)
	_update_slide(dt)
	full_lock = steer_limit(speed, slide)
	# The front wheels turn all the way while the tail's out.
	if slide_amount > 0.0:
		full_lock = lerpf(full_lock, MAX_STEER, slide_amount)
	var wanted_steer := controls.steer * full_lock if stats.steering != null else 0.0
	# Holding a slide, the driver counter-steers, so the front wheels point
	# the way the kart's going and a little into the bend, the way a real
	# drift's held. Pointed into the bend with the nose, they'd only scrub.
	if sliding and not slide_kick and flat_velocity.length() > 2.0:
		var off := (-basis.z).signed_angle_to(flat_velocity, up)
		var into := clampf(controls.steer * slide_way, 0.0, 1.0)
		wanted_steer = clampf(-off + slide_way * SLIDE_FRONT * into, -MAX_STEER, MAX_STEER)
	# A driver who sits awkwardly or has to reach steers more slowly.
	steer_angle = move_toward(steer_angle, wanted_steer, STEER_RATE * stats.control * MAX_STEER * dt)

	# Engine and brakes. Holding the brake once the kart has stopped reverses.
	var drive := 0.0
	var braking := false
	if held:
		braking = absf(forward_speed) > 0.05
	elif controls.throttle > 0.0:
		drive = controls.throttle * stats.wheel_push(forward_speed) * push
	if slide_kick:
		# The kick locks the back wheels, so nothing drives.
		drive = 0.0
	elif sliding:
		pass
	elif controls.brake > 0.0 and not held:
		if forward_speed > 0.5:
			braking = true
		elif forward_speed > -REVERSE_TOP_SPEED:
			drive -= controls.brake * maxf(max_force, REVERSE_PUSH) * REVERSE_FRACTION
	if slowdown_left > 0.0:
		drive *= RESET_SLOWDOWN
	# Struck by lightning, it pushes less and can't drive past its cap.
	var zap_room := 1.0
	if zapped_left > 0.0:
		var top := stats.top_speed()
		zap_room = clampf((top * ZAP_TOP - forward_speed) / maxf(top * ZAP_FADE, 0.1), 0.0, 1.0)
		drive *= ZAP_DRIVE
		if drive > 0.0:
			drive *= zap_room
	var drive_per_wheel := drive / maxf(_driven_count, 1)

	var space := state.get_space_state()
	var sticky_up := Vector3.ZERO
	var sticky_wheels := 0
	var on_rough := 0
	var on_off := 0
	var on_any := 0
	var drive_off := 0
	var drive_grass := 0
	var room := INF
	var turned := clampf(absf(steer_angle) / maxf(full_lock, 0.001), 0.0, 1.0)
	var share := mass / maxf(wheels.size(), 1)
	var ground_up := Vector3.ZERO
	var popped: Array[int] = []
	var marble_loss := 0.0
	var on_marbles := false
	var marble_wheels := 0
	_marble_tires = maxf(_marble_tires - dt, 0.0)
	# What the ground says about itself, looked up again only when a wheel's on
	# something else than the one before.
	var known: Object = null
	var meta_sticky := false
	var meta_grip := 1.0
	var meta_drag := 1.0
	var meta_off := false
	var meta_trap := ""
	var has_trap := false
	var meta_surface := "asphalt"
	var meta_wade := 0.0
	var meta_kerb := false
	for w in wheels:
		var anchor := state.transform * (w.rest + Vector3.UP * SUSPENSION_TRAVEL)
		var reach := SUSPENSION_TRAVEL * 2.0 + w.radius
		# Wheels only look for the track, never other karts, or a kart in
		# traffic would climb up onto the one beside it.
		if w.ray == null:
			w.ray = PhysicsRayQueryParameters3D.create(anchor, anchor - up * reach, LAYER_WORLD, [get_rid()])
		w.ray.from = anchor
		w.ray.to = anchor - up * reach
		var hit := space.intersect_ray(w.ray)
		if hit.is_empty():
			w.grounded = false
			w.load = 0.0
			w.off = false
			w.water = 0.0
			w.wade = 0.0
			w.planing = 0.0
			# A driven wheel in the air counts as off the road for the slide.
			if w.driven:
				drive_off += 1
			w.length = move_toward(w.length, SUSPENSION_TRAVEL * 2.0, dt)
			continue

		var length := clampf(anchor.distance_to(hit.position) - w.radius, 0.0, SUSPENSION_TRAVEL * 2.0)
		var stretch_rate := (length - w.length) / dt
		w.length = length
		w.grounded = true
		var squash := SUSPENSION_TRAVEL * 2.0 - length
		var bump := maxf(squash - SUSPENSION_TRAVEL * BUMP_START, 0.0) * w.spring * BUMP_STIFFNESS
		var damping := w.damper * (BUMP_DAMPING if bump > 0.0 else 1.0)
		var load := maxf(w.spring * squash + w.spring_offset + bump - damping * stretch_rate, 0.0)
		load = minf(load, w.standing_load * MOST_LOAD)
		w.load = load

		var normal: Vector3 = hit.normal
		ground_up += normal
		var ground: Object = hit.get("collider")
		if ground != null and ground != known:
			known = ground
			meta_sticky = ground.get_meta("sticky", false)
			meta_grip = ground.get_meta("grip", 1.0)
			meta_drag = ground.get_meta("drag", 1.0)
			meta_off = bool(ground.get_meta("offroad", false))
			meta_trap = ground.get_meta("trap", "")
			has_trap = ground.has_meta("trap")
			meta_surface = ground.get_meta("surface", "dirt" if meta_off else "asphalt")
			meta_wade = ground.get_meta("wade", 0.0)
			meta_kerb = ground.get_meta("kerb", false)
		if ground != null and meta_sticky:
			sticky_up += normal
			sticky_wheels += 1
		var contact: Vector3 = hit.position
		var heading := -basis.z
		var side := basis.x
		if w.steered:
			heading = heading.rotated(up, -steer_angle)
			side = side.rotated(up, -steer_angle)
		heading = (heading - normal * heading.dot(normal)).normalized()
		side = (side - normal * side.dot(normal)).normalized()

		var v := state.linear_velocity + state.angular_velocity.cross(contact - com)
		var v_long := v.dot(heading)
		var v_lat := v.dot(side)
		w.spin += v_long / w.radius * dt

		# Tire forces. Sideways the tire tries to stop all slip in one step,
		# and along its heading it drives, brakes and rolls. All of that is
		# capped by the grip this tire has under this load.
		var stop_force := share / dt
		# Sideways, a short bike with its weight in the middle turns about
		# that middle so easily that stopping each wheel's slip in one step
		# would overshoot and set it wagging every step. Its push is held to
		# twice what the wheel's mass against turning could take.
		var arm := (contact - com).cross(side)
		var turning_mass := 1.0 / (1.0 / mass + arm.dot(state.inverse_inertia_tensor * arm))
		var f_lat := -v_lat * minf(share, 2.0 * turning_mass) / dt * 0.5
		var f_long := drive_per_wheel if w.driven else 0.0
		# Grass and dirt grip less and drag more than the road. The ground
		# says how much through its "grip" and "drag" metadata. Off the road
		# (the floor, the hills, a cut infield) is tagged, and slipperier.
		var grip_here := meta_grip if ground != null else 1.0
		var drag_here := meta_drag if ground != null else 1.0
		var off := ground != null and meta_off
		var marbles := ground != null and meta_trap == "marbles"
		# A ghost or a shield drives over a trap as if it isn't there. Spikes
		# hit fast mostly pop the first wheel that runs over them.
		if ground != null and meta_trap == "spikes" and speed > SPIKE_SPEED and _spike_wait <= 0.0 and ghost_left <= 0.0 and shield_left <= 0.0 and not remote:
			_spike_wait = SPIKE_EVERY
			if randf() < spike_pop_chance:
				popped.append(w.index)
		if (ghost_left > 0.0 or shield_left > 0.0) and ground != null and has_trap:
			grip_here = 1.0
			drag_here = 1.0
			marbles = false
		on_any += 1
		if grip_here < 1.0:
			on_rough += 1
		if off:
			on_off += 1
			if w.driven:
				drive_off += 1
				drive_grass += 1
		w.off = off
		w.contact = contact
		w.surface = meta_surface if ground != null else "asphalt"
		# Painted grass, mud, gravel, sand or ice off the road has its own grip
		# and drag. Road always wins, as it isn't tagged offroad.
		if off and paint != null and not paint.is_empty() and not has_trap:
			var painted := paint.kind_at(contact.x, contact.z)
			var info: Dictionary = PaintedAreas.TYPES.get(painted, {})
			if info.has("grip"):
				grip_here = info.grip
				drag_here = info.drag
				w.surface = info.offroad
		w.wade = meta_wade if ground != null else 0.0
		# The weather makes any ground slippier, and a puddle more so. A trap
		# is the same whatever the weather. It never takes a tire below
		# LEAST_GRIP, unless it was already below that in the dry, like
		# slicks on ice.
		var dry_grip := maxf(grip_here, 0.0) if marbles else ground_grip(grip_here, w.offroad)
		var drift := 0.0
		var snow := Vector4.ZERO
		var water := 0.0
		if ground == null or not has_trap:
			water = puddles.factor_at(contact) if puddles != null else 0.0
			snow = drifts.snow_at(contact) if drifts != null else Vector4.ZERO
			drift = snow.w
			grip_here = maxf(grip_here * weather_grip * lerpf(1.0, WATER_GRIP, water) * lerpf(1.0, DRIFT_GRIP, drift), LEAST_GRIP)
			drag_here *= weather_drag
		w.snow = drift
		w.water = water
		# Off-road tread cannot grip the loose marbles underneath it.
		grip_here = dry_grip if marbles else maxf(ground_grip(grip_here, w.offroad), minf(dry_grip, LEAST_GRIP))
		if marbles:
			marble_loss += 1.0 - clampf(grip_here, 0.0, 1.0)
			on_marbles = true
			marble_wheels += 1
		elif _marble_tires > 0.0 and ghost_left <= 0.0 and shield_left <= 0.0:
			# Marbles still in the tires after the patch, easing back to full grip.
			var stuck := lerpf(1.0, MARBLE_AFTER_GRIP, smoothstep(0.0, 1.0, _marble_tires / MARBLE_STICK))
			grip_here *= stuck
			marble_loss += 1.0 - stuck
		var riding := clampf((absf(v_long) - lerpf(HYDRO_SHALLOW, HYDRO_DEEP, water)) / HYDRO_SPAN, 0.0, 1.0) if water > 0.0 else 0.0
		w.planing = move_toward(w.planing, riding, dt / (HYDRO_RISE if riding > w.planing else HYDRO_FALL))
		grip_here *= lerpf(1.0, HYDRO_GRIP, w.planing)
		drag_here = ground_drag(drag_here, w.offroad)
		if ground != null and meta_kerb:
			var ridge := floori(w.kerb_travel / KERB_RIDGE)
			w.kerb_travel += absf(v_long) * dt
			if floori(w.kerb_travel / KERB_RIDGE) != ridge:
				var kick := KERB_KICK * absf(v_long) * KERB_WHEEL / maxf(w.radius, 0.1)
				state.apply_impulse(_ok(normal * share * kick), _ok(contact - origin))
		var resist := w.rolling * load * drag_here
		if off:
			resist += load * maxf(drag_here - 1.0, 0.0) * OFFROAD_DRAG * absf(v_long)
		if braking:
			resist += BRAKE_FORCE * (1.0 if held else controls.brake) / wheels.size()
		elif slide_kick and not w.steered:
			resist += BRAKE_FORCE * slide_brake / maxf(wheels.size() - _steered_count, 1)
		f_long -= signf(v_long) * minf(resist, absf(v_long) * stop_force)
		var most := KartStats.TIRE_FRICTION * maxf(w.grip * grip_here, 0.0) * load
		if slide_amount > 0.0 and not w.steered:
			most *= lerpf(1.0, SLIDE_REAR_GRIP if slide_kick else slide_hold_grip, slide_amount)
		# Traction control. Holding the kart in line comes first and the engine
		# only gets the grip that's left over, so full throttle can't use up
		# the grip the back tires need to hold the tail. With the wheels
		# turned the outside one can push harder, which helps the kart around,
		# but with them straight each pushes as much as the weight it carries
		# standing still, or the kart would keep turning after the stick's let
		# go.
		if drive > 0.0 and w.driven:
			f_lat = clampf(f_lat, -most, most)
			var left_over := sqrt(maxf(most * most - f_lat * f_lat, 0.0))
			var standing := w.standing_load
			room = minf(room, left_over / maxf(standing, 1.0))
			f_long = minf(f_long, lerpf(minf(left_over, _drive_room * standing), left_over, maxf(turned, slide_amount)))
		var tire := Vector2(f_long, f_lat).limit_length(most)

		# A bike's springs push along the bike, through its middle, so they
		# can't tip it over. Balanced on two wheels it would fall over like
		# a pencil on its point, all the faster in the pull of a loop.
		var push := up if upright >= 1.0 else normal
		state.apply_force(_ok(push * load), _ok(contact - origin))
		# Cornering forces act a little below the centre of mass, so it leans
		# but doesn't flip. Driving and braking act right at its height, so it
		# doesn't squat onto its tail pulling away or dive when it brakes.
		var height := (com - contact).dot(up)
		# A bike's are right at its height, since it doesn't lean on its
		# tires and is held upright instead, and a trike's nearly.
		state.apply_force(_ok(side * tire.y), _ok(contact + up * height * lerpf(ROLL_HELP, 1.0, upright) - origin))
		state.apply_force(_ok(heading * tire.x), _ok(contact + up * height - origin))
		applied += push * load + side * tire.y + heading * tire.x
		# The snow holds the wheel back however it's moving, never so hard it
		# would push it back the other way, and pulls it toward the middle,
		# less right by it (see Drifts.snow_at()).
		if drift > 0.0:
			var through := v - normal * v.dot(normal)
			var going := through.length()
			var snow_force := Vector3.ZERO
			if going > 0.01:
				# How much deeper it is here than where the wheel was a step ago.
				var was := drifts.factor_at(contact - through * dt)
				var plough := maxf(drift * drift - was * was, 0.0) * DRIFT_PLOUGH * going / dt * share
				snow_force = -through / going * minf(load * drift * drift * (DRIFT_PUSH + DRIFT_DRAG * going) + plough, going * stop_force)
			snow_force += side * side.dot(Vector3(snow.x, snow.y, snow.z)) * load * DRIFT_PULL * drift * minf(absf(v_long) / DRIFT_PULL_SPEED, 1.0)
			state.apply_force(_ok(snow_force), _ok(contact + up * height - origin))
			applied += snow_force
		# The water holds the wheel back the same way, so a kart with one side
		# in is pulled round toward it.
		if water > 0.0:
			var through := v - normal * v.dot(normal)
			var going := through.length()
			if going > 0.01:
				var water_force := -through / going * minf(load * water * (WATER_PUSH + WATER_DRAG * going), going * stop_force)
				state.apply_force(_ok(water_force), _ok(contact + up * height - origin))
				applied += water_force

	if not popped.is_empty():
		Sounds.play_at("fx/hit", sound)
		lose_parts.call_deferred(popped)
	rough = float(on_rough) / on_any if on_any > 0 else 0.0
	on_road = on_any > 0 and on_any == wheels.size() and on_off == 0
	if on_any > 0:
		off_road = float(on_off) / on_any
		if _driven_count == 0:
			_drive_off_road = on_off * 2 > on_any
		# One drive wheel has to be on the ground off the road, so a hop over a
		# bump with every drive wheel in the air keeps the slide.
		elif drive_grass == 0:
			_drive_off_road = false
		elif _driven_count <= 2:
			_drive_off_road = drive_off >= _driven_count
		else:
			_drive_off_road = drive_off * 2 > _driven_count
	_drive_room = room

	# Sticky road. Gravity already pulls everything down, so this cancels that
	# and pulls toward the road instead.
	var needed := STICK_SPEED if up.y > -0.1 else STICK_SPEED_OVERHEAD
	# A bike only has two wheels, so one on the road is enough.
	if sticky_wheels >= (1 if upright >= 1.0 else 2) and speed > needed:
		stick_up = sticky_up.normalized()
		_stick_left = STICK_HOLD
	else:
		_stick_left = maxf(_stick_left - dt, 0.0)
	sticking = _stick_left > 0.0
	if sticking:
		var g := KartStats.gravity()
		var pull := mass * g * (Vector3.UP - stick_up * (1.0 + STICK_PULL))
		state.apply_central_force(_ok(pull))
		applied += pull
		# Turn the kart to lie flat on the road, damping its roll firmly and
		# its pitch lightly, since on a loop it has to keep pitching over. On a
		# wall ride it needs a little pitch damping, or it bounces off as the
		# road rises.
		if _last_stick_up != Vector3.ZERO:
			_road_spin = _road_spin.lerp(_last_stick_up.cross(stick_up) / dt, 0.3)
		_last_stick_up = stick_up
		var tilt := up.cross(stick_up)
		var forward := -basis.z
		var spin := state.angular_velocity - _road_spin
		var roll := forward * spin.dot(forward)
		var pitch := basis.x * spin.dot(basis.x)
		var want := tilt * STICK_ALIGN - roll * STICK_ALIGN_DAMP - pitch * STICK_PITCH_DAMP
		state.apply_torque(_ok(state.inverse_inertia_tensor.inverse() * want))
	else:
		_road_spin = Vector3.ZERO
		_last_stick_up = Vector3.ZERO

	# On sticky road too, square to the road, since a bike would fall over on
	# the way into a loop.
	if upright > 0.0:
		_hold_upright(state, ground_up)

	applied += _keep_wheels_apart(state)

	# Air drag from everything facing forward, and downforce from any wings.
	var air := 0.5 * KartStats.AIR_DENSITY
	slipstream = _slipstream(state)
	var drag := -state.linear_velocity * speed * air * drag_area * (1.0 - slipstream)
	var downforce := -up * air * lift_area * forward_speed * forward_speed
	state.apply_central_force(_ok(drag))
	state.apply_central_force(_ok(downforce))
	applied += drag + downforce

	# The turbo pushes straight through the middle of the kart like a rocket,
	# so it doesn't use up the back tires' grip.
	var on_ground := on_any > 0
	# With every wheel off the ground and nothing touching, part of gravity is
	# taken back off so it floats (see air_gravity).
	if air_gravity < 1.0 and not on_ground and not sticking and state.get_contact_count() == 0:
		var lift := Vector3.UP * KartStats.gravity() * mass * (1.0 - air_gravity)
		state.apply_central_force(lift)
		applied += lift
	# A jet pushes the same way, whatever the tires are on.
	if thrust > 0.0 and controls.throttle > 0.0 and not held and on_ground:
		var jet := -basis.z * stats.jet_push(forward_speed) * controls.throttle * push * (RESET_SLOWDOWN if slowdown_left > 0.0 else 1.0) * (ZAP_DRIVE * zap_room if zapped_left > 0.0 else 1.0)
		state.apply_central_force(_ok(jet))
		applied += jet
	# It cuts out while you brake, so it can't carry you off at a corner.
	if boost_left > 0.0 and slowdown_left <= 0.0 and on_ground and controls.brake <= 0.0 and forward_speed < stats.top_speed() * (ZAP_TOP if zapped_left > 0.0 else TURBO_TOP_SPEED):
		var push := -basis.z * TURBO_FORCE
		state.apply_central_force(_ok(push))
		applied += push

	_marble_grip = 1.0 - marble_loss / maxf(wheels.size(), 1)
	if on_marbles:
		_marble_tires = MARBLE_STICK
		# The rolling marbles hold the kart back along its heading, leaving any
		# sideways slide free.
		if absf(forward_speed) > 1.0:
			var hold := basis.z * signf(forward_speed) * mass * MARBLE_SLOW * marble_wheels / maxf(wheels.size(), 1)
			state.apply_central_force(_ok(hold))
			applied += hold
	if sliding and not slide_kick:
		_hold_slide(state, up)
	elif slide_amount <= 0.0:
		_steady(state, up)
	_last_flat_velocity = state.linear_velocity - up * state.linear_velocity.dot(up)
	_break_scenery(state)
	_feel_knocks(state)
	_last_velocity = state.linear_velocity
	_last_applied = applied


## Starts, holds and ends a slide (see SLIDE_SPEED) from the controls. You
## can only start one with every wheel on the road, and it ends once the
## driven wheels are off it.
func _update_slide(dt: float) -> void:
	var on_road := not _drive_off_road if sliding else off_road <= 0.0
	var can := not locked and stats.steering != null and forward_speed > (SLIDE_KEEP_SPEED if sliding else SLIDE_SPEED) and not sticking and on_road
	var into := controls.steer * slide_way
	if not sliding:
		if can and controls.throttle > 0.5 and controls.brake > 0.5 and absf(controls.steer) > 0.2:
			sliding = true
			slide_way = signf(controls.steer)
			_slide_straight = 0.0
			_slide_speed = forward_speed
			_slide_steps = 0
	elif not can or controls.throttle < 0.5:
		sliding = false
	else:
		_slide_straight = _slide_straight + dt if into < 0.15 else 0.0
		if controls.brake <= 0.5:
			_slide_steps += 1
		if _slide_straight > SLIDE_LET_GO:
			sliding = false
			# Straightening up out of a slide held long enough, on the gas
			# the whole way, gives a turbo, more the longer it was held.
			var level := slide_level_for(_slide_steps)
			if level > 0:
				start_boost(maxf(boost_left, slide_boost_for(_slide_steps)), level)
	if not sliding:
		_slide_steps = 0
	slide_level = slide_level_for(_slide_steps)
	slide_kick = sliding and controls.brake > 0.5
	# The kick loses speed, which the held slide starts from.
	if slide_kick:
		_slide_speed = forward_speed
	slide_amount = 1.0 if sliding else move_toward(slide_amount, 0.0, dt / SLIDE_RECOVER)


## Physics steps in `seconds`, for counting slide time (see SLIDE_LEVELS).
static func slide_steps_of(seconds: float) -> int:
	return roundi(seconds * Engine.physics_ticks_per_second)


## The boost level a slide held `steps` physics steps has charged, 0 to 3.
static func slide_level_for(steps: int) -> int:
	var level := 0
	for at: float in SLIDE_LEVELS:
		if steps >= slide_steps_of(at):
			level += 1
	return level


## How long a boost a slide held `steps` physics steps gives, in seconds: none
## before the first level, then growing steadily from level to level, and
## no more past the last.
static func slide_boost_for(steps: int) -> float:
	var first := slide_steps_of(SLIDE_LEVELS[0])
	if steps < first:
		return 0.0
	var out: float = SLIDE_BOOSTS[-1]
	for i in SLIDE_LEVELS.size() - 1:
		var a := slide_steps_of(SLIDE_LEVELS[i])
		var b := slide_steps_of(SLIDE_LEVELS[i + 1])
		if steps < b:
			out = lerpf(SLIDE_BOOSTS[i], SLIDE_BOOSTS[i + 1], float(steps - a) / (b - a))
			break
	return out * slide_boost


## Starts a boost lasting `time` seconds, at a level (1 to 3) for its looks.
func start_boost(time: float, level: int) -> void:
	boost_left = time
	boost_level = level
	boost_given = time
	boost_count += 1


## How far a held slide's charged toward the top level, 0 to 1, for the
## drift sound.
func slide_charge() -> float:
	return clampf(float(_slide_steps) / slide_steps_of(SLIDE_LEVELS[-1]), 0.0, 1.0) if sliding else 0.0


## A held slide: the tail's kept out at its angle, and the kart keeps its
## speed, losing only slide_scrub a second, and goes round the line the
## steering asks for, up to slide_corner times as hard as its tires could.
func _hold_slide(state: PhysicsDirectBodyState3D, up: Vector3) -> void:
	var flat := state.linear_velocity - up * state.linear_velocity.dot(up)
	var speed := flat.length()
	if speed < 1.0:
		return
	var dt := state.step
	var heading := -state.transform.basis.z
	# Positive is the velocity off to the left of where it's pointing, which
	# going round to the right is the tail out.
	var off := heading.signed_angle_to(flat, up)
	var into := clampf(controls.steer * slide_way, 0.0, 1.0)
	var want := lerpf(SLIDE_ANGLE[0], SLIDE_ANGLE[1], into)
	# How fast the way it's going is turning, and how fast it should, going
	# right negative.
	var turning := 0.0
	if _last_flat_velocity.length() > 1.0:
		turning = _last_flat_velocity.signed_angle_to(flat, up) / dt
	var should := -slide_way * into * stats.cornering() * KartStats.gravity() * slide_corner * _marble_grip / speed
	var fix := clampf((should - turning) * dt * 0.8, -0.05, 0.05) * _marble_grip
	var vertical := state.linear_velocity - flat
	# Marble contact limits how much speed the slide can carry.
	_slide_speed = minf(_slide_speed - slide_scrub * dt, speed + SLIDE_CARRY * dt)
	_slide_speed = lerpf(speed, _slide_speed, _marble_grip)
	var keep := maxf(speed, _slide_speed)
	state.linear_velocity = _ok((flat / speed).rotated(up, fix) * keep + vertical, state.linear_velocity)
	# The nose turns with it, and a bit more or less to hold the angle.
	var spin := turning + (off - slide_way * want) * SLIDE_HOLD
	var now := state.angular_velocity.dot(up)
	state.angular_velocity += _ok(up * (spin - now) * minf(1.0, 12.0 * dt) * _marble_grip)


## Keeps a bike or trike from falling over, by turning it back upright about
## the way it's pointing. On the ground that's square to the ground, and in
## the air it levels out both ways, so it lands on its wheels. One that's gone right over has crashed,
## and is left to fall.
func _hold_upright(state: PhysicsDirectBodyState3D, ground_up: Vector3) -> void:
	var basis := state.transform.basis
	var strength := upright
	var toward := ground_up.normalized()
	var flying := ground_up == Vector3.ZERO
	if flying:
		toward = Vector3.UP
		strength *= HOLD_IN_AIR
	if basis.y.angle_to(toward) > HOLD_LETS_GO:
		return
	var forward := -basis.z
	var tilt := basis.y.cross(toward).dot(forward)
	var roll := state.angular_velocity.dot(forward)
	var want := forward * (tilt * HOLD_ALIGN - roll * HOLD_DAMP) * strength
	if flying:
		var side := basis.x
		var pitch := basis.y.cross(toward).dot(side)
		want += side * (pitch * HOLD_ALIGN - state.angular_velocity.dot(side) * HOLD_DAMP) * AIR_PITCH * upright
	state.apply_torque(_ok(state.inverse_inertia_tensor.inverse() * want))


## The parts that turn with the steering, like a bike's fork. Tests use it.
func turning_parts() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for turning in _turning:
		out.append(turning[0])
	return out


## The looks, which lean with a bike. Tests use it.
func looks() -> Node3D:
	return _looks


## Stability control. When the kart turns much faster than its front wheels
## point it, because the tail is stepping out, this turns it back the way
## braking one wheel would. It leaves it alone in the air, on sticky road and
## at low speed.
func _steady(state: PhysicsDirectBodyState3D, up: Vector3) -> void:
	if sticking or forward_speed < STEADY_SPEED:
		return
	for w in wheels:
		if not w.grounded:
			return
	var turning := state.angular_velocity.dot(up)
	# How fast the front wheels would turn it if nothing slid. Steering right
	# turns it clockwise seen from above, which is negative about up.
	var meant := -forward_speed * tan(steer_angle) / maxf(wheelbase, 0.5)
	var extra := turning - meant
	# Only the part past a little leeway, and only when it's turning the same
	# way as that extra, so it's the tail coming around and not the kart
	# straightening up.
	var leeway := absf(meant) * STEADY_LEEWAY + STEADY_SLACK
	if absf(extra) <= leeway or signf(extra) != signf(turning):
		return
	extra -= signf(extra) * leeway
	var inertia := (state.inverse_inertia_tensor.inverse() * up).dot(up)
	state.apply_torque(_ok(-up * extra * inertia * STEADY_RATE * _marble_grip))


## How much a tire grips on this ground, as a multiple of its grip on the
## road. Off-road tires keep some of what they'd lose on grass and dirt, and
## slicks lose even more (see "offroad" in parts.json).
static func ground_grip(ground: float, offroad: float) -> float:
	return maxf(1.0 - (1.0 - ground) * (1.0 - offroad), 0.0) if ground < 1.0 else ground


## The same for how much the ground drags on a tire.
static func ground_drag(ground: float, offroad: float) -> float:
	return 1.0 + (ground - 1.0) * (1.0 - offroad) if ground > 1.0 else ground


## Takes off the upward speed the body got from bumping into something past
## what it's allowed (see MOST_RISE), so hitting a wall, a curb or a stack of
## tires stops it or turns it instead of throwing it into the air.
func _hold_down(state: PhysicsDirectBodyState3D) -> void:
	_rise_left = minf(_rise_left + RISE_BACK * state.step, MOST_RISE)
	if sticking or state.get_contact_count() == 0:
		return
	var meant := _last_velocity.y + (_last_applied.y / mass - KartStats.gravity()) * state.step
	var rise := state.linear_velocity.y - maxf(meant, 0.0)
	if rise <= 0.0:
		return
	var kept := minf(rise, _rise_left)
	_rise_left -= kept
	state.linear_velocity.y -= rise - kept


## Breaks scenery the kart's gone into hard enough (see WorldDamage). Only
## the kart's own device decides, and tells the others. Going through
## something small only slows it down a bit.
func _break_scenery(state: PhysicsDirectBodyState3D) -> void:
	_break_wait = maxf(_break_wait - state.step, 0.0)
	if remote or _break_wait > 0.0 or ghost_left > 0.0:
		return
	for i in state.get_contact_count():
		var hit: Object = state.get_contact_collider_object(i)
		if hit != null and hit.has_meta("barrier"):
			if _break_barrier(state, hit, state.get_contact_collider_position(i)):
				return
			continue
		if hit == null or not hit.has_meta("breakable"):
			continue
		var group := WorldDamage.group_of(hit, state.get_contact_collider_shape(i))
		if group < 0:
			continue
		var at := state.get_contact_collider_position(i)
		var toward := at - state.transform.origin
		toward.y = 0.0
		if toward.length() < 0.01 or _last_velocity.dot(toward.normalized()) < BREAK_SPEED:
			continue
		_break_wait = BREAK_EVERY
		var damage: WorldDamage = hit.get_meta("breakable")
		damage.break_at.call_deferred(group, at, _last_velocity)
		broke_scenery.emit.call_deferred(group, at, _last_velocity)
		if damage.is_small(group):
			state.linear_velocity = _ok(_last_velocity * PLOUGH, state.linear_velocity)
		return


## Breaks a level crossing's barrier arm the kart's gone into fast enough,
## and loses some speed going through it. Slower, it just stops against it.
func _break_barrier(state: PhysicsDirectBodyState3D, hit: Object, at: Vector3) -> bool:
	var toward := at - state.transform.origin
	toward.y = 0.0
	if toward.length() < 0.01 or _last_velocity.dot(toward.normalized()) < BREAK_SPEED:
		return false
	var crossing: LevelCrossing = hit.get_meta("barrier")
	var arm: int = hit.get_meta("arm")
	if crossing.arm_broken(arm):
		return false
	_break_wait = BREAK_EVERY
	crossing.break_arm.call_deferred(arm, _last_velocity)
	broke_barrier.emit.call_deferred(crossing.index, arm, _last_velocity)
	state.linear_velocity = _ok(_last_velocity * PLOUGH, state.linear_velocity)
	return true


## Works out how hard the kart was just knocked and which parts took it. A part
## hit harder than it can take comes off in the next _physics_process, since
## shapes can't change in the middle of a step.
##
## The knock is the kart's change of speed since the last step, minus what its
## engine, tires, air and gravity did. The physics engine's contact impulses
## come out well under the real knock, so they only share it out between the
## parts that were touching something.
func _feel_knocks(state: PhysicsDirectBodyState3D) -> void:
	var count := state.get_contact_count()
	for part in _impact.keys():
		_impact[part] *= IMPACT_FADE
		if _impact[part] < 1.0:
			_impact.erase(part)
	if count == 0:
		return
	var gravity := Vector3.DOWN * KartStats.gravity()
	var expected := (_last_applied / mass + gravity) * state.step
	var knock := ((state.linear_velocity - _last_velocity) - expected).length() * mass

	var shares := {}
	var total := 0.0
	var rammed := false
	var all_soft := true
	var to_kart := state.transform.affine_inverse()
	for i in count:
		var hit: Object = state.get_contact_collider_object(i)
		if hit == null or not hit.get_meta("soft", false):
			all_soft = false
		var part := part_at(to_kart * state.get_contact_local_position(i))
		if part == -1:
			continue
		# Contacts that report nothing still count for a little, so a part
		# can't dodge a crash just because the engine missed it.
		var weight := state.get_contact_impulse(i).length() + 0.01
		# A hit from another kart's ram plate counts for a lot more.
		var other: Object = state.get_contact_collider_object(i)
		if other is Kart and other.rammed_with(state.get_contact_collider_position(i)):
			weight *= RAM_KNOCK
			rammed = true
		shares[part] = shares.get(part, 0.0) + weight
		total += weight
	if all_soft:
		knock *= SOFT_KNOCK
	if sound != null:
		sound.knocked(knock)
	if rammed:
		knock *= RAM_KNOCK
		if knock > RAM_HIT * RAM_KNOCK and _rammed_wait <= 0.0 and shield_left <= 0.0:
			_rammed_wait = RAM_EVERY
			Sounds.play_at.call_deferred("fx/ram", sound)
			knock_off_a_part.call_deferred()
	# A shield holds everything on, however hard the knock, and a ghost
	# isn't really there.
	if shield_left > 0.0 or ghost_left > 0.0:
		return
	for part in shares:
		_impact[part] = _impact.get(part, 0.0) + knock * shares[part] / total
		var strength: float = PartCatalog.get_part(design.parts[part].id).get("strength", 0.0)
		if strength > 0.0 and _impact[part] > strength and not _breaking.has(part):
			_breaking.append(part)


# The driver.

func _driver_mass() -> float:
	return driver.mass() if driver != null else KartStats.DRIVER_MASS


static var _default_driver: CharacterDesign

## Who drives when nobody's been picked. It's the same plain racer every time.
static func default_driver() -> CharacterDesign:
	if _default_driver == null:
		_default_driver = CharacterDesign.load_file("res://data/characters/roster/racer.json")
	return _default_driver


## Turns the steering wheel to match the front wheels and puts the driver's
## hands on it. It only uses steer_angle and speed, which are part of the
## kart's state, so everyone watching sees the same. The wheel shows how much
## of the steering there is at this speed, so at full lock it's turned all the
## way even when the front wheels have only turned a few degrees.
func _pose_driver() -> void:
	if _rig == null:
		return
	# With every wheel knocked off there's no lock at all, and 0/0 would send
	# the driver's arms, head and wheel off to nowhere.
	var amount := clampf(steer_angle / maxf(full_lock, 0.001), -1.0, 1.0)
	_rig.look(amount)
	# A motorbike's bars turn as far as the front wheel looks turned, along
	# with the fork.
	var turn := shown_steer() / SteeringVisual.BIKE_TURN if _steering != null and _steering.style == "bikebars" else amount
	if alongside != null and is_instance_valid(alongside):
		_rig.glance(_rig.global_transform.affine_inverse() * alongside.global_position)
	else:
		_rig.glance(Vector3.ZERO)
	if _rig.busy_hands():
		if _steering != null:
			_steering.steer(turn)
		return
	if _steering == null:
		_rig.rest_hands()
		return
	_steering.steer(turn)
	var grips := _steering.grips(turn)
	# From the steering wheel's space into the driver's.
	var to_rig := _rig.transform.affine_inverse() * _steering.transform
	_rig.grip(to_rig * grips[0], to_rig * grips[1], to_rig.basis * grips[2], to_rig.basis * grips[3])


## The driver pulls a face for a while (one of FacePrint.MOODS). It's only
## for show.
func react(mood: String, seconds := 1.5) -> void:
	if _rig != null:
		_rig.feel(mood, seconds)


## The driver throws their arms up and bounces in the seat.
func cheer() -> void:
	if _rig != null:
		_rig.cheer()


# Gadgets and power-ups.

## Whether the kart has a part with this always-on gadget, like "ram".
func has_gadget(kind: String) -> bool:
	if stats == null:
		return false
	return stats.parts.any(func(info): return info.def.kind == "gadget" and info.def.get("gadget", "") == kind)


## Puts a power-up on the first free gadget button. Returns false when both
## are full.
func give(kind: String) -> bool:
	for slot in Powerups.HOLD:
		if held[slot] == "":
			held[slot] = kind
			held_revision[slot] += 1
			held_uses[slot] = int(Powerups.ALL.get(kind, {}).get("uses", 1))
			pickups += 1
			Sounds.play_at("fx/powerup", sound, -2.0)
			return true
	return false


## Whether both gadget buttons are full.
func full() -> bool:
	return not held.has("")


func can_use(slot: int) -> bool:
	return slot < held.size() and held[slot] != "" and _gadget_wait[slot] <= 0.0 and not locked


## Uses the power-up on this button. It's its own step so that in a network
## game each kart's own device decides, and tells everyone.
func use_gadget(slot: int) -> bool:
	if not can_use(slot):
		return false
	var kind := held[slot]
	held_uses[slot] -= 1
	if held_uses[slot] <= 0:
		held[slot] = ""
	_gadget_wait[slot] = GADGET_COOLDOWN
	match kind:
		"turbo":
			start_boost(TURBO_TIME, 2)
		"big_turbo":
			start_boost(BIG_TURBO_TIME, 3)
		"triple_turbo":
			start_boost(TRIPLE_TURBO_TIME, 3)
		"tow":
			var rope := TowRope.throw(self, TowRope.target(self))
			if rope != null:
				get_parent().add_child(rope)
				towed.emit(rope.to)
			else:
				# With nobody in reach it's a turbo.
				start_boost(TURBO_TIME, 2)
		"wall":
			get_parent().add_child(BrickWall.drop_behind(self))
		"spikes":
			get_parent().add_child(BrickTrap.drop_behind(self, "spikes"))
		"marbles":
			get_parent().add_child(BrickTrap.drop_behind(self))
		"dropper":
			for brick in BrickPile.drop_behind(self):
				get_parent().add_child(brick)
		"cannon":
			get_parent().add_child(BrickShot.fire(self))
		"homing":
			get_parent().add_child(BrickShot.fire(self, true))
		"repair":
			_repair_asked = true
		"lightning":
			start_boost(maxf(boost_left, ZAP_BURST), 1)
		"shield":
			shield_left = SHIELD_TIME
			_show_bubble()
			_end_zap()
		"ghost":
			start_ghost()
	var noise: String = GADGET_SOUNDS.get(kind, "")
	if noise != "":
		Sounds.play_at(noise, sound)
	# Lightning and shockwaves are the race's to hand out (see Race), to every
	# kart they reach.
	gadget_used.emit(kind)
	return true


## Goes through karts, bricks and traps for a while, see-through. A reset
## passes how long; a power-up uses the full time. Already ghosted, it keeps
## whichever is longer.
func start_ghost(seconds := GHOST_TIME) -> void:
	if ghost_left <= 0.0:
		_set_ghostly(true)
	ghost_left = maxf(ghost_left, seconds)


## What it hits: everything, only the world as a ghost, and nothing at all
## while it sinks, so it drops through the ground under the water.
func _set_collisions(ghostly: bool) -> void:
	collision_layer = 0 if ghostly or sinking_left > 0.0 else LAYER_KARTS
	if sinking_left > 0.0:
		collision_mask = 0
	else:
		collision_mask = LAYER_WORLD if ghostly else LAYER_WORLD | LAYER_KARTS | LAYER_HAZARD | LAYER_RUBBLE


## Drives into deep water with its surface `level` metres up: it splashes,
## or smokes in lava and slime (`kind` as DeepWater.kind), sinks for
## SINK_TIME and is then reset like any other kart that's left the track.
## Only the kart's own device calls this; others see it from the splashed
## signal.
func sink(level: float, kind := "water") -> void:
	if sinking_left > 0.0 or remote:
		return
	sinking_left = SINK_TIME
	_sink_to = level - SINK_DEPTH
	_sunk = true
	sliding = false
	for w: Wheel in wheels:
		w.grounded = false
	_set_collisions(ghost_left > 0.0)
	show_splash(kind)
	splashed.emit(kind)


## The splash of a kart going into deep water: a sound and a burst of spray.
## Into something that burns, lava or slime, it's a sizzle and a puff of
## smoke in that type's colour instead.
func show_splash(kind := "water") -> void:
	var going := remote_velocity if remote else linear_velocity
	if PaintedAreas.effect_of(kind) == "burn":
		Sounds.play_at("fx/sizzle", sound)
		if fx != null:
			fx.burn(global_position, going, PaintedAreas.TYPES[kind].colour)
		return
	Sounds.play_at("fx/splash", sound)
	if fx != null:
		fx.splash(global_position, going)


## Shoved by a shockwave from `from`, harder the closer it is, and knocked
## about if it's very close.
func shoved_from(from: Vector3) -> void:
	if ghost_left > 0.0:
		return
	var away := global_position - from
	away.y = 0.0
	var far := away.length()
	if far > SHOCK_REACH:
		return
	var push := SHOCK_SHOVE * (1.0 - far / SHOCK_REACH * 0.6)
	var out := away.normalized() if far > 0.1 else -global_basis.x
	_shove += out * push + Vector3.UP * SHOCK_HOP
	var side := signf(out.dot(global_basis.x))
	if side == 0.0:
		side = 1.0
	_spin += Vector3.UP * push * 0.3 * side
	if far < SHOCK_KNOCK_REACH and shield_left <= 0.0:
		knock_off_a_part.call_deferred()


## A lightning strike: the kart slows right down and a bolt stays on it
## while it lasts. A shield stops it. Remote karts show the bolt, and their
## own device applies the slowdown.
func zap() -> void:
	if shield_left > 0.0:
		return
	if not remote:
		_zap_cut = true
		zapped_left = ZAP_TIME
	Sounds.play_at("fx/lightning", sound, -8.0)
	react("surprised", 2.0)
	_show_zap()


## While the shield is up, brick walls and dropped bricks are thrown aside and
## don't stop the kart, and a marble or spike patch is slid off the road. They
## stay where they come to rest.
func _shield_blocks() -> void:
	if shield_left <= 0.0:
		if _shield_clear.is_empty() and _shield_shoved.is_empty():
			return
		for body in _shield_clear:
			if is_instance_valid(body):
				remove_collision_exception_with(body)
		_shield_clear.clear()
		_shield_shoved.clear()
		return
	var world := get_world_3d()
	if world == null:
		return
	if _shield_reach == null:
		_shield_reach = SphereShape3D.new()
		_shield_reach.radius = SHIELD_LOOK
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shield_reach
	query.transform = global_transform
	query.collision_mask = LAYER_HAZARD
	query.exclude = [get_rid()]
	for hit in world.direct_space_state.intersect_shape(query, 64):
		var body: Object = hit.collider
		if body == null:
			continue
		if not (body is BrickPile or body.get_parent() is BrickWall):
			continue
		if not _shield_clear.has(body):
			add_collision_exception_with(body)
			_shield_clear.append(body)
		if _shield_shoved.has(body):
			continue
		var away: Vector3 = body.global_position - global_position
		if away.length() > SHIELD_REACH:
			continue
		# Out along the road and up off it, upside down on a loop too.
		var up := global_basis.y
		away = away.slide(up)
		_shield_shoved.append(body)
		var out := away.normalized() if away.length() > 0.25 else -global_basis.z
		var carry := linear_velocity.slide(up)
		BrickPile.throw(body, out * SHIELD_SHOVE + up * SHIELD_HOP + carry * 0.25)
	# Over a network the kart's own device slides patches and tells the others.
	if remote:
		return
	for trap in get_tree().get_nodes_in_group("traps"):
		if _shield_shoved.has(trap) or not trap.overlaps_shield(global_position):
			continue
		_shield_shoved.append(trap)
		var move: Array = trap.shove_from(self)
		if not move.is_empty():
			shoved_trap.emit(move)


## A shield put up while struck ends the slowdown and the bolt.
func _end_zap() -> void:
	zapped_left = 0.0
	if is_instance_valid(_zap):
		_zap.queue_free()
	_zap = null


func _show_zap() -> void:
	if is_instance_valid(_zap) and not _zap.is_queued_for_deletion():
		_zap.restart()
		return
	_zap = ZapFx.new()
	add_child(_zap)


func _ghost_tick(delta: float) -> void:
	if ghost_left <= 0.0:
		return
	# In the last moment it only fades to solid while clear of other karts.
	# Otherwise it waits, fully see-through.
	if ghost_left <= GHOST_FADE and is_inside_tree() and _inside_other_kart():
		ghost_left = GHOST_FADE
		_ghost_fade = move_toward(_ghost_fade, 1.0, delta / GHOST_FADE)
		_see_through(GHOST_SEE_THROUGH * _ghost_fade)
		return
	ghost_left = maxf(ghost_left - delta, 0.0)
	if ghost_left <= 0.0:
		_set_ghostly(false)
		return
	_ghost_fade = move_toward(_ghost_fade, 1.0 if ghost_left > GHOST_FADE else 0.0, delta / GHOST_FADE)
	_see_through(GHOST_SEE_THROUGH * _ghost_fade)


## True while any of this kart's shapes overlaps a shape of a kart close by,
## solid or ghost. A ghost has no layer, so for the query nearby ghosts get
## the karts layer for a moment.
func _inside_other_kart() -> bool:
	var near: Array[Kart] = []
	for other: Kart in _all_karts():
		if other != self and is_instance_valid(other) and other.is_inside_tree() and other.global_position.distance_to(global_position) < OVERLAP_RANGE:
			near.append(other)
	if near.is_empty():
		return false
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = LAYER_KARTS
	query.exclude = [get_rid()]
	var saved: Array[int] = []
	for other in near:
		saved.append(other.collision_layer)
		other.collision_layer |= LAYER_KARTS
	var found := false
	for child in get_children():
		if not child is CollisionShape3D or child.disabled or child.shape == null:
			continue
		query.shape = child.shape
		query.transform = child.global_transform
		for hit in space.intersect_shape(query, 8):
			if hit.collider in near:
				found = true
				break
		if found:
			break
	for i in near.size():
		near[i].collision_layer = saved[i]
	return found


func _set_ghostly(on: bool) -> void:
	_set_collisions(on)
	if on:
		_find_ghost_looks()
	else:
		_ghost_fade = 0.0
		for look in _ghost_looks:
			if is_instance_valid(look[0]) and _material_of(look[0], look[1]) == look[3]:
				_set_material_of(look[0], look[1], _put_back(look[0], look[1], look[2]))
		_ghost_looks.clear()
		_ghost_copies.clear()


## Every mesh of the kart and driver, to be made see-through. A kart rebuilt
## while it's a ghost needs this again, since its meshes are new.
func _find_ghost_looks() -> void:
	_ghost_looks.clear()
	_add_ghost_looks(self)


## Every mesh under `root`, to be made see-through with the rest.
func _add_ghost_looks(root: Node) -> void:
	var found: Array[Node] = []
	if root is GeometryInstance3D:
		found.append(root)
	for node in found + root.find_children("*", "MeshInstance3D", true, false) + root.find_children("*", "MultiMeshInstance3D", true, false):
		if node.material_override != null:
			_ghost_looks.append([node, -1, null, null])
		elif node is MeshInstance3D and node.mesh != null:
			for i in node.mesh.get_surface_count():
				_ghost_looks.append([node, i, null, null])


## How see-through the kart and driver are, 0 to 1. The renderer phones use
## ignores a mesh's own transparency, so each material is swapped for a
## see-through copy. A material the kart changes meanwhile, like the driver's
## face, is swapped again.
func _see_through(amount: float) -> void:
	for look in _ghost_looks:
		if not is_instance_valid(look[0]):
			continue
		var node: GeometryInstance3D = look[0]
		var now: Material = _material_of(node, look[1])
		if now != look[3]:
			if not now is BaseMaterial3D:
				continue
			look[2] = now
			if not _ghost_copies.has(now):
				var copy: BaseMaterial3D = now.duplicate()
				if copy.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
					copy.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				elif copy.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
					continue
				_ghost_copies[now] = copy
			look[3] = _ghost_copies[now]
			_set_material_of(node, look[1], look[3])
	for original in _ghost_copies:
		_ghost_copies[original].albedo_color.a = original.albedo_color.a * (1.0 - amount)


static func _material_of(node: GeometryInstance3D, surface: int) -> Material:
	if surface == -1:
		return node.material_override
	return node.get_surface_override_material(surface) if node.get_surface_override_material(surface) != null else node.get_active_material(surface)


## What goes back on a surface after a ghost: nothing if it was the mesh's own
## material, so the mesh's shows again.
static func _put_back(node: GeometryInstance3D, surface: int, original: Material) -> Material:
	if surface != -1 and original == node.mesh.surface_get_material(surface):
		return null
	return original


static func _set_material_of(node: GeometryInstance3D, surface: int, material: Material) -> void:
	if surface == -1:
		node.material_override = material
	else:
		node.set_surface_override_material(surface, material)


## Whether this point in the world hit the front of this kart where its ram
## plate is. Anything level with the plate or ahead of it counts, since the
## chassis under it is flush with it.
func rammed_with(point: Vector3) -> bool:
	if stats == null:
		return false
	for info in stats.parts:
		if info.def.get("gadget", "") == "ram":
			var local := global_transform.affine_inverse() * point
			return local.z <= info.centre.z + info.extent.z * 0.5 + 0.05
	return false


## When a fired brick hits, parts come off, working from the outside in, unless
## a shield is up. `count` is how many to take (a cannonball takes several).
## Mostly it's bodywork, but now and then (`chance`, or wheel_knock_chance) one
## of them can be a wheel or the steering, which leaves the kart limping until
## it's reset or repaired. Karts, bikes and trikes all take the same chance, so
## a bike with no bodywork mostly loses nothing.
func knock_off_a_part(count := 1, chance := -1.0) -> void:
	if shield_left > 0.0 or stats == null:
		return
	Sounds.play_at("fx/hit", sound)
	var roll := chance if chance >= 0.0 else wheel_knock_chance
	var allow_drive := randf() < roll
	var taken: Array[int] = []
	for _n in count:
		var gone := lost.duplicate()
		for i in taken:
			gone[i] = true
		var outermost := -1
		var furthest := -1.0
		for info in stats.parts:
			if gone.has(info.index):
				continue
			if info.def.kind in ["seat", "plate"] or (not allow_drive and _needed_to_drive(info.index)):
				continue
			var reach := (info.centre - center_of_mass).length()
			if reach > furthest and (allow_drive or not _takes_with_it_what_drives(info.index, gone)):
				furthest = reach
				outermost = info.index
		if outermost == -1:
			break
		taken.append(outermost)
		if _needed_to_drive(outermost) or _takes_with_it_what_drives(outermost, gone):
			allow_drive = false
	if not taken.is_empty():
		lose_parts(taken)


## A homing brick hit. `roll` (0 to 1) is the same on every machine, and
## under HOMING_WHEEL_CHANCE takes the outermost wheel left, otherwise
## bodywork. With no wheel left it's bodywork, and with no bodywork left, like
## on a bike, a wheel. A shield holds everything on.
func struck_by_homing(roll: float) -> void:
	if shield_left > 0.0 or stats == null:
		return
	if roll < HOMING_WHEEL_CHANCE and _knock_off_a_wheel():
		return
	var before := lost.size()
	knock_off_a_part(1, 0.0)
	if lost.size() == before:
		_knock_off_a_wheel()


## Knocks off the outermost wheel left, if there is one.
func _knock_off_a_wheel() -> bool:
	var wheel := -1
	var furthest := -1.0
	for info in stats.parts:
		if lost.has(info.index) or not KartDesign.is_wheel(design.parts[info.index].id):
			continue
		var reach := (info.centre - center_of_mass).length()
		if reach > furthest:
			furthest = reach
			wheel = info.index
	if wheel == -1:
		return false
	Sounds.play_at("fx/hit", sound)
	var taken: Array[int] = [wheel]
	lose_parts(taken)
	return true


## A cannonball hit: shoved along the ball and several parts knocked off. A
## shield holds the parts on and still gets shoved.
func struck_by_cannon(along: Vector3) -> void:
	if ghost_left > 0.0:
		return
	var dir := along
	dir.y = 0.0
	if dir.length() < 0.1:
		dir = -global_basis.z
	else:
		dir = dir.normalized()
	_shove += dir * CANNON_SHOVE + Vector3.UP * CANNON_HOP
	var side := signf(dir.dot(global_basis.x))
	if side == 0.0:
		side = 1.0
	_spin += Vector3.UP * CANNON_SHOVE * 0.3 * side
	knock_off_a_part(CANNON_PARTS, CANNON_WHEEL_CHANCE)


## Hit by a train going `along`: whatever speed it had into the train is lost,
## and it's shoved `away` off the rails and along with the train, with parts
## knocked off. A shield holds the parts on and still gets shoved, and a ghost
## goes through.
func struck_by_train(away: Vector3, along: Vector3) -> void:
	if ghost_left > 0.0:
		return
	var push := away * TRAIN_SHOVE + along * TRAIN_ALONG + Vector3.UP * TRAIN_HOP
	var into := linear_velocity.dot(away)
	if into < 0.0:
		push -= away * into
	var against := linear_velocity.dot(along)
	if against < 0.0:
		push -= along * against
	_shove += push
	var side := signf(along.dot(global_basis.x))
	if side == 0.0:
		side = 1.0
	_spin += Vector3.UP * TRAIN_SHOVE * 0.4 * side
	Sounds.play_at("fx/crash", sound)
	react("surprised", 2.0)
	knock_off_a_part(TRAIN_PARTS, TRAIN_WHEEL_CHANCE)


## Whether this part is a wheel or the steering.
func _needed_to_drive(index: int) -> bool:
	return KartDesign.is_wheel(design.parts[index].id) or PartCatalog.get_part(design.parts[index].id).get("kind", "") == "steering"


## Whether knocking this part off would take a wheel or the steering with it.
## `already` is parts treated as gone already, so several knocks in one hit
## don't drop a wheel between them.
func _takes_with_it_what_drives(index: int, already: Dictionary = {}) -> bool:
	var seat := design.seat_index()
	if seat == -1:
		return false
	var gone := already.duplicate() if not already.is_empty() else lost.duplicate()
	gone[index] = true
	for i in design.detached_after(gone, seat, _links()):
		if _needed_to_drive(i):
			return true
	return false


func _show_bubble() -> void:
	if _bubble == null:
		_bubble = MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 1.9
		sphere.height = 3.0
		_bubble.mesh = sphere
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.35, 0.65, 1.0, 0.25)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_bubble.material_override = material
		_bubble.position = Vector3(0.0, 0.8, 0.0)
	if _bubble.get_parent() == null:
		add_child(_bubble)


## Which part is at this point on the kart, in kart space. It's the part
## whose box is nearest, so a hit on the edge of a brick counts for that brick.
func part_at(point: Vector3) -> int:
	if _part_boxes_for != stats:
		_part_boxes_for = stats
		_part_boxes.clear()
		for info in stats.parts:
			_part_boxes.append([AABB(info.centre - info.extent * 0.5, info.extent), info.index])
	var best := -1
	var best_distance := INF
	for entry in _part_boxes:
		var box: AABB = entry[0]
		var nearest := point.clamp(box.position, box.end)
		var d := nearest.distance_squared_to(point)
		if d < best_distance:
			best_distance = d
			best = entry[1]
	return best


## Puts the kart back on its wheels facing the way it was going, with its lost
## parts back on, then holds it back for a moment so a reset is never a
## shortcut.
## A force, place or speed going into the physics, or `instead` if it's come
## out as nonsense (infinite or not a number). One bad number would spread
## through the whole physics world and take every kart with it. It says so
## once, with where it came from.
func _ok(value: Vector3, instead := Vector3.ZERO) -> Vector3:
	if value.is_finite():
		return value
	if not _said_bad:
		_said_bad = true
		push_warning("%s worked out %s for the physics, and it's left out" % [design.name, value])
	return instead


func _reset(state: PhysicsDirectBodyState3D) -> void:
	var facing := -state.transform.basis.z
	facing.y = 0.0
	if facing.length() < 0.1:
		facing = state.transform.basis.y
		facing.y = 0.0
	if facing.length() < 0.1:
		facing = Vector3.FORWARD
	var place := Transform3D(Basis.looking_at(facing.normalized(), Vector3.UP), state.transform.origin + Vector3.UP * RESET_LIFT)
	if reset_to.is_valid():
		place = reset_to.call(state.transform.origin)
	resets += 1
	state.transform = place
	state.linear_velocity = Vector3.ZERO
	state.angular_velocity = Vector3.ZERO
	steer_angle = 0.0
	if _sunk:
		_sunk = false
		sinking_left = 0.0
		_set_collisions(ghost_left > 0.0)
	for w: Wheel in wheels:
		w.water = 0.0
		w.wade = 0.0
		w.planing = 0.0
		w.snow = 0.0
		w.spin = 0.0
		w.kerb_travel = 0.0
		w.length = SUSPENSION_TRAVEL
		w.grounded = false
	# A kart put back before a loop has already lost time by starting further
	# back, so it gets no slowdown.
	slowdown_left = 0.0 if run_up_reset else RESET_SLOWDOWN_TIME
	run_up_reset = false
	on_road = false
	_repair_pending = true
	_marble_tires = 0.0
	start_ghost(RESET_GHOST_TIME)
	Sounds.play_at.call_deferred("fx/reset", sound)
	was_reset.emit.call_deferred()


## Whether this kart should throw its headlight beam (the screen-space box).
## The glowing lenses stay on whenever the lights are. With no race camera
## (the garage, tests, the splash) every beam is drawn.
func _headlight_beam_wanted() -> bool:
	if not lights_on or not beams:
		return false
	if not is_inside_tree():
		return true
	var cams := get_tree().get_nodes_in_group("race_cameras")
	if cams.is_empty():
		return true
	var reach: float = Graphics.beams()
	var nearest := INF
	for cam in cams:
		if cam.target == self:
			return true
		nearest = minf(nearest, global_position.distance_squared_to(cam.global_position))
	return nearest <= reach * reach


## Shows its lights on or off, and its brake lights.
func _show_lights() -> void:
	if _pool != null:
		_pool.visible = _headlight_beam_wanted()
	if _lamps == null:
		return
	_lamps.set_shader_parameter("on", 1.0 if lights_on else 0.0)
	_lamps.set_shader_parameter("brake", 1.0 if _braking_shown else 0.0)


## Puts every lost part back on. A kart with nothing lost stays as it is.
func repair_now() -> void:
	var had_lost := not lost.is_empty()
	lost.clear()
	_impact.clear()
	_breaking.clear()
	if not had_lost:
		return
	if not _restore_lost():
		_assemble()
	repaired.emit()


## Where this kart is and what it's doing, to send to the other devices. That's
## its position, facing, velocity, steering and shield.
func net_state() -> PackedFloat32Array:
	var q := global_basis.get_rotation_quaternion()
	var p := global_position
	var v := linear_velocity
	return PackedFloat32Array([p.x, p.y, p.z, q.x, q.y, q.z, q.w, v.x, v.y, v.z, steer_angle, shield_left])


## Shows a remote kart as its update says, already smoothed (see NetRace).
func show_net_state(where: Transform3D, velocity: Vector3, steer: float, shield: float) -> void:
	global_transform = where
	remote_velocity = velocity
	forward_speed = velocity.dot(-where.basis.z)
	steer_angle = steer
	if shield > 0.0 and shield_left <= 0.0:
		_show_bubble()
		_end_zap()
	shield_left = shield


func _process(delta: float) -> void:
	if remote:
		for w in wheels:
			w.spin += forward_speed / w.radius * delta
	_pose_driver()
	_lean_looks(delta)
	# The brake lights, only changed when they change. Headlight beams also
	# come and go as karts move in and out of range (see Graphics.beams()).
	var braking := controls.brake > 0.1 and forward_speed > 0.5
	if braking != _braking_shown:
		_braking_shown = braking
		_show_lights()
	elif _pool != null and lights_on:
		_pool.visible = _headlight_beam_wanted()
	if remote:
		full_lock = steer_limit(remote_velocity.length())
	if _steering != null and _steering.style == "bikebars":
		_bars = move_toward(_bars, clampf(steer_angle * BARS_SHOWN, -SHOWN_LOCK, SHOWN_LOCK), BARS_RATE * delta)
	var steered := Basis(Vector3.UP, -shown_steer())
	var bob := {}
	for w in wheels:
		bob[w.index] = Vector3.UP * (SUSPENSION_TRAVEL - w.length)
		w.visual.position = w.rest + bob[w.index]
		var turn := steered if w.steered else Basis.IDENTITY
		w.visual.basis = turn * Basis(Vector3.RIGHT, -w.spin)
	for turning in _turning:
		var rest: Transform3D = turning[1]
		var pivot: Vector3 = turning[2]
		var up: Vector3 = bob.get(turning[3], Vector3.ZERO)
		turning[0].transform = Transform3D(steered * rest.basis, pivot + up + steered * (rest.origin - pivot))


## How far the front wheels look turned (see SHOWN_LOCK), right negative like
## steer_angle. A motorbike's follow its front wheel (see BARS_SHOWN).
func shown_steer() -> float:
	if _steering != null and _steering.style == "bikebars":
		return _bars
	return clampf(steer_angle / maxf(full_lock, 0.001), -1.0, 1.0) * SHOWN_LOCK


## Leans a bike's looks into the bend, as far as it would have to lean to go
## round it at this speed, about where its wheels touch the ground.
func _lean_looks(delta: float) -> void:
	if _looks == null:
		return
	var want := 0.0
	var quad := upright == 0.0 and stats != null and stats.is_quad()
	if upright >= 1.0 or quad:
		var bend := tan(steer_angle) / maxf(wheelbase, 0.5)
		var pull := forward_speed * absf(forward_speed) * bend / KartStats.gravity()
		_lean_pull = lerpf(_lean_pull, pull, 1.0 - exp(-LEAN_SMOOTH * delta))
		var t := clampf((absf(_lean_pull) - LEAN_FROM) / (LEAN_FULL - LEAN_FROM), 0.0, 1.0)
		want = signf(_lean_pull) * MOST_LEAN * t * t * (3.0 - 2.0 * t)
	else:
		_lean_pull = 0.0
	var rider_want := 0.0
	if quad:
		rider_want = want * QUAD_RIDER_LEAN
		want = 0.0
	rider_lean = move_toward(rider_lean, rider_want, LEAN_RATE * QUAD_RIDER_LEAN * delta)
	if _rig != null and _rig.astride:
		# The rider tips about the saddle; the hands still find the bars,
		# since the grips are worked out in the rig's space.
		_rig.basis = Basis(Vector3.FORWARD, rider_lean)
	lean = move_toward(lean, want, LEAN_RATE * delta)
	var pivot := Vector3(0.0, _ground_y, 0.0)
	var tip := Basis(Vector3.FORWARD, lean)
	_looks.transform = Transform3D(tip, pivot - tip * pivot)
