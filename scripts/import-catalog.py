#!/usr/bin/env python3
"""Imports a checked product list (CSV) into the CatalogEntry records of the shared catalog, via cktool.

The pack and flavour colours come from a second CSV (brand, product, flavor, packColor, flavorColor), matched by
brand, product and flavour. It is required because an import never changes an entry afterwards.

Without --apply it only prints what it would create. Entries that already exist (same barcode, or same brand, name
and flavour) are skipped, so a second run is safe. Needs a CloudKit user token of an account with the role Admin
(`xcrun cktool save-token --type user`). The CSV holds manufacturer data and does not belong into this repository.
"""
import argparse
import csv
import datetime
import json
import re
import subprocess
import sys

TEAM = "J2DU2P47XW"
CONTAINER = "iCloud.de.linolaske.carbstock"
# The names `PackColor.storage` knows (PackHue in PackColor.swift); any other colour is "#rrggbb".
HUES = ("yellow", "lime", "mango", "orange", "caramel", "peach", "bloodOrange", "strawberry", "pink", "red",
        "cranberry", "cherry", "violet", "currant", "blue", "navy", "green", "apple", "vanilla", "nougat", "cola",
        "chocolate", "black", "white")


def fields(row, reviewed_at):
    """CloudKit fields of one CSV row, values per piece (or per serving of a powder). Missing stays missing."""
    out = {}

    def put(name, value, kind="doubleType"):
        if value not in (None, ""):
            out[name] = {"type": kind, "value": value}

    powder = row["base_unit"] == "gram"
    # Amounts in the list are per serving; a piece product needs to know how many pieces that is.
    pieces = 1 if powder else int(row["pieces_per_serving"] or 0)
    put("name", row["product"], "stringType")
    put("brand", row["brand"], "stringType")
    put("flavor", row["flavor"], "stringType")
    put("category", row["category"], "stringType")
    put("baseUnit", row["base_unit"], "stringType")
    if powder:
        put("portionAmount", float(row["portion_g"]) if row["portion_g"] else None)
    else:
        put("portionAmount", 1.0)
    for name, column in [("carbsPerPortionG", "carbs_g"), ("proteinPerPortionG", "protein_g"),
                         ("sodiumPerPortionMg", "sodium_mg"), ("caffeinePerPortionMg", "caffeine_mg")]:
        if row[column] != "" and pieces:
            put(name, round(float(row[column]) / pieces, 3))
    if row["bicarbonate"] == "yes":
        put("hasBicarbonate", 1, "int64Type")
    # Only the code of the single piece: scanning a sales box must never look like one gel.
    put("barcode", row["unit_barcode"], "stringType")
    put("packColor", row.get("packColor"), "stringType")
    put("flavorColor", row.get("flavorColor"), "stringType")
    put("confirmations", 1, "int64Type")
    put("reviewedAt", reviewed_at, "timestampType")
    return out


def key(entry):
    return tuple((entry.get(name) or "").casefold() for name in ("brand", "name", "flavor"))


def add_colours(rows, colours):
    """Writes packColor and flavorColor into the rows of the list. Returns the rows without a colour and the colour
    lines without a row."""
    def name(line):
        return key({"brand": line["brand"], "name": line["product"], "flavor": line["flavor"]})

    by_name = {}
    for colour in colours:
        for column in ("packColor", "flavorColor"):
            value = colour[column]
            if value and value not in HUES and not re.fullmatch("#[0-9a-fA-F]{6}", value):
                sys.exit(f"Unknown {column} {value!r} for {colour['brand']} {colour['product']}, nothing was written.")
        if name(colour) in by_name:
            sys.exit(f"Two colour lines for {colour['brand']} {colour['product']} {colour['flavor']}, nothing was written.")
        by_name[name(colour)] = colour
    unmatched, used = [], set()
    for row in rows:
        colour = by_name.get(name(row))
        if colour:
            used.add(name(row))
            row.update(packColor=colour["packColor"], flavorColor=colour["flavorColor"])
        else:
            unmatched.append(row)
    return unmatched, [colour for found, colour in by_name.items() if found not in used]


def read(path):
    with open(path, newline="", encoding="utf-8-sig") as handle:
        return list(csv.DictReader(handle))


def missing(rows, existing):
    """The rows that have no entry yet. `existing`: flat field dictionaries of the published entries."""
    codes = {e["barcode"] for e in existing if e.get("barcode")}
    names = {key(e) for e in existing}
    return [r for r in rows
            if r["unit_barcode"] not in codes
            and key({"brand": r["brand"], "name": r["product"], "flavor": r["flavor"]}) not in names]


def cktool(args, verb, *extra):
    command = ["xcrun", "cktool", verb, "--team-id", TEAM, "--container-id", CONTAINER,
               "--environment", args.environment, "--database-type", "public", "--record-type", "CatalogEntry", *extra]
    result = subprocess.run(command, capture_output=True, text=True)
    if result.returncode:
        sys.exit(f"cktool {verb} failed: {result.stderr.strip() or result.stdout.strip()}")
    return result.stdout


def published(args):
    existing, token = [], None
    while True:
        answer = json.loads(cktool(args, "query-records", *(["--continuation-token", token] if token else [])))
        if "records" not in answer:
            sys.exit("Unexpected answer from cktool, nothing was written.")
        for record in answer["records"]:
            existing.append({k: v.get("value") if isinstance(v, dict) else v for k, v in record["fields"].items()})
        token = answer.get("continuationToken")
        if not token:
            return existing


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("csv", help="checked product list")
    parser.add_argument("--colors", required=True, help="colour list, matched by brand, product and flavour")
    parser.add_argument("--environment", choices=["development", "production"], default="development")
    parser.add_argument("--apply", action="store_true", help="create the records (default: only show them)")
    args = parser.parse_args()
    rows = read(args.csv)
    unmatched, unused = add_colours(rows, read(args.colors))
    print(f"colours: {len(rows) - len(unmatched)} of {len(rows)} rows matched, {len(unmatched)} without, "
          f"{len(unused)} colour lines unused")
    for r in unmatched:
        print(f"no colour: {r['brand']} | {r['product']} | {r['flavor']}")
    for r in unused:
        print(f"unused colour line: {r['brand']} | {r['product']} | {r['flavor']}")
    if args.apply:
        rows_to_create = missing(rows, published(args))
    else:
        rows_to_create = rows
    reviewed_at = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    without_code = sum(not r["unit_barcode"] for r in rows_to_create)
    print(f"{len(rows)} rows, {len(rows_to_create)} to create ({without_code} without a barcode), "
          f"environment {args.environment}")
    if not args.apply:
        for r in rows_to_create:
            print(json.dumps({k: v["value"] for k, v in fields(r, reviewed_at).items()}, ensure_ascii=False))
        print("Dry run: nothing was read or written. Add --apply to create the records.")
        return
    for number, r in enumerate(rows_to_create, 1):
        cktool(args, "create-record", "--fields-json", json.dumps(fields(r, reviewed_at), ensure_ascii=False))
        print(f"{number}/{len(rows_to_create)} {r['brand']} {r['product']} {r['flavor']}")


if __name__ == "__main__":
    main()
