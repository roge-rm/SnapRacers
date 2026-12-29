class_name TrackEditorUI
extends Control

## The track editor's panels, laid out like the garage's. The course fills the
## screen and every panel floats over it.
##
## Across the top are the tool buttons for leaving, undo, redo, fitting the
## course in view and the file menu. Down the left is the drawer of pieces with
## a rail of tabs, and the landmarks tab has the big things to put around the
## course. In the top right is one line about the course, which opens into its
## card with its name, laps and theme, anything stopping it being raced and
## Close it up. Test drive and race are along the bottom.
##
## Tap a piece of road and its actions come up in the bottom right, and a
## landmark in hand has its own.

signal piece_chosen(spec: Dictionary)
signal landmark_chosen(prop: String)
signal undo_pressed
signal redo_pressed
signal fit_pressed
signal menu_pressed
signal new_pressed
signal save_pressed
signal load_chosen(path: String)
signal share_pressed
signal name_changed(text: String)
signal laps_changed(laps: int)
signal map_rotation_changed(degrees: float)
signal theme_chosen(theme: String)
signal road_colour_chosen(id: String)
signal hills_chosen(hills: float)
signal weather_chosen(weather: String)
signal time_chosen(time: String)
signal fixed_time_toggled
signal about_changed(text: String)
signal close_up_pressed
signal join_ends_pressed
signal join_accepted
signal join_cancelled
signal dimension_changed(key: String, metres: float)
signal setting_stepped(key: String, direction: int)
signal delete_pressed
signal start_here_pressed
signal reverse_pressed
signal add_after_pressed
signal copy_pressed
signal copy_next_pressed
signal copy_back_pressed
signal copy_cancelled
signal surface_chosen(surface: String)
signal edges_chosen(edges: String)
signal deselect_pressed
signal turn_landmark_pressed
signal turn_landmark_back_pressed
signal size_landmark_pressed
signal drop_landmark_pressed
signal remove_landmark_pressed
signal put_back_landmark_pressed
signal drive_pressed
signal race_pressed

