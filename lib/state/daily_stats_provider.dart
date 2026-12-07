/// Il controller del record del giorno: la logica pura più il tempo e la
/// persistenza.
///
/// Come [ComboController] e [IdleController], non si iscrive da solo agli
/// eventi del contatore: lo pilota [EffectsEngine], unico punto in cui
/// arrivano le variazioni (due iscritti indipendenti agli stessi eventi
/// vorrebbe dire due ordini di esecuzione possibili sullo stesso tap).
///
/// Tutto qui dentro è fire-and-forget rispetto al conteggio (regola d'oro 2):
/// prefs e log possono fallire, il tap è già contato.
library;

// Parametri nominati assegnati a campi privati: come in backup_service.dart,
// Dart non ammette un parametro nominato che inizi con l'underscore.
// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config.dart';
import '../data/settings_repository.dart';
import '../data/tap_log.dart';
import 'daily_stats.dart';
import 'daily_window.dart';
import 'tap_stats.dart';

/// Cosa è successo al record dopo un tap, per chi deve reagire (il motore
/// effetti accoda la celebrazione).
class DailyTapOutcome {
  const DailyTapOutcome({
    required this.stats,
    required this.recordSurpassed,
    this.recordWithdrawn = false,
  });

  final DailyStats stats;

  /// Con questo tap il record è stato superato per la prima volta nella
  /// finestra: parte la festa RECORD — Let's celebrate!.
  final bool recordSurpassed;

  /// Con questa correzione −1 la finestra in corso ha perso il record: era
  /// un errore di conteggio, la festa se è in scena va spenta.
  final bool recordWithdrawn;
}

class DailyStatsController {
  DailyStatsController({
    required SettingsRepository settings,
    required TapLog log,
    DateTime Function() clock = DateTime.now,
    Timer Function(Duration, void Function()) scheduler = _realScheduler,
  }) : _settings = settings,
       _log = log,
       _clock = clock,
       _schedule = scheduler,
       _state = DailyStats(windowKey: dailyWindowKey(clock()));

  static Timer _realScheduler(Duration delay, void Function() action) =>
      Timer(delay, action);

  final SettingsRepository _settings;
  final TapLog _log;
  final DateTime Function() _clock;
  final Timer Function(Duration, void Function()) _schedule;

  final StreamController<DailyStats> _states =
      StreamController<DailyStats>.broadcast();

  final Completer<List<DateTime>> _tiltSeed = Completer<List<DateTime>>();

  DailyStats _state;
  Timer? _noonTimer;
  bool _rolling = false;

  DailyStats get state => _state;

  /// Gli incrementi delle ultime [kTiltWindow] ore letti dal log all'avvio:
  /// il motore effetti li usa per non far ripartire da zero la finestra del
  /// tilt dopo un riavvio. Completa sempre (vuoto se il log non c'è).
  Future<List<DateTime>> get tiltSeed => _tiltSeed.future;

