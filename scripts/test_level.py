#!/usr/bin/env python3
"""Picks what a Mac run tests and spreads it over the Macs (.github/workflows/ci.yml, docs/TESTLAUF.md).

docs: only texts, no Mac. small: single views or tests, the tests of their area, one look. full: everything else, every
test, the review pictures in both looks. Whatever is not listed in SMALL is full: storage, deleting, sync, permissions,
shared design, the core package, CI and test tools, unknown files.

    test_level.py select              level and matrix of the current GitHub event, written to GITHUB_OUTPUT
    test_level.py parts [FILE …]      the same for a list of changed files, for people (no file: the full run)
    test_level.py tests PART [FILE …] arguments of one part for scripts/app-tests.sh
    test_level.py changed             arguments for what differs from origin/main, uncommitted changes included
    test_level.py ran LOG [ARG …]     exit 1 unless every test selected by ARG ran and none failed
"""
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SECONDS = ROOT / "scripts/test_seconds.json"     # per UI test on a GitHub Mac; "core" and "unit" for the other two
MACS = 5                                         # GitHub gives the account five Macs for all repositories
SMALL_PART = 120                                 # seconds of tests on one Mac of a small run
MAY_SKIP = {"CloudKitSchemaRunUITests/testCreatesTheDevelopmentSchema"}    # a tool for the maintainer, runs only on demand
UNIT = "CarbStockTests"
UI = "CarbStockUITests"

INVENTORY = ["CareRoundUITests", "CatalogButtonTextUITests/testWholeTextAboveTheProducts", "EmptyStateGoesAwayUITests/testInventoryEmptyStateGoesAway",
             "EmptyStateGoesAwayUITests/testHiddenInventoryNamesTheReason", "HigFixesUITests/testProductAndBatchSheetsAsk", "SodiumUITests",
             "ReviewPicturesUITests/testPackShapes", "ReviewPicturesUITests/testPackSoldOutAndLargeText", "InventoryViewUITests",
             "RatingUITests"]
BARCODE = ["BarcodeUITests", "DisabledLookupButtonUITests", "CatalogUITests/testCatalogHitLight", "CatalogUITests/testLookupStatesLight",
           "CatalogBrowseUITests/testBrowseAndTakeOverLight", "CatalogBrowseUITests/testScannerOpensOverTheForm"]
SHOPPING = ["PurchaseVerdictUITests", "HigFixesUITests/testShoppingSheetsAsk", "HigFixesUITests/testShoppingAndHistoryActions",
            "HigFixesUITests/testHistoryDetailDelete", "HigFixesUITests/testOfferSurvivesSwitching",
            "HigFixesUITests/testFieldsKeepTheirLabels", "SodiumUITests/testSaltCapsuleLight",
            "SodiumUITests/testCaffeineSupplementLight"]
TRAINING = ["HigFixesUITests/testTrainingSheetsAsk", "HigFixesUITests/testSessionActionsAndDelete",
            "EmptyStateGoesAwayUITests/testTrainingEmptyStateGoesAway", "HigFixesUITests/testFieldsKeepTheirLabels"]
