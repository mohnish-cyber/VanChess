#!/usr/bin/env python3
"""Synthesize realistic chess SFX WAVs and a seamless 45s ambient music loop (.m4a)."""

from __future__ import annotations

import pathlib
import subprocess
import sys
import wave

import numpy as np
from scipy.signal import butter, filtfilt, lfilter

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
SOUNDS_DIR = REPO_ROOT / "VanChess" / "Resources" / "Sounds"
MUSIC_DIR = REPO_ROOT / "VanChess" / "Resources" / "Music"
SR = 44100


def write_wav_mono(path: pathlib.Path, samples: np.ndarray, sr: int = SR) -> int:
    """Normalize safely without clipping and write 16-bit PCM mono WAV."""
    samples = np.asarray(samples, dtype=np.float64)
    # Apply tiny 2ms fade-in/out to prevent any DC click
    fade = min(int(0.002 * sr), len(samples) // 4)
    if fade > 0:
        samples[:fade] *= np.linspace(0.0, 1.0, fade)
        samples[-fade:] *= np.linspace(1.0, 0.0, fade)
    peak = float(np.max(np.abs(samples))) if len(samples) else 1.0
    if peak > 0.95:
        samples = samples * (0.95 / peak)
    pcm = np.clip(samples * 32767.0, -32768, 32767).astype(np.int16)
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())
    return path.stat().st_size


def write_wav_stereo(path: pathlib.Path, left: np.ndarray, right: np.ndarray, sr: int = SR) -> int:
    interleaved = np.empty(len(left) * 2, dtype=np.float64)
    interleaved[0::2] = left
    interleaved[1::2] = right
    peak = float(np.max(np.abs(interleaved))) if len(interleaved) else 1.0
    if peak > 0.92:
        interleaved *= 0.92 / peak
    pcm = np.clip(interleaved * 32767.0, -32768, 32767).astype(np.int16)
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())
    return path.stat().st_size


def bandpass(x: np.ndarray, lo: float, hi: float, sr: int = SR, order: int = 3) -> np.ndarray:
    nyq = 0.5 * sr
    b, a = butter(order, [max(lo / nyq, 1e-4), min(hi / nyq, 0.99)], btype="band")
    return lfilter(b, a, x)


def lowpass(x: np.ndarray, cutoff: float, sr: int = SR, order: int = 3) -> np.ndarray:
    nyq = 0.5 * sr
    b, a = butter(order, min(cutoff / nyq, 0.99), btype="low")
    return lfilter(b, a, x)


def wood_clack(
    seed: int = 1,
    pitch_scale: float = 1.0,
    brightness: float = 1.0,
    heaviness: float = 1.0,
    duration: float = 0.16,
) -> np.ndarray:
    """Physically inspired wooden Staunton piece landing on a solid wooden board."""
    rng = np.random.default_rng(seed)
    n = int(duration * SR)
    t = np.arange(n, dtype=np.float64) / SR

    # 1. Sharp wood contact transient (crisp 3ms filtered impulse)
    noise = rng.standard_normal(n)
    env_click = np.exp(-t / (0.0028 / max(brightness, 0.5)))
    click = bandpass(noise * env_click, 1200.0 * pitch_scale, 4600.0 * brightness, order=2)

    # 2. Hollow board body + hardwood modal resonances
    modes = [
        (135.0 * pitch_scale, 0.028 * heaviness, 0.42 * heaviness),
        (245.0 * pitch_scale, 0.022, 0.55),
        (430.0 * pitch_scale, 0.016, 0.48),
        (760.0 * pitch_scale, 0.011, 0.36 * brightness),
        (1320.0 * pitch_scale, 0.007, 0.25 * brightness),
        (2180.0 * pitch_scale, 0.0045, 0.16 * brightness),
    ]
    body = np.zeros(n, dtype=np.float64)
    for freq, decay, amp in modes:
        phase = rng.uniform(0.0, 0.35)
        # Slight downward pitch chirp on impact for natural wood realism
        inst_phase = 2.0 * np.pi * (freq * t + 0.04 * freq * decay * (1.0 - np.exp(-t / decay))) + phase
        body += amp * np.sin(inst_phase) * np.exp(-t / decay)

    # 3. Subtle felt-pad low thump
    thump_env = np.exp(-t / (0.018 * heaviness)) * (1.0 - np.exp(-t / 0.0012))
    thump = 0.30 * heaviness * np.sin(2.0 * np.pi * 92.0 * pitch_scale * t) * thump_env

    # 4. Very quiet secondary micro-settle 8ms later (weighted piece settling)
    settle_delay = int(0.009 * SR)
    settle = np.zeros(n, dtype=np.float64)
    if settle_delay < n:
        ts = t[: n - settle_delay]
        settle[settle_delay:] = (
            0.12 * np.sin(2.0 * np.pi * 510.0 * pitch_scale * ts) * np.exp(-ts / 0.008)
        )

    out = 0.95 * click + 0.65 * body + thump + settle
    out = lowpass(out, 6200.0 * brightness, order=2)
    peak = float(np.max(np.abs(out))) + 1e-9
    return 0.85 * (out / peak)


