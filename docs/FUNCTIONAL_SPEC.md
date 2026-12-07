# Mad Dog Counter — Specifica funzionale

## Schermata unica

L'app è una sola schermata, landscape, sempre accesa (wakelock). Nessuna navigazione, nessun menu visibile.

## Interazioni base

| Gesto | Zona | Effetto |
|---|---|---|
| Tap | Zona destra + centrale (≈ 75% dello schermo) | **+1** al contatore |
| Tap | Zona sinistra (≈ 25% dello schermo) | **−1** al contatore (correzione errori) |
| Tap | **Pulsante panico** (angolo alto destro) | **Kill switch effetti** + **abbaio di richiamo** (vedi sotto). NON tocca il contatore. |
| **Pressione lunga (2 s)** | **Ingranaggio impostazioni** (angolo basso destro) | Apre il pannello impostazioni (vedi sotto). Il tap semplice non fa nulla. |

- Il decremento è un **tap semplice, senza conferma** (decisione esplicita del committente: ambiente informale, la semplicità vince).
- Le due zone devono essere enormi e a prova di mira ubriaca. Feedback visivo immediato su ogni tap (il numerone pulsa) + feedback aptico (vibrazione breve) se il tablet lo supporta + suono.
- Il decremento ha un feedback visivamente distinto (es. pulsazione "in giù", tinta blu) per far capire che si è tolto, non aggiunto. **Il decremento non attiva MAI animazioni/easter egg** (vedi ANIMATIONS_SPEC.md → regola 0).
- Il contatore non scende mai sotto 0.
- Il totale si mostra sempre su **sei cifre** con gli zeri davanti (`kCounterDigits`): sotto lo zero riempitivo il numero vero resta leggibile e il tabellone non balla.
- Anti-doppio-conteggio: debounce di ~80 ms sui tap per evitare doppi tocchi hardware, ma senza penalizzare il tapping veloce delle combo (vedi ANIMATIONS_SPEC.md → Combo).

## Pulsante panico (kill switch effetti)

Con tante animazioni concatenabili serve un freno d'emergenza utilizzabile in tempo reale dai baristi:

- **Posizione**: angolo alto destro, piccolo e discreto, con padding generoso che lo isola dalla zona +1 (non deve essere premuto per sbaglio, né rubare tap al contatore).
- **Comportamento**: al tap, parte una **esplosione a tutto schermo (~1 s)** che copre visivamente qualsiasi cosa stia succedendo; sotto la maschera vengono **svuotata la coda effetti, fermate tutte le animazioni in corso, fermati tutti i suoni, azzerata la combo e resettati gli stati persistenti** (es. tette). Quando l'esplosione svanisce, resta la schermata pulita col numerone.
- **Abbaia** (v5, richiesta del committente): il suono del pulsante è l'abbaio di un cane (`dog_bark.wav`), che serve anche da **richiamo per i mad dog**. Ha preso il posto del botto dell'esplosione; il lampo a schermo resta. Segue lo switch «Effetti sonori» come ogni altro suono. Conseguenza voluta: premere la X per chiamare i mad dog spegne anche gli effetti in corso.
- **Il contatore non viene toccato**: il kill switch agisce solo sul layer effetti.
- Deve funzionare **sempre**, anche nel mezzo dell'animazione più pesante: priorità assoluta, nessuna coda.

## Pannello impostazioni

Accessibile SOLO con pressione lunga di 2 secondi sull'icona ingranaggio (angolo basso destro, piccola, opacità ridotta): il tap semplice è ignorato, per essere a prova di dita ubriache. Si apre come overlay sopra la schermata; mentre è aperto i tap sul contatore sono disabilitati e gli effetti in corso vengono fermati (equivalente a un `killAll()` silenzioso, senza esplosione).

Contenuto, volutamente minimale (le voci oltre le prime quattro sono le aggiunte v2 approvate dal committente, design/mockups/DECISIONS.md):

