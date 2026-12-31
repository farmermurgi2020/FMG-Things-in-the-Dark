"""Entity 002 video: the clips before the talking. Two pieces, cut on the bars of the music (6 s each, counted from the start of the video):
  cold.mp4     0 to CARD0, the knocks        montage.mp4   CARD1 to TALK0, the chase, the climb and so on
Every clip is cropped so that the chat window, the admin panel and the chicken stay out of the picture.   py tools/video/montage.py"""
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
WORK = os.path.join(ROOT, "content", "Video", "work2")
SRC = os.path.join(ROOT, "content", "Video", "FMG_ThingsInTheDark_Entity_002.mp4")
CARD0, CARD1, TALK0 = 7.2, 20.0, 62.8
# (start in the recording, seconds in the video, speed, crop width, crop left, crop top, gamma)
COLD = [(481.5, 4.0, 1, 1120, 480, 20, 1.15), (669.7, 3.2, 0.5, 1120, 320, 100, 1.15)]
CLIPS = [
    (670.9, 3.0, 1, 960, 320, 240, 1.3),      # the garage door opens, there it stands
    (789.0, 3.0, 1, 960, 480, 200, 1.1),      # the mirror
    (814.0, 3.0, 1, 960, 830, 190, 1.6),      # a copy of you
    (845.0, 3.0, 1, 1200, 520, 50, 1.6),      # it shoots back
    (940.0, 3.0, 1, 864, 800, 240, 1.7),      # it runs at you
    (965.7, 3.0, 1, 960, 480, 230, 1.2),      # changes and leaps
    (1660.6, 3.0, 1, 832, 664, 400, 1.2),     # kicked off
    (1012.5, 3.0, 1, 800, 680, 460, 1.2),     # the choke
    (2645.0, 2.4, 1.5, 960, 640, 110, 1.6),    # runs through the street
    (2653.0, 3.0, 3, 960, 720, 100, 1.7),     # up the hotel
    (2666.5, 3.4, 2, 960, 720, 0, 1.7),       # and in through the window
    (1116.6, 2.3, 1, 1280, 300, 10, 1.4),     # your own body comes after you
    (1457.9, 2.0, 1, 1280, 320, 5, 1.4),      # fire
    (1676.6, 1.5, 1, 960, 540, 200, 1.2),     # black smoke
    (2364.3, 4.2, 1, 800, 430, 230, 1.3),     # it laughs
]


def cut(job):
    i, name, (t, d, speed, w, x, y, gamma) = job
    out = os.path.join(WORK, f"m_{name}{i:02d}.mp4")
    h = w * 9 // 16
    flash = "" if name == "cold" else ",fade=t=in:color=white:d=0.12"
    vf = (f"crop={w}:{h}:{x}:{y},setpts=(PTS-STARTPTS)/{speed},fps=60,scale=1920:1080:flags=lanczos,"
          f"eq=gamma={gamma}:contrast=1.08:saturation=1.1,vignette=PI/6{flash},setsar=1,format=yuv420p")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", str(t), "-t", str(d * speed + 0.3), "-i", SRC, "-an", "-vf", vf, "-frames:v", str(round(d * 60)),
                    "-c:v", "h264_nvenc", "-preset", "p5", "-cq", "15", "-g", "30", out], check=True)
    return out


def static_end(f, seconds=0.5):
    """The last half second goes under in static, as at the end of the title card."""
    from scene import static
    size = 1920 * 1080 * 3
    r = subprocess.Popen(["ffmpeg", "-v", "error", "-i", f, "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], stdout=subprocess.PIPE)
    new = f[:-4] + "s.mp4"
    w = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "1920x1080", "-r", "60", "-i", "-", "-vf",
                          "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p", "-c:v", "h264_nvenc", "-preset", "p5", "-cq", "15", "-g", "30", new],
                         stdin=subprocess.PIPE)
    n = round(CLIPS[-1][1] * 60)
    for i in range(n):
        b = r.stdout.read(size)
        k = (i - (n - seconds * 60)) / (seconds * 60)
        if k > 0:
            a = np.frombuffer(b, "uint8").reshape(1080, 1920, 3).astype(float)
            b = np.clip(static(a, k, i // 2), 0, 255).astype("uint8").tobytes()
        w.stdin.write(b)
    w.stdin.close()
    if w.wait() or r.wait():
        sys.exit("ffmpeg failed")
    return new


def main():
    for name, clips in (("cold", COLD), ("montage", CLIPS)):
        want = CARD0 if name == "cold" else TALK0 - CARD1
        assert abs(sum(c[1] for c in clips) - want) < 0.001, (name, sum(c[1] for c in clips), want)
        with ThreadPoolExecutor(3) as p:
            files = list(p.map(cut, [(i, name, c) for i, c in enumerate(clips)]))
        if name == "montage":
            files[-1] = static_end(files[-1])
        lst = os.path.join(WORK, name + ".txt")
        with open(lst, "w") as f:
            f.writelines(f"file '{os.path.basename(x)}'\n" for x in files)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "concat", "-safe", "0", "-i", lst, "-c", "copy", os.path.join(WORK, name + ".mp4")], check=True)
        print("written", name, want, "s")


if __name__ == "__main__":
    main()
