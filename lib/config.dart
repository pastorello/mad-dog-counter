/// Costanti di configurazione dell'app.
///
/// Regola d'oro 4 (CLAUDE.md): qui dentro vive OGNI numero magico e OGNI
/// stringa mostrata a schermo. Niente valori sparsi nel codice.
///
/// I valori regolabili dall'utente (audio on/off, minuti di idle) NON stanno
/// qui: vivono in shared_preferences. Qui c'è solo il loro default.
library;

import 'package:material_ui/material_ui.dart';

// ---------------------------------------------------------------------------
// Contatore
// ---------------------------------------------------------------------------

/// Valore iniziale al primissimo avvio, quando `counter_total` non esiste.
///
/// Si parte da zero di proposito: il subentro al vecchio counter del pub si fa
/// a mano dal pannello impostazioni il giorno dell'installazione, perché il
/// counter vecchio resta in servizio fino allo switch e continua a salire.
/// Vedi docs/FUNCTIONAL_SPEC.md → Migrazione.
const int kInitialCount = 0;

/// Il contatore non scende mai sotto questo valore.
const int kMinCount = 0;

/// Debounce sui tap, contro i doppi tocchi hardware.
/// Volutamente basso: non deve penalizzare il tapping veloce delle combo.
const Duration kTapDebounce = Duration(milliseconds: 80);

// ---------------------------------------------------------------------------
// Combo
// ---------------------------------------------------------------------------

/// Tempo massimo tra due incrementi perché la combo prosegua.
const Duration kComboWindow = Duration(seconds: 2);

/// Ogni quanti tap di combo piomba il timbro gigante "Ciommo Approved"
/// (5, 10, 15… col default). DECISO col committente (design/mockups/
/// DECISIONS.md → 02): l'intervallo è regolabile dal pannello, questo è
/// solo il default coi suoi estremi.
const int kCiommoIntervalDefault = 5;
const int kCiommoIntervalMin = 2;
const int kCiommoIntervalMax = 20;
const String kPrefsCiommoInterval = 'ciommo_interval';
const String kSettingsCiommoIntervalLabel = 'Timbro Ciommo ogni (tap combo)';

/// Soglie a cui la combo cambia livello (moltiplicatore e testo celebrativo).
const List<int> kComboThresholds = <int>[3, 5, 8, 12, 20];

/// Testi celebrativi delle combo, uno per soglia in [kComboThresholds].
///
/// PROVVISORI: la lista definitiva arriva dai baristi
/// (CLAUDE.md → Domande aperte).
const List<String> kComboTexts = <String>[
  'Bello!',
  'Grande!',
  'Fantastico!',
  'Incredibile!',
  'LEGGENDARIO!',
];

// ---------------------------------------------------------------------------
// Idle
// ---------------------------------------------------------------------------

/// Default dei minuti di inattività prima della faccina annoiata.
/// Il valore effettivo è modificabile dal pannello impostazioni.
const int kIdleMinutesDefault = 10;

/// Default dell'interruttore audio.
const bool kSoundEnabledDefault = true;

// ---------------------------------------------------------------------------
// Durate degli effetti
// ---------------------------------------------------------------------------
// Da tarare a mano sul tablet vero (ANIMATIONS_SPEC.md). Sono qui apposta
// perché la taratura sia un numero da cambiare, non un refactoring.

/// Pulsazione del numerone a ogni tap.
const Duration kTapPulseDuration = Duration(milliseconds: 150);

/// Roll verticale della singola cifra che cambia.
const Duration kDigitRollDuration = Duration(milliseconds: 220);

/// Shake orizzontale quando il totale finisce per 67.
const Duration kShake67Duration = Duration(milliseconds: 1500);

/// Fuochi d'artificio sui multipli di 100.
const Duration kFireworksDuration = Duration(milliseconds: 3500);

// Le due salve partono dai angoli bassi e sparano verso il centro alto: una
// copre la meta' sinistra dello schermo, l'altra la meta' destra. I valori
// sotto servono a farle ARRIVARE al centro — con la forza iniziale la salva
// si spegneva a un quarto di schermo e i coriandoli si notavano appena.

/// Spinta iniziale di un coriandolo dei fuochi, minima e massima.
///
/// Tarata a schermo sul tablet: sotto i 120 la salva si spegneva
/// nell'angolo senza arrivare al centro, sopra i 300 lo attraversava in
/// mezzo secondo e usciva dal bordo alto. Qui i coriandoli fanno l'arco e
/// restano in scena per la durata dell'effetto.
const double kFireworksBlastForceMin = 110;
const double kFireworksBlastForceMax = 220;

/// Inclinazione del tiro rispetto all'orizzonte, in radianti (45°).
///
/// Conta quanto la forza: a 60° i coriandoli salivano quasi dritti e
/// ricadevano vicino all'angolo. A 45° la componente orizzontale e quella
/// verticale sono uguali, e la salva spazza davvero la sua metà schermo.
const double kFireworksBlastAngle = 0.7853981633974483; // pi / 4

/// Attrito dell'aria: sotto il default del pacchetto (0,05), altrimenti i
/// coriandoli frenano prima di arrivare a meta' schermo.
const double kFireworksDrag = 0.015;

/// Quanto in fretta ricadono. Bassa: devono attraversare in arco, non
/// tuffarsi subito né sfilare dritti fuori dal bordo alto.
const double kFireworksGravity = 0.15;

/// Quanti coriandoli per salva, e ogni quanto ne parte uno.
const int kFireworksParticles = 20;
const double kFireworksEmissionFrequency = 0.05;

/// Palla da bowling + ricomposizione sui multipli di 1000.
const Duration kStrikeDuration = Duration(milliseconds: 5500);

/// Durata della pioggia di cuoricini che accompagna le tette.
const Duration kHeartsBurstDuration = Duration(milliseconds: 900);

/// Quanti cuoricini partono nella salva.
const int kHeartsCount = 18;

/// Gravità dei cuoricini: devono ricadere, non galleggiare.
const double kHeartsGravity = 0.45;

/// Morph delle cifre quando una coppia di 8 adiacenti si forma o si rompe.
const Duration kBoobsMorphDuration = Duration(milliseconds: 400);

/// La scena delle tette non è più persistente (v3): dopo il morph il disegno
/// resta un attimo in posa, poi si ESPANDE fino a toccare i bordi dello
/// schermo e sfuma. A fine scena le cifre tornano normali anche se il totale
/// resta sugli 8 adiacenti (es. fermo su 88): niente tette parcheggiate.
/// Questa è la durata di posa + espansione, dopo il morph.
const Duration kBoobsBlowUpDuration = Duration(milliseconds: 2000);

/// Frazione iniziale di [kBoobsBlowUpDuration] di sola posa, ferma: la
/// battuta va letta prima dell'esplosione.
const double kBoobsBlowUpHoldFraction = 0.3;

/// Da quale frazione dell'espansione il disegno comincia a sfumare.
const double kBoobsBlowUpFadeStart = 0.75;

/// Esplosione a tutto schermo del pulsante panico.
const Duration kPanicBlastDuration = Duration(milliseconds: 1000);