# Changed file -> UI tests of its area. The unit tests always run too.
SMALL = {
    "App/Features/Demand/DemandView.swift": ["EmptyStateGoesAwayUITests/testDemandEmptyStateGoesAway",
                                             "EmptyStateUITests/testEveryTabShowsANeutralEmptyState"],
    "App/Features/UseFirst/UseFirstView.swift": ["EmptyStateUITests/testEveryTabShowsANeutralEmptyState",
                                                 "ReviewPicturesUITests/testReviewPictures",
                                                 "SodiumUITests/testBicarbonateAndGelLight"],
    "App/Features/Inventory/BarcodeLogic.swift": BARCODE,
    "App/Features/Inventory/BarcodeScanView.swift": BARCODE,
    "App/Features/Inventory/ProductBarcodeSection.swift": BARCODE,
    "App/Features/Inventory/CatalogBrowseView.swift": ["CatalogBrowseUITests/testBrowseAndTakeOverLight", "CatalogBrowseUITests/testLoadingLight",
                                                       "CatalogBrowseUITests/testUnreachableLight", "CatalogBrowseUITests/testEmptyLight",
                                                       "CatalogBrowseUITests/testFromInventoryLight", "CatalogBrowseUITests/testByHandFromInventory",
                                                       "CatalogBrowseUITests/testPlaceholdersGoWhenUnreachable",
                                                       "CatalogBrowseUITests/testPlaceholdersGoWhenNothingIsThere",
                                                       "CatalogBrowseUITests/testPlaceholdersGoWhenClosedWhileLoading",
                                                       "CatalogBrowseUITests/testUnknownCategoryAndLongNameLight"],
    "App/Features/Inventory/InventoryListView.swift": INVENTORY + ["CatalogBrowseUITests/testFromInventoryLight",
                                                                   "CatalogBrowseUITests/testByHandFromInventory"],
    "App/Features/Inventory/InventoryTile.swift": INVENTORY,
    "App/Features/Inventory/QuantitySheet.swift": INVENTORY,
    "App/Features/Inventory/RatingViews.swift": ["RatingUITests", "InventoryViewUITests"],
    "App/Features/Inventory/InventoryHelperView.swift": ["HigFixesUITests/testInventoryKeepsCounts", "KeyboardDoneUITests"],
    "App/Features/Inventory/PackColorSection.swift": ["ReviewPicturesUITests/testPackColours"],
    "App/Features/Inventory/ProductFormView.swift": ["CareRoundUITests/testFormAndDeleteLight", "SodiumUITests",
                                                     "HigFixesUITests/testProductAndBatchSheetsAsk", "HigFixesUITests/testEditProductAndBatch",
                                                     "HigFixesUITests/testFieldsKeepTheirLabels", "KeyboardDoneUITests",
                                                     "CatalogUITests/testFallbackAndContributeLight", "ReviewPicturesUITests/testPackColours",
                                                     "CatalogBrowseUITests/testBrowseAndTakeOverLight",
                                                     "CatalogBrowseUITests/testScannerOpensOverTheForm",
                                                     "CatalogBrowseUITests/testCaffeineDrinkLight",
                                                     "CatalogBrowseUITests/testCaffeineFieldLargestTextLight",
                                                     "EmptyStateGoesAwayUITests/testInventoryEmptyStateGoesAway"],
    "App/Features/Packing/PackListViews.swift": ["PackListUITests", "HigFixesUITests/testPackListPutBackAndDelete",
                                                 "DisabledMinusUITests/testPutBackMinusAtOneIsVisibleButDisabledLight"],
    "App/Features/Shopping/BoughtSheet.swift": ["HigFixesUITests/testShoppingSheetsAsk"],
    "App/Features/Shopping/OfferDeciderView.swift": SHOPPING,
    "App/Features/Shopping/PurchaseHistoryView.swift": SHOPPING,
    "App/Features/Shopping/ShoppingComponents.swift": SHOPPING,
    "App/Features/Shopping/ShoppingListView.swift": SHOPPING,
    "App/Features/Shopping/ShoppingView.swift": SHOPPING,
    "App/Features/Training/ActivitiesView.swift": ["HigFixesUITests/testBatchArchiveAndRideHideWithoutSwipe"],
    "App/Features/Training/CarbRatesView.swift": ["EmptyStateUITests/testSetupSheetLight"],
    "App/Features/Training/RateSetupView.swift": ["EmptyStateUITests/testSetupSheetLight", "EmptyStateUITests/testSetupSheetLargestText"],
    "App/Features/Training/RateStepperRow.swift": ["EmptyStateUITests/testSetupSheetLight", "EmptyStateUITests/testSetupSheetLargestText"],
    "App/Features/Training/TrainingView.swift": TRAINING,
    "App/Features/Training/WeeklyTemplateView.swift": ["HigFixesUITests/testTemplateDelete", "HigFixesUITests/testTrainingSheetsAsk"],
}


