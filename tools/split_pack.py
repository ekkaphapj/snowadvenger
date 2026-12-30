"""Splits the exported index.pck in stages so that the menu appears sooner.

index.pck keeps what the title screen needs. world.pck holds sounds, terrain and scenery.
While Godot builds the world, the browser fetches actors and gear in cast.pck (or cast_mobile.pck).

    python3 tools/split_pack.py web_build
"""
import gzip, hashlib, json, os, re, struct, sys
from pathlib import Path

# Match TextureDiet.animals. Keep the existing WebP mip chain starting at 512px,
# avoiding a full resolution decode, GPU upload, readback and resize on phones.
HIDE = re.compile(r"^assets/life/(polar_bear|mammoth|zombie_bear|zombie_seal|stalker|wraith|burrower|hollow_bear|leviathan|white_king|weaver|queen|watcher|listener)_col\.webp$")


def mobile_hide(entry):
    raw, name, data, tail = entry
    # Godot 4.8 CompressedTexture2D v1, single 2D image, individually encoded WebP levels.
    header = struct.unpack_from("<4sIII", data)
    image = struct.unpack_from("<IHHI", data, 36)
    if header != (b"GST2", 1, 1024, 1024) or image != (2, 1024, 1024, 10):
        raise ValueError(f"Unexpected texture format for {name}. Check mobile mip selection.")
    second = 56 + struct.unpack_from("<I", data, 52)[0]
    if data[second + 4:second + 8] != b"RIFF" or data[second + 12:second + 16] != b"WEBP":
        raise ValueError(f"Missing WebP mip for {name}")
    small = bytearray(data[:52]) + data[second:]
    struct.pack_into("<II", small, 8, 512, 512)
    struct.pack_into("<HHI", small, 40, 512, 512, 9)
    return raw, name, small, hashlib.md5(small).digest() + tail[16:]


def publish(folder):
    manifest = {}
    for name in ["index.wasm", "index.pck", "world.pck", "cast.pck", "cast_mobile.pck"]:
        data = (folder / name).read_bytes()
        size = len(data)
        if name.endswith(".pck"):
            data = gzip.compress(data, compresslevel=9, mtime=0)
            (folder / (name + ".gz")).write_bytes(data)
        manifest[name] = [hashlib.sha256(data).hexdigest()[:16], size]
    html = folder / "index.html"
    shell = html.read_text(encoding="utf-8")
    if '"__PACK_MANIFEST__"' not in shell:
        raise ValueError("Missing web loader manifest placeholder")
    html.write_text(shell.replace('"__PACK_MANIFEST__"', json.dumps(manifest)), encoding="utf-8")


# Everything here is loaded by AntarcticWorld.build_rest() and later, never before.
REST = re.compile("|".join([
    r"^assets/life/(?!detail_(?:leather|wood)|outside|grime)", r"^assets/audio/(?!ui_click|wind_loop)",
    r"^assets/terrain/chunk_(0[3-9]|1\d)\.res", r"^assets/terrain/(rock|heightmap)\.res",
    r"^assets/(models|props|caves)/",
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
    world, cast, hides = set(), set(), set()
    for raw, name, data, tail in files:
        plain = re.sub(r"\.(import|remap)$", "", name)
        if REST.search(plain):
            # Bases display gun models during build_rest, before the actors arrive.
            actors = plain.startswith("assets/life/") and not plain.startswith(
                ("assets/life/decor", "assets/life/detail_", "assets/life/gun_")
            )
            group = cast if actors else world
            group.add(name)
            for m in re.findall(rb'path(?:\.\w+)?="res://([^"]+)"', data) if name.endswith((".import", ".remap")) else []:
                group.add(m.decode())
                if HIDE.match(plain):
                    hides.add(m.decode())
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
    if not hides or world & cast:
        raise ValueError("Invalid web pack dependencies")
    actors = [f for f in files if f[1] in cast]
    write(os.path.join(folder, "world.pck"), [f for f in files if f[1] in world])
    write(os.path.join(folder, "cast.pck"), actors)
    write(os.path.join(folder, "cast_mobile.pck"), [mobile_hide(f) if f[1] in hides else f for f in actors])
    write(path, [f for f in files if f[1] not in world and f[1] not in cast])


if __name__ == "__main__":
    main(sys.argv[1])
    publish(Path(sys.argv[1]))
