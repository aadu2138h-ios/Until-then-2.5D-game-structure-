#!/usr/bin/env python3
"""
Extracts and cleans all 10 user-uploaded source images into Godot 4.8 2.5D PNG assets:
- Five 6x4 character sheets (960x576 of 160x144 cells, feet anchored y=136, torso x=80)
- Two framed bust portraits (aadarsh_portrait_hd.png, manali_portrait_hd.png)
- Three clean 1024x256 environment panoramas with Gemini watermark patched cleanly

Uses PowerShell .NET System.Drawing to decode JPGs to raw BGRA and pure Python stdlib
zlib/struct to write crisp RGBA PNGs (no Pillow dependency required).
"""

from collections import deque
import math
import os
import shutil
import statistics
import struct
import subprocess
import tempfile
import zlib

PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
UPLOADED_DIR = os.path.normpath(
    r"C:\Users\Aadarsh\.gemini\antigravity\brain\303887f4-6cb7-447b-bb30-68b43f191fb3\.user_uploaded"
)

SHEET_SPECS = [
    ("media_1796987969810_5a8bc9be.jpg", "assets/sprites/characters/aadarsh_3d_sheet.png", "aadarsh"),
    ("media_1796987982470_c4bb3228.jpg", "assets/sprites/characters/manali_3d_sheet.png", "manali"),
    ("media_1796988022041_c3cd2599.jpg", "assets/sprites/characters/market_npcs_3d_sheet.png", "market_npcs"),
    ("media_1796988035725_f441bf99.jpg", "assets/sprites/characters/bystanders_3d_sheet.png", "bystanders"),
    ("media_1796988040087_7c6b69fd.jpg", "assets/sprites/characters/stalker_3d_sheet.png", "stalker"),
]

PORTRAIT_SPECS = [
    ("media_1796987963306_9eb5b599.jpg", "assets/sprites/portraits/aadarsh_portrait_hd.png", (790, 210, 924, 368)),
    ("media_1796987976569_b16e465c.jpg", "assets/sprites/portraits/manali_portrait_hd.png", (790, 210, 924, 368)),
]

PANORAMA_SPECS = [
    ("media_1796987992431_eb09c1d4.jpg", "assets/environments/map_market_overpass.png"),
    ("media_1796987997496_2dfd36f5.jpg", "assets/environments/map_walk_home.png"),
    ("media_1796988013606_36488122.jpg", "assets/environments/map_rooftop.png"),
]


# ---------------------------------------------------------------------------
# PNG Writer & JPG Decoder
# ---------------------------------------------------------------------------

