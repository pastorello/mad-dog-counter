# Mad Dog Counter

App Android (Flutter) per il contatore dei cicchetti **Mad Dog** del pub **The Dutch** di Gaeta — brand del cicchetto **House of Mad Dogs**.

Sostituisce il vecchio counter del tablet a muro. Non è un gestionale: è un piccolo show da bancone, con animazioni, easter egg, combo e suoni.

Il contatore **parte da zero** (`INITIAL_COUNT = 0`): il valore storico del vecchio counter si imposta a mano dal pannello impostazioni al momento dell'installazione nel locale.

- **Device di produzione**: Samsung Galaxy Tab A8 (SM-X200), Android 14 / API 34, landscape bloccato, schermo sempre acceso.
- **Stack**: Flutter + Dart, Riverpod, persistenza locale (`shared_preferences` per il totale + `sqflite` per il log tap) dietro l'interfaccia `CounterRepository`.
- **Stato**: scheletro funzionante. Il contatore conta e persiste; effetti, audio e pannello impostazioni sono da fare.

## Struttura del repo

```
CLAUDE.md      istruzioni operative per gli agenti AI (regole d'oro, stack vincolato, testing)
docs/          le specifiche di progetto (vedi docs/README.md per l'ordine di lettura)
design/        materiale di brand: raw/ (sorgenti), processed/ (asset pronti), fonts/
lib/
  config.dart  TUTTE le costanti: valori, durate, palette, testi
  data/        CounterRepository (la porta verso la fase 2) + log tap sqflite
  state/       provider Riverpod + logica trigger pura + macchina combo
  ui/
    effects/   un file per easter egg, registrati in effect_catalog.dart
    widgets/   numerone, bandierina, pulsante panico, ingranaggio
  audio/       gestione suoni
assets/        asset usati dall'app (font, immagini, suoni, lottie)
test/          unit test e widget test
.claude/       settings.json: quali plugin Claude Code servono a questo progetto
```

`design/` è **materiale sorgente** e non va mai referenziato dal codice: gli asset usati dall'app vanno esportati e ottimizzati in `assets/` del progetto Flutter.

## Sviluppo

```bash
flutter pub get
flutter test
flutter analyze
flutter run
```

Prima di ogni commit: `dart format lib test` e `flutter analyze` puliti. La CI ricontrolla entrambi e pubblica un APK di debug come artifact, comodo per il sideload sul tablet senza SDK Android in locale.

## Versione web e app Android

La stessa app gira in due modi, e il tablet del locale oggi usa la versione web (GitHub Pages, aperta dal browser).

- **App Android (APK)**: log dei tap su sqflite, backup giornaliero su file.
- **Versione web**: totale e log dei tap nel localStorage del browser (`PrefsTapLog`, una stringa per mese; un anno di serate occupa meno di 1 MB). I grafici dell'Andamento mostrano i dati veri; solo un browser che non ha mai contato vede i dati di esempio etichettati DEMO. **Non c'è backup**: se si cancellano i dati di navigazione del sito, totale e storico spariscono.

Fino a dicembre 2026 la versione web non registrava il log: al primo avvio della versione nuova il record di serata e il conteggio di stasera salvati nelle prefs diventano tap nel log, e un adjust porta la somma al totale. Le serate passate si possono ricostruire una volta con una stima (`kHistoryEstimate*` in `config.dart`, logica in `lib/data/history_seed.dart`): le serate ricordate coi loro numeri, il resto del totale spalmato per giorno della settimana, nessuna serata stimata sopra al record vero.

Se un giorno si passa all'APK: annotare il totale, installare, pannello impostazioni → «Imposta contatore». Attenzione alla firma: ogni build di debug della CI è firmata con una chiave diversa, quindi un APK nuovo non si installa sopra al vecchio e disinstallare **cancella totale, log e backup**. Nel locale serve un APK di release firmato sempre con la stessa chiave (`android/key.properties`, vedi `android/app/build.gradle.kts`).

## Cosa c'è e cosa manca

| | |
|---|---|
| ✅ Fatto | Contatore con persistenza, clamp a zero, log tap, zone di tap, landscape + wakelock, SoundManager, motore effetti con coda e kill switch, combo con Ciommo, i quattro easter egg del catalogo, faccina idle, pannello impostazioni, backup giornaliero, roll delle cifre, splash di brand, 171 test |
| ⬜ Da fare | Le feature MVP ci sono tutte. Resta la taratura di durate, ampiezze e volumi sul tablet vero: finora nessuno ha ancora visto girare l'app |

Ordine di implementazione consigliato in [docs/ANIMATIONS_SPEC.md](docs/ANIMATIONS_SPEC.md) → Priorità.

## Da dove partire

1. Leggere [docs/PROJECT_BRIEF.md](docs/PROJECT_BRIEF.md), poi il resto nell'ordine indicato in [docs/README.md](docs/README.md).
2. Leggere [CLAUDE.md](CLAUDE.md) prima di toccare il codice: contiene le regole non negoziabili (mai perdere il conteggio, il conteggio non si blocca mai, costanti in `config.dart`).
3. La mappa degli asset grafici è in [design/README.md](design/README.md).

## Regole d'oro (sintesi)

1. **Mai perdere il conteggio.** Ogni modifica al layer dati richiede test prima del merge.
2. **Il conteggio non si blocca mai.** Gli effetti sono fire-and-forget rispetto al tap.
3. **Logica trigger pura e testata.** Gli effetti scattano solo su incremento, mai su decremento.
4. **Costanti in `config.dart`**, mai sparse nel codice.
5. **Un effetto = un modulo.** Aggiungere un easter egg non deve toccare quelli esistenti.

Versione estesa e vincolante in [CLAUDE.md](CLAUDE.md).
