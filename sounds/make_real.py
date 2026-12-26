"""Cuts the game's sounds out of recordings and ready-made sounds (see CREDITS.md). Each sound comes from one
recording: it is trimmed, filtered where the microphone picked up rumble or hiss, and set to the
loudness its place in the game needs. Nothing is mixed together.

    python3 sounds/make_real.py <folder with the recordings, named by their freesound number> <out>

Needs numpy and ffmpeg.
"""
import glob
import subprocess
import sys
import wave

import numpy as np

RATE = 44100

# name: (recording, from, to, options), times in seconds.
#   low, high: filters off everything below / above, in Hz
#   shelf: (Hz, dB) turns everything above up or down
#   loop: seconds that the end is faded into the start; without it the sound fades out over `fade`
#   speeds: a loop of several rounds of the recording, each a little faster or slower, so it repeats less plainly
#   loud: loudness in dB, as measured by loudness()
SOUNDS = {
	"railgun": (162260, 0.0, 2.6, {"loud": -10.0, "low": 25}),
	"strain": (556714, 0.25, 3.2, {"loop": 0.7, "speeds": [1.0, 0.94, 1.04, 0.97], "loud": -20.0, "low": 40}),
	"hit1": (209772, 0.0, 1.5, {"loud": -13.5}),
	"hammer1": (784156, 0.0, 0.6, {"loud": -13.0}),
	"hammer2": (386129, 0.0, 1.5, {"loud": -13.0, "shelf": (1800, -14)}),
	"snap1": (40158, 0.46, 3.6, {"loud": -11.5}),
	"rock": (385938, 0.13, 0.75, {"loud": -14.0}),
	"glass": (613879, 0.0, 2.29, {"loud": -14.0, "shelf": (4000, -3)}),
	"blast": (734094, 0.0, 4.5, {"loud": -9.5}),
	"blast_big": (394127, 0.0, 4.08, {"loud": -11.0, "low": 25}),
	"cabin": (398851, 4.0, 34.0, {"loop": 4.0, "loud": -25.0, "low": 40, "high": 2500, "even": 0.7}),
	"laser": (584191, 0.0, 2.0, {"loop": 0.15, "loud": -24.5, "low": 30}),
	"sizzle": (395889, 1.6, 11.0, {"loop": 1.0, "loud": -21.0}),
	"weld": (496210, 1.0, 10.8, {"loop": 1.0, "loud": -21.5, "low": 60}),
	"grind": (501172, 6.5, 17.5, {"loop": 1.0, "loud": -20.5, "low": 90, "shelf": (5000, -5), "even": 0.5}),
	"grind_idle": (347446, 1.7, 4.8, {"loop": 0.6, "speeds": [1.0, 0.98, 1.02], "loud": -28.0, "low": 90, "shelf": (5000, -6), "even": 0.7}),
	"step1": (834029, 0.58, 1.0, {"loud": -24.0}),
	"step2": (834029, 1.08, 1.4, {"loud": -24.0}),
	"step3": (834029, 1.58, 2.0, {"loud": -24.0}),
	"place": (509112, 1.03, 1.55, {"loud": -21.0}),
	"remove": (509112, 0.13, 0.65, {"loud": -20.0}),
	"tick": (238290, 0.0, 0.16, {"loud": -27.0, "shelf": (5000, -5)}),
	"cash": (202531, 0.88, 2.32, {"loud": -21.0, "low": 60}),
	"release": (123253, 2.1, 4.1, {"loud": -15.0, "low": 60}),
	"hose": (123253, 0.0, 2.1, {"loud": -17.0, "low": 30, "fade": 0.3}),
	"joint1": (404049, 0.0, 0.4, {"loud": -20.0}),
}


def load(path):
	raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
			capture_output=True, check=True).stdout
	return np.frombuffer(raw, np.float32).astype(float)


def shaped(x, gain):
	"""x with each frequency multiplied by gain(hz)."""
	n = len(x) + RATE // 4 # room, so that nothing wraps around
	return np.fft.irfft(np.fft.rfft(x, n) * gain(np.fft.rfftfreq(n, 1 / RATE)), n)[:len(x)]


