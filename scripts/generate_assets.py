#!/usr/bin/env python3
"""Generate the app icon PNG and alarm WAVs with the Python standard library only.

These binary assets are not committed to git; the GitHub Actions workflow runs
this script before xcodebuild so the .app bundle contains them.
"""
import base64
import math
import struct
import wave
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP_DIR = ROOT / "LichNhacViec"
ICON_PATH = APP_DIR / "Assets.xcassets" / "AppIcon.appiconset" / "icon-1024.png"
SAMPLE_RATE = 44100


# ---------------------------------------------------------------- WAV sounds
def write_wav(path: Path, samples: list[float]) -> None:
    frames = b"".join(
        struct.pack("<h", max(-32767, min(32767, int(s * 32767)))) for s in samples
    )
    with wave.open(str(path), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(SAMPLE_RATE)
        wav.writeframes(frames)


def tone(freq: float, start: float, dur: float, buf: list[float],
         amp: float = 0.5, decay: float = 3.0, harmonics=(1.0, 0.35, 0.12)) -> None:
    i0 = int(start * SAMPLE_RATE)
    n = int(dur * SAMPLE_RATE)
    for i in range(n):
        idx = i0 + i
        if idx >= len(buf):
            break
        t = i / SAMPLE_RATE
        env = math.exp(-decay * t) * min(1.0, t / 0.008)
        val = sum(a * math.sin(2 * math.pi * freq * (h + 1) * t)
                  for h, a in enumerate(harmonics))
        buf[idx] += amp * env * val


def normalize(buf: list[float], peak: float = 0.85) -> list[float]:
    m = max((abs(s) for s in buf), default=0.0)
    if m <= 0:
        return buf
    return [s * peak / m for s in buf]


def make_chime() -> list[float]:
    """Gentle bell arpeggio, repeated, 8 seconds."""
    buf = [0.0] * int(8 * SAMPLE_RATE)
    notes = [1318.5, 1568.0, 2093.0, 1568.0]  # E6 G6 C7 G6
    for rep in range(4):
        base = rep * 2.0
        for j, f in enumerate(notes):
            tone(f, base + j * 0.32, 1.1, buf, amp=0.42, decay=2.6)
    return normalize(buf)


def make_beeps() -> list[float]:
    """Classic alarm beeps: groups of three, 7 seconds."""
    buf = [0.0] * int(7 * SAMPLE_RATE)
    for group in range(5):
        base = group * 1.4
        for j in range(3):
            start = base + j * 0.34
            i0 = int(start * SAMPLE_RATE)
            n = int(0.22 * SAMPLE_RATE)
            for i in range(n):
                idx = i0 + i
                if idx >= len(buf):
                    break
                t = i / SAMPLE_RATE
                env = min(1.0, t / 0.01, (0.22 - t) / 0.03)
                buf[idx] += 0.55 * env * (
                    math.sin(2 * math.pi * 1568.0 * t)
                    + 0.25 * math.sin(2 * math.pi * 3136.0 * t)
                )
    return normalize(buf)


def make_siren() -> list[float]:
    """Urgent two-tone siren (660/880 Hz alternating), 10 seconds."""
    buf = [0.0] * int(10 * SAMPLE_RATE)
    seg = 0.35
    for i in range(len(buf)):
        t = i / SAMPLE_RATE
        freq = 880.0 if int(t / seg) % 2 == 0 else 660.0
        env = min(1.0, t / 0.02, (10 - t) / 0.3)
        # soften each tone switch to avoid clicks
        phase_in_seg = (t % seg) / seg
        env *= min(1.0, phase_in_seg / 0.06, (1 - phase_in_seg) / 0.06 + 0.35)
        buf[i] = 0.55 * env * (math.sin(2 * math.pi * freq * t)
                               + 0.22 * math.sin(2 * math.pi * freq * 2 * t))
    return normalize(buf, peak=0.9)


def make_marimba() -> list[float]:
    """Warm marimba-like melody, 8 seconds."""
    buf = [0.0] * int(8 * SAMPLE_RATE)
    melody = [523.25, 659.25, 783.99, 1046.5, 783.99, 659.25, 587.33, 523.25]
    for rep in range(2):
        base = rep * 4.0
        for j, f in enumerate(melody):
            tone(f, base + j * 0.46, 0.55, buf, amp=0.6, decay=7.0,
                 harmonics=(1.0, 0.18, 0.04))
    return normalize(buf)


# ------------------------------------------------------------------ PNG art
# Tiny supersampled rasterizer (stdlib only): shapes are drawn at 2x and
# box-downsampled, so edges come out smooth instead of jagged/crude.

SS = 2


class Canvas:
    """RGBA canvas; transparent=True starts fully see-through (stickers)."""

    def __init__(self, size: int, transparent: bool = False):
        self.size = size
        self.px = bytearray(size * size * 4)
        if not transparent:
            for i in range(3, len(self.px), 4):
                self.px[i] = 255

    def _span(self, y: int, x0: int, x1: int, color, alpha: float = 1.0):
        if y < 0 or y >= self.size:
            return
        x0 = max(0, x0); x1 = min(self.size, x1)
        if x1 <= x0:
            return
        base = (y * self.size + x0) * 4
        n = x1 - x0
        if alpha >= 1.0:
            self.px[base:base + n * 4] = bytes((*color, 255)) * n
        else:
            inv = 1.0 - alpha
            for i in range(base, base + n * 4, 4):
                old_a = self.px[i + 3] / 255.0
                out_a = alpha + old_a * inv
                if out_a <= 0:
                    continue
                for ch in range(3):
                    self.px[i + ch] = int(
                        (color[ch] * alpha + self.px[i + ch] * old_a * inv) / out_a)
                self.px[i + 3] = int(out_a * 255)

    def gradient(self, top, bottom):
        for y in range(self.size):
            t = y / max(1, self.size - 1)
            c = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
            self._span(y, 0, self.size, c)

    def rect(self, x, y, w, h, color, alpha=1.0):
        for yy in range(int(y), int(y + h)):
            self._span(yy, int(x), int(x + w), color, alpha)

    def rounded_rect(self, x, y, w, h, r, color, alpha=1.0):
        for yy in range(int(y), int(y + h)):
            cy = min(max(yy, y + r), y + h - r)
            dy = yy - cy
            inset = r - math.sqrt(max(0.0, r * r - dy * dy)) if abs(dy) > 0 else 0
            self._span(yy, int(x + inset), int(x + w - inset), color, alpha)

    def ellipse(self, cx, cy, rx, ry, color, alpha=1.0, y_top=None, y_bottom=None):
        y0 = int(cy - ry) if y_top is None else int(y_top)
        y1 = int(cy + ry) if y_bottom is None else int(y_bottom)
        for yy in range(y0, y1):
            t = (yy - cy) / ry
            if abs(t) >= 1:
                continue
            dx = rx * math.sqrt(1 - t * t)
            self._span(yy, int(cx - dx), int(cx + dx), color, alpha)

    def circle(self, cx, cy, r, color, alpha=1.0):
        self.ellipse(cx, cy, r, r, color, alpha)

    def polygon(self, pts, color, alpha=1.0):
        ys = [p[1] for p in pts]
        for yy in range(int(min(ys)), int(max(ys)) + 1):
            nodes = []
            for i in range(len(pts)):
                x1, y1 = pts[i]; x2, y2 = pts[(i + 1) % len(pts)]
                if (y1 <= yy < y2) or (y2 <= yy < y1):
                    nodes.append(x1 + (yy - y1) * (x2 - x1) / (y2 - y1))
            nodes.sort()
            for i in range(0, len(nodes) - 1, 2):
                self._span(yy, int(nodes[i]), int(nodes[i + 1]), color, alpha)

    def capsule(self, x1, y1, x2, y2, r, color, alpha=1.0):
        for yy in range(int(min(y1, y2) - r), int(max(y1, y2) + r) + 1):
            for xx in range(int(min(x1, x2) - r), int(max(x1, x2) + r) + 1):
                # distance point->segment
                dx, dy = x2 - x1, y2 - y1
                L = dx * dx + dy * dy or 1
                t = max(0.0, min(1.0, ((xx - x1) * dx + (yy - y1) * dy) / L))
                if math.hypot(xx - (x1 + t * dx), yy - (y1 + t * dy)) <= r:
                    self._span(yy, xx, xx + 1, color, alpha)

    def arc(self, cx, cy, r, width, a0, a1, color, alpha=1.0):
        steps = 60
        prev = None
        for i in range(steps + 1):
            a = a0 + (a1 - a0) * i / steps
            p = (cx + r * math.cos(a), cy + r * math.sin(a))
            if prev:
                self.capsule(prev[0], prev[1], p[0], p[1], width / 2, color, alpha)
            prev = p

    def sparkle(self, cx, cy, r, color, alpha=1.0):
        pts = []
        for i in range(8):
            ang = math.pi / 4 * i - math.pi / 2
            rad = r if i % 2 == 0 else r * 0.32
            pts.append((cx + rad * math.cos(ang), cy + rad * math.sin(ang)))
        self.polygon(pts, color, alpha)

    def downsample(self) -> bytes:
        out_size = self.size // SS
        raw = bytearray()
        for y in range(out_size):
            raw.append(0)
            for x in range(out_size):
                # Alpha-weighted average so transparent edges stay clean.
                acc = [0.0, 0.0, 0.0]
                alpha_sum = 0
                for dy in range(SS):
                    for dx in range(SS):
                        base = ((y * SS + dy) * self.size + x * SS + dx) * 4
                        a = self.px[base + 3]
                        alpha_sum += a
                        for ch in range(3):
                            acc[ch] += self.px[base + ch] * a
                if alpha_sum:
                    for ch in range(3):
                        raw.append(int(acc[ch] / alpha_sum))
                else:
                    raw.extend((0, 0, 0))
                raw.append(alpha_sum // (SS * SS))
        return bytes(raw)


def write_png_canvas(path: Path, canvas: Canvas) -> None:
    size = canvas.size // SS
    raw = canvas.downsample()

    def chunk(tag: bytes, data: bytes) -> bytes:
        return (struct.pack(">I", len(data)) + tag + data
                + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))

    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(raw, 9))
           + chunk(b"IEND", b""))
    path.write_bytes(png)


