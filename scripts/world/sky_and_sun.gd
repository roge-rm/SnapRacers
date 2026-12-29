class_name SkyAndSun
extends RefCounted

## The sky and the sun (or the moon), for any scene that needs lighting. On
## its own it's the same bright daytime look everywhere. A race passes its
## Conditions, and the sky, the sun and the soft light everywhere follow the
## time of day, with the weather laid over the top.

## How each time of day looks: where the sun is (how far down it points and
## which way), its colour and strength, the sky's colours and how far to
## take the course's own sky towards them, the soft light everywhere, and the
## shadows. At night the "sun" is the moon, dimmer and bluer, with fainter
## shadows that don't reach as far.
const TIMES := {
	"morning": {"pitch": -24.0, "yaw": 80.0, "colour": "#ffd9b0", "energy": 0.95, "top": "#7fa6d8", "horizon": "#ffd6ae", "mix": 0.55, "ambient": 0.55},
	"day": {"pitch": -55.0, "yaw": 35.0, "colour": "#ffffff", "energy": 0.94, "top": "#3d7fd6", "horizon": "#b9d6f2", "mix": 0.0, "ambient": 0.6},
	"evening": {"pitch": -18.0, "yaw": -100.0, "colour": "#ffb066", "energy": 1.0, "top": "#4f72b8", "horizon": "#ffb878", "mix": 0.6, "ambient": 0.5},
	"dusk": {"pitch": -8.0, "yaw": -110.0, "colour": "#ff7a50", "energy": 0.45, "top": "#2c3a66", "horizon": "#e07a5a", "mix": 0.9, "ambient": 0.35},
	"night": {"pitch": -40.0, "yaw": 150.0, "colour": "#9fb4ff", "energy": 0.25, "top": "#070b1a", "horizon": "#1a2440", "mix": 1.0, "ambient": 0.57, "ambient_colour": "#647699", "shadow_opacity": 0.5, "shadow_reach": 40.0},
}
## The grey of a cloudy sky, and how far the weather takes the sky to it.
const OVERCAST := Color("#8a939e")
const CLOUDY := {"rain": 0.92, "storm": 1.0, "snow": 0.85}
## How much darker a cloudy sky is than a clear one.
const GLOOM := {"rain": 0.74, "storm": 0.6, "snow": 0.88}
## How much of the sun gets through the clouds.
const SUN_THROUGH := {"rain": 0.3, "storm": 0.2, "snow": 0.45, "fog": 0.6, "dust": 0.5}
## How thick the fog is, and its colour, if not the sky's at the horizon.
const FOG := {"fog": 0.02, "storm": 0.008, "rain": 0.0032, "snow": 0.0035, "dust": 0.025}
const DUST := Color("#c8a070")


## What a scene's lighting is made of, so something like a lightning flash
## can brighten it for a moment and put it back.
class Lights:
	var environment: Environment
	var sun: DirectionalLight3D
	var sun_energy := 1.0
	var ambient_energy := 0.6


## How far a race's sun shadows reach when they're drawn the cheap way.
const CHEAP_REACH := 30.0


