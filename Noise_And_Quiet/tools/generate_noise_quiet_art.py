#!/usr/bin/env python3
"""
Procedural Pixel Art Generator for "Noise & Quiet" (480x270 Until Then-inspired style).
Uses pure Python stdlib (zlib, struct, math, random, os) to emit 36 crisp RGBA PNG assets.
"""

import math
import os
import random
import struct
import zlib

PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))


# ---------------------------------------------------------------------------
# Color & PNG Encoding Utilities
# ---------------------------------------------------------------------------

def hex_c(h: str, a: int = 255) -> tuple[int, int, int, int]:
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def clamp(v: float, lo: float, hi: float) -> float:
    return lo if v < lo else (hi if v > hi else v)


def lerp_c(c1: tuple[int, int, int, int], c2: tuple[int, int, int, int], t: float) -> tuple[int, int, int, int]:
    t = clamp(t, 0.0, 1.0)
    return (
        int(round(c1[0] + (c2[0] - c1[0]) * t)),
        int(round(c1[1] + (c2[1] - c1[1]) * t)),
        int(round(c1[2] + (c2[2] - c1[2]) * t)),
        int(round(c1[3] + (c2[3] - c1[3]) * t)),
    )


def mul_c(c: tuple[int, int, int, int], factor: float, alpha_override: int | None = None) -> tuple[int, int, int, int]:
    return (
        int(clamp(c[0] * factor, 0, 255)),
        int(clamp(c[1] * factor, 0, 255)),
        int(clamp(c[2] * factor, 0, 255)),
        c[3] if alpha_override is None else alpha_override,
    )


BAYER_4X4 = (
    (0 / 16.0, 8 / 16.0, 2 / 16.0, 10 / 16.0),
    (12 / 16.0, 4 / 16.0, 14 / 16.0, 6 / 16.0),
    (3 / 16.0, 11 / 16.0, 1 / 16.0, 9 / 16.0),
    (15 / 16.0, 7 / 16.0, 13 / 16.0, 5 / 16.0),
)


def bayer(x: int, y: int) -> float:
    return BAYER_4X4[y & 3][x & 3]