## Shared drawer data, including its row order and mirrored pieces.
const CATEGORIES := TrackCatalogue.CATEGORIES
const CLOSE_FAILED := "Couldn't close this layout with the available pieces. Adjust the final bends or straights and try again."
## The landmarks you can put down, as [name, prop].
const LANDMARKS := [
	["Barn", "barn"], ["Silo", "silo"], ["Windmill", "big_windmill"], ["Church", "church"],
	["Castle", "castle"], ["Castle gate", "castle_gate"], ["Drive through castle", "drive_through_castle"], ["Tower", "tower"], ["Castle wall", "castle_wall"], ["Lighthouse", "lighthouse"],
	["Rocket", "rocket"], ["Radar", "radar"], ["Factory", "factory"], ["Crane", "crane"],
	["Tanks", "tanks"], ["Chimney", "chimney"], ["Pithead", "headframe"], ["Digger", "excavator"],
	["Wind turbine", "wind_turbine"], ["Skyscraper", "skyscraper"], ["Station", "station"], ["Villa", "villa"],
	["Cottage", "cottage"], ["Cabin", "cabin"], ["Trullo", "trullo"], ["Hut on stilts", "stilt_hut"],
	["Ruins", "ruins"], ["Volcano", "volcano"], ["Mountain", "mountain"], ["Lake", "lake"],
	["Pond", "pond"], ["Lava pool", "lava_pool"], ["Slag heap", "slag_heap"], ["Dune", "dune"],
	["Ferris wheel", "ferris_wheel"], ["Pagoda", "pagoda"], ["Old banking", "old_banking"],
	["Oast house", "oast_house"], ["Standing stones", "standing_stones"], ["Control tower", "control_tower"],
	["Crowd on a bank", "spectator_bank"], ["Viewing deck", "viewing_deck"], ["Kart office", "kart_office"],
	["Parked karts", "kart_row"], ["Carousel", "carousel"], ["Drop tower", "drop_tower"], ["Red roof", "red_roof"],
	["Chalet", "chalet"], ["Alpine church", "alpine_church"], ["Cable car", "cable_car"], ["Ski jump", "ski_jump"],
	["Snowy peak", "snowy_peak"], ["Mesa", "mesa"], ["Butte", "butte"], ["Saloon", "saloon"], ["Water tower", "water_tower"],
	["Saguaro", "saguaro"], ["Mine carts", "mine_carts"], ["Windpump", "windpump"],
	["Stepped pyramid", "stepped_pyramid"], ["Stone head", "stone_head"], ["Waterfall", "waterfall"],
	["Rope bridge", "rope_bridge"], ["Treetop walkway", "canopy_walk"], ["Rock tower", "karst"],
	["Jungle hut", "jungle_hut"], ["Parrots", "parrots"],
	["Neon tower", "neon_tower"], ["Lantern gate", "lantern_gate"], ["Tunnel mouth", "tunnel_mouth"],
	["Spire tower", "spire_tower"], ["Clock tower", "clock_tower"], ["Overpass", "overpass"], ["Temple spire", "chedi"],
	["Office block", "city_block"], ["Terraced houses", "townhouses"], ["Double decker bus", "double_decker"],
	["Tuk tuk", "tuk_tuk"], ["Traffic light", "traffic_light"], ["Neon sign", "neon_sign"], ["Phone box", "phone_box"],
	["Hot air balloon", "hot_air_balloon"], ["Airship", "airship"], ["Airship dock", "sky_dock"], ["Waterfall island", "falls_isle"],
	["Rainbow", "rainbow"], ["Weather vane", "weather_vane"], ["Windmill island", "windmill_isle"], ["Sky lighthouse", "sky_lighthouse"],
	["Floating island", "sky_isle"], ["Cloud", "cloud_puff"],
	["Glass dome", "glass_dome"], ["Lander", "lander"], ["Launch gantry", "launch_gantry"], ["Moon rover", "moon_rover"],
	["Crater", "crater"], ["Big crater", "big_crater"],
	["Beach hotel", "beach_hotel"], ["Beach hut", "beach_hut"], ["Lifeguard tower", "lifeguard_tower"], ["Sandcastle", "sandcastle"],
	["Watchtower", "watchtower"], ["Harbour fort", "harbour_fort"], ["Penguins", "penguins"],
	["Condors", "condors"], ["Cranberry bog", "cranberry_bog"], ["Wombats", "wombats"],
	["Rheas", "rheas"], ["Kiwis", "kiwis"], ["Snowmobiles", "snowmobiles"],
	["Capybaras", "capybaras"], ["Turret", "turret"], ["Smokestacks", "smokestacks"], ["Dragon boat", "dragon_boat"],
	["Egg tart stall", "egg_tart_stall"], ["Mine dump", "tailings_dump"], ["Mango tree", "mango_tree"], ["Oryx", "oryx"],
	["Drive through barn", "drive_through_barn"], ["Corn", "corn"], ["Scarecrow", "scarecrow"], ["Hay bales", "bales"], ["Tractor", "tractor"],
	["Market stalls", "market_stalls"], ["Container ship", "container_ship"], ["Drawbridge towers", "drawbridge_towers"], ["Gantry crane", "gantry_crane"],
	["Igloo", "igloo"], ["Iceberg", "iceberg"], ["Icebreaker", "icebreaker"], ["Ice cave", "ice_cave"],
	["Waltzer", "waltzer"], ["Giant teacups", "teacups"], ["Helter skelter", "helter_skelter"], ["Big top", "big_top"], ["Dodgems", "dodgems"],
	["Basalt columns", "basalt_columns"], ["Smoking vent", "smoking_vent"], ["Obsidian", "obsidian"],
	["Hoop-la", "hoopla"], ["Coconut shy", "coconut_shy"], ["Candyfloss stall", "candyfloss_stall"], ["Coaster station", "coaster_station"], ["Bulb arch", "bulb_arch"],
	["Tree", "broadleaf"], ["Maple", "maple"], ["Cherry blossom", "sakura"], ["Gum tree", "gum_tree"],
	["Peach tree", "peach"], ["Lemon tree", "lemon"], ["Cobnut tree", "cobnut_tree"], ["Birch", "birch"], ["Pine", "pine"], ["Snowy pine", "snowy_pine"],
	["Cypress", "cypress"], ["Palm", "palm"], ["Olive tree", "olive"], ["Stone pine", "stone_pine"],
	["Jungle tree", "jungle_tree"], ["Sapling", "jungle_sapling"], ["Cactus", "cactus"], ["Jungle bush", "jungle_bush"],
	["Fern", "fern"], ["Reeds", "reeds"], ["Bush", "bush"], ["Clump of trees", "tree_clump"], ["Hedge row", "hedge_row"],
	["House", "house"], ["Small windmill", "windmill"], ["Stone bridge", "bridge"], ["Snowy chalet", "snowy_chalet"],
	["Tent", "tent"], ["Cows", "cows"], ["Hay bale", "hay"], ["Rocks", "rocks"], ["Red rocks", "red_rocks"], ["Snowman", "snowman"],
	["Containers", "containers"], ["Tire pile", "tire_pile"], ["Pallets", "pallets"],
	["Parasols", "parasols"], ["Windsurfers", "windsurf"], ["Boats", "boats"],
	["Grandstand", "grandstand"], ["Pit building", "pit_building"], ["Billboard", "billboard"], ["Marshal post", "marshal_post"],
	["Flag", "flag"], ["Lamp post", "lamp_post"], ["Fans", "fans"], ["Tire stack", "tire_stack"], ["Barrier stack", "barrier_stack"],
	["Sheep", "sheep"], ["Well", "well"], ["Duck pond", "duck_pond"], ["Beehives", "beehives"],
	["Penguin colony", "penguin_colony"], ["Snowman family", "snowman_family"], ["Ski lift hut", "ski_hut"], ["Sled dogs", "sled_dogs"],
	["Seals on ice", "seals"], ["Ice fishing hut", "ice_fishing_hut"], ["Polar bears", "polar_bear"],
	["Cactus garden", "cactus_garden"], ["Camels", "camels"], ["Oasis", "oasis"], ["Rusty car", "rusty_car"], ["Tumbleweed", "tumbleweed"],
	["Tree house", "tree_house"], ["Monkeys", "monkeys"], ["Temple stairs", "temple_stairs"], ["Totem pole", "totem"],
	["Bus stop", "bus_stop"], ["Fountain", "fountain"], ["Taxi rank", "taxi_rank"], ["Food truck", "food_truck"],
	["Palm hut", "palm_hut"], ["Surfboards", "surfboards"], ["Deck chairs", "deck_chairs"], ["Ice cream van", "ice_cream_van"],
	["Crabs", "crabs"], ["Pier end", "pier_end"],
	["Satellite dish", "satellite_dish"], ["Astronauts", "astronauts"], ["Ring of rocks", "rock_ring"], ["Kites", "kites"], ["Moon flag", "moon_flag"],
	["Swing ride", "swing_ride"], ["Hot dog stand", "hot_dog_stand"], ["Balloon seller", "balloon_seller"],
	["Scoreboard", "scoreboard"], ["Podium", "podium"], ["Start lights", "start_lights"], ["Camera tower", "camera_tower"],
	["Jet skis", "jet_skis"], ["Ferry", "ferry"], ["Swan pedalo", "pedalo"], ["Buoy", "buoy"], ["Duck family", "duck_family"],
]
## The first group, "This theme", has no list here: it's the course theme's
## own props (see _group_props).
const LANDMARK_GROUPS := [
	["This theme", []],
	["Countryside", ["barn", "silo", "big_windmill", "church", "villa", "cottage", "cabin", "trullo", "stilt_hut", "oast_house", "red_roof", "house", "windmill", "bridge", "snowy_chalet", "tent", "cows", "hay", "cranberry_bog", "drive_through_barn", "corn", "scarecrow", "bales", "tractor", "igloo", "sheep", "well", "duck_pond", "beehives"]],
	["Castles", ["castle", "castle_gate", "drive_through_castle", "tower", "castle_wall", "turret", "lighthouse", "ruins", "pagoda", "standing_stones"]],
	["Industry", ["rocket", "radar", "factory", "crane", "tanks", "chimney", "headframe", "excavator", "wind_turbine", "slag_heap", "containers", "tire_pile", "pallets", "smokestacks", "tailings_dump", "market_stalls", "container_ship", "drawbridge_towers", "gantry_crane", "icebreaker"]],
	["Nature", ["volcano", "mountain", "lake", "pond", "lava_pool", "rocks", "red_rocks", "snowman", "condors", "wombats", "rheas", "kiwis", "capybaras", "oryx", "iceberg", "ice_cave", "basalt_columns", "smoking_vent", "obsidian", "polar_bear", "seals", "tumbleweed"]],
	["Trees & plants", ["broadleaf", "maple", "sakura", "gum_tree", "peach", "lemon", "cobnut_tree", "birch", "pine", "snowy_pine", "cypress", "palm", "olive", "stone_pine", "jungle_tree", "jungle_sapling", "cactus", "jungle_bush", "fern", "reeds", "bush", "tree_clump", "hedge_row", "mango_tree"]],
	["Trackside", ["grandstand", "pit_building", "billboard", "marshal_post", "flag", "lamp_post", "fans", "tire_stack", "barrier_stack", "snowmobiles", "dragon_boat", "egg_tart_stall", "hoopla", "coconut_shy", "candyfloss_stall", "bulb_arch", "scoreboard", "podium", "start_lights", "camera_tower"]],
	["Parks", ["station", "ferris_wheel", "old_banking", "control_tower", "spectator_bank", "viewing_deck", "kart_office", "kart_row", "carousel", "drop_tower", "waltzer", "teacups", "helter_skelter", "big_top", "dodgems", "coaster_station", "swing_ride", "hot_dog_stand", "balloon_seller"]],
	["Alpine", ["chalet", "alpine_church", "cable_car", "ski_jump", "snowy_peak", "snowman_family", "ski_hut", "sled_dogs"]],
	["Desert", ["dune", "mesa", "butte", "saloon", "water_tower", "saguaro", "mine_carts", "windpump", "cactus_garden", "camels", "oasis", "rusty_car", "tumbleweed"]],
	["Jungle", ["stepped_pyramid", "stone_head", "waterfall", "rope_bridge", "canopy_walk", "karst", "jungle_hut", "parrots", "tree_house", "monkeys", "temple_stairs", "totem"]],
	["City", ["skyscraper", "neon_tower", "lantern_gate", "tunnel_mouth", "spire_tower", "clock_tower", "overpass", "chedi", "city_block", "townhouses", "double_decker", "tuk_tuk", "traffic_light", "neon_sign", "phone_box", "billboard", "bus_stop", "fountain", "taxi_rank", "food_truck"]],
	["Beach", ["beach_hotel", "beach_hut", "lifeguard_tower", "sandcastle", "watchtower", "harbour_fort", "penguins", "parasols", "windsurf", "boats", "palm_hut", "surfboards", "deck_chairs", "ice_cream_van", "crabs", "pier_end"]],
	["On water", ["boats", "windsurf", "jet_skis", "pedalo", "duck_family", "buoy", "ferry", "container_ship", "icebreaker"]],
	["Sky", ["hot_air_balloon", "airship", "sky_dock", "falls_isle", "rainbow", "weather_vane", "windmill_isle", "sky_lighthouse", "sky_isle", "cloud_puff", "kites", "rock_ring"]],
	["Moon", ["glass_dome", "lander", "launch_gantry", "moon_rover", "crater", "big_crater", "satellite_dish", "astronauts", "rock_ring", "moon_flag"]],
	["Polar", ["penguins", "igloo", "iceberg", "icebreaker", "ice_cave", "snowmobiles", "snowman", "snowy_pine", "snowy_peak", "snowy_chalet", "penguin_colony", "snowman_family", "ski_hut", "sled_dogs", "seals", "ice_fishing_hut", "polar_bear"]],
]
const SURFACES := [["Road", "asphalt"], ["Concrete", "concrete"], ["Dirt", "dirt"], ["Gravel", "gravel"], ["Grass", "grass"], ["Mud", "mud"], ["Sand", "sand"], ["Shallows", "shallows"], ["Ice", "ice"]]
## "Auto" has walls only where you'd fall off, and grass runoff everywhere
## else (see TrackPiece.edges).
const EDGES := [["Auto", "auto"], ["Walls", "walls"], ["Left open", "left_open"], ["Right open", "right_open"], ["Open", "open"]]
## How much the ground rises and falls around the course, in metres (see
## TrackPath.hills).
const HILLS := [["Flat", "0"], ["Gentle", "4"], ["Rolling", "8"], ["Lumpy", "12"], ["Hilly", "16"], ["Steep", "20"]]
## What each theme is called on its button.
const THEME_NAMES := {
	"orchard": "Orchard", "trulli": "Olive groves", "lake": "Lakeside", "mine": "Coal mine",
	"delta": "River delta", "pit": "Open pit", "industry": "Factories", "amber": "Old town",
	"timber": "Mountains", "frost": "Snow", "desert": "Desert city", "railway": "Railway",
	"windmill": "Windmills", "space": "Space centre", "volcano": "Volcano", "castle": "Castle",
	"sakura": "Cherry blossom", "ardennes": "Forest hills", "royal_park": "Royal park", "golden_hills": "Golden hills",
	"gran_canaria": "Beach", "sardinia": "Rocky coast", "malta": "Harbour", "phillip_island": "Penguin coast",
	"island": "Island", "kent_downs": "Kent downs", "brittany": "Brittany", "varmland": "Swedish pines", "trondelag": "Norway",
	"hall_red": "Red hall", "hall_green": "Green hall", "hall_blue": "Blue hall", "hall_neon": "Neon hall",
	"stadium_football": "Football stadium", "stadium_speedway": "Speedway", "stadium_baseball": "Ballpark",
	"stadium_arena": "Dirt arena", "stadium_ice": "Ice arena", "stadium_athletics": "Athletics stadium",
	"park_wonder": "Theme park", "park_lake": "Lakeside park", "park_carolina": "Pine park", "park_desert": "Desert park",
	"alps_meadow": "Alpine meadow", "alps_snow": "Ski resort", "alps_lake": "Alpine lake", "alps_pass": "Mountain pass",
	"canyon_cactus": "Cactus desert", "canyon_ranch": "Desert ranch", "canyon_mesa": "Canyon rim", "canyon_mine": "Gold mine",
	"jungle_canopy": "Rainforest", "jungle_falls": "Jungle waterfall", "jungle_temple": "Jungle temple", "jungle_swamp": "Jungle swamp",
	"city_tokyo": "Neon city", "city_dubai": "City of towers", "city_london": "Old city", "city_bangkok": "Busy city",
	"sky": "Sky", "sky_falls": "Sky waterfalls", "sky_isles": "Sky islands", "sky_port": "Airship port", "sky_balloons": "Balloon festival",
	"farm_fields": "Farm fields", "farm_corn": "Cornfield",
	"harbour_docks": "Fishing docks", "harbour_yard": "Container yard", "harbour_quay": "Harbour quay", "harbour_breakwater": "Breakwater",
	"polar_plain": "Polar plain", "polar_glacier": "Glacier", "polar_fjord": "Frozen fjord", "polar_night": "Polar night",
	"fair_rides": "Fairground", "fair_coaster": "Rollercoaster fair",
	"volcano_ash": "Ash plain", "volcano_bluffs": "Basalt bluffs", "volcano_caldera": "Caldera", "volcano_night": "Pumice slopes",
	"moon_base": "Moon base", "moon_leap": "Lunar ridge", "moon_rim": "Crater rim",
}
const DANGER := BuilderStyle.DANGER
## How far the race buttons sit up from the bottom of the screen.
const BOTTOM_GAP := -14.0
const DATA := BuilderStyle.DATA
## The piece panel's surface and wall buttons: how many in a row, how big and
## how far apart. Together they set how wide the panel is.
const CHOICE_COLUMNS := 5
const CHOICE_SIZE := Vector2(104, 48)
const CHOICE_GAP := 4
## What the outer buttons change a length by, in metres.
const BIG_STEP := 8.0