## Pass a backdrop colour for an indoor scene like the garage. The sky still
## lights things, but you see the plain colour behind them. A track's theme
## can pass its own sky colours, top and horizon, as colour strings. Indoors,
## pass the colour of the lights, so the soft light everywhere is that and not
## the blue of the sky. A race passes its conditions too. With `aurora`, a
## clear night sky has slow green and violet bands across it (see AURORA).
## With `space` it's black with stars and the Earth at any time of day, the
## sun is white and the soft light everywhere is a plain grey (see SPACE).
static func add_to(parent: Node, shadow_distance := 60.0, backdrop := Color.TRANSPARENT, sky_colours: Array = [], lights := Color.TRANSPARENT, conditions: Conditions = null, aurora := false, space := false) -> Lights:
	var top := Color(sky_colours[0]) if sky_colours.size() > 0 else Color("#3d7fd6")
	var horizon := Color(sky_colours[1]) if sky_colours.size() > 1 else Color("#b9d6f2")
	var look: Dictionary = TIMES.day
	var weather := "clear"
	if conditions != null and not conditions.indoor and lights.a <= 0.0:
		look = TIMES[conditions.time]
		weather = conditions.weather
	var outdoors := conditions != null and not conditions.indoor and lights.a <= 0.0 and not space
	if not space:
		top = top.lerp(Color(look.top), look.mix)
		horizon = horizon.lerp(Color(look.horizon), look.mix)
	# Clouds grey the sky over, keeping it as dark as the time of day.
	var cloudy: float = CLOUDY.get(weather, 0.0)
	if cloudy > 0.0:
		var gloom: float = GLOOM.get(weather, 1.0)
		top = top.lerp(OVERCAST * gloom * top.get_luminance() / OVERCAST.get_luminance(), cloudy)
		horizon = horizon.lerp(OVERCAST * gloom * horizon.get_luminance() / OVERCAST.get_luminance(), cloudy)
		# Keep the sky cooler than the snow and the rain haze.
		var cool := Color("#b5d4f3") if weather == "snow" else Color("#9fc4d2")
		top *= cool
		horizon *= Color.WHITE.lerp(cool, 0.32)
	if outdoors and conditions.time == "night":
		# Lift the horizon and its reflection on dark plastic.
		horizon = horizon.lerp(Color("#475e83"), 0.48)
	if weather == "dust":
		var dust := DUST * clampf(horizon.get_luminance() * 1.4, 0.15, 1.0)
		top = top.lerp(dust, 0.7)
		horizon = horizon.lerp(dust, 0.85)

	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = top
	sky_material.sky_horizon_color = horizon
	sky_material.ground_horizon_color = horizon
	# Below the horizon, which you only see from up high past the edge of the
	# ground, fade to a soft grey instead of the default dark brown. A sky
	# course has nothing below, so it can give a third colour for down there.
	sky_material.ground_bottom_color = horizon.darkened(0.3)
	if sky_colours.size() > 2:
		var below := Color(sky_colours[2]).lerp(Color(look.top), look.mix)
		sky_material.ground_bottom_color = below.lerp(horizon, cloudy)
	var sky := Sky.new()
	sky.sky_material = sky_material
	if outdoors and conditions.time == "day" and Graphics.level in ["high", "ultra"] and weather in ["clear", "rain", "snow", "storm"]:
		sky.sky_material = _cloud_sky(top, horizon, sky_material.ground_bottom_color, cloudy)
	if aurora and conditions != null and conditions.time == "night" and not conditions.indoor:
		sky.sky_material = _aurora_sky(top, horizon, sky_material.ground_bottom_color, 1.0 - cloudy)
		# The bands move, but the light from the sky doesn't need to.
		sky.process_mode = Sky.PROCESS_MODE_QUALITY
		sky.radiance_size = Sky.RADIANCE_SIZE_32
	if space:
		sky.sky_material = _space_sky(top, horizon, sky_material.ground_bottom_color)
		sky.radiance_size = Sky.RADIANCE_SIZE_32
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	if backdrop.a > 0.0:
		env.background_mode = Environment.BG_COLOR
		env.background_color = backdrop
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	# Under cloud the light comes from all over the sky instead of the sun.
	env.ambient_light_energy = look.ambient + (0.1 if cloudy > 0.0 else 0.0)
	if look.has("ambient_colour"):
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(look.ambient_colour)
	if outdoors and conditions.time == "night":
		# Blue fill keeps the back of a kart visible against the road under lamps.
		env.ambient_light_color = Color("#95aed3")
		env.ambient_light_energy = 0.90
	if lights.a > 0.0:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = lights
		env.ambient_light_energy = 0.75
	# A black sky gives no light, so the shade is lit by a flat grey instead,
	# as if from the bright ground all round.
	if space:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = SPACE_SHADE
		env.ambient_light_energy = look.ambient + 0.15
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var thickness: float = FOG.get(weather, 0.0)
	if thickness > 0.0:
		env.fog_enabled = true
		env.fog_density = thickness
		env.fog_light_color = horizon
		env.fog_sky_affect = 0.7
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	parent.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(look.pitch, look.yaw, 0.0)
	sun.light_color = Color(look.colour)
	if weather == "dust":
		sun.light_color = sun.light_color.lerp(Color("#ffb070"), 0.5)
	if space and conditions != null and conditions.time != "night":
		sun.light_color = Color.WHITE
	sun.light_energy = look.energy * SUN_THROUGH.get(weather, 1.0)
	if outdoors and conditions.time == "night":
		sun.light_energy = 0.35 if cloudy == 0.0 else 0.21
	if outdoors and conditions.time == "day":
		# Leave the studs and edges visible on white plastic in direct sun.
		if weather == "clear":
			env.ambient_light_energy = 0.48
			sun.light_energy *= 0.53
			sun.light_color = Color("#fff6eb")
		elif weather == "snow":
			sun.light_energy *= 0.8
	# Heavy cloud leaves no real shadows, which saves drawing them too.
	sun.shadow_enabled = weather not in ["rain", "storm", "snow"] and Graphics.shadows() > 0.0
	sun.shadow_opacity = look.get("shadow_opacity", 1.0) * (0.6 if cloudy > 0.0 or weather in ["fog", "dust"] else 1.0)
	sun.directional_shadow_max_distance = minf(shadow_distance, look.get("shadow_reach", shadow_distance)) * maxf(Graphics.shadows(), 0.1)
	# A tight first split keeps shadows sharp on close things like the
	# steering wheel. Four splits at High, two otherwise. Bias and a little
	# blur stop the sawtooth you get on a rim a metre from the camera.
	if Graphics.shadows() >= 1.0:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_split_1 = 0.04
		sun.directional_shadow_split_2 = 0.12
		sun.directional_shadow_split_3 = 0.35
	else:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_split_1 = 0.08
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_pancake_size = 6.0
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 2.5
	sun.shadow_blur = 1.5
	parent.add_child(sun)

	# What the world's shaders need to know: how wet the road is, how much
	# snow lies about and whether the lamps are on (see BrickShaders). Every
	# scene sets them, so the garage after a rainy race is dry again.
	var lit := conditions if conditions != null and lights.a <= 0.0 else Conditions.clear_day()
	RenderingServer.global_shader_parameter_set("wet", lit.wet())
	RenderingServer.global_shader_parameter_set("snow", lit.snow())
	RenderingServer.global_shader_parameter_set("lamps_on", lit.lamp_strength())

	var made := Lights.new()
	made.environment = env
	made.sun = sun
	made.sun_energy = sun.light_energy
	made.ambient_energy = env.ambient_light_energy
	return made


