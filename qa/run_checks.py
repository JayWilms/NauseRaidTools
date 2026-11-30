from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parent.parent
(root / 'work').mkdir(exist_ok=True)
checks = [
    'check_history_filters.py',
    'check_history_sync.py',
    'check_native_distribution.py',
    'check_corpse_transport.py',
    'check_corpse_routes.py',
    'check_timer_scroll.py',
    'check_lc_scroll.py',
    'check_lc_test_controls.py',
    'check_trade_timers.py',
    'check_raid_member_pickers.py',
    'check_raid_setup.py',
    'check_guided_setup.py',
    'check_recovery.py',
    'check_window_drag.py',
    'check_window_layers.py',
    'check_class_autopass.py',
    'check_voting_trade.py',
    'check_correction_dropdown.py',
    'check_handovers.py',
    'check_queue_completion.py',
    'check_pickups.py',
    'check_reason_dropdown.py',
    'check_quality_rules.py',
    'check_display_preferences.py',
    'check_alpha36.py',
    'check_alpha64.py',
    'check_slash_commands.py',
    'check_manual_loot_links.py',
    'check_softres.py',
    'check_unified_addon.py',
    'check_versions.py',
    'check_raid_checks.py',
    'check_assignments.py',
    'check_assignment_features.py',
    'check_auto_invite.py',
    'check_minimap_button.py',
    'check_settings_sections.py',
    'check_settings_save_prompt.py',
    'check_layout_preview.py',
    'check_text_sizes.py',
    'check_ui_streamlining.py',
    'check_softres_item_names.py',
    'check_softres_overview_table.py',
    'check_buff_reminders.py',
    'check_storage_idle.py',
    'check_window_refresh_idle.py',
]
for name in checks:
    result = subprocess.run([sys.executable, str(root / 'qa' / name)], cwd=root, capture_output=True, text=True)
    if result.returncode:
        print(result.stdout)
        print(result.stderr, file=sys.stderr)
        raise SystemExit(result.returncode)
    print('PASS: ' + name)
print(f'All {len(checks)} suites passed. These simulations do not replace native in-game testing.')