/// Micro-animazione di risveglio della faccina idle al primo tap.
const Duration kIdleWakeDuration = Duration(milliseconds: 1000);

// ---------------------------------------------------------------------------
// Controlli di servizio
// ---------------------------------------------------------------------------

/// Durata della pressione lunga sull'ingranaggio per aprire le impostazioni.
/// Il tap semplice non fa nulla: è a prova di dita ubriache.
const Duration kSettingsLongPress = Duration(seconds: 2);

/// Spessore dell'anello rosso che si riempie mentre si tiene premuto:
/// sottile non si notava, e la pressione lunga sembrava non fare niente.
const double kSettingsRingStroke = 4;

/// Frazione di larghezza schermo occupata dalla zona di decremento (sinistra).
/// Il resto è zona di incremento.
const double kDecrementZoneWidthFraction = 0.25;

// ---------------------------------------------------------------------------
// Palette (UX_UI_SPEC.md → Brand system)
// ---------------------------------------------------------------------------
// Colori ufficiali di stampa: bianco / Pantone 186C / Pantone 2728C.
// Mai bianco puro, mai rosa.

/// Sfondo nero-antracite, con una punta di blu come nei logo.
const Color kBackground = Color(0xFF0E0E14);

/// Rosso Pantone 186C — il rosso del bicchiere House of Mad Dogs.
const Color kPrimaryRed = Color(0xFFC8102E);

/// Blu Pantone 2728C pieno, per gli accenti (feedback del decremento).
const Color kAccentBlue = Color(0xFF0047BB);

/// Navy della bandierina, per le superfici.
const Color kSurfaceNavy = Color(0xFF204070);

/// Bianco sporco: il testo e il numerone. Mai `Colors.white`.
const Color kTextColor = Color(0xFFF0F0F0);

/// Oro/ambra dei momenti epici: fuochi, glow della combo.
const Color kCelebrationGold = Color(0xFFF0A830);

/// Rosa carne delle tette (effetto 8 adiacenti) e rosa dei cuoricini.
/// Sono l'unica eccezione al "niente rosa" della palette (UX_UI_SPEC →
/// Palette): lì il divieto nasce da una foto con dominante calda, qui il rosa
/// è la battuta — un 88 rosso non si legge come una tetta.
const Color kFleshPink = Color(0xFFEFA79B);
const Color kHeartPink = Color(0xFFE86A8A);

/// Altezza della bandierina olandese in fondo allo schermo. Tre strisce:
/// a 12 era corretta ma timida — portata a 40 con la v2 (DECISIONS → 04),
/// la firma si deve vedere da dietro il bancone.
const double kDutchFlagHeight = 40;

// ---------------------------------------------------------------------------
// Tipografia
// ---------------------------------------------------------------------------

/// Font dei testi celebrativi e dello STRIKE! (lettering brush, come il
/// poster). Fino alla v2 era anche il font delle cifre.
const String kDisplayFont = 'Creepster';

/// Alternativa più morbida, già nel pacchetto: da validare sul tablet vero.
const String kDisplayFontAlt = 'Knewave';

/// Font delle SOLE cifre del numerone (v2): scelto per confronto nei mockup
/// (design/mockups/DECISIONS.md → 05), «meno Halloween ma sempre da pub».
/// Peso 700 (PassionOne-Bold.ttf, OFL in design/fonts/).
const String kCounterFont = 'Passion One';

/// Font del logo HoMD: "HOUSE OF MAD DOGS" e la tagline. È il font vero,
/// preso dal vettoriale ufficiale del committente (Sottobicchiere HoMD
/// 93x93.pdf, font incorporato Oswald-Bold), non un sans generico a caso.
const String kBrandFont = 'Oswald';

// ---------------------------------------------------------------------------
// Storage
// ---------------------------------------------------------------------------

/// Chiave shared_preferences del totale. Fonte di verità del prodotto.
const String kPrefsCounterTotal = 'counter_total';

/// Chiave shared_preferences dell'interruttore audio.
const String kPrefsSoundEnabled = 'sound_enabled';

/// Chiave shared_preferences dei minuti di idle.
const String kPrefsIdleMinutes = 'idle_minutes';

/// Nome del database sqflite che ospita il log dei tap.
const String kTapLogDatabase = 'mad_dog_taps.db';

/// Il log dei tap nella versione web (shared_preferences → localStorage):
/// una stringa per mese, chiave prefisso + `YYYYMM`, e l'elenco dei mesi.
const String kPrefsTapLogMonthPrefix = 'tap_log_';
const String kPrefsTapLogMonths = 'tap_log_months';

/// Versione dello schema del log dei tap.
const int kTapLogSchemaVersion = 1;

// ---------------------------------------------------------------------------
// Suoni (assets/sounds/)
// ---------------------------------------------------------------------------
// Set sintetizzato proceduralmente, nessuna licenza da gestire.
// I nomi dei file sono il contratto col codice: per cambiare un suono si
// sostituisce il WAV mantenendo il nome. Mappa completa e durate in
// assets/sounds/README.md.
//
// Il percorso e' relativo alla root degli asset: `audioplayers` con
// AssetSource vuole il path senza il prefisso `assets/`.

const String _sfxDir = 'sounds';

/// Tap di incremento.
const String kSfxTapPop = '$_sfxDir/tap_pop.wav';

/// Tap di decremento: blip discendente, volutamente diverso dall'incremento.
const String kSfxTapDown = '$_sfxDir/tap_down.wav';

/// Soglie della combo. Per il pitch crescente dei pop si riusa [kSfxTapPop]
/// con playback rate variabile, non un file per livello.
const String kSfxComboMilestone = '$_sfxDir/combo_milestone.wav';

/// Il totale finisce per 67.
const String kSfxWobble67 = '$_sfxDir/wobble_67.wav';

/// Trasformazione degli 8 adiacenti. Solo al momento del morph, mai in loop.
const String kSfxBoing = '$_sfxDir/boing.wav';

/// Multiplo di 100.
const String kSfxFireworks = '$_sfxDir/fireworks.wav';

/// Multiplo di 1000, parte 1: rotolamento, da sincronizzare con l'ingresso
/// della palla.
const String kSfxBowlingRoll = '$_sfxDir/bowling_roll.wav';

/// Multiplo di 1000, parte 2: impatto, birilli e campanella.
const String kSfxBowlingStrike = '$_sfxDir/bowling_strike.wav';

/// Apice dell'apoteosi (100.000). Fino alla v5 era anche il suono del
/// pulsante panico, che ora abbaia ([kSfxDogBark]).
const String kSfxPanicExplosion = '$_sfxDir/panic_explosion.wav';

/// Pulsante panico: un abbaio, richiamo per i mad dog (richiesta del
/// committente, v5). Registrazione vera in pubblico dominio (CC0) scelta dal
/// committente: fonte e lavorazione in assets/sounds/README.md.
const String kSfxDogBark = '$_sfxDir/dog_bark.wav';

/// Risveglio dopo l'idle. L'idle in se' e' muto per specifica: non deve
/// disturbare il pub nei momenti calmi.
const String kSfxWakeJubilation = '$_sfxDir/wake_jubilation.wav';