## Stepped clouds in a ring around the horizon. Keep the sky lighting smooth
## so reflections on small bricks don't flicker as the kart turns.
const CLOUDS := """
shader_type sky;
uniform vec4 top : source_color;
uniform vec4 horizon : source_color;
uniform vec4 below : source_color;
uniform float overcast;
void sky() {
	float h = EYEDIR.y;
	vec3 col = mix(horizon.rgb, top.rgb, sqrt(max(h, 0.0)));
	col = mix(col, below.rgb, clamp(-h * 3.0, 0.0, 1.0));
	if (!AT_CUBEMAP_PASS && h > 0.04 && h < 0.58) {
		float u = (atan(EYEDIR.z, EYEDIR.x) / TAU + 0.5) * 15.0;
		float cell = floor(u);
		float seed = fract(cell * 0.618 + 0.13);
		float spread = fract((cell + 2.0) * cell * 0.1357);
		float base = 0.062 + 0.24 * seed;
		float width = 2.0 + floor(spread * 4.8) + overcast;
		float centre = (fract(cell * 0.37) - 0.5) * (16.0 - width * 2.0);
		float x = (fract(u) - 0.5) * 18.0 - centre;
		float y = (h - base) * 60.0;
		float cap = (seed - 0.5) * width;
		float height = 1.0 + step(abs(x), width - 0.9) + step(abs(x), width - 2.4);
		height += floor(3.0 * spread) * step(abs(x - cap), width * 0.35);
		if (spread > 0.12 && abs(x) < width && y > 0.0 && y < height) {
			vec3 face = mix(horizon.rgb * 1.25, top.rgb, overcast);
			float shade = y < 1.0 ? 0.85 : 1.0;
			col = mix(col, face * shade, mix(0.48, 0.22, overcast));
		}
	}
	if (LIGHT0_ENABLED) {
		float sun = max(0.0, dot(EYEDIR, LIGHT0_DIRECTION));
		col += vec3(1.0, 0.95, 0.8) * (1.0 - overcast) * (0.35 * pow(sun, 48.0) + 3.0 * smoothstep(0.9998, 0.9999, sun));
	}
	COLOR = col;
}
"""
static var _cloud_shader: Shader


