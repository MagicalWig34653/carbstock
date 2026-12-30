"""Tests of test_level.py: the selection, the split and the check that nothing was left out."""
import contextlib
import io
import unittest
from pathlib import Path

import linux_check as lc
import test_level as tl

VIEW = "App/Features/Demand/DemandView.swift"


class SelectTest(unittest.TestCase):
    def level(self, *paths, **more):
        return tl.select(list(paths), **more)["level"]

    def test_docs(self):
        self.assertEqual(tl.select(["docs/STATUS.md", "README.md"]), {"level": "docs", "look": "light", "parts": [], "tests": []})

    def test_risk_and_unknown_files_are_full(self):
        for path in ("App/Persistence/BackupService.swift", "App/Persistence/CloudKitCatalog.swift", "App/Persistence/Stores.swift",
                     "App/Models/InventoryModels.swift", "App/CarbStock.entitlements", "App/Features/Settings/DataSettingsSection.swift",
                     "App/Features/Inventory/ProductDetailView.swift", "App/Design/Theme.swift", "App/RootView.swift",
                     "Packages/CarbStockCore/Sources/CarbStockCore/Ledger.swift", "project.yml", "scripts/app-tests.sh",
                     ".github/workflows/ci.yml", "AppUITests/UITestSupport.swift", "cloudkit/schema.ckdb", "App/New.swift", "unknown.txt"):
            self.assertEqual(self.level(path), "full", path)
            self.assertEqual(self.level(path, VIEW), "full", path)

    def test_nothing_to_compare_or_forced_is_full(self):
        self.assertEqual(self.level(), "full")
        self.assertEqual(self.level("README.md", force=True), "full")

    def test_small_takes_the_area_and_the_unit_tests_in_one_look(self):
        got = tl.select([VIEW, "docs/STATUS.md"])
        self.assertEqual((got["level"], got["look"]), ("small", "light"))
        self.assertEqual(sorted(got["tests"]), [
            "-only-testing:CarbStockTests",
            "-only-testing:CarbStockUITests/EmptyStateGoesAwayUITests/testDemandEmptyStateGoesAway",
            "-only-testing:CarbStockUITests/EmptyStateUITests/testEveryTabShowsANeutralEmptyState"])

    def test_dark_twins_only_when_the_test_itself_changed(self):
        self.assertFalse([t for t in tl.select(["App/Features/Inventory/InventoryListView.swift"])["tests"] if t.endswith("Dark")])
        got = tl.select(["AppUITests/CareRoundUITests.swift"])["tests"]
        self.assertIn("-only-testing:CarbStockUITests/CareRoundUITests/testOverbookingDark", got)

    def test_no_part_is_empty(self):
        """No argument means everything."""
        for path in [*tl.SMALL, *(f"AppUITests/{f.name}" for f in Path(tl.ROOT, "AppUITests").glob("*UITests.swift"))]:
            self.assertTrue(all(p["tests"] for p in tl.select([path])["parts"]), path)

    def test_views_take_the_tests_that_open_them(self):
        for path, test in (("Inventory/InventoryHelperView", "KeyboardDoneUITests/testDoneClosesNumberPadAndFreesTheBookButton"),
                           ("Inventory/ProductBarcodeSection", "BarcodeUITests/testLookupNotFoundLight"),
                           ("Inventory/ProductFormView", "SodiumUITests/testSaltCapsuleLight"),
                           ("Inventory/InventoryListView", "SodiumUITests/testBicarbonateAndGelLight")):
            self.assertIn(f"-only-testing:CarbStockUITests/{test}", tl.select([f"App/Features/{path}.swift"])["tests"])
        self.assertEqual(tl.select(["AppTests/StoresTests.swift"])["tests"], ["-only-testing:CarbStockTests"])

    def test_full_runs_every_test_once_on_at_most_five_macs(self):
        got = tl.select([])
        ui = [t for t in got["tests"] if t != "-only-testing:CarbStockTests"]
        self.assertEqual(sorted(ui), sorted(f"-only-testing:CarbStockUITests/{t}" for t in tl.ui_tests()))
        self.assertEqual(got["tests"].count("-only-testing:CarbStockTests"), 1)
        self.assertEqual((len(got["parts"]), got["look"]), (5, "both"))
        self.assertEqual([p["core"] for p in got["parts"]], [True, False, False, False, False])

    def test_parts_are_even(self):
        times = [p["seconds"] for p in tl.select([])["parts"]]
        self.assertLess(max(times) - min(times), 60)

    def test_every_small_change_stays_small(self):
        for path in tl.SMALL:
            got = tl.select([path])
            self.assertEqual(got["level"], "small", path)
            self.assertLessEqual(max(p["seconds"] for p in got["parts"]), 240, path)

    def test_the_list_names_existing_files_and_tests(self):
        every = tl.ui_tests()
        self.assertGreaterEqual(len(every), 79)
        known = set(every) | {t.split("/")[0] for t in every}
        for path, tests in tl.SMALL.items():
            self.assertTrue((tl.ROOT / path).is_file(), path)
            self.assertLessEqual(set(tests), known, path)
        self.assertEqual(set(tl.seconds()) - {"core", "unit"} - set(every), set(), "times of tests that no longer exist")