/// Lo stencil delle decine: Frank che grida "Yeehaw!" (v6, richiesta del
/// committente). Registrazione CC0 scelta dal committente su Freesound:
/// fonte e lavorazione in assets/sounds/README.md.
const String kSfxYeehaw = '$_sfxDir/yeehaw.wav';

/// Tutti i suoni, per il precaricamento all'avvio.
const List<String> kAllSfx = <String>[
  kSfxTapPop,
  kSfxTapDown,
  kSfxComboMilestone,
  kSfxWobble67,
  kSfxBoing,
  kSfxFireworks,
  kSfxBowlingRoll,
  kSfxBowlingStrike,
  kSfxPanicExplosion,
  kSfxWakeJubilation,
  kSfxDogBark,
  kSfxYeehaw,
];

/// Quanti player audio tenere in pool. Durante una combo i pop si
/// sovrappongono: con un player solo ogni tap taglierebbe il precedente.
const int kSfxPoolSize = 6;

/// Ritardo tra il rotolamento della palla e l'impatto sui birilli, nello
/// strike dei multipli di 1000. Corrisponde alla durata di `bowling_roll.wav`.
const Duration kStrikeImpactDelay = Duration(milliseconds: 1800);

/// La parola che sbatte in alto quando la palla colpisce.
const String kStrikeText = 'STRIKE!';

/// Corpo della parola: più grande dei testi combo, è il momento più epico.
const double kStrikeTextSize = 88;

// ---------------------------------------------------------------------------
// Combo — parametri di taratura
// ---------------------------------------------------------------------------

/// Da quanti tap consecutivi si vede il moltiplicatore.
/// Sotto questa soglia non c'è ancora "combo", c'è solo gente che conta.
const int kComboMinCount = 2;

/// Di quanto sale il pitch del pop a ogni tap della combo.
/// Si riusa `tap_pop.wav` accelerandolo, invece di un file per livello.
const double kComboPitchStep = 0.06;

/// Tetto del pitch: oltre, il pop diventa un fischio.
const double kComboPitchMax = 1.8;

// Lo slam del timbro gigante, v4: i timbri girano su tre posti (sinistra,
// destra, centro), sono TUTTI alti metà monitor e RESTANO a video finché
// dura la combo, uno per posto — chiesto dal committente dopo l'anteprima.
// I laterali si appoggiano sulla bandierina olandese; il centrale scende
// quanto basta per stare tutto sotto la scritta della combo, e il suo
// fondo finisce dietro la bandierina. Inclinazione dei mockup (DECISIONS →
// 02: −14°).
const double kCiommoSlamAngle = -0.24434609527920614; // −14° in radianti

/// Quanti posti ha il giro dei timbri: sinistra, destra, centro.
const int kCiommoSlamSlots = 3;

/// Altezza del timbro, in frazione dell'ALTEZZA DELLO SCHERMO, uguale nei tre
/// posti. È l'altezza del disegno vero: l'asset è ritagliato al filo della
/// line-art, niente margini trasparenti che lo rimpiccioliscano a vista.
const double kCiommoSlamHeightFraction = 0.5;

/// Di quanto scende sotto il suo centro il disegno ruotato di −14°, in
/// altezze di timbro: 0,535 misurato sull'asset (è l'angolo della «A» di
/// APPROVED), più un filo di respiro. Serve ad appoggiare il timbro sulla
/// bandierina olandese senza che la scritta ci finisca sopra.
const double kCiommoSlamReachDown = 0.54;

/// Di quanto sale sopra il suo centro il disegno ruotato, in altezze di
/// timbro: 0,508 misurato sull'asset (la tesa del cappello), più un filo di
/// respiro. Serve a mettere il timbro centrale tutto sotto la scritta.
const double kCiommoSlamReachUp = 0.51;

/// Respiro dei timbri laterali dal bordo dello schermo.
const double kCiommoSlamSideMargin = 48;

/// L'entrata del timbro: piomba grande e trasparente e si schiaccia a
/// grandezza vera (il ~12% dei 2 s dei mockup). Poi resta lì, senza
/// sfumare: se ne va con la dissolvenza di fine combo.
const Duration kCiommoSlamInDuration = Duration(milliseconds: 240);

/// Scala di partenza: il timbro arriva grande e trasparente e piomba a 1.
const double kCiommoSlamStartScale = 1.7;

/// Proporzioni dell'asset del timbro (776×976 px, ritagliato al filo della
/// line-art): lo slot esiste già prima che il PNG si decodifichi, e resta
/// sano anche se non si decodifica.
const double kCiommoStampAspect = 776 / 976;

/// Quanto rosso di fondo prende TUTTO lo schermo al culmine della combo:
/// il bagliore non si ferma alle zone di tap, tinge anche la fascia -1.
const double kComboGlowBaseAlpha = 0.10;

/// Raggio del nucleo caldo attorno al numerone, in frazione del lato corto.
/// Oltre 1 perché deve arrivare fino agli angoli, non spegnersi a metà.
const double kComboGlowRadius = 1.2;

/// Durata della dissolvenza a fine combo.
/// «Gli effetti sfumano dolcemente» (ANIMATIONS_SPEC → Fine combo).
const Duration kComboFadeDuration = Duration(milliseconds: 450);

/// Quanto aspetta `ComboOverlay`, dopo che la combo finisce, prima di
/// smontarsi del tutto (torna a `SizedBox.shrink()`). Deve coprire la
/// dissolvenza di bagliore/testo ([kComboFadeDuration]) con un margine: se
/// fosse uguale, lo smontaggio rischierebbe di tagliarla a meta'.
const Duration kComboDismissDelay = Duration(milliseconds: 600);

/// Distanza dal bordo alto del blocco combo (moltiplicatore + testo), che in
/// alto al centro ci sta di casa.
const double kTopOverlayTop = 40;

/// Le due righe della combo (moltiplicatore + testo celebrativo) prendono
/// META' DEL MONITOR: chiesto dal committente dopo l'anteprima della v3.
/// In v2 erano corpi fissi, 160 + 140 (DECISIONS → 04): i corpi ora si
/// ricavano dall'altezza dello schermo, ripartiti nel rapporto storico.
const double kComboBlockHeightFraction = 0.5;
const double kComboMultiplierBlockShare = 160 / 300;

// ---------------------------------------------------------------------------
// Combo — pioggia di bicchierini
// ---------------------------------------------------------------------------
// Sullo sfondo, dietro a moltiplicatore/testo e timbri Ciommo: sono loro
// l'evento, la pioggia è l'atmosfera attorno. Per questo restano pochi e mai
// a piena opacità — ma devono vedersi, non essere puntini.

/// Quanti bicchierini cadono in loop finché la combo resta viva.
const int kComboRainDropCount = 6;

/// Quanto impiega un bicchierino ad attraversare tutto lo schermo, dall'alto
/// in basso, prima di ricominciare dall'alto.
const Duration kComboRainCycleDuration = Duration(milliseconds: 2600);

/// Altezza di un bicchierino della pioggia. Triplicata rispetto ai 34
/// iniziali: da dietro il bancone non si vedevano proprio.
const double kComboRainDropSize = 102;

