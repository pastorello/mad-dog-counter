/// Il motore effetti: coda, stati persistenti e kill switch.
///
/// Regole di riferimento in ANIMATIONS_SPEC.md:
/// - regola 0: gli effetti scattano SOLO su incremento;
/// - regola 1: eventi indipendenti sullo stesso tap si accodano per durata
///   crescente, i corti prima, l'epico a chiudere;
/// - regola 2: il feedback base del tap non entra in coda, è istantaneo;
/// - regola 3: gli stati persistenti non entrano in coda (combo, tilt, la
///   festa del record);
/// - regola 4: i tap continuano a contare durante un effetto;
/// - regola 6: [killAll] ha priorità assoluta.
library;

// Parametri nominati assegnati a campi privati: come in backup_service.dart,
// Dart non ammette un parametro nominato che inizi con l'underscore.
// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import '../audio/sound_manager.dart';
import '../config.dart';
import '../data/counter_repository.dart';
import '../ui/effects/effect_catalog.dart';
import 'combo_machine.dart';
import 'combo_provider.dart';
import 'daily_stats_provider.dart';
import 'effect_triggers.dart';
import 'idle_provider.dart';
import 'sliding_window.dart';

/// Come programmare un'azione differita. Iniettabile: i test passano un
/// finto scheduler e fanno scorrere il tempo a mano, senza attese vere.
typedef EffectScheduler = Timer Function(
  Duration delay,
  void Function() action,
);

Timer _realScheduler(Duration delay, void Function() action) =>
    Timer(delay, action);

/// Lo stato del layer effetti.
class EffectsState {
  const EffectsState({
    this.current,
    this.queue = const <EffectKind>[],
    this.boobsActive = false,
    this.panicking = false,
    this.killCount = 0,
    this.combo = ComboState.idle,
    this.idleFaceVisible = false,
    this.idleWaking = false,
    this.tiltActive = false,
    this.recordBannerActive = false,
  });

  /// L'effetto in scena adesso, se c'è.
  final EffectKind? current;

  /// Gli effetti in attesa, già ordinati per durata crescente.
  final List<EffectKind> queue;

  /// Stato persistente: il totale contiene una coppia di 8 adiacenti.
  /// Non è in coda, è una proprietà del display (regola 3).
  final bool boobsActive;

  /// L'esplosione del pulsante panico è in corso.
  final bool panicking;

  /// Quante volte è stato premuto il kill switch.
  final int killCount;

  /// Lo stato della combo. Non è in coda: è una proprietà del display, come
  /// gli 8 adiacenti (regola 3).
  final ComboState combo;

  /// La faccina annoiata è in scena: non arrivano tap da un po'.
  final bool idleFaceVisible;

  /// La faccina sta esplodendo di gioia perché è arrivato un tap.
  final bool idleWaking;

  /// Il tabellone è in tilt: troppi mad dog troppo in fretta. È SOLO
  /// scenografia (regola 3: stato persistente, non in coda): i tap passano
  /// sotto la scena e contano sempre.
  final bool tiltActive;

  /// La festa del record del giorno è in scena: "RECORD Let's celebrate!"
  /// per un minuto (v5). Stato persistente come il tilt (regola 3): non
  /// passa dalla coda, così fuochi o strike accodati sullo stesso tap non la
  /// fanno aspettare, e i tap continuano a contare sotto la scena.
  final bool recordBannerActive;

  /// Il motore è a riposo. Diverso da [idleFaceVisible]: qui si parla di
  /// effetti in corso, lì di clienti che non ordinano.
  bool get isIdle =>
      current == null && queue.isEmpty && !panicking && !combo.isActive;

  EffectsState copyWith({
    EffectKind? current,
    bool clearCurrent = false,
    List<EffectKind>? queue,
    bool? boobsActive,
    bool? panicking,
    int? killCount,
    ComboState? combo,
    bool? idleFaceVisible,
    bool? idleWaking,
    bool? tiltActive,
    bool? recordBannerActive,
  }) {
    return EffectsState(
      current: clearCurrent ? null : (current ?? this.current),
      queue: queue ?? this.queue,
      boobsActive: boobsActive ?? this.boobsActive,
      panicking: panicking ?? this.panicking,
      killCount: killCount ?? this.killCount,
      combo: combo ?? this.combo,
      idleFaceVisible: idleFaceVisible ?? this.idleFaceVisible,
      idleWaking: idleWaking ?? this.idleWaking,
      tiltActive: tiltActive ?? this.tiltActive,
      recordBannerActive: recordBannerActive ?? this.recordBannerActive,
    );
  }
}

