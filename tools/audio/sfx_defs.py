"""Definições dos efeitos sonoros (um gerador por nome do contrato de Sfx.gd)."""
import numpy as np
from dsp import *


def bell(f, dur, tau=0.25, ratio=1.4, idx=2.0, gain=1.0):
    t = tt(dur)
    return fm_bell(f, t, tau, ratio, idx) * atk(t, 0.002) * gain


def brass(f, dur, a=0.04, r=0.12, vib=0.0, harm=12):
    t = tt(dur)
    fr = f * (1 + vib * np.sin(TAU * 5.2 * t) * np.minimum(1, t / 0.3))
    ph = phase(fr)
    out = np.zeros_like(t)
    for k in range(1, harm + 1):
        if f * k > 8000:
            break
        out += np.sin(ph * k) / k ** 1.1
    env = np.minimum(1, t / a) * np.minimum(1, (dur - t) / r)
    return out * env * 0.7


def blip(f, dur, wave=0.0):
    t = tt(dur)
    s = np.sin(TAU * f * t)
    s = s + wave * np.sin(TAU * f * 2 * t) * 0.5
    return s * atk(t, 0.003) * np.minimum(1, (dur - t) / 0.02)


def boom(rng, dur, f0, f1, sub_tau, noise_lp, noise_tau, rumble_tau, crack=0.5):
    t = tt(dur)
    sub = np.sin(phase(f1 + (f0 - f1) * np.exp(-t / (sub_tau * 0.35)))) * ex(t, sub_tau)
    nz = lp(noise(rng, len(t)), noise_lp) * ex(t, noise_tau)
    rum = lp(noise(rng, len(t)), 220) * ex(t, rumble_tau) * atk(t, 0.01)
    cr = hp(noise(rng, len(t)), 1800) * ex(t, 0.02) * crack
    return sat(sub * 1.3 + nz * 0.9 + rum * 1.1 + cr, 1.1)


def crackles(rng, dur, density, lo=800, hi=6000, tau=0.01, decay=0.4):
    n = int(round(dur * SR))
    out = np.zeros(n)
    k = int(density * dur)
    t = tt(0.06)
    for _ in range(k):
        p = rng.uniform(0, 1) ** 1.6 * dur
        a = rng.uniform(0.2, 1.0) * np.exp(-p / decay)
        burst = bp(noise(rng, len(t)), lo, hi) * ex(t, tau * rng.uniform(0.6, 1.6))
        mix_at(out, burst, p, a)
    return out


# ---------------------------------------------------------------- armas
def shot_rifle(rng):
    t = tt(0.24)
    crack = hp(noise(rng, len(t)), 1800) * ex(t, 0.014)
    body = bp(noise(rng, len(t)), 300, 3200) * ex(t, 0.045) * 0.6
    thump = np.sin(phase(55 + 130 * np.exp(-t / 0.025))) * ex(t, 0.06) * 0.8
    tail = lp(noise(rng, len(t)), 1800) * ex(np.maximum(t - 0.02, 0), 0.1) * 0.12 * (t > 0.02)
    return sat(crack * 1.2 + body + thump + tail, 1.3)


def shot_laser(rng):
    t = tt(0.28)
    f = 350 + 2600 * np.exp(-t / 0.07)
    s = np.sin(phase(f)) + 0.35 * np.sin(phase(f * 2)) + 0.2 * np.tanh(3 * np.sin(phase(f * 1.01)))
    s *= ex(t, 0.075) * atk(t, 0.0008)
    z = hp(noise(rng, len(t)), 4000) * ex(t, 0.01) * 0.3
    return s + z


def shot_plasma(rng):
    t = tt(0.45)
    sw = bp(noise(rng, len(t)), 500, 3000) * np.sin(np.pi * np.minimum(1, t / 0.3)) ** 2 * 0.7
    f = 280 + 700 * (1 - np.exp(-t / 0.08))
    fmv = np.sin(phase(f) + 3.0 * ex(t, 0.12) * np.sin(phase(f * 1.5))) * ex(t, 0.14) * atk(t, 0.004)
    pop = np.sin(phase(180 * np.exp(-t / 0.03) + 90)) * ex(t, 0.05) * 0.8
    return sat(sw + fmv * 0.9 + pop, 1.1)


