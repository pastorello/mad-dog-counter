# sounds/ — Set effetti sonori Mad Dog Counter (prima versione)

Suoni **sintetizzati proceduralmente** in stile arcade/8-bit: nessun campione di terze parti, nessuna licenza da gestire, uso libero. Unica eccezione, `dog_bark.wav`: una registrazione vera in pubblico dominio (CC0), vedi sotto. Pensati come set coerente e sostituibile: per cambiare un suono basta rimpiazzare il file WAV mantenendo il nome.

Formato: WAV mono 44.1 kHz 16-bit. Già in `assets/sounds/` e già dichiarati in `pubspec.yaml` (l'intera cartella è un asset bundle).

I nomi dei file **non vanno cambiati**: sono il contratto col codice, e sono referenziati dalle costanti `kSfx*` in `lib/config.dart`. Per sostituire un suono, rimpiazzare il WAV mantenendo il nome.

| File | Durata | Evento (rif. ANIMATIONS_SPEC.md) |
|---|---|---|
| `tap_pop.wav` | 0.07 s | Tap base incremento |
| `tap_down.wav` | 0.12 s | Tap decremento (blip discendente) |
| `combo_milestone.wav` | 0.32 s | Soglie della combo (ta-daa). Per il pitch crescente dei pop in combo, usare `tap_pop.wav` con playback rate variabile |
| `wobble_67.wav` | 1.0 s | Numero che finisce per 67 |
| `boing.wav` | 0.55 s | Trasformazione 8 adiacenti |
| `fireworks.wav` | 2.1 s | Multiplo di 100 |
| `bowling_roll.wav` | 1.8 s | Strike dei 1000: rotolamento (sincronizzare con l'ingresso della palla) |
| `bowling_strike.wav` | 1.3 s | Strike dei 1000: impatto + birilli + campanella |
| `panic_explosion.wav` | 1.0 s | Apice dell'apoteosi (100.000). Fino alla v5 era il suono del pulsante panico |
| `wake_jubilation.wav` | 0.52 s | Risveglio dopo idle (l'idle in sé è muto per specifica) |
| `dog_bark.wav` | 1.6 s | Pulsante panico: quattro abbai, richiamo per i mad dog (v5). Registrazione CC0, vedi sotto |
| `yeehaw.wav` | 0.52 s | Decine (10, 20 … 90): lo stencil del cowboy (v6). **SEGNAPOSTO**, vedi sotto |

Note: volumi già normalizzati tra loro ma da verificare sulle casse del tablet nel rumore del pub. Se un suono non convince, si sostituisce il singolo file — nomi e durate sono il contratto con il codice.

## `dog_bark.wav` — registrazione CC0 (v5)

Il committente ha chiesto che il pulsante panico abbai. Il primo abbaio, sintetizzato in stile arcade, è stato bocciato all'ascolto; questo l'ha scelto il committente su Freesound il 2026-12-05:

- **«DOG 5.WAV»** di **smokum**, <https://freesound.org/people/smokum/sounds/89213/>
- Licenza **CC0 1.0** (pubblico dominio): niente attribuzione obbligatoria, la fonte è qui per tracciabilità.

L'originale su Freesound si scarica solo col login, quindi il file viene dall'anteprima pubblica in alta qualità (MP3 128 kbps, mono 44.1 kHz). Lavorazione, per rifarla allo stesso modo:

1. `afconvert -f WAVE -d LEI16@44100 -c 1` (macOS) → WAV mono 44.1 kHz 16-bit;
2. tagliato il silenzio che l'MP3 aggiunge in testa, sfumature di 4 ms in entrata e 20 ms in uscita, tolto l'offset DC;
3. +3.5 dB con un limitatore a look-ahead (2 ms, rilascio 60 ms) per farlo sentire nel rumore del pub, poi picco a −1.41 dBFS come il resto del set.

Dura 1.6 s, un po' più del lampo del panico (1 s): va bene, l'audio è fire-and-forget e l'abbaio finisce da solo. Se un giorno arriva l'originale WAV (o un altro cane), si sostituisce il file tenendo il nome `dog_bark.wav`.

## `yeehaw.wav` — segnaposto (v6)

Lo stencil del cowboy alle decine vuole un «Yeehaw!». Il committente ha scelto su Freesound il 2026-12-09 **«Yeehaw!»** di **Dandertuts**, <https://freesound.org/people/Dandertuts/sounds/845920/>, licenza **CC0 1.0** (circa 3 s, mono 48 kHz). Finché il file non arriva, `yeehaw.wav` è una **copia di `wake_jubilation.wav`**: il codice e i test sono già pronti, per metterlo basta sostituire il WAV tenendo il nome, lavorato come `dog_bark.wav` (mono 44.1 kHz 16-bit, silenzio in testa tagliato, picco a −1.41 dBFS).

