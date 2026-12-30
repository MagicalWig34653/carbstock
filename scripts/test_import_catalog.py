"""Tests for import-catalog.py with invented data only. Run: python3 -I scripts/test_import_catalog.py"""
import csv
import importlib.util
import pathlib
import re
import subprocess
import sys
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("import_catalog", pathlib.Path(__file__).with_name("import-catalog.py"))
importer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(importer)


def row(**values):
    base = dict.fromkeys(["brand", "product", "flavor", "category", "base_unit", "portion_g", "pieces_per_serving",
                          "carbs_g", "protein_g", "sodium_mg", "caffeine_mg", "bicarbonate", "unit_barcode", "pack_barcode"], "")
    base.update(brand="Acme", product="Thing", category="gel", base_unit="piece", pieces_per_serving="1")
    base.update(values)
    return base


class FieldsTest(unittest.TestCase):
    def test_piece_values_are_per_piece(self):
        f = importer.fields(row(category="supplement", pieces_per_serving="2", sodium_mg="500", carbs_g="0",
                                caffeine_mg="60", unit_barcode="4006381333931"), "2026-01-01T00:00:00Z")
        self.assertEqual(f["sodiumPerPortionMg"], {"type": "doubleType", "value": 250.0})
        self.assertEqual(f["caffeinePerPortionMg"]["value"], 30.0)
        self.assertEqual(f["portionAmount"]["value"], 1.0)
        self.assertEqual(f["barcode"], {"type": "stringType", "value": "4006381333931"})
        self.assertEqual(f["confirmations"], {"type": "int64Type", "value": 1})

    def test_missing_values_stay_missing(self):
        f = importer.fields(row(base_unit="gram", pieces_per_serving="", carbs_g=""), "2026-01-01T00:00:00Z")
        for name in ["carbsPerPortionG", "portionAmount", "barcode", "flavor", "hasBicarbonate"]:
            self.assertNotIn(name, f)

    def test_unknown_piece_count_drops_the_amounts(self):
        f = importer.fields(row(pieces_per_serving="", carbs_g="10", sodium_mg="100"), "2026-01-01T00:00:00Z")
        self.assertNotIn("carbsPerPortionG", f)
        self.assertNotIn("sodiumPerPortionMg", f)

    def test_sales_pack_code_is_never_published(self):
        f = importer.fields(row(pack_barcode="4006381333931", bicarbonate="yes"), "2026-01-01T00:00:00Z")
        self.assertNotIn("barcode", f)
        self.assertEqual(f["hasBicarbonate"]["value"], 1)


class PlanTest(unittest.TestCase):
    def test_existing_entries_are_skipped_by_barcode_or_name(self):
        rows = [row(unit_barcode="4006381333931"), row(flavor="Cola"), row(flavor="Lime")]
        existing = [{"barcode": "4006381333931"}, {"brand": "Acme", "name": "Thing", "flavor": "Cola"}]
        self.assertEqual([r["flavor"] for r in importer.missing(rows, existing)], ["Lime"])


def colour(**values):
    base = {"brand": "Acme", "product": "Thing", "flavor": "", "packColor": "navy", "flavorColor": "#18a999"}
    base.update(values)
    return base


class ColourTest(unittest.TestCase):
    def test_colours_are_matched_by_brand_product_and_flavour_not_barcode(self):
        rows = [row(flavor="Cola", unit_barcode="4006381333931"), row(flavor="Lime")]
        colours = [colour(flavor="lime", packColor="white", flavorColor="lime"),
                   colour(flavor="Cola", unit_barcode="5901234123457")]
        unmatched, unused = importer.add_colours(rows, colours)
        self.assertEqual((unmatched, unused), ([], []))
        f = importer.fields(rows[0], "2026-01-01T00:00:00Z")
        self.assertEqual(f["packColor"], {"type": "stringType", "value": "navy"})
        self.assertEqual(f["flavorColor"], {"type": "stringType", "value": "#18a999"})
        self.assertEqual(importer.fields(rows[1], "2026-01-01T00:00:00Z")["packColor"]["value"], "white")

    def test_rows_without_a_match_are_named_and_get_no_colour(self):
        rows = [row(flavor="Cola")]
        unmatched, unused = importer.add_colours(rows, [colour(flavor="Lime")])
        self.assertEqual([r["flavor"] for r in unmatched], ["Cola"])
        self.assertEqual([r["flavor"] for r in unused], ["Lime"])
        f = importer.fields(rows[0], "2026-01-01T00:00:00Z")
        self.assertNotIn("packColor", f)
        self.assertNotIn("flavorColor", f)

    def test_a_value_the_app_cannot_read_stops_the_run(self):
        for bad in ["purple", "#12345", "Navy"]:
            with self.assertRaises(SystemExit):
                importer.add_colours([row()], [colour(packColor=bad)])

    def test_two_colour_rows_for_one_product_stop_the_run(self):
        with self.assertRaises(SystemExit):
            importer.add_colours([row()], [colour(), colour(packColor="black")])

    def test_colour_names_are_the_ones_of_the_app(self):
        swift = pathlib.Path(__file__).parent.parent / "Packages/CarbStockCore/Sources/CarbStockCore/PackColor.swift"
        body = swift.read_text().split("enum PackHue", 1)[1].split("public var hex", 1)[0]
        names = {n.strip() for line in re.findall(r"^\s*case (.+)$", body, re.M) for n in line.split(",")}
        self.assertEqual(set(importer.HUES), names)

    def test_dry_run_reports_the_counts_and_writes_nothing(self):
        with tempfile.TemporaryDirectory() as folder:
            paths = []
            for name, rows in [("list.csv", [row(flavor="Cola"), row(flavor="Lime")]),
                               ("colours.csv", [colour(flavor="Cola")])]:
                paths.append(pathlib.Path(folder) / name)
                with open(paths[-1], "w", newline="") as handle:
                    writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
                    writer.writeheader()
                    writer.writerows(rows)
            out = subprocess.run([sys.executable, "-I", str(pathlib.Path(__file__).with_name("import-catalog.py")),
                                  str(paths[0]), "--colors", str(paths[1])], capture_output=True, text=True, check=True).stdout
        self.assertIn("2 rows, 2 to create", out)
        self.assertIn("colours: 1 of 2 rows matched, 1 without", out)
        self.assertIn("no colour: Acme | Thing | Lime", out)
        self.assertIn("Dry run", out)


if __name__ == "__main__":
    unittest.main()
