"""Generate the original brook ambience asset using NumPy and SoundFile."""
from pathlib import Path

import numpy as np
import soundfile


RATE = 32_000
DURATION = 24
FRAMES = RATE * DURATION
rng = np.random.default_rng(328152)
frequencies = np.fft.rfftfreq(FRAMES, 1 / RATE)


def shaped_noise(low, high):
    # Filtering a complete period in the frequency domain retains continuity at its seam.
    spectrum = np.fft.rfft(rng.standard_normal(FRAMES))
    highpass = frequencies / np.sqrt(frequencies**2 + low**2)
    lowpass = 1 / np.sqrt(1 + (frequencies / high)**6)
    wave = np.fft.irfft(spectrum * highpass**2 * lowpass, n=FRAMES)
    return wave / np.std(wave)


time = np.arange(FRAMES) / RATE
flow = 0.92 + 0.08 * np.sin(2 * np.pi * 7 / DURATION * time)
flow += 0.035 * np.sin(2 * np.pi * 29 / DURATION * time + 1.1)
water = 0.46 * shaped_noise(110, 620) + 0.28 * shaped_noise(680, 3400)
stereo = np.column_stack([
    flow * (water + 0.24 * shaped_noise(720, 3900)),
    flow * (water + 0.24 * shaped_noise(720, 3900)),
])

# Layer quick, irregular gurgles over the flowing bed.
for _ in range(440):
    start = rng.integers(FRAMES)
    duration = rng.uniform(0.018, 0.085)
    local = np.arange(round(duration * RATE)) / RATE
    pitch = rng.uniform(260, 1620)
    drift = rng.uniform(3000, 14_000)
    phase = 2 * np.pi * (pitch * local + 0.5 * drift * local**2)
    attack = np.minimum(local / 0.003, 1)
    decay = np.exp(-5.0 * local / duration)
    pan = rng.uniform(0.18, 0.82)
    amount = rng.uniform(0.18, 1.12)
    pulse = amount * (np.sin(phase) + 0.12 * np.sin(2.5 * phase)) * attack * decay
    pulse *= np.clip((duration - local) / 0.004, 0, 1)
    indices = (start + np.arange(len(local))) % FRAMES
    stereo[indices] += pulse[:, None] * np.array([np.sqrt(1 - pan), np.sqrt(pan)])

stereo -= stereo.mean(axis=0)
stereo *= 0.79 / np.max(np.abs(stereo))
target = Path(__file__).resolve().parents[1] / "audio" / "brook.ogg"
target.parent.mkdir(parents=True, exist_ok=True)
with soundfile.SoundFile(target, 'w', RATE, 2, format='OGG', subtype='VORBIS') as stream:
    for start in range(0, len(stereo), 4096):
        stream.write(stereo[start:start + 4096].astype(np.float32))
encoded, rate = soundfile.read(target, always_2d=True)
rms = np.sqrt(np.mean(encoded**2))
peak = np.max(np.abs(encoded))
seam = np.max(np.abs(encoded[-1] - encoded[0]))
steps = np.max(np.abs(np.diff(encoded, axis=0)), axis=1)
print(f"{len(encoded) / rate:.2f}s {rate}Hz stereo; RMS {20*np.log10(rms):.1f} dBFS; "
      f"peak {20*np.log10(peak):.1f} dBFS; seam step {seam:.4f}, "
      f"99th-percentile within-track step {np.quantile(steps, .99):.4f}")
if seam > np.quantile(steps, .99) or peak >= 1:
    raise SystemExit("Encoded track failed level or seam check")
