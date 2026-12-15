"""Write an STL as a .js data file so a drawing page works from file:// (no fetch).
Usage: python3 stl2js.py part.stl out_dir/ [name]
The .js adds one flat list of triangle corners (mm) to window.PARTS[name]; name defaults to the STL's stem.
"""
import json, pathlib, re, struct, sys


def triangles(path):
    d = path.read_bytes()
    if len(d) >= 84:
        n = struct.unpack("<I", d[80:84])[0]
        if len(d) == 84 + 50 * n:   # binary STL
            return [round(v, 3) for i in range(n) for v in struct.unpack("<9f", d[84 + 50 * i + 12: 84 + 50 * i + 48])]
    text = d.decode("ascii", errors="replace")
    if not text.lstrip().startswith("solid"):
        sys.exit(f"{path.name}: not a binary or ASCII STL")
    return [round(float(v), 3) for v in re.findall(r"vertex\s+(\S+)\s+(\S+)\s+(\S+)", text) for v in v]


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    stl, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    name = sys.argv[3] if len(sys.argv) > 3 else stl.stem
    v = triangles(stl)
    assert v and len(v) % 9 == 0, f"{stl.name}: no triangles"
    out.mkdir(parents=True, exist_ok=True)
    (out / f"{name}.js").write_text(f"(window.PARTS = window.PARTS || {{}})[{json.dumps(name)}] = {json.dumps(v, separators=(',', ':'))};\n")
    print(f"{out / (name + '.js')}: {len(v) // 9} triangles")