def ui_tests(root=ROOT):
    """Every UI test as `Class/test`, read from the sources: a new test is never missing from a run."""
    found = []
    for file in sorted(Path(root, "AppUITests").glob("*.swift")):
        name = None
        for line in file.read_text().splitlines():
            if m := re.match(r"\s*(?:final\s+)?class\s+(\w+)\s*:\s*XCTestCase", line):
                name = m[1]
            elif name and (m := re.match(r"\s*(?:@MainActor\s+)?func\s+(test\w*)\(\)", line)):
                found.append(f"{name}/{m[1]}")
    return found


def is_docs(path):
    return not path.startswith(("App", "scripts/", ".github/", "Packages/")) and (path.startswith("docs/") or path.endswith(".md"))


def small_tests(path, every):
    """UI tests of one changed file, [] for unit tests, None when the change is not small."""
    if path in SMALL:
        wanted = SMALL[path]
    elif re.fullmatch(r"AppTests/\w+Tests\.swift", path):
        return []
    elif m := re.fullmatch(r"AppUITests/(\w+UITests)\.swift", path):
        wanted = [m[1]]
    else:
        return None
    return [t for t in every if t in wanted or t.split("/")[0] in wanted]


def seconds():
    return json.loads(SECONDS.read_text())


def split(tests, count, known, extra=()):
    """The longest test first, each into the part with the least to do. `extra`: (name, seconds) that go to the first part."""
    typical = 60
    parts = [{"tests": [], "seconds": 0} for _ in range(count)]
    parts[0]["seconds"] = sum(s for _, s in extra)
    for test in sorted(tests, key=lambda t: (-known.get(t, typical), t)):
        part = min(parts, key=lambda p: p["seconds"])
        part["tests"].append(test)
        part["seconds"] += known.get(test, typical)
    return parts


