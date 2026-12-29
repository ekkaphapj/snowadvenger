"""Splits the exported index.pck in two so that the menu appears sooner.

index.pck keeps what the title screen needs. rest.pck holds people, animals, sounds, far terrain and
the furnishing of buildings; web/shell.html fetches it in the background and scripts/main.gd mounts it.

    python3 tools/split_pack.py web_build
"""
import re, struct, sys, os

# Everything here is loaded by AntarcticWorld.build_rest() and later, never before.
REST = re.compile("|".join([
    r"^assets/life/(?!detail_(?:leather|wood)|outside|grime)", r"^assets/audio/(?!ui_click|wind_loop)",
    r"^assets/terrain/chunk_(0[3-9]|1\d)\.res", r"^assets/terrain/(rock|heightmap)\.res",
    r"^assets/(models|props)/",
    r"^assets/pbr/(brown_leather|concrete_floor_02|brown_planks_05|corrugated_iron_02|metal_plate)/",
    r"^assets/pbr/snow_02/diff\.jpg$",
]))

def main(folder):
    path = os.path.join(folder, "index.pck")
    d = open(path, "rb").read()
    if d[:4] != b"GDPC":
        sys.exit("not a Godot pack")
    version, = struct.unpack_from("<I", d, 4)
    flags, base = struct.unpack_from("<IQ", d, 20)
    if version < 3 or flags & 1:
        sys.exit("unexpected pack version %d" % version)
    dir_at, = struct.unpack_from("<Q", d, 32)
    head = d[:112]
    p = dir_at
    count, = struct.unpack_from("<I", d, p); p += 4
    files = []
    for _ in range(count):
        n, = struct.unpack_from("<I", d, p); p += 4
        raw = d[p:p + n]; p += n
        off, size = struct.unpack_from("<QQ", d, p)
        tail = d[p + 16:p + 36]; p += 36
        files.append([raw, raw.rstrip(b"\0").decode().replace("res://", ""), d[base + off:base + off + size], tail])
    # An imported asset is two files: "x.png.import" names the converted one below .godot/imported.
    rest = set()
    for raw, name, data, tail in files:
        plain = re.sub(r"\.(import|remap)$", "", name)
        if REST.search(plain):
            rest.add(name)
            for m in re.findall(rb'path(?:\.\w+)?="res://([^"]+)"', data) if name.endswith((".import", ".remap")) else []:
                rest.add(m.decode())
    def write(out, chosen):
        body = bytearray(); entries = bytearray(struct.pack("<I", len(chosen)))
        for raw, name, data, tail in chosen:
            while (base + len(body)) % 32:
                body += b"\0"
            entries += struct.pack("<I", len(raw)) + raw + struct.pack("<QQ", len(body), len(data)) + tail
            body += data
        while (base + len(body)) % 32:
            body += b"\0"
        h = bytearray(head); struct.pack_into("<Q", h, 32, base + len(body))
        open(out, "wb").write(bytes(h) + d[112:base] + bytes(body) + bytes(entries))
        print("%-28s %4d files %6.2f MB" % (out, len(chosen), (base + len(body)) / 1e6))
    write(os.path.join(folder, "rest.pck"), [f for f in files if f[1] in rest])
    write(path, [f for f in files if f[1] not in rest])

main(sys.argv[1])
