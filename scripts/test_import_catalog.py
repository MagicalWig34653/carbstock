"""Tests for import-catalog.py with invented data only. Run: python3 -I scripts/test_import_catalog.py"""
import importlib.util
import pathlib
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


if __name__ == "__main__":
    unittest.main()