  /// Carica lo stato e arma il timer di mezzogiorno.
  ///
  /// Parte dalla cache prefs (sincrona: il badge è a video dal primo frame),
  /// poi — se il log sqflite è vero — **il log vince**: il conteggio della
  /// finestra si ricalcola con una SUM sull'intervallo. Prefs e log sono
  /// entrambi fire-and-forget, ma il log è append-only: più affidabile della
  /// cache quando divergono. Con [NoopTapLog] resta la cache. Dal log si
  /// ricalcola anche il record delle finestre chiuse, serata per serata.
  ///
  /// Se la finestra salvata non è quella di adesso (primo avvio, o riavvio
  /// dopo mezzogiorno), la finestra nuova si registra subito: dopo, nessun
  /// altro lo farebbe, perché [onTapDelta] scrive la chiave solo quando cambia
  /// rispetto allo stato, che da qui in poi è già quella giusta.
  Future<void> init() async {
    final DateTime now = _clock();
    final String key = dailyWindowKey(now);
    final String? savedKey = _settings.dailyWindowKey;
    final bool sameWindow = savedKey == key;
    final bool migrating = _settings.priorBestCount == null;
    final DailyStats saved = _savedStats(savedKey ?? key);
    // Una finestra salvata che non è quella di adesso si chiude: il suo netto
    // entra nel record delle finestre chiuse.
    _state = sameWindow ? rearmIfNotRecord(saved) : saved.openNext(key);
    // Stasera la festa è partita? Lo dicono le prefs, anche se col record
    // delle prefs non tornerebbe: il ricalcolo dal log può ridarle ragione.
    final bool celebratedTonight = sameWindow && saved.celebratedThisWindow;
    if (celebratedTonight && !_state.celebratedThisWindow) {
      unawaited(_settings.clearRecordCelebratedWindow());
    }
    if (!sameWindow || migrating) {
      // Anche lo 0 si scrive: un conteggio di un'altra finestra non deve mai
      // restare accoppiato alla chiave nuova.
      _persistCounts();
      _persistWindow();
    }
    _emit();
    _armNoonTimer();

    if (_log is NoopTapLog) {
      _completeSeed(const <DateTime>[]);
      return;
    }

    try {
      final DateTime start = windowStartFor(now);
      // Il record delle finestre chiuse si ricalcola anche lui dal log, serata
      // per serata al netto: ripara i record rimasti al picco con le versioni
      // che non li facevano scendere dopo una correzione.
      final Map<String, int> nights = nightlyNet(
        await _log.hourlyTapNet(DateTime.fromMillisecondsSinceEpoch(0), start),
      );
      final ({int count, String? key}) prior = priorBestFromNights(
        nights,
        manualCount: _settings.manualRecordCount,
        manualKey: _settings.manualRecordKey,
      );
      // La somma di stasera per ultima, a ridosso dell'assegnazione: i tap
      // arrivati durante la query della storia ci sono già dentro.
      final int fromLog = await _log.sumOfTapDeltasBetween(
        start,
        // Non "now": tra la lettura dell'orologio e la query possono essere
        // arrivati tap. Un orizzonte largo prende anche quelli.
        now.add(const Duration(days: 1)),
      );
      // Il mondo può essere cambiato durante l'await: si aggiorna solo se la
      // finestra è ancora quella.
      if (_state.windowKey == key) {
        final DailyStats next = rearmIfNotRecord(
          DailyStats(
            windowKey: key,
            todayCount: fromLog,
            priorBestCount: prior.count,
            priorBestDayKey: prior.key,
            celebratedThisWindow:
                celebratedTonight || _state.celebratedThisWindow,
          ),
        );
        if (next != _state) {
          if (next.celebratedThisWindow != _state.celebratedThisWindow) {
            unawaited(
              next.celebratedThisWindow
                  ? _settings.setRecordCelebratedWindow(key)
                  : _settings.clearRecordCelebratedWindow(),
            );
          }
          _state = next;
          _persistCounts();
          _emit();
        }
      }
    } catch (_) {
      // La cache prefs resta in carica.
    }

    try {
      _completeSeed(
        await _log.incrementTimestampsSince(_clock().subtract(kTiltWindow)),
      );
    } catch (_) {
      _completeSeed(const <DateTime>[]);
    }
  }

  /// La finestra [savedKey] come l'hanno lasciata le prefs.
  ///
  /// Le versioni fino alla v5 salvavano solo il record al picco, stasera
  /// compresa, e da lì il record di prima non si ricava più. Per non perdere
  /// mai un record vero, quello al picco fa da record delle finestre chiuse;
  /// col log vero si ricalcola giusto subito dopo.
  DailyStats _savedStats(String savedKey) {
    final int priorCount =
        _settings.priorBestCount ?? _settings.legacyBestDayCount;
    final String? priorKey = _settings.priorBestCount != null
        ? _settings.priorBestKey
        : _settings.legacyBestDayKey;
    return DailyStats(
      windowKey: savedKey,
      todayCount: _settings.dailyWindowKey == savedKey
          ? _settings.dailyCount
          : 0,
      priorBestCount: priorCount,
      priorBestDayKey: priorKey,
      celebratedThisWindow: _settings.recordCelebratedWindow == savedKey,
    );
  }

  void _completeSeed(List<DateTime> seed) {
    if (!_tiltSeed.isCompleted) _tiltSeed.complete(seed);
  }

  void _armNoonTimer() {
    _noonTimer?.cancel();
    final DateTime now = _clock();
    _noonTimer = _schedule(nextNoonAfter(now).difference(now), () {
      unawaited(rolloverIfNeeded());
      _armNoonTimer();
    });
  }

  /// Chiude la finestra se mezzogiorno è passato. Idempotente per chiave:
  /// timer, controllo d'avvio e tap possono sovrapporsi senza doppia
  /// chiusura, perché la chiave confrontata è l'unico lucchetto.
  ///
  /// Il netto della finestra che si chiude entra nel record delle finestre
  /// chiuse ([DailyStats.openNext]).
  Future<void> rolloverIfNeeded() async {
    if (_rolling) return;
    final String key = dailyWindowKey(_clock());
    if (key == _state.windowKey) return;

    _rolling = true;
    try {
      int today = 0;
      if (_log is! NoopTapLog) {
        // I tap caduti tra mezzogiorno e questa chiusura ritardata finiscono
        // nella finestra giusta.
        try {
          final DateTime now = _clock();
          today = await _log.sumOfTapDeltasBetween(
            windowStartFor(now),
            now.add(const Duration(days: 1)),
          );
        } catch (_) {
          today = 0;
        }
      }
      // Qualcuno (il ramo sincrono di [onTapDelta]) può aver già chiuso
      // durante l'await: in quel caso lo stato è più fresco di noi.
      if (dailyWindowKey(_clock()) != _state.windowKey) {
        _state = _state.openNext(key, todayCount: today);
        _persistCounts();
        _persistWindow();
        _emit();
      }
    } finally {
      _rolling = false;
    }
  }