def heard(f):
	"""How well the ear hears each frequency (A-weighting, softened by half below 1 kHz: headphones)."""
	f = np.maximum(f, 1.0)
	a = 12194**2 * f**4 / ((f**2 + 20.6**2) * np.sqrt((f**2 + 107.7**2) * (f**2 + 737.9**2)) * (f**2 + 12194**2)) * 1.2589
	return np.where(f < 1000, np.sqrt(a), a)


def loudness(x, loop=False):
	"""dB: the average of a loop, or the loudest 0.1 s of anything else."""
	p = shaped(x, heard)**2
	if loop:
		return 10 * np.log10(p.mean() + 1e-12)
	size = RATE // 10
	total = np.cumsum(np.concatenate([[0.0], p, np.zeros(size)]))
	return 10 * np.log10((total[size:] - total[:-size]).max() / size + 1e-12)


def filtered(x, o):
	def gain(f):
		g = np.ones_like(f)
		if "low" in o:
			g *= 1 / np.sqrt(1 + (o["low"] / np.maximum(f, 0.1))**6)
		if "high" in o:
			g *= 1 / np.sqrt(1 + (f / o["high"])**4)
		if "shelf" in o:
			at, db = o["shelf"]
			g *= 10**(db / 20 / (1 + (at / np.maximum(f, 0.1))**3))
		return g
	return shaped(x, gain)


def evened(x, share):
	"""Takes slow swells out of a loop, so that only the game changes how loud it is."""
	size = RATE
	pad = np.pad(x**2, size, mode="reflect")
	window = np.hanning(size)
	n = len(pad) + size
	level = np.sqrt(np.maximum(np.fft.irfft(np.fft.rfft(pad, n) * np.fft.rfft(window / window.sum(), n), n), 1e-12))
	level = level[size + size // 2:][:len(x)]
	return x * (np.sqrt((x**2).mean()) / level)**share


def rounds(x, speeds, fade):
	"""x once at each speed, one fading into the next and the last into the first."""
	each = [np.interp(np.arange(0, len(x) - 1, speed), np.arange(len(x)), x) for speed in speeds]
	t = np.linspace(0, np.pi / 2, fade)
	out = np.zeros(sum(len(part) - fade for part in each))
	at = 0
	for part in each:
		part[:fade] *= np.sin(t)
		part[-fade:] *= np.cos(t)
		np.add.at(out, np.arange(at, at + len(part)) % len(out), part)
		at += len(part) - fade
	return out


def make(x, o):
	x = filtered(x - x.mean(), o)
	if "speeds" in o:
		x = rounds(x, o["speeds"], int(o["loop"] * RATE))
	elif "loop" in o:
		if "even" in o:
			x = evened(x, o["even"])
		n = int(o["loop"] * RATE)
		t = np.linspace(0, np.pi / 2, n)
		x = np.concatenate([x[-n:] * np.cos(t) + x[:n] * np.sin(t), x[n:-n]])
	else:
		n = 40
		x[:n] *= np.linspace(0, 1, n)
		n = int(min(o.get("fade", 0.6), len(x) / RATE / 2) * RATE)
		x[-n:] *= np.cos(np.linspace(0, np.pi / 2, n))**2
	for _ in range(4): # the limit below takes a little loudness away
		x = x * 10**((o["loud"] - loudness(x, "loop" in o)) / 20)
		over = np.abs(x) > 0.7
		x[over] = np.sign(x[over]) * (0.7 + 0.25 * np.tanh((np.abs(x[over]) - 0.7) / 0.25))
	return x


def main():
	source, out = sys.argv[1:3]
	only = sys.argv[3:]
	for name, (number, start, end, o) in SOUNDS.items():
		if only and name not in only:
			continue
		x = load(glob.glob(f"{source}/{number}.*")[0])
		x = make(x[int(start * RATE):int(end * RATE) or None], o)
		with wave.open(f"{out}/{name}.wav", "wb") as f:
			f.setparams((1, 2, RATE, 0, "NONE", ""))
			f.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
	main()