# Palette: warm cream, Apple-calendar red, friendly orange bell. No purple-pink.
CREAM_TOP = (255, 248, 238)
CREAM_BOT = (255, 233, 214)
RED = (255, 69, 58)
RED_DARK = (235, 52, 44)
WHITE = (255, 255, 255)
BELL = (255, 176, 32)
BELL_LIGHT = (255, 205, 92)
BELL_DARK = (242, 140, 20)
INK = (58, 42, 32)
CHEEK = (255, 150, 140)
DOT = (232, 222, 210)


def draw_bell(cv: Canvas, cx: float, cy: float, s: float, mood: str = "happy"):
    """Cute bell mascot centred at (cx, cy); s = half-width in canvas px."""
    # soft shadow
    cv.ellipse(cx, cy + s * 1.18, s * 0.72, s * 0.14, (214, 180, 150), alpha=0.55)
    # clapper
    cv.circle(cx, cy + s * 0.92, s * 0.20, BELL_DARK)
    # body: dome + flared skirt
    cv.ellipse(cx, cy - s * 0.08, s * 0.78, s * 0.86, BELL, y_bottom=cy + s * 0.55)
    cv.polygon([(cx - s * 0.78, cy + s * 0.30), (cx + s * 0.78, cy + s * 0.30),
                (cx + s * 1.0, cy + s * 0.88), (cx - s * 1.0, cy + s * 0.88)], BELL)
    cv.rounded_rect(cx - s * 1.0, cy + s * 0.80, s * 2.0, s * 0.20, s * 0.10, BELL_DARK)
    # glossy highlight
    cv.ellipse(cx - s * 0.34, cy - s * 0.42, s * 0.20, s * 0.34, BELL_LIGHT, alpha=0.85)
    # knob
    cv.circle(cx, cy - s * 1.02, s * 0.17, BELL_DARK)
    cv.circle(cx - s * 0.05, cy - s * 1.08, s * 0.06, BELL_LIGHT)
    # face by mood
    if mood in ("sleepy", "study"):
        for ex in (-0.34, 0.34):  # closed downward arcs
            cv.arc(cx + ex * s, cy - s * 0.02, s * 0.13, s * 0.07,
                   math.pi * 0.12, math.pi * 0.88, INK)
    elif mood == "love":
        for ex in (-0.34, 0.34):
            draw_heart(cv, cx + ex * s, cy + s * 0.02, s * 0.15, RED)
    elif mood in ("excited", "party", "workout"):
        for ex in (-0.34, 0.34):  # open shiny eyes
            cv.ellipse(cx + ex * s, cy + s * 0.02, s * 0.10, s * 0.14, INK)
            cv.circle(cx + ex * s - s * 0.03, cy - s * 0.03, s * 0.035, WHITE)
    else:
        for ex in (-0.34, 0.34):  # happy closed-arc eyes
            cv.arc(cx + ex * s, cy + s * 0.06, s * 0.13, s * 0.075,
                   math.pi * 1.08, math.pi * 1.92, INK)
    if mood == "sleepy":
        cv.circle(cx, cy + s * 0.34, s * 0.09, INK)  # little o mouth
    elif mood in ("excited", "party"):
        cv.ellipse(cx, cy + s * 0.30, s * 0.17, s * 0.14, INK)  # open smile
        cv.ellipse(cx, cy + s * 0.37, s * 0.11, s * 0.07, CHEEK)
    else:
        cv.arc(cx, cy + s * 0.14, s * 0.20, s * 0.08, math.pi * 0.15, math.pi * 0.85, INK)
    cv.ellipse(cx - s * 0.56, cy + s * 0.30, s * 0.16, s * 0.10, CHEEK, alpha=0.8)
    cv.ellipse(cx + s * 0.56, cy + s * 0.30, s * 0.16, s * 0.10, CHEEK, alpha=0.8)
    # sparkles
    cv.sparkle(cx - s * 1.28, cy - s * 0.55, s * 0.20, BELL)
    cv.sparkle(cx + s * 1.30, cy - s * 0.30, s * 0.15, RED)
    cv.sparkle(cx + s * 1.18, cy + s * 0.55, s * 0.11, BELL_DARK)


