"""Compare the Korean pack with the English sources shipped in OpenYAMM."""

import argparse
from collections import Counter, defaultdict
import importlib.util
import json
from pathlib import Path, PurePosixPath
import re
import tempfile
from zipfile import ZipFile


WORKSPACE = Path(__file__).resolve().parent.parent
WORLDS = ("mm6", "mm7", "mm8", "mm9", "xeen", "hesper")
TEXT_SUFFIXES = {".txt", ".lua", ".yml", ".yaml", ".rude", ".str", ".json"}
TEXT_DIRECTORIES = {"events", "scripts", "behaviors", "data_tables", "rulesets", "ui", "dialogue", "journal"}
HANGUL = re.compile(r"[가-힣ㄱ-ㅎㅏ-ㅣ]")
WHITESPACE = re.compile(r"\s+")
STATUS_LITERAL = re.compile(r'\bsetStatusBarEvent\(\s*"([A-Za-z][^"\r\n]+)"')
XEEN_CAMPFIRE_STATUS = re.compile(
    r'\blocal food = math\.random\((\d+), (\d+)\).*?'
    r'evt\.StatusText\("(Food by the fire \(\+)" \.\. food \.\. "(\), and a ring in the ashes\.)"\).*?'
    r'evt\.StatusText\("(You find food by the fire \(\+)" \.\. food \.\. "(\)\.)"\)'
)


