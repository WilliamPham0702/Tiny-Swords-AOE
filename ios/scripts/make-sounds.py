#!/usr/bin/env python3
"""Tạo âm thanh game (tổng hợp bằng số, không dùng file của ai nên không lo bản quyền).

Chạy: python3 ios/scripts/make-sounds.py  -> ghi các file .wav vào ios/Sounds/.
Muốn thay bằng âm thanh thật: chép file .wav cùng tên đè lên (giữ tên file).
"""
import os, wave
import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), '..', 'Sounds')
rng = np.random.default_rng(7)


def t(sec):
    return np.arange(int(SR * sec)) / SR


def env(n, attack=0.005, decay=0.2):
    x = np.arange(n) / SR
    a = np.clip(x / max(attack, 1e-4), 0, 1)
    return a * np.exp(-x / max(decay, 1e-4))


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def noise(sec):
    return rng.uniform(-1, 1, int(SR * sec))


def tone(freq, sec, wave_='sine'):
    tt = t(sec)
    ph = 2 * np.pi * np.cumsum(np.broadcast_to(freq, tt.shape)) / SR
    if wave_ == 'saw':
        return 2 * ((ph / (2 * np.pi)) % 1) - 1
    if wave_ == 'square':
        return np.sign(np.sin(ph))
    return np.sin(ph)


def pad(x, sec):
    n = int(SR * sec)
    return np.concatenate([x, np.zeros(max(0, n - len(x)))])[:max(n, len(x))]


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def save(name, x, gain=0.8):
    x = np.asarray(x, dtype=float)
    peak = np.max(np.abs(x)) or 1
    x = x / peak * gain
    # Vào ra êm (không lách cách).
    f = min(len(x) // 10, int(SR * 0.004))
    if f > 0:
        x[:f] *= np.linspace(0, 1, f)
        x[-f:] *= np.linspace(1, 0, f)
    data = (x * 32767).astype('<i2').tobytes()
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)


# Kiếm chém trúng: tiếng kim loại ngân + tiếng va.
def sword(seed_shift=0):
    sec = 0.32
    n = int(SR * sec)
    body = sum(np.sin(2 * np.pi * f * t(sec)) * env(n, 0.001, d) * a
               for f, d, a in [(1730 + seed_shift, 0.09, 1), (2650 + seed_shift, 0.06, 0.6), (4180, 0.04, 0.4), (870, 0.05, 0.4)])
    hit = highpass(noise(sec), 1500) * env(n, 0.0005, 0.02)
    return body + hit * 1.2


save('sword1', sword())
save('sword2', sword(140))

# Đòn trúng thịt (thụp).
sec = 0.18
n = int(SR * sec)
save('hit', lowpass(noise(sec), 900) * env(n, 0.001, 0.04) + np.sin(2 * np.pi * 110 * t(sec)) * env(n, 0.001, 0.05), 0.7)

# Tên bay vút.
sec = 0.32
n = int(SR * sec)
wh = highpass(lowpass(noise(sec), 5000), 1200)
e = np.sin(np.linspace(0, np.pi, n)) ** 2
save('arrow', wh * e + np.sin(2 * np.pi * np.linspace(900, 500, n).cumsum() / SR) * e * 0.15, 0.6)

# Nổ (lửa trời, thuốc nổ).
sec = 0.9
n = int(SR * sec)
boom = lowpass(noise(sec), 500) * env(n, 0.002, 0.25) + lowpass(noise(sec), 2500) * env(n, 0.001, 0.05) * 0.6
save('explosion', boom + np.sin(2 * np.pi * np.linspace(90, 40, n).cumsum() / SR) * env(n, 0.002, 0.2) * 0.8, 0.9)

# Lửa rơi: tiếng rít đi xuống.
sec = 0.4
n = int(SR * sec)
fall = np.sin(2 * np.pi * np.linspace(1400, 380, n).cumsum() / SR) * np.linspace(0.3, 1, n)
save('fireball', fall * 0.5 + lowpass(noise(sec), 3000) * np.linspace(0.1, 0.8, n), 0.55)

# Hồi máu: chuông ba nốt lấp lánh.
notes = [1046.5, 1318.5, 1568.0, 2093.0]
parts = []
for i, f in enumerate(notes):
    sec = 0.7
    nn = int(SR * sec)
    x = (np.sin(2 * np.pi * f * t(sec)) + 0.3 * np.sin(2 * np.pi * f * 2 * t(sec))) * env(nn, 0.003, 0.25)
    parts.append(np.concatenate([np.zeros(int(SR * 0.07 * i)), x]))
save('heal', mix(*parts), 0.5)