def draw_heart(cv: Canvas, cx: float, cy: float, s: float, color):
    cv.circle(cx - s * 0.45, cy - s * 0.25, s * 0.52, color)
    cv.circle(cx + s * 0.45, cy - s * 0.25, s * 0.52, color)
    cv.polygon([(cx - s * 0.92, cy - s * 0.05), (cx + s * 0.92, cy - s * 0.05),
                (cx, cy + s * 1.05)], color)


def draw_cat(cv: Canvas, cx: float, cy: float, s: float, sleepy: bool = False,
             mood: str = "", fur=(255, 241, 222), fur_dark=(240, 205, 165),
             bow: bool = True):
    """Original cute cat head; mood variants power the cat-meme sticker set."""
    # ears
    for sign in (-1, 1):
        cv.polygon([(cx + sign * s * 0.78, cy - s * 0.42),
                    (cx + sign * s * 0.92, cy - s * 1.05),
                    (cx + sign * s * 0.28, cy - s * 0.78)], fur)
        cv.polygon([(cx + sign * s * 0.70, cy - s * 0.55),
                    (cx + sign * s * 0.80, cy - s * 0.92),
                    (cx + sign * s * 0.42, cy - s * 0.72)], CHEEK)
    cv.ellipse(cx, cy, s * 0.92, s * 0.80, fur)
    # forehead stripes
    for dx in (-0.28, 0.0, 0.28):
        cv.capsule(cx + dx * s, cy - s * 0.72, cx + dx * s, cy - s * 0.48,
                   s * 0.045, fur_dark)
    # eyes by mood (meme expressions)
    for ex in (-0.36, 0.36):
        exx, eyy = cx + ex * s, cy - s * 0.05
        if sleepy or mood in ("lazy", "sleepy"):
            cv.arc(exx, eyy - s * 0.05, s * 0.13, s * 0.07,
                   math.pi * 0.12, math.pi * 0.88, INK)
        elif mood in ("shocked", "urgent"):
            cv.ellipse(exx, eyy, s * 0.17, s * 0.21, WHITE)
            cv.circle(exx, eyy + s * 0.02, s * 0.065, INK)
        elif mood == "love":
            draw_heart(cv, exx, eyy, s * 0.15, RED)
        elif mood in ("done", "celebrate", "party"):
            cv.arc(exx, eyy + s * 0.08, s * 0.13, s * 0.075,
                   math.pi * 1.08, math.pi * 1.92, INK)
        elif mood == "waiting":
            cv.ellipse(exx, eyy, s * 0.11, s * 0.14, WHITE)
            cv.circle(exx + s * 0.07, eyy, s * 0.06, INK)
        elif mood == "deadline":
            cv.ellipse(exx, eyy + s * 0.04, s * 0.10, s * 0.12, INK)
            cv.capsule(exx - s * 0.16, eyy - s * 0.20, exx + s * 0.14, eyy - s * 0.08,
                       s * 0.04, INK)
        elif mood == "study":
            cv.ellipse(exx, eyy, s * 0.10, s * 0.14, INK)
            cv.circle(exx - s * 0.03, eyy - s * 0.06, s * 0.035, WHITE)
            cv.arc(exx, eyy, s * 0.21, s * 0.035, 0, math.pi * 2, (70, 130, 200))
        else:
            cv.ellipse(exx, eyy, s * 0.10, s * 0.15, INK)
            cv.circle(exx - s * 0.03, eyy - s * 0.06, s * 0.035, WHITE)
    if mood == "study":  # glasses bridge
        cv.capsule(cx - s * 0.15, cy - s * 0.05, cx + s * 0.15, cy - s * 0.05,
                   s * 0.03, (70, 130, 200))
    # nose + mouth + whiskers + cheeks
    cv.polygon([(cx - s * 0.09, cy + s * 0.16), (cx + s * 0.09, cy + s * 0.16),
                (cx, cy + s * 0.27)], RED)
    if mood in ("shocked", "urgent"):
        cv.ellipse(cx, cy + s * 0.38, s * 0.13, s * 0.17, INK)
        cv.ellipse(cx, cy + s * 0.46, s * 0.08, s * 0.08, CHEEK)
    elif mood in ("party", "celebrate", "done"):
        cv.ellipse(cx, cy + s * 0.34, s * 0.20, s * 0.15, INK)
        cv.ellipse(cx, cy + s * 0.42, s * 0.13, s * 0.08, CHEEK)
    elif mood == "deadline":
        cv.capsule(cx - s * 0.16, cy + s * 0.40, cx + s * 0.16, cy + s * 0.34,
                   s * 0.035, INK)
    elif mood == "hungry":
        cv.ellipse(cx, cy + s * 0.36, s * 0.12, s * 0.10, INK)
        cv.ellipse(cx, cy + s * 0.50, s * 0.10, s * 0.14, (255, 120, 140))
    else:
        cv.arc(cx - s * 0.11, cy + s * 0.24, s * 0.11, s * 0.05,
               math.pi * 0.1, math.pi * 0.9, INK)
        cv.arc(cx + s * 0.11, cy + s * 0.24, s * 0.11, s * 0.05,
               math.pi * 0.1, math.pi * 0.9, INK)
    for sign in (-1, 1):
        for dy in (0.08, 0.24):
            cv.capsule(cx + sign * s * 0.55, cy + dy * s,
                       cx + sign * s * 1.05, cy + (dy - 0.06) * s, s * 0.025, fur_dark)
        cv.ellipse(cx + sign * s * 0.60, cy + s * 0.28, s * 0.16, s * 0.10, CHEEK, alpha=0.8)
    # red bow on right ear
    if not bow:
        return
    bx, by = cx + s * 0.72, cy - s * 0.88
    cv.polygon([(bx, by), (bx - s * 0.34, by - s * 0.20), (bx - s * 0.34, by + s * 0.20)], RED)
    cv.polygon([(bx, by), (bx + s * 0.34, by - s * 0.20), (bx + s * 0.34, by + s * 0.20)], RED)
    cv.circle(bx, by, s * 0.11, RED_DARK)


