# Mad Dog Counter — Architettura

## Filosofia MVP

**Local-first.** Il contatore vive nella memoria del tablet. Nessun backend, nessuna rete richiesta: l'app funziona sempre, punto. La persistenza online (Firebase o simili) è **fase 2**, e l'architettura la predispone tramite il pattern repository — quando arriverà, si aggiunge un'implementazione senza toccare UI né logica.

## Stack

| Layer | Scelta | Note |
|---|---|---|
| Framework | **Flutter** (Dart, ultima stable) | Il maintainer conosce Dart/Flutter. Una sola code base. |
| State management | **Riverpod** | Provider tipizzati, testabili. Niente Bloc. |
| Persistenza totale | **shared_preferences** (scrittura a ogni tap) | Un intero. Semplice, affidabile, sincrono di fatto. |
| Log dei tap | **sqflite** (tabella append-only) | Timestamp + delta per ogni tap. Alimenta le statistiche di fase 2 e l'eventuale migrazione online. |
| Animazioni | Animazioni native Flutter + pacchetto `confetti` + Lottie/sprite custom dove serve | Dettagli in ANIMATIONS_SPEC.md. |
| Audio | `audioplayers` (o `just_audio`) | Effetti sonori a tutto volume, low-latency. |
| Schermo sempre acceso | `wakelock_plus` | NO kiosk mode totale: solo wakelock. |

## Target

- **Android only**, orientamento **landscape bloccato** (`SystemChrome.setPreferredOrientations`).
- **Device di produzione: Samsung Galaxy Tab A8 (SM-X200)** — Android 14 (API 34), One UI 6.1, schermo 10.5" 1920×1200. Ampiamente dentro i requisiti di Flutter stable corrente: nessun vincolo di versione.
- **Flutter: ultima stable corrente**, plugin alle ultime versioni. `minSdkVersion 24` (il minimo di Flutter ≥ 3.35: non serve alzarlo, il device è a 34), `targetSdkVersion` all'ultima richiesta dalla toolchain.
  - **Nota (24/11/2026)**: da Flutter 3.48 `package:flutter/material.dart` è deprecato in favore di **`package:material_ui`**: l'app è migrata al nuovo pacchetto e la CI è tornata a `channel: stable` (il pin temporaneo a 3.47.0 è stato tolto).
- Hardware di fascia media (SoC Unisoc, non un flagship): le animazioni pesanti vanno comunque verificate sul device. Budget prestazioni (densità particelle, durata effetti) configurabile in `config.dart`, così la taratura è un numero da cambiare, non un refactoring.
- Nota storica: il tablet precedente (Asus TF300T, Android 5.1.1 / API 22) è stato scartato perché sotto il minimo supportato da Flutter ≥ 3.35. Non è più un target: nessun workaround per device datati nel codice.

## Modello dati (locale)

```
shared_preferences:
  counter_total : int      // fonte di verità. Inizializzato a INITIAL_COUNT (0).
  sound_enabled : bool     // default true
  idle_minutes  : int      // default 10
  // Record del giorno (v2) — CACHE: quando il log c'è, all'avvio fa fede lui.
  daily_window_key          : string  // YYYYMMDD del mezzogiorno che ha aperto la finestra
  daily_count               : int     // netto della finestra corrente
  prior_best_count          : int     // il record delle finestre GIÀ CHIUSE (stasera esclusa)
  prior_best_key            : string  // in che finestra è stato fatto
                                      // record a video = max(prior_best_count, daily_count netto):
                                      // le correzioni −1 lo riportano giù. Col log vero si
                                      // ricalcola all'avvio, serata per serata.
  best_day_count/best_day_key         // fino alla v5: record al picco. Solo lettura, per migrare.
  record_celebrated_window  : string  // finestra in cui la festa è già partita
  // Tilt (v2) — regolabili dal pannello
  tilt_threshold        : int     // default 100
  tilt_duration_seconds : int     // default 60
  tilt_message          : string  // default in config
  // v2 — altre voci del pannello
  ciommo_interval       : int     // default 5
  season                : string  // 'none' | 'halloween' | 'christmas'

sqflite — tabella taps:
  id INTEGER PRIMARY KEY AUTOINCREMENT
  ts INTEGER NOT NULL      // epoch ms
  delta INTEGER NOT NULL   // ±1 per i tap; delta arbitrario per gli adjust
  type TEXT NOT NULL DEFAULT 'tap'   // 'tap' | 'adjust' (impostazione manuale dal pannello)
```