def shot_rocket(rng):
    t = tt(0.8)
    thump = np.sin(phase(45 + 90 * np.exp(-t / 0.03))) * ex(t, 0.1)
    hiss = bp(noise(rng, len(t)), 900, 7000) * atk(t, 0.04) * ex(t, 0.3)
    ru = lp(noise(rng, len(t)), 380) * atk(t, 0.02) * ex(t, 0.35) * 1.2
    sw = svf(noise(rng, len(t)), 500 + 2600 * (1 - np.exp(-t / 0.3)), 1.5) * atk(t, 0.05) * ex(t, 0.4) * 1.5
    return sat(thump * 0.9 + hiss * 0.5 + ru * 0.8 + sw * 0.7, 1.2)


def shot_cannon(rng):
    return boom(rng, 0.75, 130, 38, 0.22, 1700, 0.07, 0.3, 0.7)


def shot_artillery(rng):
    t = tt(1.1)
    b = boom(rng, 1.1, 90, 26, 0.35, 900, 0.1, 0.5, 0.2)
    cl = sum(np.sin(TAU * f * t) * ex(t, 0.07) for f in (230, 371, 640)) * 0.15 * (t > 0.0)
    cl = cl * atk(np.maximum(t - 0.09, 0), 0.001) * (t > 0.09)
    return sat(b + cl, 1.0)


def shot_flame(rng):
    t = tt(0.7)
    base = noise(rng, len(t))
    fl = 1.0 + 0.5 * lp(noise(rng, len(t)), 25) * 4
    roar = bp(base, 250, 3200) * atk(t, 0.05) * np.minimum(1, (0.7 - t) / 0.25) * fl
    low = lp(noise(rng, len(t)), 200) * atk(t, 0.04) * ex(t, 0.5) * 1.3
    cr = crackles(rng, 0.7, 40, 1500, 7000, 0.006, 0.6) * 0.6
    return sat(roar * 1.3 + low + cr, 1.1)


def hit_melee(rng):
    t = tt(0.24)
    sl = svf(noise(rng, len(t)), 1500 + 5000 * np.exp(-t / 0.03), 1.8) * np.sin(np.pi * np.minimum(1, t / 0.09)) * 2.5
    th = np.sin(phase(55 + 90 * np.exp(-t / 0.03))) * ex(t, 0.06) * 0.9
    ping = np.sin(TAU * 1900 * t) * ex(t, 0.025) * 0.25
    return sat(sl * 0.7 + th + ping, 1.2)


# ---------------------------------------------------------------- impacto
def explosion_small(rng):
    b = boom(rng, 0.9, 120, 35, 0.2, 2800, 0.1, 0.3, 0.6)
    return sat(b + crackles(rng, 0.9, 30, 1000, 6000, 0.01, 0.35) * 0.5, 1.0)


def explosion_big(rng):
    b = boom(rng, 2.2, 90, 22, 0.55, 3500, 0.25, 0.9, 0.7)
    b2 = np.zeros_like(b)
    mix_at(b2, boom(rng, 1.8, 70, 25, 0.4, 1500, 0.2, 0.7, 0.2), 0.14, 0.6)
    return sat(b + b2 + crackles(rng, 2.2, 55, 800, 5000, 0.015, 0.8) * 0.5, 1.0)


def hit_shield(rng):
    t = tt(0.5)
    out = np.zeros_like(t)
    for i, f in enumerate((1760, 2349, 3136, 4186)):
        trem = 0.6 + 0.4 * np.sin(TAU * (28 + 9 * i) * t)
        out += np.sin(TAU * f * (1 + 0.02 * ex(t, 0.05)) * t) * ex(t, 0.13 - i * 0.015) * trem * (0.5 / (i + 1) ** 0.5)
    sw = np.sin(phase(900 + 2600 * (1 - np.exp(-t / 0.03)))) * ex(t, 0.04) * 0.5
    z = hp(noise(rng, len(t)), 5000) * ex(t, 0.025) * 0.3
    return (out + sw + z) * atk(t, 0.001)


def hit_metal(rng):
    t = tt(0.4)
    out = np.zeros_like(t)
    for i, f in enumerate((612, 1131, 1733, 2612, 3411, 4720)):
        out += np.sin(TAU * f * t) * ex(t, 0.11 / (1 + i * 0.35)) * (0.7 / (1 + i * 0.4))
    cl = bp(noise(rng, len(t)), 2000, 7000) * ex(t, 0.006) * 0.8
    th = np.sin(phase(70 + 100 * np.exp(-t / 0.015))) * ex(t, 0.04) * 0.5
    return sat(out + cl + th, 1.1)


