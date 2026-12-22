#!/usr/bin/env python3
"""Loudness of the sound effects: one rule for every file.

Each effect family (the base file and its pitched copies) gets one gain so that its peak is at most
PEAK dBFS and its mean level at most MEAN dB, whichever comes first. Three effects can start within a
few milliseconds on a triple, so no single file may sit at 0 dBFS.

  python3 tools/level_sfx.py          check only (exit 1 when a file is off by more than 0.6 dB)
  python3 tools/level_sfx.py --fix    rewrite the files in place (16-bit PCM .caf, same format)
"""
import glob
import os
import re
import subprocess
import sys

DIR = os.path.join(os.path.dirname(__file__), "..", "HushHoard", "Resources", "Audio")
PEAK, MEAN, TOL = -3.0, -19.0, 0.6


def levels(path):
    out = subprocess.run(["ffmpeg", "-hide_banner", "-i", path, "-af", "volumedetect", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    return (float(re.search(r"mean_volume: ([-0-9.]+)", out).group(1)),
            float(re.search(r"max_volume: ([-0-9.]+)", out).group(1)))


def main():
    fix = "--fix" in sys.argv
    bad = 0
    for base in sorted(glob.glob(os.path.join(DIR, "sfx_*.caf"))):
        if re.search(r"_p\d+\.caf$", base):
            continue
        mean, peak = levels(base)
        gain = min(PEAK - peak, MEAN - mean)
        family = [base] + sorted(glob.glob(base[:-4] + "_p*.caf"))
        state = "ok" if gain <= TOL and (gain >= -TOL) else "off"
        # Quiet long sounds whose peak is already at the ceiling are fine: only "too loud" or "can be louder" counts.
        print(f"{os.path.basename(base):24s} mean {mean:6.1f} peak {peak:5.1f} gain {gain:+5.1f} dB  {state}  ({len(family)} files)")
        if state == "off":
            bad += 1
            if fix:
                for f in family:
                    tmp = f + ".tmp.caf"
                    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", f, "-af", f"volume={gain:.2f}dB",
                                    "-c:a", "pcm_s16le", tmp], check=True)
                    os.replace(tmp, f)
    if fix:
        print(f"levelled {bad} families")
        return 0
    print(f"sound levels: {bad} families off")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
