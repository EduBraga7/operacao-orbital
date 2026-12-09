"""Gera falas individuais em pt-BR 100% NATIVO para cada uma das 24 unidades.

Motores (todos 100% brasileiros, sem sotaque estrangeiro):
  - Piper TTS offline (masculinas): pt_BR-cadu-medium, pt_BR-faber-medium, pt_BR-jeff-medium
  - Edge TTS (femininas): pt-BR-ThalitaMultilingualNeural, pt-BR-FranciscaNeural

Salva em assets/audio/voices/<unit_id>_<acao>_<idx>.wav (44,1 kHz / 16-bit mono).

Uso:
  python tools/audio/generate_voices.py [--only=cet_riflemen,cet_titan] [--force]
"""
from __future__ import annotations

import asyncio
import sys
import wave
from pathlib import Path

import edge_tts
import numpy as np
from pedalboard import (
    Chorus,
    Compressor,
    Distortion,
    HighpassFilter,
    HighShelfFilter,
    Limiter,
    LowpassFilter,
    LowShelfFilter,
    Pedalboard,
    Phaser,
    PitchShift,
    Reverb,
)
from pedalboard.io import AudioFile
from piper_tts import PiperVoice, SynthesisConfig
from scipy.signal import resample_poly

ROOT = Path(__file__).resolve().parents[2]
PIPER_DIR = ROOT / "tools" / "audio" / "_raw" / "piper_models"
RAW_DIR = ROOT / "tools" / "audio" / "_raw" / "voices_ptbr"
OUT_DIR = ROOT / "assets" / "audio" / "voices"
SR = 44100