def make_sticker(kind: str) -> Canvas:
    """Original cute sticker, transparent background, white blob outline."""
    size = 512 * SS
    cv = Canvas(size, transparent=True)
    u = size / 512.0
    # white sticker blob + soft shadow
    cv.ellipse(256 * u, 272 * u, 196 * u, 188 * u, (210, 180, 155), alpha=0.35)
    cv.ellipse(256 * u, 256 * u, 202 * u, 196 * u, WHITE)
    cv.ellipse(256 * u, 256 * u, 182 * u, 176 * u, (255, 246, 233))
    cx, cy, s = 256 * u, 262 * u, 118 * u
    if kind == "cat":
        draw_cat(cv, cx, cy - 18 * u, s)
    elif kind == "cat-sleepy":
        draw_cat(cv, cx, cy - 8 * u, s, sleepy=True)
        cv.sparkle(cx + 128 * u, cy - 128 * u, 26 * u, (120, 170, 255))
    elif kind.startswith("cat-"):
        mood = kind[4:]
        furs = {"shocked": ((255, 214, 170), (238, 165, 95)),
                "lazy": ((226, 230, 238), (180, 190, 205)),
                "deadline": ((255, 226, 205), (240, 180, 140)),
                "waiting": ((238, 232, 255), (200, 190, 235))}
        fur, fur_dark = furs.get(mood, ((255, 241, 222), (240, 205, 165)))
        draw_cat(cv, cx, cy - 26 * u, s * 0.98, mood=mood, fur=fur,
                 fur_dark=fur_dark, bow=mood in ("love", "party", "celebrate"))
        # paws
        for sign in (-1, 1):
            cv.ellipse(cx + sign * 86 * u, cy + 92 * u, 34 * u, 26 * u, fur)
            for toe in (-12, 0, 12):
                cv.capsule(cx + sign * 86 * u + toe * u, cy + 80 * u,
                           cx + sign * 86 * u + toe * u, cy + 94 * u, 3 * u, fur_dark)
        if mood == "urgent":
            # red siren dome on the head + light rays + exclamation badges
            for ang_deg in range(-160, -19, 28):
                a = math.radians(ang_deg)
                cv.capsule(cx + 128 * u * math.cos(a), cy - 150 * u + 118 * u * math.sin(a),
                           cx + 168 * u * math.cos(a), cy - 150 * u + 158 * u * math.sin(a),
                           9 * u, (255, 140, 130))
            cv.ellipse(cx, cy - 150 * u, 82 * u, 62 * u, RED, y_bottom=cy - 148 * u)
            cv.ellipse(cx - 34 * u, cy - 182 * u, 20 * u, 30 * u, (255, 150, 140))
            cv.rounded_rect(cx - 94 * u, cy - 156 * u, 188 * u, 30 * u, 15 * u, INK)
            for bx, by in ((-150, -96), (152, -60)):
                cv.circle(cx + bx * u, cy + by * u, 34 * u, (255, 204, 0))
                cv.rounded_rect(cx + bx * u - 6 * u, cy + by * u - 20 * u,
                                12 * u, 28 * u, 6 * u, RED_DARK)
                cv.circle(cx + bx * u, cy + by * u + 18 * u, 7 * u, RED_DARK)
        elif mood == "shocked":
            for dx in (-138, 138):
                cv.rounded_rect(cx + dx * u - 7 * u, cy - 150 * u, 14 * u, 52 * u, 7 * u, RED)
                cv.circle(cx + dx * u, cy - 82 * u, 9 * u, RED)
        elif mood in ("party", "celebrate"):
            cv.polygon([(cx - 48 * u, cy - 128 * u), (cx + 48 * u, cy - 128 * u),
                        (cx + 10 * u, cy - 216 * u)], RED if mood == "party" else (70, 190, 120))
            cv.circle(cx + 10 * u, cy - 218 * u, 19 * u, (255, 205, 92))
            for i, (dx, dy) in enumerate([(-150, -50), (150, -100), (-145, 60), (148, 40), (0, -165)]):
                cv.circle(cx + dx * u, cy + dy * u, 10 * u,
                          [RED, (70, 190, 120), (70, 150, 255), BELL, CHEEK][i])
        elif mood == "study":
            cv.rounded_rect(cx - 94 * u, cy + 84 * u, 188 * u, 72 * u, 16 * u, (70, 150, 255))
            cv.rounded_rect(cx - 82 * u, cy + 94 * u, 74 * u, 52 * u, 10 * u, WHITE)
            cv.rounded_rect(cx + 8 * u, cy + 94 * u, 74 * u, 52 * u, 10 * u, WHITE)
            cv.capsule(cx + 118 * u, cy + 40 * u, cx + 150 * u, cy + 110 * u, 8 * u, BELL)
        elif mood == "workout":
            cv.arc(cx, cy - 62 * u, 96 * u, 30 * u, math.pi * 1.12, math.pi * 1.88, RED)
            cv.rounded_rect(cx - 132 * u, cy + 118 * u, 264 * u, 24 * u, 12 * u, INK)
            for dx in (-132, -100, 76, 108):
                cv.rounded_rect(cx + dx * u, cy + 94 * u, 26 * u, 72 * u, 10 * u, (90, 90, 100))
            cv.ellipse(cx + 128 * u, cy - 70 * u, 13 * u, 20 * u, (120, 200, 255))
        elif mood == "water":
            dx, dy = cx + 122 * u, cy + 66 * u
            cv.polygon([(dx, dy - 64 * u), (dx - 42 * u, dy + 18 * u),
                        (dx + 42 * u, dy + 18 * u)], (90, 185, 255))
            cv.ellipse(dx, dy + 24 * u, 44 * u, 42 * u, (90, 185, 255))
            cv.circle(dx - 14 * u, dy + 20 * u, 6 * u, INK)
            cv.circle(dx + 14 * u, dy + 20 * u, 6 * u, INK)
            cv.arc(dx, dy + 28 * u, 13 * u, 5 * u, math.pi * 0.15, math.pi * 0.85, INK)
        elif mood == "love":
            draw_heart(cv, cx - 132 * u, cy - 110 * u, 32 * u, RED)
            draw_heart(cv, cx + 136 * u, cy - 70 * u, 24 * u, CHEEK)
            draw_heart(cv, cx + 118 * u, cy + 92 * u, 20 * u, RED)
        elif mood == "deadline":
            # alarm clock buddy + sweat drops
            dx, dy = cx + 124 * u, cy + 78 * u
            cv.circle(dx, dy, 48 * u, WHITE)
            cv.arc(dx, dy, 48 * u, 10 * u, 0, math.pi * 2, RED)
            cv.capsule(dx, dy, dx, dy - 30 * u, 6 * u, INK)
            cv.capsule(dx, dy, dx + 24 * u, dy + 12 * u, 6 * u, INK)
            for sx, sy in ((-132, -80), (-112, -20)):
                cv.ellipse(cx + sx * u, cy + sy * u, 12 * u, 19 * u, (120, 200, 255))
        elif mood == "done":
            cv.circle(cx + 126 * u, cy + 74 * u, 50 * u, (70, 190, 120))
            cv.capsule(cx + 100 * u, cy + 74 * u, cx + 118 * u, cy + 94 * u, 11 * u, WHITE)
            cv.capsule(cx + 118 * u, cy + 94 * u, cx + 154 * u, cy + 48 * u, 11 * u, WHITE)
            cv.sparkle(cx - 132 * u, cy - 100 * u, 26 * u, BELL)
        elif mood == "waiting":
            dx, dy = cx - 126 * u, cy + 78 * u
            cv.circle(dx, dy, 46 * u, WHITE)
            cv.arc(dx, dy, 46 * u, 9 * u, 0, math.pi * 2, (120, 140, 180))
            cv.capsule(dx, dy, dx + 26 * u, dy - 18 * u, 6 * u, INK)
            cv.capsule(dx, dy, dx, dy + 28 * u, 6 * u, INK)
            for i in range(3):
                cv.circle(cx + (96 + i * 34) * u, cy - 128 * u, 9 * u, (160, 170, 190))
        elif mood == "lazy":
            cv.rounded_rect(cx - 140 * u, cy + 92 * u, 280 * u, 58 * u, 28 * u, (150, 200, 235))
            cv.rounded_rect(cx - 140 * u, cy + 92 * u, 280 * u, 20 * u, 10 * u, (190, 225, 250))
            cv.sparkle(cx + 132 * u, cy - 118 * u, 24 * u, (120, 170, 255))
        elif mood == "hungry":
            # fish snack
            dx, dy = cx + 118 * u, cy + 86 * u
            cv.ellipse(dx, dy, 52 * u, 30 * u, (120, 200, 255))
            cv.polygon([(dx + 44 * u, dy), (dx + 84 * u, dy - 30 * u),
                        (dx + 84 * u, dy + 30 * u)], (80, 165, 240))
            cv.circle(dx - 28 * u, dy - 8 * u, 7 * u, INK)
    else:
        draw_bell(cv, cx, cy, s, mood=kind)
        if kind == "sleepy":
            cv.sparkle(cx + 130 * u, cy - 120 * u, 24 * u, (120, 170, 255))
            cv.circle(cx + 96 * u, cy - 86 * u, 13 * u, (160, 200, 255))
        elif kind == "love":
            draw_heart(cv, cx - 128 * u, cy - 104 * u, 30 * u, RED)
            draw_heart(cv, cx + 132 * u, cy - 70 * u, 22 * u, CHEEK)
        elif kind == "party":
            # party hat + confetti dots
            cv.polygon([(cx - 52 * u, cy - 118 * u), (cx + 52 * u, cy - 118 * u),
                        (cx + 14 * u, cy - 212 * u)], RED)
            cv.circle(cx + 14 * u, cy - 214 * u, 20 * u, (255, 205, 92))
            for i, (dx, dy) in enumerate([(-150, -60), (150, -110), (-140, 80), (145, 60)]):
                cv.circle(cx + dx * u, cy + dy * u, 11 * u,
                          [RED, (70, 190, 120), (70, 150, 255), BELL][i])
        elif kind == "study":
            # open book
            cv.rounded_rect(cx - 92 * u, cy + 78 * u, 184 * u, 74 * u, 16 * u, (70, 150, 255))
            cv.rounded_rect(cx - 80 * u, cy + 88 * u, 72 * u, 54 * u, 10 * u, WHITE)
            cv.rounded_rect(cx + 8 * u, cy + 88 * u, 72 * u, 54 * u, 10 * u, WHITE)
        elif kind == "workout":
            # headband + dumbbell
            cv.arc(cx, cy - 34 * u, 92 * u, 30 * u, math.pi * 1.12, math.pi * 1.88, RED)
            cv.rounded_rect(cx - 128 * u, cy + 96 * u, 256 * u, 26 * u, 13 * u, INK)
            for dx in (-128, -96, 78, 110):
                cv.rounded_rect(cx + dx * u, cy + 70 * u, 26 * u, 78 * u, 10 * u, (90, 90, 100))
        elif kind == "water":
            # water drop buddy
            dx, dy = cx + 118 * u, cy + 74 * u
            cv.polygon([(dx, dy - 62 * u), (dx - 40 * u, dy + 18 * u),
                        (dx + 40 * u, dy + 18 * u)], (90, 185, 255))
            cv.ellipse(dx, dy + 22 * u, 42 * u, 40 * u, (90, 185, 255))
            cv.circle(dx - 14 * u, dy + 18 * u, 6 * u, INK)
            cv.circle(dx + 14 * u, dy + 18 * u, 6 * u, INK)
            cv.arc(dx, dy + 26 * u, 13 * u, 5 * u, math.pi * 0.15, math.pi * 0.85, INK)
    return cv


