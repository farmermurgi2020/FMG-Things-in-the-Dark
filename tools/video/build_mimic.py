"""Puts the Entity 002 video together: knocks, title card, clips, recording, end card, with music, sounds and static over the swear words.
First: VIDEO_WORK=work2 py tools/video/scene.py render intro2 (and end), py tools/video/montage.py
  py tools/video/build_mimic.py sound     work2/mix.wav
  py tools/video/build_mimic.py picture   work2/picture.mp4 (three parts at the same time)
  py tools/video/build_mimic.py join      the finished video"""
import glob
import os
import subprocess
import sys
import wave
import numpy as np

os.environ["VIDEO_WORK"] = "work2"
import build as B                                                  # noqa: E402
from montage import CARD0, CARD1, TALK0, SRC, WORK                 # noqa: E402
from scene import END, STATIC, ROOT                                # noqa: E402

SR = B.SR
OUT = os.path.join(B.VID, "FMG_ThingsInTheDark_Entity_002_YouTube.mp4")
SND = os.path.join(ROOT, "FMGThingsInTheDark", "common", "media", "sound")
CUT_IN, CUT_OUT = 0.6, 2730.6                                      # part of the recording used
at = lambda t: t - CUT_IN + TALK0                                  # recording time -> video time
MAIN_END = at(CUT_OUT)
TOTAL = MAIN_END + END
B.CUT_IN = CUT_IN
B.SWEARS = ((373.86, 374.14), (417.89, 418.16), (661.47, 661.70), (682.12, 682.44), (689.70, 689.97), (790.33, 790.53), (832.76, 832.95),
            (910.38, 910.75), (939.50, 939.72), (941.77, 942.05), (966.63, 966.90), (1016.08, 1016.38), (1096.08, 1096.27), (1394.75, 1395.05),
            (1686.76, 1687.02), (2292.24, 2292.54), (2308.35, 2308.55), (2364.27, 2364.52), (2381.52, 2381.85), (2394.38, 2394.58))
# Haunted (4): quiet, first big hit at 72.18 s, last one at 144.9 s, bars of 6 s. Three bars are left out so that the last hit ends the clips.
M4, SKIP_FROM, SKIP_TO, LAST = 64.18, 108.16, 126.16, 144.9
# music under the talking: recording time, track, level in LUFS (the voice is about -18)
BEDS = ((5, 6, -36), (339, 5, -35), (800, 7, -33), (1050, 6, -36), (1294, 5, -36), (1400, 7, -34), (1520, 6, -36), (1640, 7, -33), (1700, 6, -37),
        (1965, 5, -37), (2340, 7, -34), (2440, 6, -36), (2515, 5, -35), (2628, 7, -31), (2690, 6, -36))
QUIET = ((477, 491), (643, 652), (668, 684), (744, 800), (2360, 2370))     # knocks, laughs and mirrors are heard here: music 14 dB down
SFX = (("knocklaugh", 4.3, .35), ("change", 14.1, .5), ("laugh", 14.85, .8), ("wail", 22.6, .4), ("run", 32.0, .5), ("change", 35.0, .5),
       ("leap", 37.0, .7), ("kicked", 39.0, .7), ("choke", 41.0, .7), ("run", 44.0, .6), ("change", 57.0, .5), ("mirrorlaugh", 58.6, .9))


def gain(track):
    f = glob.glob(os.path.join(B.VID, "music", f"{track}_*"))[0]
    e = subprocess.run(["ffmpeg", "-hide_banner", "-i", f, "-vn", "-af", "ebur128", "-f", "null", "-"], capture_output=True).stderr.decode("utf8", "ignore")
    return B.load(f), float(e.split("Integrated loudness:")[1].split("I:")[1].split("LUFS")[0])


def knock():
    """One slow, heavy knock on wood."""
    t = np.arange(int(0.5 * SR)) / SR
    rng = np.random.default_rng(3)
    a = np.sin(2 * np.pi * (70 * t + 25 * (1 - np.exp(-t * 40)) / 40)) * np.exp(-t * 16) + 0.5 * np.sin(2 * np.pi * 182 * t) * np.exp(-t * 32)
    click = np.convolve(rng.normal(0, 1, len(t)), np.ones(24) / 24, "same") * np.exp(-t * 90)
    a = (a + 1.6 * click) * np.minimum(1, t / 0.002)
    for d, k in ((0.043, .28), (0.091, .18), (0.17, .1)):              # the empty garage
        i = int(d * SR)
        a[i:] += k * a[:-i].copy()
    return np.repeat((a / np.abs(a).max())[:, None], 2, 1).astype("f4")