- **`counter_total`** si scrive a ogni tap, immediatamente. È la verità mostrata a schermo.
- **`taps`** è un log append-only, scritto fire-and-forget: se una insert fallisce, il conteggio NON deve risentirne. Le modifiche manuali dal pannello impostazioni entrano come record `type='adjust'` col delta risultante: lo storico resta sommabile.
- All'avvio, sanity check (implementato in `bootstrap.dart` → `startupLogDiscrepancy`): se `counter_total` e la somma dei delta del log divergono, **fa fede `counter_total`** e la discrepanza finisce nel log di debug. Fire-and-forget, salta i `NoopTapLog`: mai un'attesa sul percorso d'avvio.
- **Record del giorno (v2)**: la finestra va da mezzogiorno a mezzogiorno locale (`state/daily_window.dart`, funzioni pure). `DailyStatsController` (`state/daily_stats_provider.dart`) parte dalla cache prefs e poi, se il log è reale, ricalcola il netto della finestra con `TapLog.sumOfTapDeltasBetween` (una SUM su `idx_taps_ts`, niente migrazione di schema); il rollover è idempotente per chiave di finestra (timer di mezzogiorno + controllo a ogni tap e all'avvio, la chiave si scrive per ultima). Il tilt riparte dagli incrementi delle ultime 2 ore via `TapLog.incrementTimestampsSince`. Il clock del log è iniettabile (`SqfliteTapLog.open(clock: …)`) per testare le query a intervallo.
- **Andamento (v5)**: i grafici leggono il log con **una sola query**, `TapLog.hourlyTapNet(start, end)` → `Map<int, int>` dall'ora epoch (`ts / 3600000`) al netto dei `type='tap'` in quell'ora (`GROUP BY` su `idx_taps_ts`, niente migrazione di schema). Le ore epoch sono assolute, quindi a SQLite non serve sapere il fuso: la conversione in ora locale, il confine di mezzogiorno delle serate e il cambio dell'ora li fa Dart, in funzioni pure (`state/tap_stats.dart`) testate indipendentemente dal fuso. L'intervallo è limitato a 12 mesi (`statsRangeStart`): al più ~9000 righe di risultato, anche dopo anni di log. `tapStatsProvider` (`state/tap_stats_provider.dart`, `FutureProvider` autoDispose, nessun retry) legge solo a videata aperta, mai sul percorso di un tap. Nella demo web, dove il log è un `NoopTapLog`, `bootstrap.dart` accende `statsDemoModeProvider` e i grafici usano i dati di esempio deterministici di `state/tap_stats_sample.dart`, etichettati DEMO; la UI non guarda mai `kIsWeb` da sé.
- **Tilt (v2)**: finestra mobile in memoria (`state/sliding_window.dart`, pura), pilotata da `EffectsEngine` — che resta l'UNICO iscritto a `watchChanges()`: record del giorno e tilt passano da lì dentro, non in parallelo, così l'ordine di esecuzione sullo stesso tap è deterministico.

## Pattern repository (la porta verso la fase 2)

```dart
abstract class CounterRepository {
  Stream<int> watchTotal();
  int get total;                        // sincrono: il numerone al primo frame
  Stream<CounterChange> watchChanges(); // per il motore effetti (broadcast)
  Future<void> increment();
  Future<void> decrement();
  Future<void> setTotal(int value);     // "Imposta contatore" (adjust)
  Future<void> dispose();
}

class LocalCounterRepository implements CounterRepository { ... } // MVP
// fase 2: class SyncedCounterRepository implements CounterRepository
// (locale come cache + backend online, migrazione del log taps)
```

La UI e il motore effetti dipendono **solo** dall'interfaccia. Nessun `import` di storage fuori da `data/`.

## Migrazione / inizializzazione

Al primo avvio, se `counter_total` non esiste, inizializzarlo a **`INITIAL_COUNT = 0`**. Costante in `config.dart`.

Il subentro al vecchio counter **non è automatico**: il giorno dell'installazione nel locale si legge il valore sul tablet vecchio e lo si scrive a mano dal pannello impostazioni (campo "Imposta contatore"), che registra un record `type='adjust'` col delta. Scelta deliberata: il vecchio counter continua a salire fino allo switch, quindi qualunque costante cablata nel codice sarebbe già sbagliata. Riferimento storico: 239338 al 28/07/2026 (`design/raw/foto_counter_attuale_239338.jpg`).

## Rischio noto (accettato per l'MVP)

Se il tablet muore o l'app viene disinstallata, il conteggio locale va perso. Mitigazione minima ed economica: ogni giorno alla prima apertura/scrittura, salvare una copia di `counter_total` e un dump del log in un file nella storage esterna dell'app (`backup_YYYYMMDD.json`, tenere gli ultimi 7). Non è un backup vero, ma salva dal 90% dei disastri. La soluzione definitiva è la fase 2.

**Implementato** in `data/backup_service.dart`. Nota sul trigger: il controllo gira a ogni scrittura, non solo all'avvio. Il tablet resta acceso a muro per settimane, quindi legarlo all'apertura dell'app vorrebbe dire un backup al mese. Il controllo è un confronto di date, la scrittura è fire-and-forget: nessun tap aspetta il disco, e un backup fallito non segna il giorno, così si ritenta al tap successivo.

## Struttura progetto Flutter (indicativa)

```
lib/
  main.dart
  config.dart              // costanti: INITIAL_COUNT, soglie combo, durate
  data/
    counter_repository.dart // interfaccia + implementazione locale
    tap_log.dart            // sqflite append-only
  state/
    counter_provider.dart   // Riverpod: totale
    combo_provider.dart     // stato combo (finestra 2s, moltiplicatore)
    effects_provider.dart   // coda effetti/easter egg + kill switch
    tap_stats.dart          // aggregazioni pure dei grafici (v5)
    tap_stats_provider.dart // lettura dal log, o dati di esempio nella demo web
  ui/
    counter_screen.dart     // schermata unica
    settings_panel.dart     // pannello impostazioni
    stats_view.dart         // videata Andamento (v5), dentro al pannello
    widgets/                // numerone, aree tap, pulsante panico, overlay effetti
    effects/                // un widget/controller per easter egg
  audio/
    sound_manager.dart
assets/
  images/  fonts/  sounds/  lottie/   // asset ottimizzati usati dall'app
design/
  README.md  raw/  processed/         // materiale sorgente di brand (mai referenziato dal codice)
docs/
  *.md                                // le specifiche di questo pacchetto
```

## Qualità

- Unit test su: logica trigger easter egg (multipli, "finisce per 67", "8 adiacenti"), macchina a stati della combo, coda effetti con ordinamento per durata, kill switch (svuota coda e ferma tutto), clamp a zero, inizializzazione a INITIAL_COUNT, finestra giornaliera (mezzogiorno, DST, idempotenza del rollover), record al netto delle correzioni e celebrazione una-per-finestra (ritirata e riarmata se una correzione toglie il record), finestra mobile del tilt (soglia, svuotamento, seed dal log), aggregazioni dell'andamento (serate a mezzogiorno, ora legale, medie per giorno, mesi).
- La logica dei trigger deve essere **pura** (funzioni Dart senza dipendenze da storage/UI) proprio per essere testabile.