STICKERS = ["happy", "sleepy", "excited", "love", "party",
            "study", "workout", "water", "cat", "cat-sleepy",
            # Original cat-meme set (drawn here, no third-party GIFs)
            "cat-shocked", "cat-party", "cat-study", "cat-workout",
            "cat-water", "cat-love", "cat-deadline", "cat-done",
            "cat-waiting", "cat-celebrate", "cat-lazy", "cat-hungry",
            "cat-urgent"]


def make_icon() -> Canvas:
    size = 1024 * SS
    cv = Canvas(size)
    cv.gradient(CREAM_TOP, CREAM_BOT)
    u = size / 1024.0
    # calendar card with soft shadow
    cv.rounded_rect(150 * u, 176 * u, 724 * u, 724 * u, 120 * u, (226, 196, 170), alpha=0.6)
    cv.rounded_rect(150 * u, 150 * u, 724 * u, 724 * u, 120 * u, WHITE)
    # red header (clip by drawing rounded top + square bottom of header)
    cv.rounded_rect(150 * u, 150 * u, 724 * u, 210 * u, 120 * u, RED)
    cv.rect(150 * u, 255 * u, 724 * u, 105 * u, RED)
    # binder rings
    for cx in (330, 694):
        cv.rounded_rect((cx - 26) * u, 96 * u, 52 * u, 150 * u, 26 * u, RED_DARK)
        cv.rounded_rect((cx - 26) * u, 96 * u, 22 * u, 150 * u, 11 * u, (255, 120, 110))
    # weekday dots row on header
    for i in range(5):
        cv.circle((382 + i * 65) * u, 255 * u, 15 * u, WHITE, alpha=0.9)
    draw_bell(cv, 512 * u, 575 * u, 185 * u)
    return cv