/// Trasparenza dei bicchierini della pioggia. Restano dietro ai timbri di
/// Ciommo, che sono l'evento vero della combo lunga.
const double kComboRainOpacity = 0.30;

// ---------------------------------------------------------------------------
// Asset immagine
// ---------------------------------------------------------------------------

/// Timbro "Ciommo Approved", line-art bianco sporco su fondo scuro.
const String kImgCiommoApproved = 'assets/images/ciommo_approved.png';

/// Variante badge rotonda dello stesso timbro.
const String kImgCiommoSticker = 'assets/images/ciommo_sticker_round.png';

/// Lo stencil delle decine (v6): il personaggio ritagliato dall'illustrazione
/// del committente, senza cornice, su fondo trasparente. Sorgente in
/// design/raw/cowboy_stencil_cornice.jpg.
const String kImgCowboyStencil = 'assets/images/cowboy_stencil.png';

/// Proporzioni dell'asset (681x720): lo slot esiste prima del decode.
const double kCowboyStencilAspect = 681 / 720;

// ---------------------------------------------------------------------------
// Pannello impostazioni
// ---------------------------------------------------------------------------

/// Estremi ammessi per i minuti di idle. Sotto il minimo la faccina
/// comparirebbe tra un giro di Mad Dog e l'altro; sopra il massimo non
/// comparirebbe mai.
const int kIdleMinutesMin = 1;
const int kIdleMinutesMax = 60;

/// Valore massimo accettato dal campo "Imposta contatore". Non è un limite di
/// prodotto, è una rete contro il dito che resta premuto sul tastierino.
const int kMaxSettableTotal = 99999999;

// Testi del pannello. Stanno qui come tutto il resto della UI
// (regola d'oro 4): niente stringhe cablate nei widget.
const String kSettingsTitle = 'Impostazioni';
const String kSettingsCounterLabel = 'Imposta contatore';
const String kSettingsCounterHint = 'Nuovo totale';
const String kSettingsApply = 'Imposta';
const String kSettingsConfirm = 'Conferma';
const String kSettingsCancel = 'Annulla';
const String kSettingsAudioLabel = 'Effetti sonori';
const String kSettingsIdleLabel = 'Minuti di inattività';
const String kSettingsClose = 'Chiudi';
const String kSettingsInvalidNumber =
    'Serve un numero tra 0 e $kMaxSettableTotal';

// «Imposta record» (chiesto dal committente il 7/12/2026): il record della
// serata migliore, scritto a mano come il totale e con la stessa conferma.
const String kSettingsRecordLabel = 'Imposta record';
const String kSettingsRecordHint = 'Mad dog della serata migliore';
const String kSettingsRecordCurrent = 'Record attuale: {record}';

/// Il record non può stare sotto stasera: stasera è una serata anche lei.
const String kSettingsRecordBelowTonight =
    'Stasera siete già a {today}: il record non può essere più basso';

// ---------------------------------------------------------------------------
// Intestazione e badge del record (v2)
// ---------------------------------------------------------------------------
// Decisioni nei mockup (DECISIONS → 01): intestazione al bordo alto che si
// dissolve durante gli effetti; badge OGGI/RECORD sempre a schermo, alto a
// sinistra, numeri in oro.

/// L'intestazione sopra al contatore, in Oswald Bold come il marchio.
const String kHeaderText = 'MAD DOG COUNTER';
const double kHeaderTextSize = 44;
const double kHeaderTracking = 6;

/// Ink all'80%: presente ma non compete col numerone.
const Color kHeaderColor = Color(0xCCF0F0F0);

/// Quanto impiega l'intestazione a dissolversi quando la fascia alta serve
/// agli eventi (combo, strike, faccina) e a tornare dopo.
const Duration kHeaderFadeDuration = Duration(milliseconds: 450);

/// Il badge col giornaliero e il record da battere: una riga sola, mai
/// `Text` a cifra singola.
const String kDailyLabel = 'OGGI';
const String kRecordLabel = 'RECORD';

/// Primo giorno, nessun record ancora: `RECORD —`.
const String kRecordEmptyPlaceholder = '—';
const double kBadgeTextSize = 26;
const double kBadgeTracking = 1.5;
const double kBadgeTop = 36;
const double kBadgeLeft = 40;

/// Etichette in ink al 55%, numeri in oro ([kCelebrationGold]).
const Color kBadgeLabelColor = Color(0x8CF0F0F0);

// ---------------------------------------------------------------------------
// Marchio House of Mad Dogs
// ---------------------------------------------------------------------------

/// Altezza del solo bicchiere, dentro al marchio fisso in fondo alla
/// schermata (`HomdBrandMark`: bicchiere + "HOUSE OF MAD DOGS" + tagline,
/// come nel sottobicchiere ufficiale).
///
/// Raddoppiata rispetto ai 64 iniziali: il marchio era corretto ma si
/// leggeva appena da dietro il bancone.
const double kHomdMarkSize = 128;

/// Quanto sta sollevato dal bordo basso l'intero marchio (bicchiere, testo e
/// tagline insieme): sopra la bandierina, non a filo.
const double kHomdMarkBottom = kDutchFlagHeight + 8;

/// Spazio tra il bicchiere e "HOUSE OF MAD DOGS".
const double kHomdWordmarkGap = 4;

/// Corpo di "HOUSE OF MAD DOGS" sotto al bicchiere.
const double kHomdWordmarkSize = 30;

/// Spaziatura tra le lettere del wordmark, come nel sottobicchiere.
const double kHomdWordmarkTracking = 2;

/// Spazio tra "HOUSE OF MAD DOGS" e la tagline.
const double kHomdTaglineGap = 6;

/// Corpo della tagline "MAY CAUSE UNFORGETTABLE NIGHTS", più piccolo del
/// wordmark come nel sottobicchiere ufficiale.
const double kHomdTaglineSize = 15;

/// Spaziatura tra le lettere della tagline.
const double kHomdTaglineTracking = 1.2;

/// Quanta altezza dello schermo può occupare al massimo il marchio completo.
///
/// Sotto al numerone resta libero `(1 - kBigNumberHeightFraction) / 2` di
/// altezza, cioè 0,275, MENO il sollevamento dal bordo (`kHomdMarkBottom`,
/// che con la bandierina a 40 vale 48 ≈ 0,04): il tetto sta sotto quella
/// soglia. Stretto da 0,24 a 0,23 con la v2, quando la bandierina è
/// cresciuta (DECISIONS → 04): sul tablet di produzione il marchio si
/// rimpicciolisce di un ~4% invece di salire fin sul numerone.
const double kHomdMarkMaxHeightFraction = 0.23;

/// Frazione della larghezza schermo riservata al marchio nella fila dei
/// timbri di Ciommo, che gli escono ai due lati senza mai passarci sopra.
///
/// È una frazione e non una misura fissa perché la stessa corsia governa
/// due cose che devono restare d'accordo: il marchio non la supera mai (si
/// rimpicciolisce se serve) e i timbri hanno sempre tutto il resto dello
/// schermo. Così su nessuna larghezza uno mangia lo spazio dell'altro.
/// Sul tablet di produzione la corsia è larga a sufficienza perché il
/// marchio ci stia a grandezza piena.
///
/// **La corsia vive fuori dal `FittedBox` che rimpicciolisce i timbri**: se
/// stesse dentro si rimpicciolirebbe con loro, e i timbri finirebbero
/// addosso al marchio.
const double kHomdMarkLaneFraction = 0.30;

