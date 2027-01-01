#!/usr/bin/env python3
"""潮屿叠境 · 原创程序化音频生成器（CC0）
生成 40 秒无缝循环的海岸氛围音乐，以及一组轻柔的交互音效。
用法: python3 tools/audio_gen.py
"""
import os
import wave
import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio")
os.makedirs(OUT, exist_ok=True)


def midi(n):
    return 440.0 * (2.0 ** ((n - 69) / 12.0))


def save_wav(path, x, stereo=False):
    x = np.asarray(x, dtype=np.float64)
    peak = np.max(np.abs(x)) + 1e-9
    if peak > 0.92:
        x = x * (0.92 / peak)
    pcm = np.int16(np.clip(x, -1, 1) * 32767)
    if stereo:
        ch = 2
    else:
        ch = 1
        if pcm.ndim == 2:
            pcm = pcm.mean(axis=1)
    with wave.open(path, "wb") as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print("wrote", path, round(len(pcm) / SR, 2), "s")


def env_ar(n, attack, release, sr=SR):
    e = np.ones(n)
    a = min(n, int(attack * sr))
    r = min(n, int(release * sr))
    if a > 0:
        e[:a] = 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, a))
    if r > 0:
        e[-r:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, r))
    return e


def lowpass(x, cutoff, order=2, sr=SR):
    b, a = signal.butter(order, min(0.99, cutoff / (sr / 2)), "low")
    return signal.lfilter(b, a, x)


def highpass(x, cutoff, order=2, sr=SR):
    b, a = signal.butter(order, min(0.99, cutoff / (sr / 2)), "high")
    return signal.lfilter(b, a, x)


def bandpass(x, lo, hi, order=2, sr=SR):
    b, a = signal.butter(order, [lo / (sr / 2), hi / (sr / 2)], "band")
    return signal.lfilter(b, a, x)


def circular_reverb(dry, ir):
    n = len(dry)
    irp = np.zeros(n)
    m = min(n, len(ir))
    irp[:m] = ir[:m]
    return np.fft.irfft(np.fft.rfft(dry) * np.fft.rfft(irp), n=n)


def make_ir(seconds=2.4, seed=7, tone=3600):
    rng = np.random.default_rng(seed)
    n = int(seconds * SR)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    noise = lowpass(noise, tone, 2)
    env = np.exp(-t / 0.48) * np.minimum(1.0, t / 0.012)
    ir = noise * env
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    return ir


# ---------------------------------------------------------------------------
# 氛围音乐
# ---------------------------------------------------------------------------