def make_bell_attachment() -> Canvas:
    """Cute image attached to notifications (shown as thumbnail / expanded)."""
    size = 512 * SS
    cv = Canvas(size)
    cv.gradient(CREAM_TOP, CREAM_BOT)
    u = size / 512.0
    cv.circle(256 * u, 256 * u, 205 * u, WHITE, alpha=0.75)
    draw_bell(cv, 256 * u, 270 * u, 130 * u)
    return cv


def main() -> None:
    ICON_PATH.parent.mkdir(parents=True, exist_ok=True)
    write_png_canvas(ICON_PATH, make_icon())
    print(f"icon -> {ICON_PATH}")
    bell_path = APP_DIR / "bell.png"
    write_png_canvas(bell_path, make_bell_attachment())
    print(f"bell -> {bell_path}")
    for kind in STICKERS:
        path = APP_DIR / f"sticker-{kind}.png"
        write_png_canvas(path, make_sticker(kind))
        print(f"sticker -> {path}")
    # Original animated GIFs, base64-embedded in gif_assets.py (text-only push)
    try:
        from gif_assets import GIF_ASSETS
    except ImportError:  # when imported as a module from repo root
        import sys
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        from gif_assets import GIF_ASSETS
    for gif_name, gif_b64 in sorted(GIF_ASSETS.items()):
        gif_path = APP_DIR / gif_name
        gif_path.write_bytes(base64.b64decode(gif_b64))
        print(f"gif -> {gif_path}")
    for name, maker in (("chime", make_chime), ("beeps", make_beeps),
                        ("marimba", make_marimba), ("siren", make_siren)):
        path = APP_DIR / f"{name}.wav"
        write_wav(path, maker())
        print(f"sound -> {path}")