/// Respiro tra il marchio e i timbri che gli passano ai lati.
const double kHomdMarkLaneMargin = 20;

// ---------------------------------------------------------------------------
// Numerone
// ---------------------------------------------------------------------------

/// Quante cifre mostra sempre il contatore, zeri davanti compresi: il
/// numerone del pub è un tabellone, non un numero che cresce (`000000`,
/// `000001`, …). Oltre questa larghezza il numero continua a crescere e basta.
const int kCounterDigits = 6;

/// Quanta altezza dello schermo può occupare una cifra.
const double kBigNumberHeightFraction = 0.45;

/// Quanta larghezza può occupare il numero intero: il resto è respiro ai lati.
const double kBigNumberWidthFraction = 0.92;

/// Larghezza dello slot di una cifra, in proporzione alla sua dimensione.
/// Slot a larghezza fissa perché questi font non hanno cifre tabular e il
/// numero ballerebbe a ogni cifra che cambia (UX_UI_SPEC → Tipografia).
///
/// Tarato su Passion One Bold: la cifra più larga è il «4» a 0,548 em
/// (misura dal TTF, advance/unitsPerEm), più un filo d'aria. Era 0,62 su
/// Creepster: lo slot più stretto compra un numerone più grande.
const double kDigitSlotRatio = 0.56;

// ---------------------------------------------------------------------------
// Idle — la faccina annoiata
// ---------------------------------------------------------------------------

/// Lato del quadrato in cui sta la faccina. Cresciuta del 15% rispetto ai
/// 320 iniziali: da dietro il bancone era piccolina.
const double kIdleFaceSize = 368;

/// Quanto scende dal bordo alto: la faccina sta in cima, nella stessa fascia
/// dei contatori della combo, non piantata in mezzo al numerone.
const double kIdleFaceTop = kTopOverlayTop;

/// Durata di un ciclo di respiro: sale, sospira, scende. Lento di proposito.
const Duration kIdleBreathDuration = Duration(milliseconds: 3600);

/// L'ambra della faccina. È l'oro celebrativo della palette: l'arancio del
/// riferimento non è un colore di brand, questo sì e gli somiglia.
const Color kIdleFaceColor = kCelebrationGold;

/// L'azzurro della lacrima. Il blu di brand pieno, su fondo scuro, spariva:
/// questo è lo stesso blu schiarito, resta di famiglia ma si vede.
const Color kIdleTearBlue = Color(0xFF7FB2FF);

/// Raggio della lacrima, in frazione dell'occhio. Raddoppiato: prima era una
/// puntina e il dispiacere non si leggeva.
const double kIdleTearRadiusFactor = 0.40;

/// Il riflesso pallido in fondo agli occhioni. Bianco sporco, mai puro.
const Color kIdleEyeSheen = kTextColor;

// ---------------------------------------------------------------------------
// Idle — le nuvole
// ---------------------------------------------------------------------------

/// Quante nuvole attraversano lo schermo durante l'idle.
const int kIdleCloudsCount = 3;

/// Quanto impiega una nuvola ad attraversare tutto lo schermo, in loop.
/// Lenta come il respiro della faccina: è atmosfera, non un evento.
const Duration kIdleCloudsCrossDuration = Duration(seconds: 14);

/// Larghezza della nuvola più grande; le altre sono via via più piccole
/// (profondità povera, ma basta a non farle sembrare un fila identica).
const double kIdleCloudsSize = 140;

/// Trasparenza delle nuvole: sono sfondo, dietro la faccina.
const double kIdleCloudsOpacity = 0.18;

/// Quanto stanno in alto: sopra la fascia della faccina, mai addosso a lei.
const double kIdleCloudsTop = 8;

// ---------------------------------------------------------------------------
// Backup giornaliero
// ---------------------------------------------------------------------------

/// Quanti file di backup tenere. Oltre, i più vecchi si cancellano.
const int kBackupRetentionDays = 7;

/// Chiave shared_preferences dell'ultimo giorno di cui esiste un backup,
/// in formato `YYYYMMDD`.
const String kPrefsLastBackupDay = 'last_backup_day';

/// Sottocartella dei backup nella storage esterna dell'app.
const String kBackupDirName = 'backups';

// ---------------------------------------------------------------------------
// Milestone 10.000 / 100.000 (v2)
// ---------------------------------------------------------------------------
// Il crescendo sopra a fuochi (100) e strike (1000): visual approvati nei
// mockup (DECISIONS → 03). Solo suoni riusati dal set esistente.

/// Pioggia di Mad Dog: bicchierini fitti a piena opacità, finale in oro.
const Duration kMadDogRainDuration = Duration(milliseconds: 7000);
const int kMadDogRainDropCount = 20;
const double kMadDogRainDropSizeMin = 100;
const double kMadDogRainDropSizeMax = 140;

/// Quanto impiega un bicchierino a cadere (poi rientra dall'alto, in loop).
const Duration kMadDogRainFallDuration = Duration(milliseconds: 1400);

/// Da quando (in frazione della durata) i bicchierini virano in oro.
const double kMadDogRainGoldStart = 0.78;

/// La campanella sul finale della pioggia (followUp del catalogo).
const Duration kMadDogRainFinaleDelay = Duration(milliseconds: 5500);

// ---------------------------------------------------------------------------
// Stencil delle decine (v6)
// ---------------------------------------------------------------------------
// A ogni decina che non sia un multiplo di 100 (10, 20 … 90, 110 …) il
// personaggio entra da in basso a destra scorrendo verso sinistra, col suo
// "Yeehaw!". Il 100 e i multipli più grandi hanno le loro milestone.

/// Quanto resta in scena lo stencil, entrata e uscita comprese.
///
/// Tre secondi, quanto lo "Yeehaw!": Frank se ne va quando ha finito di
/// gridare.
const Duration kCowboyStencilDuration = Duration(milliseconds: 3000);

/// Frazione della durata spesa a entrare e a uscire.
const double kCowboyStencilInFraction = 0.2;
const double kCowboyStencilOutFraction = 0.18;

/// Altezza dello stencil rispetto allo schermo.
const double kCowboyStencilHeightFraction = 0.58;

/// Distanza dal bordo destro a riposo. Zero: il disegno è tagliato dritto
/// sotto e a destra (lì c'era la cornice), quindi sta a filo del bordo e
/// appoggiato sulla bandierina, come se si affacciasse dall'angolo.
const double kCowboyStencilRightMargin = 0;

/// Apoteosi: mega-salve tricolori, scritta in oro, botto finale.
const Duration kApotheosisDuration = Duration(milliseconds: 9000);
const String kApotheosisText = 'APOTEOSI';

/// Più grande di tutto: ora il momento più epico è questo.
const double kApotheosisTextSize = 144;