var _toolbar: PanelContainer
var _undo: IconButton
var _redo: IconButton
var _file_menu: PopupMenu

var _drawer: PanelContainer
var _drawer_row: HBoxContainer
var _rail_box: RailBox
var _rail: Array[IconButton] = []
var _heading: Label
## How many squares are painted, out of the most there can be, beside the
## Paint tab's heading while there's a type to paint.
var _paint_count: Label
var _tiles: GridContainer
var _drawer_clearance: Control
var _category := 0
var _group_row: ScrollContainer
var _group_pills: Array[Button] = []
## Which of LANDMARK_GROUPS the landmark tab shows.
var _landmark_group := 0
var _theme_id := ""
## What the Paint tab paints: a type from PaintedAreas.TYPES, or "" for the
## eraser, and how many squares across the brush is.
var paint_type := "mud"
var paint_brush := 1
## What the Ground tab does: one of GroundBrush.TOOLS, and how many squares
## across the brush is (1, 3 or 5) and how fast it works (one of
## GroundBrush.SPEEDS).
var ground_tool := "raise"
var ground_brush := 3
var ground_speed: int = GroundBrush.DEFAULT_SPEED
## What the Lake and River tools make: "water" or "lava".
var water_type := "water"
## Whether the Ground tab is offered: not indoors.
var _ground_offered := true
var _tile_memory: Dictionary = {}
var _pictures: LandmarkThumbnails

var _chip: Button
var _card: PanelContainer
var _name_label: Label
var _about_label: Label
var _about_edit: LineEdit
var _fixed_time: Button
var _problems_label: Label
var _laps_label: Label
var _map_rotation_label: Label
var _map_preview: CourseOutlineView
var _road_colours: Dictionary = {}
var _hills: Dictionary = {}
var _weathers: Dictionary = {}
var _times: Dictionary = {}
var _close_up: Button
var _start_here: Button
var _reverse: Button
var _join_ends: Button
var _join_actions: PanelContainer
var _join_accept: Button
var _join_restore_card := false
var _copy_actions: PanelContainer
var _copy_title: Label
var _copy_next: Button
var _copy_back: Button
var _themes: Dictionary = {}

var _actions: PanelContainer
var _action_words: BoxContainer
var _action_title: Label
var _action_dimensions: Label
var _setting_grid: GridContainer
var _length: SpinBox
var _length_row: HBoxContainer
## The 8 m buttons at the ends of the Length row.
var _length_less: Button
var _length_more: Button
var _sideways: SpinBox
var _sideways_row: HBoxContainer
var _island: SpinBox
var _island_row: HBoxContainer
var _steppers := {}
var _surfaces: Dictionary = {}
var _road_strip: StyleBoxFlat
var _edges: Dictionary = {}
var _landmark_actions: PanelContainer
var _landmark_title: Label
var _actions_scroll: ScrollContainer
var _actions_body: VBoxContainer

var _bottom: VBoxContainer
var _safe: SafeArea
var _status: Label
var _status_panel: PanelContainer
var _race: Button
var _toast_left := 0.0
var _hint := ""
var _problem_count := 0

var _load_popup: EditorLoadWindow
var _new_dialog: ConfirmationDialog
var _name_dialog: ConfirmationDialog
var _name_edit: LineEdit
var _close_failure: AcceptDialog
var _course_name := ""
## Whether the course is up in the sky, so the landmarks under the road are
## offered too.
var _in_sky := false


func _ready() -> void:
	theme = MenuStyle.theme()
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_pictures = LandmarkThumbnails.new()
	_pictures.ready_for.connect(_show_picture)
	add_child(_pictures)
	_build_toolbar()
	_build_drawer()
	_build_card()
	_build_actions()
	_build_bottom()
	_build_dialogs()
	_show_category(0)
	show_selection(-1, {})
	var safe := SafeArea.new()
	add_child(safe)
	for panel in [_toolbar, _chip, _card, _actions, _join_actions, _copy_actions, _landmark_actions, _bottom]:
		safe.watch(panel)
	safe.watch(_drawer, true)
	safe.flow(_rail_box)
	safe.flow(_drawer_row, 1)
	_safe = safe
	_bottom.resized.connect(_fit_actions)
	resized.connect(_fit_actions)
	_lift_actions()


## Gives the piece panel's rows as much height as the screen allows, and
## scrolls them past that.
func _fit_actions() -> void:
	if _actions_scroll == null or size.y <= 0.0:
		return
	var top := _toolbar.get_global_rect().end.y + 6.0
	var room := size.y + BOTTOM_GAP - _bottom.size.y - 8.0 - top
	var chrome := _actions.get_combined_minimum_size().y - _actions_scroll.get_combined_minimum_size().y
	_actions_scroll.custom_minimum_size.y = 0.0
	var wanted := _actions_body.get_combined_minimum_size().y
	chrome = _actions.get_combined_minimum_size().y - _actions_scroll.get_combined_minimum_size().y
	_actions_scroll.custom_minimum_size.y = clampf(room - chrome, 80.0, wanted)
	_lift_actions()
	_actions.offset_top = _actions.offset_bottom - (chrome + _actions_scroll.custom_minimum_size.y)
	_safe.moved(_actions)


## The piece and landmark panels sit over the race buttons, which they'd
## cover otherwise. Built on where the buttons were put, before SafeArea
## moves anything.
func _lift_actions() -> void:
	for panel in [_actions, _join_actions, _copy_actions, _landmark_actions]:
		panel.offset_bottom = BOTTOM_GAP - _bottom.size.y - 8.0
		_safe.moved(panel)


## The race buttons keep clear of the card and the drawer, and the card ends
## above the piece or landmark panel when one's up.
func _keep_clear() -> void:
	BuilderStyle.slide_clear(_bottom, [_drawer], [_card, _actions, _join_actions, _copy_actions, _landmark_actions])
	# Leave room to scroll every part above the race buttons on narrow screens.
	var drawer_rect := _drawer.get_global_rect()
	var buttons_rect := _bottom.get_global_rect()
	var clearance := 0.0
	if drawer_rect.intersects(buttons_rect):
		clearance = maxf(0.0, drawer_rect.end.y - buttons_rect.position.y + 8.0)
	_drawer_clearance.custom_minimum_size.y = clearance
	var bottom := 1.0
	if size.y > 0.0:
		for panel: Control in [_actions, _join_actions, _copy_actions, _landmark_actions]:
			if panel.visible:
				bottom = minf(bottom, panel.get_global_rect().position.y / size.y)
	if not is_equal_approx(_card.anchor_bottom, bottom):
		_card.set_anchor(SIDE_BOTTOM, bottom, true, false)


## Whether this screen position is on one of the panels instead of the course.
func is_over_ui(pos: Vector2) -> bool:
	if _load_popup.visible or _new_dialog.visible or _name_dialog.visible or _file_menu.visible or _close_failure.visible:
		return true
	for panel in [_toolbar, _drawer, _chip, _card, _actions, _join_actions, _copy_actions, _landmark_actions, _bottom]:
		if panel.is_visible_in_tree() and panel.get_global_rect().has_point(pos):
			return true
	return false


# What the editor tells the panels.

## The course's name, length and laps on the chip, and its card.
func show_course(course: CourseDesign, length: float, problems: Array[String], can_close: bool, outline_track: TrackPath = null, warnings: Array[String] = []) -> void:
	_course_name = course.name
	if course.theme != _theme_id:
		_theme_id = course.theme
		if _category == CATEGORIES.size():
			_show_category(_category)
	var in_sky: bool = Scenery.theme_named(course.theme).get("void", false)
	if in_sky != _in_sky:
		_in_sky = in_sky
		if _category == CATEGORIES.size():
			_show_category(_category)
	_chip.text = "%s · %d m · %d lap%s" % [course.name, roundi(length), course.laps, "" if course.laps == 1 else "s"]
	_name_label.text = course.name
	_about_label.text = "%d pieces, %d m a lap" % [course.pieces.size(), roundi(length)]
	_laps_label.text = "%d lap%s" % [course.laps, "" if course.laps == 1 else "s"]
	_map_rotation_label.text = "Map rotation %d°" % roundi(course.map_rotation)
	_map_preview.show_track(outline_track if outline_track != null else course.track())
	for id in _themes:
		BuilderStyle.show_swatch(_themes[id], Color(Scenery.theme_named(id).ground).darkened(0.35), id == course.theme)
	for id in _road_colours:
		BuilderStyle.show_swatch(_road_colours[id], TrackPath.ROAD_COLOURS[id][1], id == course.road_colour)
	_road_strip.bg_color = TrackBuilder.surface_colour("asphalt", course.road_colour)
	# A ground map takes the place of the hills, so none of them is picked.
	for id in _hills:
		MenuStyle.mark(_hills[id], course.ground == null and is_equal_approx(float(id), course.hills))
	var offered: bool = not Scenery.theme_named(course.theme).get("indoor", false)
	if offered != _ground_offered:
		_ground_offered = offered
		_rail[CATEGORIES.size() + 2].visible = offered
		if not offered and sculpting():
			_show_category(0)
	for id in _weathers:
		MenuStyle.mark(_weathers[id], id == course.weather)
	for id in _times:
		MenuStyle.mark(_times[id], id == course.time)
	_fixed_time.disabled = course.time == Conditions.RANDOM
	MenuStyle.mark(_fixed_time, course.fixed_time and course.time != Conditions.RANDOM)
	if not _about_edit.has_focus() and _about_edit.text != course.about:
		_about_edit.text = course.about
	var listed := problems + warnings
	_problems_label.text = "\n".join(listed.map(func(p): return "• " + p))
	_problems_label.visible = not listed.is_empty()
	_close_up.visible = can_close
	_join_ends.visible = can_close
	_problem_count = problems.size()
	_chip.add_theme_color_override("font_color", DANGER if _problem_count > 0 else DATA)
	_race.disabled = _problem_count > 0
	_show_status()