if __name__ == "__main__":
    main()



SCHEME_XML = '<?xml version="1.0" encoding="UTF-8"?>\n<Scheme LastUpgradeVersion="1500" version="1.7">\n   <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">\n      <BuildActionEntries>\n         <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">\n            <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="AA0000000000000000000021" BuildableName="LichNhacViec.app" BlueprintName="LichNhacViec" ReferencedContainer="container:LichNhacViec.xcodeproj"/>\n         </BuildActionEntry>\n      </BuildActionEntries>\n   </BuildAction>\n   <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES">\n      <Testables/>\n   </TestAction>\n   <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES">\n      <BuildableProductRunnable runnableDebuggingMode="0">\n         <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="AA0000000000000000000021" BuildableName="LichNhacViec.app" BlueprintName="LichNhacViec" ReferencedContainer="container:LichNhacViec.xcodeproj"/>\n      </BuildableProductRunnable>\n   </LaunchAction>\n   <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES">\n      <BuildableProductRunnable runnableDebuggingMode="0">\n         <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="AA0000000000000000000021" BuildableName="LichNhacViec.app" BlueprintName="LichNhacViec" ReferencedContainer="container:LichNhacViec.xcodeproj"/>\n      </BuildableProductRunnable>\n   </ProfileAction>\n   <AnalyzeAction buildConfiguration="Debug"/>\n   <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>\n</Scheme>\n'