/// Il motore.
class EffectsEngine {
  EffectsEngine(
    this._sounds, {
    EffectScheduler scheduler = _realScheduler,
    Duration idleDelay = const Duration(minutes: kIdleMinutesDefault),
    DateTime Function() clock = DateTime.now,
    DailyStatsController? dailyStats,
    this.tiltThreshold = kTiltThresholdDefault,
    this.tiltDuration = const Duration(seconds: kTiltDurationSecondsDefault),
    this.ciommoInterval = kCiommoIntervalDefault,
  }) : _schedule = scheduler,
       _clock = clock,
       _dailyStats = dailyStats {
    _combo = ComboController(
      // La finestra è scaduta: il moltiplicatore sparisce e gli effetti
      // sfumano (ANIMATIONS_SPEC → Fine combo).
      () => _emit(_state.copyWith(combo: ComboState.idle)),
      scheduler: _schedule,
    );
    _idle = IdleController(
      // Nessun suono: l'idle deve restare muto per non disturbare il pub nei
      // momenti calmi (ANIMATIONS_SPEC → Idle).
      () => _emit(_state.copyWith(idleFaceVisible: true)),
      scheduler: _schedule,
      delay: idleDelay,
    );
  }

  late final ComboController _combo;
  late final IdleController _idle;

  final SoundManager _sounds;
  final EffectScheduler _schedule;
  final DateTime Function() _clock;
  final DailyStatsController? _dailyStats;

  /// La finestra mobile del tilt. Si riempie coi soli incrementi.
  final SlidingWindowCounter _tiltWindow = SlidingWindowCounter(kTiltWindow);

  /// Soglia e durata del tilt, dal pannello impostazioni. Mutabili per lo
  /// stesso motivo di [idleDelay]: cambiarle non deve ricostruire il motore.
  int tiltThreshold;
  Duration tiltDuration;

  /// Ogni quanti tap di combo piomba il timbro di Ciommo (dal pannello).
  /// Al motore serve solo per il ta-daa: lo slam è un fatto della UI.
  int ciommoInterval;

  final StreamController<EffectsState> _states =
      StreamController<EffectsState>.broadcast();

  EffectsState _state = const EffectsState();

  Timer? _currentTimer;
  Timer? _followUpTimer;
  Timer? _panicTimer;
  Timer? _idleWakeTimer;
  Timer? _tiltTimer;
  Timer? _recordBannerTimer;
  Timer? _recordBannerSfxTimer;

  EffectsState get state => _state;

  Stream<EffectsState> watch() {
    late final StreamController<EffectsState> out;
    StreamSubscription<EffectsState>? subscription;
    out = StreamController<EffectsState>(
      onListen: () {
        out.add(_state);
        subscription = _states.stream.listen(out.add);
      },
      onCancel: () async {
        await subscription?.cancel();
      },
    );
    return out.stream;
  }

  void _emit(EffectsState next) {
    _state = next;
    if (!_states.isClosed) _states.add(next);
  }

  /// Reagisce a una variazione del contatore.
  void onChange(CounterChange change) {
    // Le scritture manuali dal pannello non festeggiano: sono correzioni,
    // non cicchetti.
    if (!change.isTap) return;

    // Qualsiasi tap è attività, anche un −1: se il barista sta correggendo un
    // errore, il pub non è addormentato.
    if (_idle.poke()) _wakeFromIdle();

    // Il record del giorno avanza per primo: l'esito dice se con QUESTO tap
    // è partita la festa. Fire-and-forget come tutto il resto del layer.
    final DailyTapOutcome? daily = _dailyStats?.onTapDelta(change.delta);

    if (change.isIncrement) {
      _onIncrement(
        change.total,
        recordSurpassed: daily?.recordSurpassed ?? false,
      );
    } else {
      // Una correzione che toglie il record a stasera spegne la festa: era
      // partita per un errore di conteggio. Spegnere non è un effetto, quindi
      // la regola 0 (effetti solo su incremento) resta intatta.
      if (daily?.recordWithdrawn ?? false) _stopRecordBanner();
      _onDecrement(change.total);
    }
  }

