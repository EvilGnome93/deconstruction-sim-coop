"""Compare two Ctrl+K id dumps (ids_HHMMSS.txt) made on two PCs that loaded the same save.

Usage: python tools/compare_ids.py my_ids.txt friend_ids.txt
Shows per kind how many objects have the same name (and GUID) on both sides, plus a few examples
of what differs. Lines starting with # are skipped. Old v11 dumps (owner, component, id) also work.
"""
import sys
from collections import defaultdict


def load(path):
    rows = defaultdict(dict)  # kind -> (owner, name) -> (id, loc, extra)
    with open(path, encoding="utf-8-sig", errors="replace") as f:
        for line in f:
            parts = line.rstrip("\r\n").split("\t")
            if not parts[0] or parts[0].startswith("#") or parts[0].startswith("SKIPPED"):
                continue
            if len(parts) == 3:  # v11 format
                parts = ["part", parts[0], parts[1], parts[2], "-", "-"]
            if len(parts) < 6:
                continue
            kind, owner, name, id_, loc, extra = parts[:6]
            rows[kind].setdefault((owner, name), (id_, loc, extra))
    return rows


def main(a_path, b_path):
    a, b = load(a_path), load(b_path)
    all_same = True
    for kind in sorted(set(a) | set(b)):
        ka, kb = a.get(kind, {}), b.get(kind, {})
        both = ka.keys() & kb.keys()
        only_a, only_b = sorted(ka.keys() - kb.keys()), sorted(kb.keys() - ka.keys())
        diff_id = sorted(k for k in both if ka[k][0] != kb[k][0])
        print(f"{kind:6} first={len(ka):5}  second={len(kb):5}  same name={len(both):5}  "
              f"only first={len(only_a):4}  only second={len(only_b):4}  different id={len(diff_id):4}")
        for label, keys in (("only in first", only_a), ("only in second", only_b), ("different id", diff_id)):
            for owner, name in keys[:5]:
                print(f"         {label}: {owner} / {name}")
        if only_a or only_b or diff_id:
            all_same = False
    print()
    print("RESULT: everything matches" if all_same else "RESULT: differences found, see above")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