def _png_chunk(tag: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(tag + data) & 0xFFFFFFFF
    return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", crc)


def save_png(rel_path: str, width: int, height: int, buf: bytearray) -> str:
    full_path = os.path.join(PROJECT_ROOT, rel_path.replace("/", os.sep))
    os.makedirs(os.path.dirname(full_path), exist_ok=True)
    stride = width * 4
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        start = y * stride
        raw.extend(buf[start:start + stride])
    ihdr = struct.pack("!IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), 9)
    png_bytes = b"\x89PNG\r\n\x1a\n" + _png_chunk(b"IHDR", ihdr) + _png_chunk(b"IDAT", idat) + _png_chunk(b"IEND", b"")
    with open(full_path, "wb") as f:
        f.write(png_bytes)
    return full_path


# ---------------------------------------------------------------------------
# Crisp Pixel Canvas
# ---------------------------------------------------------------------------

class Canvas:
    def __init__(self, w: int, h: int, fill: tuple[int, int, int, int] = (0, 0, 0, 0)):
        self.w = w
        self.h = h
        self.buf = bytearray(w * h * 4)
        if fill != (0, 0, 0, 0):
            r, g, b, a = fill
            row = bytes((r, g, b, a)) * w
            for y in range(h):
                self.buf[y * w * 4:(y + 1) * w * 4] = row

    def in_bounds(self, x: int, y: int) -> bool:
        return 0 <= x < self.w and 0 <= y < self.h

    def get(self, x: int, y: int) -> tuple[int, int, int, int]:
        if not self.in_bounds(x, y):
            return (0, 0, 0, 0)
        i = (y * self.w + x) * 4
        return (self.buf[i], self.buf[i + 1], self.buf[i + 2], self.buf[i + 3])

    def set_raw(self, x: int, y: int, col: tuple[int, int, int, int]) -> None:
        if not self.in_bounds(x, y):
            return
        i = (y * self.w + x) * 4
        self.buf[i] = col[0]
        self.buf[i + 1] = col[1]
        self.buf[i + 2] = col[2]
        self.buf[i + 3] = col[3]

    def px(self, x: int, y: int, col: tuple[int, int, int, int]) -> None:
        if not self.in_bounds(x, y):
            return
        sa = col[3]
        if sa == 0:
            return
        i = (y * self.w + x) * 4
        if sa == 255:
            self.buf[i] = col[0]
            self.buf[i + 1] = col[1]
            self.buf[i + 2] = col[2]
            self.buf[i + 3] = 255
            return
        da = self.buf[i + 3]
        if da == 0:
            self.buf[i] = col[0]
            self.buf[i + 1] = col[1]
            self.buf[i + 2] = col[2]
            self.buf[i + 3] = sa
            return
        inv = 255 - sa
        w_dst = (da * inv + 127) // 255
        out_a = sa + w_dst
        if out_a == 0:
            return
        self.buf[i] = min(255, (col[0] * sa + self.buf[i] * w_dst) // out_a)
        self.buf[i + 1] = min(255, (col[1] * sa + self.buf[i + 1] * w_dst) // out_a)
        self.buf[i + 2] = min(255, (col[2] * sa + self.buf[i + 2] * w_dst) // out_a)
        self.buf[i + 3] = min(255, out_a)

    def fill_rect(self, x: int, y: int, w: int, h: int, col: tuple[int, int, int, int]) -> None:
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                self.px(xx, yy, col)

    def rect_border(self, x: int, y: int, w: int, h: int, col: tuple[int, int, int, int]) -> None:
        for xx in range(x, x + w):
            self.px(xx, y, col)
            self.px(xx, y + h - 1, col)
        for yy in range(y, y + h):
            self.px(x, yy, col)
            self.px(x + w - 1, yy, col)

    def line(self, x0: int, y0: int, x1: int, y1: int, col: tuple[int, int, int, int]) -> None:
        dx = abs(x1 - x0)
        dy = -abs(y1 - y0)
        sx = 1 if x0 < x1 else -1
        sy = 1 if y0 < y1 else -1
        err = dx + dy
        x, y = x0, y0
        while True:
            self.px(x, y, col)
            if x == x1 and y == y1:
                break
            e2 = 2 * err
            if e2 >= dy:
                err += dy
                x += sx
            if e2 <= dx:
                err += dx
                y += sy

    def ellipse(self, cx: float, cy: float, rx: float, ry: float, col: tuple[int, int, int, int]) -> None:
        if rx <= 0 or ry <= 0:
            return
        x0 = int(math.floor(cx - rx))
        x1 = int(math.ceil(cx + rx))
        y0 = int(math.floor(cy - ry))
        y1 = int(math.ceil(cy + ry))
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                nx = (x - cx) / rx
                ny = (y - cy) / ry
                if nx * nx + ny * ny <= 1.0:
                    self.px(x, y, col)

    def circle(self, cx: float, cy: float, r: float, col: tuple[int, int, int, int]) -> None:
        self.ellipse(cx, cy, r, r, col)

    def radial_glow(self, cx: float, cy: float, radius: float, col: tuple[int, int, int, int], power: float = 2.0) -> None:
        x0 = max(0, int(math.floor(cx - radius)))
        x1 = min(self.w - 1, int(math.ceil(cx + radius)))
        y0 = max(0, int(math.floor(cy - radius)))
        y1 = min(self.h - 1, int(math.ceil(cy + radius)))
        base_a = col[3]
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                d = math.hypot(x - cx, y - cy) / radius
                if d < 1.0:
                    falloff = (1.0 - d) ** power
                    a = int(base_a * falloff)
                    if a > 0:
                        self.px(x, y, (col[0], col[1], col[2], a))

    def blit(self, src: "Canvas", dx: int, dy: int) -> None:
        for y in range(src.h):
            for x in range(src.w):
                c = src.get(x, y)
                if c[3] > 0:
                    self.px(dx + x, dy + y, c)

    def outline(self, col: tuple[int, int, int, int], threshold: int = 128) -> None:
        to_paint = []
        for y in range(self.h):
            for x in range(self.w):
                if self.get(x, y)[3] >= threshold:
                    continue
                for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                    if self.in_bounds(nx, ny) and self.get(nx, ny)[3] >= threshold:
                        to_paint.append((x, y))
                        break
        for x, y in to_paint:
            self.set_raw(x, y, col)

    def save(self, rel_path: str) -> str:
        return save_png(rel_path, self.w, self.h, self.buf)


# ---------------------------------------------------------------------------
# Crisp 3x5 & 5x7 Pixel Fonts (For Badges, Chalkboards, Flyer)
# ---------------------------------------------------------------------------

FONT_3X5 = {
    "A": ("010", "101", "111", "101", "101"),
    "B": ("110", "101", "110", "101", "110"),
    "C": ("011", "100", "100", "100", "011"),
    "D": ("110", "101", "101", "101", "110"),
    "E": ("111", "100", "110", "100", "111"),
    "F": ("111", "100", "110", "100", "100"),
    "G": ("011", "100", "101", "101", "011"),
    "H": ("101", "101", "111", "101", "101"),
    "I": ("111", "010", "010", "010", "111"),
    "J": ("001", "001", "001", "101", "010"),
    "K": ("101", "101", "110", "101", "101"),
    "L": ("100", "100", "100", "100", "111"),
    "M": ("101", "111", "111", "101", "101"),
    "N": ("110", "101", "101", "101", "101"),
    "O": ("010", "101", "101", "101", "010"),
    "P": ("110", "101", "110", "100", "100"),
    "Q": ("010", "101", "101", "011", "001"),
    "R": ("110", "101", "110", "101", "101"),
    "S": ("011", "100", "010", "001", "110"),
    "T": ("111", "010", "010", "010", "010"),
    "U": ("101", "101", "101", "101", "111"),
    "V": ("101", "101", "101", "101", "010"),
    "W": ("101", "101", "111", "111", "101"),
    "X": ("101", "101", "010", "101", "101"),
    "Y": ("101", "101", "010", "010", "010"),
    "Z": ("111", "001", "010", "100", "111"),
    "0": ("111", "101", "101", "101", "111"),
    "1": ("010", "110", "010", "010", "111"),
    "2": ("110", "001", "010", "100", "111"),
    "3": ("110", "001", "010", "001", "110"),
    "4": ("101", "101", "111", "001", "001"),
    "5": ("111", "100", "110", "001", "110"),
    "6": ("011", "100", "111", "101", "111"),
    "7": ("111", "001", "010", "010", "010"),
    "8": ("111", "101", "111", "101", "111"),
    "9": ("111", "101", "111", "001", "110"),
    ":": ("000", "010", "000", "010", "000"),
    "-": ("000", "000", "111", "000", "000"),
    ".": ("000", "000", "000", "000", "010"),
    "'": ("010", "010", "000", "000", "000"),
    '"': ("101", "101", "000", "000", "000"),
    "?": ("110", "001", "010", "000", "010"),
    "!": ("010", "010", "010", "000", "010"),
    " ": ("000", "000", "000", "000", "000"),
}

FONT_5X7 = {
    "M": ("10001", "11011", "10101", "10101", "10001", "10001", "10001"),
    "I": ("11111", "00100", "00100", "00100", "00100", "00100", "11111"),
    "S": ("01111", "10000", "10000", "01110", "00001", "00001", "11110"),
    "N": ("10001", "11001", "10101", "10011", "10001", "10001", "10001"),
    "G": ("01110", "10001", "10000", "10111", "10001", "10001", "01110"),
    "E": ("11111", "10000", "10000", "11110", "10000", "10000", "11111"),
    " ": ("00000", "00000", "00000", "00000", "00000", "00000", "00000"),
}


def draw_text_3x5(c: Canvas, text: str, x: int, y: int, col: tuple[int, int, int, int], scale: int = 1, spacing: int = 1) -> None:
    cx = x
    for ch in text.upper():
        glyph = FONT_3X5.get(ch, FONT_3X5[" "])
        for ry, row in enumerate(glyph):
            for rx, bit in enumerate(row):
                if bit == "1":
                    c.fill_rect(cx + rx * scale, y + ry * scale, scale, scale, col)
        cx += (3 + spacing) * scale


def draw_text_5x7(c: Canvas, text: str, x: int, y: int, col: tuple[int, int, int, int], scale: int = 1, spacing: int = 1) -> None:
    cx = x
    for ch in text.upper():
        glyph = FONT_5X7.get(ch, FONT_5X7[" "])
        for ry, row in enumerate(glyph):
            for rx, bit in enumerate(row):
                if bit == "1":
                    c.fill_rect(cx + rx * scale, y + ry * scale, scale, scale, col)
        cx += (5 + spacing) * scale


# ---------------------------------------------------------------------------
# Shared Character Palettes
# ---------------------------------------------------------------------------

AADARSH_PAL = {
    "out": hex_c("#1a1321"),
    "skin_base": hex_c("#cc8f6b"),
    "skin_mid": hex_c("#d99d79"),
    "skin_sh": hex_c("#9e634a"),
    "skin_deep": hex_c("#7a4838"),
    "skin_hi": hex_c("#eba983"),
    "rim_warm": hex_c("#ffd199"),
    "hair_dark": hex_c("#17121c"),
    "hair_mid": hex_c("#2b2133"),
    "hair_hi": hex_c("#4a3852"),
    "hair_rim": hex_c("#75565e"),
    "hood_dark": hex_c("#1b2e3b"),
    "hood_mid": hex_c("#2c4a5c"),
    "hood_hi": hex_c("#456f85"),
    "hood_rim": hex_c("#7198a6"),
    "shirt_hi": hex_c("#f5f0e6"),
    "shirt_mid": hex_c("#e3dcd0"),
    "shirt_sh": hex_c("#b5ada5"),
    "strap_dark": hex_c("#241c24"),
    "strap_mid": hex_c("#3d303b"),
    "buckle": hex_c("#d19c52"),
    "pant_dark": hex_c("#141724"),
    "pant_mid": hex_c("#21263b"),
    "pant_hi": hex_c("#363e5c"),
    "shoe": hex_c("#dcd7ce"),
    "shoe_hi": hex_c("#f2ede4"),
    "shoe_sh": hex_c("#8f8c94"),
    "sole": hex_c("#242636"),
    "eye": hex_c("#19121c"),
    "eye_iris": hex_c("#472e28"),
    "eye_w": hex_c("#f5efe8"),
    "phone_glow": hex_c("#7ce3ff"),
    "phone_core": hex_c("#e3faff"),
    "phone_bounce": hex_c("#73d8ff", 115),
}

MANALI_PAL = {
    "out": hex_c("#181221"),
    "skin_base": hex_c("#d49d7e"),
    "skin_mid": hex_c("#e0aa8b"),
    "skin_sh": hex_c("#a66e57"),
    "skin_deep": hex_c("#804f3f"),
    "skin_hi": hex_c("#f0bfa2"),
    "rim_warm": hex_c("#ffd4a3"),
    "hair_dark": hex_c("#15111e"),
    "hair_mid": hex_c("#261f36"),
    "hair_hi": hex_c("#44385c"),
    "hair_rim": hex_c("#705568"),
    "jkt_dark": hex_c("#171624"),
    "jkt_mid": hex_c("#252438"),
    "jkt_hi": hex_c("#3d3b59"),
    "jkt_rim": hex_c("#635770"),
    "top_dark": hex_c("#592335"),
    "top_mid": hex_c("#7a3349"),
    "top_hi": hex_c("#a14a64"),
    "pant_dark": hex_c("#131624"),
    "pant_mid": hex_c("#20253a"),
    "pant_hi": hex_c("#333c59"),
    "cuff_mid": hex_c("#414b6b"),
    "cuff_hi": hex_c("#5c688f"),
    "shoe_upper": hex_c("#272536"),
    "shoe_upper_hi": hex_c("#403d54"),
    "shoe": hex_c("#f2eee9"),
    "shoe_trim": hex_c("#8f3d56"),
    "sole": hex_c("#c7bfb8"),
    "eye": hex_c("#17111c"),
    "eye_iris": hex_c("#362638"),
    "eye_w": hex_c("#f5efe9"),
    "cone_hi": hex_c("#e0bd89"),
    "cone_mid": hex_c("#c49a68"),
    "cone_sh": hex_c("#8f6940"),
    "peanut": hex_c("#ebca83"),
    "peanut_sh": hex_c("#b58543"),
    "ticket": hex_c("#b89cd4"),
    "ticket_hi": hex_c("#d8c2ed"),
    "ticket_sh": hex_c("#82689e"),
}

BYSTANDER_PAL = {
    "out": hex_c("#1a1421"),
    "skin_base": hex_c("#bf8363"),
    "skin_sh": hex_c("#945e45"),
    "skin_hi": hex_c("#d99e7d"),
    "hair": hex_c("#1c1724"),
    "cap": hex_c("#394054"),
    "cap_hi": hex_c("#57617d"),
    "jkt_red": hex_c("#7a3038"),
    "jkt_sh": hex_c("#521f27"),
    "jkt_hi": hex_c("#9e424b"),
    "sleeve": hex_c("#858999"),
    "sleeve_sh": hex_c("#5f6473"),
    "pant": hex_c("#222636"),
    "pant_sh": hex_c("#151824"),
    "pant_hi": hex_c("#353b52"),
    "shoe": hex_c("#d4cfc9"),
    "sole": hex_c("#282b38"),
    "eye": hex_c("#1a121b"),
    "eye_w": hex_c("#ede7e0"),
}


# ---------------------------------------------------------------------------
# Character Sprite Sheet Helpers (64x96 cells, feet anchored at y=90)
# ---------------------------------------------------------------------------

def _draw_person_legs_hd(
    cell: Canvas,
    hip_x: int,
    hip_y: int,
    l_foot_dx: int,
    l_foot_lift: int,
    r_foot_dx: int,
    r_foot_lift: int,
    pant_dark: tuple[int, int, int, int],
    pant_mid: tuple[int, int, int, int],
    pant_hi: tuple[int, int, int, int],
    shoe_upper: tuple[int, int, int, int],
    shoe_trim: tuple[int, int, int, int],
    sole_col: tuple[int, int, int, int],
    cuff_col: tuple[int, int, int, int] | None = None,
    white_sole: bool = False,
) -> None:
    """Draw two articulated legs in 64x96 space from hip_y down to y=90."""
    for is_front, fdx, lift in ((False, l_foot_dx, l_foot_lift), (True, r_foot_dx, r_foot_lift)):
        p_col = pant_mid if is_front else pant_dark
        p_edge = pant_hi if is_front else pant_mid
        sx = hip_x + (2 if is_front else -3)
        fx = hip_x + fdx
        fy = 85 - lift  # sole bottom reaches fy + 5 = 90 - lift
        steps = max(1, fy - hip_y)
        for s in range(steps + 1):
            t = s / steps
            lx = int(round(sx + (fx - sx) * t))
            ly = hip_y + s
            # Natural forward knee curve during swing/stride
            if fdx > 2 and 0.25 < t < 0.72:
                lx += 2
            elif fdx < -2 and 0.35 < t < 0.75:
                lx += 1
            w = 5 if t < 0.45 else 4
            cell.fill_rect(lx - 2, ly, w, 1, p_col)
            if is_front:
                cell.px(lx + w - 3, ly, p_edge)
                if t > 0.15 and t < 0.85:
                    cell.px(lx - 2, ly, pant_dark)
        # Rolled cuff band for Manali's jeans
        if cuff_col is not None:
            cx = fx
            cell.fill_rect(cx - 2, fy - 4, 5, 3, cuff_col if is_front else mul_c(cuff_col, 0.82))
            cell.fill_rect(cx - 2, fy - 1, 5, 1, pant_dark)
        # Detailed 9x5 Sneaker
        u_col = shoe_upper if is_front else mul_c(shoe_upper, 0.82)
        s_col = sole_col if is_front else mul_c(sole_col, 0.85)
        cell.fill_rect(fx - 2, fy, 7, 3, u_col)
        cell.fill_rect(fx + 3, fy + 1, 4, 2, u_col)
        cell.fill_rect(fx, fy, 3, 1, shoe_trim if is_front else mul_c(shoe_trim, 0.8))
        cell.px(fx + 5, fy + 1, shoe_trim if white_sole else shoe_upper)
        # Sole at y = fy+3..fy+5 (bottom at y=90 when lift=0)
        sole_hi = hex_c("#f7f4f0") if white_sole else mul_c(s_col, 1.15)
        cell.fill_rect(fx - 2, fy + 3, 9, 1, sole_hi if is_front else s_col)
        cell.fill_rect(fx - 2, fy + 4, 9, 1, s_col)


def _draw_aadarsh_head_hd(
    c: Canvas,
    hx: int,
    hy: int,
    blink: bool = False,
    wide_eye: bool = False,
    phone_lit: bool = False,
    look_down: bool = False,
) -> None:
    p = AADARSH_PAL
    # Neck
    c.fill_rect(hx + 5, hy + 16, 6, 6, p["skin_sh"])
    c.fill_rect(hx + 7, hy + 17, 4, 4, p["skin_base"])
    c.fill_rect(hx + 6, hy + 17, 5, 2, p["skin_deep"])

    # Head / Face oval (~15x17)
    c.ellipse(hx + 9, hy + 10, 7.5, 8.2, p["skin_sh"])
    c.ellipse(hx + 9.5, hy + 10, 6.8, 7.5, p["skin_base"])
    c.ellipse(hx + 12, hy + 10.5, 4.2, 5.8, p["skin_mid"])
    c.fill_rect(hx + 14, hy + 9, 2, 6, p["skin_hi"])
    # Subtle jawline + nose bridge
    c.px(hx + 16, hy + 11, p["skin_hi"])
    c.px(hx + 16, hy + 12, p["skin_base"])
    c.fill_rect(hx + 11, hy + 16, 4, 1, p["skin_sh"])
    # Mouth hint
    c.fill_rect(hx + 13, hy + 15, 2, 1, p["skin_deep"])

    # Ear
    c.fill_rect(hx + 3, hy + 9, 3, 5, p["skin_sh"])
    c.fill_rect(hx + 4, hy + 10, 2, 3, p["skin_base"])

    # Detailed Eye
    ey = hy + (11 if look_down else 10)
    if blink:
        c.fill_rect(hx + 11, ey + 1, 3, 1, p["eye"])
    elif wide_eye:
        c.fill_rect(hx + 11, ey - 1, 4, 3, p["eye_w"])
        c.fill_rect(hx + 13, ey, 2, 2, p["eye"])
        c.px(hx + 13, ey, p["eye_w"])
        c.fill_rect(hx + 11, ey - 2, 4, 1, p["hair_dark"])
    else:
        c.fill_rect(hx + 11, ey, 4, 2, p["eye_w"])
        c.fill_rect(hx + 12, ey, 2, 2, p["eye_iris"])
        c.px(hx + 13, ey, p["eye"])
        c.px(hx + 12, ey, p["eye_w"])
        c.fill_rect(hx + 11, ey - 1, 4, 1, p["hair_dark"])

    # Messy dark tousled hair with golden dusk rim
    c.ellipse(hx + 8, hy + 4.5, 8.2, 5.0, p["hair_dark"])
    c.fill_rect(hx + 1, hy + 4, 5, 11, p["hair_dark"])
    c.ellipse(hx + 7, hy + 4, 5.5, 3.2, p["hair_mid"])
    c.fill_rect(hx + 4, hy + 2, 5, 2, p["hair_hi"])
    c.fill_rect(hx + 2, hy + 1, 5, 1, p["hair_rim"])
    # Layered bangs falling over forehead
    for fx, fw, fh in ((hx + 6, 3, 5), (hx + 9, 3, 6), (hx + 12, 3, 5), (hx + 14, 2, 4)):
        c.fill_rect(fx, hy + 4, fw, fh, p["hair_dark"])
        c.px(fx + 1, hy + 5, p["hair_mid"])
    # Stray back hair tuft
    c.fill_rect(hx, hy + 5, 2, 3, p["hair_dark"])
    c.px(hx, hy + 5, p["hair_rim"])

    if phone_lit:
        c.px(hx + 15, hy + 10, p["phone_glow"])
        c.px(hx + 15, hy + 13, p["phone_glow"])
        c.px(hx + 14, hy + 12, p["phone_core"])


def _draw_aadarsh_cell(pose: str, frame: int) -> Canvas:
    p = AADARSH_PAL
    c = Canvas(64, 96)

    if pose == "sit":
        bob = 1 if frame == 1 else 0
        # Sitting thighs at y=63..69 (rests squarely on bench seat at y~565!), knees bent down to y=87..90
        c.fill_rect(23, 61 + bob, 16, 7, p["pant_dark"])
        c.fill_rect(25, 61 + bob, 14, 6, p["pant_mid"])
        c.fill_rect(28, 61 + bob, 9, 2, p["pant_hi"])
        # Back & front lower legs
        c.fill_rect(31, 67 + bob, 5, 18, p["pant_dark"])
        c.fill_rect(35, 65 + bob, 6, 20, p["pant_mid"])
        c.fill_rect(39, 66 + bob, 2, 18, p["pant_hi"])
        # Sneakers near y=86..90
        c.fill_rect(30, 85, 7, 3, p["shoe_sh"])
        c.fill_rect(30, 88, 8, 2, p["sole"])
        c.fill_rect(35, 85, 8, 3, p["shoe"])
        c.fill_rect(37, 85, 4, 1, p["shoe_hi"])
        c.fill_rect(35, 88, 9, 2, p["sole"])

        # Backpack resting behind lower back on bench
        c.fill_rect(18, 40 + bob, 6, 20, p["strap_dark"])
        c.fill_rect(19, 41 + bob, 4, 17, p["strap_mid"])
        # Open slate-teal hoodie + collared school shirt
        c.fill_rect(23, 35 + bob, 14, 28, p["hood_dark"])
        c.fill_rect(24, 35 + bob, 12, 27, p["hood_mid"])
        c.fill_rect(33, 36 + bob, 4, 24, p["hood_hi"])
        c.fill_rect(35, 36 + bob, 3, 12, p["shirt_mid"])
        c.fill_rect(35, 35 + bob, 3, 3, p["shirt_hi"])
        # Backpack strap over shoulder
        c.fill_rect(27, 35 + bob, 3, 18, p["strap_dark"])
        c.px(28, 48 + bob, p["buckle"])
        # Resting arms on lap
        c.fill_rect(27, 43 + bob, 5, 13, p["hood_mid"])
        c.fill_rect(30, 53 + bob, 9, 4, p["hood_hi"])
        c.fill_rect(38, 54 + bob, 4, 3, p["skin_base"])

        _draw_aadarsh_head_hd(c, 22, 16 + bob, blink=(frame == 1), look_down=True)
        c.outline(p["out"])
        return c

    # Standing / Walk / Action poses (feet anchored at y=90)
    bob = 0
    l_dx, l_lift, r_dx, r_lift = -3, 0, 3, 0
    arm_dx = 0
    lean = 0
    if pose == "idle":
        bob = 1 if frame in (1, 2) else 0
        l_dx, r_dx = -2, 3
    elif pose == "walk":
        walk_t = [
            (8, 0, -8, 2, 2),
            (4, 0, -2, 4, 0),
            (-2, 2, 4, 2, -1),
            (-8, 2, 8, 0, 2),
            (-2, 4, 4, 0, 0),
            (4, 2, -2, 2, -1),
        ]
        l_dx, l_lift, r_dx, r_lift, bob = walk_t[frame % 6]
        arm_dx = 2 if frame in (0, 1, 5) else -2
    elif pose == "phone":
        bob = 1 if frame == 1 else 0
        l_dx, r_dx = -2, 3
    elif pose == "breathe_panic":
        bob = 1 if frame == 1 else 0
        lean = 2
        l_dx, r_dx = -4, 4
    elif pose == "interact":
        lean = (0, 2, 2, 1)[frame % 4]
        l_dx, r_dx = -2, 3

    hip_x = 31 + lean
    hip_y = 60 + bob
    _draw_person_legs_hd(
        c, hip_x, hip_y, l_dx, l_lift, r_dx, r_lift,
        p["pant_dark"], p["pant_mid"], p["pant_hi"],
        p["shoe"], p["shoe_sh"], p["sole"],
    )

    tx = 22 + lean
    ty = 33 + bob - (1 if pose == "breathe_panic" else 0)
    # Backpack peeking behind back
    c.fill_rect(tx - 5, ty + 4, 6, 19, p["strap_dark"])
    c.fill_rect(tx - 4, ty + 5, 4, 16, p["strap_mid"])
    c.px(tx - 4, ty + 6, p["rim_warm"])

    # Open slate-teal hoodie
    c.fill_rect(tx, ty, 16, 28, p["hood_dark"])
    c.fill_rect(tx + 1, ty, 14, 27, p["hood_mid"])
    c.fill_rect(tx + 11, ty + 1, 5, 25, p["hood_hi"])
    c.fill_rect(tx, ty + 1, 2, 6, p["hood_rim"])  # sunset shoulder catch
    # Crisp white collared school shirt visible down front opening
    c.fill_rect(tx + 12, ty + 2, 4, 22, p["shirt_mid"])
    c.fill_rect(tx + 13, ty + 2, 3, 18, p["shirt_hi"])
    c.fill_rect(tx + 11, ty - 1, 5, 4, p["shirt_hi"])  # collar fold
    c.fill_rect(tx + 12, ty + 2, 2, 1, p["shirt_sh"])
    # Hoodie hood behind neck
    c.fill_rect(tx - 3, ty, 5, 8, p["hood_dark"])
    c.fill_rect(tx - 2, ty + 1, 3, 5, p["hood_hi"])
    # Backpack shoulder strap curving across hoodie
    c.fill_rect(tx + 5, ty + 1, 3, 21, p["strap_dark"])
    c.fill_rect(tx + 6, ty + 2, 1, 18, p["strap_mid"])
    c.fill_rect(tx + 5, ty + 15, 3, 2, p["buckle"])
    # Hoodie lower pocket
    c.fill_rect(tx + 4, ty + 20, 9, 6, p["hood_dark"])
    c.fill_rect(tx + 5, ty + 20, 8, 5, p["hood_mid"])

    # Arms per pose
    if pose in ("idle", "walk"):
        ax = tx + 4 + arm_dx
        c.fill_rect(ax, ty + 6, 5, 14, p["hood_mid"])
        c.fill_rect(ax + 1, ty + 7, 4, 12, p["hood_hi"])
        c.fill_rect(ax + 3, ty + 19, 4, 4, p["hood_dark"])
        if pose == "idle":
            c.fill_rect(ax + 5, ty + 21, 3, 2, p["skin_base"])
    elif pose == "phone":
        c.fill_rect(tx + 5, ty + 7, 5, 10, p["hood_mid"])
        c.fill_rect(tx + 8, ty + 13, 9, 4, p["hood_hi"])
        c.fill_rect(tx + 16, ty + 11, 3, 4, p["skin_base"])
        # Glowing smartphone
        c.fill_rect(tx + 18, ty + 5, 3, 8, p["phone_glow"])
        c.fill_rect(tx + 19, ty + 6, 1, 5, p["phone_core"])
        if frame == 1:
            c.px(tx + 18, ty + 7, p["phone_core"])
    elif pose == "breathe_panic":
        c.fill_rect(tx + 2, ty - 1, 12, 3, p["hood_hi"])
        c.fill_rect(tx + 3, ty + 5, 6, 10, p["hood_mid"])
        c.fill_rect(tx + 7, ty + 8, 7, 4, p["hood_hi"])
        c.fill_rect(tx + 12, ty + 7, 4, 3, p["skin_base"])
    elif pose == "interact":
        reach = (4, 10, 12, 6)[frame % 4]
        c.fill_rect(tx + 6, ty + 5, 5, 8, p["hood_mid"])
        c.fill_rect(tx + 9, ty + 7, reach, 4, p["hood_hi"])
        c.fill_rect(tx + 9 + reach, ty + 7, 3, 3, p["skin_base"])

    _draw_aadarsh_head_hd(
        c, 22 + lean, 12 + bob + (1 if pose == "breathe_panic" else 0),
        blink=(pose == "idle" and frame == 2),
        wide_eye=(pose == "breathe_panic"),
        phone_lit=(pose == "phone"),
        look_down=(pose in ("phone", "breathe_panic")),
    )
    if pose == "phone":
        c.radial_glow(tx + 19, ty + 8, 12.0 + frame * 2, p["phone_bounce"], power=1.8)
    c.outline(p["out"])
    return c


def _draw_manali_head_hd(c: Canvas, hx: int, hy: int, blink: bool = False) -> None:
    p = MANALI_PAL
    c.fill_rect(hx + 5, hy + 16, 5, 6, p["skin_sh"])
    c.fill_rect(hx + 6, hy + 17, 4, 4, p["skin_base"])
    c.fill_rect(hx + 5, hy + 17, 5, 2, p["skin_deep"])

    c.ellipse(hx + 9, hy + 10, 7.2, 8.0, p["skin_sh"])
    c.ellipse(hx + 9.5, hy + 10, 6.4, 7.2, p["skin_base"])
    c.ellipse(hx + 12, hy + 10.5, 3.8, 5.5, p["skin_mid"])
    c.fill_rect(hx + 14, hy + 9, 2, 5, p["skin_hi"])
    c.px(hx + 16, hy + 11, p["skin_hi"])
    c.fill_rect(hx + 12, hy + 15, 2, 1, p["skin_deep"])

    # Cool half-lidded eye
    ey = hy + 10
    if blink:
        c.fill_rect(hx + 11, ey + 1, 3, 1, p["eye"])
    else:
        c.fill_rect(hx + 11, ey, 4, 2, p["eye_w"])
        c.fill_rect(hx + 12, ey, 2, 2, p["eye"])
        c.px(hx + 12, ey, p["eye_w"])
        c.fill_rect(hx + 11, ey - 1, 4, 1, p["hair_dark"])

    # Layered dark shoulder-length hair + ragged bangs + cheek strand
    c.ellipse(hx + 8, hy + 5, 8.2, 5.2, p["hair_dark"])
    c.fill_rect(hx + 1, hy + 4, 6, 20, p["hair_dark"])
    c.fill_rect(hx + 2, hy + 6, 4, 16, p["hair_mid"])
    c.fill_rect(hx + 3, hy + 2, 6, 3, p["hair_hi"])
    c.fill_rect(hx + 1, hy + 2, 4, 1, p["hair_rim"])
    # Bangs & cheek framing lock
    c.fill_rect(hx + 8, hy + 4, 7, 5, p["hair_dark"])
    c.fill_rect(hx + 13, hy + 5, 3, 4, p["hair_mid"])
    c.fill_rect(hx + 7, hy + 8, 2, 9, p["hair_dark"])


def _draw_manali_cell(pose: str, frame: int) -> Canvas:
    p = MANALI_PAL
    c = Canvas(64, 96)

    if pose == "sit_peanut":
        swing = 4 if frame == 1 else 0
        # Seated cuffed jeans & crisp white-soled sneakers
        c.fill_rect(23, 61, 16, 6, p["pant_dark"])
        c.fill_rect(24, 61, 14, 5, p["pant_mid"])
        # Back leg
        c.fill_rect(31, 66, 5, 16, p["pant_dark"])
        c.fill_rect(31, 82, 5, 3, p["cuff_mid"])
        c.fill_rect(30, 85, 7, 3, p["shoe_upper"])
        c.fill_rect(30, 88, 8, 2, p["sole"])
        # Front swinging leg
        c.fill_rect(35, 65, 6, 16 - swing, p["pant_mid"])
        c.fill_rect(35, 81 - swing, 6, 3, p["cuff_hi"])
        c.fill_rect(35, 84 - swing, 8, 3, p["shoe_upper_hi"])
        c.fill_rect(35, 87 - swing, 9, 2, p["shoe"])
        c.px(37, 85 - swing, p["shoe_trim"])

        # Oversized dark jacket sitting lazily
        c.fill_rect(22, 35, 16, 27, p["jkt_dark"])
        c.fill_rect(23, 35, 14, 26, p["jkt_mid"])
        c.fill_rect(32, 36, 5, 22, p["jkt_hi"])
        c.fill_rect(35, 36, 3, 11, p["top_mid"])
        c.fill_rect(25, 33, 8, 3, p["jkt_hi"])
        # Paper cone of peanuts on lap / hand
        for y in range(51, 61):
            w = max(1, 6 - (y - 51) // 2)
            c.fill_rect(41 - w // 2, y, w, 1, p["cone_mid"] if y < 56 else p["cone_sh"])
        c.px(39, 50, p["peanut"])
        c.px(41, 49, p["peanut"])
        c.px(42, 50, p["peanut_sh"])
        if frame == 1:
            # Lifting peanut toward mouth
            c.fill_rect(27, 41, 5, 7, p["jkt_mid"])
            c.fill_rect(31, 38, 7, 4, p["jkt_hi"])
            c.fill_rect(38, 36, 3, 3, p["skin_base"])
            c.px(40, 35, p["peanut"])
        else:
            c.fill_rect(27, 42, 6, 10, p["jkt_mid"])
            c.fill_rect(32, 50, 6, 3, p["jkt_hi"])
            c.fill_rect(38, 51, 3, 3, p["skin_base"])

        _draw_manali_head_hd(c, 22, 16, blink=False)
        c.outline(p["out"])
        return c

    if pose == "stand_chaos":
        # Standing tall & straight-faced ON bench seat (feet at y=90!)
        c.fill_rect(24, 60, 5, 22, p["pant_dark"])
        c.fill_rect(35, 60, 5, 22, p["pant_mid"])
        c.fill_rect(24, 82, 5, 3, p["cuff_mid"])
        c.fill_rect(35, 82, 5, 3, p["cuff_hi"])
        # White-soled sneakers front/3-4
        c.fill_rect(23, 85, 7, 3, p["shoe_upper"])
        c.fill_rect(23, 88, 7, 2, p["shoe"])
        c.fill_rect(34, 85, 7, 3, p["shoe_upper_hi"])
        c.fill_rect(34, 88, 7, 2, p["shoe"])
        c.px(25, 85, p["shoe_trim"])
        c.px(36, 85, p["shoe_trim"])

        # Oversized dark jacket front-facing
        c.fill_rect(21, 33, 22, 28, p["jkt_dark"])
        c.fill_rect(22, 33, 20, 27, p["jkt_mid"])
        c.fill_rect(28, 34, 8, 22, p["top_mid"])
        c.fill_rect(30, 35, 4, 18, p["top_hi"])
        c.fill_rect(24, 30, 16, 4, p["jkt_hi"])  # popped collar
        # Arms
        c.fill_rect(18, 34, 4, 21, p["jkt_dark"])
        c.fill_rect(19, 55, 3, 4, p["skin_base"])
        if frame == 1:
            # One hand raised in deadpan molar-chip warning
            c.fill_rect(42, 34, 5, 8, p["jkt_mid"])
            c.fill_rect(45, 31, 5, 4, p["jkt_hi"])
            c.fill_rect(49, 29, 3, 3, p["skin_base"])
        else:
            c.fill_rect(42, 34, 4, 20, p["jkt_hi"])
            c.fill_rect(42, 54, 3, 4, p["skin_base"])

        # Front-facing dead-eyed stare head
        hx, hy = 23, 12
        c.fill_rect(hx + 6, hy + 16, 6, 5, p["skin_sh"])
        c.ellipse(hx + 9, hy + 10, 7.2, 8.0, p["skin_sh"])
        c.ellipse(hx + 9, hy + 10, 6.4, 7.2, p["skin_base"])
        c.ellipse(hx + 9, hy + 10, 4.5, 5.5, p["skin_mid"])
        # Dead-serious wide stare eyes
        for ex in (hx + 4, hx + 11):
            c.fill_rect(ex, hy + 9, 4, 3, p["eye_w"])
            c.fill_rect(ex + 1, hy + 10, 2, 2, p["eye"])
            c.fill_rect(ex, hy + 8, 4, 1, p["hair_dark"])
        c.fill_rect(hx + 7, hy + 15, 4, 1, p["skin_deep"])
        # Layered dark hair framing face
        c.ellipse(hx + 9, hy + 4.5, 8.8, 5.0, p["hair_dark"])
        c.fill_rect(hx - 1, hy + 4, 4, 22 + (1 if frame == 1 else 0), p["hair_dark"])
        c.fill_rect(hx + 15, hy + 4, 4, 22, p["hair_mid"])
        c.fill_rect(hx + 4, hy + 2, 8, 3, p["hair_hi"])
        c.fill_rect(hx + 2, hy + 5, 14, 3, p["hair_dark"])
        c.outline(p["out"])
        return c

    if pose == "flick_ticket":
        # 3/4 back turned toward stairs, flicking purple bus ticket over shoulder!
        c.fill_rect(25, 60, 5, 22, p["pant_dark"])
        c.fill_rect(33, 60, 5, 22, p["pant_mid"])
        c.fill_rect(25, 82, 5, 3, p["cuff_mid"])
        c.fill_rect(33, 82, 5, 3, p["cuff_hi"])
        c.fill_rect(24, 85, 7, 3, p["shoe_upper"])
        c.fill_rect(24, 88, 7, 2, p["shoe"])
        c.fill_rect(33, 85, 7, 3, p["shoe_upper_hi"])
        c.fill_rect(33, 88, 7, 2, p["shoe"])
        # Jacket seen from behind
        c.fill_rect(22, 33, 18, 28, p["jkt_dark"])
        c.fill_rect(23, 33, 16, 27, p["jkt_mid"])
        c.fill_rect(29, 34, 6, 24, p["jkt_hi"])
        # Left arm flicking purple bus ticket backward-left
        c.fill_rect(15, 35, 8, 5, p["jkt_mid"])
        c.fill_rect(12, 32, 4, 4, p["skin_base"])
        if frame == 0:
            c.fill_rect(8, 29, 5, 4, p["ticket"])
            c.fill_rect(9, 30, 3, 1, p["ticket_hi"])
        else:
            c.fill_rect(5, 37, 5, 3, p["ticket"])
            c.fill_rect(6, 38, 3, 1, p["ticket_hi"])
        # Back of layered hair + slight profile cheek
        hx, hy = 22, 13
        c.ellipse(hx + 9, hy + 8, 8.0, 8.0, p["hair_dark"])
        c.fill_rect(hx + 2, hy + 6, 14, 17, p["hair_dark"])
        c.fill_rect(hx + 4, hy + 4, 10, 16, p["hair_mid"])
        c.fill_rect(hx + 6, hy + 3, 5, 3, p["hair_hi"])
        c.px(hx + 17, hy + 10, p["skin_sh"])
        c.outline(p["out"])
        return c

    # Idle & Walk (facing right)
    bob = 0
    l_dx, l_lift, r_dx, r_lift = -2, 0, 3, 0
    arm_dx = 0
    if pose == "idle":
        bob = 1 if frame in (1, 2) else 0
    elif pose == "walk":
        walk_t = [
            (7, 0, -7, 2, 2),
            (3, 0, -2, 3, 0),
            (-2, 2, 3, 2, -1),
            (-7, 2, 7, 0, 2),
            (-2, 3, 3, 0, 0),
            (3, 2, -2, 2, -1),
        ]
        l_dx, l_lift, r_dx, r_lift, bob = walk_t[frame % 6]
        arm_dx = 2 if frame in (0, 1, 5) else -2

    _draw_person_legs_hd(
        c, 31, 60 + bob, l_dx, l_lift, r_dx, r_lift,
        p["pant_dark"], p["pant_mid"], p["pant_hi"],
        p["shoe_upper"], p["shoe_trim"], p["shoe"],
        cuff_col=p["cuff_mid"], white_sole=True,
    )

    tx, ty = 22, 33 + bob
    c.fill_rect(tx, ty, 17, 28, p["jkt_dark"])
    c.fill_rect(tx + 1, ty, 15, 27, p["jkt_mid"])
    c.fill_rect(tx + 12, ty + 1, 4, 24, p["jkt_hi"])
    c.fill_rect(tx + 13, ty + 2, 3, 12, p["top_mid"])
    c.fill_rect(tx + 14, ty + 3, 2, 9, p["top_hi"])
    c.fill_rect(tx + 4, ty - 2, 9, 3, p["jkt_hi"])
    c.fill_rect(tx, ty + 1, 2, 6, p["jkt_rim"])
    # Hand tucked casually in pocket
    ax = tx + 4 + arm_dx
    c.fill_rect(ax, ty + 6, 5, 13, p["jkt_mid"])
    c.fill_rect(ax + 1, ty + 7, 4, 11, p["jkt_hi"])
    c.fill_rect(ax + 4, ty + 17, 4, 4, p["jkt_dark"])

    _draw_manali_head_hd(c, 22, 13 + bob, blink=(pose == "idle" and frame == 2))
    c.outline(p["out"])
    return c


def _draw_bystander_cell(pose: str, frame: int) -> Canvas:
    p = BYSTANDER_PAL
    c = Canvas(64, 96)
    bob = 0
    l_dx, l_lift, r_dx, r_lift = -2, 0, 3, 0
    if pose == "idle":
        bob = 1 if frame in (1, 3) else 0
    else:
        walk_t = [(6, 0, -6, 2, 2), (2, 2, 2, 0, 0), (-6, 2, 6, 0, 2), (-2, 0, 2, 2, 0)]
        l_dx, l_lift, r_dx, r_lift, bob = walk_t[frame % 4]

    _draw_person_legs_hd(
        c, 31, 60 + bob, l_dx, l_lift, r_dx, r_lift,
        p["pant_sh"], p["pant"], p["pant_hi"],
        p["shoe"], p["jkt_red"], p["sole"],
    )
    tx, ty = 22, 33 + bob
    c.fill_rect(tx, ty, 16, 27, p["jkt_sh"])
    c.fill_rect(tx + 1, ty, 15, 26, p["jkt_red"])
    c.fill_rect(tx + 12, ty + 1, 4, 23, p["jkt_hi"])
    c.fill_rect(tx + 5, ty + 6, 6, 13, p["sleeve"])
    if pose == "idle" and frame in (2, 3):
        c.fill_rect(tx + 11, ty + 8, 9, 4, p["sleeve"])
        c.fill_rect(tx + 19, ty + 8, 3, 3, p["skin_base"])
    hx, hy = 22, 13 + bob
    c.fill_rect(hx + 5, hy + 16, 5, 5, p["skin_sh"])
    c.ellipse(hx + 9, hy + 10, 7, 8, p["skin_base"])
    c.fill_rect(hx + 13, hy + 9, 3, 5, p["skin_hi"])
    c.fill_rect(hx + 12, hy + 10, 2, 2, p["eye"])
    # Backwards cap + hair
    c.fill_rect(hx + 2, hy + 2, 14, 5, p["cap"])
    c.fill_rect(hx - 3, hy + 4, 6, 3, p["cap_hi"])
    c.fill_rect(hx + 11, hy + 6, 5, 3, p["hair"])
    c.outline(p["out"])
    return c


def _draw_crowd_cell(variant: int, frame: int) -> Canvas:
    """Soft multi-tone dark bazaar walkers (64x96, feet at y=90)."""
    c = Canvas(64, 96)
    core = hex_c("#1c1224", 232) if variant == 0 else hex_c("#181529", 228)
    mid = hex_c("#2d1e3b", 190) if variant == 0 else hex_c("#262140", 185)
    soft = hex_c("#472f59", 95) if variant == 0 else hex_c("#3b335c", 95)
    haze = hex_c("#593a6b", 45)

    walk_t = [(8, 0, -8, 2, 2), (4, 0, -2, 3, 0), (-2, 2, 4, 2, -1), (-8, 2, 8, 0, 2), (-2, 3, 4, 0, 0), (4, 2, -2, 2, -1)]
    idx = (frame + (variant * 2)) % 6
    l_dx, l_lift, r_dx, r_lift, bob = walk_t[idx]
    h_off = 0 if variant == 0 else 5

    for fdx, lift in ((l_dx, l_lift), (r_dx, r_lift)):
        fx = 31 + fdx
        fy = 88 - lift
        hy = 58 + bob + h_off
        steps = max(1, fy - hy)
        for s in range(steps + 1):
            lx = int(round(31 + (fx - 31) * (s / steps)))
            c.fill_rect(lx - 3, hy + s, 7, 1, soft)
            c.fill_rect(lx - 2, hy + s, 5, 1, mid)
            c.fill_rect(lx - 1, hy + s, 3, 1, core)
    ty = 33 + bob + h_off
    c.fill_rect(21, ty, 21, 29, soft)
    c.fill_rect(22, ty + 1, 19, 27, mid)
    c.fill_rect(23, ty + 2, 16, 25, core)
    if variant == 0:
        c.fill_rect(17, ty + 12, 6, 11, soft)
        c.fill_rect(18, ty + 13, 5, 9, core)
    else:
        c.fill_rect(22, ty - 2, 17, 6, mid)
    hy = 14 + bob + h_off
    c.ellipse(31.5, hy + 8.5, 8.5, 9.5, soft)
    c.ellipse(31.5, hy + 8.5, 7.2, 8.2, mid)
    c.ellipse(31.5, hy + 8.5, 6.0, 7.0, core)
    c.outline(haze, threshold=60)
    return c


def _draw_stalker_cell(frame: int) -> Canvas:
    """Tall ominous dark silhouette in 64x96 with subtle pale eye glint on frame 1."""
    c = Canvas(64, 96)
    dark = hex_c("#06080f")
    mid = hex_c("#0d121f")
    rim = hex_c("#182236")
    # Tall coat (84px tall, feet anchored at y=90)
    c.fill_rect(24, 62, 5, 27, dark)
    c.fill_rect(34, 62, 5, 27, dark)
    c.fill_rect(23, 87, 6, 3, dark)
    c.fill_rect(34, 87, 6, 3, dark)
    # Tapered long trench coat
    c.fill_rect(21, 27, 21, 38, dark)
    c.fill_rect(19, 34, 25, 34, dark)
    c.fill_rect(18, 48, 27, 21, dark)
    c.fill_rect(22, 29, 18, 37, mid)
    # Faint cold edge rim on left side
    c.fill_rect(19, 34, 1, 33, rim)
    c.fill_rect(21, 28, 1, 6, rim)
    # High collar & faceless head
    c.fill_rect(23, 22, 17, 6, dark)
    c.ellipse(31.5, 14.5, 7.2, 8.5, dark)
    c.px(24, 12, rim)
    c.px(24, 13, rim)
    c.px(25, 9, rim)
    if frame == 1:
        glint_core = hex_c("#cfe3ff", 215)
        glint_soft = hex_c("#4d6a94", 125)
        for ex in (28, 34):
            c.px(ex - 1, 14, glint_soft)
            c.px(ex, 14, glint_core)
            c.px(ex + 1, 14, glint_soft)
    return c


def generate_characters() -> None:
    # 1. aadarsh_sheet.png (512x288, 8x3 of 64x96)
    a_sheet = Canvas(512, 288)
    a_layout = [
        ("idle", 0, 0, 0), ("idle", 1, 1, 0), ("idle", 2, 2, 0), ("idle", 3, 3, 0),
        ("sit", 0, 4, 0), ("sit", 1, 5, 0), ("phone", 0, 6, 0), ("phone", 1, 7, 0),
        ("walk", 0, 0, 1), ("walk", 1, 1, 1), ("walk", 2, 2, 1), ("walk", 3, 3, 1),
        ("walk", 4, 4, 1), ("walk", 5, 5, 1), ("breathe_panic", 0, 6, 1), ("breathe_panic", 1, 7, 1),
        ("interact", 0, 0, 2), ("interact", 1, 1, 2), ("interact", 2, 2, 2), ("interact", 3, 3, 2),
    ]
    for pose, f, cx, cy in a_layout:
        a_sheet.blit(_draw_aadarsh_cell(pose, f), cx * 64, cy * 96)
    a_sheet.save("assets/sprites/characters/aadarsh_sheet.png")

    # 2. manali_sheet.png (512x288, 8x3 of 64x96)
    m_sheet = Canvas(512, 288)
    m_layout = [
        ("idle", 0, 0, 0), ("idle", 1, 1, 0), ("idle", 2, 2, 0), ("idle", 3, 3, 0),
        ("sit_peanut", 0, 4, 0), ("sit_peanut", 1, 5, 0), ("stand_chaos", 0, 6, 0), ("stand_chaos", 1, 7, 0),
        ("walk", 0, 0, 1), ("walk", 1, 1, 1), ("walk", 2, 2, 1), ("walk", 3, 3, 1),
        ("walk", 4, 4, 1), ("walk", 5, 5, 1), ("flick_ticket", 0, 6, 1), ("flick_ticket", 1, 7, 1),
    ]
    for pose, f, cx, cy in m_layout:
        m_sheet.blit(_draw_manali_cell(pose, f), cx * 64, cy * 96)
    m_sheet.save("assets/sprites/characters/manali_sheet.png")

    # 3. bystander_sheet.png (256x192, 4x2 of 64x96)
    b_sheet = Canvas(256, 192)
    for f in range(4):
        b_sheet.blit(_draw_bystander_cell("idle", f), f * 64, 0)
        b_sheet.blit(_draw_bystander_cell("walk", f), f * 64, 96)
    b_sheet.save("assets/sprites/characters/bystander_sheet.png")

    # 4. crowd_silhouettes.png (384x192, 6x2 of 64x96)
    cr_sheet = Canvas(384, 192)
    for f in range(6):
        cr_sheet.blit(_draw_crowd_cell(0, f), f * 64, 0)
        cr_sheet.blit(_draw_crowd_cell(1, f), f * 64, 96)
    cr_sheet.save("assets/sprites/characters/crowd_silhouettes.png")

    # 5. stalker_silhouette.png (128x96, 2x1 of 64x96)
    st_sheet = Canvas(128, 96)
    st_sheet.blit(_draw_stalker_cell(0), 0, 0)
    st_sheet.blit(_draw_stalker_cell(1), 64, 0)
    st_sheet.save("assets/sprites/characters/stalker_silhouette.png")


# ---------------------------------------------------------------------------
# Portraits (96x96 expressive Until Then-inspired busts)
# ---------------------------------------------------------------------------

def _draw_aadarsh_portrait(expr: int) -> Canvas:
    """0: neutral, 1: happy, 2: anxious, 3: thoughtful."""
    p = AADARSH_PAL
    c = Canvas(96, 96)
    amber_rim = hex_c("#ffcf87", 150)

    # Shoulders & open slate-teal hoodie (y=66..95)
    c.ellipse(48, 88, 33, 24, p["hood_dark"])
    c.ellipse(48, 87, 30, 22, p["hood_mid"])
    c.ellipse(27, 81, 9, 10, p["hood_hi"])
    c.ellipse(48, 89, 26, 20, p["hood_mid"])
    # White collared school shirt down front opening
    for y in range(69, 96):
        w = max(4, 15 - (y - 69) // 2)
        c.fill_rect(48 - w // 2, y, w, 1, p["shirt_mid"])
        c.fill_rect(48 - w // 2 + 1, y, max(1, w // 2), 1, p["shirt_hi"])
    # Crisp school shirt collar flaps
    for dy in range(9):
        c.fill_rect(38 + dy // 2, 66 + dy, 6 - dy // 2, 2, p["shirt_hi"])
        c.fill_rect(52, 66 + dy, 6 - dy // 2, 2, p["shirt_mid"])
    # Open hoodie lapels & drawstrings
    c.fill_rect(35, 68, 5, 24, p["hood_hi"])
    c.fill_rect(56, 68, 5, 24, p["hood_dark"])
    c.fill_rect(41, 76, 1, 14, p["shirt_sh"])
    c.fill_rect(54, 76, 1, 14, p["shirt_sh"])
    # Backpack straps over both shoulders
    c.fill_rect(26, 68, 6, 26, p["strap_dark"])
    c.fill_rect(27, 69, 4, 24, p["strap_mid"])
    c.fill_rect(26, 84, 6, 3, p["buckle"])
    c.fill_rect(64, 68, 6, 26, p["strap_dark"])
    c.fill_rect(65, 69, 4, 24, p["strap_mid"])
    c.fill_rect(64, 84, 6, 3, p["buckle"])
    # Hood collar folds behind neck
    c.fill_rect(30, 64, 9, 9, p["hood_dark"])
    c.fill_rect(57, 64, 9, 9, p["hood_dark"])
    c.fill_rect(31, 65, 7, 6, p["hood_hi"])

    # Neck
    c.fill_rect(41, 56, 14, 15, p["skin_sh"])
    c.fill_rect(42, 56, 11, 12, p["skin_base"])
    c.fill_rect(41, 57, 14, 4, p["skin_deep"])

    # Head / Face oval with smooth warm shading
    c.ellipse(48, 39, 19.5, 22.5, p["skin_sh"])
    c.ellipse(47.5, 38.5, 18.0, 21.0, p["skin_base"])
    c.ellipse(42.0, 37.5, 10.5, 14.5, p["skin_mid"])
    c.ellipse(38.0, 37.0, 5.5, 9.5, p["skin_hi"])
    # Subtle warm dusk rim on left cheekbone
    for yy in range(28, 50):
        c.px(30, yy, amber_rim)
    # Ears
    c.ellipse(27.5, 42, 3.2, 5.5, p["skin_sh"])
    c.ellipse(68.5, 42, 3.2, 5.5, p["skin_sh"])
    c.fill_rect(26, 40, 2, 4, p["skin_base"])

    # Nose
    c.fill_rect(47, 40, 2, 6, p["skin_sh"])
    c.px(48, 45, p["skin_hi"])
    c.px(46, 45, p["skin_sh"])

    # Eyes (expr 0 neutral, 1 happy, 2 anxious, 3 thoughtful)
    for ex in (35, 53):
        if expr == 1:
            # Happy curved smiling eyes
            c.fill_rect(ex, 37, 8, 2, p["eye"])
            c.fill_rect(ex + 1, 35, 6, 2, p["eye"])
            c.px(ex, 39, p["eye"])
            c.px(ex + 7, 39, p["eye"])
        elif expr == 2:
            # Anxious wide eyes, smaller shrunk pupil
            c.fill_rect(ex, 35, 8, 6, p["eye_w"])
            c.fill_rect(ex + 3, 36, 3, 4, p["eye_iris"])
            c.fill_rect(ex + 3, 37, 2, 2, p["eye"])
            c.px(ex + 2, 36, p["eye_w"])
            c.fill_rect(ex, 34, 8, 1, p["eye"])
        elif expr == 3:
            # Thoughtful glancing sideways/up
            c.fill_rect(ex, 36, 8, 4, p["eye_w"])
            c.fill_rect(ex + 4, 36, 4, 4, p["eye_iris"])
            c.fill_rect(ex + 5, 37, 2, 2, p["eye"])
            c.px(ex + 5, 36, p["eye_w"])
            c.fill_rect(ex, 35, 8, 1, p["eye"])
        else:
            # Neutral calm warm eyes
            c.fill_rect(ex, 36, 8, 4, p["eye_w"])
            c.fill_rect(ex + 2, 36, 4, 4, p["eye_iris"])
            c.fill_rect(ex + 3, 37, 2, 2, p["eye"])
            c.px(ex + 2, 36, p["eye_w"])
            c.fill_rect(ex, 35, 8, 1, p["eye"])

    # Eyebrows
    if expr == 0:
        c.fill_rect(35, 31, 8, 2, p["hair_dark"])
        c.fill_rect(53, 31, 8, 2, p["hair_dark"])
    elif expr == 1:
        c.fill_rect(35, 29, 8, 2, p["hair_dark"])
        c.fill_rect(53, 29, 8, 2, p["hair_dark"])
    elif expr == 2:
        c.line(34, 33, 42, 30, p["hair_dark"])
        c.line(34, 34, 42, 31, p["hair_dark"])
        c.line(54, 30, 62, 33, p["hair_dark"])
        c.line(54, 31, 62, 34, p["hair_dark"])
        c.fill_rect(63, 32, 3, 6, hex_c("#9fd8f2"))
        c.px(64, 33, hex_c("#ffffff"))
    elif expr == 3:
        c.fill_rect(35, 31, 8, 2, p["hair_dark"])
        c.line(53, 30, 61, 28, p["hair_dark"])
        c.line(53, 31, 61, 29, p["hair_dark"])

    # Mouth
    if expr == 0:
        c.fill_rect(43, 51, 10, 2, p["skin_sh"])
        c.px(53, 50, p["skin_sh"])
    elif expr == 1:
        c.fill_rect(42, 50, 12, 3, p["eye"])
        c.fill_rect(43, 50, 10, 2, p["eye_w"])
        c.px(41, 49, p["skin_sh"])
        c.px(54, 49, p["skin_sh"])
    elif expr == 2:
        c.fill_rect(43, 51, 10, 3, p["eye"])
        c.fill_rect(45, 52, 6, 1, p["skin_sh"])
    elif expr == 3:
        c.fill_rect(44, 51, 8, 2, p["skin_sh"])

    # Tousled dark hair crown + layered forehead locks
    c.ellipse(48, 21, 21.5, 13.0, p["hair_dark"])
    c.ellipse(44, 19, 14.5, 8.0, p["hair_mid"])
    c.ellipse(38, 17, 6.0, 3.5, p["hair_hi"])
    c.fill_rect(26, 22, 6, 17, p["hair_dark"])
    c.fill_rect(64, 22, 6, 17, p["hair_dark"])
    for fx, fw, fh in ((30, 5, 9), (36, 5, 11), (43, 5, 8), (49, 5, 10), (56, 5, 11), (61, 4, 8)):
        c.fill_rect(fx, 24, fw, fh, p["hair_dark"])
        c.fill_rect(fx + 1, 25, fw - 2, fh // 2, p["hair_mid"])
    c.fill_rect(28, 14, 10, 2, p["hair_rim"])

    c.outline(p["out"])
    return c


def _draw_manali_portrait(expr: int) -> Canvas:
    """0: deadpan, 1: soft, 2: chaos, 3: guarded."""
    p = MANALI_PAL
    c = Canvas(96, 96)

    # Oversized dark jacket shoulders + burgundy top (y=66..95)
    c.ellipse(48, 88, 33, 24, p["jkt_dark"])
    c.ellipse(48, 87, 30, 22, p["jkt_mid"])
    c.ellipse(29, 80, 9, 10, p["jkt_hi"])
    for y in range(70, 96):
        w = max(4, 15 - (y - 70) // 2)
        c.fill_rect(48 - w // 2, y, w, 1, p["top_mid"])
    c.fill_rect(45, 72, 6, 12, p["top_hi"])
    # Popped jacket collar (taller when guarded)
    ch = 12 if expr == 3 else 9
    c.fill_rect(31, 69 - ch, 9, ch + 6, p["jkt_dark"])
    c.fill_rect(56, 69 - ch, 9, ch + 6, p["jkt_dark"])
    c.fill_rect(32, 70 - ch, 7, ch + 4, p["jkt_hi"])

    # Neck
    c.fill_rect(42, 56, 12, 15, p["skin_sh"])
    c.fill_rect(43, 56, 10, 12, p["skin_base"])
    c.fill_rect(42, 57, 12, 4, p["skin_deep"])

    # Back shoulder-length hair drape
    c.fill_rect(26, 36, 12, 36, p["hair_dark"])
    c.fill_rect(58, 36, 12, 36, p["hair_dark"])

    # Face (slimmer chin, smooth multi-tone shading)
    c.ellipse(48, 39, 18.0, 21.8, p["skin_sh"])
    c.ellipse(48, 38.5, 16.5, 20.5, p["skin_base"])
    c.ellipse(42.5, 37.5, 9.5, 13.5, p["skin_mid"])
    c.ellipse(38.5, 37.0, 4.5, 8.5, p["skin_hi"])
    if expr == 3:
        # Guarded soft oblique shadow across right side of face inside oval
        for yy in range(20, 58):
            x_edge = 50.0 + (yy - 34) * 0.14
            for xx in range(45, 66):
                nx = (xx - 48.0) / 16.6
                ny = (yy - 38.5) / 20.6
                if nx * nx + ny * ny <= 1.0 and xx >= x_edge - 2.0:
                    a = 28 if xx < x_edge else 58
                    c.px(xx, yy, hex_c("#1a1428", a))

    # Nose
    c.fill_rect(47, 42, 2, 4, p["skin_sh"])
    c.px(46, 45, p["skin_sh"])

    # Eyes
    for ex in (35, 53):
        if expr == 0:
            # Deadpan half-lidded eyes
            c.fill_rect(ex, 37, 8, 3, p["eye_w"])
            c.fill_rect(ex + 2, 37, 4, 3, p["eye"])
            c.fill_rect(ex, 36, 8, 1, p["eye"])
        elif expr == 1:
            # Soft gently opened eyes + warm catchlight
            c.fill_rect(ex, 36, 8, 4, p["eye_w"])
            c.fill_rect(ex + 2, 36, 4, 4, p["eye_iris"])
            c.fill_rect(ex + 3, 37, 2, 2, p["eye"])
            c.px(ex + 2, 36, p["eye_w"])
            c.px(ex + 5, 39, hex_c("#ffcf87"))
        elif expr == 2:
            # CHAOS: dead-serious wide intense stare!
            c.fill_rect(ex, 34, 8, 6, p["eye_w"])
            c.fill_rect(ex + 2, 35, 4, 4, p["eye"])
            c.px(ex + 3, 36, p["eye_w"])
            c.fill_rect(ex, 33, 8, 1, p["eye"])
        elif expr == 3:
            # Guarded glancing away right
            c.fill_rect(ex, 37, 8, 3, p["eye_w"])
            c.fill_rect(ex + 4, 37, 4, 3, p["eye"])
            c.fill_rect(ex, 36, 8, 1, p["eye"])

    # Eyebrows
    if expr in (0, 1):
        c.fill_rect(35, 31, 8, 2, p["hair_dark"])
        c.fill_rect(53, 31, 8, 2, p["hair_dark"])
    elif expr == 2:
        c.fill_rect(34, 30, 9, 2, p["hair_dark"])
        c.fill_rect(53, 30, 9, 2, p["hair_dark"])
    elif expr == 3:
        c.line(35, 33, 43, 31, p["hair_dark"])
        c.line(53, 31, 61, 33, p["hair_dark"])

    # Mouth
    if expr == 0:
        c.fill_rect(43, 51, 10, 1, p["skin_sh"])
    elif expr == 1:
        c.fill_rect(43, 51, 9, 1, p["skin_sh"])
        c.px(53, 50, p["skin_sh"])
    elif expr == 2:
        c.fill_rect(43, 51, 10, 2, p["eye"])
    elif expr == 3:
        c.fill_rect(44, 51, 8, 1, p["skin_sh"])

    # Sleek layered dark hair + bangs + cheek lock
    c.ellipse(48, 21, 21.0, 12.8, p["hair_dark"])
    c.ellipse(44, 19, 13.5, 7.5, p["hair_mid"])
    c.ellipse(38, 17, 6.0, 3.0, p["hair_hi"])
    c.fill_rect(26, 22, 7, 40, p["hair_dark"])
    c.fill_rect(63, 22, 7, 40, p["hair_dark"])
    c.fill_rect(28, 26, 3, 28, p["hair_mid"])
    c.fill_rect(65, 26, 3, 28, p["hair_mid"])
    for fx, fw, fh in ((31, 6, 11), (37, 6, 9), (43, 6, 10), (49, 6, 8), (55, 6, 11), (60, 5, 12)):
        c.fill_rect(fx, 24, fw, fh, p["hair_dark"])
        c.fill_rect(fx + 1, 26, fw - 2, fh // 2, p["hair_mid"])
    c.fill_rect(31, 35, 3, 14, p["hair_dark"])
    c.fill_rect(28, 14, 9, 2, p["hair_rim"])

    c.outline(p["out"])
    return c


def _draw_bystander_portrait() -> Canvas:
    p = BYSTANDER_PAL
    c = Canvas(96, 96)
    c.ellipse(48, 88, 32, 23, p["jkt_sh"])
    c.ellipse(48, 87, 29, 20, p["jkt_red"])
    c.ellipse(30, 82, 8, 9, p["sleeve"])
    c.ellipse(66, 82, 8, 9, p["sleeve"])
    c.fill_rect(42, 58, 12, 14, p["skin_sh"])
    c.ellipse(48, 39, 18, 21, p["skin_sh"])
    c.ellipse(47.5, 38.5, 16.5, 19.5, p["skin_base"])
    c.ellipse(42, 37, 8, 12, p["skin_hi"])
    # Backwards cap + messy side fringe + cocky smirk
    c.ellipse(48, 21, 19.5, 9.5, p["cap"])
    c.fill_rect(27, 19, 15, 6, p["cap_hi"])
    c.fill_rect(31, 25, 32, 6, p["hair"])
    for ex in (36, 53):
        c.fill_rect(ex, 37, 7, 3, p["eye"])
        c.fill_rect(ex, 33, 7, 2, p["hair"])
    c.fill_rect(42, 51, 11, 2, p["eye"])
    c.px(53, 49, p["eye"])
    c.outline(p["out"])
    return c


def generate_portraits() -> None:
    a_port = Canvas(384, 96)
    for i in range(4):
        a_port.blit(_draw_aadarsh_portrait(i), i * 96, 0)
    a_port.save("assets/sprites/portraits/aadarsh_portraits.png")

    m_port = Canvas(384, 96)
    for i in range(4):
        m_port.blit(_draw_manali_portrait(i), i * 96, 0)
    m_port.save("assets/sprites/portraits/manali_portraits.png")

    b_port = _draw_bystander_portrait()
    b_port.save("assets/sprites/portraits/bystander_portraits.png")


# ---------------------------------------------------------------------------
# VFX & UI Assets
# ---------------------------------------------------------------------------

def generate_vfx_and_ui() -> None:
    # 1. radial_light.png (128x128 smooth white radial gradient alpha falloff)
    rl = Canvas(128, 128)
    cx = cy = 63.5
    max_r = 62.0
    for y in range(128):
        for x in range(128):
            d = math.hypot(x - cx, y - cy) / max_r
            if d < 1.0:
                # Smoothstep * inverse falloff for cozy natural PointLight2D pool
                s = 1.0 - d
                a = int(round(255.0 * (s * s * (3.0 - 2.0 * s)) * (0.45 + 0.55 * s)))
                rl.set_raw(x, y, (255, 255, 255, int(clamp(a, 0, 255))))
            else:
                rl.set_raw(x, y, (255, 255, 255, 0))
    rl.save("assets/sprites/vfx/radial_light.png")

    # 2. prompt_e.png (24x24 crisp [E] pixel badge)
    pe = Canvas(24, 24)
    ink = hex_c("#1a1426")
    rim_top = hex_c("#fff5db")
    face = hex_c("#f2d59b")
    bevel = hex_c("#b8864b")
    pe.fill_rect(3, 3, 18, 18, bevel)
    pe.fill_rect(3, 3, 18, 15, face)
    pe.fill_rect(4, 3, 16, 2, rim_top)
    pe.fill_rect(3, 4, 2, 13, rim_top)
    draw_text_5x7(pe, "E", 7, 4, ink, scale=2)
    pe.outline(ink)
    pe.save("assets/sprites/ui/prompt_e.png")

    # 3. glint_sparkle.png (48x16, 3 frames of 16x16)
    gl = Canvas(48, 16)
    gold_glow = hex_c("#ffcf66", 120)
    gold_mid = hex_c("#ffe48c")
    white = hex_c("#fffdf2")
    # Frame 0: gentle small sparkle
    gl.px(7, 7, white)
    gl.px(8, 7, white)
    gl.px(7, 8, white)
    gl.px(8, 8, white)
    for dx, dy in ((-2, 0), (3, 0), (0, -2), (0, 3)):
        gl.px(7 + dx, 7 + dy, gold_mid)
    # Frame 1: bright diamond star burst
    cx1, cy1 = 23, 8
    gl.radial_glow(cx1, cy1, 6.0, gold_glow, power=1.8)
    gl.line(cx1 - 5, cy1, cx1 + 5, cy1, gold_mid)
    gl.line(cx1, cy1 - 5, cx1, cy1 + 5, gold_mid)
    gl.line(cx1 - 3, cy1, cx1 + 3, cy1, white)
    gl.line(cx1, cy1 - 3, cx1, cy1 + 3, white)
    gl.fill_rect(cx1 - 1, cy1 - 1, 3, 3, white)
    # Frame 2: diagonal twinkle + fading motes
    cx2, cy2 = 39, 8
    gl.px(cx2, cy2, white)
    for d in (-2, -1, 1, 2):
        col = white if abs(d) == 1 else gold_mid
        gl.px(cx2 + d, cy2 + d, col)
        gl.px(cx2 + d, cy2 - d, col)
    gl.px(cx2 - 3, cy2 - 4, gold_glow)
    gl.px(cx2 + 4, cy2 + 3, gold_glow)
    gl.save("assets/sprites/ui/glint_sparkle.png")

    # 4. bus_ticket_icon.png (32x32 faded purple bus stub with "Don't spam" ink hint)
    bt = Canvas(32, 32)
    bt_bg = hex_c("#b598cf")
    bt_hi = hex_c("#d4bce8")
    bt_sh = hex_c("#83689c")
    bt_ink = hex_c("#2b1e3d")
    bt_out = hex_c("#1a1226")
    for y in range(8, 25):
        shift = (y - 8) // 4
        x0 = 4 + shift
        x1 = 24 + shift
        for x in range(x0, x1):
            col = bt_hi if y < 12 else (bt_sh if y > 20 else bt_bg)
            if (x == x0 or x == x1 - 1) and (y % 2 == 0):
                continue
            bt.px(x, y, col)
    bt.fill_rect(8, 12, 15, 2, bt_sh)
    bt.fill_rect(8, 13, 15, 1, bt_hi)
    bt.line(9, 16, 20, 16, bt_ink)
    bt.px(11, 15, bt_ink)
    bt.px(16, 15, bt_ink)
    bt.line(10, 19, 19, 19, bt_ink)
    bt.px(13, 20, bt_ink)
    bt.px(18, 20, bt_ink)
    bt.outline(bt_out)
    bt.save("assets/sprites/ui/bus_ticket_icon.png")

    # 5. peanut_icon.png (32x32 roasted peanut cone icon)
    pn = Canvas(32, 32)
    p_out = hex_c("#1d1421")
    cone_hi = hex_c("#deb987")
    cone_mid = hex_c("#ba8e5b")
    cone_sh = hex_c("#87613a")
    nut_hi = hex_c("#f2cd83")
    nut_mid = hex_c("#d4a155")
    nut_sh = hex_c("#966530")
    for y in range(12, 28):
        t = (y - 12) / 15.0
        half_w = int(round(8 * (1.0 - t) + 1))
        cx = int(round(17 - t * 4))
        for x in range(cx - half_w, cx + half_w + 1):
            col = cone_hi if x < cx else (cone_sh if x > cx + 2 else cone_mid)
            pn.px(x, y, col)
    pn.fill_rect(12, 16, 7, 1, cone_sh)
    pn.fill_rect(11, 20, 5, 1, cone_sh)
    for nx, ny in ((13, 10), (18, 10), (22, 11), (16, 8), (11, 11), (15, 12), (20, 12)):
        pn.ellipse(nx, ny, 2.8, 2.2, nut_sh)
        pn.ellipse(nx, ny - 0.4, 2.2, 1.7, nut_mid)
        pn.px(nx - 1, ny - 1, nut_hi)
    pn.outline(p_out)
    pn.save("assets/sprites/ui/peanut_icon.png")

    # 6. flyer_closeup.png (240x168 missing-person poster insert)
    fl = Canvas(240, 168)
    rng = random.Random(942)
    paper = hex_c("#dfd3ba")
    paper_hi = hex_c("#ece3cf")
    paper_stain = hex_c("#b8a586")
    paper_wet = hex_c("#948268")
    rust_dark = hex_c("#472014")
    rust_mid = hex_c("#7d3b22")
    rust_stain = hex_c("#9c5838", 110)
    red_ink = hex_c("#8f2424")
    ink_dark = hex_c("#1a171c")
    ink_faint = hex_c("#4d464a")

    # Build warped torn paper sheet (margins ~20..220 x 10..158)
    for y in range(10, 159):
        # Jagged torn edges & bottom-right corner tear
        left_x = 22 + int(round(math.sin(y * 0.14) * 1.5)) + (1 if (y % 9 == 0) else 0)
        right_x = 218 + int(round(math.cos(y * 0.12) * 1.5))
        if y > 130:
            right_x -= (y - 130) // 2  # missing torn corner!
        if y > 144:
            # Torn pull-tabs strip at bottom
            for tx in range(left_x + 4, right_x - 4):
                if (tx - left_x) % 24 in (0, 1):
                    continue
                if (tx // 24) in (3, 6):  # missing ripped tabs!
                    continue
                fl.px(tx, y, paper_stain if y > 154 else paper)
            continue
        for x in range(left_x, right_x):
            n = rng.random()
            col = paper_hi if n < 0.12 else (paper_stain if n > 0.88 else paper)
            fl.px(x, y, col)

    # Rain water-stain rings & damp grime
    for rx, ry, rr in ((44, 126, 20), (195, 34, 17), (166, 118, 26)):
        for y in range(ry - rr, ry + rr + 1):
            for x in range(rx - rr, rx + rr + 1):
                if fl.get(x, y)[3] == 0:
                    continue
                d = math.hypot(x - rx, y - ry)
                if rr - 2 <= d <= rr:
                    fl.px(x, y, hex_c("#8a775d", 105))
                elif d < rr - 2:
                    fl.px(x, y, hex_c("#a69578", 45))

    # Crisp dark outer paper edge
    fl.outline(hex_c("#121016"))

    # Top header band & bold "MISSING"
    fl.fill_rect(34, 22, 172, 22, red_ink)
    fl.rect_border(34, 22, 172, 22, ink_dark)
    draw_text_5x7(fl, "MISSING", 74, 26, paper_hi, scale=2, spacing=2)

    # Grainy monochrome silhouette photo frame (left-center)
    px0, py0, pw, ph = 38, 52, 68, 76
    fl.fill_rect(px0 - 1, py0 - 1, pw + 2, ph + 2, ink_dark)
    for y in range(py0, py0 + ph):
        for x in range(px0, px0 + pw):
            v = int(145 + rng.randint(-28, 22) - (y - py0) * 0.45)
            fl.px(x, y, (v, v - 3, v - 8, 255))
    # Shadowy person silhouette strictly clipped inside photo frame
    for y in range(py0, py0 + ph):
        for x in range(px0, px0 + pw):
            in_head = ((x - (px0 + 34)) / 13.0) ** 2 + ((y - (py0 + 27)) / 15.0) ** 2 <= 1.0
            in_body = ((x - (px0 + 34)) / 24.0) ** 2 + ((y - (py0 + 66)) / 26.0) ** 2 <= 1.0
            if in_head or in_body:
                fl.px(x, y, hex_c("#222026"))
    # Slight photo wear lines
    fl.line(px0 + 4, py0 + 18, px0 + pw - 6, py0 + 22, hex_c("#cfc5b0", 120))

    # Text block on right
    fl.fill_rect(116, 56, 86, 2, ink_dark)
    draw_text_3x5(fl, "NAME: --------", 116, 63, ink_dark, scale=1, spacing=1)
    # Smudged ink blot obscuring name
    fl.ellipse(158, 65, 16, 4, hex_c("#2e292b", 210))
    draw_text_3x5(fl, "AGE: 19", 116, 76, ink_dark, scale=1, spacing=1)
    draw_text_3x5(fl, "HEIGHT: 5'7\"", 116, 87, ink_faint, scale=1, spacing=1)

    # Highlighted crucial clue line
    fl.fill_rect(114, 99, 92, 24, hex_c("#ccb997"))
    fl.rect_border(114, 99, 92, 24, ink_faint)
    draw_text_3x5(fl, "LAST SEEN NEAR", 119, 103, red_ink, scale=1, spacing=1)
    draw_text_3x5(fl, "UNDERPASS - 11:30 PM", 118, 113, ink_dark, scale=1, spacing=1)

    draw_text_3x5(fl, "IF SEEN DO NOT APPROACH", 42, 134, ink_faint, scale=1, spacing=1)

    # Smudged dark thumbprints on photo corner & right margin
    for tx, ty, rx, ry, ang in ((96, 114, 11, 15, 0.4), (192, 128, 12, 16, -0.35)):
        ca, sa = math.cos(ang), math.sin(ang)
        for y in range(ty - ry - 2, ty + ry + 3):
            for x in range(tx - rx - 2, tx + rx + 3):
                if fl.get(x, y)[3] == 0:
                    continue
                ux = (x - tx) * ca - (y - ty) * sa
                uy = (x - tx) * sa + (y - ty) * ca
                d = math.hypot(ux / rx, uy / ry)
                if d < 1.0:
                    ridge = 0.55 + 0.45 * math.sin((ux * 0.9) + (uy * ux * 0.04))
                    fade = int((1.0 - d) * (70 + 75 * ridge))
                    fl.px(x, y, (30, 26, 28, fade))

    # Two thick rusted corner staples + rust bleed!
    for sx, sy in ((32, 16), (202, 17)):
        fl.radial_glow(sx + 4, sy + 2, 10.0, rust_stain, power=1.6)
        fl.fill_rect(sx, sy, 10, 3, rust_dark)
        fl.fill_rect(sx + 1, sy + 1, 8, 1, rust_mid)
        fl.px(sx, sy + 3, rust_dark)
        fl.px(sx + 9, sy + 3, rust_dark)

    fl.save("assets/sprites/ui/flyer_closeup.png")


# ---------------------------------------------------------------------------
# Backgrounds (480x270) & Seamless Ground Tiles (64x48)
# ---------------------------------------------------------------------------

def _periodic_wave(x: int, w: int, coeffs: tuple[tuple[int, float, float], ...]) -> float:
    """Periodic sum of sines so x=0 and x=w match seamlessly."""
    t = 2.0 * math.pi * (x % w) / w
    return sum(amp * math.sin(freq * t + phase) for freq, amp, phase in coeffs)


def generate_backgrounds() -> None:
    # 1. dusk_sky.png (480x270)
    sky = Canvas(480, 270)
    stops = [
        (0.00, hex_c("#241b36")),
        (0.22, hex_c("#472c4d")),
        (0.45, hex_c("#8c4658")),
        (0.66, hex_c("#cc6d52")),
        (0.84, hex_c("#f0a65d")),
        (1.00, hex_c("#fad082")),
    ]
    for y in range(270):
        t = y / 269.0
        # Find gradient band
        c1, c2, lt = stops[0][1], stops[-1][1], 0.0
        for idx in range(len(stops) - 1):
            t0, col0 = stops[idx]
            t1, col1 = stops[idx + 1]
            if t0 <= t <= t1:
                c1, c2 = col0, col1
                lt = (t - t0) / max(1e-6, t1 - t0)
                break
        for x in range(480):
            # Ordered 4x4 Bayer dithering between sky bands
            d = (lt * 8.0) - int(lt * 8.0)
            q = (int(lt * 8.0) + (1 if d > bayer(x, y) else 0)) / 8.0
            sky.set_raw(x, y, lerp_c(c1, c2, q))

    # Warm sun haze bloom near horizon (seamless around center-right)
    sky.radial_glow(320, 205, 115, hex_c("#ffeaad", 90), power=1.9)
    sky.radial_glow(320, 205, 58, hex_c("#fff5cc", 110), power=1.7)

    # Soft layered cumulus pixel clouds (wrapping seamlessly at x=0/480!)
    cloud_top = hex_c("#59375a", 185)
    cloud_mid = hex_c("#9c5360", 195)
    cloud_lit = hex_c("#f7be7c", 215)
    cloud_puffs = [
        (38, 64, 48, 22), (76, 52, 34, 28), (112, 62, 38, 20), (144, 68, 28, 15),
        (206, 90, 56, 22), (254, 76, 42, 30), (296, 86, 44, 21), (332, 94, 30, 14),
        (392, 60, 50, 22), (434, 54, 36, 24), (468, 66, 34, 17),
        (138, 126, 48, 16), (176, 118, 32, 20),
        (344, 134, 52, 16), (384, 126, 34, 20),
    ]
    for y in range(20, 165):
        for x in range(480):
            density = 0.0
            lit_weight = 0.0
            for pcx, pcy, prx, pry in cloud_puffs:
                dx = abs(x - pcx)
                if dx > 240:
                    dx = 480 - dx
                dy = y - pcy
                if dy > 0:
                    dy *= 2.3
                d = math.hypot(dx / prx, dy / pry)
                if d < 1.0:
                    w = (1.0 - d) ** 1.3
                    density += w
                    lit_weight += w * ((y - pcy) / pry)
            if density > 0.22 + 0.34 * bayer(x, y):
                avg_dy = lit_weight / max(1e-5, density)
                if avg_dy > 0.10:
                    sky.px(x, y, cloud_lit)
                elif avg_dy > -0.22:
                    sky.px(x, y, cloud_mid)
                else:
                    sky.px(x, y, cloud_top)
    sky.save("assets/backgrounds/dusk_sky.png")

    # 2. dusk_skyline.png (480x270, transparent sky above rooftops)
    dsl = Canvas(480, 270)
    far_sil = hex_c("#3d253d")
    mid_sil = hex_c("#2b1b30")
    near_sil = hex_c("#1e1324")
    haze_tint = hex_c("#8c4c57", 75)
    win_warm = hex_c("#ffd273")
    win_dim = hex_c("#d98b52")

    # Far skyline blocks (tiling cleanly across 480px)
    far_blocks = [
        (0, 148, 42), (38, 134, 48), (82, 152, 44), (122, 128, 56),
        (174, 145, 50), (220, 124, 52), (268, 142, 46), (310, 130, 58),
        (364, 148, 52), (412, 132, 46), (454, 148, 30),
    ]
    for bx, by, bw in far_blocks:
        dsl.fill_rect(bx, by, bw, 270 - by, far_sil)
        # Rooftop tank / antenna details
        if bw > 48:
            dsl.fill_rect(bx + 10, by - 10, 12, 10, far_sil)
            dsl.line(bx + bw - 10, by, bx + bw - 10, by - 14, far_sil)
            dsl.line(bx + bw - 14, by - 9, bx + bw - 6, by - 9, far_sil)
        # Warm lit distant apartment windows
        for wy in range(by + 8, 225, 11):
            for wx in range(bx + 6, bx + bw - 6, 9):
                if ((wx * 13 + wy * 7) % 11) < 3:
                    dsl.fill_rect(wx, wy, 3, 4, win_warm if ((wx + wy) % 2 == 0) else win_dim)

    # Midground sloped market tin roofs & poles
    mid_blocks = [
        (0, 172, 64), (60, 162, 54), (110, 178, 62), (168, 165, 58),
        (222, 175, 66), (284, 158, 56), (336, 172, 64), (396, 164, 54),
        (446, 172, 34),
    ]
    for bx, by, bw in mid_blocks:
        dsl.fill_rect(bx, by, bw, 270 - by, mid_sil)
        # Sloped roof ridge
        dsl.fill_rect(bx - 2, by - 4, bw + 4, 4, near_sil)
        for wx in range(bx + 8, bx + bw - 8, 12):
            if ((wx * 5 + by) % 7) < 2:
                dsl.fill_rect(wx, by + 10, 4, 5, win_dim)

    # Atmospheric warm mist band near bottom horizon
    for y in range(195, 270):
        t = (y - 195) / 74.0
        for x in range(480):
            if dsl.get(x, y)[3] > 0 and t > bayer(x, y) * 0.6:
                dsl.px(x, y, haze_tint)
    dsl.save("assets/backgrounds/dusk_skyline.png")

    # 3. overpass_view.png (480x270, blurred lower bazaar lights seen from overpass)
    ov = Canvas(480, 270)
    ov_far = hex_c("#2e1e36", 230)
    ov_mid = hex_c("#23172b", 245)
    ov_ledge = hex_c("#181020")
    # Distant lower street rooftops & alley massing below y=132
    for x in range(480):
        h_wave = int(round(_periodic_wave(x, 480, ((3, 8.0, 0.4), (7, 5.0, 1.9), (12, 2.5, 0.8)))))
        top_y = 136 + h_wave
        ov.fill_rect(x, top_y, 1, 270 - top_y, ov_far)
        mid_y = 168 + h_wave // 2
        ov.fill_rect(x, mid_y, 1, 270 - mid_y, ov_mid)

    # Blurred lower bazaar bokeh lights & market stall glows!
    bokeh_spots = [
        (36, 184, 18, "#ffbf5e"), (78, 198, 22, "#f08543"), (126, 176, 15, "#ffe08c"),
        (170, 206, 24, "#ffaf4d"), (214, 188, 17, "#91d4d9"), (260, 196, 22, "#ffbd59"),
        (308, 180, 18, "#f58847"), (352, 204, 24, "#ffd578"), (402, 186, 19, "#89cbd4"),
        (448, 196, 20, "#ffba57"),
    ]
    for lx, ly, rad, col_hex in bokeh_spots:
        ov.radial_glow(lx, ly, rad, hex_c(col_hex, 130), power=1.4)
        ov.radial_glow(lx, ly, rad * 0.4, hex_c("#fff3c9", 160), power=1.2)
    # Soft dithered warm street smear below
    for y in range(215, 252):
        for x in range(480):
            if ((x + y * 3) % 7 == 0) and bayer(x, y) < 0.5:
                ov.px(x, y, hex_c("#ffb559", 55))
    # Subtle lower overpass concrete ledge base
    ov.fill_rect(0, 250, 480, 20, ov_ledge)
    ov.fill_rect(0, 250, 480, 2, hex_c("#3a2845"))
    ov.save("assets/backgrounds/overpass_view.png")

    # 4. night_sky.png (480x270 cold slate-blue 9:42 PM sky)
    nsky = Canvas(480, 270)
    n_stops = [
        (0.00, hex_c("#090e18")),
        (0.35, hex_c("#111a2b")),
        (0.70, hex_c("#1a273d")),
        (1.00, hex_c("#23344f")),
    ]
    for y in range(270):
        t = y / 269.0
        c1, c2, lt = n_stops[0][1], n_stops[-1][1], 0.0
        for idx in range(len(n_stops) - 1):
            t0, col0 = n_stops[idx]
            t1, col1 = n_stops[idx + 1]
            if t0 <= t <= t1:
                c1, c2 = col0, col1
                lt = (t - t0) / max(1e-6, t1 - t0)
                break
        for x in range(480):
            d = (lt * 8.0) - int(lt * 8.0)
            q = (int(lt * 8.0) + (1 if d > bayer(x, y) else 0)) / 8.0
            nsky.set_raw(x, y, lerp_c(c1, c2, q))

    # Faint stars & broken wispy cold slate clouds (wrapping seamlessly at x=0/480)
    rng = random.Random(2142)
    for _ in range(38):
        sx = rng.randint(2, 477)
        sy = rng.randint(4, 110)
        nsky.px(sx, sy, hex_c("#9ab4d6", rng.randint(90, 175)))
    night_puffs = [
        (75, 76, 68, 9), (125, 73, 44, 10),
        (290, 96, 84, 10), (350, 92, 48, 11),
        (450, 66, 56, 8),
    ]
    for y in range(45, 130):
        for x in range(480):
            best = 0.0
            for pcx, pcy, prx, pry in night_puffs:
                dx = abs(x - pcx)
                if dx > 240:
                    dx = 480 - dx
                d = math.hypot(dx / prx, (y - pcy) / pry)
                if d < 1.0:
                    best = max(best, 1.0 - d)
            if best > 0.28 + 0.36 * bayer(x, y):
                nsky.px(x, y, hex_c("#1e2e45", 125))
    nsky.save("assets/backgrounds/night_sky.png")

    # 5. night_skyline.png (480x270 unlit neighborhood roofs & dark silhouettes)
    nsl = Canvas(480, 270)
    n_far = hex_c("#121c2b")
    n_near = hex_c("#0b111c")
    n_edge = hex_c("#263852")
    house_blocks = [
        (0, 150, 56), (52, 136, 48), (96, 158, 60), (152, 140, 52),
        (200, 160, 48), (244, 134, 58), (298, 154, 54), (348, 138, 60),
        (404, 152, 48), (448, 144, 32),
    ]
    for bx, by, bw in house_blocks:
        nsl.fill_rect(bx, by, bw, 270 - by, n_far)
        nsl.fill_rect(bx, by, bw, 1, n_edge)
        # Rooftop water tank silhouette
        if bw >= 54:
            nsl.fill_rect(bx + 14, by - 11, 10, 11, n_far)
            nsl.fill_rect(bx + 14, by - 11, 10, 1, n_edge)
        # Mostly dead dark windows
        for wy in range(by + 10, 220, 12):
            for wx in range(bx + 8, bx + bw - 8, 11):
                nsl.fill_rect(wx, wy, 4, 5, hex_c("#070b12"))
    # Two faint cold blue lonely TV windows far across town
    nsl.fill_rect(168, 154, 4, 5, hex_c("#476b91"))
    nsl.fill_rect(368, 162, 4, 5, hex_c("#3d5b7d"))

    # Closer residential eaves & garden walls
    for bx, by, bw in ((0, 184, 90), (86, 174, 82), (164, 188, 96), (256, 176, 84), (336, 186, 92), (424, 180, 56)):
        nsl.fill_rect(bx, by, bw, 270 - by, n_near)
        nsl.fill_rect(bx - 1, by - 3, bw + 2, 3, n_far)
    nsl.save("assets/backgrounds/night_skyline.png")

    # 6. foreground_wires.png (480x270 subtle dark overhead cables & awning corners)
    fw = Canvas(480, 270)
    wire_dark = hex_c("#120c1a", 230)
    wire_soft = hex_c("#261a30", 145)
    # Two periodic catenary cables spanning x=0..480 cleanly
    for base_y, sag, freq in ((16, 18, 2), (28, 24, 1)):
        for x in range(480):
            # Exact periodic arc using abs(sin)
            t = math.pi * freq * (x / 480.0)
            y = int(round(base_y + sag * math.sin(t)))
            fw.px(x, y, wire_dark)
            fw.px(x, y + 1, wire_soft)
    # Subtle silhouette awning corner overlays at extreme left/right top corners
    for y in range(0, 48):
        w = max(0, 34 - y)
        if w > 0:
            fw.fill_rect(0, y, w, 1, wire_dark)
            fw.fill_rect(480 - w, y, w, 1, wire_dark)
    # Pole/junction insulator drop near edges
    fw.fill_rect(42, 0, 3, 22, wire_dark)
    fw.fill_rect(435, 0, 3, 22, wire_dark)
    fw.save("assets/backgrounds/foreground_wires.png")

    # 7. market_ground.png (64x48 warm paving stone sidewalk + street edge)
    mg = Canvas(64, 48)
    stone_a = hex_c("#755b52")
    stone_b = hex_c("#85685c")
    stone_hi = hex_c("#9e7c6b")
    mortar = hex_c("#473538")
    curb_top = hex_c("#a68572")
    curb_face = hex_c("#4f3a3c")
    road_a = hex_c("#2d232b")
    road_b = hex_c("#241b23")

    mg.fill_rect(0, 0, 64, 30, stone_a)
    mg.fill_rect(0, 0, 64, 2, mortar)
    # Staggered paving stones (seamless across x=0..64)
    for row, ry in enumerate((2, 11, 20)):
        rh = 9 if row < 2 else 10
        offset = 8 if (row % 2 == 1) else 0
        mg.fill_rect(0, ry + rh - 1, 64, 1, mortar)
        for cx in range(0, 64, 16):
            sx = (cx + offset) % 64
            col = stone_b if ((cx // 16 + row) % 2 == 0) else stone_a
            for dx in range(15):
                px = (sx + dx) % 64
                mg.fill_rect(px, ry, 1, rh - 1, col)
                if ry == 2 and dx < 13:
                    mg.px(px, ry, stone_hi)
            mg.fill_rect((sx + 15) % 64, ry, 1, rh - 1, mortar)
    # Curb edge + street
    mg.fill_rect(0, 30, 64, 2, curb_top)
    mg.fill_rect(0, 32, 64, 3, curb_face)
    mg.fill_rect(0, 35, 64, 13, road_a)
    for y in range(36, 48):
        for x in range(64):
            if (x * 7 + y * 13) % 11 < 3:
                mg.px(x, y, road_b)
    mg.save("assets/backgrounds/market_ground.png")

    # 8. asphalt_ground.png (64x48 cracked dark wet asphalt for 9:42 PM)
    ag = Canvas(64, 48)
    curb_n = hex_c("#28364a")
    curb_f = hex_c("#161f2e")
    asp_base = hex_c("#141c29")
    asp_speck = hex_c("#1b2638")
    crack = hex_c("#080c12")
    puddle = hex_c("#2d405c")
    puddle_hi = hex_c("#415b80")

    ag.fill_rect(0, 0, 64, 4, curb_n)
    ag.fill_rect(0, 4, 64, 3, curb_f)
    ag.fill_rect(0, 7, 64, 41, asp_base)
    for y in range(7, 48):
        for x in range(64):
            if (x * 11 + y * 5) % 9 < 2:
                ag.px(x, y, asp_speck)
    # Damp wet reflection streaks
    for px, py, pw in ((8, 18, 16), (38, 28, 18), (18, 39, 14)):
        ag.fill_rect(px, py, pw, 2, puddle)
        ag.fill_rect(px + 3, py, pw - 6, 1, puddle_hi)
    # Jagged hairline cracks
    for x, y in ((12, 12), (13, 13), (14, 13), (15, 14), (15, 15), (16, 16),
                 (45, 15), (44, 16), (44, 17), (43, 18), (42, 19), (43, 20)):
        ag.px(x, y, crack)
    ag.save("assets/backgrounds/asphalt_ground.png")


# ---------------------------------------------------------------------------
# Props (14 Assets)
# ---------------------------------------------------------------------------

def generate_props() -> None:
    out_w = hex_c("#1d1424")
    out_n = hex_c("#090d16")

    # 1. watch_stall.png (80x72)
    ws = Canvas(80, 72)
    w_dark, w_mid, w_hi = hex_c("#4a2923"), hex_c("#754537"), hex_c("#a3664e")
    awn_r, awn_c = hex_c("#8c3539"), hex_c("#e3be8a")
    # Wooden legs & crooked table counter
    ws.fill_rect(8, 36, 5, 35, w_dark)
    ws.fill_rect(66, 37, 5, 34, w_dark)
    ws.fill_rect(12, 54, 56, 4, w_dark)
    ws.fill_rect(6, 35, 68, 7, w_mid)
    ws.fill_rect(7, 35, 66, 2, w_hi)
    # Support poles + striped awning canopy
    ws.fill_rect(10, 16, 3, 20, w_dark)
    ws.fill_rect(67, 17, 3, 19, w_dark)
    for x in range(4, 76):
        tilt = (x - 4) // 28  # slightly crooked awning
        stripe = awn_r if ((x // 6) % 2 == 0) else awn_c
        ws.fill_rect(x, 6 + tilt, 1, 11, stripe)
        ws.px(x, 17 + tilt, mul_c(stripe, 0.75))
    # Dangling cassette tapes on twine under awning
    ws.line(13, 20, 67, 22, out_w)
    for cx, cy in ((20, 21), (32, 22), (44, 22), (56, 23)):
        ws.fill_rect(cx, cy, 6, 4, hex_c("#2a2638"))
        ws.px(cx + 1, cy + 1, hex_c("#d4b483"))
        ws.px(cx + 4, cy + 1, hex_c("#d4b483"))
    # Pile of mismatched scratched wristwatches on tabletop!
    ws.fill_rect(14, 32, 34, 4, hex_c("#a84e43"))  # faded velvet cloth
    watches = [(16, 31), (22, 30), (27, 32), (33, 29), (38, 31), (43, 30)]
    for wx, wy in watches:
        ws.fill_rect(wx - 1, wy + 1, 6, 2, hex_c("#382b2e"))  # strap
        ws.fill_rect(wx, wy, 4, 4, hex_c("#c4b7a3"))         # casing
        ws.fill_rect(wx + 1, wy + 1, 2, 2, hex_c("#f5efe2")) # clock dial
    # Cassette box stack + warm brass desk lamp on right side of stall
    ws.fill_rect(51, 30, 8, 5, hex_c("#3b556b"))
    ws.fill_rect(52, 27, 7, 3, hex_c("#b56245"))
    ws.fill_rect(63, 28, 4, 7, hex_c("#966c3c"))
    ws.radial_glow(65, 27, 10, hex_c("#ffd26e", 115), power=1.7)
    ws.fill_rect(62, 25, 6, 3, hex_c("#ffe699"))
    ws.outline(out_w)
    ws.save("assets/sprites/props/watch_stall.png")

    # 2. fruit_cart.png (72x56)
    fc = Canvas(72, 56)
    # Push handles left + wooden frame + wheel
    fc.fill_rect(3, 27, 12, 3, hex_c("#5e362a"))
    fc.fill_rect(13, 26, 54, 14, hex_c("#784737"))
    fc.fill_rect(14, 27, 52, 3, hex_c("#a3674f"))
    fc.fill_rect(18, 40, 4, 15, hex_c("#4a2b24"))
    fc.fill_rect(58, 40, 4, 15, hex_c("#4a2b24"))
    # Burlap cloth under tray
    fc.fill_rect(25, 36, 30, 8, hex_c("#ab8c68"))
    # Spoked cartwheel at cx=42, cy=45, r=10
    fc.circle(42, 45, 10, hex_c("#262029"))
    fc.circle(42, 45, 7, hex_c("#6e4335"))
    fc.circle(42, 45, 4, hex_c("#262029"))
    fc.line(42, 36, 42, 54, hex_c("#8c5845"))
    fc.line(33, 45, 51, 45, hex_c("#8c5845"))
    fc.circle(42, 45, 2, hex_c("#b88063"))
    # Heaped fruit piles!
    # Mangoes (gold), Oranges, Pomegranates (red), Bananas
    for fx, fy, fcol, fhi in (
        (20, 23, "#e89f38", "#ffd46e"), (24, 22, "#e89f38", "#ffd46e"), (22, 20, "#f2b244", "#ffe38c"),
        (31, 23, "#e36434", "#ff965e"), (36, 22, "#e36434", "#ff965e"), (34, 19, "#f07741", "#ffaa70"),
        (44, 23, "#b5333f", "#de525b"), (49, 22, "#b5333f", "#de525b"), (47, 19, "#c93b47", "#eb656d"),
        (56, 23, "#f2cf4e", "#fff091"), (60, 22, "#e6b83c", "#ffe375"), (58, 20, "#f2cf4e", "#fff091"),
    ):
        fc.circle(fx, fy, 3.3, hex_c(fcol))
        fc.px(fx - 1, fy - 1, hex_c(fhi))
    fc.outline(out_w)
    fc.save("assets/sprites/props/fruit_cart.png")

    # 3. sugarcane_cart.png (64x64)
    sc = Canvas(64, 64)
    sc.fill_rect(10, 32, 42, 19, hex_c("#2d525e"))
    sc.fill_rect(11, 33, 40, 3, hex_c("#477987"))
    sc.fill_rect(12, 47, 38, 4, hex_c("#203a45"))
    # Juicer crusher frame & flywheel on top
    sc.fill_rect(16, 16, 20, 16, hex_c("#636e7d"))
    sc.fill_rect(19, 19, 14, 10, hex_c("#95a3b5"))
    sc.circle(26, 24, 7, hex_c("#38404d"))
    sc.circle(26, 24, 5, hex_c("#7a8799"))
    sc.circle(26, 24, 2, hex_c("#cdd8e6"))
    # Bundle of tall green sugarcane stalks on right side
    for sx in (42, 45, 48, 51):
        sc.fill_rect(sx, 7, 2, 34, hex_c("#588a45"))
        sc.px(sx, 7, hex_c("#8ac468"))
        for sy in range(11, 39, 7):
            sc.fill_rect(sx, sy, 2, 1, hex_c("#34572c"))
    # Pitcher & cups + wheels
    sc.fill_rect(35, 25, 5, 7, hex_c("#c7e0b8"))
    for wx in (18, 44):
        sc.circle(wx, 55, 8, hex_c("#232530"))
        sc.circle(wx, 55, 4, hex_c("#6a7385"))
    sc.outline(out_w)
    sc.save("assets/sprites/props/sugarcane_cart.png")

    # 4. tea_shop.png (112x96)
    ts = Canvas(112, 96)
    # Back booth wall & warm interior
    ts.fill_rect(8, 18, 96, 76, hex_c("#332126"))
    ts.fill_rect(12, 22, 88, 36, hex_c("#5c352d"))
    # Warm golden interior bulb glow
    ts.radial_glow(56, 28, 38, hex_c("#ffc663", 130), power=1.5)
    # Corrugated tin canopy roof
    for x in range(4, 108):
        col = hex_c("#475163") if (x % 4 < 2) else hex_c("#2e3545")
        ts.fill_rect(x, 10, 1, 9, col)
    ts.fill_rect(4, 18, 104, 2, hex_c("#1f2330"))
    # Hanging bulb
    ts.line(56, 19, 56, 24, out_w)
    ts.fill_rect(54, 24, 4, 4, hex_c("#fff2bf"))
    # Shelves with biscuit jars
    ts.fill_rect(16, 36, 48, 2, hex_c("#7d4c3b"))
    for jx in (20, 28, 36, 46, 54):
        ts.fill_rect(jx, 29, 5, 7, hex_c("#c2d4d9"))
        ts.fill_rect(jx + 1, 31, 3, 4, hex_c("#cc8d52"))
        ts.fill_rect(jx, 28, 5, 1, hex_c("#7a3438"))
    # Wooden counter front with plank grooves & shadow overhang
    ts.fill_rect(8, 56, 96, 39, hex_c("#5e362c"))
    ts.fill_rect(8, 58, 96, 2, hex_c("#40231e"))
    for px in range(18, 98, 12):
        ts.fill_rect(px, 59, 1, 35, hex_c("#472721"))
    ts.fill_rect(6, 54, 100, 4, hex_c("#8c5442"))
    ts.fill_rect(7, 54, 98, 1, hex_c("#b5765c"))
    # Stove burner + aluminum chai kettle + steam
    ts.fill_rect(22, 50, 16, 4, hex_c("#2e3340"))
    ts.fill_rect(25, 51, 10, 2, hex_c("#ff8c42"))
    ts.fill_rect(25, 42, 10, 8, hex_c("#bcc7d4"))
    ts.fill_rect(27, 43, 4, 6, hex_c("#eef4fa"))
    ts.line(35, 44, 38, 42, hex_c("#bcc7d4"))
    for stx, sty in ((28, 38), (29, 35), (31, 32), (30, 29)):
        ts.fill_rect(stx, sty, 2, 2, hex_c("#fff4db", 150))
    # Glass cup rack on counter
    for gx in (52, 57, 62, 67):
        ts.fill_rect(gx, 49, 3, 5, hex_c("#dcebf2"))
        ts.fill_rect(gx, 51, 3, 3, hex_c("#c27b48"))
    # "CHAI" menu board on right side
    ts.fill_rect(74, 28, 22, 16, hex_c("#22242b"))
    ts.rect_border(74, 28, 22, 16, hex_c("#7d4c3b"))
    draw_text_3x5(ts, "CHAI", 77, 33, hex_c("#f5e8cf"), scale=1, spacing=1)
    # Wooden customer stool in front
    ts.fill_rect(82, 74, 14, 3, hex_c("#9c6049"))
    ts.fill_rect(84, 77, 3, 18, hex_c("#59322a"))
    ts.fill_rect(91, 77, 3, 18, hex_c("#59322a"))
    ts.outline(out_w)
    ts.save("assets/sprites/props/tea_shop.png")

    # 5. torn_poster.png (20x28)
    tp = Canvas(20, 28)
    p_base = hex_c("#dfd2b8")
    p_sh = hex_c("#b09e80")
    for y in range(2, 24):
        max_x = 17 if y < 14 else max(5, 17 - (y - 14))
        for x in range(3, max_x):
            tp.px(x, y, p_sh if (x > max_x - 3 or y > 18) else p_base)
    tp.fill_rect(5, 4, 10, 3, hex_c("#8c2d2d"))
    tp.fill_rect(5, 8, 6, 6, hex_c("#595257"))
    tp.fill_rect(12, 9, 4, 1, hex_c("#3b3538"))
    tp.fill_rect(12, 12, 3, 1, hex_c("#3b3538"))
    tp.outline(out_w)
    tp.save("assets/sprites/props/torn_poster.png")

    # 6. string_lights.png (160x32, seamless horizontally!)
    sl = Canvas(160, 32)
    wire = hex_c("#211729")
    bulb_w = hex_c("#fff9db")
    bulb_g = hex_c("#ffcf66")
    for x in range(160):
        # Two smooth periodic swags across 160px
        sag = 10.0 * abs(math.sin(2.0 * math.pi * x / 160.0))
        y = int(round(4 + sag))
        sl.px(x, y, wire)
        sl.px(x, y + 1, wire)
    for bx in range(10, 160, 20):
        sag = 10.0 * abs(math.sin(2.0 * math.pi * bx / 160.0))
        by = int(round(6 + sag))
        sl.radial_glow(bx, by + 2, 11.0, hex_c("#ffbe52", 125), power=1.8)
        sl.px(bx, by - 1, wire)
        sl.fill_rect(bx - 1, by, 3, 3, bulb_g)
        sl.px(bx, by + 1, bulb_w)
    sl.save("assets/sprites/props/string_lights.png")

    # 7. park_bench.png (64x36, seat top at y=21 -> 14px above y=35!)
    pb = Canvas(64, 36)
    iron = hex_c("#212430")
    iron_hi = hex_c("#3e4559")
    wood_hi = hex_c("#9e6249")
    wood_mid = hex_c("#784635")
    wood_sh = hex_c("#4f2c24")
    # Slatted backrest planks (y=8..17)
    for py in (8, 13):
        pb.fill_rect(6, py, 52, 4, wood_mid)
        pb.fill_rect(6, py, 52, 1, wood_hi)
        pb.fill_rect(6, py + 3, 52, 1, wood_sh)
    # Cast-iron side legs & curved armrests (feet at y=35)
    for lx in (8, 52):
        pb.fill_rect(lx, 7, 4, 28, iron)
        pb.fill_rect(lx + 1, 8, 1, 25, iron_hi)
    # Armrest curves
    pb.fill_rect(5, 16, 8, 3, iron)
    pb.fill_rect(51, 16, 8, 3, iron)
    pb.fill_rect(6, 16, 6, 1, iron_hi)
    pb.fill_rect(52, 16, 6, 1, iron_hi)
    # Bench seat at y=21..24
    pb.fill_rect(4, 21, 56, 3, wood_mid)
    pb.fill_rect(4, 21, 56, 1, wood_hi)
    pb.fill_rect(5, 24, 54, 2, wood_sh)
    # Center iron support bracket
    pb.fill_rect(31, 9, 2, 17, iron)
    pb.outline(out_w)
    pb.save("assets/sprites/props/park_bench.png")

    # 8. overpass_railing.png (64x32, seamless horizontally!)
    or_c = Canvas(64, 32)
    iron_d = hex_c("#1c1926")
    iron_m = hex_c("#353247")
    iron_l = hex_c("#59506b")
    stone_m = hex_c("#594952")
    stone_h = hex_c("#7a646b")
    stone_s = hex_c("#362b33")
    # Top rail & lower rail
    or_c.fill_rect(0, 3, 64, 3, iron_m)
    or_c.fill_rect(0, 3, 64, 1, iron_l)
    or_c.fill_rect(0, 20, 64, 2, iron_d)
    # Vertical balusters every 8px
    for bx in range(4, 64, 8):
        or_c.fill_rect(bx, 6, 2, 15, iron_d)
        or_c.fill_rect(bx, 6, 1, 15, iron_m)
    # Low stone ledge coping at y=22..31
    or_c.fill_rect(0, 22, 64, 2, stone_h)
    or_c.fill_rect(0, 24, 64, 8, stone_m)
    or_c.fill_rect(0, 29, 64, 3, stone_s)
    for sx in (16, 48):
        or_c.fill_rect(sx, 22, 1, 10, stone_s)
    or_c.save("assets/sprites/props/overpass_railing.png")

    # 9. street_lamp.png (32x128)
    slm = Canvas(32, 128)
    pole_d = hex_c("#131a26")
    pole_m = hex_c("#243145")
    pole_h = hex_c("#3b4f6e")
    # Base pedestal at y=127
    slm.fill_rect(10, 122, 12, 5, pole_d)
    slm.fill_rect(12, 108, 8, 14, pole_m)
    slm.fill_rect(13, 108, 2, 14, pole_h)
    # Tall pole shaft
    slm.fill_rect(14, 18, 4, 90, pole_d)
    slm.fill_rect(15, 18, 2, 90, pole_m)
    slm.fill_rect(15, 18, 1, 90, pole_h)
    # Curved swan-neck arm to right
    slm.fill_rect(15, 10, 3, 8, pole_m)
    slm.fill_rect(16, 7, 10, 3, pole_m)
    slm.fill_rect(17, 7, 8, 1, pole_h)
    slm.fill_rect(23, 10, 5, 3, pole_d)
    # Glowing lantern bulb housing
    slm.radial_glow(25, 16, 12, hex_c("#f2e7bd", 95), power=1.8)
    slm.fill_rect(22, 13, 7, 5, hex_c("#f5eec9"))
    slm.fill_rect(23, 14, 5, 3, hex_c("#fffdf0"))
    slm.outline(out_n)
    slm.save("assets/sprites/props/street_lamp.png")

    # 10. utility_pole.png (48x160, rusted pole + stapled poster mark)
    up = Canvas(48, 160)
    up_d = hex_c("#1f1d26")
    up_m = hex_c("#33313d")
    up_h = hex_c("#4f4d5e")
    rust = hex_c("#6e3622")
    # Main wooden/concrete pole centered at x=21..26, feet at y=159
    up.fill_rect(20, 4, 8, 155, up_d)
    up.fill_rect(21, 4, 5, 155, up_m)
    up.fill_rect(22, 4, 2, 155, up_h)
    # Rust streaks & cable clips
    for ry in (30, 62, 94, 134):
        up.fill_rect(20, ry, 8, 2, rust)
    # Coiled wire bundle
    up.ellipse(24, 48, 6, 4, hex_c("#0d1018"))
    up.ellipse(24, 48, 4, 2, up_m)
    # Crossbar & insulators at top
    up.fill_rect(6, 18, 36, 4, rust)
    up.fill_rect(7, 18, 34, 1, hex_c("#914d33"))
    for ix in (9, 15, 31, 37):
        up.fill_rect(ix, 14, 3, 4, hex_c("#647c94"))
        up.px(ix + 1, 14, hex_c("#9bb5cc"))
    # Stapled Missing-Person Flyer mark at eye level (y=106..126)
    up.fill_rect(19, 106, 10, 17, hex_c("#d9ccb2"))
    up.fill_rect(20, 107, 8, 2, hex_c("#8c2727"))
    up.fill_rect(20, 110, 4, 5, hex_c("#2c2a30"))
    up.fill_rect(25, 111, 3, 1, hex_c("#3a353b"))
    up.fill_rect(25, 113, 3, 1, hex_c("#3a353b"))
    up.px(20, 106, rust)
    up.px(27, 106, rust)
    up.outline(out_n)
    up.save("assets/sprites/props/utility_pole.png")

    # 11. parked_van.png (112x64 dark unlit cargo van silhouette)
    pv = Canvas(112, 64)
    van_d = hex_c("#0d131f")
    van_m = hex_c("#162033")
    van_h = hex_c("#263652")
    glass = hex_c("#080c14")
    # Boxy van body
    pv.fill_rect(8, 14, 78, 38, van_m)
    pv.fill_rect(82, 16, 20, 36, van_m)
    pv.fill_rect(94, 28, 11, 24, van_m)
    pv.fill_rect(10, 13, 86, 2, van_h)  # cold moonlight roof edge
    pv.fill_rect(8, 35, 97, 17, van_d)  # lower shadow side
    # Windows & sliding door seam
    pv.fill_rect(76, 18, 20, 11, glass)
    pv.line(54, 16, 54, 50, van_d)
    pv.fill_rect(56, 33, 4, 2, van_h)  # handle
    # Bumpers & taillight
    pv.fill_rect(6, 47, 5, 5, hex_c("#070a10"))
    pv.fill_rect(101, 47, 6, 5, hex_c("#070a10"))
    pv.fill_rect(8, 38, 2, 4, hex_c("#591d24"))
    # Tires resting at y=63
    for wx in (26, 86):
        pv.circle(wx, 53, 10, hex_c("#06080d"))
        pv.circle(wx, 53, 5, hex_c("#1e2a3d"))
        pv.circle(wx, 53, 2, hex_c("#334461"))
    pv.outline(out_n)
    pv.save("assets/sprites/props/parked_van.png")

    # 12. apartment_gate.png (96x112 gate + warm porch light)
    ag = Canvas(96, 112)
    wall_d = hex_c("#242a38")
    wall_m = hex_c("#363e52")
    wall_h = hex_c("#4f5973")
    iron_g = hex_c("#121621")
    iron_gh = hex_c("#283045")
    # Pillars & concrete roof overhang
    ag.fill_rect(6, 18, 18, 90, wall_m)
    ag.fill_rect(72, 18, 18, 90, wall_m)
    ag.fill_rect(7, 19, 4, 88, wall_h)
    ag.fill_rect(73, 19, 4, 88, wall_h)
    # Stone threshold steps at bottom
    ag.fill_rect(16, 103, 64, 4, wall_h)
    ag.fill_rect(12, 107, 72, 4, wall_m)
    # Recessed shadowy apartment courtyard & warm inner lobby door behind iron gate
    ag.fill_rect(24, 19, 48, 84, hex_c("#121724"))
    ag.fill_rect(35, 50, 26, 52, hex_c("#2a242b"))
    ag.fill_rect(39, 56, 18, 18, hex_c("#8a613c"))
    ag.fill_rect(42, 59, 12, 12, hex_c("#cc9456"))
    # Iron gate bars (x=24..71, y=34..102)
    ag.fill_rect(24, 34, 48, 3, iron_gh)
    ag.fill_rect(24, 68, 48, 3, iron_gh)
    ag.fill_rect(24, 100, 48, 3, iron_g)
    for gx in range(26, 72, 6):
        ag.fill_rect(gx, 36, 2, 65, iron_g)
        ag.px(gx, 33, iron_gh)
    ag.fill_rect(46, 65, 5, 7, hex_c("#756343"))  # brass latch/padlock
    # Concrete portico canopy & warm glowing porch light!
    ag.fill_rect(4, 10, 88, 9, wall_d)
    ag.fill_rect(6, 10, 84, 3, wall_h)
    ag.radial_glow(48, 25, 24, hex_c("#ffbf5e", 130), power=1.6)
    ag.fill_rect(44, 19, 8, 3, iron_g)
    ag.fill_rect(45, 22, 6, 4, hex_c("#ffe89c"))
    ag.fill_rect(46, 23, 4, 2, hex_c("#fffbe6"))
    ag.outline(out_n)
    ag.save("assets/sprites/props/apartment_gate.png")

    # 13. shutter_wall.png (80x88 closed metal shop shutter)
    sw = Canvas(80, 88)
    stucco = hex_c("#473b44")
    stucco_h = hex_c("#63525c")
    sh_d = hex_c("#282c38")
    sh_m = hex_c("#3a4052")
    sh_h = hex_c("#515a70")
    sw.fill_rect(2, 4, 76, 83, stucco)
    sw.fill_rect(2, 4, 76, 4, stucco_h)
    sw.fill_rect(2, 83, 76, 4, hex_c("#2b232b"))
    # Top shutter housing box
    sw.fill_rect(9, 12, 62, 10, sh_d)
    sw.fill_rect(10, 13, 60, 3, sh_h)
    # Corrugated metal slats
    for y in range(22, 83, 4):
        sw.fill_rect(10, y, 60, 1, sh_h)
        sw.fill_rect(10, y + 1, 60, 2, sh_m)
        sw.fill_rect(10, y + 3, 60, 1, sh_d)
    # Bottom padlock flange & old faded poster scrap
    sw.fill_rect(36, 78, 8, 5, hex_c("#1a1c24"))
    sw.fill_rect(38, 80, 4, 4, hex_c("#8c6b45"))
    sw.fill_rect(54, 42, 9, 11, hex_c("#9c8f7d", 145))
    sw.outline(out_w)
    sw.save("assets/sprites/props/shutter_wall.png")

    # 14. shadow_blob.png (48x16 soft elliptical ground shadow)
    sb = Canvas(48, 16)
    cx, cy, rx, ry = 23.5, 7.5, 22.0, 6.5
    for y in range(16):
        for x in range(48):
            d = math.hypot((x - cx) / rx, (y - cy) / ry)
            if d < 1.0:
                a = int(round(135 * ((1.0 - d) ** 1.6)))
                sb.set_raw(x, y, (10, 12, 22, a))
    sb.save("assets/sprites/props/shadow_blob.png")


def generate_foreground_hd() -> None:
    """1344x756 transparent foreground cables & leafy branches for 2.5D depth."""
    fg = Canvas(1344, 756)
    cable_dark = hex_c("#0d0912", 242)
    cable_mid = hex_c("#1c1524", 210)
    cable_rim = hex_c("#47353d", 140)

    # Overhead sagging cables spanning top 15% (y=0..112)
    cable_specs = [
        (16, 42, 1.0, 2),
        (26, 56, 1.0, 2),
        (36, 36, 2.0, 1),
        (46, 60, 1.0, 2),
    ]
    for base_y, sag, freq, thick in cable_specs:
        for x in range(1344):
            t = math.pi * freq * (x / 1344.0)
            y = int(round(base_y + sag * (0.5 - 0.5 * math.cos(2.0 * t))))
            fg.fill_rect(x, y, 1, thick, cable_dark)
            fg.px(x, y + thick, cable_mid)
            if x % 3 != 0:
                fg.px(x, y - 1, cable_rim)

    # Pole-top brackets / splice boxes near sides
    for bx in (184, 1140):
        fg.fill_rect(bx, 0, 8, 52, cable_dark)
        fg.fill_rect(bx - 12, 32, 32, 4, cable_mid)

    # Dark silhouetted leafy tree branches at top-left, top-right, and corner vignettes
    leaf_dark = hex_c("#0b0f12", 245)
    leaf_mid = hex_c("#161c1d", 230)
    leaf_tip = hex_c("#2c332b", 190)

    def draw_leaf_cluster(cx: float, cy: float, rx: float, ry: float, seed_val: int) -> None:
        rng = random.Random(seed_val)
        for _ in range(28):
            lx = cx + rng.uniform(-rx, rx)
            ly = cy + rng.uniform(-ry, ry)
            r = rng.uniform(8.0, 18.0)
            fg.ellipse(lx, ly, r, r * 0.72, leaf_dark)
            fg.ellipse(lx + 2, ly - 1, r * 0.65, r * 0.45, leaf_mid)
        for _ in range(14):
            lx = cx + rng.uniform(-rx * 0.9, rx * 0.9)
            ly = cy + rng.uniform(-ry * 0.5, ry * 0.9)
            fg.ellipse(lx, ly, 6.0, 4.5, leaf_tip)

    # Top-left overhanging branch & leaves
    for x in range(0, 220):
        by = int(round(14 + x * 0.24 + 5 * math.sin(x * 0.05)))
        fg.fill_rect(x, by, 2, max(2, 6 - x // 55), cable_dark)
    draw_leaf_cluster(68, 36, 92, 54, 101)
    draw_leaf_cluster(168, 22, 64, 34, 102)

    # Top-right overhanging branch & leaves
    for x in range(1110, 1344):
        dx = 1344 - x
        by = int(round(16 + dx * 0.22 + 5 * math.cos(dx * 0.05)))
        fg.fill_rect(x, by, 2, max(2, 6 - dx // 55), cable_dark)
    draw_leaf_cluster(1272, 38, 96, 56, 201)
    draw_leaf_cluster(1170, 22, 62, 32, 202)

    # Subtle bottom-left and bottom-right corner shrub silhouettes
    draw_leaf_cluster(34, 728, 62, 34, 301)
    draw_leaf_cluster(1308, 732, 58, 30, 302)

    fg.save("assets/backgrounds/fg_cables_branches.png")


def main() -> None:
    generate_characters()
    generate_portraits()
    generate_vfx_and_ui()
    generate_backgrounds()
    generate_props()
    generate_foreground_hd()
    print("Generated all Noise & Quiet HD pixel art assets successfully.")


if __name__ == "__main__":
    main()