def build_ambience():
    bpm = 72.0
    beat = 60.0 / bpm
    bars = 12
    total = bars * 4 * beat  # 40.0 s
    n = int(round(total * SR))
    L = np.zeros(n)
    R = np.zeros(n)

    # 和声进行：温暖、带一点海雾感的大调九和弦
    chords = [
        [48, 55, 59, 62, 64, 71],      # Cmaj9
        [45, 52, 55, 59, 60, 64],      # Am9
        [41, 48, 52, 55, 57, 64],      # Fmaj9
        [43, 50, 54, 57, 60, 64],      # G6/9
        [48, 55, 59, 62, 64, 71],      # Cmaj9
        [40, 47, 50, 52, 55, 62],      # Em9
        [41, 48, 52, 55, 57, 64],      # Fmaj9
        [43, 50, 54, 57, 60, 62],      # G9sus
        [45, 52, 55, 59, 62, 64],      # Am9
        [41, 48, 52, 55, 57, 60],      # Fmaj7
        [38, 45, 48, 52, 53, 60],      # Dm9
        [43, 50, 54, 57, 60, 64],      # G6/9
    ]
    roots = [36, 33, 29, 31, 36, 28, 29, 31, 33, 29, 26, 31]  # 低音根音，加 12 后使用

    # 和弦垫：每小节一个和弦，叠接处渐变
    bar_len = 4 * beat
    for bi, chord in enumerate(chords):
        start = int(bi * bar_len * SR)
        dur = bar_len + 1.1
        m = int(dur * SR)
        t = np.arange(m) / SR
        env = np.ones(m)
        a = int(0.85 * SR)
        env[:a] = 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, a))
        r = int(1.25 * SR)
        env[-r:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, r))
        padL = np.zeros(m)
        padR = np.zeros(m)
        for ni, note in enumerate(chord):
            f = midi(note + 12)  # 移高一个八度，声音更透亮
            lfo = 0.72 + 0.28 * np.sin(2 * np.pi * (0.11 + 0.013 * ni) * t + ni * 1.3)
            vib = 1.0 + 0.0018 * np.sin(2 * np.pi * (4.1 + 0.2 * ni) * t + ni)
            # 每个音用两三个轻微失谐的正弦，形成温暖的合唱
            toneL = (np.sin(2 * np.pi * f * t * vib) + 0.32 * np.sin(2 * np.pi * f * 2.002 * t + 0.5) +
                     0.10 * np.sin(2 * np.pi * f * 3.0 * t + 1.1))
            toneR = (np.sin(2 * np.pi * f * 1.0015 * t * vib + 0.8) + 0.32 * np.sin(2 * np.pi * f * 2.004 * t + 1.3) +
                     0.10 * np.sin(2 * np.pi * f * 3.003 * t + 0.2))
            amp = 0.078 if ni > 0 else 0.045
            padL += toneL * lfo * amp
            padR += toneR * lfo * amp
        padL = lowpass(padL, 1700, 2) * env
        padR = lowpass(padR, 1700, 2) * env
        # 循环写入
        idx = (start + np.arange(m)) % n
        np.add.at(L, idx, padL)
        np.add.at(R, idx, padR)

    # 柔和低音：每两拍一次
    for bi in range(bars):
        f = midi(roots[bi] + 12)
        for half in range(2):
            start = int((bi * bar_len + half * 2 * beat) * SR)
            dur = 1.8
            m = int(dur * SR)
            t = np.arange(m) / SR
            env = (1 - np.exp(-t * 40)) * np.exp(-t * 1.9)
            bass = (np.sin(2 * np.pi * f * t) + 0.22 * np.sin(2 * np.pi * f * 2 * t)) * env * (0.16 if half == 0 else 0.10)
            idx = (start + np.arange(m)) % n
            np.add.at(L, idx, bass * 0.9)
            np.add.at(R, idx, bass * 0.9)

    # 卡林巴 / 木琴 主旋律
    pent = [72, 74, 76, 79, 81, 84, 86, 88]  # C5 D5 E5 G5 A5 C6 D6 E6
    motif = [
        [0.5, 1, 2.0, 2, 3.0, 3, 3.5, 4],
        [0.0, 0, 1.0, 2, 2.5, 3, 3.0, 4],
        [0.5, 2, 1.5, 3, 2.5, 4, 3.5, 2],
        [0.0, 4, 1.0, 3, 2.0, 2, 3.0, 1],
        [0.5, 5, 2.0, 4, 2.5, 3, 3.5, 2],
        [0.0, 3, 1.0, 4, 2.0, 6, 3.0, 5],
        [0.5, 4, 1.5, 5, 2.5, 6, 3.5, 4],
        [0.0, 3, 1.0, 2, 2.5, 4, 3.0, 3],
        [0.5, 6, 2.0, 5, 3.0, 4, 3.5, 5],
        [0.0, 4, 1.5, 3, 2.5, 2, 3.5, 4],
        [0.5, 2, 1.0, 3, 2.0, 4, 3.0, 5],
        [0.0, 4, 1.0, 3, 2.0, 2, 3.0, 1],
    ]
    rng = np.random.default_rng(13)

    def pluck(freq, dur=2.2, bright=1.0):
        m = int(dur * SR)
        t = np.arange(m) / SR
        out = np.zeros(m)
        partials = [(1.0, 1.0, 3.2), (2.0, 0.32 * bright, 4.5), (3.0, 0.12 * bright, 6.0), (4.02, 0.06 * bright, 8.0)]
        for mult, amp, dec in partials:
            out += amp * np.sin(2 * np.pi * freq * mult * t + 0.2 * mult) * np.exp(-t * dec)
        click = bandpass(rng.standard_normal(m), 1800, 5200) * np.exp(-t * 180) * 0.20
        out += click
        out *= (1 - np.exp(-t * 800))
        return out

    melodyL = np.zeros(n)
    melodyR = np.zeros(n)
    for bi in range(bars):
        for k in range(0, len(motif[bi]), 2):
            beat_pos = motif[bi][k]
            degree = motif[bi][k + 1]
            start = int((bi * bar_len + beat_pos * beat) * SR)
            f = midi(pent[degree % len(pent)])
            note = pluck(f, dur=2.6, bright=0.85)
            vel = 0.105 * (0.85 + 0.3 * rng.random())
            pan = 0.5 + 0.22 * np.sin((bi * 1.7 + beat_pos) * 1.3)
            # 落点偏移极轻微，带一点人味
            shift = int(rng.normal(0, 0.004) * SR)
            idx = (start + shift + np.arange(len(note))) % n
            np.add.at(melodyL, idx, note * vel * (1 - pan))
            np.add.at(melodyR, idx, note * vel * pan)
        # 偶尔加一个轻和音
        if bi % 2 == 0:
            start = int((bi * bar_len + 2.5 * beat) * SR)
            f2 = midi(pent[(motif[bi][1] + 2) % len(pent)])
            note2 = pluck(f2, 2.0, 0.6) * 0.045
            idx = (start + np.arange(len(note2))) % n
            np.add.at(melodyL, idx, note2 * 0.55)
            np.add.at(melodyR, idx, note2 * 0.45)

    # 海潮：10 秒一个周期，共 4 次；立体声略错开
    def surf(seed, period=10.0):
        rng2 = np.random.default_rng(seed)
        noise = rng2.standard_normal(n)
        noise = bandpass(noise, 180, 1400, 2)
        noise2 = rng2.standard_normal(n)
        noise2 = bandpass(noise2, 600, 4200, 1)
        t = np.arange(n) / SR
        swell = 0.45 + 0.55 * (0.5 - 0.5 * np.cos(2 * np.pi * t / (total / 4) + 0.4)) ** 1.5
        wash = (0.6 + 0.4 * (0.5 - 0.5 * np.cos(2 * np.pi * t / (total / 4) - 0.5))) ** 1.2
        out = noise * swell * 0.032 + noise2 * wash * swell * 0.012
        out += lowpass(noise, 500, 1) * 0.02 * swell
        return out

    surfL = surf(21)
    surfR = surf(22)
    L += surfL + melodyL
    R += surfR + melodyR

    # 环形混响，让尾音自然跨过循环接缝
    ir = make_ir(2.6, seed=5, tone=3200)
    wetL = circular_reverb(melodyL * 0.8 + L * 0.25, ir)
    wetR = circular_reverb(melodyR * 0.8 + R * 0.25, ir)
    L = L * 0.78 + wetL * 0.52
    R = R * 0.78 + wetR * 0.52

    # 暖调、柔和，不让高频刺耳
    L = lowpass(L, 7600, 2)
    R = lowpass(R, 7600, 2)
    # 轻微立体声扩展（Mid/Side）
    mid = (L + R) * 0.5
    side = (L - R) * 0.5
    side = highpass(side, 150, 1)
    L = mid + side * 1.12
    R = mid - side * 1.12
    # 归一化
    peak = max(np.max(np.abs(L)), np.max(np.abs(R))) + 1e-9
    L *= 0.80 / peak
    R *= 0.80 / peak
    stereo = np.stack([L, R], axis=1)
    tmp = os.path.join(OUT, "ambience_tmp.wav")
    save_wav(tmp, stereo.reshape(-1), stereo=True)
    ogg = os.path.join(OUT, "ambience.ogg")
    os.system(f'ffmpeg -y -loglevel error -i "{tmp}" -c:a libvorbis -q:a 4.5 "{ogg}"')
    os.remove(tmp)
    print("wrote", ogg, round(total, 2), "s loop")


