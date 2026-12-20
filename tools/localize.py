"""Build a private, source-pinned Russian overlay with REasy, or audit MSG pairs.

The checked-in ledger is metadata only. The caller provides the original mods,
a private catalogue and, for comparison, matching stock MSG files. Never read a
save or modify a source file. Imports of the optional codec are deliberately lazy.
"""

import argparse
import copy
import csv
import hashlib
import json
import re
from collections import Counter
from pathlib import Path, PureWindowsPath

EN = 1
RU = 6
LAYERS = {"LeonA", "ClaireB", "LeonPatch", "ClairePatch", "Opening"}
TAG = re.compile(r"<[^<>\r\n]+>")
FIELDS = ("Mod", "Path", "File", "Hash", "Entries", "Edits", "RussianHash")
DEFAULT = Path(__file__).resolve().parents[1] / "manifests" / "Messages.csv"


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def sha(data):
    return hashlib.sha256(data).hexdigest().upper()


def confined(root, relative):
    path = PureWindowsPath(relative)
    require(path.parts and not path.anchor and ".." not in path.parts, "unsafe path")
    require(
        not any(":" in p or p.endswith((" ", ".")) for p in path.parts),
        "invalid filename",
    )
    base = root.resolve()
    target = base.joinpath(*path.parts).resolve()
    require(target.is_relative_to(base), "path leaves root")
    return target


def ledger_rows(ledger):
    with ledger.open(encoding="utf-8-sig", newline="") as stream:
        table = csv.DictReader(stream)
        require(tuple(table.fieldnames or ()) == FIELDS, "unknown ledger format")
        rows = list(table)
    seen = set()
    for row in rows:
        layer = row["Mod"]
        path = row["Path"]
        key = (layer, path.casefold())
        require(key not in seen and layer in LAYERS, "unknown or duplicate layer/path")
        seen.add(key)
        require(
            re.fullmatch(
                r"natives\\stm\\sectionroot\\message\\\w+\\\w+\.msg\.(17|50397457)",
                path,
            ),
            "unexpected MSG path",
        )
        require(
            row["File"].startswith(f"Source\\{layer}\\")
            and row["File"].endswith("\\" + path),
            "input layer mismatch",
        )
        require(0 <= int(row["Edits"]) <= int(row["Entries"]), "bad edit count")
        for field in ("Hash", "RussianHash"):
            if field == "RussianHash" and not row[field] and int(row["Edits"]) == 0:
                continue
            require(re.fullmatch("[0-9A-F]{64}", row[field]), "bad hash")
    require(rows, "empty ledger")
    return rows


def read_msg(data):
    from file_handlers.msg.msg_handler import MsgHandler

    handler = MsgHandler()
    handler.read(data)
    langs = handler.useLanguages
    require(handler.header["version"] in (17, 50397457), "unsupported MSG version")
    require(not handler.userParamTypes, "unexpected MSG parameters")
    require(
        len(set(langs)) == len(langs) and {EN, RU} <= set(langs),
        "language table mismatch",
    )
    require(
        len({e["name"] for e in handler.entries}) == len(handler.entries),
        "duplicate name",
    )
    require(
        len(handler.entries) == handler.header["messageCount"], "incomplete entry table"
    )
    require(
        all(len(e["content"]) == len(langs) for e in handler.entries),
        "missing language cells",
    )
    return handler


def check_text(en, ru, edit):
    """Match controls to the supplied translation, or EN when RU is absent."""
    require(
        en.strip() not in ("", "-") and "#Rejected#" not in en, "reserved or empty cell"
    )
    repair = isinstance(edit, dict)
    if repair:
        require(set(edit) == {"insert_page", "text"}, "unknown edit")
        new = edit["text"]
    else:
        new = edit
    require(
        isinstance(new, str) and new.strip() and new != ru, "empty or redundant edit"
    )
    require(
        not re.search(r"[\x00-\x09\x0b-\x1f\ufffd\ufeff]", new.replace("\r\n", "\n")),
        "invalid character",
    )
    require(
        new.count("<") == new.count(">") == len(TAG.findall(new)), "malformed control"
    )
    require(en == "<END>" or re.search("[А-Яа-яЁё]", new), "missing Russian text")
    ref = ru or en
    controls = TAG.findall(ref)
    require(controls == TAG.findall(en), "review differing source controls")
    slots = sum(t.startswith("<TIME ") for t in controls)
    if repair:
        index = edit["insert_page"]
        pages = ref.split("<PAGE>")
        fixed = new.split("<PAGE>")
        require(isinstance(index, int) and 0 < index < len(pages), "invalid page index")
        require(
            len(fixed) == slots == len(pages) + 1 and fixed[index].strip(),
            "no single page deficit",
        )
        require(
            fixed[1:index] == pages[1:index] and fixed[index + 1 :] == pages[index:],
            "subtitle drift",
        )
        controls.append("<PAGE>")
    require(TAG.findall(new) == controls, "changed control codes")
    if slots:
        require(new.count("<PAGE>") + 1 == slots, "subtitle cue mismatch")
        require(
            all(
                p.strip()
                for p in TAG.sub("", new.replace("<PAGE>", "\x00")).split("\x00")
            ),
            "blank cue",
        )
    if en == "<END>":
        require(not ru and new == en, "unexpected end marker")
    return new


def snapshot(handler):
    return copy.deepcopy(
        (
            handler.header,
            handler.messageTbl,
            handler.useLanguages,
            handler.userParamTypes,
            handler.userParamNames,
            handler.entries,
        )
    )


