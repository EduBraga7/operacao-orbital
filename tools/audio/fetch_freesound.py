"""Baixa e processa SFX e músicas reais (CC0) da Freesound API v2 para o Operação Orbital.

Uso:
  python tools/audio/fetch_freesound.py [--only=nome1,nome2] [--no-music] [--no-sfx] [--refresh]

Lê FREESOUND_API_KEY do ambiente ou de .env na raiz do projeto.
Todos os sons baixados são estritamente filtrados por licença Creative Commons 0 (CC0).
Salva metadados em tools/audio/freesound_manifest.json.
"""
from __future__ import annotations

import json
import os
import sys
import time
import urllib.parse
import urllib.request
import wave
from pathlib import Path

import numpy as np
from pedalboard import (
    Compressor,
    Distortion,
    Gain,
    HighpassFilter,
    HighShelfFilter,
    Limiter,
    LowpassFilter,
    LowShelfFilter,
    Pedalboard,
    Reverb,
)
from pedalboard.io import AudioFile
from scipy.signal import resample_poly

ROOT = Path(__file__).resolve().parents[2]
RAW_DIR = ROOT / "tools" / "audio" / "_raw"
SFX_DIR = ROOT / "assets" / "audio" / "sfx"
MUSIC_DIR = ROOT / "assets" / "audio" / "music"
MANIFEST_PATH = ROOT / "tools" / "audio" / "freesound_manifest.json"
SR = 44100

ANTI_RETRO = "-retro -8bit -chiptune -8-bit -arcade -nes -gameboy -bitcrush"