## Whether the road comes back around to the start, for what only a finished
## course can do.
func show_closed(closed: bool) -> void:
	_start_here.visible = closed
	_reverse.visible = closed


func set_undo_state(can_undo: bool, can_redo: bool) -> void:
	_undo.disabled = not can_undo
	_redo.disabled = not can_redo


## The piece picked out, or -1 for none.
func show_selection(index: int, spec: Dictionary) -> void:
	_actions.visible = index != -1
	if index == -1:
		return
	_fit_actions.call_deferred()
	_action_title.text = "%d · %s" % [index + 1, TrackCatalogue.piece_name(spec)]
	_action_dimensions.text = TrackCatalogue.dimensions(spec)
	_action_dimensions.tooltip_text = _action_dimensions.text
	_fit_action_words()
	var adjustable := TrackPiece.adjustable_spec(spec)
	for row in [_length_row, _sideways_row, _island_row]:
		row.visible = false
	if not adjustable.is_empty():
		var split: bool = adjustable.type == "adjustable_split"
		_length.set_block_signals(true)
		_length.min_value = TrackPiece.SPLIT_LEAST_METRES if split else TrackCatalogue.least_metres(adjustable) if adjustable.type == "adjustable_offset" else 0.25
		_length.max_value = TrackPiece.SPLIT_MOST_METRES if split else TrackPiece.MAX_METRES
		_length.set_value_no_signal(float(adjustable.metres))
		_length.set_block_signals(false)
		_length_row.visible = true
		_sideways_row.visible = adjustable.type == "adjustable_offset"
		_sideways.set_value_no_signal(float(adjustable.get("shift", 0.0)))
		_island_row.visible = split
		_island.set_value_no_signal(float(adjustable.get("island", TrackPiece.SPLIT_ISLAND)))
	for key in _steppers:
		_show_stepper(key, spec)
	var shown := _setting_grid.get_children().filter(func(row: Control) -> bool: return row.visible).size()
	_setting_grid.visible = shown > 0
	# Length on its own fills the row, with the 8 m buttons at its ends.
	var alone := shown == 1 and _length_row.visible
	_setting_grid.columns = 1 if alone else 2
	_length_less.visible = alone
	_length_more.visible = alone
	_fit_actions.call_deferred()
	var surface: String = spec.get("surface", "asphalt")
	for id in _surfaces:
		MenuStyle.mark(_surfaces[id], id == surface)
	var edges: String = spec.get("edges", "auto")
	for id in _edges:
		MenuStyle.mark(_edges[id], id == edges)


## Puts the piece's dimensions beside its name when there's room, or under it.
func _fit_action_words() -> void:
	var needed := float(UiKit.GAP_M)
	for label: Label in [_action_title, _action_dimensions]:
		needed += label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	var room := CHOICE_COLUMNS * (CHOICE_SIZE.x + CHOICE_GAP) - CHOICE_GAP - IconButton.SIZE - UiKit.GAP_S
	_action_words.vertical = needed > room
	_action_words.add_theme_constant_override("separation", 0 if _action_words.vertical else UiKit.GAP_M)
	_action_title.clip_text = _action_words.vertical


func _show_race_buttons() -> void:
	_race.get_parent().visible = not (_join_actions.visible or _copy_actions.visible or _landmark_actions.visible)


func show_join_preview(on: bool, restore_controls := false) -> void:
	_join_actions.visible = on
	_show_race_buttons()
	if on:
		_join_restore_card = _card.visible
		_card.hide()
		_actions.hide()
		_join_accept.grab_focus()
	else:
		var focused := get_viewport().gui_get_focus_owner()
		if focused != null and _join_actions.is_ancestor_of(focused):
			focused.release_focus()
		if restore_controls:
			_card.visible = _join_restore_card
			(_join_ends if _card.visible else _chip).grab_focus()


## The panel for copying a run of pieces, or none for no `title`. `placing` is
## picking where the copy goes, after picking which pieces.
func show_copy(title: String, placing := false) -> void:
	var opening := title != "" and not _copy_actions.visible
	_copy_actions.visible = title != ""
	_show_race_buttons()
	if title == "":
		var focused := get_viewport().gui_get_focus_owner()
		if focused != null and _copy_actions.is_ancestor_of(focused):
			focused.release_focus()
		return
	_copy_title.text = title
	_copy_next.text = ("Place" if placing else "Choose where").to_upper()
	_copy_back.text = ("Back" if placing else "Cancel").to_upper()
	show_copy_fits(true)
	if opening:
		_actions.hide()
		_copy_next.grab_focus()


## Dims Place where the copy won't fit. It can still be pressed, to say why.
func show_copy_fits(fits: bool) -> void:
	_copy_next.modulate.a = 1.0 if fits else 0.4


## Whether a landmark's in hand, being put down, and which.
func show_landmark_in_hand(on: bool, prop := "") -> void:
	if on:
		var known := LANDMARKS.filter(func(l: Array) -> bool: return l[1] == prop)
		_landmark_title.text = known[0][0] if not known.is_empty() else prop.capitalize()
	_landmark_actions.visible = on
	_show_race_buttons()
	if on:
		_actions.visible = false


func set_hint(text: String) -> void:
	_hint = text
	_show_status()


## A message for a few seconds, like "Saved".
func toast(text: String) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", UiKit.WHITE)
	_status_panel.visible = true
	_toast_left = 2.5


func show_close_failure() -> void:
	_close_failure.popup_centered(Vector2i(440, 0))


func _show_status() -> void:
	if _toast_left > 0.0:
		return
	if _problem_count > 0 and _hint == "":
		_status.text = "%d thing%s to fix before it can race (see the card)" % [_problem_count, "" if _problem_count == 1 else "s"]
		_status.add_theme_color_override("font_color", DANGER)
	else:
		_status.text = _hint
		_status.add_theme_color_override("font_color", UiKit.SOFT)
	_status_panel.visible = _status.text != ""


func _process(delta: float) -> void:
	_keep_clear()
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0:
			_show_status()


# Building the panels.

func _build_toolbar() -> void:
	var close := IconButton.new("close", "Leave the track editor")
	close.pressed.connect(func() -> void: menu_pressed.emit())
	_undo = IconButton.new("undo", "Undo")
	_undo.pressed.connect(func() -> void: undo_pressed.emit())
	_redo = IconButton.new("redo", "Redo")
	_redo.pressed.connect(func() -> void: redo_pressed.emit())
	var fit := IconButton.new("fit", "Fit the course in view")
	fit.pressed.connect(func() -> void: fit_pressed.emit())
	var more := IconButton.new("more", "Save, load, share or start again")
	_toolbar = BuilderStyle.toolbar([[close], [_undo, _redo], [fit], [more]])
	add_child(_toolbar)
	_toolbar.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	_toolbar.grow_horizontal = GROW_DIRECTION_BOTH
	_toolbar.offset_top = 8.0
	_file_menu = BuilderStyle.menu(["Save", "Load", "Rename", "Share", "New course"])
	add_child(_file_menu)
	_file_menu.id_pressed.connect(_on_file_menu)
	more.pressed.connect(func() -> void:
		var rect := more.get_global_rect()
		_file_menu.popup(Rect2i(Vector2i(rect.position + Vector2(0, rect.size.y + 6)), Vector2i(220, 0))))


func _on_file_menu(id: int) -> void:
	match id:
		0:
			save_pressed.emit()
		1:
			_open_load()
		2:
			_open_rename()
		3:
			share_pressed.emit()
		4:
			_new_dialog.popup_centered()


