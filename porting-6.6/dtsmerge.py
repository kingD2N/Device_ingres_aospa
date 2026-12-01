#!/usr/bin/env python3
"""Merge DTS 3 arah per node/properti.

dtsmerge.py BASE OURS THEIRS OUT LOG
  BASE   = versi lama acuan (mis. cape 5.10 qcom)
  OURS   = versi lama acuan yang sudah diubah ke 6.6 (mis. cape 6.6)
  THEIRS = file target versi lama (mis. waipio 5.10 Xiaomi)
Hasil: THEIRS + semua perubahan BASE->OURS, digabung per node & properti.
Urutan mengikuti THEIRS. Hal yang perlu dicek manual ditulis ke LOG.
"""
import re
import sys


class Stmt:
    __slots__ = ("kind", "key", "raw", "header", "children", "close", "indent")

    def __init__(self, kind, key, raw, header=None, children=None, close=None, indent=""):
        self.kind, self.key, self.raw = kind, key, raw
        self.header, self.children, self.close, self.indent = header, children, close, indent


def lex_statements(text, pos, end_on_brace):
    """Return (list of Stmt, new pos). Statements include leading comments/blank lines."""
    out = []
    n = len(text)
    pending = ""  # leading whitespace/comments attached to next statement
    while pos < n:
        # collect whitespace & comments
        m = re.match(r"(\s+|//[^\n]*|/\*.*?\*/)", text[pos:], re.S)
        if m and not text.startswith("/dts-v1/", pos) and not text.startswith("/plugin/", pos) \
                and not text.startswith("/delete-", pos) and not text.startswith("/ {", pos) \
                and not (text.startswith("/", pos) and text[pos:pos + 2] not in ("//", "/*")):
            pending += m.group(0)
            pos += len(m.group(0))
            continue
        if pos >= n:
            break
        if text[pos] == "}" and end_on_brace:
            return out, pos, pending
        if text[pos] == "#" and re.match(r"#\s*(include|define|undef|if|ifdef|ifndef|elif|else|endif|error|pragma)\b", text[pos:]):
            # baris preprocessor (dengan sambungan backslash); '#address-cells' dll. = properti
            e = pos
            while True:
                nl = text.find("\n", e)
                if nl == -1:
                    nl = n
                if text[nl - 1:nl] == "\\":
                    e = nl + 1
                    continue
                break
            raw = text[pos:nl]
            out.append(Stmt("pp", "pp:" + re.sub(r"\s+", " ", raw.strip()), pending + raw))
            pending = ""
            pos = nl
            continue
        # scan a statement until ';' or '{' at depth 0
        i = pos
        depth_ang = 0
        while i < n:
            c = text[i]
            if c == '"':
                j = i + 1
                while j < n and text[j] != '"':
                    j += 2 if text[j] == "\\" else 1
                i = j + 1
                continue
            if text.startswith("/*", i):
                i = text.index("*/", i) + 2
                continue
            if text.startswith("//", i):
                i = text.find("\n", i)
                continue
            if c in "<([":
                depth_ang += 1
            elif c in ">)]":
                depth_ang -= 1
            elif c == ";" and depth_ang <= 0:
                raw = text[pos:i + 1]
                # trailing same-line comment
                m2 = re.match(r"[ \t]*(//[^\n]*|/\*[^\n]*?\*/)", text[i + 1:])
                if m2:
                    raw += m2.group(0)
                    i += len(m2.group(0))
                out.append(Stmt("prop", prop_key(raw), pending + raw))
                pending = ""
                pos = i + 1
                break
            elif c == "{" and depth_ang <= 0:
                header = text[pos:i + 1]
                kids, p2, tailpend = lex_statements(text, i + 1, True)
                # p2 at '}'
                m3 = re.match(r"\}\s*;[ \t]*(//[^\n]*)?", text[p2:])
                close = text[p2:p2 + len(m3.group(0))] if m3 else "}"
                pos = p2 + (len(m3.group(0)) if m3 else 1)
                st = Stmt("node", node_key(header), pending, header, kids, tailpend + close)
                out.append(st)
                pending = ""
                break
            i += 1
        else:
            break
    return out, pos, pending