# nome: (query, fallback_query, dur_min, dur_max, max_out, variations, profile)
SFX_SPECS: dict[str, tuple[str, str, float, float, float, int, str]] = {
    # armas
    "shot_rifle": ("assault rifle gunshot single", "rifle gunshot", 0.12, 2.0, 0.9, 3, "weapon"),
    "shot_laser": ("sci fi laser blaster shot", "laser gun sci fi", 0.12, 1.8, 0.75, 3, "weapon_scifi"),
    "shot_plasma": ("plasma energy weapon sci fi shot", "energy blaster sci fi", 0.15, 2.0, 0.9, 3, "weapon_scifi"),
    "shot_rocket": ("rocket launcher missile launch whoosh", "missile launch", 0.35, 3.0, 1.5, 3, "weapon"),
    "shot_cannon": ("tank cannon blast shot", "cannon fire boom", 0.35, 3.0, 1.6, 3, "weapon_heavy"),
    "shot_artillery": ("artillery heavy cannon boom", "heavy explosion cannon", 0.5, 4.0, 2.2, 2, "weapon_heavy"),
    "shot_flame": ("flamethrower fire whoosh burst", "fire whoosh flame", 0.35, 3.0, 1.3, 2, "weapon"),
    "hit_melee": ("sword slash metal hit", "blade slash impact", 0.12, 1.6, 0.7, 3, "impact"),
    # impacto
    "explosion_small": ("grenade explosion blast", "small explosion boom", 0.35, 3.2, 1.8, 3, "explosion"),
    "explosion_big": ("massive explosion cinematic boom", "big explosion debris", 0.8, 5.5, 3.2, 3, "explosion"),
    "hit_shield": ("electric zap shield", "force field", 0.12, 2.2, 0.85, 3, "weapon_scifi"),
    "hit_metal": ("metal bullet ricochet impact", "metal clang hit", 0.1, 1.6, 0.7, 3, "impact"),
    # morte
    "death_infantry": ("soldier pain grunt death", "male grunt hurt", 0.15, 2.0, 1.0, 2, "impact"),
    "death_vehicle": ("car crash metal explosion", "metal crash explosion", 0.6, 4.0, 2.2, 2, "explosion"),
    "death_building": ("collapse rubble", "explosion debris", 0.8, 6.0, 3.5, 2, "explosion"),
    # base
    "build_start": ("hydraulic mechanical servo power up", "mechanical machine start", 0.25, 2.5, 1.4, 1, "ui_scifi"),
    "build_complete": ("mechanical lock", "sci fi chime", 0.2, 2.5, 1.5, 1, "ui_scifi"),
    "unit_ready": ("notification chime", "ui chime", 0.2, 2.2, 1.4, 1, "ui_scifi"),
    "upgrade_complete": ("sci fi power up futuristic chime", "power up synth chime", 0.35, 2.8, 1.8, 1, "ui_scifi"),
    "research_complete": ("success chime", "sci fi synth chime", 0.3, 2.8, 1.8, 1, "ui_scifi"),
    # ordens
    "select": ("sci fi ui click interface", "futuristic button click", 0.05, 0.8, 0.35, 2, "ui_clean"),
    "move_ack": ("sci fi interface confirm beep", "futuristic ui confirm", 0.08, 1.0, 0.45, 2, "ui_clean"),
    "attack_ack": ("radar beep", "lock beep", 0.1, 1.5, 0.6, 2, "ui_scifi"),
    "ability": ("energy whoosh", "sci fi whoosh", 0.2, 2.5, 1.2, 1, "power"),
    # poderes
    "power_ready": ("cinematic sci fi charge chime", "energy power ready", 0.4, 3.2, 2.2, 1, "power"),
    "power_strike": ("cinematic huge explosion bass impact", "nuclear explosion boom", 1.0, 6.0, 3.6, 1, "explosion"),
    "power_beam": ("sci fi laser beam energy hum", "plasma beam energy", 0.8, 5.0, 3.2, 1, "power"),
    "power_heal": ("magic shimmer", "healing chime", 0.4, 3.5, 2.2, 1, "ui_scifi"),
    "power_emp": ("emp bass drop sci fi pulse", "sub bass drop cinematic", 0.7, 4.0, 2.8, 1, "power"),
    "power_spawn": ("sci fi warp portal teleport", "sci fi drop whoosh", 0.5, 3.5, 2.2, 1, "power"),
    "teleport": ("teleport whoosh", "warp whoosh", 0.25, 2.5, 1.5, 1, "power"),
    "reveal": ("sonar radar ping sci fi", "radar ping", 0.35, 2.8, 1.8, 1, "ui_scifi"),
    # mapa
    "capture": ("victory chime", "positive chime", 0.35, 3.0, 2.0, 1, "ui_scifi"),
    "crate": ("metal latch unlock pickup chime", "metal click pickup", 0.25, 2.0, 1.2, 1, "ui_scifi"),
    # ui
    "ui_click": ("modern ui button click subtle", "interface click", 0.04, 0.5, 0.22, 1, "ui_clean"),
    "ui_hover": ("soft ui hover tick click", "subtle tick click", 0.03, 0.4, 0.16, 1, "ui_clean"),
    "ui_error": ("sci fi error deny buzzer", "interface error buzz", 0.12, 1.2, 0.55, 1, "ui_clean"),
    "ui_open": ("menu whoosh", "soft whoosh", 0.1, 1.2, 0.55, 1, "ui_clean"),
    # alertas/fim
    "alert_attack": ("sci fi alarm warning siren", "red alert alarm", 0.5, 3.8, 2.2, 1, "alert"),
    "alert_info": ("sci fi notification ping radar", "interface notification ping", 0.2, 1.6, 0.9, 1, "ui_scifi"),
    "victory": ("orchestral victory fanfare cinematic", "epic brass fanfare", 1.2, 6.0, 4.4, 1, "fanfare"),
    "defeat": ("dark horn", "sad brass", 1.0, 6.0, 4.4, 1, "fanfare"),
    "wave_incoming": ("cinematic braam war horn", "deep war horn", 0.8, 4.5, 3.0, 1, "alert"),
}

# nome: (query, fallback_query, target_dur)
MUSIC_SPECS: dict[str, tuple[str, str, float]] = {
    "menu": ("space ambient sci fi cinematic pad music", "ambient space drone music", 72.0),
    "battle": ("epic orchestral action battle music", "cinematic action trailer music", 76.0),
    "tension": ("dark sci fi suspense cinematic tension music", "dark ambient suspense drone", 72.0),
}


def load_api_key() -> str:
    key = os.environ.get("FREESOUND_API_KEY", "").strip()
    if key:
        return key
    env_file = ROOT / ".env"
    if env_file.exists():
        for line in env_file.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if line.startswith("FREESOUND_API_KEY="):
                return line.split("=", 1)[1].strip().strip('"').strip("'")
    raise RuntimeError("FREESOUND_API_KEY não encontrada no ambiente nem em .env")