# ---------------------------------------------------------------- morte
def death_infantry(rng):
    t = tt(0.65)
    f = 260 * np.exp(-t / 0.35) + 70
    f = f * (1 + 0.04 * np.sin(TAU * 11 * t))
    ph = phase(f)
    raw = sum(np.sin(ph * k) / k for k in range(1, 12))
    voc = svf(raw, 900 - 450 * (t / 0.65), 3.0) * 2.0
    voc = voc * atk(t, 0.012) * ex(t, 0.22)
    nz = bp(noise(rng, len(t)), 500, 2500) * ex(t, 0.1) * 0.35
    th = np.zeros_like(t)
    mix_at(th, np.sin(phase(90 * np.exp(-tt(0.2) / 0.05) + 40)) * ex(tt(0.2), 0.07) + lp(noise(rng, 8820), 700) * ex(tt(0.2), 0.05) * 0.6, 0.2, 0.9)
    return sat(voc + nz + th, 1.2)


def death_vehicle(rng):
    t = tt(1.1)
    b = boom(rng, 1.1, 110, 32, 0.28, 2200, 0.14, 0.45, 0.5)
    whine = np.sin(phase(900 * np.exp(-t / 0.18) + 60)) * ex(t, 0.2) * 0.25
    cl = np.zeros_like(t)
    for st, g in ((0.1, 0.6), (0.3, 0.45), (0.5, 0.3)):
        mix_at(cl, hit_metal(rng)[:int(0.3 * SR)], st, g)
    return sat(b + whine + cl * 0.6 + crackles(rng, 1.1, 40, 600, 4000, 0.012, 0.5) * 0.5, 1.0)


def death_building(rng):
    t = tt(2.6)
    rum = lp(noise(rng, len(t)), 160) * atk(t, 0.05) * ex(t, 0.9) * 1.6
    rum2 = bp(noise(rng, len(t)), 120, 700) * (0.5 + 0.5 * lp(noise(rng, len(t)), 12) * 5) * ex(t, 1.0) * 0.8
    b = boom(rng, 1.8, 80, 24, 0.5, 1800, 0.2, 0.8, 0.4)
    out = rum + rum2
    mix_at(out, b, 0.0, 1.0)
    mix_at(out, boom(rng, 1.2, 60, 28, 0.3, 900, 0.15, 0.4, 0.1), 0.55, 0.55)
    mix_at(out, boom(rng, 1.0, 60, 30, 0.25, 700, 0.12, 0.3, 0.1), 1.2, 0.4)
    out += crackles(rng, 2.6, 60, 300, 3000, 0.02, 1.1) * 0.7
    return sat(out, 1.0)


# ---------------------------------------------------------------- base
def build_start(rng):
    t = tt(0.7)
    out = np.zeros_like(t)
    for st, g in ((0.0, 0.9), (0.14, 0.7), (0.28, 0.9)):
        mix_at(out, hit_metal(rng)[:int(0.18 * SR)] * ex(tt(0.18), 0.05), st, g)
    f = 180 + 520 * np.clip((t - 0.2) / 0.4, 0, 1)
    out += np.sin(phase(f)) * 0.25 * np.clip((t - 0.2) / 0.05, 0, 1) * ex(np.maximum(t - 0.2, 0), 0.4)
    return out


def build_complete(rng):
    out = np.zeros(int(1.2 * SR))
    mix_at(out, bell(659.3, 1.0, 0.35, 2.0, 1.5), 0.0, 0.8)
    mix_at(out, bell(987.8, 1.1, 0.45, 2.0, 1.5), 0.16, 0.8)
    mix_at(out, bell(1318.5, 1.0, 0.3, 3.0, 1.0), 0.16, 0.25)
    return out


def unit_ready(rng):
    out = np.zeros(int(0.5 * SR))
    mix_at(out, blip(784, 0.16, 0.6), 0.0, 0.7)
    mix_at(out, blip(1175, 0.3, 0.6), 0.12, 0.8)
    mix_at(out, bell(1568, 0.3, 0.1), 0.12, 0.2)
    return out


def upgrade_complete(rng):
    out = np.zeros(int(1.3 * SR))
    for i, f in enumerate((523.3, 659.3, 784, 1046.5)):
        mix_at(out, bell(f, 0.9, 0.3 + 0.05 * i, 2.0, 1.4), 0.1 * i, 0.7)
    mix_at(out, bell(1568, 0.9, 0.5, 3.0, 1.0), 0.3, 0.3)
    return out