def prop_key(raw):
    s = raw.strip()
    if s.startswith("/delete-"):
        return "del:" + re.sub(r"\s+", " ", s)
    if s.startswith("/dts-v1/") or s.startswith("/plugin/"):
        return "dir:" + s
    m = re.match(r"([A-Za-z0-9,._+#?-]+)\s*(=|;)", s)
    return "p:" + (m.group(1) if m else re.sub(r"\s+", " ", s))


def node_key(header):
    h = re.sub(r"\s+", " ", header.strip().rstrip("{").strip())
    if h.startswith("&"):
        return "ref:" + h
    if ":" in h and not h.startswith("/"):
        h = h.split(":", 1)[1].strip()
    return "n:" + h


def dedup_keys(stmts):
    seen = {}
    for s in stmts:
        k = s.key
        seen[k] = seen.get(k, 0) + 1
        if seen[k] > 1:
            s.key = f"{k}#{seen[k]}"


def norm(s):
    return re.sub(r"\s+", " ", re.sub(r"/\*.*?\*/|//[^\n]*", "", s, flags=re.S)).strip()


def node_norm(st):
    if st is None:
        return None
    if st.kind != "node":
        return norm(st.raw)
    return norm(st.header) + "{" + "|".join(node_norm(c) for c in st.children) + "}"


LOG = []


def unit_addr(key):
    if key.startswith("ref:") or "@" not in key:
        return None
    a = key.split("@", 1)[1].split("#")[0].lower()
    return ",".join(p.lstrip("0") or "0" for p in a.replace("0x", "").split(","))


def child_keys(st):
    return {c.key for c in st.children} if st is not None and st.kind == "node" else set()


def detect_renames(B, O, T):
    """Node yang di 6.6 hanya berganti header/kunci (mis. &apps_rsc -> &apps_rsc_drv2).
    Kembalikan peta kunci_lama -> kunci_baru, dan ubah kunci+header node di T."""
    bm = {s.key: s for s in B}
    om = {s.key: s for s in O}
    gone = [k for k in bm if k not in om and bm[k].kind == "node"]
    new = [k for k in om if k not in bm and om[k].kind == "node"]
    ren = {}
    for kb in gone:
        cb = child_keys(bm[kb])
        best, score = None, 0.0
        for ko in new:
            if ko in ren.values():
                continue
            ab, ao = unit_addr(kb), unit_addr(ko)
            if (ab is None) != (ao is None) or (ab is not None and ab != ao):
                continue  # alamat beda = node lain, bukan rename
            co = child_keys(om[ko])
            if not cb and not co:
                s = 1.0 if node_norm(bm[kb])[len(norm(bm[kb].header)):] == node_norm(om[ko])[len(norm(om[ko].header)):] else 0
            else:
                s = len(cb & co) / max(1, len(cb | co))
            if s > score:
                best, score = ko, s
        if best is not None and score >= 0.6:
            ren[kb] = best
    for s in T:
        if s.key in ren and s.kind == "node":
            o = om[ren[s.key]]
            LOG.append(f"RENAME-6.6 diterapkan: {s.key} -> {o.key}")
            s.key = o.key
            s.header = o.header
    for s in B:
        if s.key in ren:
            s.key = ren[s.key]
    return ren


