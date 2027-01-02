#!/usr/bin/env python3
"""Unit tests for bin/macos-window-snap menu actions (zero live compositor side effects)."""

import importlib.machinery
import importlib.util
import os
import unittest
from unittest import mock

SNAP_PATH = os.path.abspath(
    os.path.join(os.path.dirname(__file__), "..", "..", "..", "bin", "macos-window-snap")
)
loader = importlib.machinery.SourceFileLoader("macos_window_snap", SNAP_PATH)
spec = importlib.util.spec_from_loader("macos_window_snap", loader)
snap = importlib.util.module_from_spec(spec)
loader.exec_module(snap)


def make_client(
    addr,
    cls="com.t3tools.T3Code",
    title="T3 Code",
    ws_id=1,
    ws_name="1",
    floating=True,
    fullscreen=0,
    pinned=False,
    pid=1000,
    focus_id=0,
    tags=None,
):
    return {
        "address": addr,
        "class": cls,
        "initialClass": cls,
        "title": title,
        "workspace": {"id": ws_id, "name": ws_name},
        "floating": floating,
        "fullscreen": fullscreen,
        "pinned": pinned,
        "mapped": True,
        "hidden": False,
        "monitor": 0,
        "at": [100, 100],
        "size": [1000, 700],
        "pid": pid,
        "focusHistoryID": focus_id,
        "tags": tags or [],
    }


MONITORS = [
    {"id": 0, "x": 0, "y": 0, "width": 1920, "height": 1200, "scale": 1.25, "transform": 0, "reserved": [0, 28, 0, 0], "focused": True}
]