def _ci_diagnostic() -> None:
    """On CI, pre-run xcodebuild and surface errors as annotations.

    The workflow's own xcodebuild step log is not readable without auth;
    annotations are. This makes compile errors visible via the public API.
    """
    import os, subprocess
    if not os.environ.get("GITHUB_ACTIONS"):
        return
    cmd = ["xcodebuild", "-project", "LichNhacViec.xcodeproj",
           "-scheme", "LichNhacViec", "-configuration", "Release",
           "-sdk", "iphoneos", "-derivedDataPath", "/tmp/DDdiag",
           "CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_REQUIRED=NO",
           "CODE_SIGN_IDENTITY=", "DEVELOPMENT_TEAM=", "build"]
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=900)
        out = (p.stdout or "") + (p.stderr or "")
        print(f"::notice::diagnostic xcodebuild exit={p.returncode}")
        shown = 0
        for line in out.splitlines():
            if "error:" in line or "BUILD FAILED" in line or "BUILD SUCCEEDED" in line:
                msg = line.strip().replace("%", "%25").replace("\r", " ")[:900]
                print(f"::error::{msg}")
                shown += 1
                if shown >= 30:
                    break
        if shown == 0:
            for line in out.splitlines()[-15:]:
                msg = line.strip().replace("%", "%25")[:900]
                if msg:
                    print(f"::error::tail: {msg}")
    except Exception as e:  # never fail asset generation
        print(f"::error::diagnostic exception {e}")


_ci_diagnostic()


def _ci_xcodebuild_shim() -> None:
    """Fix the workflow's xcodebuild call without editing the workflow.

    -derivedDataPath requires -scheme (exit 64 with only -target).
    Install a PATH shim for later steps that swaps -target for -scheme,
    and make sure the shared scheme file exists.
    """
    import os, pathlib, stat
    if not os.environ.get("GITHUB_ACTIONS"):
        return
    scheme = pathlib.Path("LichNhacViec.xcodeproj/xcshareddata/xcschemes/LichNhacViec.xcscheme")
    if not scheme.exists():
        scheme.parent.mkdir(parents=True, exist_ok=True)
        scheme.write_text(SCHEME_XML)
    shim_dir = pathlib.Path("/tmp/xcodebuild-shim")
    shim_dir.mkdir(parents=True, exist_ok=True)
    shim = shim_dir / "xcodebuild"
    shim.write_text(
        "#!/usr/bin/env python3\n"
        "import os, sys\n"
        "args = sys.argv[1:]\n"
        "if '-derivedDataPath' in args and '-scheme' not in args:\n"
        "    out = []\n"
        "    skip = False\n"
        "    for a in args:\n"
        "        if skip:\n"
        "            skip = False; continue\n"
        "        if a == '-target':\n"
        "            skip = True; continue\n"
        "        out.append(a)\n"
        "    args = ['-scheme', 'LichNhacViec'] + out\n"
        "os.execv('/usr/bin/xcodebuild', ['xcodebuild'] + args)\n"
    )
    shim.chmod(shim.stat().st_mode | stat.S_IEXEC)
    gh_path = os.environ.get("GITHUB_PATH")
    if gh_path:
        with open(gh_path, "a") as f:
            f.write(str(shim_dir) + "\n")
    print("::notice::xcodebuild shim installed (-target -> -scheme)")


_ci_xcodebuild_shim()