  /// Un tap (±1). Sincrono: il chiamante è nel percorso degli effetti e non
  /// deve aspettare nessuno.
  ///
  /// Se nel frattempo è passato mezzogiorno, la finestra nuova si apre QUI,
  /// in modo sincrono e senza log: è corretta per costruzione, perché ogni
  /// tap dopo mezzogiorno passa di qua — non possono esserci tap "persi"
  /// nella finestra appena aperta.
  DailyTapOutcome onTapDelta(int delta) {
    final String key = dailyWindowKey(_clock());
    final bool newWindow = key != _state.windowKey;
    if (newWindow) _state = _state.openNext(key);

    final DailyStats before = _state;
    DailyStats after = applyTapDelta(before, delta);
    final bool surpassed = delta > 0 && shouldCelebrateRecord(before, after);
    final bool withdrawn = delta < 0 && recordWithdrawn(before, after);
    if (surpassed) {
      after = after.copyWith(celebratedThisWindow: true);
      unawaited(_settings.setRecordCelebratedWindow(after.windowKey));
    } else if (before.celebratedThisWindow && !after.celebratedThisWindow) {
      unawaited(_settings.clearRecordCelebratedWindow());
    }
    _state = after;
    _persistCounts();
    if (newWindow) _persistWindow();
    _emit();
    return DailyTapOutcome(
      stats: after,
      recordSurpassed: surpassed,
      recordWithdrawn: withdrawn,
    );
  }

  /// Il record impostato a mano dal pannello: diventa il record delle
  /// finestre chiuse, senza una serata a cui appartenere. Il pannello non
  /// accetta un valore sotto il netto di stasera; se arrivasse, stasera
  /// avrebbe semplicemente il record.
  ///
  /// Se stasera la festa era partita e il record nuovo la supera, la festa si
  /// riarma: ripartirà quando il record verrà battuto davvero.
  void setManualRecord(int value) {
    final DailyStats before = _state;
    final DailyStats next = rearmIfNotRecord(
      DailyStats(
        windowKey: before.windowKey,
        todayCount: before.todayCount,
        priorBestCount: value,
        celebratedThisWindow: before.celebratedThisWindow,
      ),
    );
    if (before.celebratedThisWindow && !next.celebratedThisWindow) {
      unawaited(_settings.clearRecordCelebratedWindow());
    }
    _state = next;
    _persistCounts();
    unawaited(_settings.setManualRecord(value, next.windowKey));
    _emit();
  }

  /// Si salvano il netto di stasera e il record delle finestre chiuse: il
  /// record a video si ricava da questi due, e non può restare al picco.
  void _persistCounts() {
    unawaited(_settings.setDailyCount(_state.todayCount));
    unawaited(_settings.setPriorBestCount(_state.priorBestCount));
    unawaited(_settings.setPriorBestKey(_state.priorBestDayKey));
  }

  /// La chiave si scrive per ultima: se l'app muore a metà, al riavvio la
  /// chiave vecchia fa semplicemente ripartire il rollover.
  ///
  /// Chiunque apra una finestra ([init], [rolloverIfNeeded], il tap a cavallo
  /// di mezzogiorno in [onTapDelta]) chiama prima [_persistCounts] e poi
  /// questo.
  void _persistWindow() {
    unawaited(_settings.setDailyWindowKey(_state.windowKey));
  }

  void _emit() {
    if (!_states.isClosed) _states.add(_state);
  }

  Stream<DailyStats> watch() {
    late final StreamController<DailyStats> out;
    StreamSubscription<DailyStats>? subscription;
    out = StreamController<DailyStats>(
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

  Future<void> dispose() async {
    _noonTimer?.cancel();
    _noonTimer = null;
    _completeSeed(const <DateTime>[]);
    await _states.close();
  }
}

/// Il controller, sovrascritto in `main()`. Senza override non esiste e
/// l'app conta lo stesso: badge e record semplicemente non compaiono.
final Provider<DailyStatsController?> dailyStatsControllerProvider =
    Provider<DailyStatsController?>((Ref ref) => null);

/// Lo stato del record del giorno, per la UI (il badge di PR C).
final StreamProvider<DailyStats> dailyStatsProvider =
    StreamProvider<DailyStats>((Ref ref) {
      final DailyStatsController? controller = ref.watch(
        dailyStatsControllerProvider,
      );
      if (controller == null) return const Stream<DailyStats>.empty();
      return controller.watch();
    });