# Nhà sập: gãy gỗ + ầm ầm.
sec = 1.4
n = int(SR * sec)
rumble = lowpass(noise(sec), 250) * env(n, 0.05, 0.5)
cracks = np.zeros(n)
for k in range(7):
    s0 = int(SR * (0.02 + rng.uniform(0, 0.6)))
    c = highpass(noise(0.05), 800) * env(int(SR * 0.05), 0.0005, 0.012)
    cracks[s0:s0 + len(c)] += c
save('collapse', rumble * 1.3 + cracks * 0.8, 0.85)

# Xây nhà: ba nhát búa gõ gỗ.
x = np.zeros(int(SR * 0.75))
for k in range(3):
    s0 = int(SR * 0.22 * k)
    sec = 0.12
    nn = int(SR * sec)
    knock = (np.sin(2 * np.pi * 420 * t(sec)) + 0.5 * np.sin(2 * np.pi * 1100 * t(sec))) * env(nn, 0.0005, 0.03) + lowpass(noise(sec), 2000) * env(nn, 0.0005, 0.01)
    x[s0:s0 + nn] += knock
save('build', x, 0.6)

# Lên cấp: nốt đi lên.
seq = [523.25, 659.25, 783.99, 1046.5]
parts = []
for i, f in enumerate(seq):
    sec = 0.25
    nn = int(SR * sec)
    parts.append(np.concatenate([np.zeros(int(SR * 0.09 * i)), (tone(f, sec, 'square') * 0.4 + tone(f, sec)) * env(nn, 0.002, 0.12)]))
save('levelup', mix(*parts), 0.45)

# Lính mới ra / mua: tiếng "bíp" nhỏ.
sec = 0.12
nn = int(SR * sec)
save('blip', (tone(880, sec, 'square') * 0.3 + tone(1320, sec)) * env(nn, 0.001, 0.05), 0.35)

# Tù và chiến tranh.
sec = 1.6
nn = int(SR * sec)
vib = 196 * (1 + 0.012 * np.sin(2 * np.pi * 5 * t(sec)))
horn = lowpass(tone(vib, sec, 'saw') + 0.5 * tone(vib * 1.5, sec, 'saw'), 1200)
e = np.minimum(1, t(sec) / 0.15) * np.minimum(1, (sec - t(sec)) / 0.4)
save('horn', horn * e, 0.7)

# Chiến thắng / thua.
def melody(seq, step=0.16, dur=0.3, wave_='square'):
    parts = []
    for i, f in enumerate(seq):
        nn = int(SR * dur)
        x = (tone(f, dur, wave_) * 0.35 + tone(f, dur)) * env(nn, 0.003, dur * 0.6)
        parts.append(np.concatenate([np.zeros(int(SR * step * i)), x]))
    return mix(*parts)

save('victory', melody([523.25, 659.25, 783.99, 1046.5, 783.99, 1046.5], 0.15, 0.45), 0.55)
save('defeat', melody([392.0, 349.2, 311.1, 261.6], 0.3, 0.6, 'sine'), 0.5)

# Tiếng dân làm việc: chặt gỗ.
sec = 0.14
nn = int(SR * sec)
save('chop', lowpass(noise(sec), 3000) * env(nn, 0.0005, 0.02) + np.sin(2 * np.pi * 300 * t(sec)) * env(nn, 0.0005, 0.03), 0.4)

# Nền: gió nhẹ + chim hót, lặp liền mạch 24 giây.
sec = 24.0
n = int(SR * sec)
w = lowpass(noise(sec), 400)
mod = 0.55 + 0.45 * np.sin(2 * np.pi * t(sec) / 8.0) * np.sin(2 * np.pi * t(sec) / 24.0 + 1)
amb = w * mod * 0.6
for k in range(14):
    s0 = int(SR * rng.uniform(0.5, sec - 1.5))
    base = rng.uniform(2600, 4200)
    for j in range(int(rng.integers(2, 5))):
        cs = 0.09
        cn = int(SR * cs)
        sweep = np.linspace(base, base * rng.uniform(1.15, 1.5), cn)
        chirp = np.sin(2 * np.pi * np.cumsum(sweep) / SR) * np.sin(np.linspace(0, np.pi, cn)) * 0.12
        p0 = s0 + int(SR * 0.13 * j)
        amb[p0:p0 + cn] += chirp[:max(0, min(cn, n - p0))]
# Nối đầu cuối cho liền.
f = int(SR * 1.0)
amb[:f] = amb[:f] * np.linspace(0, 1, f) + amb[-f:] * np.linspace(1, 0, f)
amb = amb[:-f]
save('ambient', amb, 0.5)

print('xong:', sorted(os.listdir(OUT)))