func _build_drawer() -> void:
	_drawer = PanelContainer.new()
	add_child(_drawer)
	_drawer.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	_drawer.offset_left = 8.0
	_drawer.offset_top = 8.0
	_drawer.offset_bottom = -8.0
	var row := HBoxContainer.new()
	_drawer.add_child(row)
	# The rail of tabs down the edge.
	var rail := BuilderStyle.dress_drawer(_drawer, row)
	_rail_box = rail
	_drawer_row = row
	var tabs: Array = CATEGORIES.map(func(c): return [c[0], c[1]]) + [["Landmarks", "landmarks"], ["Paint", "paint"], ["Ground", "ground"]]
	for i in tabs.size():
		var tab := BuilderStyle.rail_tab(tabs[i][1], tabs[i][0])
		# Shorter than the garage's, so all ten fit round a camera hole.
		tab.custom_minimum_size.y = 56.0
		tab.pressed.connect(_show_category.bind(i))
		rail.add_child(tab)
		_rail.append(tab)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	row.add_child(column)
	_heading = Label.new()
	_heading.theme_type_variation = "ShelfLabel"
	_heading.custom_minimum_size.y = 40.0
	_heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var top := HBoxContainer.new()
	column.add_child(top)
	_heading.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(_heading)
	_paint_count = Label.new()
	_paint_count.theme_type_variation = "SmallLabel"
	_paint_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_paint_count.visible = false
	top.add_child(_paint_count)
	# One pill per landmark group, in a row you can drag or step along.
	_group_row = ScrollContainer.new()
	_group_row.follow_focus = true
	_group_row.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_group_row.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_group_row)
	# A thin bar to drag, and the mouse wheel scrolls the row sideways.
	var bar := _group_row.get_h_scroll_bar()
	bar.custom_minimum_size.y = 8.0
	_group_row.custom_minimum_size.y = 56.0
	var rail_box := StyleBoxFlat.new()
	rail_box.bg_color = Color(1, 1, 1, 0.12)
	rail_box.set_corner_radius_all(4)
	var grab_box := StyleBoxFlat.new()
	grab_box.bg_color = Color(1, 1, 1, 0.5)
	grab_box.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("scroll", rail_box)
	bar.add_theme_stylebox_override("grabber", grab_box)
	bar.add_theme_stylebox_override("grabber_highlight", grab_box)
	bar.add_theme_stylebox_override("grabber_pressed", grab_box)
	_group_row.gui_input.connect(_group_row_input)
	_group_row.resized.connect(func() -> void: _show_group_pill.call_deferred())
	var pills := HBoxContainer.new()
	pills.add_theme_constant_override("separation", 4)
	_group_row.add_child(pills)
	for i in LANDMARK_GROUPS.size():
		var pill := MenuStyle.button(LANDMARK_GROUPS[i][0], _choose_landmark_group.bind(i))
		pill.theme_type_variation = "ChoiceButton"
		pill.custom_minimum_size = Vector2(0, 48)
		pills.add_child(pill)
		_group_pills.append(pill)
	_landmark_group = _saved_landmark_group()
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_tiles = GridContainer.new()
	_tiles.columns = 2
	_tiles.add_theme_constant_override("h_separation", 4)
	_tiles.add_theme_constant_override("v_separation", 4)
	scroll.add_child(_tiles)
	_drawer_clearance = Control.new()
	_drawer_clearance.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_child(_drawer_clearance)


func _show_category(index: int) -> void:
	var focused := get_viewport().gui_get_focus_owner()
	var restore_focus := focused != null and _tiles.is_ancestor_of(focused)
	_category = index
	for i in _rail.size():
		_rail[i].on = i == index
	for child in _tiles.get_children():
		_tiles.remove_child(child)
		child.queue_free()
	_group_row.visible = index == CATEGORIES.size()
	_paint_count.visible = painting() and paint_type != ""
	if index == CATEGORIES.size() + 1:
		_heading.text = "PAINT"
		_add_paint_tiles()
	elif index == CATEGORIES.size() + 2:
		_heading.text = "GROUND"
		_add_ground_tiles()
	elif index < CATEGORIES.size():
		_heading.text = CATEGORIES[index][0].to_upper()
		for row in CATEGORIES[index][2]:
			for entry in row:
				_add_piece_tile(entry)
	else:
		_heading.text = "LANDMARKS"
		_group_pills[0].visible = not _group_props(0).is_empty()
		if _landmark_group == 0 and not _group_pills[0].visible:
			_landmark_group = 1
		for i in _group_pills.size():
			MenuStyle.mark(_group_pills[i], i == _landmark_group)
		_show_group_pill.call_deferred()
		var group: Array = _group_props(_landmark_group)
		var offered := LANDMARKS.filter(func(l):
			return (_in_sky or not l[1] in Props.BELOW_ROAD) and l[1] in group)
		_pictures.take(offered.map(func(l): return l[1]))
		for entry in offered:
			var prop: String = entry[1]
			var tile := _tile(entry[0])
			tile.set_meta("prop", prop)
			tile.icon = LandmarkThumbnails.picture(prop)
			tile.tapped.connect(func() -> void: landmark_chosen.emit(prop))
			_add_palette_tile(tile, prop)
	if restore_focus and not brushing():
		_restore_palette_focus.call_deferred()


## Whether the Paint tab is open.
func painting() -> bool:
	return _category == CATEGORIES.size() + 1


## Whether the Ground tab is open.
func sculpting() -> bool:
	return _category == CATEGORIES.size() + 2


## Whether a tab with a brush on the course is open, Paint or Ground.
func brushing() -> bool:
	return painting() or sculpting()


## How many rail tabs there are, shown or not.
func tab_count() -> int:
	return _rail.size()


## The tab `by` along from the open one, past any that are hidden.
func next_tab(by: int) -> int:
	var at := _category
	for i in _rail.size():
		at = posmod(at + by, _rail.size())
		if _rail[at].visible:
			return at
	return _category


func choose_ground_tool(tool: String) -> void:
	ground_tool = tool
	_show_category(_category)


## Raise to Lower and back, and anything else to Raise.
func flip_raise_lower() -> void:
	choose_ground_tool("lower" if ground_tool == "raise" else "raise")


## Water to lava and back, for the Lake and River tools.
func toggle_water_type() -> void:
	water_type = "lava" if water_type == "water" else "water"
	_show_category(_category)


func cycle_ground_brush() -> void:
	ground_brush = ground_brush + 2 if ground_brush < 9 else 1
	_show_category(_category)


func cycle_ground_speed() -> void:
	var at: int = GroundBrush.SPEEDS.find(ground_speed)
	ground_speed = GroundBrush.SPEEDS[(at + 1) % GroundBrush.SPEEDS.size()]
	_show_category(_category)


func choose_paint(type: String) -> void:
	paint_type = type
	_show_category(_category)


## Shows how many squares the course has painted.
func show_paint_count(count: int) -> void:
	_paint_count.text = "%d / %d" % [count, PaintedAreas.MOST_SQUARES]
	_paint_count.add_theme_color_override("font_color", DANGER if count >= PaintedAreas.MOST_SQUARES else DATA)


func toggle_eraser() -> void:
	choose_paint(_last_paint if paint_type == "" else "")


func cycle_brush() -> void:
	paint_brush = 3 if paint_brush == 1 else 1
	_show_category(_category)


var _last_paint := "mud"


## A tile for each type of ground, the eraser, the brush size and Done.
func _add_paint_tiles() -> void:
	for type: String in PaintedAreas.TYPES:
		var tile := _tile("")
		_name_tile(tile, PaintedAreas.TYPES[type].name)
		var swatch := ColorRect.new()
		swatch.color = PaintedAreas.TYPES[type].colour
		swatch.mouse_filter = MOUSE_FILTER_IGNORE
		tile.add_child(swatch)
		swatch.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		swatch.offset_left = 14.0
		swatch.offset_right = -14.0
		swatch.offset_top = 10.0
		swatch.offset_bottom = -50.0
		BuilderStyle.dress_tile(tile, paint_type == type)
		tile.tapped.connect(func() -> void:
			_last_paint = type
			choose_paint(type))
		_add_palette_tile(tile, type)
	var eraser := _tile("")
	_name_tile(eraser, "Eraser")
	var rubber := ColorRect.new()
	rubber.color = Color("#f2a7b8")
	rubber.mouse_filter = MOUSE_FILTER_IGNORE
	rubber.custom_minimum_size = Vector2(52, 28)
	rubber.size = Vector2(52, 28)
	rubber.rotation = deg_to_rad(-20.0)
	rubber.position = Vector2(26, 44)
	eraser.add_child(rubber)
	BuilderStyle.dress_tile(eraser, paint_type == "")
	eraser.tapped.connect(choose_paint.bind(""))
	_add_palette_tile(eraser, "eraser")
	var brush := _tile("")
	_name_tile(brush, "Brush %d" % paint_brush)
	var size_box := ColorRect.new()
	size_box.color = UiKit.WHITE
	size_box.mouse_filter = MOUSE_FILTER_IGNORE
	brush.add_child(size_box)
	size_box.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	var side := 12.0 * paint_brush
	size_box.offset_left = -side * 0.5
	size_box.offset_right = side * 0.5
	size_box.offset_top = 28.0 - side * 0.5
	size_box.offset_bottom = 28.0 + side * 0.5
	brush.tapped.connect(cycle_brush)
	_add_palette_tile(brush, "brush")
	var done := _tile("")
	_name_tile(done, "Done")
	var tick := Line2D.new()
	tick.points = PackedVector2Array([Vector2(34, 36), Vector2(46, 50), Vector2(72, 20)])
	tick.width = 8.0
	tick.default_color = UiKit.WHITE
	tick.joint_mode = Line2D.LINE_JOINT_ROUND
	done.add_child(tick)
	done.tapped.connect(_show_category.bind(0))
	_add_palette_tile(done, "done")


## A tile for each of the Ground tab's tools, water or lava, then the brush
## size and Done.
func _add_ground_tiles() -> void:
	for tool: String in GroundBrush.TOOLS + GroundBrush.WATER_TOOLS:
		var tile := _tile("")
		_name_tile(tile, GroundBrush.NAMES[tool])
		var picture := GroundToolIcon.new(tool)
		tile.add_child(picture)
		picture.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		picture.offset_bottom = -46.0
		BuilderStyle.dress_tile(tile, ground_tool == tool)
		tile.tapped.connect(choose_ground_tool.bind(tool))
		_add_palette_tile(tile, tool)
	var kind := _tile("")
	_name_tile(kind, "Lava" if water_type == "lava" else "Water")
	var swatch := ColorRect.new()
	swatch.color = PaintedAreas.TYPES[water_type].colour
	swatch.mouse_filter = MOUSE_FILTER_IGNORE
	kind.add_child(swatch)
	swatch.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	swatch.offset_left = 14.0
	swatch.offset_right = -14.0
	swatch.offset_top = 10.0
	swatch.offset_bottom = -50.0
	kind.tapped.connect(toggle_water_type)
	_add_palette_tile(kind, "water_type")
	var brush := _tile("")
	_name_tile(brush, "Brush %d" % ground_brush)
	var size_ring := GroundToolIcon.new("brush", ground_brush)
	brush.add_child(size_ring)
	size_ring.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	size_ring.offset_bottom = -46.0
	brush.tapped.connect(cycle_ground_brush)
	_add_palette_tile(brush, "brush")
	var speed := _tile("")
	_name_tile(speed, "Speed %d" % ground_speed)
	var chevrons := GroundToolIcon.new("speed", GroundBrush.SPEEDS.find(ground_speed) + 1)
	speed.add_child(chevrons)
	chevrons.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	chevrons.offset_bottom = -46.0
	speed.tapped.connect(cycle_ground_speed)
	_add_palette_tile(speed, "speed")
	var done := _tile("")
	_name_tile(done, "Done")
	var tick := Line2D.new()
	tick.points = PackedVector2Array([Vector2(34, 36), Vector2(46, 50), Vector2(72, 20)])
	tick.width = 8.0
	tick.default_color = UiKit.WHITE
	tick.joint_mode = Line2D.LINE_JOINT_ROUND
	done.add_child(tick)
	done.tapped.connect(_show_category.bind(0))
	_add_palette_tile(done, "done")