def research_complete(rng):
    out = np.zeros(int(1.5 * SR))
    for i, f in enumerate((659.3, 784, 987.8, 1318.5)):
        mix_at(out, bell(f, 1.0, 0.35, 1.5, 1.8), 0.09 * i, 0.6)
    for i in range(7):
        mix_at(out, blip(2000 + 350 * i, 0.05), 0.35 + 0.05 * i, 0.12)
    mix_at(out, bell(1975.5, 1.0, 0.5, 2.0, 1.0), 0.4, 0.35)
    return out


# ---------------------------------------------------------------- ordens
def select(rng):
    t = tt(0.09)
    return (np.sin(TAU * 1100 * t) + 0.4 * np.sin(TAU * 1650 * t)) * ex(t, 0.022) * atk(t, 0.001)


def move_ack(rng):
    out = np.zeros(int(0.2 * SR))
    mix_at(out, blip(520, 0.08, 0.5), 0.0, 0.8)
    mix_at(out, blip(740, 0.1, 0.5), 0.07, 0.9)
    return out


def attack_ack(rng):
    out = np.zeros(int(0.26 * SR))
    for st, f in ((0.0, 210), (0.11, 175)):
        t = tt(0.12)
        s = np.tanh(2.5 * np.sin(phase(f * (1 - 0.15 * t / 0.12)))) * atk(t, 0.003) * ex(t, 0.07)
        mix_at(out, s + np.sin(TAU * f * 3 * t) * 0.15 * ex(t, 0.03), st, 0.8)
    return out


def ability(rng):
    t = tt(0.6)
    sw = svf(noise(rng, len(t)), 400 + 4500 * (t / 0.6) ** 2, 2.0) * np.sin(np.pi * np.minimum(1, t / 0.45)) ** 1.5 * 2.2
    out = sw * 0.8
    mix_at(out, bell(1480, 0.45, 0.15, 3.0, 1.2), 0.3, 0.5)
    return out


# ---------------------------------------------------------------- poderes
def power_ready(rng):
    t = tt(1.5)
    sw = svf(noise(rng, len(t)), 300 + 5500 * np.clip(t / 0.7, 0, 1) ** 2, 2.5) * atk(t, 0.1) * ex(np.maximum(t - 0.7, 0), 0.2) * 1.8
    out = sw * 0.5
    for f, st in ((523.3, 0.5), (659.3, 0.54), (784, 0.58), (1046.5, 0.62)):
        mix_at(out, bell(f, 1.0, 0.45, 2.0, 1.2), st, 0.55)
    return out


def power_strike(rng):
    t = tt(2.6)
    wh = np.sin(phase(3200 * np.exp(-t / 0.35) + 250)) * np.clip(t / 0.05, 0, 1) * (t < 0.7)
    wh = wh * np.minimum(1, (0.7 - t).clip(0) / 0.02) * 0.35
    out = wh.copy()
    mix_at(out, explosion_big(rng)[:int(1.9 * SR)], 0.65, 1.0)
    return sat(out, 1.0)


def power_beam(rng):
    t = tt(2.2)
    f = 90 * (1 + 0.25 * np.clip(t / 0.5, 0, 1))
    hum = np.sin(phase(f) + 2.0 * np.sin(phase(f * 2.0))) * 0.6
    hum += np.sin(phase(f * 4) + 1.5 * np.sin(TAU * 7 * t)) * 0.3
    sh = svf(noise(rng, len(t)), 1200 + 600 * np.sin(TAU * 3 * t), 4.0) * 1.5
    zap = np.tanh(3 * np.sin(phase(1500 + 300 * np.sin(TAU * 9 * t)))) * 0.15
    env = atk(t, 0.25) * np.minimum(1, (2.2 - t) / 0.4)
    return sat((hum + sh * 0.5 + zap) * env, 1.2)


def power_heal(rng):
    out = np.zeros(int(1.8 * SR))
    for i, f in enumerate((523.3, 659.3, 784, 987.8, 1174.7)):
        t = tt(1.2)
        s = np.sin(TAU * f * t) * np.sin(np.pi * np.minimum(1, t / 1.2)) ** 2 + 0.3 * np.sin(TAU * f * 2 * t) * ex(t, 0.2)
        mix_at(out, s * 0.4, 0.12 * i, 1.0)
    return out


def power_emp(rng):
    t = tt(1.3)
    zap = np.tanh(3 * np.sin(phase(3500 * np.exp(-t / 0.18) + 80))) * ex(t, 0.2) * 0.8
    cr = crackles(rng, 1.3, 90, 1500, 9000, 0.004, 0.6) * 0.9
    th = np.sin(phase(35 + 90 * np.exp(-t / 0.04))) * ex(t, 0.2) * 1.1
    return sat(zap + cr + th, 1.2)


