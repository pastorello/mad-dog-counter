"""Generatore dell'abbaio SEGNAPOSTO del pulsante panico (dog_bark.wav).

Il committente ha chiesto che la X in alto a destra abbai, come richiamo per
i mad dog. Finche' non arriva una registrazione vera, questo script sintetizza
un abbaio in stile arcade, coerente col resto del set: nessun campione di
terze parti, nessuna licenza da gestire.

Per sostituirlo con un cane vero basta rimpiazzare assets/sounds/dog_bark.wav
tenendo il nome (e' il contratto col codice, vedi kSfxDogBark in config.dart).

Uso (dalla root del progetto):

    python3 -I tool/sfx/gen_dog_bark.py assets/sounds/dog_bark.wav

Dipende solo da numpy e dalla libreria standard. Il rumore ha un seed fisso:
due esecuzioni producono lo stesso file, byte per byte.

Formato come gli altri suoni: WAV mono 44.1 kHz 16 bit, picco a -1.41 dBFS
(0.85 lineare), lo stesso livello di tutto il set.
"""

import sys
import wave

import numpy as np

SAMPLE_RATE = 44100
PEAK = 0.85  # -1.41 dBFS, come gli altri dieci file del set.
SEED = 6767

# Due "woof": il secondo piu' corto e un filo piu' basso, come un cane vero
# che abbaia due volte di fila.
WOOFS = (
    # (inizio s, durata s, f0 di partenza Hz, f0 finale Hz, volume)
    (0.00, 0.28, 520.0, 230.0, 1.00),
    (0.36, 0.26, 470.0, 200.0, 0.90),
)
TOTAL_SECONDS = 0.80

HARMONICS = 12
GROWL_HZ = 35.0  # Il ringhio: una modulazione d'ampiezza veloce.
GROWL_DEPTH = 0.35
ONSET_NOISE_SECONDS = 0.04  # Il "b" iniziale: un colpo di rumore.
BREATH_LEVEL = 0.12  # Un filo di soffio sotto la parte intonata.

# Formanti (centro Hz, larghezza Hz, guadagno): danno il colore "bocca".
FORMANTS = ((1000.0, 450.0, 1.0), (2500.0, 900.0, 0.45))
FORMANT_FLOOR = 0.25

# Saturazione morbida: alza il volume percepito senza superare il picco del
# set. Un richiamo deve farsi sentire sopra il rumore del pub.
DRIVE = 3.0

# Bitcrush leggero: il set e' arcade/8-bit.
CRUSH_BITS = 6
CRUSH_HOLD = 3
CRUSH_WET = 0.30


def woof(duration, f_start, f_end, rng):
    """Un singolo woof: armoniche con pitch in discesa, ringhio e rumore."""
    n = int(duration * SAMPLE_RATE)
    t = np.arange(n) / SAMPLE_RATE

    # Pitch: sale per un attimo all'attacco, poi crolla esponenzialmente.
    rise = 1.0 + 0.08 * np.exp(-t / 0.012)
    f0 = f_start * (f_end / f_start) ** (t / duration) * rise
    phase = 2 * np.pi * np.cumsum(f0) / SAMPLE_RATE

    voiced = np.zeros(n)
    for k in range(1, HARMONICS + 1):
        voiced += np.sin(k * phase) / k**0.8

    growl = 1.0 - GROWL_DEPTH * (0.5 + 0.5 * np.sin(2 * np.pi * GROWL_HZ * t))
    voiced *= growl

    noise = rng.uniform(-1.0, 1.0, n)
    onset = np.exp(-t / ONSET_NOISE_SECONDS)
    signal = voiced / HARMONICS * 3.0 + noise * (0.9 * onset + BREATH_LEVEL)

    # Inviluppo: attacco secco, breve tenuta, coda esponenziale, sfumata.
    attack = np.clip(t / 0.006, 0.0, 1.0)
    decay = np.where(t < 0.04, 1.0, np.exp(-(t - 0.04) / 0.07))
    fade = np.clip((duration - t) / 0.010, 0.0, 1.0)
    return signal * attack * decay * fade


def shape_formants(x):
    """Filtra lo spettro con un paio di formanti, via FFT (niente scipy)."""
    spectrum = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(len(x), 1.0 / SAMPLE_RATE)
    gain = np.full_like(freqs, FORMANT_FLOOR)
    for centre, width, level in FORMANTS:
        gain += level * np.exp(-0.5 * ((freqs - centre) / width) ** 2)
    # Niente rombo sotto i 120 Hz: sulle casse del tablet sarebbe solo fango.
    gain *= np.clip(freqs / 120.0, 0.0, 1.0)
    return np.fft.irfft(spectrum * gain, n=len(x))


def bitcrush(x):
    """Sample & hold e quantizzazione grossa, miscelati al segnale pulito."""
    held = np.repeat(x[::CRUSH_HOLD], CRUSH_HOLD)[: len(x)]
    levels = 2 ** (CRUSH_BITS - 1)
    crushed = np.round(held * levels) / levels
    return (1.0 - CRUSH_WET) * x + CRUSH_WET * crushed


def render():
    rng = np.random.default_rng(SEED)
    out = np.zeros(int(TOTAL_SECONDS * SAMPLE_RATE))
    for start, duration, f_start, f_end, volume in WOOFS:
        chunk = woof(duration, f_start, f_end, rng) * volume
        offset = int(start * SAMPLE_RATE)
        out[offset : offset + len(chunk)] += chunk

    out = shape_formants(out)
    out /= np.abs(out).max()
    out = np.tanh(DRIVE * out)
    out = bitcrush(out)
    out *= PEAK / np.abs(out).max()
    return out


def write_wav(path, samples):
    pcm = np.round(samples * 32767).astype("<i2")
    with wave.open(path, "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(SAMPLE_RATE)
        wav.writeframes(pcm.tobytes())


def main():
    if len(sys.argv) != 2:
        sys.exit("uso: python3 -I tool/sfx/gen_dog_bark.py <file.wav>")
    write_wav(sys.argv[1], render())


if __name__ == "__main__":
    main()