def load_extractor():
    path = WORKSPACE / "sources/upstream/tools/l10n.py"
    spec = importlib.util.spec_from_file_location("openyamm_l10n", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def unpack_text(install, output):
    version = (install / "app/current").read_text(encoding="utf-8-sig").strip()
    index_path = install / "app" / version / "index.json"
    index = json.loads(index_path.read_text(encoding="utf-8-sig"))
    store = (index_path.parent / index["store"]).resolve()
    extracted = {}
    for pack in index["packs"]:
        mount = PurePosixPath(pack["mount"].lstrip("/"))
        if not mount.parts or mount.parts[0] not in {"engine", "worlds"}:
            continue
        archive = store / pack["file"]
        with ZipFile(archive) as zipped:
            for member in zipped.infolist():
                name = PurePosixPath(member.filename)
                path = mount / name
                if name.is_absolute() or ".." in path.parts or "\\" in member.filename or ":" in str(path):
                    raise ValueError(f"Unexpected archive path: {path}")
                prefix_length = 1 if path.parts[0] == "engine" else 2
                suffix = path.parts[prefix_length:]
                if not suffix or member.is_dir() or path.suffix.lower() not in TEXT_SUFFIXES:
                    continue
                if suffix[0] not in TEXT_DIRECTORIES and suffix != ("world.yml",):
                    continue
                key = path.as_posix().casefold()
                target = output.joinpath(*path.parts)
                if key in extracted:
                    if extracted[key].read_bytes() != zipped.read(member):
                        raise ValueError(f"Conflicting installed text sources at {path}")
                    continue
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(zipped.read(member))
                extracted[key] = target
    return version, len(extracted)


def add_extra_sources(extractor, template):
    data = extractor.ENGINE / "data_tables"
    rows = extractor.parse_table(extractor.read_text(data / "news_topics_profession.txt"))
    used_topics = {
        int(topic)
        for _, row in rows[1:]
        for topic, body in zip(row[2::2], row[3::2])
        if topic.strip().isdigit() and body.strip().isdigit() and int(topic) and int(body)
    }
    news = data / "npc_news.txt"
    for line, row in extractor.parse_table(extractor.read_text(news)):
        if len(row) > 2 and row[0].strip().isdigit() and int(row[0]) in used_topics:
            template.add("engine", row[2].strip(), f"{extractor.relative(news)}:{line}")
    roster = data / "roster.txt"
    rows = extractor.parse_table(extractor.read_text(roster))
    blurb = rows[1][1].index("Blurb")
    for line, row in rows[2:]:
        if len(row) > blurb and row[0].strip().isdigit() and int(row[0]) > 0:
            template.add("engine", row[blurb], f"{extractor.relative(roster)}:{line}")
    script = extractor.WORLDS / "mm6/events/Global_mm6_mmmerge.lua"
    text = extractor.read_text(script)
    for match in re.finditer(r"\bMM6\.SellCollectorItem\s*\(", text):
        end = extractor._call_end(text, match.end() - 1)
        for start, _, literal in extractor.lua_literals(text[match.end():end]):
            line = text.count("\n", 0, match.end() + start) + 1
            template.add("mm6", literal, f"{extractor.relative(script)}:{line}")


def add_xeen_campfire_statuses(extractor, template):
    statuses = defaultdict(set)
    for path in sorted((extractor.WORLDS / "xeen/events/maps").glob("*.lua")):
        for line_number, line in enumerate(extractor.read_text(path).splitlines(), 1):
            match = XEEN_CAMPFIRE_STATUS.search(line)
            if not match:
                continue
            start, end, with_ring, ring_suffix, without_ring, food_suffix = match.groups()
            reference = f"{extractor.relative(path)}:{line_number}"
            for food in range(int(start), int(end) + 1):
                for english in (f"{with_ring}{food}{ring_suffix}", f"{without_ring}{food}{food_suffix}"):
                    statuses[english].add(reference)
                    template.add("xeen", english, reference)
    return statuses


def read_po(extractor, path):
    return [entry for entry in extractor.parse_po(extractor.read_text(path))[1]
            if entry.msgid and not entry.obsolete]


def make_catalog(extractor):
    catalogs = defaultdict(list)
    issues = []
    for path in sorted((WORKSPACE / "languages/ko/text").glob("*.po")):
        seen = set()
        for entry in read_po(extractor, path):
            if entry.key in seen:
                issues.append({"type": "duplicate", "file": path.name, "context": entry.context, "english": entry.msgid})
            seen.add(entry.key)
            if not entry.translated():
                issues.append({"type": "untranslated_or_fuzzy", "file": path.name, "context": entry.context,
                               "english": entry.msgid})
                continue
            valid = False
            for form, value in enumerate(entry.msgstr):
                if not value:
                    continue
                english = entry.plural if form and entry.plural else entry.msgid
                problem = extractor.mismatch(english, value)
                if problem and entry.plural and form == 0:
                    problem = extractor.mismatch(entry.plural, value)
                if problem:
                    issues.append({"type": "token_mismatch", "file": path.name, "context": entry.context,
                                   "english": english, "translation": value, "reason": problem,
                                   "references": entry.references})
                if form == 0 and not problem:
                    valid = True
            if valid:
                catalogs[entry.msgid].append((path.stem, entry.context, entry.msgstr[0]))
    return catalogs, issues


def lookup(catalog, domain, context, english):
    for text in dict.fromkeys((english, english.strip())):
        options = catalog.get(text, [])
        for _, entry_context, value in options:
            if context and entry_context == context:
                return value
        for file, entry_context, value in options:
            if not entry_context and file == domain:
                return value
        for file, entry_context, value in options:
            if not entry_context and file.startswith("engine"):
                return value
        for _, entry_context, value in options:
            if not entry_context:
                return value
    return None


def equivalent_key(english):
    return WHITESPACE.sub(" ", english.translate(str.maketrans({"’": "'", "‘": "'", "“": '"', "”": '"'}))).strip()


def compare(entries, catalog):
    near_keys = defaultdict(list)
    for english in catalog:
        near_keys[equivalent_key(english)].append(english)
    counts = defaultdict(Counter)
    findings = []
    for domain, domain_entries in sorted(entries.items()):
        for entry in sorted(domain_entries, key=lambda item: item.key):
            value = lookup(catalog, domain, entry.context, entry.msgid)
            if value is None:
                near = [key for key in near_keys[equivalent_key(entry.msgid)]
                        if key != entry.msgid and lookup(catalog, domain, entry.context, key) is not None]
                status = "variant_key" if near else "missing"
            elif HANGUL.search(value):
                counts[domain]["korean"] += 1
                continue
            else:
                near = []
                status = "english_unchanged" if value == entry.msgid else "no_hangul"
            counts[domain][status] += 1
            findings.append({"type": status, "domain": domain, "context": entry.context, "english": entry.msgid,
                             "translation": value, "similar_keys": near, "references": sorted(set(entry.references))})
    return {domain: dict(values) for domain, values in counts.items()}, findings


def code_candidates(extractor, catalog):
    sentences = []
    status_messages = []
    for path in sorted((extractor.ROOT / "game").rglob("*.cpp")):
        for line, text in enumerate(extractor.read_text(path).splitlines(), 1):
            reference = f"{extractor.relative(path)}:{line}"
            for match in STATUS_LITERAL.finditer(text):
                english = match.group(1)
                status_messages.append({"reference": reference, "english": english,
                                        "translation": lookup(catalog, "engine", "", english)})
            if extractor.NOT_SHOWN.search(text):
                continue
            for match in extractor.SENTENCE_LITERAL.finditer(text):
                english = match.group(1)
                if lookup(catalog, "engine", "", english) is None:
                    sentences.append({"reference": reference, "english": english})
    return status_messages, sentences


def font_candidates(extractor, catalog):
    font_dir = WORKSPACE / "languages/ko/engine/fonts/truetype"
    drawable = extractor._ttf_characters(font_dir / "korean.ttf")
    charset = set((font_dir / "korean.charset.txt").read_text(encoding="utf-8-sig"))
    missing = defaultdict(set)
    for english, values in catalog.items():
        for file, _, value in values:
            for character in set(value):
                if ord(character) >= 32 and (ord(character) not in drawable or character not in charset):
                    missing[character].add((file, english))
    return [{"character": character, "codepoint": f"U+{ord(character):04X}",
             "entries": [{"file": file, "english": english} for file, english in sorted(entries)]}
            for character, entries in sorted(missing.items())]


def read_runtime_logs(folder):
    if folder is None:
        return {}
    findings = defaultdict(set)
    completed = []
    for world in WORLDS:
        output = folder / f"{world}.stdout.log"
        expected = f"Scenario passed: ko.audit_{world}"
        if output.is_file() and expected in output.read_text(encoding="utf-8-sig"):
            completed.append(world)
        log = folder / f"{world}.untranslated.tsv"
        if not log.is_file():
            continue
        for line in log.read_text(encoding="utf-8-sig").splitlines():
            context, separator, key = line.partition("\t")
            if separator:
                findings[(context, key)].add(world)
    return {"completed": completed, "lookups": [{"context": context, "english": english, "worlds": sorted(worlds)}
                                                for (context, english), worlds in sorted(findings.items())]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--install", type=Path, required=True)
    parser.add_argument("--source", type=Path, required=True, help="C++ source tree matching the installed version")
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--runtime-logs", type=Path)
    arguments = parser.parse_args()
    extractor = load_extractor()
    catalog, issues = make_catalog(extractor)
    archived = {path.stem: read_po(extractor, path)
                for path in (WORKSPACE / "sources/upstream/templates").glob("*.pot")}
    template_counts, template_findings = compare(archived, catalog)

    source = arguments.source.resolve()
    with tempfile.TemporaryDirectory(prefix="openyamm-l10n-") as temporary:
        assets = Path(temporary) / "assets_dev"
        version, file_count = unpack_text(arguments.install.resolve(), assets)
        extractor.ROOT = source
        extractor.ASSETS = assets
        extractor.ENGINE = assets / "engine"
        extractor.WORLDS = assets / "worlds"
        extractor.LANGUAGES = WORKSPACE / "languages"
        extractor.relative = lambda path: (
            "assets_dev/" + path.relative_to(assets).as_posix() if path.is_relative_to(assets)
            else path.relative_to(source).as_posix()
        )
        extracted = extractor.build_template()
        add_extra_sources(extractor, extracted)
        campfire_statuses = add_xeen_campfire_statuses(extractor, extracted)
        campfire_findings = [
            {"english": english, "translation": lookup(catalog, "xeen", "", english), "references": sorted(references)}
            for english, references in sorted(campfire_statuses.items())
        ]
        unchecked_campfires = {
            reference
            for entry in campfire_findings
            if not HANGUL.search(entry["translation"] or "")
            for reference in entry["references"]
        }
        checked_campfires = set().union(*campfire_statuses.values()) - unchecked_campfires
        for world in WORLDS:
            if not (extractor.WORLDS / world / "world.yml").is_file():
                raise FileNotFoundError(f"Missing installed world manifest: {world}")
        installed_counts, installed_findings = compare(
            {domain: entries.values() for domain, entries in extracted.domains.items()}, catalog)
        status_messages, cpp_candidates = code_candidates(extractor, catalog)
        audit = {
            "release": version,
            "installed_text_files": file_count,
            "template_counts": template_counts,
            "installed_counts": installed_counts,
            "installed_findings": installed_findings,
            "template_findings": template_findings,
            "catalog_issues": issues,
            "xeen_campfire_statuses": campfire_findings,
            "joined_lua_candidates": [row for row in extracted.joined if row[0] not in checked_campfires],
            "raw_status_messages": status_messages,
            "cpp_literal_candidates": cpp_candidates,
            "font_candidates": font_candidates(extractor, catalog),
            "runtime_startup": read_runtime_logs(arguments.runtime_logs),
        }
    arguments.output.write_text(json.dumps(audit, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({key: audit[key] for key in ("release", "installed_text_files", "template_counts", "installed_counts")},
                     ensure_ascii=False, indent=2))
    print(f"Catalog issues: {len(issues)}; joined Lua candidates: {len(audit['joined_lua_candidates'])}")


if __name__ == "__main__":
    main()