# unit_id -> (engine_voice, speed_param, pitch_semitones, dsp_mode, {select, move, attack})
# speed_param: float length_scale para piper (menor = mais rápido); str rate para edge (ex: "+8%")
UNIT_VOICES: dict[str, tuple[str, float | str, float, str, dict[str, list[str]]]] = {
    # ===================== CET (Comando Expedicionário Terrestre) =====================
    "cet_riflemen": (
        "piper:pt_BR-cadu-medium", 0.92, 0.0, "radio_clean",
        {
            "select": ["Fuzileiros prontos!", "Às ordens, comandante!"],
            "move": ["Entendido, avançando!", "Indo para a posição!"],
            "attack": ["Fogo à vontade!", "Alvo na mira!"],
        },
    ),
    "cet_engineers": (
        "piper:pt_BR-faber-medium", 0.95, 0.8, "radio_clean",
        {
            "select": ["Engenheiros na escuta.", "Ferramentas prontas!"],
            "move": ["A caminho do setor.", "Indo para lá!"],
            "attack": ["Interceptando ameaça!", "Defendendo posição!"],
        },
    ),
    "cet_rocketeers": (
        "piper:pt_BR-jeff-medium", 0.92, 0.5, "radio_clean",
        {
            "select": ["Mísseis carregados!", "Cadê os blindados?"],
            "move": ["Movendo bateria!", "Partiu, comandante!"],
            "attack": ["Lançando foguete!", "Vai explodir!"],
        },
    ),
    "cet_falcon": (
        "edge:pt-BR-ThalitaMultilingualNeural", "+8%", 0.0, "radio_clean",
        {
            "select": ["Falcão pronto pra acelerar!", "Motor ligado, senhor."],
            "move": ["Pisando fundo!", "Já tô chegando!"],
            "attack": ["Rajada no alvo!", "Abrindo caminho!"],
        },
    ),
    "cet_titan": (
        "piper:pt_BR-jeff-medium", 1.06, -2.0, "radio_heavy",
        {
            "select": ["Tanque Titã operacional.", "Blindagem intacta, comandante."],
            "move": ["Avançando com força total!", "Nada para um Titã."],
            "attack": ["Canhão principal pronto!", "Reduzindo alvo a pó!"],
        },
    ),
    "cet_bastion": (
        "piper:pt_BR-faber-medium", 1.04, -1.5, "radio_heavy",
        {
            "select": ["Artilharia Bastião pronta.", "Passe as coordenadas."],
            "move": ["Reposicionando canhões.", "Em marcha pesada."],
            "attack": ["Fogo de barragem!", "Chuva de aço!"],
        },
    ),
    "cet_wasp": (
        "edge:pt-BR-FranciscaNeural", "+8%", 0.5, "radio_air",
        {
            "select": ["Vespa nos céus!", "Pronta para interceptar."],
            "move": ["Mudando de rota!", "Velocidade máxima!"],
            "attack": ["Alvo travado!", "Mergulhando no ataque!"],
        },
    ),
    "cet_condor": (
        "piper:pt_BR-cadu-medium", 1.04, -1.8, "radio_air",
        {
            "select": ["Condor em órbita baixa.", "Compartimento de bombas cheio."],
            "move": ["Rumo ao objetivo.", "Voando para a zona."],
            "attack": ["Liberando carga explosiva!", "Bombardeio iniciado!"],
        },
    ),
    # ===================== CX (Coletivo Xenotécnico) =====================
    "cx_stingers": (
        "edge:pt-BR-FranciscaNeural", "+10%", 0.8, "psionic",
        {
            "select": ["O enxame aguarda.", "Lâminas prontas."],
            "move": ["Avançamos em silêncio.", "Velozes como o vento."],
            "attack": ["Retalhar o inimigo!", "Pelo enxame!"],
        },
    ),
    "cx_weavers": (
        "edge:pt-BR-ThalitaMultilingualNeural", "-4%", -0.5, "psionic",
        {
            "select": ["Tecemos a luz.", "Os escudos protegem."],
            "move": ["Fluindo adiante.", "Guiamos o coro."],
            "attack": ["Dissipar a ameaça.", "A energia julga."],
        },
    ),
    "cx_plasma_hunters": (
        "piper:pt_BR-cadu-medium", 0.96, -1.0, "psionic",
        {
            "select": ["Caçadores atentos.", "O plasma arde."],
            "move": ["Rastreando a presa.", "Em perseguição."],
            "attack": ["Queimar tudo!", "Disparo de plasma!"],
        },
    ),
    "cx_specter": (
        "edge:pt-BR-ThalitaMultilingualNeural", "+4%", 1.0, "psionic",
        {
            "select": ["Espectro em fase.", "Ninguém nos vê."],
            "move": ["Deslizando nas sombras.", "Como um fantasma."],
            "attack": ["Ataque súbito!", "Eles não vão escapar!"],
        },
    ),
    "cx_colossus": (
        "piper:pt_BR-jeff-medium", 1.12, -2.8, "psionic_deep",
        {
            "select": ["O Colosso desperta.", "Nossa força é absoluta."],
            "move": ["A terra treme.", "Marchando pelo Coletivo."],
            "attack": ["Aniquilação total!", "Esmagar os inferiores!"],
        },
    ),
    "cx_phase_blade": (
        "piper:pt_BR-faber-medium", 0.96, -0.5, "psionic",
        {
            "select": ["Lâmina pronta para o corte.", "Honra ao Coletivo."],
            "move": ["Cruzando o espaço.", "Em um piscar de olhos."],
            "attack": ["Corte dimensional!", "Fim da linha!"],
        },
    ),
    "cx_manta": (
        "edge:pt-BR-FranciscaNeural", "+0%", -0.8, "psionic",
        {
            "select": ["Arraia nos céus.", "Planando sobre a batalha."],
            "move": ["Seguindo as correntes.", "Sob os astros."],
            "attack": ["Descarga orbital!", "Atacando do alto!"],
        },
    ),
    "cx_devastator": (
        "piper:pt_BR-faber-medium", 1.10, -2.5, "psionic_deep",
        {
            "select": ["O Devastador chegou.", "O céu pertence ao Coletivo."],
            "move": ["Trazendo o juízo.", "Sombra sobre o campo."],
            "attack": ["Fogo celeste!", "Que nada reste!"],
        },
    ),
    # ===================== VS (Vanguarda Sintética) =====================
    "vs_sentinels": (
        "piper:pt_BR-cadu-medium", 0.94, 0.5, "synthetic",
        {
            "select": ["Sentinela ativo.", "Sensores calibrados."],
            "move": ["Deslocamento confirmado.", "Rota otimizada."],
            "attack": ["Alvo hostil marcado.", "Neutralizando."],
        },
    ),
    "vs_menders": (
        "edge:pt-BR-FranciscaNeural", "+4%", 0.5, "synthetic",
        {
            "select": ["Reparador pronto.", "Nanites carregados."],
            "move": ["Indo restaurar unidades.", "Em trânsito."],
            "attack": ["Defesa de emergência.", "Repelindo hostil."],
        },
    ),
    "vs_lancers": (
        "piper:pt_BR-faber-medium", 0.95, 0.0, "synthetic",
        {
            "select": ["Lanceiro online.", "Feixe fotônico pronto."],
            "move": ["Avançando em rede.", "Coordenadas recebidas."],
            "attack": ["Disparando feixe!", "Perfurando alvo!"],
        },
    ),
    "vs_strider": (
        "edge:pt-BR-ThalitaMultilingualNeural", "+8%", 0.8, "synthetic",
        {
            "select": ["Aracnídeo pronto pro salto.", "Servos no limite."],
            "move": ["Saltando para o setor!", "Movimento rápido."],
            "attack": ["Emboscada iniciada!", "Atacando!"],
        },
    ),
    "vs_monolith": (
        "piper:pt_BR-jeff-medium", 1.12, -3.0, "synthetic_deep",
        {
            "select": ["Monólito operacional.", "Núcleo de cerco ativo."],
            "move": ["Deslocamento pesado.", "Estabilizando posição."],
            "attack": ["Protocolo de destruição.", "Varrendo área!"],
        },
    ),
    "vs_swarmer": (
        "piper:pt_BR-cadu-medium", 0.98, -1.2, "synthetic",
        {
            "select": ["Enxameador pronto.", "Drones em espera."],
            "move": ["Avançando com o enxame.", "Novo ponto definido."],
            "attack": ["Liberando drones!", "Cercar o alvo!"],
        },
    ),
    "vs_prism": (
        "edge:pt-BR-ThalitaMultilingualNeural", "+4%", -0.5, "synthetic",
        {
            "select": ["Prisma em patrulha.", "Óptica alinhada."],
            "move": ["Ajustando altitude.", "Em vigilância."],
            "attack": ["Focando feixe!", "Interceptação aérea!"],
        },
    ),
    "vs_ark": (
        "piper:pt_BR-jeff-medium", 1.08, -2.2, "synthetic_deep",
        {
            "select": ["Arca Ômega online.", "A Matriz comanda."],
            "move": ["Avançando sobre o campo.", "Curso definitivo."],
            "attack": ["Poder máximo!", "Erradicar resistência!"],
        },
    ),
}