def _png_chunk(tag: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(tag + data) & 0xFFFFFFFF
    return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", crc)


def save_rgba_png(rel_path: str, width: int, height: int, rgba: bytearray) -> str:
    full_path = os.path.join(PROJECT_ROOT, rel_path.replace("/", os.sep))
    os.makedirs(os.path.dirname(full_path), exist_ok=True)
    stride = width * 4
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        start = y * stride
        raw.extend(rgba[start:start + stride])
    ihdr = struct.pack("!IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), 9)
    png_bytes = b"\x89PNG\r\n\x1a\n" + _png_chunk(b"IHDR", ihdr) + _png_chunk(b"IDAT", idat) + _png_chunk(b"IEND", b"")
    with open(full_path, "wb") as f:
        f.write(png_bytes)
    return full_path


def decode_jpgs_to_rgba(filenames: list[str], tmp_dir: str) -> dict[str, tuple[int, int, bytearray]]:
    ps_path = os.path.join(tmp_dir, "decode.ps1")
    lines = [
        "Add-Type -AssemblyName System.Drawing",
        "$items = @(",
    ]
    for fn in filenames:
        src = os.path.join(UPLOADED_DIR, fn).replace("'", "''")
        dst = os.path.join(tmp_dir, fn + ".raw").replace("'", "''")
        lines.append(f"  @{{ src='{src}'; dst='{dst}' }},")
    lines[-1] = lines[-1].rstrip(",")
    lines.extend([
        ")",
        "foreach ($it in $items) {",
        "  $bmp = [System.Drawing.Bitmap]::new($it.src)",
        "  $w = $bmp.Width; $h = $bmp.Height",
        "  $rect = [System.Drawing.Rectangle]::new(0, 0, $w, $h)",
        "  $data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)",
        "  $bytes = New-Object byte[] ($w * $h * 4)",
        "  [System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $bytes, 0, $bytes.Length)",
        "  $bmp.UnlockBits($data)",
        "  $bmp.Dispose()",
        "  $fs = [System.IO.File]::Open($it.dst, [System.IO.FileMode]::Create)",
        "  $bw = [System.IO.BinaryWriter]::new($fs)",
        "  $bw.Write([int32]$w); $bw.Write([int32]$h)",
        "  $bw.Write($bytes)",
        "  $bw.Close(); $fs.Close()",
        "}",
    ])
    with open(ps_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))

    subprocess.run(
        ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", ps_path],
        check=True,
    )

    decoded: dict[str, tuple[int, int, bytearray]] = {}
    for fn in filenames:
        raw_path = os.path.join(tmp_dir, fn + ".raw")
        with open(raw_path, "rb") as f:
            blob = f.read()
        w, h = struct.unpack("<II", blob[:8])
        bgra = blob[8:]
        rgba = bytearray(w * h * 4)
        # Convert BGRA -> RGBA cleanly
        rgba[0::4] = bgra[2::4]
        rgba[1::4] = bgra[1::4]
        rgba[2::4] = bgra[0::4]
        rgba[3::4] = bgra[3::4]
        decoded[fn] = (w, h, rgba)
    return decoded


# ---------------------------------------------------------------------------
# Sprite Sheet Extraction & Cleaning (6x4 -> 960x576 of 160x144 cells)
# ---------------------------------------------------------------------------

def _get_rgb(buf: bytearray, w: int, x: int, y: int) -> tuple[int, int, int]:
    i = (y * w + x) * 4
    return (buf[i], buf[i + 1], buf[i + 2])


def _corner_median_bg(buf: bytearray, w: int, x0: int, y0: int, x1: int, y1: int) -> tuple[int, int, int]:
    rs, gs, bs = [], [], []
    patch = 5
    corners = (
        (x0, y0),
        (max(x0, x1 - patch), y0),
        (x0, max(y0, y1 - patch)),
        (max(x0, x1 - patch), max(y0, y1 - patch)),
    )
    for cx, cy in corners:
        for yy in range(cy, min(y1, cy + patch)):
            for xx in range(cx, min(x1, cx + patch)):
                r, g, b = _get_rgb(buf, w, xx, yy)
                rs.append(r)
                gs.append(g)
                bs.append(b)
    return (int(statistics.median(rs)), int(statistics.median(gs)), int(statistics.median(bs)))


def _l1(c1: tuple[int, int, int], c2: tuple[int, int, int]) -> int:
    return abs(c1[0] - c2[0]) + abs(c1[1] - c2[1]) + abs(c1[2] - c2[2])


def _max_diff(c1: tuple[int, int, int], c2: tuple[int, int, int]) -> int:
    return max(abs(c1[0] - c2[0]), abs(c1[1] - c2[1]), abs(c1[2] - c2[2]))


def _find_row_splits(buf: bytearray, w: int, h: int, bg_ref: tuple[int, int, int]) -> list[tuple[int, int]]:
    row_cnt = []
    for y in range(h):
        cnt = 0
        for x in range(120, 905):
            if _l1(_get_rgb(buf, w, x, y), bg_ref) > 22:
                cnt += 1
        row_cnt.append(cnt)
    gaps = []
    for lo, hi in ((144, 162), (282, 300), (418, 438)):
        best_y = min(range(lo, hi), key=lambda yy: row_cnt[yy])
        gaps.append(best_y)
    return [(2, gaps[0]), (gaps[0], gaps[1]), (gaps[1], gaps[2]), (gaps[2], h - 2)]


def _find_col_splits(buf: bytearray, w: int, y0: int, y1: int, bg_ref: tuple[int, int, int]) -> list[tuple[int, int]]:
    col_cnt = [0] * w
    for x in range(112, 912):
        cnt = 0
        for y in range(y0, y1):
            if x > 940 and y > 495:
                continue
            if _l1(_get_rgb(buf, w, x, y), bg_ref) > 22:
                cnt += 1
        col_cnt[x] = cnt

    splits = [114]
    for nom in (256, 384, 512, 640, 768):
        best_x = min(range(nom - 26, nom + 27), key=lambda xx: col_cnt[xx])
        splits.append(best_x)
    splits.append(910)
    return [(splits[c], splits[c + 1]) for c in range(6)]


def _extract_cell_rgba(
    src_buf: bytearray,
    src_w: int,
    x0: int,
    y0: int,
    x1: int,
    y1: int,
    mode: str,
) -> tuple[int, int, bytearray, tuple[int, int, int]]:
    cw = x1 - x0
    ch = y1 - y0
    bg = _corner_median_bg(src_buf, src_w, x0, y0, x1, y1)
    cell = bytearray(cw * ch * 4)

    # Copy RGB with alpha=255 initially (and erase any watermark corner overlap if present)
    for ly in range(ch):
        sy = y0 + ly
        for lx in range(cw):
            sx = x0 + lx
            i = (ly * cw + lx) * 4
            if sx > 940 and sy > 495:
                cell[i], cell[i + 1], cell[i + 2], cell[i + 3] = bg[0], bg[1], bg[2], 255
            else:
                r, g, b = _get_rgb(src_buf, src_w, sx, sy)
                cell[i], cell[i + 1], cell[i + 2], cell[i + 3] = r, g, b, 255

    # BFS flood fill from all 4 cell borders so enclosed dark clothes/hoodies NEVER get holes!
    l1_thresh = 13
    max_thresh = 6
    visited = bytearray(cw * ch)
    q: deque[tuple[int, int]] = deque()

    def try_seed(lx: int, ly: int) -> None:
        idx = ly * cw + lx
        if visited[idx]:
            return
        i = idx * 4
        rgb = (cell[i], cell[i + 1], cell[i + 2])
        if _l1(rgb, bg) <= l1_thresh and _max_diff(rgb, bg) <= max_thresh:
            visited[idx] = 1
            q.append((lx, ly))

    for lx in range(cw):
        try_seed(lx, 0)
        try_seed(lx, ch - 1)
    for ly in range(ch):
        try_seed(0, ly)
        try_seed(cw - 1, ly)

    while q:
        cx, cy = q.popleft()
        cell[(cy * cw + cx) * 4 + 3] = 0
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < cw and 0 <= ny < ch:
                nidx = ny * cw + nx
                if not visited[nidx]:
                    ni = nidx * 4
                    rgb = (cell[ni], cell[ni + 1], cell[ni + 2])
                    if _l1(rgb, bg) <= l1_thresh and _max_diff(rgb, bg) <= max_thresh:
                        visited[nidx] = 1
                        q.append((nx, ny))

    # Edge feathering / smoke preservation / glow cleaning
    if mode == "smoke":
        # Preserve soft semi-transparent dark smoke wisps cleanly without gray background halo
        for idx in range(cw * ch):
            if visited[idx]:
                continue
            i = idx * 4
            r, g, b = cell[i], cell[i + 1], cell[i + 2]
            dist = _l1((r, g, b), bg)
            if dist <= 16:
                cell[i + 3] = 0
            elif dist < 85:
                a = int(max(0, min(255, (dist - 15) * 3.8)))
                cell[i + 3] = a
                cell[i] = max(4, min(255, int(r * 0.45)))
                cell[i + 1] = max(5, min(255, int(g * 0.45)))
                cell[i + 2] = max(8, min(255, int(b * 0.45)))
    else:
        # Clean 1-pixel exterior anti-alias fringe bordering visited background
        to_soften: list[tuple[int, int]] = []
        for ly in range(ch):
            for lx in range(cw):
                idx = ly * cw + lx
                if visited[idx]:
                    continue
                touch_bg = False
                for nx, ny in ((lx - 1, ly), (lx + 1, ly), (lx, ly - 1), (lx, ly + 1)):
                    if 0 <= nx < cw and 0 <= ny < ch and visited[ny * cw + nx]:
                        touch_bg = True
                        break
                if touch_bg:
                    i = idx * 4
                    dist = _l1((cell[i], cell[i + 1], cell[i + 2]), bg)
                    if dist < 34:
                        a = max(0, min(255, (dist - 15) * 13))
                        to_soften.append((i, a))
        for i, a in to_soften:
            cell[i + 3] = a

    # For flashlight_walk glow, fade faint outer light cone pixels cleanly past hand
    if mode == "glow_right":
        bg_luma = bg[0] + bg[1] + bg[2]
        dark_xs = []
        for ly in range(ch):
            for lx in range(cw):
                i = (ly * cw + lx) * 4
                if cell[i + 3] >= 200 and (cell[i] + cell[i + 1] + cell[i + 2]) < bg_luma - 15:
                    dark_xs.append(lx)
        body_x = int(statistics.median(dark_xs)) if dark_xs else cw // 2
        for ly in range(ch):
            # Remove any faint edge bleed from previous cell's beam tip at far left
            for lx in range(0, max(0, min(cw, body_x - 32))):
                i = (ly * cw + lx) * 4
                cell[i + 3] = 0
            for lx in range(body_x + 25, cw):
                i = (ly * cw + lx) * 4
                if cell[i + 3] == 0:
                    continue
                luma = cell[i] + cell[i + 1] + cell[i + 2]
                if luma > bg_luma + 8:
                    diff = luma - bg_luma
                    a = max(0, min(255, int((diff - 10) * 2.3)))
                    cell[i + 3] = a
                    if a > 0:
                        t = a / 255.0
                        cell[i] = max(0, min(255, int(bg[0] + (cell[i] - bg[0]) / max(0.28, t))))
                        cell[i + 1] = max(0, min(255, int(bg[1] + (cell[i + 1] - bg[1]) / max(0.28, t))))
                        cell[i + 2] = max(0, min(255, int(bg[2] + (cell[i + 2] - bg[2]) / max(0.28, t))))

    return cw, ch, cell, bg


def _place_anchored_cell(
    out_sheet: bytearray,
    out_w: int,
    col: int,
    row: int,
    cw: int,
    ch: int,
    cell: bytearray,
    bg: tuple[int, int, int],
    anchor_foot_y: int = 136,
    anchor_cx: int = 80,
    forced_bottom_y: int | None = None,
) -> int:
    """Blit cleaned sprite into 160x144 cell anchored at (x=80, bottom_foot_y=136). Returns measured bottom_y."""
    target_w, target_h = 160, 144
    bg_luma = bg[0] + bg[1] + bg[2]

    # Collect solid foreground pixels (ignore bright glow halo when locating feet & torso)
    solid_pts: list[tuple[int, int]] = []
    any_pts: list[tuple[int, int]] = []
    for ly in range(ch):
        for lx in range(cw):
            i = (ly * cw + lx) * 4
            a = cell[i + 3]
            if a >= 96:
                any_pts.append((lx, ly))
            if a >= 180:
                luma = cell[i] + cell[i + 1] + cell[i + 2]
                # Exclude faint glow tip pixels from foot/torso anchor calculation
                if luma <= bg_luma + 42 or lx < cw * 0.72:
                    solid_pts.append((lx, ly))

    if not solid_pts and not any_pts:
        return ch - 1

    pts = solid_pts if solid_pts else any_pts
    min_y = min(p[1] for p in pts)
    max_y = max(p[1] for p in pts)
    use_bottom_y = forced_bottom_y if forced_bottom_y is not None else max_y

    # Center horizontally by torso/head band (15%..58% down the sprite) so pointing arms/glows don't jitter X!
    h_span = max(1, max_y - min_y)
    torso_lo = min_y + int(h_span * 0.14)
    torso_hi = min_y + int(h_span * 0.58)
    torso_xs = [p[0] for p in pts if torso_lo <= p[1] <= torso_hi]
    cx_src = int(round(statistics.median(torso_xs))) if torso_xs else (min(p[0] for p in pts) + max(p[0] for p in pts)) // 2

    dx = anchor_cx - cx_src
    dy = anchor_foot_y - use_bottom_y

    # Keep opaque character body inside [0..159] x [0..143]
    all_xs = [p[0] for p in pts]
    min_x, max_x = min(all_xs), max(all_xs)
    if min_x + dx < 1:
        dx = 1 - min_x
    if max_x + dx > target_w - 2:
        dx = (target_w - 2) - max_x
    if min_y + dy < 0:
        dy = -min_y

    ox0 = col * target_w
    oy0 = row * target_h
    for ly in range(ch):
        ty = ly + dy
        if not (0 <= ty < target_h):
            continue
        for lx in range(cw):
            tx = lx + dx
            if not (0 <= tx < target_w):
                continue
            si = (ly * cw + lx) * 4
            sa = cell[si + 3]
            if sa == 0:
                continue
            di = ((oy0 + ty) * out_w + (ox0 + tx)) * 4
            out_sheet[di] = cell[si]
            out_sheet[di + 1] = cell[si + 1]
            out_sheet[di + 2] = cell[si + 2]
            out_sheet[di + 3] = sa

    return max_y


def process_sprite_sheet(src_name: str, dst_rel: str, kind: str, decoded: dict[str, tuple[int, int, bytearray]]) -> str:
    src_w, src_h, src_buf = decoded[src_name]
    bg_ref = _corner_median_bg(src_buf, src_w, 130, 6, 175, 18)
    row_ranges = _find_row_splits(src_buf, src_w, src_h, bg_ref)

    out_w, out_h = 960, 576
    out_sheet = bytearray(out_w * out_h * 4)

    for r, (ry0, ry1) in enumerate(row_ranges):
        col_ranges = _find_col_splits(src_buf, src_w, ry0, ry1, bg_ref)
        smoke_anchor_y: int | None = None
        for c, (cx0, cx1) in enumerate(col_ranges):
            if kind == "stalker" and r == 3 and c == 5:
                continue  # Col 5 is empty after vanish (and watermark zone)
            mode = "opaque"
            if kind == "manali" and r == 2:
                mode = "glow_right"
            elif kind == "stalker" and r == 3 and c >= 2:
                mode = "smoke"

            cw, ch, cell, bg = _extract_cell_rgba(src_buf, src_w, cx0, ry0, cx1, ry1, mode)
            forced_y = smoke_anchor_y if (kind == "stalker" and r == 3 and c >= 1) else None
            measured_y = _place_anchored_cell(
                out_sheet, out_w, c, r, cw, ch, cell, bg,
                anchor_foot_y=136, anchor_cx=80, forced_bottom_y=forced_y,
            )
            if kind == "stalker" and r == 3 and c == 0:
                smoke_anchor_y = measured_y

    return save_rgba_png(dst_rel, out_w, out_h, out_sheet)


# ---------------------------------------------------------------------------
# Portraits & Panoramas
# ---------------------------------------------------------------------------

def process_portrait(
    src_name: str,
    dst_rel: str,
    crop_box: tuple[int, int, int, int],
    decoded: dict[str, tuple[int, int, bytearray]],
) -> str:
    src_w, _, src_buf = decoded[src_name]
    x0, y0, x1, y1 = crop_box
    pw = x1 - x0
    ph = y1 - y0
    out = bytearray(pw * ph * 4)
    for y in range(ph):
        src_row = ((y0 + y) * src_w + x0) * 4
        dst_row = (y * pw) * 4
        out[dst_row:dst_row + pw * 4] = src_buf[src_row:src_row + pw * 4]
    return save_rgba_png(dst_rel, pw, ph, out)


def process_panorama(src_name: str, dst_rel: str, decoded: dict[str, tuple[int, int, bytearray]]) -> str:
    w, h, src_buf = decoded[src_name]
    out = bytearray(src_buf)
    # Cleanly patch Gemini star watermark at bottom-right (x=983..1005, y=217..236)
    # using clean neighboring ground texture 26px to the left with smooth 3px feather.
    px0, py0, px1, py1 = 982, 216, 1006, 237
    shift_x = -28
    for y in range(py0, min(h, py1)):
        wy = min(1.0, min(y - py0 + 1, py1 - y) / 3.0)
        for x in range(px0, min(w, px1)):
            wx = min(1.0, min(x - px0 + 1, px1 - x) / 4.0)
            alpha = wx * wy
            si = (y * w + (x + shift_x)) * 4
            di = (y * w + x) * 4
            out[di] = int(round(out[di] * (1.0 - alpha) + out[si] * alpha))
            out[di + 1] = int(round(out[di + 1] * (1.0 - alpha) + out[si + 1] * alpha))
            out[di + 2] = int(round(out[di + 2] * (1.0 - alpha) + out[si + 2] * alpha))
            out[di + 3] = 255
    return save_rgba_png(dst_rel, w, h, out)


def main() -> None:
    all_files = [s[0] for s in SHEET_SPECS] + [p[0] for p in PORTRAIT_SPECS] + [m[0] for m in PANORAMA_SPECS]
    tmp_dir = tempfile.mkdtemp(prefix="nq_art_")
    try:
        decoded = decode_jpgs_to_rgba(all_files, tmp_dir)
        for src_name, dst_rel, kind in SHEET_SPECS:
            out_p = process_sprite_sheet(src_name, dst_rel, kind, decoded)
            print(f"OK Sheet: {out_p}")
        for src_name, dst_rel, box in PORTRAIT_SPECS:
            out_p = process_portrait(src_name, dst_rel, box, decoded)
            print(f"OK Portrait: {out_p}")
        for src_name, dst_rel in PANORAMA_SPECS:
            out_p = process_panorama(src_name, dst_rel, decoded)
            print(f"OK Panorama: {out_p}")
    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)
    print("Processed all 10 uploaded assets cleanly.")


if __name__ == "__main__":
    main()
