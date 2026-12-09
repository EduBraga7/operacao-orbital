"""Composição das 3 músicas em loop (sem emendas: tudo circular, reverb por convolução circular)."""
import numpy as np
from dsp import *


def mid(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


class Track:
    def __init__(self, n, seed):
        self.n = n
        self.rng = np.random.default_rng(seed)
        self.dry = np.zeros((2, n))
        self.wet = np.zeros((2, n))

    def put(self, bus, sig, start, pan=0.0, gain=1.0):
        """Soma circular (cauda volta ao início do loop). sig mono ou (2,m)."""
        buf = self.dry if bus == "dry" else self.wet
        if sig.ndim == 1:
            a = np.cos((pan + 1) * np.pi / 4)
            b = np.sin((pan + 1) * np.pi / 4)
            sig = np.stack([sig * a, sig * b])
        m = sig.shape[1]
        i = int(round(start * SR)) % self.n
        pos = 0
        while pos < m:
            k = min(m - pos, self.n - i)
            buf[:, i:i + k] += sig[:, pos:pos + k] * gain
            pos += k
            i = 0

    def reverb(self, rt60, seed, lpf=6000, predelay=0.02):
        n = self.n
        L = int(rt60 * 1.3 * SR)
        t = np.arange(L) / SR
        outs = []
        for ch in range(2):
            r = np.random.default_rng(seed + ch)
            ir = r.uniform(-1, 1, L) * np.exp(-6.9 * t / rt60)
            ir = lp(ir, lpf)
            ir = np.concatenate([np.zeros(int(predelay * SR) + ch * 37), ir])[:n]
            ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
            f = np.fft.rfft(self.wet[ch])
            outs.append(np.fft.irfft(f * np.fft.rfft(ir, n), n))
        return np.stack(outs)

    def render(self, rt60=3.0, wet=0.45, seed=7, lpf=6000, drive=1.15):
        rv = self.reverb(rt60, seed, lpf)
        out = self.dry + self.wet * 0.55 + rv * wet * 3.0
        out = out / np.max(np.abs(out))
        out = np.tanh(out * drive) / np.tanh(drive)
        out -= out.mean(axis=1, keepdims=True)
        out = out / np.max(np.abs(out)) * 0.85
        return out


# ------------------------------------------------------------ instrumentos
def pad_note(f, dur, att=0.8, rel=1.0, harm=9):
    t = tt(dur + rel)
    outs = []
    for det in (-0.0035, 0.0035):
        s = np.zeros_like(t)
        for v, d2 in enumerate((0.0, det, -det * 0.6)):
            ff = f * (1 + d2)
            for k in range(1, harm + 1):
                if ff * k > 7000:
                    break
                s += np.sin(TAU * ff * k * t + v * 1.3) / k ** 1.4
        outs.append(s)
    env = np.minimum(1, t / att) * np.clip((dur + rel - t) / rel, 0, 1)
    return np.stack(outs) * env * 0.22


def bass_note(f, dur, tau=0.5):
    t = tt(dur)
    s = np.sin(TAU * f * t) + 0.45 * np.sin(TAU * f * 2 * t) * ex(t, 0.3) + 0.2 * np.sin(TAU * f * 3 * t)
    s = np.tanh(s * 1.4)
    return s * atk(t, 0.006) * ex(t, tau) * np.minimum(1, (dur - t) / 0.03) * 0.8


def pluck(f, dur, tau=0.25, idx=3.0):
    t = tt(dur)
    s = np.sin(TAU * f * t + idx * ex(t, tau * 0.4) * np.sin(TAU * f * t))
    return s * atk(t, 0.002) * ex(t, tau) * np.minimum(1, (dur - t) / 0.02)


def bellnote(f, dur, tau=0.6):
    t = tt(dur)
    return np.sin(TAU * f * t + 1.6 * ex(t, tau * 0.5) * np.sin(TAU * f * 3.5 * t)) * ex(t, tau) * atk(t, 0.003)


def horn(f, dur, a=0.08, r=0.25, vib=0.004):
    t = tt(dur + r)
    fr = f * (1 + vib * np.sin(TAU * 5.0 * t) * np.minimum(1, t / 0.4))
    ph = phase(fr)
    s = sum(np.sin(ph * k) / k ** 1.2 for k in range(1, 11) if f * k < 7000)
    env = np.minimum(1, t / a) * np.clip((dur + r - t) / r, 0, 1)
    return s * env * 0.5


def kick(vol=1.0):
    t = tt(0.45)
    f = 44 + 110 * np.exp(-t / 0.03)
    s = np.sin(phase(f)) * ex(t, 0.16) * atk(t, 0.001)
    return np.tanh(s * 1.6) * vol


def snare(rng, vol=1.0):
    t = tt(0.3)
    nz = hp(noise(rng, len(t)), 1200) * ex(t, 0.075)
    tone = np.sin(TAU * 185 * t) * ex(t, 0.05) + np.sin(TAU * 330 * t) * ex(t, 0.03) * 0.4
    return np.tanh(nz * 0.9 + tone * 0.7) * vol


def hat(rng, vol=1.0, tau=0.025):
    t = tt(0.2)
    return hp(noise(rng, len(t)), 7000) * ex(t, tau) * vol


def tom(f, vol=1.0, tau=0.3):
    t = tt(0.9)
    s = np.sin(phase(f * (1 + 0.8 * np.exp(-t / 0.04)))) * ex(t, tau) * atk(t, 0.002)
    return np.tanh(s * 1.3) * vol


def cymbal(rng, dur=3.0, vol=1.0):
    t = tt(dur)
    return hp(noise(rng, len(t)), 4500) * ex(t, dur * 0.3) * vol


def swell(rng, dur, f0, f1, q=2.0):
    t = tt(dur)
    fc = f0 * (f1 / f0) ** (t / dur)
    s = svf(noise(rng, len(t)), fc, q) * np.sin(np.pi * 0.5 * (t / dur)) ** 2
    return s * 2.0


def metal_hit(rng, f, vol=1.0):
    t = tt(2.5)
    s = sum(np.sin(TAU * f * r * t) * ex(t, 0.9 / (1 + i * 0.5)) / (1 + i * 0.4) for i, r in enumerate((1, 1.51, 2.27, 3.13, 4.19)))
    return s * atk(t, 0.001) * vol * 0.4


# ------------------------------------------------------------ MENU
def make_menu():
    bpm, bars = 60.0, 16
    beat = 60 / bpm
    bar = 4 * beat
    n = int(round(bars * bar * SR))
    T = Track(n, 11)
    rng = T.rng
    chords = {
        "Am": (33, (57, 60, 64, 71)), "F": (29, (53, 57, 60, 67)), "C": (36, (55, 60, 64, 67)),
        "G": (31, (55, 59, 62, 69)), "Dm": (38, (53, 57, 62, 69)), "E": (40, (52, 56, 59, 66)),
    }
    prog = ["Am", "Am", "F", "F", "C", "C", "G", "G", "Am", "Am", "F", "F", "Dm", "Dm", "E", "E"]
    for b, name in enumerate(prog):
        root, tones = chords[name]
        st = b * bar
        for m in tones:
            T.put("wet", pad_note(mid(m), bar, 1.4, 1.8), st, gain=0.8)
        T.put("dry", bass_note(mid(root + 12), bar, 2.2), st, 0.0, 0.7)
        T.put("dry", np.sin(TAU * mid(root) * tt(bar + 1.5)) * 0.35 * np.minimum(1, tt(bar + 1.5) / 1.0) * np.clip((bar + 1.5 - tt(bar + 1.5)) / 1.5, 0, 1), st)
        # arpejo de sinos (colcheias, padrão lento)
        arp = [0, 2, 1, 3, 2, 1, 3, 2]
        for i in range(8):
            m = tones[arp[i]] + 12
            T.put("wet", bellnote(mid(m), 1.6, 0.7), st + i * beat * 0.5, pan=-0.5 + 0.14 * i, gain=0.16 if b < 8 else 0.12)
        # brilho agudo
        T.put("wet", bellnote(mid(tones[3] + 24), 3.0, 1.2), st + beat * 2, pan=0.6, gain=0.07)
    # percussão suave (timpano) nas segundas metades
    for b in range(8, 16):
        T.put("dry", tom(mid(33), 0.8, 0.7), b * bar, -0.2, 0.45)
        if b % 2 == 1:
            T.put("dry", tom(mid(40), 0.5, 0.5), b * bar + 2.5 * beat, 0.2, 0.3)
    for b in (0, 8):
        T.put("wet", cymbal(rng, 3.5, 0.5), b * bar, 0.0, 0.18)
    # melodia (trompa) compassos 8-15
    mel = {
        "Am": [(0, 69, 2), (2, 72, 1), (3, 76, 1), (4, 74, 2), (6, 72, 1), (7, 69, 1)],
        "F": [(0, 65, 2), (2, 69, 1), (3, 72, 1), (4, 77, 2), (6, 76, 1), (7, 72, 1)],
        "Dm": [(0, 74, 2), (2, 77, 1), (3, 81, 1), (4, 79, 2), (6, 77, 1), (7, 74, 1)],
        "E": [(0, 76, 2), (2, 80, 1), (3, 83, 1), (4, 81, 3), (7, 80, 1)],
    }
    for b in range(8, 16, 2):
        for bt, m, d in mel[prog[b]]:
            T.put("wet", horn(mid(m), d * beat * 0.96, 0.1, 0.4), b * bar + bt * beat, pan=0.1, gain=0.34)
            T.put("wet", horn(mid(m - 12), d * beat * 0.96, 0.15, 0.4), b * bar + bt * beat, pan=-0.1, gain=0.12)
    # swells atmosféricos
    for b in (6, 14):
        T.put("wet", swell(rng, 2 * bar, 300, 3500), (b) * bar, 0.0, 0.1)
    return T.render(rt60=3.8, wet=0.5, seed=21, lpf=5000)


# ------------------------------------------------------------ BATALHA
def make_battle():
    bpm, bars = 124.0, 32
    beat = 60 / bpm
    bar = 4 * beat
    st16 = beat / 4
    n = int(round(bars * bar * SR))
    T = Track(n, 33)
    rng = T.rng
    cyc = [(38, (62, 65, 69)), (34, (58, 62, 65)), (41, (60, 65, 69)), (36, (60, 64, 67))]
    lead = [
        [(0, 74, 1.5), (1.5, 77, 0.5), (2, 81, 2)],
        [(0, 82, 1.5), (1.5, 81, 0.5), (2, 79, 2)],
        [(0, 77, 1), (1, 81, 1), (2, 84, 2)],
        [(0, 79, 1), (1, 76, 1), (2, 74, 2)],
    ]
    kick_s = [0, 6, 8, 10]
    arp_pat = [0, 1, 2, 1, 0, 1, 2, 3, 0, 1, 2, 1, 2, 1, 3, 2]
    for b in range(bars):
        sec = b // 8
        root, tones = cyc[b % 4]
        st = b * bar
        full = sec in (0, 1, 3)
        # percussão
        if sec != 2:
            for s in kick_s:
                T.put("dry", kick(1.0 if s in (0, 8) else 0.75), st + s * st16, 0.0, 0.9)
            for s in (4, 12):
                T.put("dry", snare(rng, 1.0), st + s * st16, 0.05, 0.6)
            step = 1 if sec == 3 else 2
            for s in range(0, 16, step):
                T.put("dry", hat(rng, 1.0, 0.02 if s % 4 else 0.04), st + s * st16, 0.3, 0.16 if s % 4 == 0 else 0.1)
            T.put("dry", hat(rng, 1.0, 0.12), st + 14 * st16, -0.3, 0.15)
        else:
            for s in (0, 8):
                T.put("dry", kick(1.0), st + s * st16, 0, 0.8)
            for s in (4, 12):
                T.put("dry", snare(rng, 1.0), st + s * st16, 0, 0.4)
        # taiko / toms
        if sec in (1, 2, 3):
            for s in (0, 3, 6):
                T.put("dry", tom(mid(root + 12), 1.0, 0.35), st + s * st16, -0.25, 0.5)
            if sec == 2:
                for s in (8, 10, 12, 14):
                    T.put("dry", tom(mid(root + 19), 1.0, 0.25), st + s * st16, 0.25, 0.35)
        # preenchimento a cada 8 compassos
        if b % 8 == 7:
            for s in range(8, 16):
                T.put("dry", snare(rng, 1.0), st + s * st16, 0, 0.18 + 0.05 * (s - 8))
            T.put("wet", swell(rng, bar, 400, 6000), st, 0, 0.12)
        if b % 8 == 0 and b > 0:
            T.put("wet", cymbal(rng, 3.0, 1.0), st, 0.0, 0.3)
        # baixo (ostinato em colcheias)
        for i in range(8):
            s = i * 2
            m = root + (12 if i in (3, 7) else 0)
            T.put("dry", bass_note(mid(m), st16 * 1.9, 0.25), st + s * st16, 0.0, 0.65 if i % 2 == 0 else 0.5)
        # arpejo/cordas staccato em semicolcheias
        if sec != 2 or b % 2 == 0:
            g = 0.2 if sec != 2 else 0.12
            for s in range(16):
                m = tones[arp_pat[s] % 3] + (12 if arp_pat[s] == 3 else 0)
                T.put("wet", pluck(mid(m), 0.18, 0.12, 2.5), st + s * st16, pan=-0.4 + 0.05 * s, gain=g * (1.0 if s % 4 == 0 else 0.7))
        # pad
        if sec in (1, 2, 3):
            for m in tones:
                T.put("wet", pad_note(mid(m - 12), bar, 0.3, 0.6), st, gain=0.6 if sec != 2 else 0.9)
        # melodia
        if sec in (1, 3):
            for bt, m, d in lead[b % 4]:
                T.put("wet", horn(mid(m), d * beat * 0.95, 0.04, 0.2), st + bt * beat, 0.1, 0.32)
                if sec == 3:
                    T.put("wet", horn(mid(m - 12), d * beat * 0.95, 0.04, 0.2), st + bt * beat, -0.1, 0.2)
    return T.render(rt60=1.6, wet=0.3, seed=41, lpf=7000, drive=1.3)


# ------------------------------------------------------------ TENSÃO
def make_tension():
    bpm, bars = 72.0, 24
    beat = 60 / bpm
    bar = 4 * beat
    n = int(round(bars * bar * SR))
    T = Track(n, 55)
    rng = T.rng
    sect = [
        (36, (48, 51, 55, 49)), (32, (44, 48, 51, 45)), (29, (41, 44, 49, 50)), (35, (47, 50, 53, 54)),
        (36, (48, 51, 55, 49)), (32, (44, 48, 51, 46)),
    ]
    for si, (root, tones) in enumerate(sect):
        st = si * 4 * bar
        d = 4 * bar
        for m in tones:
            T.put("wet", pad_note(mid(m), d - 1.0, 3.0, 3.0, 7), st, gain=0.9)
        T.put("dry", np.sin(TAU * mid(root - 12) * tt(d + 2)) * np.minimum(1, tt(d + 2) / 2.5) * np.clip((d + 2 - tt(d + 2)) / 2.5, 0, 1) * 0.6, st - 0.0)
        T.put("dry", np.sin(TAU * mid(root) * tt(d + 2)) * np.minimum(1, tt(d + 2) / 2.5) * np.clip((d + 2 - tt(d + 2)) / 2.5, 0, 1) * 0.25, st)
        T.put("wet", swell(rng, d, 200, 2500, 4.0), st, 0, 0.08)
        # cordas agudas trêmulas
        t = tt(d)
        ff = mid(tones[1] + 24)
        trem = 0.6 + 0.4 * np.sin(TAU * 6.5 * t)
        sig = (np.sin(TAU * ff * t) + 0.5 * np.sin(TAU * ff * 2.003 * t)) * trem * np.sin(np.pi * t / d) ** 2
        T.put("wet", sig, st, 0.4 if si % 2 else -0.4, 0.07)
    # pulso cardíaco (lub-dub) a cada compasso
    for b in range(bars):
        st = b * bar
        T.put("dry", kick(1.0), st, 0, 0.6)
        T.put("dry", kick(0.7), st + 0.32, 0, 0.4)
        if b % 2 == 1:
            T.put("dry", tom(mid(31), 1.0, 0.6), st + 2 * beat, -0.2, 0.5)
        if b >= 16:
            for s in range(16):
                T.put("dry", hat(rng, 1.0, 0.015), st + s * beat / 4, 0.35, 0.05 + 0.03 * (s % 4 == 0))
        if b >= 12 and b % 2 == 0:
            T.put("dry", bass_note(mid(sect[b // 4][0]), beat * 1.5, 0.4), st + 3 * beat, 0, 0.5)
    # impactos metálicos esparsos
    for bt, f in ((14, 311), (45, 233), (62, 277), (79, 349)):
        T.put("wet", metal_hit(rng, f, 1.0), bt * beat % (bars * bar), rng.uniform(-0.6, 0.6), 0.3)
    for b in (7, 15, 23):
        T.put("wet", swell(rng, bar, 300, 5000, 3.0), b * bar, 0, 0.14)
    return T.render(rt60=5.0, wet=0.55, seed=61, lpf=4500, drive=1.1)


MUSIC = {"menu": make_menu, "battle": make_battle, "tension": make_tension}