def serialize(handler, edits, reader=read_msg):
    languages = handler.useLanguages
    en, ru = languages.index(EN), languages.index(RU)
    records = {e["name"]: e for e in handler.entries}
    require(edits and edits.keys() <= records.keys(), "missing translation key")
    for key, edit in edits.items():
        cells = records[key]["content"]
        cells[ru] = check_text(cells[en], cells[ru], edit)
    expected = snapshot(handler)
    # REasy 0.7.6's full rebuild also sorts records. Its string-only path keeps
    # every table, UUID, sound ID, field and position intact.
    handler._update_strings()
    data = bytes(handler._encrypt())
    require(
        snapshot(reader(data)) == expected,
        "round-trip changed the MSG structure or content",
    )
    return data


def pairs(handler):
    en, ru = handler.useLanguages.index(EN), handler.useLanguages.index(RU)
    return {
        entry["name"]: (entry["content"][en], entry["content"][ru])
        for entry in handler.entries
    }


def audit(stock, layer):
    before, after = pairs(stock), pairs(layer)
    result = Counter(entries=len(after), removed=len(before.keys() - after.keys()))
    for key, (en, ru) in after.items():
        old_en, old_ru = before.get(key, ("", ""))
        result["changed_en"] += en != old_en
        result["changed_ru"] += ru != old_ru
        result["missing_ru"] += bool(en.strip() and not ru.strip())
        result["review_same"] += bool(en == ru and re.search("[a-zA-Z]{2,}", en))
        result["review_stale"] += bool(en != old_en and ru == old_ru and ru.strip())
        result["encoding"] += bool(re.search(r"[\x00\ufffd\ufeff]|Рџ|Ð|â€", ru))
        result["cue_mismatch"] += bool(
            "<TIME " in ru and ru.count("<TIME ") != 1 + ru.count("<PAGE>")
        )
    return result


def unique(items):
    result = dict(items)
    require(len(items) == len(result), "duplicate JSON key")
    return result


def process(root, rows, catalog=None, stock=None, output=None, custom=False):
    """Validate all inputs and outputs before creating a fresh overlay."""
    totals = Counter()
    staged = {}
    seen = set()
    for row in rows:
        path, layer = row["Path"], row["Mod"]
        raw = confined(root, row["File"]).read_bytes()
        require(sha(raw) == row["Hash"], f"source mismatch for {layer} {path}")
        totals["source_files"] += 1
        size = int(row["Edits"])
        if stock is None and not size:
            continue
        msg = read_msg(raw)
        require(
            len(msg.entries) == int(row["Entries"])
            and str(msg.header["version"]) == path.split(".")[-1],
            "wrong MSG version or size",
        )
        if stock is not None:
            base = read_msg(confined(stock, path).read_bytes())
            require(
                base.header["version"] == msg.header["version"]
                and base.useLanguages == msg.useLanguages,
                "stock format mismatch",
            )
            totals.update(audit(base, msg))
        if catalog is None or not size:
            continue
        group = PureWindowsPath(path).name.split(".")[0]
        edits = catalog.get(layer, {}).get(group, {})
        require(len(edits) == size, f"edit count mismatch for {layer} {group}")
        seen.add((layer, group))
        data = serialize(msg, edits)
        if not custom:
            require(
                sha(data) == row["RussianHash"], f"output mismatch for {layer} {path}"
            )
        row["RussianHash"] = sha(data)
        staged[f"{layer}\\{path}"] = data
        totals["output_files"] += 1
        totals["cells"] += size
    if catalog is not None:
        require(
            seen
            == {
                (layer, group) for layer, groups in catalog.items() for group in groups
            },
            "unused catalogue group",
        )
    if output is not None:
        require(
            staged and not output.exists(), "choose a new directory for the overlay"
        )
        output.mkdir(parents=True)
        for name, data in staged.items():
            f = confined(output, name)
            f.parent.mkdir(parents=True, exist_ok=True)
            with f.open("xb") as file:
                file.write(data)
            require(f.read_bytes() == data, "overlay read-back failed")
        if custom:
            with (output / "Messages.local.csv").open(
                "x", encoding="utf-8", newline=""
            ) as f:
                writer = csv.DictWriter(f, fieldnames=FIELDS, quoting=csv.QUOTE_ALL)
                writer.writeheader()
                writer.writerows(rows)
    return dict(totals)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root", type=Path, required=True, help="directory containing Source"
    )
    parser.add_argument("--ledger", type=Path, default=DEFAULT)
    parser.add_argument("--stock", type=Path, help="stock mirror starting at natives")
    parser.add_argument("--catalog", type=Path, help="private reviewed edits")
    parser.add_argument(
        "--out", type=Path, help="new directory, omit to verify in memory"
    )
    parser.add_argument(
        "--custom",
        action="store_true",
        help="record alternative hashes in the new output directory",
    )
    args = parser.parse_args()
    if (
        not (args.catalog or args.stock)
        or (args.out and not args.catalog)
        or (args.custom and not args.out)
    ):
        parser.error(
            "supply --stock or --catalog, use --out with --catalog and --custom with --out"
        )
    catalog = (
        json.loads(args.catalog.read_text("utf-8-sig"), object_pairs_hook=unique)
        if args.catalog
        else None
    )
    print(
        json.dumps(
            process(
                args.root,
                ledger_rows(args.ledger),
                catalog,
                args.stock,
                args.out,
                args.custom,
            ),
            sort_keys=True,
        )
    )


if __name__ == "__main__":
    main()