_PIPER_CACHE: dict[str, PiperVoice] = {}


def get_piper(model_name: str) -> PiperVoice:
    if model_name not in _PIPER_CACHE:
        onnx_path = PIPER_DIR / f"{model_name}.onnx"
        if not onnx_path.exists():
            raise FileNotFoundError(f"Modelo Piper ausente: {onnx_path}")
        _PIPER_CACHE[model_name] = PiperVoice.load(str(onnx_path))
    return _PIPER_CACHE[model_name]


def read_mono_44k(path: Path) -> np.ndarray:
    with AudioFile(str(path)) as f:
        audio = f.read(f.frames)
        sr = int(f.samplerate)
    mono = np.mean(audio, axis=0).astype(np.float32) if audio.ndim == 2 else audio.astype(np.float32)
    if sr != SR:
        g = int(np.gcd(sr, SR))
        mono = resample_poly(mono, SR // g, sr // g).astype(np.float32)
    return mono


def trim_voice(x: np.ndarray) -> np.ndarray:
    pk = float(np.max(np.abs(x)))
    if pk < 1e-5:
        return x
    above = np.flatnonzero((np.abs(x) / pk) > 0.02)
    if len(above) == 0:
        return x
    start = max(0, int(above[0]) - int(0.015 * SR))
    end = min(len(x), int(above[-1]) + int(0.06 * SR))
    return x[start:end].copy()


def comms_click(rng: np.random.Generator, dur_s: float = 0.020, freq: float = 1450.0) -> np.ndarray:
    n = int(round(dur_s * SR))
    t = np.arange(n, dtype=np.float32) / SR
    env = np.sin(np.pi * t / dur_s) ** 1.5
    return (rng.uniform(-1.0, 1.0, n).astype(np.float32) * 0.07 + np.sin(2.0 * np.pi * freq * t, dtype=np.float32) * 0.04) * env


def process_voice(raw_path: Path, pitch_st: float, mode: str, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    x = trim_voice(read_mono_44k(raw_path))
    x = x - float(np.mean(x))
    pk = float(np.max(np.abs(x)))
    if pk > 1e-5:
        x = x * (0.82 / pk)

    fx: list = []
    if abs(pitch_st) >= 0.15:
        fx.append(PitchShift(semitones=pitch_st))

    if mode in ("radio_clean", "radio_heavy", "radio_air"):
        lo = 150.0 if mode == "radio_heavy" else (250.0 if mode == "radio_air" else 180.0)
        hi = 5400.0 if mode == "radio_heavy" else (6400.0 if mode == "radio_air" else 5800.0)
        fx.extend([
            HighpassFilter(cutoff_frequency_hz=lo),
            LowpassFilter(cutoff_frequency_hz=hi),
            LowShelfFilter(cutoff_frequency_hz=220.0, gain_db=3.5 if mode == "radio_heavy" else 1.0),
            HighShelfFilter(cutoff_frequency_hz=3200.0, gain_db=2.0),
            Compressor(threshold_db=-16.0, ratio=3.5, attack_ms=3.0, release_ms=80.0),
            Distortion(drive_db=1.6),
            Limiter(threshold_db=-1.2, release_ms=60.0),
        ])
        y = Pedalboard(fx)(x[np.newaxis, :], SR)[0]
        sq_in = comms_click(rng, 0.018, 1750.0 if mode == "radio_air" else 1350.0)
        y = np.concatenate([sq_in, y])
    elif mode in ("psionic", "psionic_deep"):
        fx.extend([
            HighpassFilter(cutoff_frequency_hz=85.0),
            LowShelfFilter(cutoff_frequency_hz=180.0, gain_db=4.0 if mode == "psionic_deep" else 0.0),
            Chorus(rate_hz=1.2, depth=0.30, centre_delay_ms=8.5, feedback=0.22, mix=0.36),
            Reverb(room_size=0.56, damping=0.45, wet_level=0.24, dry_level=0.90),
            HighShelfFilter(cutoff_frequency_hz=4500.0, gain_db=2.0),
            Compressor(threshold_db=-16.0, ratio=3.0, attack_ms=6.0, release_ms=110.0),
            Limiter(threshold_db=-1.2, release_ms=80.0),
        ])
        pad = np.zeros(int(0.32 * SR), dtype=np.float32)
        y = Pedalboard(fx)(np.concatenate([x, pad])[np.newaxis, :], SR)[0]
    elif mode in ("synthetic", "synthetic_deep"):
        t = np.arange(len(x), dtype=np.float32) / SR
        ring_f = 52.0 if mode == "synthetic_deep" else 74.0
        ring = 0.85 * x + 0.15 * (x * np.sin(2.0 * np.pi * ring_f * t))
        fx.extend([
            HighpassFilter(cutoff_frequency_hz=120.0 if mode == "synthetic_deep" else 180.0),
            LowpassFilter(cutoff_frequency_hz=5800.0),
            LowShelfFilter(cutoff_frequency_hz=180.0, gain_db=3.5 if mode == "synthetic_deep" else 0.0),
            Phaser(rate_hz=0.7, depth=0.45, centre_frequency_hz=1000.0, feedback=0.38, mix=0.34),
            Compressor(threshold_db=-16.0, ratio=3.5, attack_ms=2.5, release_ms=70.0),
            Distortion(drive_db=1.6),
            Limiter(threshold_db=-1.2, release_ms=60.0),
        ])
        y = Pedalboard(fx)(ring[np.newaxis, :], SR)[0]
    else:
        y = Pedalboard(fx)(x[np.newaxis, :], SR)[0] if fx else x

    y = trim_voice(y)
    fi = min(int(0.004 * SR), len(y) // 4)
    fo = min(int(0.03 * SR), len(y) // 3)
    if fi > 1:
        y[:fi] *= np.linspace(0.0, 1.0, fi, dtype=np.float32)
    if fo > 1:
        y[-fo:] *= np.linspace(1.0, 0.0, fo, dtype=np.float32) ** 1.4
    pk2 = float(np.max(np.abs(y)))
    if pk2 > 1e-5:
        y = y * (0.88 / pk2)
    return y


def write_wav_mono(path: Path, x: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = np.clip(np.round(x * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


async def synth_edge(sem: asyncio.Semaphore, raw_path: Path, text: str, voice: str, rate: str, force: bool) -> None:
    async with sem:
        if force or not raw_path.exists() or raw_path.stat().st_size < 500:
            for attempt in range(4):
                try:
                    comm = edge_tts.Communicate(text, voice=voice, rate=rate)
                    await comm.save(str(raw_path))
                    break
                except Exception:
                    if attempt == 3:
                        raise
                    await asyncio.sleep(1.0 + attempt * 1.0)
            await asyncio.sleep(0.2)


def synth_piper(raw_path: Path, text: str, model_name: str, length_scale: float, force: bool) -> None:
    if force or not raw_path.exists() or raw_path.stat().st_size < 500:
        v = get_piper(model_name)
        cfg = SynthesisConfig(length_scale=length_scale)
        with wave.open(str(raw_path), "wb") as wf:
            v.synthesize_wav(text, wf, syn_config=cfg)


async def main() -> None:
    args = sys.argv[1:]
    only = None
    force = "--force" in args
    for a in args:
        if a.startswith("--only="):
            only = set(a.split("=", 1)[1].split(","))

    RAW_DIR.mkdir(parents=True, exist_ok=True)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    sem = asyncio.Semaphore(3)
    edge_jobs = []
    post_jobs = []
    seed = 900

    for unit_id, (engine_voice, speed_param, pitch_st, mode, actions) in UNIT_VOICES.items():
        if only is not None and unit_id not in only:
            continue
        engine, voice_name = engine_voice.split(":", 1)
        for action, lines in actions.items():
            for idx, text in enumerate(lines):
                seed += 1
                stem = f"{unit_id}_{action}_{idx}"
                if engine == "piper":
                    raw_path = RAW_DIR / f"{stem}.wav"
                    synth_piper(raw_path, text, voice_name, float(speed_param), force)
                    wav = process_voice(raw_path, pitch_st, mode, seed)
                    write_wav_mono(OUT_DIR / f"{stem}.wav", wav)
                    print(f"[PIPER] {stem}.wav ({len(wav)/SR:.2f}s) <= '{text}'", flush=True)
                else:
                    raw_path = RAW_DIR / f"{stem}.mp3"
                    edge_jobs.append(synth_edge(sem, raw_path, text, voice_name, str(speed_param), force))
                    post_jobs.append((stem, raw_path, pitch_st, mode, seed, text))

    if edge_jobs:
        await asyncio.gather(*edge_jobs)
        for stem, raw_path, pitch_st, mode, s, text in post_jobs:
            wav = process_voice(raw_path, pitch_st, mode, s)
            write_wav_mono(OUT_DIR / f"{stem}.wav", wav)
            print(f"[EDGE]  {stem}.wav ({len(wav)/SR:.2f}s) <= '{text}'", flush=True)

    print("Concluído! Todas as falas em pt-BR nativo geradas em", OUT_DIR)


if __name__ == "__main__":
    asyncio.run(main())