## A name along the bottom of a tile, like the piece tiles have.
func _name_tile(tile: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.theme_type_variation = "TileLabel"
	label.mouse_filter = MOUSE_FILTER_IGNORE
	tile.add_child(label)
	label.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	label.offset_top = -44.0
	label.offset_left = 3.0
	label.offset_right = -3.0


## The props a group offers. "This theme" is the theme's landmarks, fillers
## and extras (see Scenery.THEME_EXTRAS) that have a landmark entry, each once.
func _group_props(index: int) -> Array:
	if index != 0:
		return LANDMARK_GROUPS[index][1]
	var theme := Scenery.theme_named(_theme_id)
	var known := LANDMARKS.map(func(l): return l[1])
	var found: Array = []
	for prop in theme.get("landmarks", []) + theme.get("fillers", {}).keys() + Scenery.THEME_EXTRAS.get(_theme_id, []):
		if prop in known and not prop in found:
			found.append(prop)
	return found


func _choose_landmark_group(index: int) -> void:
	_landmark_group = index
	Game.settings.set_value("editor", "landmark_group", LANDMARK_GROUPS[index][0])
	Game.save_settings()
	_show_category(_category)


## The group used last time, kept by name so adding groups doesn't move it.
func _saved_landmark_group() -> int:
	var name := str(Game.settings.get_value("editor", "landmark_group", ""))
	for i in LANDMARK_GROUPS.size():
		if LANDMARK_GROUPS[i][0] == name:
			return i
	return 0


## Scrolls the pill row so the chosen group's pill shows.
func _group_row_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var step := 0
		match event.button_index:
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT: step = 1
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT: step = -1
		if step != 0:
			_group_row.scroll_horizontal += step * 120
			_group_row.accept_event()


func _show_group_pill() -> void:
	if _group_row.visible and _landmark_group < _group_pills.size():
		_group_row.ensure_control_visible(_group_pills[_landmark_group])


func palette_has_focus() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	return focused != null and (_tiles.is_ancestor_of(focused) or _group_row.is_ancestor_of(focused))


## The drawer has no popups, so the pad can always steer it.
func palette_popup_open() -> bool:
	return false


func _add_piece_tile(entry: Array) -> void:
	var spec: Dictionary = entry[1]
	var tile := _tile("")
	var label := Label.new()
	label.text = entry[0]
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.theme_type_variation = "TileLabel"
	label.mouse_filter = MOUSE_FILTER_IGNORE
	tile.add_child(label)
	label.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	label.offset_top = -44.0
	label.offset_left = 3.0
	label.offset_right = -3.0
	var picture := PieceIcon.new(spec)
	tile.add_child(picture)
	picture.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	picture.offset_bottom = -46.0
	tile.set_meta("spec", spec)
	tile.tooltip_text = "%s\n%s" % [TrackCatalogue.piece_name(spec), TrackCatalogue.dimensions(spec)]
	if spec.type == "slant":
		tile.tooltip_text += "\nEnds face forward."
	tile.tapped.connect(func() -> void: piece_chosen.emit(spec.duplicate()))
	_add_palette_tile(tile, entry[0])


func _palette_key() -> String:
	return "%d:%d" % [_category, _landmark_group if _category == CATEGORIES.size() else -1]


func _add_palette_tile(tile: ScrollButton, id: String) -> void:
	var key := _palette_key()
	var remember := func() -> void: _tile_memory[key] = id
	tile.set_meta("palette_id", id)
	tile.focus_entered.connect(remember)
	tile.tapped.connect(remember)
	_tiles.add_child(tile)


## Returns to the last tile used in this tab or landmark group.
func focus_palette() -> bool:
	var remembered: String = _tile_memory.get(_palette_key(), "")
	var first: BaseButton
	for tile in _tiles.get_children():
		if tile is BaseButton and not tile.is_queued_for_deletion():
			if first == null:
				first = tile
			if tile.get_meta("palette_id", "") == remembered:
				tile.grab_focus()
				_scroll_to_focused_tile.call_deferred(tile)
				return true
	if first != null:
		first.grab_focus()
		return true
	if _group_row.visible and _landmark_group < _group_pills.size():
		_group_pills[_landmark_group].grab_focus()
		return true
	return false


func _scroll_to_focused_tile(tile: Control) -> void:
	# Rebuilt tabs need a layout pass before their final rows can scroll into view.
	await get_tree().process_frame
	if is_instance_valid(tile) and get_viewport().gui_get_focus_owner() == tile:
		var scroll: ScrollContainer = _tiles.get_parent()
		scroll.ensure_control_visible(tile)


func _restore_palette_focus() -> void:
	if get_viewport().gui_get_focus_owner() == null:
		focus_palette()


func _tile(label: String) -> ScrollButton:
	var tile := ScrollButton.new()
	tile.text = label
	tile.focus_mode = FOCUS_ALL
	tile.custom_minimum_size = BuilderStyle.TILE
	tile.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tile.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	tile.expand_icon = true
	tile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	BuilderStyle.dress_tile(tile)
	return tile


func _show_picture(prop: String, picture: Texture2D) -> void:
	for tile in _tiles.get_children():
		if tile.get_meta("prop", "") == prop:
			tile.icon = picture


func _build_card() -> void:
	_chip = BuilderStyle.stats_chip()
	_chip.pressed.connect(func() -> void:
		_chip.visible = false
		_card.visible = true)
	add_child(_chip)
	_chip.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	_chip.grow_horizontal = GROW_DIRECTION_BEGIN
	_chip.offset_right = -8.0
	_chip.offset_top = 8.0

	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", BuilderStyle.scrim(10, 8))
	_card.visible = false
	add_child(_card)
	# As tall as the screen, scrolling, since the themes alone are taller
	# than a phone.
	_card.set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
	_card.grow_horizontal = GROW_DIRECTION_BEGIN
	_card.offset_right = -8.0
	_card.offset_top = 8.0
	_card.offset_bottom = -8.0
	_card.custom_minimum_size = Vector2(330, 0)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_card.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	var top := HBoxContainer.new()
	box.add_child(top)
	_name_label = Label.new()
	_name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	_name_label.clip_text = true
	top.add_child(_name_label)
	var rename := BuilderStyle.word("Rename", UiKit.ACCENT, _open_rename, true)
	top.add_child(rename)
	var close := IconButton.new("close", "Close")
	close.custom_minimum_size = Vector2(40, 40)
	ScrollButton.let_scroll(close, func() -> void:
		_card.visible = false
		_chip.visible = true)
	top.add_child(close)
	_about_label = Label.new()
	_about_label.theme_type_variation = "StatsLabel"
	box.add_child(_about_label)
	_about_edit = LineEdit.new()
	_about_edit.placeholder_text = "About this course"
	_about_edit.max_length = 200
	PadKeyboard.attach(_about_edit)
	_about_edit.text_submitted.connect(func(text: String) -> void: about_changed.emit(text.strip_edges()))
	_about_edit.focus_exited.connect(func() -> void: about_changed.emit(_about_edit.text.strip_edges()))
	box.add_child(_about_edit)

	var laps := HBoxContainer.new()
	laps.add_theme_constant_override("separation", 8)
	box.add_child(laps)
	var fewer := IconButton.new("shut", "Fewer laps")
	fewer.custom_minimum_size = Vector2(40, 40)
	ScrollButton.let_scroll(fewer, func() -> void: laps_changed.emit(-1))
	laps.add_child(fewer)
	_laps_label = Label.new()
	_laps_label.custom_minimum_size = Vector2(80, 0)
	_laps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_laps_label.theme_type_variation = "CardTitleLabel"
	laps.add_child(_laps_label)
	var more := IconButton.new("open", "More laps")
	more.custom_minimum_size = Vector2(40, 40)
	ScrollButton.let_scroll(more, func() -> void: laps_changed.emit(1))
	laps.add_child(more)


	_map_preview = CourseOutlineView.new()
	_map_preview.custom_minimum_size = Vector2(180, 110)
	box.add_child(_map_preview)
	var rotation := HBoxContainer.new()
	rotation.add_theme_constant_override("separation", 8)
	box.add_child(rotation)
	var left := IconButton.new("undo", "Rotate map left")
	left.custom_minimum_size = Vector2(40, 40)
	ScrollButton.let_scroll(left, func() -> void: map_rotation_changed.emit(-15.0))
	rotation.add_child(left)
	_map_rotation_label = Label.new()
	_map_rotation_label.size_flags_horizontal = SIZE_EXPAND_FILL
	_map_rotation_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rotation.add_child(_map_rotation_label)
	var right := IconButton.new("redo", "Rotate map right")
	right.custom_minimum_size = Vector2(40, 40)
	ScrollButton.let_scroll(right, func() -> void: map_rotation_changed.emit(15.0))
	rotation.add_child(right)

	var road_heading := Label.new()
	road_heading.text = "Road colour"
	road_heading.theme_type_variation = "SmallLabel"
	box.add_child(road_heading)
	var road_grid := GridContainer.new()
	road_grid.columns = 3
	road_grid.add_theme_constant_override("h_separation", 6)
	road_grid.add_theme_constant_override("v_separation", 4)
	box.add_child(road_grid)
	for id in TrackPath.ROAD_COLOURS:
		var road: Color = TrackPath.ROAD_COLOURS[id][1]
		var road_ink := UiKit.INK if road.get_luminance() > 0.5 else UiKit.WHITE
		var tile := BuilderStyle.pill(TrackPath.ROAD_COLOURS[id][0], road, road_ink, func() -> void: road_colour_chosen.emit(id), 36.0, true)
		tile.custom_minimum_size.x = 98.0
		road_grid.add_child(tile)
		_road_colours[id] = tile

	var theme_heading := Label.new()
	theme_heading.text = "Theme"
	theme_heading.theme_type_variation = "SmallLabel"
	box.add_child(theme_heading)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)
	for id in THEME_NAMES:
		var ground := Color(Scenery.theme_named(id).ground).darkened(0.35)
		var ink := UiKit.INK if ground.get_luminance() > 0.5 else UiKit.WHITE
		var swatch := BuilderStyle.pill(THEME_NAMES[id], ground, ink, func() -> void: theme_chosen.emit(id), 36.0, true)
		swatch.custom_minimum_size.x = 150.0
		grid.add_child(swatch)
		_themes[id] = swatch

	var hills_heading := Label.new()
	hills_heading.text = "Hills"
	hills_heading.theme_type_variation = "SmallLabel"
	box.add_child(hills_heading)
	box.add_child(_choices(HILLS, _hills, func(id: String) -> void: hills_chosen.emit(float(id)), 3))

	# The weather and time it's raced in, unless whoever races it picks.
	for which in [["Weather", Conditions.WEATHERS, Conditions.WEATHER_NAMES, _weathers, weather_chosen], ["Time of day", Conditions.TIMES, Conditions.TIME_NAMES, _times, time_chosen]]:
		var heading := Label.new()
		heading.text = which[0]
		heading.theme_type_variation = "SmallLabel"
		box.add_child(heading)
		var items := [[which[2][Conditions.RANDOM], Conditions.RANDOM]]
		for id in which[1]:
			items.append([which[2][id].split(" ")[0], id])
		var picked: Signal = which[4]
		box.add_child(_choices(items, which[3], func(id: String) -> void: picked.emit(id), 4))
	_fixed_time = MenuStyle.button("Always this time", func() -> void: fixed_time_toggled.emit())
	_fixed_time.custom_minimum_size = Vector2(0, 40)
	_fixed_time.theme_type_variation = "ChoiceButton"
	box.add_child(_fixed_time)

	_problems_label = Label.new()
	_problems_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_problems_label.custom_minimum_size = Vector2(310, 0)
	_problems_label.theme_type_variation = "ProblemLabel"
	box.add_child(_problems_label)
	_close_up = BuilderStyle.main_pill("Close it up", func() -> void: close_up_pressed.emit(), true)
	box.add_child(_close_up)
	_join_ends = BuilderStyle.dark_pill("Join ends", func() -> void: join_ends_pressed.emit())
	box.add_child(_join_ends)
	_reverse = BuilderStyle.dark_pill("Reverse", func() -> void: reverse_pressed.emit())
	_reverse.visible = false
	box.add_child(_reverse)


