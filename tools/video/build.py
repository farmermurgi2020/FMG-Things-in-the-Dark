"""Puts the YouTube video together: intro + recording + end card, with the background music mixed under the voice.
Run scene.py render intro / end first.  py tools/video/build.py [mix | swap]     (mix = only the sound, swap = new sound into the finished video)
Music in content/Video/music: 1_* start, 2_* loop until the trapping part, 3_* from there to the end
(without a 3_ file the start music comes back)."""
import glob
import os
import subprocess
import sys
import wave
import numpy as np
from scene import INTRO, END, STATIC, WORK, ROOT

SR = 48000
VID = os.path.join(ROOT, "content", "Video")
SRC = os.path.join(VID, "FMG_ThingsInTheDark_Entity_001.mp4")
OUT = os.path.join(VID, "FMG_ThingsInTheDark_Entity_001_YouTube.mp4")
CUT_IN, CUT_OUT = 3.5, 949.6        # part of the recording used (first word at 5.7)
TALK, TRAP = 5.7, 583.0             # recording times: first word; "everything from this point onward is spoiler"
FIRST, LOUD, BED = -8.0, -15.0, -37.0            # music level in the (quiet) opening bars, alone, and under the voice (LUFS); the voice is about -20
USE = {3: 138}                      # seconds used of a track: number 3 has a big finish at 2:16, then a soft second piece
# swear words in the recording (start, end), covered with a short burst of static
SWEARS = ((172.31, 172.67), (336.72, 337.02), (338.50, 339.08), (397.25, 397.53), (398.57, 398.98), (456.82, 457.25),
          (465.40, 465.77), (678.35, 678.73))
at = lambda t: t - CUT_IN + INTRO   # recording time -> video time
MAIN_END = at(CUT_OUT)
TOTAL = MAIN_END + END


def load(f, *args):
    r = subprocess.run(["ffmpeg", "-v", "error", *args, "-i", f, "-vn", "-ac", "2", "-ar", str(SR), "-f", "f32le", "-"],
                       capture_output=True, check=True)
    return np.frombuffer(r.stdout, "f4").reshape(-1, 2).copy()


def lufs(f):
    e = subprocess.run(["ffmpeg", "-hide_banner", "-i", f, "-af", "ebur128", "-f", "null", "-"], capture_output=True, text=True).stderr
    return float(e.split("Integrated loudness:")[1].split("I:")[1].split("LUFS")[0])


def music(n):
    """A track at 0 LUFS reference, with the silence at both ends cut off."""
    f = sorted(glob.glob(os.path.join(VID, "music", f"{n}_*")))
    if not f:
        return None
    a = load(f[0])[:USE.get(n, 9999) * SR]
    loud = np.where(np.abs(a).max(axis=1) > 0.01)[0]
    print(f"music {n}: {os.path.basename(f[0])}, {(loud[-1] - loud[0]) / SR:.1f} s used, {lufs(f[0])} LUFS")
    return a[loud[0]:loud[-1]] * 10 ** (-lufs(f[0]) / 20)


def add(mix, a, t, fade_in, fade_out, until=None):
    """Lay a over the mix at t seconds, equal-power fades, cut at `until`."""
    a = a.copy()
    if until:
        a = a[:int((until - t) * SR)]
    for n, back in ((int(fade_in * SR), False), (int(fade_out * SR), True)):
        if n:
            r = np.sqrt(np.linspace(0, 1, n))[:, None]
            if back:
                a[-n:] *= r[::-1]
            else:
                a[:n] *= r
    i = int(t * SR)
    a = a[:len(mix) - i]
    mix[i:i + len(a)] += a