class MacosWindowSnapTests(unittest.TestCase):
    def test_normalize_addr_rejects_injection(self):
        self.assertEqual(snap.normalize_addr("0x560dc054b880"), "0x560dc054b880")
        self.assertEqual(snap.normalize_addr("address:0xABCDEF"), "0xabcdef")
        self.assertEqual(snap.normalize_addr("0x123\"); os.execute(\"id"), "")
        self.assertEqual(snap.normalize_addr(""), "")

    def test_app_identity_isolates_electron_and_webapps(self):
        c1 = make_client("0x1", cls="google-chrome", pid=100)
        c2 = make_client("0x2", cls="chrome-discord.com__channels-Default", pid=100)
        e1 = make_client("0x3", cls="electron", pid=200)
        e2 = make_client("0x4", cls="electron", pid=201)
        self.assertNotEqual(snap.app_identity(c1), snap.app_identity(c2))
        self.assertNotEqual(snap.app_identity(e1), snap.app_identity(e2))
        self.assertEqual(snap.app_identity(c1), ("class", "google-chrome"))

    def test_adjacent_workspace_slots(self):
        self.assertEqual(snap.compute_adjacent_workspace_id(1, "next"), (2, 2))
        self.assertEqual(snap.compute_adjacent_workspace_id(10, "next"), (1, 1))
        self.assertEqual(snap.compute_adjacent_workspace_id(1, "prev"), (10, 10))
        self.assertEqual(snap.compute_adjacent_workspace_id(11, "next"), (12, 2))
        self.assertEqual(snap.compute_adjacent_workspace_id(20, "next"), (11, 1))

    @mock.patch.object(snap, "hyprctl_eval")
    def test_quit_app_closes_all_windows_of_same_app_only(self, eval_mock):
        c1 = make_client("0x111", cls="google-chrome", focus_id=0)
        c2 = make_client("0x222", cls="google-chrome", focus_id=1)
        c3 = make_client("0x333", cls="com.t3tools.T3Code", focus_id=2)
        snap.do_quit_app([c1, c2, c3], c1)
        eval_mock.assert_called_once()
        lua = eval_mock.call_args[0][0]
        self.assertIn("address:0x111", lua)
        self.assertIn("address:0x222", lua)
        self.assertNotIn("address:0x333", lua)

    @mock.patch.object(snap, "hyprctl_eval")
    def test_force_quit_uses_lua_kill_dispatcher(self, eval_mock):
        c1 = make_client("0xabc")
        snap.do_force_quit(c1)
        eval_mock.assert_called_once_with('hl.dispatch(hl.dsp.window.kill({ window = "address:0xabc" }))')

    @mock.patch.object(snap, "hyprctl_eval")
    @mock.patch.object(snap.time, "sleep")
    def test_pin_floats_tiled_window_and_pins_without_resize(self, _sleep, eval_mock):
        tiled = make_client("0xaaa", floating=False, pinned=False)
        snap.do_pin(tiled)
        joined = "\n".join(call.args[0] for call in eval_mock.call_args_list)
        self.assertIn('hl.dsp.window.float({ action = "on", window = "address:0xaaa" })', joined)
        self.assertIn('hl.dsp.window.pin({ window = "address:0xaaa" })', joined)
        self.assertNotIn("resize", joined)

    @mock.patch.object(snap, "hyprctl_eval")
    def test_pin_unpins_without_unfloating(self, eval_mock):
        pinned = make_client("0xbbb", floating=True, pinned=True)
        snap.do_pin(pinned)
        eval_mock.assert_called_once_with('hl.dispatch(hl.dsp.window.pin({ window = "address:0xbbb" }))')

    @mock.patch.object(snap, "hyprctl_eval")
    @mock.patch.object(snap, "minimize_client_fast")
    @mock.patch.object(snap, "dock_is_off", return_value=False)
    def test_hide_others_minimizes_only_other_non_pinned_windows_on_workspace(self, _dock, min_fast, eval_mock):
        active = make_client("0x1", cls="com.t3tools.T3Code", ws_id=1)
        other1 = make_client("0x2", cls="google-chrome", ws_id=1)
        other_pinned = make_client("0x3", cls="omaview", ws_id=1, pinned=True)
        other_ws = make_client("0x4", cls="foot", ws_id=2)
        snap.do_hide_others([active, other1, other_pinned, other_ws], MONITORS, active)
        min_fast.assert_called_once()
        self.assertEqual(min_fast.call_args[0][0]["address"], "0x2")
        eval_mock.assert_called_once()
        self.assertIn("address:0x1", eval_mock.call_args[0][0])

    @mock.patch.object(snap, "do_unminimize")
    @mock.patch.object(snap, "hyprctl_eval")
    def test_focus_unminimizes_minimized_window_and_raises_floating(self, eval_mock, unmin_mock):
        mwin = make_client("0x9", ws_id=-98, ws_name="special:minimized")
        snap.do_focus(MONITORS, mwin)
        unmin_mock.assert_called_once()
        eval_mock.assert_not_called()

        fwin = make_client("0xa", ws_id=2, ws_name="2", floating=True)
        snap.do_focus(MONITORS, fwin)
        eval_mock.assert_called_once()
        lua = eval_mock.call_args[0][0]
        self.assertIn('hl.dsp.focus({ window = "address:0xa" })', lua)
        self.assertIn('hl.dsp.window.alter_zorder({ mode = "top", window = "address:0xa" })', lua)

    @mock.patch.object(snap, "hyprctl_eval")
    def test_move_space_moves_to_next_slot_and_follows(self, eval_mock):
        c = make_client("0x77", ws_id=1, floating=True)
        snap.do_move_space(c, "next")
        lua = eval_mock.call_args[0][0]
        self.assertIn('workspace = "2", follow = true, window = "address:0x77"', lua)

    @mock.patch.object(snap, "hyprctl_json")
    @mock.patch.object(snap.subprocess, "check_output", return_value="floating\n")
    @mock.patch.object(snap.subprocess, "run")
    @mock.patch.object(snap, "load_json_file", return_value={"dock": {"visibility": "hidden"}, "plugins": [{"id": "nomanbinbasheer.macos-mission-control"}]})
    def test_build_snapshot_counts_and_ordering(self, _cfg, run_mock, _co, hc_mock):
        run_mock.return_value = mock.Mock(returncode=0)
        c1 = make_client("0x1", cls="com.t3tools.T3Code", ws_id=1, focus_id=0, pinned=True)
        c2 = make_client("0x2", cls="google-chrome", ws_id=1, focus_id=1)
        c3 = make_client("0x3", cls="foot", ws_id=2, ws_name="2", focus_id=2)
        c4 = make_client("0x4", cls="com.t3tools.T3Code", ws_id=-98, ws_name="special:minimized", focus_id=3, tags=["omarchy-minimized-from-1"])

        def fake_hc(*args):
            if args == ("clients",):
                return [c4, c3, c2, c1]
            if args == ("activeworkspace",):
                return {"id": 1, "name": "1"}
            if args == ("activewindow",):
                return c1
            return {}

        hc_mock.side_effect = fake_hc
        res = snap.build_snapshot()
        self.assertEqual(res["active"]["address"], "0x1")
        self.assertTrue(res["active"]["pinned"])
        self.assertTrue(res["recording"])
        self.assertEqual(res["layout"], "floating")
        self.assertEqual(res["appWindowCount"], 2)
        self.assertEqual(res["otherVisibleCount"], 1)
        self.assertEqual(res["minimizedCount"], 1)
        self.assertEqual(res["minimizedForWorkspaceCount"], 1)
        self.assertEqual([w["address"] for w in res["windows"]], ["0x1", "0x2", "0x3", "0x4"])
        self.assertEqual(res["windows"][0]["focused"], True)
        self.assertEqual(res["windows"][3]["minimized"], True)


if __name__ == "__main__":
    unittest.main(verbosity=2)