## A panel over the race buttons in the bottom right, with its rows in a box.
func _side_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", BuilderStyle.scrim(10, 8, 0.88))
	add_child(panel)
	panel.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
	panel.grow_horizontal = GROW_DIRECTION_BEGIN
	panel.grow_vertical = GROW_DIRECTION_BEGIN
	panel.offset_right = -8.0
	panel.offset_bottom = -8.0
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	return panel


## The top row of a side panel: `words` with a close button at the right.
func _panel_header(box: Node, words: Control, tip: String, closed: Signal) -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UiKit.GAP_S)
	box.add_child(top)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(words)
	var close := IconButton.new("close", tip)
	close.pressed.connect(func() -> void: closed.emit())
	top.add_child(close)


## The bottom row of a side panel, evenly spread, with `danger` last past a
## line.
func _panel_actions(box: Node, buttons: Array, danger: Button) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiKit.GAP_S)
	box.add_child(row)
	for button: Button in buttons + [danger]:
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		BuilderStyle.straighten(button)
		if button == danger:
			row.add_child(VSeparator.new())
		row.add_child(button)


func _build_actions() -> void:
	_actions = _side_panel()
	var box := _actions.get_child(0)
	_action_words = BoxContainer.new()
	_action_title = Label.new()
	_action_title.theme_type_variation = "CardTitleLabel"
	_action_words.add_child(_action_title)
	_action_dimensions = Label.new()
	_action_dimensions.theme_type_variation = "SmallLabel"
	_action_dimensions.size_flags_horizontal = SIZE_EXPAND_FILL
	_action_dimensions.clip_text = true
	_action_words.add_child(_action_dimensions)
	_panel_header(box, _action_words, "Done with this piece", deselect_pressed)
	# What's between the title and the actions scrolls when the screen is short.
	_actions_scroll = ScrollContainer.new()
	_actions_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_actions_scroll.follow_focus = true
	box.add_child(_actions_scroll)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", UiKit.GAP_S)
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	_actions_scroll.add_child(body)
	_actions_body = body
	_setting_grid = GridContainer.new()
	_setting_grid.columns = 2
	_setting_grid.add_theme_constant_override("h_separation", UiKit.GAP_M)
	_setting_grid.add_theme_constant_override("v_separation", CHOICE_GAP)
	body.add_child(_setting_grid)
	_length = _dimension_control(_setting_grid, "Length", "metres", 0.25, 512.0)
	_length_row = _length.get_parent()
	_length_less = _big_step(_length, -BIG_STEP)
	_length_more = _big_step(_length, BIG_STEP)
	_length_row.add_child(_length_less)
	_length_row.move_child(_length_less, 1)
	_length_row.add_child(_length_more)
	_sideways = _dimension_control(_setting_grid, "Sideways", "shift", -256.0, 256.0)
	# Room for a minus sign and three decimals.
	_sideways.custom_minimum_size.x = 102
	_sideways_row = _sideways.get_parent()
	_island = _dimension_control(_setting_grid, "Island", "island", TrackPiece.SPLIT_LEAST_ISLAND, TrackPiece.SPLIT_MOST_ISLAND)
	_island_row = _island.get_parent()
	_step_control(_setting_grid, "Rise", "rise")
	_step_control(_setting_grid, "Bank", "bank")
	_step_control(_setting_grid, "Height", "height")
	_step_control(_setting_grid, "Length", "hump")
	_choice_section(body, "Surface", SURFACES, _surfaces, func(id: String) -> void: surface_chosen.emit(id))
	_choice_section(body, "Walls", EDGES, _edges, func(id: String) -> void: edges_chosen.emit(id))
	var add_after := BuilderStyle.word("Add after", UiKit.ACCENT, func() -> void: add_after_pressed.emit())
	var copy := BuilderStyle.word("Copy", UiKit.ACCENT, func() -> void: copy_pressed.emit())
	_start_here = BuilderStyle.word("Start here", UiKit.ACCENT, func() -> void: start_here_pressed.emit())
	_start_here.visible = false
	var take_out := BuilderStyle.word("Take out", DANGER, func() -> void: delete_pressed.emit())
	_panel_actions(box, [add_after, copy, _start_here], take_out)
	for id in _surfaces:
		_add_strip(_surfaces[id], id)

	_join_actions = _side_panel()
	_join_actions.hide()
	var join_box := _join_actions.get_child(0)
	var join_title := Label.new()
	join_title.text = "Join ends"
	join_title.theme_type_variation = "CardTitleLabel"
	_panel_header(join_box, join_title, "Cancel", join_cancelled)
	_join_accept = _button_pair(join_box, "Use join", join_accepted, "Cancel", join_cancelled)[0]

	_copy_actions = _side_panel()
	_copy_actions.hide()
	var copy_box := _copy_actions.get_child(0)
	_copy_title = Label.new()
	_copy_title.theme_type_variation = "CardTitleLabel"
	_panel_header(copy_box, _copy_title, "Cancel", copy_cancelled)
	var pair := _button_pair(copy_box, "Choose where", copy_next_pressed, "Cancel", copy_back_pressed)
	_copy_next = pair[0]
	_copy_back = pair[1]

	_landmark_actions = _side_panel()
	_landmark_actions.hide()
	var lm := _landmark_actions.get_child(0)
	_landmark_title = Label.new()
	_landmark_title.theme_type_variation = "CardTitleLabel"
	_panel_header(lm, _landmark_title, "Put it back", put_back_landmark_pressed)
	var lm_row := HBoxContainer.new()
	lm_row.add_theme_constant_override("separation", CHOICE_GAP)
	lm.add_child(lm_row)
	for item in [["Turn", turn_landmark_pressed], ["Turn back", turn_landmark_back_pressed], ["Size", size_landmark_pressed]]:
		var pressed: Signal = item[1]
		lm_row.add_child(_choice_button(item[0], func() -> void: pressed.emit()))
	_panel_actions(lm, [BuilderStyle.word("Put it down", UiKit.ACCENT, func() -> void: drop_landmark_pressed.emit())],
		BuilderStyle.word("Take away", DANGER, func() -> void: remove_landmark_pressed.emit()))


## A side panel's main button and a plain one beside it.
func _button_pair(box: Node, main: String, chosen: Signal, other: String, left: Signal) -> Array[Button]:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiKit.GAP_M)
	box.add_child(row)
	var accept := BuilderStyle.main_pill(main, func() -> void: chosen.emit())
	var plain := BuilderStyle.word(other, UiKit.WHITE, func() -> void: left.emit())
	plain.flat = false
	plain.add_theme_font_size_override("font_size", UiKit.BODY)
	BuilderStyle.straighten(plain)
	for button: Button in [accept, plain]:
		button.custom_minimum_size.x = 170
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(button)
	return [accept, plain]