def power_spawn(rng):
    t = tt(1.8)
    sw = svf(noise(rng, len(t)), 200 + 4000 * np.clip(t / 0.9, 0, 1) ** 2, 2.0) * atk(t, 0.2)
    sw = sw * np.clip((1.0 - t) / 0.05, 0, 1) * 1.8
    sub = np.sin(phase(40 + 40 * np.clip(t / 0.9, 0, 1))) * atk(t, 0.5) * (t < 1.0) * 0.6
    out = (sw * 0.7 + sub)
    th = boom(rng, 0.8, 100, 32, 0.2, 1800, 0.1, 0.3, 0.5)
    mix_at(out, th, 0.95, 1.0)
    for i, f in enumerate((1568, 1175, 784)):
        mix_at(out, bell(f, 0.7, 0.3, 2.0, 1.3), 1.0 + 0.08 * i, 0.3)
    return sat(out, 1.0)


def teleport(rng):
    t = tt(0.95)
    fc = 300 + 5000 * np.sin(np.pi * np.clip(t / 0.7, 0, 1)) ** 1.2
    sw = svf(noise(rng, len(t)), fc, 3.0) * 2.0 * np.sin(np.pi * np.clip(t / 0.75, 0, 1)) ** 1.2
    ch = np.sin(phase(200 + 1800 * np.clip(t / 0.4, 0, 1) ** 2)) * np.clip(1 - t / 0.55, 0, 1) * 0.35
    out = sw * 0.7 + ch
    mix_at(out, bell(2093, 0.3, 0.1, 2.0, 1.0), 0.65, 0.35)
    return out


def reveal(rng):
    out = np.zeros(int(1.4 * SR))
    for st, g in ((0.0, 0.9), (0.28, 0.4), (0.56, 0.2)):
        t = tt(0.5)
        p = np.sin(TAU * 1250 * t) * ex(t, 0.12) * atk(t, 0.003) + 0.3 * np.sin(TAU * 2500 * t) * ex(t, 0.05)
        mix_at(out, p, st, g)
    t = tt(1.0)
    out[:len(t)] += lp(noise(rng, len(t)), 2000) * np.sin(np.pi * np.clip(t, 0, 1)) ** 2 * 0.06
    return out


# ---------------------------------------------------------------- mapa
def capture(rng):
    out = np.zeros(int(1.4 * SR))
    for i, f in enumerate((392, 523.3, 659.3)):
        mix_at(out, brass(f, 0.3, 0.015, 0.1), 0.11 * i, 0.5)
    for f in (523.3, 659.3, 784, 1046.5):
        mix_at(out, brass(f, 0.8, 0.02, 0.5), 0.34, 0.3)
    mix_at(out, bell(1568, 0.9, 0.4, 2.0, 1.0), 0.34, 0.3)
    return out


def crate(rng):
    out = np.zeros(int(0.8 * SR))
    mix_at(out, bell(1976, 0.2, 0.06, 2.4, 1.2), 0.0, 0.7)
    mix_at(out, bell(2637, 0.6, 0.2, 2.4, 1.2), 0.07, 0.8)
    for i in range(5):
        mix_at(out, blip(3200 + 400 * i, 0.04), 0.15 + 0.04 * i, 0.1)
    return out


# ---------------------------------------------------------------- ui
def ui_click(rng):
    t = tt(0.07)
    return (np.sin(TAU * 1300 * t) * ex(t, 0.012) + hp(noise(rng, len(t)), 3000) * ex(t, 0.003) * 0.4) * atk(t, 0.0008)


def ui_hover(rng):
    t = tt(0.05)
    return np.sin(TAU * 2000 * t) * ex(t, 0.012) * atk(t, 0.003)


def ui_error(rng):
    out = np.zeros(int(0.36 * SR))
    for st in (0.0, 0.15):
        t = tt(0.13)
        s = np.tanh(2 * np.sin(phase(150 * (1 - 0.1 * t / 0.13)))) * atk(t, 0.004) * np.minimum(1, (0.13 - t) / 0.03)
        s += 0.4 * np.sin(TAU * 112 * t) * atk(t, 0.004)
        mix_at(out, s, st, 0.8)
    return out