/// Quando entra la scritta e quando parte il lampo finale, in frazione.
const double kApotheosisTextStart = 0.18;
const double kApotheosisBlastStart = 0.75;

/// Coriandoli per salva: più fitti dei fuochi, è l'evento più raro.
const int kApotheosisParticles = 28;

/// Quando suona l'esplosione finale (followUp del catalogo): allineata al
/// lampo, [kApotheosisBlastStart] della durata.
const Duration kApotheosisBlastDelay = Duration(milliseconds: 6750);

// ---------------------------------------------------------------------------
// Stagioni (v2)
// ---------------------------------------------------------------------------
// Temi scelti A MANO dal pannello (DECISIONS → 06): Nessuna / Halloween /
// Natale, niente automatismo per data. Cornice colorata ai bordi +
// decorazioni in background ai 4 angoli, dietro al numerone; per Natale
// anche la neve. Arancio e verde sono ACCENTI STAGIONALI fuori dalla
// palette base — scelta del committente, il resto della UI non li usa mai.

/// Chiave prefs del tema stagionale (il `dbValue` di `Season`).
const String kPrefsSeason = 'season';

/// Etichette del pannello.
const String kSettingsSeasonLabel = 'Stagione';
const String kSeasonNoneLabel = 'Nessuna';
const String kSeasonHalloweenLabel = 'Halloween';
const String kSeasonChristmasLabel = 'Natale';

/// Le cornici: arancio zucca e verde abete.
const Color kSeasonHalloweenFrame = Color(0xFFF07820);
const Color kSeasonChristmasFrame = Color(0xFF1E7A3C);

/// Spessore del bordo e alone verso l'interno della cornice.
const double kSeasonFrameWidth = 6;
const double kSeasonFrameGlowWidth = 40;
const double kSeasonFrameGlowAlpha = 0.24;
const double kSeasonFrameAlpha = 0.8;

/// Le decorazioni stanno ai 4 angoli, dietro al numerone, discrete.
const double kSeasonDecorOpacity = 0.55;

/// L'angolo del record, in alto a sinistra: dentro questo rettangolo le
/// decorazioni stagionali (neve compresa) non disegnano niente — sotto al
/// badge OGGI/RECORD il record non si leggeva. Segue la posizione del badge:
/// col font vero è largo ~350 px anche con numeri a cinque cifre, la zona
/// lo copre con margine. La cornice invece resta intera.
const Rect kSeasonRecordClearZone = Rect.fromLTRB(
  0,
  0,
  kBadgeLeft + 420,
  kBadgeTop + 74,
);

const double kSeasonCornerSize = 320;

/// La neve di Natale.
const int kSnowflakeCount = 22;
const double kSnowflakeSize = 7;
const double kSnowOpacity = 0.2;

/// Un giro completo del ciclo di animazione stagionale (neve che cade,
/// pipistrelli che aleggiano): lento, è atmosfera.
const Duration kSeasonCycleDuration = Duration(seconds: 20);

// ---------------------------------------------------------------------------
// Record del giorno
// ---------------------------------------------------------------------------
// Il "giorno" del pub va da mezzogiorno a mezzogiorno (la serata non si spezza
// a mezzanotte). La finestra corrente e il record storico vivono in prefs come
// cache; quando il log sqflite è disponibile, all'avvio fa fede lui.

/// Ora locale a cui si chiude la finestra giornaliera e se ne apre una nuova.
const int kDayRolloverHour = 12;

/// Chiave prefs della finestra corrente (`YYYYMMDD` del mezzogiorno di
/// apertura). Si scrive per ultima: è il lucchetto del rollover.
const String kPrefsDailyWindowKey = 'daily_window_key';

/// Chiave prefs del conteggio della finestra corrente (netto delle correzioni).
const String kPrefsDailyCount = 'daily_count';

/// Chiavi prefs del record storico come lo scrivevano le versioni fino alla
/// v5: stasera compresa, al picco. Si leggono solo per migrare al record
/// delle finestre chiuse ([kPrefsPriorBestCount]); non si scrivono più.
const String kPrefsBestDayCount = 'best_day_count';
const String kPrefsBestDayKey = 'best_day_key';

/// Chiavi prefs del record delle finestre già chiuse, senza quella in corso:
/// quanti mad dog e in che finestra. Il record a video è il migliore tra
/// questo e il netto di stasera, così le correzioni −1 lo riportano giù.
const String kPrefsPriorBestCount = 'prior_best_count';
const String kPrefsPriorBestKey = 'prior_best_key';

/// Chiavi prefs del record impostato a mano dal pannello: quanti mad dog e in
/// che finestra lo si è scritto. Vale per tutte le serate fino a quella
/// finestra, che il log non conosce o conosce male (le versioni vecchie, il
/// counter di prima): al ricalcolo dal log all'avvio contano solo le serate
/// da quella finestra in poi, e solo se lo superano.
const String kPrefsManualRecordCount = 'manual_record_count';
const String kPrefsManualRecordKey = 'manual_record_key';

/// Chiave prefs della finestra in cui si è già celebrato il record: la festa
/// parte una volta sola per finestra.
const String kPrefsRecordCelebratedWindow = 'record_celebrated_window';

// La festa del record (v5, "more celebrating" chiesto dal committente): una
// scena persistente di un minuto, fuori dalla coda come il tilt. Prima
// invade tutto lo schermo coi coriandoli, poi si ritira in una fascia in alto
// e lascia leggere il numerone mentre si continua a contare.

/// Quanto resta a video la scritta del record, in tutto.
const Duration kRecordBannerDuration = Duration(seconds: 60);

/// La prima fase: la scritta copre tutto lo schermo, numerone compreso.
const Duration kRecordBannerTakeoverDuration = Duration(seconds: 8);

/// Il passaggio dalla scritta a tutto schermo alla fascia in alto.
const Duration kRecordBannerRetreatDuration = Duration(milliseconds: 700);

/// L'entrata elastica della scritta, dentro la presa.
const Duration kRecordBannerEntranceDuration = Duration(milliseconds: 1200);

/// La comparsa del velo e la dissolvenza finale, quando il minuto è finito.
const Duration kRecordBannerFadeInDuration = Duration(milliseconds: 150);
const Duration kRecordBannerFadeOutDuration = Duration(milliseconds: 600);

/// Quanto dopo il giubilo parte il botto dei fuochi: due suoni in fila
/// fanno più festa di uno, e sono entrambi già nel set (nessun WAV nuovo).
const Duration kRecordBannerFireworksDelay = Duration(milliseconds: 600);

/// Per quanto sparano i coriandoli durante la presa dello schermo. Meno della
/// presa intera: le ultime salve hanno il tempo di ricadere prima della
/// ritirata, e il Tab A8 non macina particelle per un minuto.
const Duration kRecordBannerConfettiDuration = Duration(seconds: 5);

/// Le due righe della scritta, testo esatto del committente.
const String kRecordBannerTitle = 'RECORD';
const String kRecordBannerSubtitle = "Let's celebrate!";

/// Corpi di riferimento delle due righe. Il FittedBox li adatta allo spazio
/// disponibile (tutto schermo prima, fascia poi): contano le proporzioni.
const double kRecordBannerTitleSize = 300;
const double kRecordBannerSubtitleSize = 96;

