"""Card k48: puts the outputs tests/gen_doc_outputs.sh stored into the documents, or compares them.

usage: python3 -I tests/splice_doc_outputs.py write|check <folder of stored outputs> <repo root>
A document marks a region with two lines:  <!-- generated:ID -->  and  <!-- /generated -->.
The region holds one fenced block whose text is the file ID in the stored-outputs folder. `write`
replaces every region; `check` leaves the files alone, prints a unified diff of each region that
differs and exits 1 when there is one. A marker whose ID has no stored output, or a stored output
that no document marks, is an error (exit 1): the script and the documents name the same set.
"""
import difflib, pathlib, re, sys

DOCS = ["README.md", "README.ko.md", "docs/04_omlx_codex_local_cli.md"]
# The fence language of an output: json and toml get highlighting, the rest is plain text.
FENCE = {"en.profile-omlx-file": "json", "en.local-command-json": "json", "en.local-check": "json",
         "en.local-failure": "json", "en.codex-config": "toml"}
REGION = re.compile(r"(<!-- generated:(?P<id>[A-Za-z0-9.\-]+) -->\n)(?P<body>.*?)(<!-- /generated -->)", re.S)


def fenced(name, text):
    return "```" + FENCE.get(name, "") + "\n" + text.rstrip("\n") + "\n```\n"


def main(mode, store, root):
    store, root = pathlib.Path(store), pathlib.Path(root)
    stored = {p.name: p.read_text() for p in store.iterdir()}
    marked, differs, problem = set(), False, False
    for doc in DOCS:
        path = root / doc
        text = path.read_text()

        def replace(m):
            nonlocal differs, problem
            name = m.group("id")
            marked.add(name)
            if name not in stored:
                print(f"{doc}: marker {name} has no stored output", file=sys.stderr)
                problem = True
                return m.group(0)
            new = fenced(name, stored[name])
            if new != m.group("body"):
                differs = True
                if mode == "check":
                    sys.stdout.writelines(difflib.unified_diff(
                        m.group("body").splitlines(True), new.splitlines(True),
                        f"{doc} (document) [{name}]", f"{doc} (generated) [{name}]"))
            return m.group(1) + new + m.group(4)

        updated = REGION.sub(replace, text)
        if mode == "write" and updated != text:
            path.write_text(updated)
    for name in sorted(set(stored) - marked):
        print(f"stored output {name} is not marked in any document", file=sys.stderr)
        problem = True
    # `write` fails only on a marker problem (a changed region is what it is for); `check` also fails on a difference.
    sys.exit(1 if problem or (mode == "check" and differs) else 0)


main(*sys.argv[1:4])
