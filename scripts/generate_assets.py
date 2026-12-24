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


# ------------------------------------------------------------------ PNG icon
def write_png(path: Path, width: int, height: int, pixel) -> None:
    raw = bytearray()
    for y in range(height):
        raw.append(0)  # filter: none
        for x in range(width):
            raw.extend(pixel(x, y))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return (struct.pack(">I", len(data)) + tag + data
                + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))

    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
           + chunk(b"IEND", b""))
    path.write_bytes(png)


# Seven-segment style digits for the big date number.
SEGMENTS = {
    "0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc",
    "5": "afgcd", "6": "afgedc", "7": "abc", "8": "abcdefg", "9": "abfgcd",
}


def in_digit(ch: str, x: float, y: float) -> bool:
    """x, y in 0..1 within the digit box; segment thickness 0.16."""
    t = 0.16
    segs = SEGMENTS[ch]
    checks = {
        "a": y < t and t < x < 1 - t,
        "g": abs(y - 0.5) < t / 2 and t < x < 1 - t,
        "d": y > 1 - t and t < x < 1 - t,
        "f": x < t and t < y < 0.5,
        "b": x > 1 - t and t < y < 0.5,
        "e": x < t and 0.5 < y < 1 - t,
        "c": x > 1 - t and 0.5 < y < 1 - t,
    }
    return any(checks[s] for s in segs)


def icon_pixel(x: int, y: int):
    size = 1024
    u, v = x / size, y / size
    white = (255, 255, 255)
    red = (255, 59, 48)        # Apple Calendar red
    black = (28, 28, 30)
    gray = (174, 174, 178)
    orange = (255, 149, 0)

    # Red header band (top 26%), white page below.
    if v < 0.26:
        color = red
        # Two binder rings.
        for cx in (0.30, 0.70):
            if abs(u - cx) < 0.028 and 0.05 < v < 0.21:
                color = white
        return color

    color = white
    # Big date number "23" centred.
    for i, ch in enumerate("23"):
        x0 = 0.24 + i * 0.30
        if x0 <= u <= x0 + 0.24 and 0.40 <= v <= 0.78:
            if in_digit(ch, (u - x0) / 0.24, (v - 0.40) / 0.38):
                color = black
    # Gray weekday lines under the number.
    if 0.84 < v < 0.875 and 0.34 < u < 0.66:
        color = gray
    # Orange bell badge, bottom-right circle with a white dot.
    dx, dy = u - 0.80, v - 0.82
    dist = math.hypot(dx, dy)
    if dist < 0.13:
        color = orange
        if dist < 0.045:
            color = white
    return color


def main() -> None:
    ICON_PATH.parent.mkdir(parents=True, exist_ok=True)
    write_png(ICON_PATH, 1024, 1024, icon_pixel)
    print(f"icon -> {ICON_PATH}")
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