- **Imposta contatore**: campo numerico per scrivere a mano il valore del totale (es. per la migrazione iniziale o per correzioni grosse). Richiede conferma esplicita mostrando "vecchio → nuovo". La modifica viene registrata nel log come record di tipo `adjust` con il delta risultante, così lo storico resta coerente.
- **Imposta record** (chiesto dal committente il 7/12/2026): campo numerico per scrivere a mano il record del badge RECORD (la serata migliore), con la stessa conferma "vecchio → nuovo". Non può stare sotto il conteggio di stasera. Il valore a mano vale per tutte le serate passate: il ricalcolo dal log all'avvio non lo riscrive, e lo supera solo una serata successiva che fa di più. Non tocca il totale né il log.
- **Audio**: interruttore on/off degli effetti sonori.
- **Minuti di idle**: dopo quanti minuti di inattività parte la faccina annoiata (default 10).
- **Soglia tilt**: quanti mad dog nella finestra di 2 ore fanno scattare il tilt (default 100, passi di 10; la finestra di osservazione è fissa).
- **Durata tilt**: quanti secondi resta in scena il tilt (default 60).
- **Messaggio tilt**: il testo sotto alla scritta TILT (default «CALMA RAGAZZI, IL MAD DOG VA RISPETTATO»; campo vuoto ⇒ si usa il default).
- **Timbro Ciommo ogni N**: ogni quanti tap di combo piomba il timbro gigante (default 5, da 2 a 20).
- **Stagione**: il tema del tabellone — Nessuna (default) / Halloween / Natale. Scelta **manuale** (niente automatismo per data); l'elenco è pensato per crescere.
- **Andamento** (v5): apre la videata dei grafici (vedi sotto). «Indietro» riporta al pannello.
- **Importa storico (CSV)** (chiesto dal committente il 7/12/2026): solo nella versione web, carica le serate contate prima che il log esistesse. Riepilogo e conferma prima di scrivere; il totale non cambia. Formato e regole in [IMPORT_STORICO.md](IMPORT_STORICO.md).
- **Chiudi**: unico modo per uscire; nessun altro elemento di navigazione.

Il pannello è pensato per crescere (fase 2: export backup, gestione sync), ma non deve contenere altro oltre alle voci elencate qui.

## Andamento (v5)

Chiesta dal committente: una videata coi grafici dell'andamento dei mad dog, dentro al pannello impostazioni. Prende tutto lo schermo (il grafico vuole larghezza); il pannello resta aperto sotto, quindi il conteggio resta sospeso come per il resto del pannello.

Quattro grafici a barre, uno alla volta, scelti da una fila di bottoni:

- **Serate**: il netto delle ultime 30 serate, una barra per serata (le serate senza tap valgono 0). In oro la **serata record** del badge, se è tra le 30; altrimenti la migliore delle 30.
- **Stasera**: la serata in corso ora per ora; se stasera non è ancora entrato nessun mad dog (es. di pomeriggio), la serata precedente. In oro l'**ora di punta**.
- **Giorni**: la media per serata, per giorno della settimana. Contano solo le serate **concluse** con almeno un mad dog (una serata a zero è un giorno di chiusura, non una serata storta); il giorno è quello del mezzogiorno che apre la serata, quindi il venerdì notte resta venerdì. In oro il giorno migliore.
- **Mesi**: il netto degli ultimi 12 mesi, mese per mese (la serata va nel mese del suo mezzogiorno d'apertura). In oro il mese migliore.

Regole comuni:

- I numeri vengono dal log locale, solo `type='tap'` (incrementi meno decrementi), raggruppati per serata col confine di mezzogiorno come il badge OGGI. Gli `adjust` dal pannello restano fuori, compreso quello del giorno dell'installazione: **il primo mese i grafici saranno quasi vuoti**, ed è giusto così.
- Si legge solo all'apertura della videata, mai sul percorso di un tap; si guarda indietro al massimo 12 mesi.
- Senza log (piattaforma senza sqflite) la videata lo dice con un messaggio; senza dati ancora, invita a tornare dopo qualche serata.
- **Demo web**: su GitHub Pages il log non esiste, quindi la videata mostra **dati di esempio** deterministici (lunedì chiuso, venerdì e sabato pieni, picco verso mezzanotte) con l'etichetta ben visibile **«DEMO — dati di esempio»**. Sul tablet i dati di esempio non arrivano mai.

## Persistenza (MVP: locale)

- Il totale vive in **shared_preferences**, scritto a ogni tap (vedi ARCHITECTURE.md).
- Ogni tap scrive anche un record `(timestamp, ±1)` nel log locale sqflite, fire-and-forget.
- Nessuna rete richiesta: l'app è completamente autonoma. Nessun indicatore di connessione.
- Backup giornaliero minimo su file (ultimi 7 giorni), vedi ARCHITECTURE.md → Rischio noto.

## Migrazione

- Primo avvio: se `counter_total` non esiste, inizializzarlo a **`INITIAL_COUNT = 0`**.
- **Subentro manuale.** Il valore del vecchio counter non viene cablato nel codice: il giorno dell'installazione si legge il numero sul tablet vecchio e lo si scrive dal pannello impostazioni → "Imposta contatore". La modifica entra nel log come record `type='adjust'`.
- Motivo: il vecchio counter resta in servizio fino allo switch e continua a salire, quindi una costante fissata oggi sarebbe già superata domani.
- Da qui in avanti il totale rappresenta la storia del pub: perderlo è il peggior bug possibile del progetto.

## Avvio

1. Splash minimale a tema (logo House of Mad Dogs su fondo scuro).
2. Lettura del totale da storage → mostra il numerone.
3. Pronto a contare in < 2 secondi dall'apertura.

## Suoni

- Audio **a tutto volume**: ogni tap ha un suono corto; gli easter egg hanno suoni dedicati (specifiche in ANIMATIONS_SPEC.md).
- Volume gestito dal sistema del tablet; l'app non abbassa mai l'audio da sola.

## Record del giorno (v2)

- Il "giorno" del pub va da **mezzogiorno a mezzogiorno** (ora locale): la serata vive a cavallo della mezzanotte, e a mezzogiorno il pub è certamente vuoto. A mezzogiorno la finestra si chiude e ne parte una nuova.
- Si contano i tap **netti delle correzioni** (`type='tap'`): gli `adjust` dal pannello sono correzioni di storia, non cicchetti.
- Il **record** è la miglior finestra di sempre, **al netto delle correzioni**: appena il giornaliero lo supera il record sale subito, e se poi una correzione −1 riporta giù il giornaliero, il record di stasera scende con lui fino, al più, al record di prima (es. a 40 col record a 40, cinque cicchetti per prova e poi tolti: il record torna 40, non resta 45). Le serate chiuse non si toccano più. Parte da 0: **il primissimo mad dog del primissimo giorno è già un record**. Correzione chiesta dal committente il 7/12/2026: fino alla v5 il record restava al picco.
- Giornaliero e record sono **sempre a schermo** (badge `OGGI n · RECORD m`, piccolo e discreto, in alto a sinistra; a video il giornaliero non scende mai sotto zero). Al superamento del record parte la festa **RECORD — Let's celebrate!** (v5, ANIMATIONS_SPEC → §8): un minuto di scritta, prima a tutto schermo e poi in una fascia in alto, una sola volta per finestra. Il conteggio non si ferma mai. Il giorno dell'installazione il primo mad dog è già un record: parte subito un minuto di festa.
- Fonte di verità: il log sqflite quando c'è (all'avvio il conteggio della finestra si ricalcola da lì); le prefs fanno da cache. Il rollover scatta col timer di mezzogiorno e, come rete, a ogni tap e a ogni avvio; è idempotente per chiave di finestra.

