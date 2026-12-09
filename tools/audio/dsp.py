"""Primitivas de síntese (numpy) para generate_audio.py. Tudo determinístico."""
import numpy as np

SR = 44100
TAU = 2.0 * np.pi


def tt(dur):
    return np.arange(int(round(dur * SR))) / SR


def ex(t, tau):
    return np.exp(-t / tau)


def atk(t, a):
    return np.minimum(1.0, t / max(a, 1e-5))


def phase(f, t=None):
    """Fase (rad) a partir de frequência escalar ou array."""
    if np.isscalar(f):
        return TAU * f * t
    return TAU * np.cumsum(f) / SR


def sine(f, t):
    return np.sin(phase(f, t))


def saw(f, t, harm=14):
    """Dente de serra limitado em banda (aditivo) para f escalar."""
    out = np.zeros_like(t)
    for k in range(1, harm + 1):
        if f * k > 9000:
            break
        out += np.sin(TAU * f * k * t) / k
    return out * 0.6


def fm_bell(f, t, tau, ratio=1.4, idx=2.0):
    return np.sin(TAU * f * t + idx * ex(t, tau) * np.sin(TAU * f * ratio * t)) * ex(t, tau)


def _mask_filter(x, lo, hi, width=0.15):
    n = len(x)
    nfft = 1 << int(np.ceil(np.log2(max(n, 16))) + 1)
    spec = np.fft.rfft(x, nfft)
    fr = np.fft.rfftfreq(nfft, 1.0 / SR)
    m = np.ones_like(fr)
    if lo is not None and lo > 0:
        m *= np.clip((fr - lo * (1 - width)) / (lo * 2 * width), 0, 1)
    if hi is not None:
        m *= np.clip((hi * (1 + width) - fr) / (hi * 2 * width), 0, 1)
    return np.fft.irfft(spec * m, nfft)[:n]


def bp(x, lo, hi):
    return _mask_filter(x, lo, hi)


def lp(x, fc):
    return _mask_filter(x, None, fc)


def hp(x, fc):
    return _mask_filter(x, fc, None)


def svf(x, fc, q=1.0, mode="bp"):
    """Filtro de variável de estado (loop Python; usar em sons curtos). fc escalar ou array."""
    n = len(x)
    fcs = np.full(n, float(fc)) if np.isscalar(fc) else np.asarray(fc, float)
    f = 2.0 * np.sin(np.pi * np.minimum(fcs, SR * 0.3) / SR)
    damp = 1.0 / q
    low = band = 0.0
    out = [0.0] * n
    xs = x.tolist()
    fl = f.tolist()
    for i in range(n):
        low += fl[i] * band
        high = xs[i] - low - damp * band
        band += fl[i] * high
        out[i] = band if mode == "bp" else (low if mode == "lp" else high)
    return np.array(out) * (damp if mode == "bp" else 1.0)


def noise(rng, n):
    return rng.uniform(-1, 1, n)


def sat(x, d=1.0):
    return np.tanh(x * d)


def pad_to(x, n):
    if len(x) >= n:
        return x[:n]
    return np.concatenate([x, np.zeros(n - len(x))])


def mix_at(buf, sig, start_s, gain=1.0):
    i = int(round(start_s * SR))
    if i >= len(buf):
        return
    j = min(len(buf), i + len(sig))
    buf[i:j] += sig[: j - i] * gain


def finish(x, peak=0.89, fade_in=0.0006, fade_out=0.012):
    """Normaliza, aplica fades curtos (sem cliques) e remove DC."""
    x = x - np.mean(x[: max(1, len(x) // 50)]) * 0.0
    n = len(x)
    fi = int(fade_in * SR)
    fo = min(int(fade_out * SR), n // 2)
    if fi > 0:
        x[:fi] *= np.linspace(0, 1, fi)
    if fo > 0:
        x[-fo:] *= np.linspace(1, 0, fo) ** 1.5
    m = np.max(np.abs(x))
    return x / m * peak if m > 0 else x