  void _onIncrement(int total, {bool recordSurpassed = false}) {
    // La combo avanza per prima: il pop va suonato col pitch di QUESTO tap,
    // non di quello precedente.
    final ComboOutcome combo = _combo.onIncrement();

    // Regola 2: il feedback base è istantaneo e non entra in coda.
    _sounds.play(kSfxTapPop, rate: combo.state.pitch);
    // Il ta-daa suona alle soglie dei testi E a ogni timbro di Ciommo
    // (DECISIONS → 02: slam col ta-daa riusato). Quando coincidono — 5 e 20
    // col default — suona UNA volta, non due.
    final bool ciommoBeat = isCiommoMultiple(combo.state.count, ciommoInterval);
    if (combo.crossedThreshold || ciommoBeat) {
      _sounds.play(kSfxComboMilestone);
    }
    _emit(_state.copyWith(combo: combo.state));

    // Regola 3: lo stato persistente si ricalcola, fuori dalla coda.
    final bool boobs = hasAdjacentEights(total);
    if (boobs != _state.boobsActive) {
      if (boobs) _sounds.play(kSfxBoing);
      _emit(_state.copyWith(boobsActive: boobs));
    }

    // Il tilt è un altro stato persistente: si osserva il ritmo e, oltre
    // soglia, parte la scena. I tap continuano a contare comunque.
    final DateTime now = _clock();
    _tiltWindow.add(now);
    if (!_state.tiltActive && _tiltWindow.countAt(now) > tiltThreshold) {
      _enterTilt();
    }

    // La festa del record: altro stato persistente, acceso subito e fuori
    // dalla coda. Che parta una volta sola per serata lo garantisce già il
    // controller del giornaliero (celebratedThisWindow).
    if (recordSurpassed) _startRecordBanner();

    // Regola 1: gli effetti dell'evento entrano in coda già ordinati.
    final List<EffectKind> triggered = triggersFor(total);
    if (triggered.isEmpty) return;

    _emit(_state.copyWith(queue: <EffectKind>[..._state.queue, ...triggered]));
    _advanceIfIdle();
  }

  void _onDecrement(int total) {
    _sounds.play(kSfxTapDown);

    // Il −1 interrompe subito la combo, senza effetti celebrativi.
    _combo.reset();
    _emit(_state.copyWith(combo: ComboState.idle));

    // Regola 0: un decremento può ROMPERE lo stato persistente, mai crearlo.
    // Non si ricalcola da zero: scendendo si può inciampare in una coppia di 8
    // che prima non c'era (890 → 889), e attivarla sarebbe una celebrazione
    // in discesa.
    if (_state.boobsActive && !hasAdjacentEights(total)) {
      _emit(_state.copyWith(boobsActive: false));
    }
    // Nessun effetto accodato, per definizione.
  }

  /// La faccina esplode di gioia e sparisce.
  void _wakeFromIdle() {
    _sounds.play(kSfxWakeJubilation);
    _emit(_state.copyWith(idleFaceVisible: false, idleWaking: true));
    _idleWakeTimer = _schedule(kIdleWakeDuration, () {
      _idleWakeTimer = null;
      _emit(_state.copyWith(idleWaking: false));
    });
  }

  /// Minuti di attesa prima della faccina, dal pannello impostazioni.
  set idleDelay(Duration value) => _idle.delay = value;

  /// Precarica la finestra del tilt con gli incrementi letti dal log
  /// all'avvio: un riavvio non azzera il ritmo osservato.
  void seedTilt(List<DateTime> events) => _tiltWindow.seed(events);

  /// Entra in tilt per [tiltDuration]. All'uscita la finestra si svuota:
  /// senza, il tap successivo lo riaccenderebbe subito.
  void _enterTilt() {
    _sounds.play(kSfxWobble67);
    _emit(_state.copyWith(tiltActive: true));
    _tiltTimer = _schedule(tiltDuration, () {
      _tiltTimer = null;
      _tiltWindow.clear();
      _emit(_state.copyWith(tiltActive: false));
    });
  }

  /// Accende la festa del record per [kRecordBannerDuration]: giubilo
  /// subito, botto dei fuochi un attimo dopo (solo suoni già nel set).
  void _startRecordBanner() {
    _recordBannerTimer?.cancel();
    _recordBannerSfxTimer?.cancel();
    _sounds.play(kSfxWakeJubilation);
    _recordBannerSfxTimer = _schedule(kRecordBannerFireworksDelay, () {
      _recordBannerSfxTimer = null;
      _sounds.play(kSfxFireworks);
    });
    _emit(_state.copyWith(recordBannerActive: true));
    _recordBannerTimer = _schedule(kRecordBannerDuration, () {
      _recordBannerTimer = null;
      _emit(_state.copyWith(recordBannerActive: false));
    });
  }