/// Nella fascia le righe diventano una e il sottotitolo cresce, per non
/// sparire accanto a RECORD.
const double kRecordBannerInlineSubtitleSize = 150;

/// Velo scuro sopra al numerone durante la presa: il numero si intravede.
const double kRecordBannerVeilAlpha = 0.72;

/// Durante la presa la scritta lascia questi margini, in frazione dello
/// schermo, ai lati e sopra/sotto.
const double kRecordBannerTakeoverInsetX = 0.06;
const double kRecordBannerTakeoverInsetY = 0.08;

/// La fascia parte sotto al badge del giornaliero (che deve restare
/// leggibile) e finisce poco sopra il numerone, che comincia a
/// `(1 - kBigNumberHeightFraction) / 2` dell'altezza.
const double kRecordBannerBandGap = 10;
const double kRecordBannerBandBottomFraction = 0.27;

/// Margine laterale della fascia, in pixel.
const double kRecordBannerBandSideInset = 40;

/// Nella fascia le due righe diventano una: lo spazio tra le parole, in
/// pixel ai corpi di riferimento (il FittedBox poi scala tutto insieme).
const double kRecordBannerInlineGap = 60;

/// Il fondo scuro della fascia e i suoi filetti d'oro sopra e sotto.
const double kRecordBannerBandAlpha = 0.7;
const double kRecordBannerBandRuleWidth = 2;

/// La pulsazione della scritta durante la presa: ampiezza e battiti al
/// secondo. Nella fascia la scritta sta ferma (un minuto di animazione
/// continua costerebbe frame al tablet per niente).
const double kRecordBannerPulseAmplitude = 0.04;
const double kRecordBannerPulseHz = 1.5;

/// Con la combo in corso la fascia si fa da parte: moltiplicatore e testi
/// stanno nella stessa zona alta e sono il feedback vivo del momento.
const double kRecordBannerComboDimOpacity = 0.3;
const Duration kRecordBannerComboDimDuration = Duration(milliseconds: 300);

// ---------------------------------------------------------------------------
// Tilt
// ---------------------------------------------------------------------------
// Troppi mad dog troppo in fretta: il tabellone "va in tilt" per invitare alla
// calma. È SOLO scenografia (regola d'oro 2): i tap passano sotto la scena e
// contano sempre. Soglia, durata e messaggio sono regolabili dal pannello;
// la finestra di osservazione è fissa.

/// La finestra mobile di osservazione. Fissa per scelta di prodotto.
const Duration kTiltWindow = Duration(hours: 2);

/// Oltre quanti incrementi nella finestra scatta il tilt (default e limiti
/// del pannello).
const int kTiltThresholdDefault = 100;
const int kTiltThresholdMin = 10;
const int kTiltThresholdMax = 1000;
const String kPrefsTiltThreshold = 'tilt_threshold';

/// Quanto resta in scena il tilt (default e limiti del pannello).
const int kTiltDurationSecondsDefault = 60;
const int kTiltDurationSecondsMin = 10;
const int kTiltDurationSecondsMax = 600;
const String kPrefsTiltDurationSeconds = 'tilt_duration_seconds';

/// Il messaggio sotto alla scritta TILT, personalizzabile dal pannello.
/// Campo vuoto ⇒ si mostra il default.
const String kPrefsTiltMessage = 'tilt_message';
const String kTiltMessageDefault = 'CALMA RAGAZZI, IL MAD DOG VA RISPETTATO';

// Scena TILT (misure decise nei mockup, design/mockups/DECISIONS.md → 07).
const String kTiltTitle = 'TILT';
const double kTiltTitleSize = 600;
const double kTiltTitleTracking = 40;
const double kTiltMessageSize = 60;
const double kTiltMessageTracking = 5;
const double kTiltBarWidth = 900;
const double kTiltBarHeight = 16;

/// Velo scuro e sfocatura dietro la scena: "bloccato", ma chiaramente finto.
const double kTiltVeilAlpha = 0.72;
const double kTiltBlurSigma = 6;

/// La vibrazione leggera dell'insegna TILT.
const Duration kTiltShakePeriod = Duration(milliseconds: 240);
const double kTiltShakeOffset = 2;

// Etichette del pannello per le nuove voci.
const String kSettingsTiltThresholdLabel = 'Soglia tilt (mad dog in 2 ore)';
const String kSettingsTiltDurationLabel = 'Durata tilt (secondi)';
const String kSettingsTiltMessageLabel = 'Messaggio del tilt';

// ---------------------------------------------------------------------------
// Splash
// ---------------------------------------------------------------------------

/// Quanto resta pieno il logo prima di iniziare a svanire.
///
/// Il contatore sotto è già vivo e già tappabile: questo tempo non ritarda
/// nulla, decide solo quanto si vede il brand (FUNCTIONAL_SPEC → Avvio).
const Duration kSplashHold = Duration(milliseconds: 900);

/// Durata della dissolvenza del logo.
const Duration kSplashFade = Duration(milliseconds: 500);

/// Testi del logo House of Mad Dogs, come sul sottobicchiere ufficiale.
const String kBrandPub = 'THE DUTCH PUB · GAETA';
const String kBrandNameLine1 = 'HOUSE OF';
const String kBrandNameLine2 = 'MAD DOGS';
const String kBrandTagline = 'MAY CAUSE UNFORGETTABLE NIGHTS';

// ---------------------------------------------------------------------------
// Andamento (v5): i grafici nel pannello impostazioni
// ---------------------------------------------------------------------------
// Il committente ha chiesto una videata coi grafici dell'andamento. I numeri
// vengono dal log dei tap (netto ora per ora), aggregati in Dart puro in
// state/tap_stats.dart; la serata è la finestra mezzogiorno→mezzogiorno del
// record del giorno.

/// Quante serate nel grafico delle serate.
const int kStatsNightsCount = 30;

/// Quanti mesi nel grafico dei mesi; è anche quanto indietro si legge il log.
const int kStatsMonthsCount = 12;

// Testi della videata. Stanno qui come tutto il resto della UI (regola
// d'oro 4).
const String kSettingsStatsButton = 'Andamento';

// Import dello storico da CSV (solo dove il log lo permette: la versione
// web). Formato in docs/IMPORT_STORICO.md.
const String kSettingsImportButton = 'Importa storico (CSV)';
const String kSettingsImportSummary =
    'Nel file: {taps} mad dog in {nights} serate, dal {first} al {last}.';
const String kSettingsImportSkipped =
    'Serate già presenti nello storico, saltate: {n}.';
const String kSettingsImportFuture =
    'Righe di stasera o nel futuro, saltate: {n}.';
const String kSettingsImportBad =
    'Righe non lette: {n} (la prima: riga {line}).';
const String kSettingsImportTotalUnchanged =
    'Il totale sul contatore non cambia: questi mad dog ci sono già dentro.';
const String kSettingsImportConfirm = 'Importa';
const String kSettingsImportCancel = 'Annulla';
const String kSettingsImportNothing = 'Nel file non c\'è niente da importare.';
const String kSettingsImportDone = 'Importati {taps} mad dog. Ricarico…';
const String kSettingsImportFailed =
    'Import non riuscito: lo storico è rimasto com\'era.';