def api_get(path: str, params: dict, token: str) -> dict:
    params = dict(params)
    params["token"] = token
    url = f"https://freesound.org/apiv2/{path}?{urllib.parse.urlencode(params)}"
    req = urllib.request.Request(url, headers={"User-Agent": "OperacaoOrbitalAudio/1.0"})
    with urllib.request.urlopen(req, timeout=25) as resp:
        return json.loads(resp.read().decode("utf-8"))


def search_cc0(query: str, dur_min: float, dur_max: float, token: str, page_size: int = 12, exclude_retro: bool = True) -> list[dict]:
    q = f"{query} {ANTI_RETRO}" if exclude_retro else query
    flt = f'license:"Creative Commons 0" duration:[{dur_min} TO {dur_max}]'
    data = api_get(
        "search/text/",
        {
            "query": q,
            "filter": flt,
            "sort": "score",
            "fields": "id,name,username,duration,avg_rating,num_ratings,num_downloads,previews,url,tags",
            "page_size": page_size,
        },
        token,
    )
    results = data.get("results", [])
    # Prioriza qualidade (downloads + avaliação) sem perder relevância
    def score_item(r: dict) -> float:
        dl = float(r.get("num_downloads", 0))
        rt = float(r.get("avg_rating", 0))
        nr = float(r.get("num_ratings", 0))
        name = (r.get("name") or "").lower()
        tags = " ".join(r.get("tags") or []).lower()
        penalty = 0.0
        for bad in ("8bit", "8-bit", "chiptune", "retro", "nes", "voice", "talking", "speech"):
            if bad in name or bad in tags:
                penalty += 5.0
        return np.log1p(dl) * 0.7 + rt * min(nr, 10) * 0.15 - penalty

    results.sort(key=score_item, reverse=True)
    return results