static func _cloud_sky(top: Color, horizon: Color, below: Color, cloudy: float) -> ShaderMaterial:
	if _cloud_shader == null:
		_cloud_shader = Shader.new()
		_cloud_shader.code = CLOUDS
	var material := ShaderMaterial.new()
	material.shader = _cloud_shader
	material.set_shader_parameter("top", top)
	material.set_shader_parameter("horizon", horizon)
	material.set_shader_parameter("below", below)
	material.set_shader_parameter("overcast", cloudy)
	return material


## A night sky in the same colours as the plain one, with two curtains of
## northern lights across it, green and violet, drifting slowly. `show` is
## how much of them there is, less under cloud.
const AURORA := """
shader_type sky;
uniform vec4 top : source_color;
uniform vec4 horizon : source_color;
uniform vec4 below : source_color;
uniform float show;
void sky() {
	float h = EYEDIR.y;
	vec3 col = mix(horizon.rgb, top.rgb, pow(clamp(h, 0.0, 1.0), 0.5));
	col = mix(col, below.rgb, clamp(-h * 3.0, 0.0, 1.0));
	if (h > 0.0 && show > 0.0) {
		vec2 p = EYEDIR.xz / (h + 0.4);
		float t = TIME * 0.03;
		float w = p.y * 1.5 + sin(p.x * 0.7 + t * 2.0) * 0.55 + sin(p.x * 2.3 - t * 3.0) * 0.12;
		float green = exp(-pow((w - 0.1) * 3.0, 2.0));
		float violet = exp(-pow((w - 1.5) * 2.2, 2.0));
		float rays = 0.55 + 0.45 * sin(p.x * 14.0 + sin(p.x * 3.0 + t * 5.0) * 2.0 + t * 4.0);
		float fade = smoothstep(0.03, 0.25, h) * (1.0 - smoothstep(0.7, 1.0, h));
		vec3 glow = vec3(0.15, 1.0, 0.5) * green + vec3(0.6, 0.3, 1.0) * violet * 0.8;
		glow += vec3(0.5, 0.2, 0.9) * green * smoothstep(0.5, 1.5, w + 0.8) * 0.4;
		col += glow * rays * fade * 0.85 * show;
	}
	COLOR = col;
}
"""
static var _aurora_shader: Shader

## The soft light everywhere under a black sky (see add_to()).
const SPACE_SHADE := Color("#a7adbb")
## Where the Earth hangs in a space sky, and how big it looks, in radians.
const EARTH_TOWARD := Vector3(0.35, 0.42, -0.84)
const EARTH_SIZE := 0.07