def select(paths, force=False, root=ROOT):
    """{level, look, parts: [{name, core, tests, seconds}], tests}. No path means there is nothing to compare with: full."""
    every, known = ui_tests(root), seconds()
    chosen = None if force or not paths else [small_tests(p, every) for p in paths if not is_docs(p)]
    if chosen == []:
        return {"level": "docs", "look": "light", "parts": [], "tests": []}
    if chosen is None or None in chosen:
        level, look, tests, count = "full", "both", every, MACS
        extra = [("core", known["core"]), ("unit", known["unit"])]
    else:
        level, look = "small", "light"
        # One look: the twin of a light test only repeats it in the dark. A changed test file runs as a whole.
        edited = {Path(p).stem for p in paths if p.startswith("AppUITests/")}
        tests = [t for t in every if any(t in c for c in chosen) and (not t.endswith("Dark") or t.split("/")[0] in edited)]
        extra = [("unit", known["unit"])]
        count = min(MACS, max(1, -(-(sum(known.get(t, 60) for t in tests) + known["unit"]) // SMALL_PART)))
    # A part without tests would hand app-tests.sh no argument, and that means everything.
    parts = [p for i, p in enumerate(split(tests, count, known, extra)) if i == 0 or p["tests"]]
    count = len(parts)
    out = [{"name": f"{i + 1} of {count}", "core": level == "full" and i == 0, "seconds": round(p["seconds"]),
            "tests": ([f"-only-testing:{UNIT}"] if i == 0 else []) + [f"-only-testing:{UI}/{t}" for t in p["tests"]]}
           for i, p in enumerate(parts)]
    return {"level": level, "look": look, "parts": out, "tests": [t for p in out for t in p["tests"]]}


def ran(log, arguments, root=ROOT):
    """Problems as text: selected tests that did not run, failed ones, no unit tests."""
    names = [a.split(":", 1)[1] for a in arguments if a.startswith("-only-testing:")]
    every = ui_tests(root)
    wanted = [t for t in every if not names or f"{UI}/{t}" in names or f"{UI}/{t.split('/')[0]}" in names or UI in names]
    results = {}
    for name, test, result in re.findall(rf"Test Case '-\[{UI}\.(\w+) (\w+)\]' (passed|failed|skipped)", log):
        results[f"{name}/{test}"] = result
    out = [f"{t}: did not run" for t in wanted if t not in results]
    out += [f"{t}: failed" for t, r in results.items() if r == "failed"]
    unit = re.search(r"Test run with (\d+) tests?.* passed", log)
    if (not names or UNIT in names) and not unit:
        out.append("unit tests: no passed run")
    skipped = [t for t, r in results.items() if r == "skipped"]
    out += [f"{t}: skipped" for t in skipped if t not in MAY_SKIP]
    print(f"UI tests: {len(results)} of {len(wanted)} ran, skipped: {', '.join(skipped) or 'none'}; "
          f"unit tests: {unit[1] if unit else 0}")
    stalls = {}
    for block in log.split("Test Case '-[")[1:]:
        if n := block.count("animations complete notification not received"):
            test = block.split("]")[0].split(".")[-1].replace(" ", "/")
            stalls[test] = stalls.get(test, 0) + n
    for test, n in stalls.items():
        print(f"{test}: {n} min lost, XCTest waited for an animation that did not end")
    return out


def _git(*args):
    return subprocess.run(["git", *args], capture_output=True, check=True).stdout.decode()


def forced():
    """Whether an open pull request in this commit carries the label `full-tests`."""
    repo = os.environ["GITHUB_REPOSITORY"]
    answer = subprocess.run(["gh", "pr", "list", "-R", repo, "--label", "full-tests", "--json", "headRefOid"],
                            capture_output=True, text=True, check=True).stdout
    return any(subprocess.run(["git", "merge-base", "--is-ancestor", pull["headRefOid"], "HEAD"], capture_output=True).returncode == 0
               for pull in json.loads(answer))


def main(argv):
    command, rest = (argv or [""])[0], argv[1:]
    if command == "select":
        # On main itself there is no difference: the night and a release get everything.
        paths = [p for p in _git("diff", "--name-only", "--no-renames", "-z", "origin/main...HEAD").split("\0") if p]
        got = select(paths, force=os.environ.get("FULL") == "true" or forced())
        matrix = [{**p, "tests": " ".join(p["tests"])} for p in got["parts"]]
        with open(os.environ["GITHUB_OUTPUT"], "a") as out:
            out.write(f"level={got['level']}\nlook={got['look']}\nparts={json.dumps(matrix)}\n")
        rest = paths
        command = "parts"
    if command == "parts":
        got = select(rest)
        print(f"level: {got['level']}, look: {got['look']}")
        for part in got["parts"]:
            print(f"{part['name']}: {part['seconds'] / 60:.1f} min of tests{', core package' if part['core'] else ''}")
            print("\n".join(f"    {t.removeprefix('-only-testing:')}" for t in part["tests"]))
    elif command == "changed":
        paths = _git("diff", "--name-only", "--no-renames", "-z", _git("merge-base", "origin/main", "HEAD").strip())
        new = _git("ls-files", "--others", "--exclude-standard", "-z")
        got = select([p for p in (paths + new).split("\0") if p])
        print(f"level: {got['level']}", file=sys.stderr)
        print(" ".join(got["tests"]))
    elif command == "tests" and rest:
        print(" ".join(select(rest[1:])["parts"][int(rest[0]) - 1]["tests"]))
    elif command == "ran" and rest:
        found = ran(Path(rest[0]).read_text(errors="replace"), rest[1:])
        print("\n".join(found) or "every selected test ran")
        return 1 if found else 0
    else:
        print(__doc__, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