## Tilt (v2)

- Oltre la **soglia** di incrementi (default 100, dal pannello) nella **finestra mobile di 2 ore**, il tabellone "va in tilt": velo scuro sfocato, scritta TILT gigante che vibra, messaggio personalizzabile, barra del tempo che si svuota.
- **Il conteggio non si ferma MAI** (regola d'oro 2): la scena è solo scenografica, i tap la attraversano e contano normalmente. Pulsante panico e ingranaggio restano sopra la scena: il panico (o l'apertura impostazioni) la spegne subito.
- Finita la durata (default 60 s, dal pannello), la scena svanisce e la finestra di osservazione riparte vuota.
- Dopo un riavvio la finestra si ricarica dagli incrementi delle ultime 2 ore nel log: il tilt non si aggira spegnendo e riaccendendo il tablet.

## Stagioni (v2)

- Temi scelti **a mano** dal pannello (voce «Stagione»): **Nessuna / Halloween / Natale**, elenco pensato per crescere. Niente automatismo per data (DECISIONS → 06).
- Resa: **cornice colorata** ai bordi (arancio zucca / verde abete) con alone verso l'interno, e **decorazioni discrete ai 4 angoli**, dietro al numerone — pipistrelli e zucche per Halloween; palline, pacchi regalo e bastoncini di zucchero per Natale, più la **neve**. L'angolo in alto a sinistra resta **libero** per il badge OGGI/RECORD: lì le decorazioni (neve compresa) non disegnano, altrimenti il record non si legge (`kSeasonRecordClearZone`); la cornice invece resta intera.
- Lo sfondo resta quasi nero (pub buio); tutto è disegnato, niente asset. Arancio e verde sono accenti stagionali fuori dalla palette base: il resto della UI non li usa mai.

## Stati speciali

- **Inattività**: dopo un periodo senza tap parte l'animazione "faccina annoiata" (vedi ANIMATIONS_SPEC.md → Idle).
- **Errore di scrittura storage**: ritentare, loggare, mai bloccare l'UI né perdere il valore in memoria.

## Fase 2 (fuori scope, ma predisposta)

- **Persistenza online** (Firebase o simili) tramite una nuova implementazione di `CounterRepository`, con migrazione del totale e del log tap locali.
- Statistiche online (sito o pagina pubblica). Quelle **locali** sono già arrivate: il conteggio di stasera e il record di serata con la v2 (vedi Record del giorno), i grafici dell'andamento con la v5 (vedi Andamento).
- Sito/pagina pubblica di consultazione del contatore.
- Il log locale dei tap con timestamp raccoglie i dati necessari **da subito**, così la fase 2 avrà storico retroattivo.
