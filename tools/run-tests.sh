#!/usr/bin/env bash
# --fixed-fps runs as fast as possible with physics stepping 1/60 s at a time.
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1
GODOT="tools/godot/Godot_v4.7.2-stable_linux.x86_64"
"$GODOT" --headless --path . --import > /dev/null || exit 1

test_output() {
	awk '
		/^  ok|passed/ { checked = 1 }
		/^  FAIL|SCRIPT ERROR/ { failed = 1 }
		/^  (ok|FAIL)|passed|failed|ERROR/ { print }
		END { exit (failed || !checked) }
	'
}

status=0
mkdir -p build/creations || exit 1
for test in \
	"tests/layout_test.gd" \
	"res://tests/layout_settings_test.tscn" \
	"tests/cut_bend_layout_test.gd" \
	"tests/drive_test.gd" \
	"res://tests/drift_test.tscn" \
	"tests/wheels_test.gd" \
	"tests/suspension_test.gd" \
	"tests/kart_collision_test.gd" \
	"tests/ai_drive_test.gd" \
	"res://tests/ai_gadget_test.tscn" \
	"res://tests/ai_traffic_test.tscn" \
	"res://tests/ai_racecraft_test.tscn" \
	"tests/ai_wall_test.gd" \
	"tests/ai_stuck_test.gd" \
	"tests/ai_weather_test.gd" \
	"tests/racing_line_test.gd" \
	"res://tests/ai_line_test.tscn" \
	"tests/weather_test.gd" \
	"tests/puddle_feel_test.gd" \
	"tests/drift_feel_test.gd" \
	"tests/snow_bank_test.gd" \
	"tests/graphics_test.gd" \
	"res://tests/bike_test.tscn" \
	"res://tests/steering_looks_test.tscn" \
	"tests/bindings_test.gd" \
	"tests/trophy_test.gd" \
	"res://tests/race_window_test.tscn" \
	"tests/design_test.gd" \
	"tests/parts_test.gd" \
	"res://tests/engine_tradeoff_test.tscn" \
	"tests/engine_stack_test.gd" \
	"tests/wheel_fit_test.gd" \
	"tests/wheel_snap_test.gd" \
	"tests/damage_test.gd" \
	"tests/track_test.gd" \
	"res://tests/garage_test.tscn" \
	"res://tests/damage_world_test.tscn" \
	"tests/loop_test.gd" \
	"tests/corkscrew_test.gd" \
	"tests/corkscrew_reverse_test.gd" \
	"tests/gadget_test.gd" \
	"tests/shock_ring_test.gd" \
	"tests/trap_test.gd" \
	"tests/sticky_drop_test.gd" \
	"tests/drop_keeper_test.gd" \
	"res://tests/marbles_test.tscn" \
	"tests/brick_pile_test.gd" \
	"tests/character_test.gd" \
	"tests/face_test.gd" \
	"res://tests/sound_test.tscn" \
	"res://tests/window_mode_test.tscn" \
	"res://tests/loading_test.tscn" \
	"res://tests/menu_test.tscn" \
	"res://tests/welcome_test.tscn" \
	"res://tests/scroll_tap_test.tscn" \
	"res://tests/split_test.tscn" \
	"res://tests/finish_driving_test.tscn" \
	"res://tests/pause_test.tscn" \
	"res://tests/focus_test.tscn" \
	"res://tests/cup_pages_test.tscn" \
	"res://tests/items_test.tscn" \
	"res://tests/pad_tour_test.tscn" \
	"res://tests/racer_names_test.tscn" \
	"res://tests/modes_test.tscn" \
	"res://tests/podium_test.tscn" \
	"res://tests/stock_test.tscn" \
	"res://tests/kart_picker_layout_test.tscn" \
	"res://tests/driver_picker_setting_test.tscn" \
	"res://tests/ai_own_drivers_test.tscn" \
	"res://tests/results_layout_test.tscn" \
	"res://tests/difficulty_test.tscn" \
	"res://tests/camera_test.tscn" \
	"res://tests/rear_view_mirror_test.tscn" \
	"res://tests/race_test.tscn -- peach_pit" \
	"res://tests/race_test.tscn -- launchpad_loop" \
	"res://tests/race_test.tscn -- built" \
	"res://tests/race_test.tscn -- crossing" \
	"res://tests/race_test.tscn -- res://tests/data/sky_test.json" \
	"res://tests/race_test.tscn -- peach_pit rain" \
	"res://tests/race_test.tscn -- frostbite_forest snow" \
	"tests/course_test.gd" \
	"tests/angled_track_test.gd" \
	"res://tests/fine_angles_test.tscn" \
	"res://tests/track_parts_upgrade_test.tscn" \
	"res://tests/half_grid_test.tscn" \
	"res://tests/quarter_straight_test.tscn" \
	"res://tests/adjustable_road_test.tscn" \
	"res://tests/adjustable_editor_test.tscn" \
	"res://tests/map_rotation_test.tscn" \
	"res://tests/outline_thread_test.tscn" \
	"res://tests/track_closing_upgrade_test.tscn" \
	"res://tests/figure_eight_test.tscn" \
	"res://tests/banked_clearance_test.tscn" \
	"tests/advanced_closer_test.gd" \
	"tests/catalogue_pairs_test.gd" \
	"res://tests/sharing_test.tscn" \
	"tests/gallery_check_test.gd" \
	"res://tests/angled_sharing_test.tscn" \
	"tests/creation_library_test.gd" \
	"res://tests/creations_menu_test.tscn" \
	"res://tests/sharing_ui_test.tscn" \
	"res://tests/weekly_menu_test.tscn" \
	"res://tests/weekly_race_test.tscn" \
	"res://tests/gallery_menu_test.tscn" \
	"res://tests/editor_test.tscn" \
	"res://tests/editor_first_scene_test.tscn" \
	"res://tests/palette_test.tscn" \
	"res://tests/rail_test.tscn" \
	"res://tests/angled_editor_test.tscn" \
	"res://tests/bluetooth_test.tscn" \
	"tests/runoff_test.gd" \
	"tests/shallows_test.gd" \
	"res://tests/deep_water_test.tscn" \
	"res://tests/editor_water_test.tscn" \
	"res://tests/water_props_test.tscn" \
	"tests/edges_test.gd" \
	"tests/crossing_test.gd" \
	"tests/support_clearance_test.gd" \
	"tests/sky_test.gd" \
	"tests/island_test.gd" \
	"tests/stadium_test.gd" \
	"tests/painted_area_test.gd" \
	"tests/ground_map_test.gd" \
	"res://tests/terrain_test.tscn" \
	"res://tests/split_piece_test.tscn" \
	"res://tests/raised_split_test.tscn" \
	"res://tests/auto_go_test.tscn" \
	"res://tests/colours_test.tscn" \
	"res://tests/copy_pieces_test.tscn" \
	"tests/cup_trophy_test.gd" \
	"tests/curb_end_test.gd" \
	"res://tests/driver_traits_test.tscn" \
	"res://tests/gap_sink_test.tscn" \
	"res://tests/ghost_test.tscn" \
	"res://tests/landmark_options_test.tscn" \
	"res://tests/moon_gravity_test.tscn" \
	"res://tests/pit_reset_test.tscn" \
	"res://tests/reset_spot_test.tscn" \
	"res://tests/road_arrows_test.tscn" \
	"res://tests/rumble_test.tscn" \
	"res://tests/start_reverse_test.tscn" \
	"res://tests/stat_changes_test.tscn" \
	"res://tests/tag_colour_test.tscn" \
	"res://tests/water_test.tscn" \
	"res://tests/ai_split_test.tscn" \
	"res://tests/net_drop_test.tscn"; do
	echo "== $test"
	profile=$(mktemp -d "$PWD/build/creations/profile.XXXXXX") || exit 1
	limit=600
	case "$test" in
		*ai_line_test*|*stock_test*|*support_clearance_test*) limit=1200 ;;
		*ai_split_test*) limit=1800 ;;
	esac
	read -ra args <<< "$test"
	if [[ "$test" == *.gd ]]; then
		args=(res://tests/run_tree.tscn)
	fi
	XDG_DATA_HOME="$profile" TREE_TEST="res://$test" timeout "$limit" "$GODOT" --headless --fixed-fps 60 --path . "${args[@]}" 2>&1 | test_output
	codes=("${PIPESTATUS[@]}")
	rm -rf -- "$profile"
	if (( codes[0] || codes[1] )); then
		echo "   $test failed (Godot exit ${codes[0]}, output check ${codes[1]})"
		status=1
	fi
done

# The network tests run in real time, as separate copies of the game talking
# to each other, so they have their own scripts.
for test in tools/run-net-test.sh tools/run-server-test.sh; do
	echo "== $test"
	if ! "$test" 2>&1 | test_output; then
		echo "   $test failed"
		status=1
	fi
done
exit $status