def censor(voice):
    rng = np.random.default_rng(1)
    for t0, t1 in SWEARS:
        i, j = int((t0 - CUT_IN) * SR), int((t1 - CUT_IN) * SR)
        n, e = j - i, int(0.008 * SR)
        edge = np.minimum(1, np.minimum(np.arange(n), np.arange(n)[::-1]) / e)
        hiss = rng.normal(0, 1, n + 8)
        hiss = np.convolve(hiss, [-0.25, 0.75, -0.25], "same")[:n]              # thinner, like a badly tuned TV
        crackle = 0.65 + 0.35 * rng.random(n // 480 + 1).repeat(480)[:n]
        voice[i:j] = voice[i:j] * (1 - edge)[:, None] + (hiss * crackle * edge * 0.12)[:, None]


def sound():
    n = int(TOTAL * SR)
    one, two, three = music(1), music(2), music(3)
    if three is None:
        print("no 3_ file: the start music stands in for the last part")
        three = one
    bed = np.zeros((n, 2), "f4")
    x = 3.0                                         # crossfade
    add(bed, one, 0.75, 0, x)                       # its first hit lands on the title slam (0.8 s)
    t, trap = 0.75 + len(one) / SR - x, at(TRAP)
    print(f"loop music from {t:.0f} s, trapping music from {trap:.0f} s, end card from {MAIN_END:.0f} s, total {TOTAL:.0f} s")
    while t < trap:
        add(bed, two, t, x, x, min(t + len(two) / SR, trap + x))
        t += len(two) / SR - x
    last = TOTAL - 0.4 - len(three) / SR            # the last round ends together with the video
    t = trap
    while t < last:
        add(bed, three, t, x, x, min(t + len(three) / SR, last + x))
        t += len(three) / SR - x
    add(bed, three, max(last, trap), x, 0.5)
    # level: loud on the title, slides down as the talking starts, back up for the end card
    talk = at(TALK)
    pts = [(0, FIRST), (talk - 1.0, FIRST), (talk + 3.5, BED), (MAIN_END - 2.0, BED), (MAIN_END + 1.5, LOUD), (TOTAL - 1.6, LOUD), (TOTAL, LOUD - 40)]
    db = np.interp(np.arange(n) / SR, *zip(*pts))
    bed *= (10 ** (db / 20))[:, None].astype("f4")

    voice = load(SRC, "-ss", str(CUT_IN), "-t", str(CUT_OUT - CUT_IN))
    censor(voice)
    add(bed, voice, INTRO, 0.05, 0.3)
    snd = os.path.join(ROOT, "FMGThingsInTheDark", "common", "media", "sound")
    glitch = load(os.path.join(snd, "tid_grab_glitch1.ogg"))[:int(1.1 * SR)] * 0.3
    for t in (INTRO - STATIC, MAIN_END - 0.25):
        add(bed, glitch, t, 0.05, 0.4)
    peak = np.abs(bed).max()
    over = np.abs(bed) > 0.89                       # soft knee, only touches peaks above -1 dB
    bed[over] = np.sign(bed[over]) * (0.89 + 0.1 * np.tanh((np.abs(bed[over]) - 0.89) / 0.1))
    print(f"peak before limiting {peak:.2f}, limited {over.any(axis=1).mean() * 100:.3f}% of the samples")
    w = wave.open(os.path.join(WORK, "mix.wav"), "wb")
    w.setnchannels(2), w.setsampwidth(2), w.setframerate(SR)
    w.writeframes((bed * 32767).astype("<i2").tobytes())
    w.close()


def join():
    f = (f"[1:v]trim=start={CUT_IN}:end={CUT_OUT},setpts=PTS-STARTPTS,fps=60,setsar=1,format=yuv420p[m];"
         "[0:v]setsar=1,format=yuv420p[i];[2:v]setsar=1,format=yuv420p[e];[i][m][e]concat=n=3:v=1[v]")
    p = lambda name: os.path.join(WORK, name)
    subprocess.run(["ffmpeg", "-hide_banner", "-v", "warning", "-stats", "-stats_period", "20", "-y", "-i", p("intro.mp4"), "-i", SRC, "-i", p("end.mp4"),
                    "-i", p("mix.wav"), "-filter_complex", f, "-map", "[v]", "-map", "3:a", "-c:v", "h264_nvenc", "-preset", "p5",
                    "-rc", "vbr", "-cq", "20", "-maxrate", "20M", "-bufsize", "40M", "-g", "120", "-force_key_frames", f"{INTRO},{MAIN_END}", "-colorspace", "bt709",
                    "-color_primaries", "bt709", "-color_trc", "bt709", "-c:a", "aac", "-b:a", "320k", "-movflags", "+faststart", OUT], check=True)
    print("written", OUT)


if __name__ == "__main__":
    sound()
    if "swap" in sys.argv:
        new = OUT[:-4] + "_new.mp4"
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", OUT, "-i", os.path.join(WORK, "mix.wav"), "-map", "0:v", "-map", "1:a",
                        "-c:v", "copy", "-c:a", "aac", "-b:a", "320k", "-movflags", "+faststart", new], check=True)
        os.replace(new, OUT)
        print("sound swapped in", OUT)
    elif "mix" not in sys.argv:
        join()