  /// Spegne la festa del record, se è in scena (e il botto, se deve ancora
  /// arrivare).
  void _stopRecordBanner() {
    _recordBannerTimer?.cancel();
    _recordBannerSfxTimer?.cancel();
    _recordBannerTimer = null;
    _recordBannerSfxTimer = null;
    if (_state.recordBannerActive) {
      _emit(_state.copyWith(recordBannerActive: false));
    }
  }

  /// Se non c'è niente in scena, tira su il prossimo dalla coda.
  void _advanceIfIdle() {
    if (_state.current != null || _state.panicking) return;
    _advance();
  }

  void _advance() {
    if (_state.queue.isEmpty) {
      _emit(_state.copyWith(clearCurrent: true));
      return;
    }

    final EffectKind next = _state.queue.first;
    final List<EffectKind> rest = _state.queue.sublist(1);
    _emit(_state.copyWith(current: next, queue: rest));

    final EffectSpec spec = effectCatalog[next]!;
    _sounds.play(spec.sound);

    // Effetti in due tempi: lo strike suona il rotolamento e poi l'impatto.
    final String? followUp = spec.followUpSound;
    final Duration? followUpDelay = spec.followUpDelay;
    if (followUp != null && followUpDelay != null) {
      _followUpTimer = _schedule(followUpDelay, () => _sounds.play(followUp));
    }

    _currentTimer = _schedule(spec.duration, () {
      _currentTimer = null;
      _advance();
    });
  }

  /// Kill switch. Priorità assoluta, chiamabile in qualsiasi istante
  /// (ANIMATIONS_SPEC → regola 6, FUNCTIONAL_SPEC → pulsante panico).
  ///
  /// Con [silent] non parte l'esplosione: è la variante usata quando si apre
  /// il pannello impostazioni.
  void killAll({bool silent = false}) {
    _cancelTimers();
    _combo.reset();
    _idle.reset();
    // Il panico (e l'apertura impostazioni) è anche l'uscita manuale dal
    // tilt e dalla festa del record: finestra svuotata e scene giù. Lo stato
    // ricostruito sotto parte con tiltActive e recordBannerActive false —
    // ogni campo nuovo va gestito qui esplicitamente. I dati del record del
    // giorno invece NON si toccano: sono conteggio, non effetti (e la festa
    // spenta non si riaccende: la serata l'ha già avuta).
    _tiltWindow.clear();
    _sounds.stopAll();

    _emit(
      EffectsState(
        queue: const <EffectKind>[],
        boobsActive: false,
        panicking: !silent,
        killCount: _state.killCount + 1,
        combo: ComboState.idle,
        tiltActive: false,
        recordBannerActive: false,
      ),
    );

    if (silent) return;

    // Dalla v5 il panico abbaia: e' anche il richiamo per i mad dog. Il
    // lampo a schermo resta; il botto e' rimasto solo all'apoteosi.
    _sounds.play(kSfxDogBark);
    _panicTimer = _schedule(kPanicBlastDuration, () {
      _panicTimer = null;
      _emit(_state.copyWith(panicking: false));
      // La coda era stata svuotata, ma il pub non si ferma per un secondo:
      // i tap arrivati DURANTE l'esplosione hanno gia' accodato i loro
      // effetti, e vanno ripresi. Senza questo restano fermi in coda finche'
      // non arriva un altro trigger.
      _advanceIfIdle();
    });
  }

  void _cancelTimers() {
    _currentTimer?.cancel();
    _followUpTimer?.cancel();
    _panicTimer?.cancel();
    _idleWakeTimer?.cancel();
    _tiltTimer?.cancel();
    _recordBannerTimer?.cancel();
    _recordBannerSfxTimer?.cancel();
    _currentTimer = null;
    _followUpTimer = null;
    _panicTimer = null;
    _idleWakeTimer = null;
    _tiltTimer = null;
    _recordBannerTimer = null;
    _recordBannerSfxTimer = null;
  }

  Future<void> dispose() async {
    _cancelTimers();
    _combo.dispose();
    _idle.dispose();
    await _states.close();
  }
}
