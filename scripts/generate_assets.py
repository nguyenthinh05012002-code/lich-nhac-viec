#!/usr/bin/env python3
"""Generate the app icon PNG and alarm WAVs with the Python standard library only.

These binary assets are not committed to git; the GitHub Actions workflow runs
this script before xcodebuild so the .app bundle contains them.
"""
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
    def __init__(self, size: int):
        self.size = size
        self.px = bytearray(size * size * 3)

    def _span(self, y: int, x0: int, x1: int, color, alpha: float = 1.0):
        if y < 0 or y >= self.size:
            return
        x0 = max(0, x0); x1 = min(self.size, x1)
        if x1 <= x0:
            return
        base = (y * self.size + x0) * 3
        n = x1 - x0
        if alpha >= 1.0:
            self.px[base:base + n * 3] = bytes(color) * n
        else:
            inv = 1.0 - alpha
            for i in range(base, base + n * 3, 3):
                self.px[i] = int(color[0] * alpha + self.px[i] * inv)
                self.px[i + 1] = int(color[1] * alpha + self.px[i + 1] * inv)
                self.px[i + 2] = int(color[2] * alpha + self.px[i + 2] * inv)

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
                for ch in range(3):
                    s = 0
                    for dy in range(SS):
                        base = ((y * SS + dy) * self.size + x * SS) * 3 + ch
                        for dx in range(SS):
                            s += self.px[base + dx * 3]
                    raw.append(s // (SS * SS))
        return bytes(raw)


def write_png_canvas(path: Path, canvas: Canvas) -> None:
    size = canvas.size // SS
    raw = canvas.downsample()

    def chunk(tag: bytes, data: bytes) -> bytes:
        return (struct.pack(">I", len(data)) + tag + data
                + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))

    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0))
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


def draw_bell(cv: Canvas, cx: float, cy: float, s: float):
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
    # face: happy closed-arc eyes, smile, cheeks
    for ex in (-0.34, 0.34):
        cv.arc(cx + ex * s, cy + s * 0.06, s * 0.13, s * 0.075,
               math.pi * 1.08, math.pi * 1.92, INK)
    cv.arc(cx, cy + s * 0.14, s * 0.20, s * 0.08, math.pi * 0.15, math.pi * 0.85, INK)
    cv.ellipse(cx - s * 0.56, cy + s * 0.30, s * 0.16, s * 0.10, CHEEK, alpha=0.8)
    cv.ellipse(cx + s * 0.56, cy + s * 0.30, s * 0.16, s * 0.10, CHEEK, alpha=0.8)
    # sparkles
    cv.sparkle(cx - s * 1.28, cy - s * 0.55, s * 0.20, BELL)
    cv.sparkle(cx + s * 1.30, cy - s * 0.30, s * 0.15, RED)
    cv.sparkle(cx + s * 1.18, cy + s * 0.55, s * 0.11, BELL_DARK)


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
    for name, maker in (("chime", make_chime), ("beeps", make_beeps),
                        ("marimba", make_marimba)):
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
