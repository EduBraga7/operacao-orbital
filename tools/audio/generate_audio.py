#!/usr/bin/env python
"""Gera todos os sons de Operação Orbital (síntese procedural determinística, numpy).

Uso:  python tools/audio/generate_audio.py [--only nome1,nome2] [--no-music] [--no-sfx] [--report]
Saída: assets/audio/sfx/<nome>.wav (44,1 kHz/16-bit mono) e assets/audio/music/<nome>.wav (estéreo, em loop).
--report: imprime duração/pico/RMS e grava espectrogramas em tools/audio/_report/*.png.
"""
import os, sys, wave, time, zlib
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from dsp import SR, finish  # noqa: E402
import sfx_defs  # noqa: E402
import music_defs  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
SFX_DIR = os.path.join(ROOT, "assets", "audio", "sfx")
MUS_DIR = os.path.join(ROOT, "assets", "audio", "music")


def write_wav(path, x):
    x = np.clip(x, -1, 1)
    pcm = (x * 32767).astype("<i2")
    ch = 1 if pcm.ndim == 1 else pcm.shape[0]
    if ch == 2:
        pcm = pcm.T.reshape(-1)
    with wave.open(path, "wb") as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    args = sys.argv[1:]
    only = None
    for a in args:
        if a.startswith("--only="):
            only = set(a[7:].split(","))
    os.makedirs(SFX_DIR, exist_ok=True)
    os.makedirs(MUS_DIR, exist_ok=True)
    stats = []
    if "--no-sfx" not in args:
        for name, fn in sfx_defs.SOUNDS.items():
            if only and name not in only:
                continue
            rng = np.random.default_rng(zlib.crc32(name.encode()))
            x = finish(np.asarray(fn(rng), dtype=float))
            write_wav(os.path.join(SFX_DIR, name + ".wav"), x)
            stats.append((name, x))
    if "--no-music" not in args:
        for name, fn in music_defs.MUSIC.items():
            if only and name not in only:
                continue
            t0 = time.time()
            x = fn()
            write_wav(os.path.join(MUS_DIR, name + ".wav"), x)
            stats.append((name, x))
            print("música %s: %.1f s (%.1f s de render)" % (name, x.shape[1] / SR, time.time() - t0))
    if "--report" in args:
        report(stats)
    print("ok: %d arquivos" % len(stats))


def report(stats):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    outd = os.path.join(HERE, "_report")
    os.makedirs(outd, exist_ok=True)
    for name, x in stats:
        m = x if x.ndim == 1 else x.mean(axis=0)
        dur = len(m) / SR
        pk = np.max(np.abs(x))
        rms = np.sqrt(np.mean(m ** 2))
        extra = ""
        if x.ndim == 2:
            extra = " loop_jump=%.4f (passo típico %.4f)" % (abs(m[0] - m[-1]), np.mean(np.abs(np.diff(m))))
        print("%-18s %6.2fs pico=%.3f (%.1f dBFS) rms=%.1f dBFS%s" % (name, dur, pk, 20 * np.log10(pk + 1e-9), 20 * np.log10(rms + 1e-9), extra))
        fig, ax = plt.subplots(2, 1, figsize=(9, 5))
        tx = np.arange(len(m)) / SR
        step = max(1, len(m) // 6000)
        ax[0].plot(tx[::step], m[::step], lw=0.5)
        ax[0].set_title(name)
        ax[1].specgram(m, NFFT=1024, Fs=SR, noverlap=768, cmap="magma")
        ax[1].set_ylim(0, 10000)
        fig.tight_layout()
        fig.savefig(os.path.join(outd, name + ".png"), dpi=70)
        plt.close(fig)


if __name__ == "__main__":
    main()