def bell_tone(freq: float, dur: float, amp: float = 0.5, decay: float = 0.25) -> np.ndarray:
    """Warm acoustic celesta/harp harmonic note."""
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    attack = 1.0 - np.exp(-t / 0.005)
    sig = (
        1.00 * np.sin(2.0 * np.pi * freq * t) * np.exp(-t / decay)
        + 0.35 * np.sin(2.0 * np.pi * freq * 2.0 * t) * np.exp(-t / (decay * 0.55))
        + 0.14 * np.sin(2.0 * np.pi * freq * 3.0 * t) * np.exp(-t / (decay * 0.30))
        + 0.06 * np.sin(2.0 * np.pi * freq * 4.0 * t) * np.exp(-t / (decay * 0.18))
    )
    return amp * sig * attack


def overlay(base: np.ndarray, add: np.ndarray, offset_sec: float) -> np.ndarray:
    start = int(offset_sec * SR)
    end = start + len(add)
    if end > len(base):
        base = np.pad(base, (0, end - len(base)))
    base[start:end] += add
    return base


def build_sfx() -> dict[str, int]:
    sizes: dict[str, int] = {}

    # 1-3. Move variations
    sizes["move.wav"] = write_wav_mono(
        SOUNDS_DIR / "move.wav",
        wood_clack(seed=11, pitch_scale=1.00, brightness=1.00, heaviness=1.00, duration=0.15),
    )
    sizes["move_2.wav"] = write_wav_mono(
        SOUNDS_DIR / "move_2.wav",
        wood_clack(seed=22, pitch_scale=1.07, brightness=1.06, heaviness=0.92, duration=0.15),
    )
    sizes["move_3.wav"] = write_wav_mono(
        SOUNDS_DIR / "move_3.wav",
        wood_clack(seed=33, pitch_scale=0.94, brightness=0.95, heaviness=1.08, duration=0.16),
    )

    # 4. Capture: crisp knock + heavier decisive slam
    cap = np.zeros(int(0.24 * SR), dtype=np.float64)
    cap = overlay(cap, 0.55 * wood_clack(seed=41, pitch_scale=1.28, brightness=1.25, heaviness=0.75, duration=0.10), 0.0)
    cap = overlay(cap, 0.95 * wood_clack(seed=42, pitch_scale=0.86, brightness=1.12, heaviness=1.35, duration=0.20), 0.024)
    sizes["capture.wav"] = write_wav_mono(SOUNDS_DIR / "capture.wav", cap)

    # 5. Castle: king move followed by rook move ~115ms later
    cas = np.zeros(int(0.32 * SR), dtype=np.float64)
    cas = overlay(cas, 0.85 * wood_clack(seed=51, pitch_scale=0.92, brightness=0.96, heaviness=1.15, duration=0.15), 0.0)
    cas = overlay(cas, 0.80 * wood_clack(seed=52, pitch_scale=1.08, brightness=1.05, heaviness=0.95, duration=0.16), 0.115)
    sizes["castle.wav"] = write_wav_mono(SOUNDS_DIR / "castle.wav", cas)

    # 6. Check: sharp wood placement + refined alert harmonic ping
    chk = np.zeros(int(0.38 * SR), dtype=np.float64)
    chk = overlay(chk, 0.80 * wood_clack(seed=61, pitch_scale=1.10, brightness=1.18, heaviness=1.05, duration=0.15), 0.0)
    chk = overlay(chk, bell_tone(880.0, 0.34, amp=0.36, decay=0.11), 0.010)
    chk = overlay(chk, bell_tone(1318.5, 0.30, amp=0.20, decay=0.09), 0.018)
    sizes["check.wav"] = write_wav_mono(SOUNDS_DIR / "check.wav", chk)

    # 7. Promote: regal ascending major arpeggio over soft wood tap
    prom = np.zeros(int(0.68 * SR), dtype=np.float64)
    prom = overlay(prom, 0.55 * wood_clack(seed=71, pitch_scale=1.02, brightness=1.05, heaviness=0.90, duration=0.14), 0.0)
    for idx, freq in enumerate([523.25, 659.25, 783.99, 1046.50]):  # C5 E5 G5 C6
        prom = overlay(prom, bell_tone(freq, 0.48, amp=0.28, decay=0.22), 0.02 + idx * 0.065)
    sizes["promote.wav"] = write_wav_mono(SOUNDS_DIR / "promote.wav", prom)

    # 8. Game start: warm wood tap + inviting fifth chime (D4 -> A4 -> D5)
    gs = np.zeros(int(0.62 * SR), dtype=np.float64)
    gs = overlay(gs, 0.50 * wood_clack(seed=81, pitch_scale=0.95, brightness=0.92, heaviness=1.0, duration=0.15), 0.0)
    gs = overlay(gs, bell_tone(293.66, 0.50, amp=0.28, decay=0.24), 0.015)
    gs = overlay(gs, bell_tone(440.00, 0.48, amp=0.28, decay=0.24), 0.095)
    gs = overlay(gs, bell_tone(587.33, 0.45, amp=0.24, decay=0.26), 0.175)
    sizes["gameStart.wav"] = write_wav_mono(SOUNDS_DIR / "gameStart.wav", gs)

    # 9. Game end: noble resonant concluding cadence
    ge = np.zeros(int(0.95 * SR), dtype=np.float64)
    ge = overlay(ge, bell_tone(392.00, 0.55, amp=0.24, decay=0.28), 0.00)  # G4
    ge = overlay(ge, bell_tone(329.63, 0.55, amp=0.24, decay=0.28), 0.14)  # E4
    ge = overlay(ge, bell_tone(261.63, 0.72, amp=0.30, decay=0.38), 0.28)  # C4
    ge = overlay(ge, bell_tone(523.25, 0.70, amp=0.22, decay=0.36), 0.28)  # C5
    sizes["gameEnd.wav"] = write_wav_mono(SOUNDS_DIR / "gameEnd.wav", ge)

    # 10. Low time: crisp chess-clock double-tick alert
    lt = np.zeros(int(0.28 * SR), dtype=np.float64)
    lt = overlay(lt, bell_tone(987.77, 0.10, amp=0.32, decay=0.032), 0.00)
    lt = overlay(lt, bell_tone(987.77, 0.12, amp=0.26, decay=0.036), 0.115)
    lt = overlay(lt, 0.35 * wood_clack(seed=101, pitch_scale=1.65, brightness=1.4, heaviness=0.5, duration=0.06), 0.00)
    sizes["lowTime.wav"] = write_wav_mono(SOUNDS_DIR / "lowTime.wav", lt)

    # 11. Illegal move: soft muffled low double wood-thud
    n_ill = int(0.22 * SR)
    t = np.arange(n_ill, dtype=np.float64) / SR
    th1 = np.sin(2.0 * np.pi * (145.0 - 25.0 * t) * t) * np.exp(-t / 0.032)
    ill = np.zeros(n_ill, dtype=np.float64)
    ill = overlay(ill, 0.65 * th1[: int(0.09 * SR)], 0.0)
    ill = overlay(ill, 0.52 * th1[: int(0.11 * SR)], 0.075)
    ill = lowpass(ill, 420.0, order=2)
    sizes["illegal.wav"] = write_wav_mono(SOUNDS_DIR / "illegal.wav", ill)

    # 12. Notify: clean soft two-tone crystal marimba chime (E5 -> B5)
    ntf = np.zeros(int(0.46 * SR), dtype=np.float64)
    ntf = overlay(ntf, bell_tone(659.25, 0.30, amp=0.30, decay=0.14), 0.00)
    ntf = overlay(ntf, bell_tone(987.77, 0.36, amp=0.28, decay=0.17), 0.095)
    sizes["notify.wav"] = write_wav_mono(SOUNDS_DIR / "notify.wav", ntf)

    # 13. UI Click: crisp short tactile wood tick
    clk = wood_clack(seed=131, pitch_scale=1.85, brightness=1.35, heaviness=0.45, duration=0.045)
    sizes["click.wav"] = write_wav_mono(SOUNDS_DIR / "click.wav", clk)

    return sizes