# ---------------------------------------------------------------------------
# 音效
# ---------------------------------------------------------------------------

def tsec(dur):
    return np.arange(int(dur * SR)) / SR


def sweep(f0, f1, dur, curve=2.0):
    t = tsec(dur)
    k = (t / max(dur, 1e-6)) ** 1.0
    freq = f0 + (f1 - f0) * k
    phase = 2 * np.pi * np.cumsum(freq) / SR
    return np.sin(phase)


def chime(freq, dur=1.0, amp=0.5, bright=1.0, decay=5.0):
    t = tsec(dur)
    out = np.zeros_like(t)
    for mult, a, d in [(1.0, 1.0, decay), (2.0, 0.34 * bright, decay * 1.5), (3.01, 0.14 * bright, decay * 2.1), (4.18, 0.07 * bright, decay * 2.8)]:
        out += a * np.sin(2 * np.pi * freq * mult * t + 0.1 * mult) * np.exp(-t * d)
    out *= (1 - np.exp(-t * 900))
    return out * amp


def noise_burst(dur, lo, hi, decay=18.0, amp=0.3, seed=1):
    rng = np.random.default_rng(seed)
    t = tsec(dur)
    x = rng.standard_normal(len(t))
    x = bandpass(x, lo, hi, 2)
    x *= np.exp(-t * decay) * (1 - np.exp(-t * 600))
    return x * amp