def sound():
    n = int(TOTAL * SR)
    mix = np.zeros((n, 2), "f4")
    tracks = {k: gain(k) for k in (4, 5, 6, 7)}
    four, loud = tracks[4]
    four = four * 10 ** ((-13.5 - loud) / 20)
    sec = lambda a, t0, t1: a[int(t0 * SR):int(t1 * SR)].copy()

    # the opening
    slam = 72.18 - M4
    a = sec(four, M4, SKIP_FROM + 0.02)
    k = np.arange(len(a)) / SR
    a *= (10 ** (np.interp(k, [0, slam - 0.3, slam - 0.05], [9, 9, 0]) / 20))[:, None].astype("f4")      # the quiet bars before the hit
    B.add(mix, a, 0, 0.5, 0.04)
    t = SKIP_FROM - M4
    b = sec(four, SKIP_TO - 0.02, 160)
    B.add(mix, b, t - 0.02, 0.04, 9)
    print(f"slam at {slam:.2f} s, last hit at {t + LAST - SKIP_TO:.2f} s, talking from {TALK0} s")
    for name, when, level in SFX:
        s = B.load(os.path.join(SND, f"tid_mimicprobe_{name}.ogg"))
        s = s[:int(min(5, TALK0 - 0.2 - when) * SR)]
        B.add(mix, s * (level * .6 / np.abs(s).max()), when, 0.02, 0.5)
    hit = knock()
    for when in (1.0, 1.9, 2.8):
        B.add(mix, hit * 0.75, when, 0, 0.1)

    # under the talking
    pos = {5: 0.0, 6: 0.0, 7: 0.0}
    x = 4.0
    for i, (t0, tr, level) in enumerate(BEDS):
        end = at(BEDS[i + 1][0]) if i + 1 < len(BEDS) else MAIN_END - 1
        a, l = tracks[tr]
        g = 10 ** ((level - l) / 20)
        length = len(a) / SR - 1.5
        t = at(t0)
        while t < end - 0.01:
            if length - pos[tr] < 12:
                pos[tr] = 0.0
            d = min(length - pos[tr], end + x - t)
            if d < 2 * x + 1:                                   # too short a piece for two fades
                d = end + x - t
                pos[tr] = 0.0
            piece = sec(a, pos[tr], pos[tr] + d) * g
            when = np.arange(len(piece)) / SR + t
            for q0, q1 in QUIET:
                if at(q0) < t + d and at(q1) > t:
                    piece *= (10 ** (np.interp(when, [at(q0) - 1.5, at(q0), at(q1), at(q1) + 2.5], [0, -14, -14, 0]) / 20))[:, None].astype("f4")
            B.add(mix, piece, t, min(x, d / 3), min(x, d / 3))
            pos[tr] += d - x
            t += d - x
    # the end card: the last three bars, ending on the last hit
    B.add(mix, sec(four, SKIP_TO - 0.02, SKIP_TO + END - 0.1), MAIN_END, 0.04, 1.0)

    voice = B.load(SRC, "-ss", str(CUT_IN), "-t", str(CUT_OUT - CUT_IN))
    B.censor(voice)
    i = int(TALK0 * SR)
    voice = voice[:n - i]
    e = int(0.05 * SR)
    voice[:e] *= np.linspace(0, 1, e)[:, None].astype("f4")
    voice[-SR // 3:] *= np.linspace(1, 0, SR // 3)[:, None].astype("f4")
    mix[i:i + len(voice)] += voice
    del voice
    glitch = B.load(os.path.join(SND, "tid_grab_glitch1.ogg"))[:int(1.1 * SR)] * 0.3
    for t in (CARD1 - STATIC, TALK0 - 0.5, MAIN_END - 0.25):
        B.add(mix, glitch, t, 0.05, 0.4)
    over = np.abs(mix) > 0.89
    print(f"peak before limiting {np.abs(mix).max():.2f}, limited {over.any(axis=1).mean() * 100:.3f}% of the samples")
    mix[over] = np.sign(mix[over]) * (0.89 + 0.1 * np.tanh((np.abs(mix[over]) - 0.89) / 0.1))
    with wave.open(os.path.join(WORK, "mix.wav"), "wb") as w:
        w.setnchannels(2), w.setsampwidth(2), w.setframerate(SR)
        for i in range(0, n, 60 * SR):
            w.writeframes((mix[i:i + 60 * SR] * 32767).astype("<i2").tobytes())
    print(f"written mix.wav, {TOTAL:.1f} s")


ENC = ["-c:v", "h264_nvenc", "-preset", "p5", "-rc", "vbr", "-cq", "21", "-maxrate", "20M", "-bufsize", "40M", "-g", "120", "-bf", "2", "-r", "60",
       "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-video_track_timescale", "15360"]


def picture():
    p = lambda name: os.path.join(WORK, name)
    half = round((CUT_OUT - CUT_IN) / 2)
    norm = "fps=60,setsar=1,format=yuv420p"
    jobs = [["-i", p("cold.mp4"), "-i", p("intro2.mp4"), "-i", p("montage.mp4"), "-filter_complex",
             f"[0:v]{norm}[a];[1:v]{norm}[b];[2:v]{norm}[c];[a][b][c]concat=n=3:v=1[v]", "-map", "[v]", "-frames:v", str(round(TALK0 * 60))],
            ["-ss", str(CUT_IN), "-i", SRC, "-an", "-vf", norm, "-frames:v", str(half * 60)],
            ["-ss", str(CUT_IN + half), "-i", SRC, "-an", "-vf", norm, "-frames:v", str(round((CUT_OUT - CUT_IN - half) * 60))],
            ["-i", p("end.mp4"), "-vf", norm, "-frames:v", str(round(END * 60))]]
    ps = [subprocess.Popen(["ffmpeg", "-hide_banner", "-v", "error", "-progress", p(f"part{i}.log"), "-y", *j, *ENC, p(f"part{i}.mp4")]) for i, j in enumerate(jobs)]
    if any([q.wait() for q in ps]):
        sys.exit("ffmpeg failed")
    with open(p("parts.txt"), "w") as f:
        f.writelines(f"file 'part{i}.mp4'\n" for i in range(len(jobs)))
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "concat", "-safe", "0", "-i", p("parts.txt"), "-c", "copy", p("picture.mp4")], check=True)
    print("written picture.mp4")


def join():
    p = lambda name: os.path.join(WORK, name)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", p("picture.mp4"), "-i", p("mix.wav"), "-map", "0:v", "-map", "1:a", "-c:v", "copy",
                    "-c:a", "aac", "-b:a", "320k", "-movflags", "+faststart", OUT], check=True)
    print("written", OUT)


if __name__ == "__main__":
    {"sound": sound, "picture": picture, "join": join}[sys.argv[1]]()