def download_preview(item: dict, dest: Path) -> Path:
    previews = item.get("previews") or {}
    url = previews.get("preview-hq-ogg") or previews.get("preview-hq-mp3") or previews.get("preview-lq-ogg")
    if not url:
        raise RuntimeError(f"Sem preview para som {item['id']}")
    ext = ".ogg" if url.endswith(".ogg") else ".mp3"
    out = dest.with_suffix(ext)
    if out.exists() and out.stat().st_size > 1000:
        return out
    out.parent.mkdir(parents=True, exist_ok=True)
    req = urllib.request.Request(url, headers={"User-Agent": "OperacaoOrbitalAudio/1.0"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        out.write_bytes(resp.read())
    return out


def read_audio(path: Path) -> tuple[np.ndarray, int]:
    """Retorna array float32 shape (channels, samples) e sample_rate."""
    with AudioFile(str(path)) as f:
        audio = f.read(f.frames)
        sr = f.samplerate
    if audio.ndim == 1:
        audio = audio[np.newaxis, :]
    return audio.astype(np.float32), int(sr)


def resample_to_sr(audio: np.ndarray, sr: int, target_sr: int = SR) -> np.ndarray:
    if sr == target_sr:
        return audio
    g = int(np.gcd(sr, target_sr))
    up = target_sr // g
    down = sr // g
    chans = [resample_poly(audio[c], up, down).astype(np.float32) for c in range(audio.shape[0])]
    return np.stack(chans, axis=0)


def trim_sfx(x: np.ndarray, max_out: float) -> np.ndarray:
    """Remove silêncio inicial/final, limita duração e aplica fades limpos."""
    mono = np.abs(x)
    peak = float(np.max(mono))
    if peak < 1e-5:
        return x[: int(0.1 * SR)]
    norm = mono / peak
    # Onset: primeiro ponto acima de -32 dB (~0.025), recuando 5 ms
    above = np.flatnonzero(norm > 0.025)
    start = max(0, int(above[0]) - int(0.005 * SR)) if len(above) > 0 else 0
    # Fim: último ponto acima de -44 dB (~0.006), com margem de 40 ms
    above_end = np.flatnonzero(norm > 0.006)
    end = min(len(x), int(above_end[-1]) + int(0.04 * SR)) if len(above_end) > 0 else len(x)
    if end - start < int(0.06 * SR):
        end = min(len(x), start + int(0.12 * SR))
    y = x[start:end].copy()
    max_n = int(round(max_out * SR))
    if len(y) > max_n:
        y = y[:max_n]
        fade_n = min(int(0.12 * SR), len(y) // 3)
        y[-fade_n:] *= np.linspace(1.0, 0.0, fade_n, dtype=np.float32) ** 1.6
    # Micro fades contra cliques
    fi = min(int(0.002 * SR), len(y) // 4)
    fo = min(int(0.025 * SR), len(y) // 3)
    if fi > 1:
        y[:fi] *= np.linspace(0.0, 1.0, fi, dtype=np.float32)
    if fo > 1:
        y[-fo:] *= np.linspace(1.0, 0.0, fo, dtype=np.float32) ** 1.4
    return y


def make_board(profile: str) -> Pedalboard:
    if profile == "weapon":
        return Pedalboard([
            HighpassFilter(cutoff_frequency_hz=45.0),
            LowShelfFilter(cutoff_frequency_hz=130.0, gain_db=2.5),
            Compressor(threshold_db=-14.0, ratio=3.5, attack_ms=2.0, release_ms=70.0),
            Distortion(drive_db=3.0),
            Limiter(threshold_db=-1.2, release_ms=60.0),
        ])
    if profile == "weapon_heavy":
        return Pedalboard([
            HighpassFilter(cutoff_frequency_hz=32.0),
            LowShelfFilter(cutoff_frequency_hz=110.0, gain_db=4.0),
            Compressor(threshold_db=-14.0, ratio=4.0, attack_ms=3.0, release_ms=110.0),
            Distortion(drive_db=3.5),
            Reverb(room_size=0.35, damping=0.65, wet_level=0.12, dry_level=0.95),
            Limiter(threshold_db=-1.0, release_ms=80.0),
        ])
    if profile == "weapon_scifi":
        return Pedalboard([
            HighpassFilter(cutoff_frequency_hz=55.0),
            HighShelfFilter(cutoff_frequency_hz=4500.0, gain_db=2.0),
            Compressor(threshold_db=-15.0, ratio=3.0, attack_ms=2.0, release_ms=60.0),
            Limiter(threshold_db=-1.2, release_ms=50.0),
        ])
    if profile == "explosion":
        return Pedalboard([
            HighpassFilter(cutoff_frequency_hz=28.0),
            LowShelfFilter(cutoff_frequency_hz=95.0, gain_db=4.5),
            Compressor(threshold_db=-15.0, ratio=4.0, attack_ms=4.0, release_ms=140.0),
            Distortion(drive_db=4.0),
            Reverb(room_size=0.45, damping=0.6, wet_level=0.14, dry_level=0.95),
            Limiter(threshold_db=-1.0, release_ms=90.0),
        ])
    if profile == "impact":
        return Pedalboard([
            HighpassFilter(cutoff_frequency_hz=45.0),
            Compressor(threshold_db=-14.0, ratio=3.5, attack_ms=1.5, release_ms=60.0),
            Limiter(threshold_db=-1.2, release_ms=50.0),
        ])
    if profile == "power":
        return Pedalboard([
            HighpassFilter(cutoff_frequency_hz=35.0),
            LowShelfFilter(cutoff_frequency_hz=110.0, gain_db=3.0),
            Reverb(room_size=0.5, damping=0.55, wet_level=0.16, dry_level=0.95),
            Limiter(threshold_db=-1.0, release_ms=80.0),
        ])
    if profile == "ui_clean":
        return Pedalboard([
            HighpassFilter(cutoff_frequency_hz=90.0),
            HighShelfFilter(cutoff_frequency_hz=5000.0, gain_db=1.5),
            Limiter(threshold_db=-1.5, release_ms=40.0),
        ])
    if profile in ("ui_scifi", "alert", "fanfare"):
        return Pedalboard([
            HighpassFilter(cutoff_frequency_hz=55.0),
            Compressor(threshold_db=-16.0, ratio=2.5, attack_ms=5.0, release_ms=90.0),
            Reverb(room_size=0.35, damping=0.6, wet_level=0.10, dry_level=0.95),
            Limiter(threshold_db=-1.2, release_ms=70.0),
        ])
    return Pedalboard([Limiter(threshold_db=-1.2)])


def process_sfx(raw_path: Path, max_out: float, profile: str) -> np.ndarray:
    audio, sr = read_audio(raw_path)
    audio = resample_to_sr(audio, sr, SR)
    mono = np.mean(audio, axis=0)
    mono = mono - float(np.mean(mono))
    trimmed = trim_sfx(mono, max_out)
    # Normaliza antes do pedalboard para comportamento consistente do compressor
    pk = float(np.max(np.abs(trimmed)))
    if pk > 1e-5:
        trimmed = trimmed * (0.85 / pk)
    board = make_board(profile)
    # Padding curto no fim se houver reverb, depois corta dentro do max_out
    pad = np.zeros(int(0.15 * SR), dtype=np.float32)
    proc = board(np.concatenate([trimmed, pad])[np.newaxis, :], SR)[0]
    proc = trim_sfx(proc, max_out)
    pk2 = float(np.max(np.abs(proc)))
    if pk2 > 1e-5:
        proc = proc * (0.89 / pk2)
    return proc


def process_music(raw_path: Path, target_dur: float) -> np.ndarray:
    """Processa música para estéreo 44.1kHz com loop sem emenda (crossfade equal-power)."""
    audio, sr = read_audio(raw_path)
    audio = resample_to_sr(audio, sr, SR)
    if audio.shape[0] == 1:
        audio = np.repeat(audio, 2, axis=0)
    else:
        audio = audio[:2]

    # Remove silêncio inicial
    env = np.max(np.abs(audio), axis=0)
    pk = float(np.max(env))
    if pk > 1e-5:
        above = np.flatnonzero(env > pk * 0.03)
        if len(above) > 0:
            audio = audio[:, max(0, int(above[0]) - int(0.05 * SR)) :]

    xfade = int(2.5 * SR)
    target_n = int(round(target_dur * SR))

    # Se a faixa for menor que target_n + xfade, ajusta para o tamanho disponível (min 60s)
    avail = audio.shape[1]
    if avail < int(62.5 * SR):
        # Repete com crossfade para atingir pelo menos 65s
        reps = int(np.ceil((target_n + xfade) / max(avail - xfade, SR)))
        parts = [audio]
        for _ in range(reps - 1):
            parts.append(audio)
        stitched = parts[0]
        for nxt in parts[1:]:
            ov = min(xfade, stitched.shape[1] // 3, nxt.shape[1] // 3)
            t = np.linspace(0.0, np.pi * 0.5, ov, dtype=np.float32)
            fade_out = np.cos(t)[np.newaxis, :]
            fade_in = np.sin(t)[np.newaxis, :]
            blend = stitched[:, -ov:] * fade_out + nxt[:, :ov] * fade_in
            stitched = np.concatenate([stitched[:, :-ov], blend, nxt[:, ov:]], axis=1)
        audio = stitched

    # Corta target_n + xfade e faz overlap-add do fim no início (loop perfeito)
    use_n = min(target_n, max(int(62 * SR), audio.shape[1] - xfade))
    body = audio[:, :use_n].copy()
    tail = audio[:, use_n : use_n + xfade]
    ov = tail.shape[1]
    if ov > 100:
        t = np.linspace(0.0, np.pi * 0.5, ov, dtype=np.float32)
        body[:, :ov] = body[:, :ov] * np.sin(t)[np.newaxis, :] + tail * np.cos(t)[np.newaxis, :]

    # Masterização suave para -16 dBFS RMS
    board = Pedalboard([
        HighpassFilter(cutoff_frequency_hz=30.0),
        LowpassFilter(cutoff_frequency_hz=17500.0),
        Compressor(threshold_db=-18.0, ratio=2.0, attack_ms=15.0, release_ms=180.0),
        Limiter(threshold_db=-1.5, release_ms=120.0),
    ])
    body = board(body, SR)
    rms = float(np.sqrt(np.mean(body ** 2)))
    if rms > 1e-5:
        target_rms = 10 ** (-16.0 / 20.0)
        gain = min(target_rms / rms, 0.9 / max(float(np.max(np.abs(body))), 1e-5))
        body = np.clip(body * gain, -0.95, 0.95)
    return body


def write_wav_mono(path: Path, x: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = np.clip(np.round(x * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def write_wav_stereo(path: Path, x: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    inter = np.empty((x.shape[1] * 2,), dtype=np.float32)
    inter[0::2] = x[0]
    inter[1::2] = x[1]
    pcm = np.clip(np.round(inter * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def main() -> None:
    args = sys.argv[1:]
    only = None
    do_sfx = "--no-sfx" not in args
    do_music = "--no-music" not in args
    for a in args:
        if a.startswith("--only="):
            only = set(a.split("=", 1)[1].split(","))

    token = load_api_key()
    manifest: dict = {}
    if MANIFEST_PATH.exists():
        try:
            manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
        except Exception:
            manifest = {}
    manifest.setdefault("sfx", {})
    manifest.setdefault("music", {})

    used_ids: set[int] = set()

    if do_sfx:
        for name, (q, fb, dmin, dmax, max_out, variations, profile) in SFX_SPECS.items():
            if only is not None and name not in only:
                continue
            print(f"[SFX] {name} (buscando '{q}')...", flush=True)
            results = search_cc0(q, dmin, dmax, token, page_size=15)
            if len(results) < variations:
                results2 = search_cc0(fb, max(0.03, dmin * 0.5), dmax * 1.8, token, page_size=15)
                seen = {r["id"] for r in results}
                results.extend([r for r in results2 if r["id"] not in seen])
            if not results:
                print(f"  AVISO: nenhum resultado CC0 para {name}, mantendo arquivo atual!", flush=True)
                continue

            picked = []
            for r in results:
                if r["id"] in used_ids and len(results) > variations:
                    continue
                picked.append(r)
                used_ids.add(r["id"])
                if len(picked) >= variations:
                    break
            if not picked:
                picked = results[:variations]

            entries = []
            for idx, item in enumerate(picked):
                raw_path = download_preview(item, RAW_DIR / "sfx" / f"{name}_{idx}_{item['id']}")
                wav = process_sfx(raw_path, max_out, profile)
                out_name = f"{name}.wav" if idx == 0 else f"{name}_{idx}.wav"
                write_wav_mono(SFX_DIR / out_name, wav)
                entries.append({
                    "file": out_name,
                    "id": item["id"],
                    "name": item["name"],
                    "author": item["username"],
                    "url": item["url"],
                    "dur": round(len(wav) / SR, 3),
                })
                print(f"  -> {out_name} ({len(wav)/SR:.2f}s) <= #{item['id']} '{item['name']}' by {item['username']}", flush=True)
            manifest["sfx"][name] = entries
            time.sleep(0.15)

    if do_music:
        for name, (q, fb, target_dur) in MUSIC_SPECS.items():
            if only is not None and name not in only:
                continue
            print(f"[MUSIC] {name} (buscando '{q}')...", flush=True)
            results = search_cc0(q, 58.0, 260.0, token, page_size=15)
            if not results:
                results = search_cc0(fb, 35.0, 300.0, token, page_size=15)
            if not results:
                print(f"  AVISO: nenhuma música CC0 para {name}!", flush=True)
                continue
            item = next((r for r in results if r["id"] not in used_ids), results[0])
            used_ids.add(item["id"])
            raw_path = download_preview(item, RAW_DIR / "music" / f"{name}_{item['id']}")
            wav = process_music(raw_path, target_dur)
            write_wav_stereo(MUSIC_DIR / f"{name}.wav", wav)
            manifest["music"][name] = {
                "file": f"{name}.wav",
                "id": item["id"],
                "name": item["name"],
                "author": item["username"],
                "url": item["url"],
                "dur": round(wav.shape[1] / SR, 2),
            }
            print(f"  -> {name}.wav ({wav.shape[1]/SR:.1f}s) <= #{item['id']} '{item['name']}' by {item['username']}", flush=True)
            time.sleep(0.2)

    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    print("Concluído! Manifesto salvo em", MANIFEST_PATH)


if __name__ == "__main__":
    main()