class RanTest(unittest.TestCase):
    ARGS = ["-only-testing:CarbStockTests", "-only-testing:CarbStockUITests/KeyboardDoneUITests"]
    TEST = "KeyboardDoneUITests testDoneClosesNumberPadAndFreesTheBookButton"

    def ran(self, log, args=None):
        with contextlib.redirect_stdout(io.StringIO()):
            return tl.ran(log, args or self.ARGS)

    def log(self, result):
        return (f"Test Case '-[CarbStockUITests.{self.TEST}]' {result} (1.0 seconds).\n"
                "✔ Test run with 258 tests in 35 suites passed after 6.9 seconds.\n")

    def test_a_stall_is_named(self):
        said = io.StringIO()
        log = self.log("started") + "App animations complete notification not received, will attempt to continue.\n" * 2 + self.log("passed")
        with contextlib.redirect_stdout(said):
            tl.ran(log, self.ARGS)
        self.assertIn(f"{self.TEST.replace(' ', '/')}: 2 min lost", said.getvalue())

    def test_complete(self):
        self.assertEqual(self.ran(self.log("passed")), [])

    def test_missing_failed_and_no_unit_tests_are_reported(self):
        name = self.TEST.replace(" ", "/")
        self.assertEqual(self.ran(""), [f"{name}: did not run", "unit tests: no passed run"])
        self.assertEqual(self.ran(self.log("failed")), [f"{name}: failed"])
        self.assertEqual(self.ran(self.log("skipped")), [f"{name}: skipped"])
        self.assertIn("CareRoundUITests/testOverbookingLight: did not run", self.ran(self.log("passed"), ["-only-testing:CarbStockUITests"]))


class WritingTest(unittest.TestCase):
    def test_no_ui_test_uses_the_look_switch_without_effect(self):
        """XCUIDevice.appearance does nothing with Xcode 27.3: every dark test and picture was light."""
        for file in Path(tl.ROOT, "AppUITests").glob("*.swift"):
            self.assertNotRegex(file.read_text(), r"(XCUIDevice\.shared|device)\.appearance", file.name)


class VerdictTest(unittest.TestCase):
    def needs(self, level="small", app="success", result="success"):
        return {"linux": {"result": "success"}, "app": {"result": app},
                "level": {"result": result, "outputs": {"level": level}}}

    def test_mac_run(self):
        self.assertEqual(lc.gate(self.needs(), mac_run=True), [])
        self.assertEqual(lc.gate(self.needs(app="skipped"), mac_run=True), ["app: skipped"])
        self.assertEqual(lc.gate(self.needs(app="failure"), mac_run=True), ["app: failure"])

    def test_docs_need_no_mac(self):
        self.assertEqual(lc.gate(self.needs("docs", "skipped"), mac_run=True), [])
        self.assertEqual(lc.gate(self.needs("docs", "cancelled"), mac_run=True), ["app: cancelled"])

    def test_without_a_level_nothing_is_green(self):
        self.assertTrue(lc.gate(self.needs(result="failure"), mac_run=False))


if __name__ == "__main__":
    unittest.main()