def mix(dur, parts):
    out = np.zeros(int(dur * SR))
    for start, sig in parts:
        s = int(start * SR)
        e = min(len(out), s + len(sig))
        if e > s:
            out[s:e] += sig[:e - s]
    # 加一点房间混响，所有音效共享统一空间感
    ir = make_ir(0.9, seed=9, tone=4200)
    wet = signal.fftconvolve(out, ir, mode="full")[:len(out)]
    out = out + wet * 0.14
    peak = np.max(np.abs(out)) + 1e-9
    return out / peak * 0.86


def sfx_all():
    # 放置民居：木头“咚” + 温暖木琴
    parts = [
        (0.0, sweep(160, 82, 0.16) * np.exp(-tsec(0.16) * 26) * 0.55),
        (0.0, noise_burst(0.08, 500, 2600, 55, 0.30, 2)),
        (0.045, chime(midi(76), 0.75, 0.42, 0.9, 5.0)),
        (0.10, chime(midi(79), 0.65, 0.24, 0.8, 5.5)),
    ]
    save_wav(os.path.join(OUT, "place_house.wav"), mix(0.9, parts))

    # 浮土：松软泥土 + 小闪亮
    parts = [
        (0.0, sweep(120, 62, 0.24) * np.exp(-tsec(0.24) * 18) * 0.6),
        (0.0, noise_burst(0.22, 180, 1300, 16, 0.38, 3)),
        (0.08, chime(midi(84), 0.55, 0.20, 0.7, 6.5)),
        (0.15, chime(midi(88), 0.50, 0.14, 0.6, 7.0)),
    ]
    save_wav(os.path.join(OUT, "place_land.wav"), mix(0.75, parts))

    # 小径：轻石敲击
    parts = [
        (0.0, noise_burst(0.05, 900, 3600, 85, 0.40, 4)),
        (0.0, sweep(420, 260, 0.09) * np.exp(-tsec(0.09) * 42) * 0.42),
        (0.06, noise_burst(0.04, 1200, 4200, 110, 0.18, 5)),
    ]
    save_wav(os.path.join(OUT, "place_path.wav"), mix(0.32, parts))

    # 花园：三声花瓣风铃
    parts = [
        (0.0, noise_burst(0.35, 1400, 5200, 8, 0.10, 6)),
        (0.0, chime(midi(76), 0.9, 0.34, 0.8, 4.8)),
        (0.075, chime(midi(79), 0.9, 0.30, 0.8, 4.8)),
        (0.15, chime(midi(83), 0.95, 0.32, 0.9, 4.4)),
        (0.24, chime(midi(88), 0.9, 0.18, 0.9, 5.2)),
    ]
    save_wav(os.path.join(OUT, "place_garden.wav"), mix(1.15, parts))

    # 集市：钱币叮当 + 欢快三音
    parts = [
        (0.0, chime(midi(79), 0.7, 0.28, 1.1, 5.2)),
        (0.06, chime(midi(84), 0.7, 0.28, 1.1, 5.2)),
        (0.12, chime(midi(88), 0.8, 0.30, 1.1, 4.8)),
        (0.0, chime(2093, 0.35, 0.13, 0.8, 11)),
        (0.11, chime(2637, 0.35, 0.11, 0.8, 12)),
        (0.21, chime(3136, 0.4, 0.09, 0.8, 12)),
    ]
    save_wav(os.path.join(OUT, "place_market.wav"), mix(1.0, parts))

    # 码头：水波“咕咚” + 木桩
    t = tsec(0.5)
    plunk_f = 170 + 260 * np.exp(-t * 16)
    plunk = np.sin(2 * np.pi * np.cumsum(plunk_f) / SR) * np.exp(-t * 12) * 0.5
    parts = [
        (0.0, plunk),
        (0.02, noise_burst(0.42, 300, 2200, 9, 0.20, 8)),
        (0.0, sweep(190, 110, 0.12) * np.exp(-tsec(0.12) * 32) * 0.35),
        (0.16, chime(midi(74), 0.7, 0.20, 0.7, 5.2)),
        (0.23, chime(midi(81), 0.7, 0.18, 0.7, 5.0)),
    ]
    save_wav(os.path.join(OUT, "place_dock.wav"), mix(0.85, parts))

    # 灯塔：明亮钟声琶音
    parts = [
        (0.0, chime(midi(72), 1.6, 0.38, 1.0, 2.8)),
        (0.11, chime(midi(76), 1.6, 0.34, 1.0, 2.8)),
        (0.22, chime(midi(79), 1.6, 0.34, 1.0, 2.8)),
        (0.34, chime(midi(84), 1.7, 0.44, 1.1, 2.4)),
        (0.34, chime(midi(60), 1.7, 0.20, 0.6, 2.2)),
        (0.0, noise_burst(0.6, 2400, 6400, 6, 0.08, 7)),
    ]
    save_wav(os.path.join(OUT, "place_lighthouse.wav"), mix(1.9, parts))

    # 拆除：轻快气流 + 低音收起
    t = tsec(0.35)
    nz = np.random.default_rng(12).standard_normal(len(t))
    nz = bandpass(nz, 400, 3200, 2)
    env = np.sin(np.linspace(0, np.pi, len(t))) ** 1.5
    sweep_noise = nz * env
    # 做一个下行滤波感：叠一层低八度正弦
    down = 0.18 * np.sin(2 * np.pi * np.cumsum(360 - 190 * (t / 0.35)) / SR) * np.exp(-t * 9)
    parts = [(0.0, sweep_noise * 0.26), (0.0, down)]
    save_wav(os.path.join(OUT, "erase.wav"), mix(0.42, parts))

    # 界面点击
    parts = [
        (0.0, sweep(920, 720, 0.045) * np.exp(-tsec(0.045) * 70) * 0.35),
        (0.0, noise_burst(0.025, 1500, 5000, 130, 0.14, 14)),
    ]
    save_wav(os.path.join(OUT, "ui_click.wav"), mix(0.12, parts))

    # 目标达成：四音上行 + 柔和底鼓
    parts = [
        (0.0, sweep(120, 70, 0.25) * np.exp(-tsec(0.25) * 15) * 0.28),
        (0.0, chime(midi(72), 1.4, 0.30, 0.9, 3.0)),
        (0.11, chime(midi(76), 1.4, 0.30, 0.9, 3.0)),
        (0.22, chime(midi(79), 1.4, 0.30, 0.9, 3.0)),
        (0.34, chime(midi(84), 1.6, 0.42, 1.0, 2.6)),
        (0.40, chime(midi(88), 1.4, 0.22, 1.0, 3.0)),
        (0.0, noise_burst(0.7, 2600, 7200, 5, 0.07, 15)),
    ]
    save_wav(os.path.join(OUT, "objective.wav"), mix(1.8, parts))

    # 错误提示：闷闷的两下
    parts = [
        (0.0, sweep(190, 150, 0.12) * np.exp(-tsec(0.12) * 30) * 0.42),
        (0.11, sweep(160, 122, 0.14) * np.exp(-tsec(0.14) * 28) * 0.36),
    ]
    save_wav(os.path.join(OUT, "error.wav"), mix(0.34, parts))

    # 新地块解锁：闪烁琶音
    parts = []
    for i, nt in enumerate([76, 79, 81, 84, 88, 91]):
        parts.append((i * 0.065, chime(midi(nt), 0.9, 0.24 + i * 0.02, 1.0, 4.6)))
    parts.append((0.0, noise_burst(0.6, 3000, 7800, 5, 0.06, 16)))
    save_wav(os.path.join(OUT, "unlock.wav"), mix(1.2, parts))

    # 远航：海风 + 两音船笛/风铃
    dur = 1.35
    t = tsec(dur)
    nz = np.random.default_rng(17).standard_normal(len(t))
    nz = bandpass(nz, 250, 2500, 2)
    env = np.sin(np.linspace(0, np.pi, len(t))) ** 1.6
    swell = nz * env
    parts = [
        (0.0, swell * 0.28),
        (0.25, chime(midi(79), 1.0, 0.26, 0.8, 3.6)),
        (0.36, chime(midi(84), 1.0, 0.28, 0.9, 3.2)),
        (0.48, chime(midi(88), 0.9, 0.20, 0.9, 4.0)),
    ]
    save_wav(os.path.join(OUT, "voyage.wav"), mix(1.5, parts))

    # 潮汐税收：极轻的小钱币声
    parts = [
        (0.0, chime(1760, 0.35, 0.28, 0.8, 12)),
        (0.07, chime(2217, 0.35, 0.24, 0.8, 13)),
        (0.14, chime(2637, 0.4, 0.20, 0.8, 12)),
    ]
    save_wav(os.path.join(OUT, "tax.wav"), mix(0.55, parts))


if __name__ == "__main__":
    build_ambience()
    sfx_all()
    print("done")