def build_ambient_music() -> tuple[pathlib.Path, int]:
    """Synthesize a calm, seamless 45-second stereo ambient chess loop and encode to .m4a."""
    duration = 45.0
    n = int(duration * SR)
    t = np.arange(n, dtype=np.float64) / SR

    left = np.zeros(n, dtype=np.float64)
    right = np.zeros(n, dtype=np.float64)

    def add_circular(buf: np.ndarray, sig: np.ndarray, start_idx: int) -> None:
        """Add signal into circular buffer so reverb/decay tails wrap seamlessly."""
        m = len(sig)
        idx = (start_idx + np.arange(m)) % len(buf)
        np.add.at(buf, idx, sig)

    # 4-chord serene progression in D major / D lydian-add9, 11.25 s per chord (= 45.0 s total)
    # Chords: Dmaj9 -> Bm9 -> Gmaj9 -> A6/9 (resolves warmly right back to Dmaj9!)
    chords = [
        [146.83, 220.00, 277.18, 329.63, 369.99],  # D3, A3, C#4, E4, F#4 (Dmaj9)
        [123.47, 220.00, 277.18, 293.66, 369.99],  # B2, A3, C#4, D4, F#4 (Bm9)
        [196.00, 246.94, 293.66, 369.99, 440.00],  # G3, B3, D4, F#4, A4 (Gmaj9)
        [164.81, 220.00, 277.18, 329.63, 369.99],  # E3(bass A2), A3, C#4, E4, F#4 (A6/9)
    ]
    bass_roots = [73.42, 61.74, 98.00, 110.00]  # D2, B1, G2, A2
    chord_dur = duration / len(chords)  # 11.25 s

    # 1. Lush warm evolving analog pad with circular overlap
    pad_len = int((chord_dur + 4.5) * SR)
    tp = np.arange(pad_len, dtype=np.float64) / SR
    # Smooth bell-shaped crossfade envelope (3.5s attack, sustain, 4.5s release)
    env_pad = np.minimum(tp / 3.2, 1.0)
    env_pad = 0.5 - 0.5 * np.cos(np.pi * env_pad)
    rel_start = chord_dur - 0.5
    rel_mask = tp > rel_start
    rel_u = np.clip((tp[rel_mask] - rel_start) / (pad_len / SR - rel_start), 0.0, 1.0)
    env_pad[rel_mask] *= 0.5 + 0.5 * np.cos(np.pi * rel_u)

    for c_idx, freqs in enumerate(chords):
        start_s = int(c_idx * chord_dur * SR)
        pad_l = np.zeros(pad_len, dtype=np.float64)
        pad_r = np.zeros(pad_len, dtype=np.float64)
        # Warm sub-bass root
        f_bass = bass_roots[c_idx]
        bass = 0.16 * np.sin(2.0 * np.pi * f_bass * tp) + 0.06 * np.sin(2.0 * np.pi * 2.0 * f_bass * tp)
        pad_l += bass * env_pad
        pad_r += bass * env_pad

        for v_idx, f in enumerate(freqs):
            # Gentle stereo detune + slow breathing LFO
            detune = 0.0028 * (1 if v_idx % 2 == 0 else -1)
            lfo = 0.88 + 0.12 * np.sin(2.0 * np.pi * (0.14 + 0.03 * v_idx) * tp + v_idx)
            sig_l = np.sin(2.0 * np.pi * f * (1.0 + detune) * tp) + 0.18 * np.sin(
                2.0 * np.pi * 2.0 * f * (1.0 + detune) * tp
            )
            sig_r = np.sin(2.0 * np.pi * f * (1.0 - detune) * tp) + 0.18 * np.sin(
                2.0 * np.pi * 2.0 * f * (1.0 - detune) * tp
            )
            pan = 0.35 + 0.30 * (v_idx / max(len(freqs) - 1, 1))
            pad_l += 0.065 * sig_l * lfo * env_pad * (1.0 - pan * 0.4)
            pad_r += 0.065 * sig_r * lfo * env_pad * (0.6 + pan * 0.4)

        add_circular(left, pad_l, start_s)
        add_circular(right, pad_r, start_s)

    # 2. Delicate felt-piano / harp contemplative motif (sparse, peaceful)
    # 16 steps across 45s (2.8125 s per step = 4 steps per chord)
    melody_notes = [
        # Chord 0 (Dmaj9)
        (0.4, 587.33, 0.38),   # D5
        (3.2, 739.99, 0.62),   # F#5
        (6.0, 659.25, 0.44),   # E5
        (8.6, 554.37, 0.58),   # C#5
        # Chord 1 (Bm9)
        (11.6, 587.33, 0.64),  # D5
        (14.5, 440.00, 0.36),  # A4
        (17.2, 554.37, 0.55),  # C#5
        (20.0, 493.88, 0.42),  # B4
        # Chord 2 (Gmaj9)
        (22.9, 739.99, 0.34),  # F#5
        (25.8, 880.00, 0.66),  # A5
        (28.6, 739.99, 0.45),  # F#5
        (31.4, 587.33, 0.58),  # D5
        # Chord 3 (A6/9)
        (34.2, 659.25, 0.62),  # E5
        (37.0, 554.37, 0.38),  # C#5
        (39.8, 440.00, 0.52),  # A4
        (42.4, 659.25, 0.46),  # E5
    ]

    for onset, freq, pan in melody_notes:
        note_dur = 4.2
        nn = int(note_dur * SR)
        tn = np.arange(nn, dtype=np.float64) / SR
        atk = 1.0 - np.exp(-tn / 0.025)
        # Warm felt-piano harmonic profile
        note = (
            1.00 * np.sin(2.0 * np.pi * freq * tn) * np.exp(-tn / 1.45)
            + 0.24 * np.sin(2.0 * np.pi * 2.0 * freq * tn) * np.exp(-tn / 0.65)
            + 0.06 * np.sin(2.0 * np.pi * 3.0 * freq * tn) * np.exp(-tn / 0.30)
        ) * atk * 0.14
        # Simple circular stereo echo for spacious hall feel
        start_i = int(onset * SR)
        add_circular(left, note * (1.0 - pan), start_i)
        add_circular(right, note * pan, start_i)
        add_circular(left, 0.32 * note * pan, start_i + int(0.42 * SR))
        add_circular(right, 0.32 * note * (1.0 - pan), start_i + int(0.58 * SR))

    # Gentle warm master lowpass so nothing is harsh (apply periodically by wrapping padding)
    pad_s = SR
    b, a = butter(2, 3400.0 / (0.5 * SR), btype="low")
    left_w = np.concatenate([left[-pad_s:], left, left[:pad_s]])
    right_w = np.concatenate([right[-pad_s:], right, right[:pad_s]])
    left = filtfilt(b, a, left_w)[pad_s : pad_s + n]
    right = filtfilt(b, a, right_w)[pad_s : pad_s + n]

    # Verify seamless loop boundary continuity
    diff_l = abs(float(left[-1] - left[0]))
    diff_r = abs(float(right[-1] - right[0]))
    print(f"  ambient loop seam delta: L={diff_l:.6f}, R={diff_r:.6f}")

    MUSIC_DIR.mkdir(parents=True, exist_ok=True)
    tmp_wav = pathlib.Path("/tmp/vanchess_ambient.wav")
    write_wav_stereo(tmp_wav, left, right, sr=SR)

    out_m4a = MUSIC_DIR / "ambient.m4a"
    subprocess.run(
        [
            "ffmpeg",
            "-y",
            "-loglevel",
            "error",
            "-i",
            str(tmp_wav),
            "-c:a",
            "aac",
            "-b:a",
            "128k",
            "-movflags",
            "+faststart",
            str(out_m4a),
        ],
        check=True,
    )
    tmp_wav.unlink(missing_ok=True)
    return out_m4a, out_m4a.stat().st_size


def main() -> int:
    print("Synthesizing chess SFX ...")
    sfx_sizes = build_sfx()
    sfx_total = sum(sfx_sizes.values())
    for name, sz in sfx_sizes.items():
        print(f"  {name:16s} {sz / 1024:6.1f} KB")
    print(f"Total SFX ({len(sfx_sizes)} files): {sfx_total / 1024:.1f} KB")

    print("Synthesizing seamless 45s ambient loop ...")
    m4a_path, m4a_size = build_ambient_music()
    print(f"  {m4a_path.name:16s} {m4a_size / 1024:6.1f} KB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