/// L'adjust che compensa i tap importati sta un minuto prima del primo.
const Duration kCsvImportAdjustLead = Duration(minutes: 1);
const String kStatsTitle = 'Andamento dei mad dog';
const String kStatsBack = 'Indietro';
const String kStatsTabNights = 'Serate';
const String kStatsTabTonight = 'Stasera';
const String kStatsTabWeekdays = 'Giorni';
const String kStatsTabMonths = 'Mesi';
const String kStatsDemoBadge = 'DEMO — dati di esempio';

const String kStatsLoading = 'Sto contando…';
const String kStatsError = 'Non riesco a leggere lo storico dei tap.';
const String kStatsUnavailable =
    'Lo storico dei tap non è disponibile su questo dispositivo: '
    'il contatore funziona, i grafici no.';
const String kStatsEmpty =
    'Ancora nessun mad dog da mettere in grafico: torna dopo qualche serata.';
const String kStatsNoNight = 'Nessun mad dog in questa serata.';

// Didascalie sopra ai grafici. {n} è un numero, {d} una data o un'ora.
const String kStatsCaptionNights = 'Ultime $kStatsNightsCount serate';
const String kStatsCaptionTonight = 'Stasera, ora per ora';
const String kStatsCaptionLastNight = 'Serata di {d}, ora per ora';
const String kStatsCaptionWeekdays =
    'Media per serata, per giorno della settimana';
const String kStatsCaptionMonths = 'Ultimi $kStatsMonthsCount mesi';

// Le note in oro sotto alle didascalie: la barra evidenziata.
const String kStatsNoteRecord = 'In oro: la serata record';
const String kStatsNoteBestNight = 'La serata migliore: {d}';
const String kStatsNotePeakHour = 'Ora di punta: {d}';
const String kStatsNoteBestWeekday = 'Il giorno migliore: {d}';
const String kStatsNoteBestMonth = 'Il mese migliore: {d}';

/// Nomi brevi per le etichette dei grafici, da lunedì a domenica e da
/// gennaio a dicembre. Niente pacchetto intl per due elenchi fissi.
const List<String> kStatsWeekdayShort = <String>[
  'Lun',
  'Mar',
  'Mer',
  'Gio',
  'Ven',
  'Sab',
  'Dom',
];
const List<String> kStatsWeekdayLong = <String>[
  'lunedì',
  'martedì',
  'mercoledì',
  'giovedì',
  'venerdì',
  'sabato',
  'domenica',
];
const List<String> kStatsMonthShort = <String>[
  'Gen',
  'Feb',
  'Mar',
  'Apr',
  'Mag',
  'Giu',
  'Lug',
  'Ago',
  'Set',
  'Ott',
  'Nov',
  'Dic',
];

/// La videata occupa tutto lo schermo del tablet: il grafico ha bisogno di
/// larghezza, non è una colonna di impostazioni da 560.
const double kStatsPadding = 32;
const double kStatsTitleSize = 26;
const double kStatsCaptionSize = 20;
const double kStatsNoteSize = 16;

// Il grafico a barre.
const double kChartLabelSize = 14;
const double kChartValueSize = 18;

/// Spazio riservato sotto alle barre per le etichette e sopra per i valori.
const double kChartLabelBand = 28;
const double kChartValueBand = 26;

/// Lo spazio tra una barra e l'altra, in frazione dello slot.
const double kChartBarGapFraction = 0.25;

/// Raggio degli angoli in cima alle barre.
const double kChartBarRadius = 4;

/// Quante righe di griglia orizzontali.
const int kChartGridLines = 4;

/// I passi "tondi" per la cima della griglia, da moltiplicare per 10ⁿ
/// (vedi `niceCeiling`). L'ultimo deve essere 10.
const List<double> kChartCeilingSteps = <double>[
  1,
  1.5,
  2,
  2.5,
  3,
  4,
  5,
  6,
  8,
  10,
];

/// Con troppe barre le etichette si accavallano: se ne scrive una ogni N.
/// Il numero sopra la barra compare solo se c'è posto.
const double kChartMinLabelSpacing = 44;
const double kChartMinValueSpacing = 30;

// ---------------------------------------------------------------------------
// Andamento — dati di esempio della demo web
// ---------------------------------------------------------------------------
// Nella demo su GitHub Pages il log dei tap non c'è (niente sqflite nel
// browser): per far vedere i grafici al committente si generano dati finti,
// deterministici, sempre etichettati DEMO a video. Sul tablet non si usano mai.

/// Seme del generatore: stessi dati a ogni apertura.
const int kStatsDemoSeed = 6767;

/// Mad dog medi per serata, da lunedì a domenica. Lunedì il pub è chiuso.
const List<int> kStatsDemoWeekdayBase = <int>[0, 45, 55, 85, 170, 200, 70];

/// Quanto può scostarsi una serata dalla sua media: ±30%.
const double kStatsDemoJitter = 0.3;

/// Come si distribuisce una serata nelle ore, dalle 18 alle 3: il picco è
/// tra le 23 e l'una.
const int kStatsDemoFirstHour = 18;
const List<int> kStatsDemoHourWeights = <int>[1, 2, 3, 5, 8, 12, 14, 10, 6, 3];

// ---------------------------------------------------------------------------
// Storico stimato delle serate (versione web)
// ---------------------------------------------------------------------------
// Il tablet del locale ha contato per settimane nel browser senza log. Le
// serate passate si ricostruiscono una volta sola (lib/data/history_seed.dart):
// quelle ricordate coi loro numeri, il resto del totale spalmato secondo il
// giorno della settimana. Sono stime, ma la somma torna col totale.

/// L'id della stima già caricata, salvato nelle prefs.
const String kPrefsHistoryEstimateId = 'history_estimate_id';

/// Peso tipico di ogni giorno, da lunedì a domenica (0 = pub chiuso).
const List<int> kHistoryEstimateWeekdayWeights = <int>[
  0,
  45,
  55,
  85,
  170,
  200,
  70,
];

/// Come si distribuisce una serata stimata: dalle 18, un'ora per peso.
const int kHistoryEstimateFirstHour = 18;
const List<int> kHistoryEstimateHourWeights = <int>[
  1,
  2,
  3,
  5,
  8,
  12,
  14,
  10,
  6,
  3,
];

/// La stima da caricare. Vuoto finché il committente non dà i numeri: allora
/// al primo avvio si fa solo il subentro dalla cache (record e stasera).
/// Per una stima nuova si cambia l'id: ogni id si applica una volta.
const String kHistoryEstimateId = '';

/// La prima serata contata nel browser (`YYYYMMDD`) e il totale impostato a
/// mano quel giorno.
const String kHistoryEstimateStartKey = '';
const int kHistoryEstimateStartValue = 0;

/// Le serate ricordate: chiave di finestra (`YYYYMMDD`, il giorno in cui la
/// serata è cominciata) → mad dog.
const Map<String, int> kHistoryEstimateKnownNights = <String, int>{};