## A line along the bottom of a surface's button in the colour its road is
## drawn in.
func _add_strip(button: Button, surface: String) -> void:
	var look := StyleBoxFlat.new()
	look.bg_color = TrackBuilder.surface_colour(surface, TrackPath.STOCK_ROAD)
	look.set_corner_radius_all(2)
	if surface == "asphalt":
		_road_strip = look
	var strip := Panel.new()
	strip.add_theme_stylebox_override("panel", look)
	strip.mouse_filter = MOUSE_FILTER_IGNORE
	button.add_child(strip)
	strip.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	strip.offset_left = 10
	strip.offset_right = -10
	strip.offset_top = -12
	strip.offset_bottom = -7


## A button at the end of a length's row that changes it by `metres`.
func _big_step(number: SpinBox, metres: float) -> Button:
	var button := BuilderStyle.step_button("%s%d" % ["−" if metres < 0.0 else "+", absf(metres)], func() -> void:
		number.value = clampf(number.value + metres, number.min_value, number.max_value))
	button.custom_minimum_size.x = 64
	button.tooltip_text = "%s length by %d m" % ["Reduce" if metres < 0.0 else "Increase", absf(metres)]
	return button


## A setting's place in the piece panel's grid, with its name in it.
func _setting_row(parent: Node, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", CHOICE_GAP)
	row.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(row)
	var label := Label.new()
	label.text = title
	label.theme_type_variation = "SmallLabel"
	label.custom_minimum_size.x = 56
	row.add_child(label)
	return row


## A length you can type, with - and + buttons that change it by 0.25 m.
func _dimension_control(parent: Node, title: String, key: String, minimum: float, maximum: float) -> SpinBox:
	var row := _setting_row(parent, title)
	var number := SpinBox.new()
	var less := BuilderStyle.step_button("−", func() -> void: number.value = maxf(number.min_value, number.value - 0.25))
	less.tooltip_text = "Reduce %s by 0.25 m" % title.to_lower()
	row.add_child(less)
	number.min_value = minimum
	number.max_value = maximum
	number.step = 0.001
	number.suffix = " m"
	number.size_flags_horizontal = SIZE_EXPAND_FILL
	BuilderStyle.snug_number(number)
	number.update_on_text_changed = false
	number.value_changed.connect(func(value: float) -> void: dimension_changed.emit(key, value))
	row.add_child(number)
	var more := BuilderStyle.step_button("+", func() -> void: number.value = minf(number.max_value, number.value + 0.25))
	more.tooltip_text = "Increase %s by 0.25 m" % title.to_lower()
	row.add_child(more)
	return number


## A value with - and + buttons round it, for the settings that go in steps.
func _step_control(parent: Node, title: String, key: String) -> void:
	var row := _setting_row(parent, title)
	var less := BuilderStyle.step_button("−", func() -> void: _step(key, -1))
	row.add_child(less)
	var value := Label.new()
	value.theme_type_variation = "SmallLabel"
	value.add_theme_color_override("font_color", UiKit.WHITE)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(value)
	var more := BuilderStyle.step_button("+", func() -> void: _step(key, 1))
	row.add_child(more)
	_steppers[key] = {"row": row, "value": value, "less": less, "more": more}


func _step(key: String, direction: int) -> void:
	var held: Button = _steppers[key].less if direction < 0 else _steppers[key].more
	var other: Button = _steppers[key].more if direction < 0 else _steppers[key].less
	var had_focus := held.has_focus()
	setting_stepped.emit(key, direction)
	if had_focus and held.disabled and not other.disabled:
		other.grab_focus()


func _show_stepper(key: String, spec: Dictionary) -> void:
	var values := TrackCatalogue.steps(spec, key)
	var stepper: Dictionary = _steppers[key]
	stepper.row.visible = not values.is_empty()
	if values.is_empty():
		return
	var now := TrackCatalogue.setting(spec, key)
	var text: String
	match key:
		"rise":
			text = "%s m" % TrackCatalogue.signed_metres(now * TrackPiece.LEVEL)
		"bank":
			text = "%s°" % TrackCatalogue._number(snappedf(now, 0.1))
		"height":
			text = "%s m" % TrackCatalogue._number(snappedf(now, 0.1))
		_:
			text = "%s m" % TrackCatalogue._number(now * TrackPiece.TILE)
	stepper.value.text = text
	stepper.less.disabled = now <= float(values[0]) + 0.0001
	stepper.more.disabled = now >= float(values[values.size() - 1]) - 0.0001


## A heading over rows of buttons to pick one of, like the surfaces. The
## buttons in a row are the same width and fill it, so a short last row has
## wider ones.
func _choice_section(parent: Node, title: String, items: Array, keep: Dictionary, picked: Callable) -> void:
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", CHOICE_GAP)
	parent.add_child(section)
	var heading := Label.new()
	heading.text = title
	heading.theme_type_variation = "SmallLabel"
	section.add_child(heading)
	var row: HBoxContainer
	for i in items.size():
		if i % CHOICE_COLUMNS == 0:
			row = HBoxContainer.new()
			row.add_theme_constant_override("separation", CHOICE_GAP)
			section.add_child(row)
		var id: String = items[i][1]
		keep[id] = _choice_button(items[i][0], picked.bind(id))
		row.add_child(keep[id])


func _choice_button(text: String, action: Callable) -> Button:
	var button := MenuStyle.button(text, action)
	button.theme_type_variation = "SnugChoiceButton"
	button.custom_minimum_size = CHOICE_SIZE
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	return button


func _choices(items: Array, keep: Dictionary, picked: Callable, columns := 0) -> Container:
	var row: Container = GridContainer.new() if columns > 0 else HBoxContainer.new()
	if columns > 0:
		row.columns = columns
		row.add_theme_constant_override("h_separation", 4)
		row.add_theme_constant_override("v_separation", 4)
	row.add_theme_constant_override("separation", 4)
	for item in items:
		var id: String = item[1]
		var button := MenuStyle.button(item[0], picked.bind(id))
		button.custom_minimum_size = Vector2(0, 40)
		button.theme_type_variation = "ChoiceButton"
		keep[id] = button
		row.add_child(button)
	return row


func _build_bottom() -> void:
	_bottom = VBoxContainer.new()
	_bottom.add_theme_constant_override("separation", 8)
	add_child(_bottom)
	_bottom.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	_bottom.grow_horizontal = GROW_DIRECTION_BOTH
	_bottom.grow_vertical = GROW_DIRECTION_BEGIN
	_bottom.offset_bottom = BOTTOM_GAP
	_status_panel = PanelContainer.new()
	_status_panel.add_theme_stylebox_override("panel", BuilderStyle.scrim(10, 4))
	_status_panel.size_flags_horizontal = SIZE_SHRINK_CENTER
	_bottom.add_child(_status_panel)
	_status = Label.new()
	_status.theme_type_variation = "StatusLabel"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_panel.add_child(_status)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	_bottom.add_child(row)
	row.add_child(BuilderStyle.dark_pill("Test drive", func() -> void: drive_pressed.emit()))
	_race = BuilderStyle.race_button(func() -> void: race_pressed.emit())
	_race.custom_minimum_size.x = 220.0
	row.add_child(_race)


func _build_dialogs() -> void:
	_close_failure = AcceptDialog.new()
	_close_failure.theme = MenuStyle.theme()
	_close_failure.title = "Close it up"
	_close_failure.dialog_text = CLOSE_FAILED
	_close_failure.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_close_failure)
	PadFocus.close_on_b(_close_failure)
	_load_popup = EditorLoadWindow.new(Sharing.COURSE)
	_load_popup.chosen.connect(load_chosen.emit)
	_load_popup.add_pressed.connect(func() -> void:
		AddWindow.open(self, "Add a course").added.connect(func(kind: String, path: String) -> void:
			if kind == Sharing.COURSE:
				load_chosen.emit(path)))
	add_child(_load_popup)

	_new_dialog = ConfirmationDialog.new()
	PadFocus.close_on_b(_new_dialog)
	PadFocus.start_on_cancel(_new_dialog)
	_new_dialog.theme = MenuStyle.theme()
	_new_dialog.title = "Start a new course?"
	_new_dialog.dialog_text = "This clears the course. Undo brings it back."
	_new_dialog.ok_button_text = "New"
	_new_dialog.cancel_button_text = "Keep building"
	_new_dialog.confirmed.connect(func() -> void: new_pressed.emit())
	add_child(_new_dialog)

	_name_dialog = ConfirmationDialog.new()
	PadFocus.close_on_b(_name_dialog)
	_name_dialog.theme = MenuStyle.theme()
	_name_dialog.title = "Name your course"
	_name_dialog.ok_button_text = "Rename"
	_name_edit = LineEdit.new()
	PadKeyboard.attach(_name_edit)
	_name_edit.max_length = 32
	_name_edit.custom_minimum_size = Vector2(360, 0)
	_name_dialog.add_child(_name_edit)
	_name_dialog.register_text_enter(_name_edit)
	_name_dialog.confirmed.connect(func() -> void:
		var text := _name_edit.text.strip_edges()
		if text != "":
			name_changed.emit(text))
	add_child(_name_dialog)


func _open_rename() -> void:
	_name_edit.text = _course_name
	_name_dialog.popup_centered()
	_name_edit.grab_focus()


## Your courses, then the ones that come with the game. Loading one of those
## gives you a copy of it to change.
func _open_load() -> void:
	var stock: Array[String] = []
	for key in Tracks.all():
		stock.append(Tracks.path_of(key))
	_load_popup.open_library(CourseDesign.saved(), stock)
