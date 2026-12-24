#!/usr/bin/env bash
# Runs every headless test, and exits with an error if any of them fail or
# crash. --fixed-fps lets them run as fast as they can instead of in real
# time, with physics still stepping 1/60 s at a time. Each one gets ten
# minutes, so a test that hangs fails instead of holding everything up, and
# ai_split_test, which races eight karts thirteen times, gets twenty.
set -uo pipefail

cd "$(dirname "$0")/.."
GODOT="tools/godot/Godot_v4.7.2-stable_linux.x86_64"
"$GODOT" --headless --path . --import > /dev/null 2>&1

status=0
echo "== -s tests/layout_test.gd"
if ! timeout 600 "$GODOT" --headless --fixed-fps 60 --path . -s tests/layout_test.gd 2>&1 | grep -E "^  (ok|FAIL)|passed|failed|ERROR"; then
	status=1
fi
for test in "res://tests/layout_settings_test.tscn" "-s tests/cut_bend_layout_test.gd" "-s tests/drive_test.gd" "res://tests/drift_test.tscn" "-s tests/wheels_test.gd" "-s tests/suspension_test.gd" "-s tests/kart_collision_test.gd" "-s tests/ai_drive_test.gd" "res://tests/ai_gadget_test.tscn" "res://tests/ai_traffic_test.tscn" "res://tests/ai_racecraft_test.tscn" "-s tests/ai_wall_test.gd" "-s tests/ai_stuck_test.gd" "-s tests/ai_weather_test.gd" "-s tests/racing_line_test.gd" "res://tests/ai_line_test.tscn" "-s tests/weather_test.gd" "-s tests/puddle_feel_test.gd" "-s tests/drift_feel_test.gd" "-s tests/snow_bank_test.gd" "-s tests/graphics_test.gd" "res://tests/bike_test.tscn" "res://tests/steering_looks_test.tscn" "-s tests/bindings_test.gd" "-s tests/trophy_test.gd" "res://tests/race_window_test.tscn" "-s tests/design_test.gd" "-s tests/parts_test.gd" "res://tests/engine_tradeoff_test.tscn" "-s tests/engine_stack_test.gd" "-s tests/wheel_fit_test.gd" "-s tests/wheel_snap_test.gd" "-s tests/damage_test.gd" "-s tests/track_test.gd" "res://tests/garage_test.tscn" "res://tests/damage_world_test.tscn" "-s tests/loop_test.gd" "-s tests/corkscrew_test.gd" "-s tests/corkscrew_reverse_test.gd" "-s tests/gadget_test.gd" "-s tests/shock_ring_test.gd" "-s tests/trap_test.gd" "-s tests/sticky_drop_test.gd" "-s tests/drop_keeper_test.gd" "res://tests/marbles_test.tscn" "-s tests/brick_pile_test.gd" "-s tests/character_test.gd" "-s tests/face_test.gd" "res://tests/sound_test.tscn" "res://tests/window_mode_test.tscn" "res://tests/menu_test.tscn" "res://tests/welcome_test.tscn" "res://tests/scroll_tap_test.tscn" "res://tests/split_test.tscn" "res://tests/finish_driving_test.tscn" "res://tests/pause_test.tscn" "res://tests/focus_test.tscn" "res://tests/cup_pages_test.tscn" "res://tests/items_test.tscn" "res://tests/pad_tour_test.tscn" "res://tests/racer_names_test.tscn" "res://tests/modes_test.tscn" "res://tests/podium_test.tscn" "res://tests/stock_test.tscn" "res://tests/kart_picker_layout_test.tscn" "res://tests/driver_picker_setting_test.tscn" "res://tests/ai_own_drivers_test.tscn" "res://tests/results_layout_test.tscn" "res://tests/difficulty_test.tscn" "res://tests/camera_test.tscn" "res://tests/rear_view_mirror_test.tscn" "res://tests/race_test.tscn -- peach_pit" "res://tests/race_test.tscn -- launchpad_loop" "res://tests/race_test.tscn -- built" "res://tests/race_test.tscn -- crossing" "res://tests/race_test.tscn -- res://tests/data/sky_test.json" "res://tests/race_test.tscn -- peach_pit rain" "res://tests/race_test.tscn -- frostbite_forest snow" "-s tests/course_test.gd" "-s tests/angled_track_test.gd" "res://tests/fine_angles_test.tscn" "res://tests/track_parts_upgrade_test.tscn" "res://tests/half_grid_test.tscn" "res://tests/quarter_straight_test.tscn" "res://tests/adjustable_road_test.tscn" "res://tests/adjustable_editor_test.tscn" "res://tests/map_rotation_test.tscn" "res://tests/outline_thread_test.tscn" "res://tests/track_closing_upgrade_test.tscn" "res://tests/figure_eight_test.tscn" "res://tests/banked_clearance_test.tscn" "-s tests/advanced_closer_test.gd" "-s tests/catalogue_pairs_test.gd" "-s tests/sharing_test.gd" "-s tests/gallery_check_test.gd" "res://tests/angled_sharing_test.tscn" "-s tests/creation_library_test.gd" "res://tests/creations_menu_test.tscn" "res://tests/sharing_ui_test.tscn" "res://tests/gallery_menu_test.tscn" "res://tests/editor_test.tscn" "res://tests/editor_first_scene_test.tscn" "res://tests/palette_test.tscn" "res://tests/rail_test.tscn" "res://tests/angled_editor_test.tscn" "res://tests/bluetooth_test.tscn" "-s tests/runoff_test.gd" "-s tests/shallows_test.gd" "res://tests/deep_water_test.tscn" "res://tests/editor_water_test.tscn" "res://tests/water_props_test.tscn" "-s tests/edges_test.gd" "-s tests/crossing_test.gd" "-s tests/support_clearance_test.gd" "-s tests/sky_test.gd" "-s tests/island_test.gd" "-s tests/stadium_test.gd" "-s tests/painted_area_test.gd" "-s tests/ground_map_test.gd" "res://tests/terrain_test.tscn" "res://tests/split_piece_test.tscn" "res://tests/raised_split_test.tscn" "res://tests/auto_go_test.tscn" "res://tests/colours_test.tscn" "res://tests/copy_pieces_test.tscn" "-s tests/cup_trophy_test.gd" "-s tests/curb_end_test.gd" "res://tests/driver_traits_test.tscn" "res://tests/gap_sink_test.tscn" "res://tests/ghost_test.tscn" "res://tests/landmark_options_test.tscn" "res://tests/moon_gravity_test.tscn" "res://tests/pit_reset_test.tscn" "res://tests/reset_spot_test.tscn" "res://tests/road_arrows_test.tscn" "res://tests/rumble_test.tscn" "res://tests/start_reverse_test.tscn" "res://tests/stat_changes_test.tscn" "res://tests/tag_colour_test.tscn" "res://tests/water_test.tscn" "res://tests/ai_split_test.tscn" "res://tests/net_drop_test.tscn"; do
	echo "== $test"
	mkdir -p build/creations
	profile=$(mktemp -d "$PWD/build/creations/profile.XXXXXX")
	profile_env=(env "XDG_DATA_HOME=$profile")
	limit=600
	if [[ "$test" == *ai_split_test* ]]; then
		limit=1200
	fi
	# shellcheck disable=SC2086
	"${profile_env[@]}" timeout "$limit" "$GODOT" --headless --fixed-fps 60 --path . $test 2>&1 | grep -E "^  (ok|FAIL)|passed|failed|ERROR"
	codes=("${PIPESTATUS[@]}")
	if [ -n "${profile:-}" ]; then
		rm -rf -- "$profile"
	fi
	if [ "${codes[1]}" -ne 0 ]; then
		status=1
	fi
	if [ "${codes[0]}" -ne 0 ]; then
		echo "   that test exited with an error"
		status=1
	fi
done

# The network tests run in real time, as separate copies of the game talking
# to each other, so they have their own scripts.
for test in tools/run-net-test.sh tools/run-server-test.sh; do
	echo "== $test"
	"$test" | grep -E "^  (ok|FAIL)|passed|failed|ERROR"
	codes=("${PIPESTATUS[@]}")
	if [ "${codes[1]}" -ne 0 ]; then
		status=1
	fi
	if [ "${codes[0]}" -ne 0 ]; then
		echo "   that test exited with an error"
		status=1
	fi
done
rm -f core.[0-9]*
exit $status