## A black sky with stars and the Earth, half lit by the sun. Stars only go in
## the sky you see, not the light it gives.
const SPACE := """
shader_type sky;
uniform vec4 top : source_color;
uniform vec4 horizon : source_color;
uniform vec4 below : source_color;
uniform vec3 earth_dir;
uniform float earth_size;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col = mix(horizon.rgb, top.rgb, pow(clamp(h, 0.0, 1.0), 0.35));
	col = mix(col, below.rgb, clamp(-h * 3.0, 0.0, 1.0));
	vec3 light = LIGHT0_ENABLED ? LIGHT0_DIRECTION : normalize(vec3(-0.5, 0.6, 0.4));
	if (!AT_CUBEMAP_PASS) {
		if (h > -0.02) {
			vec3 p = d * 240.0;
			vec3 cell = floor(p);
			float n = hash(cell);
			if (n > 0.982) {
				vec3 spot = cell + 0.5 + (vec3(hash(cell + 1.7), hash(cell + 3.1), hash(cell + 5.3)) - 0.5) * 0.5;
				float b = smoothstep(0.45, 0.0, length(p - spot)) * (0.35 + 0.65 * fract(n * 97.0));
				col += vec3(b) * smoothstep(-0.02, 0.06, h);
			}
		}
		if (LIGHT0_ENABLED) {
			col += vec3(1.0, 0.98, 0.92) * smoothstep(0.99985, 0.9999, dot(d, light)) * 4.0;
		}
		float e = dot(d, earth_dir);
		float ang = acos(clamp(e, -1.0, 1.0));
		if (ang < earth_size * 1.25) {
			vec3 right = normalize(cross(earth_dir, vec3(0.0, 1.0, 0.0)));
			vec3 up = cross(right, earth_dir);
			vec2 q = vec2(dot(d, right), dot(d, up)) / sin(earth_size);
			float r = length(q);
			if (r < 1.0) {
				float z = sqrt(1.0 - r * r);
				vec3 n = q.x * right + q.y * up - z * earth_dir;
				vec3 g = vec3(q.x, q.y, z);
				float land = sin(g.x * 6.0 + sin(g.y * 4.0) * 1.6) * sin(g.y * 5.0 + g.z * 3.0) + 0.3 * sin(g.x * 13.0 + g.y * 9.0);
				float cloud = sin(g.x * 9.0 + g.y * 14.0 + sin(g.y * 7.0)) * sin(g.y * 11.0 - g.x * 5.0);
				vec3 ground = mix(vec3(0.08, 0.25, 0.65), vec3(0.25, 0.45, 0.2), smoothstep(0.25, 0.35, land));
				ground = mix(ground, vec3(0.95), smoothstep(0.45, 0.7, cloud) * 0.85);
				ground = mix(ground, vec3(0.95), smoothstep(0.82, 0.95, abs(q.y)));
				float lit = clamp(dot(n, light) * 1.2 + 0.1, 0.0, 1.0);
				vec3 disc = ground * (0.06 + lit * 1.3);
				disc += vec3(0.35, 0.6, 1.0) * smoothstep(0.75, 1.0, r) * (0.15 + lit * 0.6);
				col = mix(col, disc, smoothstep(1.0, 0.97, r));
			} else {
				col += vec3(0.25, 0.45, 0.9) * smoothstep(1.25, 1.0, r) * 0.25;
			}
		}
	}
	COLOR = col;
}
"""
static var _space_shader: Shader


static func _space_sky(top: Color, horizon: Color, below: Color) -> ShaderMaterial:
	if _space_shader == null:
		_space_shader = Shader.new()
		_space_shader.code = SPACE
	var material := ShaderMaterial.new()
	material.shader = _space_shader
	material.set_shader_parameter("top", top)
	material.set_shader_parameter("horizon", horizon)
	material.set_shader_parameter("below", below)
	material.set_shader_parameter("earth_dir", EARTH_TOWARD.normalized())
	material.set_shader_parameter("earth_size", EARTH_SIZE)
	return material


static func _aurora_sky(top: Color, horizon: Color, below: Color, show: float) -> ShaderMaterial:
	if _aurora_shader == null:
		_aurora_shader = Shader.new()
		_aurora_shader.code = AURORA
	var material := ShaderMaterial.new()
	material.shader = _aurora_shader
	material.set_shader_parameter("top", top)
	material.set_shader_parameter("horizon", horizon)
	material.set_shader_parameter("below", below)
	material.set_shader_parameter("show", show)
	return material


## Draws this sun's shadows the cheap way (see Graphics.cheap_shadows()):
## one shadow map, no splits, over a short reach.
static func cheapen(sun: DirectionalLight3D) -> void:
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = minf(sun.directional_shadow_max_distance, CHEAP_REACH)