def ui_open(rng):
    t = tt(0.3)
    sw = svf(noise(rng, len(t)), 600 + 3000 * (t / 0.3) ** 1.5, 2.0) * np.sin(np.pi * np.minimum(1, t / 0.3)) * 1.6
    return sw * 0.8 + np.sin(phase(500 + 700 * (t / 0.3))) * 0.2 * np.sin(np.pi * np.minimum(1, t / 0.3))


# ---------------------------------------------------------------- alertas
def alert_attack(rng):
    out = np.zeros(int(0.95 * SR))
    for i in range(3):
        t = tt(0.2)
        f = 760 if i % 2 == 0 else 600
        s = (np.sin(TAU * f * t) + 0.35 * np.tanh(3 * np.sin(TAU * f * t))) * atk(t, 0.01) * np.minimum(1, (0.2 - t) / 0.05)
        mix_at(out, s, 0.24 * i, 0.8)
    mix_at(out, np.sin(phase(70 + 0 * tt(0.3))) * ex(tt(0.3), 0.15) * 0.4, 0.0, 1.0)
    return out


def alert_info(rng):
    out = np.zeros(int(0.8 * SR))
    mix_at(out, bell(880, 0.5, 0.18, 2.0, 1.0), 0.0, 0.8)
    mix_at(out, bell(1318.5, 0.6, 0.25, 2.0, 1.0), 0.14, 0.8)
    return out


def victory(rng):
    out = np.zeros(int(4.2 * SR))
    seq = ((0.0, 392, 0.35), (0.4, 523.3, 0.35), (0.8, 659.3, 0.35), (1.2, 784, 0.55), (1.8, 659.3, 0.2), (2.05, 784, 0.2))
    for st, f, d in seq:
        mix_at(out, brass(f, d + 0.1, 0.02, 0.08, 0.004), st, 0.6)
        mix_at(out, brass(f / 2, d + 0.1, 0.03, 0.08), st, 0.3)
    for f in (523.3, 659.3, 784, 1046.5, 261.6):
        mix_at(out, brass(f, 1.9, 0.03, 1.2, 0.004), 2.3, 0.35)
    t = tt(2.5)
    mix_at(out, hp(noise(rng, len(t)), 5000) * ex(t, 0.6) * 0.18, 2.3)
    mix_at(out, np.sin(phase(100 * np.exp(-tt(1.2) / 0.1) + 55)) * ex(tt(1.2), 0.4), 2.3, 0.8)
    mix_at(out, bell(2093, 1.8, 0.8, 2.0, 1.0), 2.35, 0.25)
    return sat(out, 1.0)


def defeat(rng):
    out = np.zeros(int(4.2 * SR))
    seq = ((0.0, 440, 0.6), (0.7, 349.2, 0.6), (1.4, 329.6, 0.6), (2.1, 220, 1.8))
    for st, f, d in seq:
        mix_at(out, brass(f, d + 0.3, 0.12, 0.35, 0.006, 8), st, 0.6)
        mix_at(out, brass(f / 2 * 1.0, d + 0.3, 0.15, 0.35, 0.0, 6), st, 0.4)
    mix_at(out, brass(207.7, 1.8, 0.3, 1.0, 0.0, 6), 2.1, 0.25)
    mix_at(out, np.sin(phase(55 + 0 * tt(1.8))) * ex(tt(1.8), 0.9) * atk(tt(1.8), 0.05), 2.1, 0.9)
    return sat(out, 1.0)


def wave_incoming(rng):
    out = np.zeros(int(2.2 * SR))
    for st, d in ((0.0, 0.8), (0.9, 1.2)):
        for f, g in ((110, 0.7), (165, 0.45), (220, 0.35)):
            mix_at(out, brass(f, d, 0.35, 0.4, 0.003, 10), st, g)
        t = tt(d)
        mix_at(out, lp(noise(rng, len(t)), 150) * atk(t, 0.3) * np.minimum(1, (d - t) / 0.3), st, 0.8)
    return sat(out, 1.0)


SOUNDS = {k: v for k, v in dict(globals()).items()
          if callable(v) and k in (
              "shot_rifle shot_laser shot_plasma shot_rocket shot_cannon shot_artillery shot_flame hit_melee "
              "explosion_small explosion_big hit_shield hit_metal death_infantry death_vehicle death_building "
              "build_start build_complete unit_ready upgrade_complete research_complete select move_ack attack_ack ability "
              "power_ready power_strike power_beam power_heal power_emp power_spawn teleport reveal capture crate "
              "ui_click ui_hover ui_error ui_open alert_attack alert_info victory defeat wave_incoming").split()}
