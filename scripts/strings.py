#!/usr/bin/env python3
"""Checks the translations in Resources/*.lproj against the words in the code.

    python3 scripts/strings.py          says what's missing, left over or doesn't fit
    python3 scripts/strings.py --tidy   also sorts the files and removes what's left over

English is the key, so en.lproj is empty and a missing line shows in English.
"""
import glob, json, os, plistlib, re, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# Words that are also names in settings or code, so the compiler can't list them. See L(key:).
NAMES = """Home Mouse Trackpad Keyboard Displays Apps Buttons Scrolling Pointer Keys Shortcuts Snippets General Privacy Support Author
Idea Problem Other Day Evening Night""".split() + ["Scurry key"]


def words():
    """Every key in the code, as the compiler sees it."""
    subprocess.run(["swift", "build"], cwd=ROOT, check=True, stdout=subprocess.DEVNULL)
    built = subprocess.run(["swift", "build", "--show-bin-path"], cwd=ROOT, check=True, capture_output=True, text=True).stdout.strip()
    sparkle = os.path.join(ROOT, ".build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64")
    keys = set(NAMES)
    with tempfile.TemporaryDirectory() as t:
        jobs = []
        for m in ("ScurryCore", "Scurry"):
            os.makedirs(f"{t}/{m}/out")
            jobs.append(subprocess.Popen(["xcrun", "swiftc", "-c", "-Onone", "-module-name", m, "-swift-version", "5", "-target", "arm64-apple-macos14", "-I", built, "-I", built + "/Modules", "-F", sparkle,
                                          *sorted(glob.glob(f"{ROOT}/Sources/{m}/*.swift")), "-emit-localized-strings", "-emit-localized-strings-path", f"{t}/{m}/out"],
                                         cwd=f"{t}/{m}", stdout=subprocess.DEVNULL, stderr=subprocess.PIPE))
        for j in jobs:
            e = j.communicate()[1]
            if j.returncode: sys.exit(e.decode())
        for f in glob.glob(f"{t}/*/out/*.stringsdata"):
            for table in json.load(open(f))["tables"].values(): keys.update(x["key"] for x in table)
    for f in glob.glob(f"{ROOT}/Resources/Packs/*.json"):
        p = json.load(open(f))
        keys.update([p["summary"], *(i["name"] for i in p["items"])])
    return {k for k in keys if re.search(r"[^\W\d_]{2}", re.sub(r"%(\d+\$)?(@|lld|u)", "", k))}


def read(path):
    return plistlib.loads(subprocess.run(["plutil", "-convert", "xml1", "-o", "-", path], check=True, capture_output=True).stdout) if os.path.getsize(path) else {}


def write(path, lines):
    q = lambda s: '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'
    with open(path, "w", encoding="utf-8") as f: f.writelines(f"{q(k)} = {q(lines[k])};\n" for k in sorted(lines))


def places(s):
    """What gets filled in, in the order the code passes it."""
    found, at = {}, 0
    for n, kind in re.findall(r"%(?:(\d+)\$)?(@|lld|u)", s):
        at += 1
        found[int(n) if n else at] = kind
    return found


if __name__ == "__main__":
    keys, bad = words(), 0
    print(len(keys), "in the code")
    for path in sorted(glob.glob(f"{ROOT}/Resources/*.lproj/Localizable.strings")):
        language = os.path.basename(os.path.dirname(path))[:-6]
        if language == "en": continue
        t = read(path)
        missing, extra = sorted(keys - t.keys()), sorted(t.keys() - keys)
        wrong = [k for k in t if k in keys and places(k) != places(t[k])]
        print(f"{language}: {len(t)}, missing {len(missing)}, left over {len(extra)}, doesn't fit {len(wrong)}")
        for name, l in (("missing", missing), ("left over", extra), ("doesn't fit", wrong)):
            for k in l: print(f"  {name}: {k!r}")
        bad += len(missing) + len(wrong)
        if "--tidy" in sys.argv: write(path, {k: v for k, v in t.items() if k in keys})
    sys.exit(1 if bad else 0)