def merge_lists(B, O, T, path):
    for lst in (B, O, T):
        dedup_keys(lst)
    detect_renames(B, O, T)
    bm = {s.key: s for s in B}
    om = {s.key: s for s in O}
    tm = {s.key: s for s in T}
    result = []
    for s in T:
        k = s.key
        if k in bm and k not in om:
            if node_norm(bm[k]) != node_norm(s):
                LOG.append(f"HAPUS-6.6 tapi waipio beda: {path}/{k}")
            continue  # dihapus di 6.6
        if k in om:
            result.append(merge_one(bm.get(k), om[k], s, f"{path}/{k}"))
        else:
            result.append(s)
    # tambahan 6.6 (ada di OURS, tidak ada di BASE dan THEIRS)
    tkeys = {s.key for s in result}
    for idx, s in enumerate(O):
        k = s.key
        if k in tkeys or k in tm:
            continue
        if k in bm:
            # ada di base & 6.6 tapi tidak di waipio
            if node_norm(bm[k]) != node_norm(s):
                LOG.append(f"PERUBAHAN-6.6 tidak terpakai (waipio tak punya): {path}/{k}")
            continue
        # sisipkan setelah tetangga sebelumnya di OURS
        pos = 0
        for prev in reversed(O[:idx]):
            ks = [r.key for r in result]
            if prev.key in ks:
                pos = ks.index(prev.key) + 1
                break
        result.insert(pos, s)
        tkeys.add(k)
        if s.kind == "node":
            LOG.append(f"TAMBAH-6.6 node: {path}/{k}")
    # dtc: properti harus sebelum subnode -> pindahkan properti yang tersisip setelah node
    first_node = next((i for i, s in enumerate(result) if s.kind == "node"), None)
    if first_node is not None:
        late = [s for s in result[first_node:] if s.kind == "prop" and not s.key.startswith("del:")]
        if late and path != "":
            rest = [s for s in result if s not in late]
            fn = next(i for i, s in enumerate(rest) if s.kind == "node")
            result = rest[:fn] + late + rest[fn:]
    return result


def merge_one(b, o, t, path):
    if node_norm(o) == node_norm(b):
        return t
    if node_norm(t) == node_norm(b) or node_norm(t) == node_norm(o):
        return o
    if o.kind == "node" and t.kind == "node":
        hb = norm(b.header) if b is not None and b.kind == "node" else None
        header = t.header
        if norm(o.header) != hb and norm(t.header) == hb:
            header = o.header
        elif norm(o.header) != hb and norm(t.header) != norm(o.header):
            LOG.append(f"KONFLIK header node (pakai waipio): {path}")
        kids = merge_lists(b.children if (b is not None and b.kind == "node") else [], o.children, t.children, path)
        return Stmt("node", t.key, t.raw, header, kids, t.close)
    # properti diubah di kedua sisi
    LOG.append(f"KONFLIK properti (pakai 6.6, cek!): {path}\n    6.6   : {norm(o.raw)[:160]}\n    waipio: {norm(t.raw)[:160]}")
    return o


def props_first(children):
    """dtc mewajibkan properti sebelum subnode."""
    fn = next((i for i, s in enumerate(children) if s.kind == "node"), None)
    if fn is None:
        return children
    late = [s for s in children[fn:] if s.kind == "prop" and not s.key.startswith("del:")]
    if not late:
        return children
    rest = [s for s in children if s not in late]
    fn = next(i for i, s in enumerate(rest) if s.kind == "node")
    return rest[:fn] + late + rest[fn:]


def emit(stmts):
    out = []
    for s in stmts:
        if s.kind == "node":
            out.append(s.raw + s.header + emit(props_first(s.children)) + s.close)
        else:
            out.append(s.raw)
    return "".join(out)


def parse(path):
    text = open(path, errors="ignore").read()
    st, pos, tail = lex_statements(text, 0, False)
    return st, tail


def main():
    b, _ = parse(sys.argv[1])
    o, _ = parse(sys.argv[2])
    t, tail = parse(sys.argv[3])
    res = merge_lists(b, o, t, "")
    out = emit(res) + tail
    if not out.endswith("\n"):
        out += "\n"
    open(sys.argv[4], "w").write(out)
    with open(sys.argv[5], "a") as f:
        f.write(f"=== {sys.argv[3]}\n")
        for l in LOG:
            f.write(l + "\n")
    print(f"{sys.argv[4]}: {len(LOG)} catatan")


if __name__ == "__main__":
    main()
