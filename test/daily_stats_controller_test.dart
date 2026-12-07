import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mad_dog_counter/config.dart';
import 'package:mad_dog_counter/data/settings_repository.dart';
import 'package:mad_dog_counter/data/tap_log.dart';
import 'package:mad_dog_counter/state/daily_stats_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Log finto con somme e incrementi programmabili.
///
/// IMPLEMENTA TapLog invece di estendere [NoopTapLog] di proposito: il
/// controller tratta i Noop come "nessun log" e deve invece credere a questo.
class _FakeRangeLog implements TapLog {
  _FakeRangeLog({
    this.sum = 0,
    this.increments = const <DateTime>[],
    this.hourly = const <int, int>{},
  });

  int sum;
  List<DateTime> increments;

  /// Il netto ora per ora della storia: da qui il controller ricalcola il
  /// record delle finestre chiuse.
  Map<int, int> hourly;

  @override
  Future<int> sumOfTapDeltasBetween(DateTime start, DateTime end) async => sum;

  @override
  Future<List<DateTime>> incrementTimestampsSince(DateTime since) async =>
      increments;

  @override
  Future<void> record(int delta, {TapType type = TapType.tap}) async {}

  @override
  Future<List<TapRecord>> recent({int limit = 100}) async =>
      const <TapRecord>[];

  @override
  Future<int> sumOfDeltas() async => 0;

  @override
  Future<List<TapRecord>> dumpAll() async => const <TapRecord>[];

  @override
  Future<Map<int, int>> hourlyTapNet(DateTime start, DateTime end) async =>
      hourly;

  @override
  Future<void> close() async {}
}

/// Prefs vere che in più si annotano l'ordine delle scritture di conteggio e
/// chiave: la chiave della finestra va scritta per ultima.
class _RecordingSettings extends SettingsRepository {
  _RecordingSettings(super.prefs);

  final List<String> writes = <String>[];

  @override
  Future<void> setDailyCount(int value) {
    writes.add(kPrefsDailyCount);
    return super.setDailyCount(value);
  }

  @override
  Future<void> setDailyWindowKey(String value) {
    writes.add(kPrefsDailyWindowKey);
    return super.setDailyWindowKey(value);
  }
}

class _FakeTimer implements Timer {
  _FakeTimer(this._onCancel);
  final void Function() _onCancel;

  @override
  void cancel() => _onCancel();

  @override
  bool get isActive => true;

  @override
  int get tick => 0;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Sera di martedì 24/11/2026: finestra aperta a mezzogiorno dello stesso
  // giorno.
  DateTime now = DateTime(2026, 11, 24, 21);

  final List<({Duration delay, void Function() action})> timers =
      <({Duration delay, void Function() action})>[];

  Timer schedule(Duration delay, void Function() action) {
    timers.add((delay: delay, action: action));
    return _FakeTimer(() {});
  }

  Future<SettingsRepository> settingsWith(Map<String, Object> initial) async {
    SharedPreferences.setMockInitialValues(initial);
    return SettingsRepository(await SharedPreferences.getInstance());
  }

  DailyStatsController buildController({
    required SettingsRepository settings,
    TapLog log = const NoopTapLog(),
  }) => DailyStatsController(
    settings: settings,
    log: log,
    clock: () => now,
    scheduler: schedule,
  );

  setUp(() {
    now = DateTime(2026, 11, 24, 21);
    timers.clear();
  });

  group('init', () {
    test('parte dalla cache prefs quando la finestra è la stessa', () async {
      final SettingsRepository settings = await settingsWith(<String, Object>{
        kPrefsDailyWindowKey: '20261124',
        kPrefsDailyCount: 42,
        kPrefsBestDayCount: 100,
        kPrefsBestDayKey: '20261101',
      });
      final DailyStatsController c = buildController(settings: settings);
      await c.init();

      expect(c.state.windowKey, '20261124');
      expect(c.state.todayCount, 42);
      expect(c.state.bestCount, 100);
      expect(c.state.bestDayKey, '20261101');
      await c.dispose();
    });

    test('una cache di una finestra vecchia riparte da zero', () async {
      final SettingsRepository settings = await settingsWith(<String, Object>{
        kPrefsDailyWindowKey: '20261120',
        kPrefsDailyCount: 42,
        kPrefsBestDayCount: 100,
      });
      final DailyStatsController c = buildController(settings: settings);
      await c.init();

      expect(c.state.windowKey, '20261124');
      expect(c.state.todayCount, 0, reason: 'quel 42 era di un\'altra serata');
      expect(c.state.bestCount, 100, reason: 'il record non ha scadenza');
      await c.dispose();
    });

    test(
      'primo avvio, qualche tap e riavvio senza log: OGGI non si perde',
      () async {
        // Il caso della demo web (NoopTapLog): le prefs sono l'unica fonte.
        final SettingsRepository settings = await settingsWith(
          <String, Object>{},
        );
        final DailyStatsController first = buildController(settings: settings);
        await first.init();
        first.onTapDelta(1);
        first.onTapDelta(1);
        first.onTapDelta(1);
        await Future<void>.delayed(Duration.zero);
        await first.dispose();

        // Riavvio: si rilegge dallo store, non dalla cache in memoria.
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.reload();
        final DailyStatsController second = buildController(
          settings: SettingsRepository(prefs),
        );
        await second.init();

        expect(second.state.windowKey, '20261124');
        expect(second.state.todayCount, 3);
        await second.dispose();
      },
    );

    test('chiave di ieri con un conteggio vecchio: parte da 0 e registra la '
        'finestra nuova', () async {
      final SettingsRepository settings = await settingsWith(<String, Object>{
        kPrefsDailyWindowKey: '20261123',
        kPrefsDailyCount: 42,
      });
      final DailyStatsController c = buildController(settings: settings);
      await c.init();
      expect(c.state.todayCount, 0);

      await Future<void>.delayed(Duration.zero);
      expect(settings.dailyWindowKey, '20261124');
      expect(
        settings.dailyCount,
        0,
        reason: 'il 42 di ieri non resta accoppiato alla chiave di oggi',
      );
      await c.dispose();

      // E al riavvio successivo, senza tap in mezzo, resta 0.
      final DailyStatsController again = buildController(settings: settings);
      await again.init();
      expect(again.state.todayCount, 0);
      await again.dispose();
    });

    test(
      'aprendo una finestra scrive prima il conteggio, poi la chiave',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          kPrefsDailyWindowKey: '20261123',
          kPrefsDailyCount: 42,
        });
        final _RecordingSettings settings = _RecordingSettings(
          await SharedPreferences.getInstance(),
        );
        final DailyStatsController c = buildController(settings: settings);
        await c.init();

        expect(settings.writes, <String>[
          kPrefsDailyCount,
          kPrefsDailyWindowKey,
        ]);
        await c.dispose();
      },
    );

    test('nella stessa finestra init non riscrive nulla', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kPrefsDailyWindowKey: '20261124',
        kPrefsDailyCount: 42,
        kPrefsPriorBestCount: 0,
      });
      final _RecordingSettings settings = _RecordingSettings(
        await SharedPreferences.getInstance(),
      );
      final DailyStatsController c = buildController(settings: settings);
      await c.init();

      expect(settings.writes, isEmpty);
      expect(c.state.todayCount, 42);
      await c.dispose();
    });

    test('quando il log è vero, il log vince sulla cache', () async {
      final SettingsRepository settings = await settingsWith(<String, Object>{
        kPrefsDailyWindowKey: '20261124',
        kPrefsDailyCount: 42,
      });
      final DailyStatsController c = buildController(
        settings: settings,
        log: _FakeRangeLog(sum: 57),
      );
      await c.init();

      expect(c.state.todayCount, 57);
      await c.dispose();
    });

    test('con NoopTapLog resta la cache', () async {
      final SettingsRepository settings = await settingsWith(<String, Object>{
        kPrefsDailyWindowKey: '20261124',
        kPrefsDailyCount: 42,
      });
      final DailyStatsController c = buildController(settings: settings);
      await c.init();

      expect(c.state.todayCount, 42);
      await c.dispose();
    });

    test('il seed del tilt arriva dal log', () async {
      final List<DateTime> seed = <DateTime>[
        now.subtract(const Duration(minutes: 30)),
      ];
      final SettingsRepository settings = await settingsWith(
        <String, Object>{},
      );
      final DailyStatsController c = buildController(
        settings: settings,
        log: _FakeRangeLog(increments: seed),
      );
      await c.init();

      expect(await c.tiltSeed, seed);
      await c.dispose();
    });

    test('arma il timer del prossimo mezzogiorno', () async {
      final SettingsRepository settings = await settingsWith(
        <String, Object>{},
      );
      final DailyStatsController c = buildController(settings: settings);
      await c.init();

      // Dalle 21:00 al mezzogiorno di domani: 15 ore.
      expect(timers.map((t) => t.delay), contains(const Duration(hours: 15)));
      await c.dispose();
    });
  });

  group('record al netto (correzioni)', () {
    // Il caso del committente: a 40 col record a 40, cinque cicchetti per
    // prova e poi tolti. Il record della giornata non resta 45.
    Future<SettingsRepository> a40() => settingsWith(<String, Object>{
      kPrefsDailyWindowKey: '20261124',
      kPrefsDailyCount: 40,
      kPrefsPriorBestCount: 40,
      kPrefsPriorBestKey: '20261101',
    });

    test(
      '+5 e -5: il record torna quello di prima, anche dopo un riavvio',
      () async {
        final SettingsRepository settings = await a40();
        final DailyStatsController c = buildController(settings: settings);
        await c.init();
        for (int i = 0; i < 5; i++) {
          c.onTapDelta(1);
        }
        expect(c.state.bestCount, 45);
        for (int i = 0; i < 5; i++) {
          c.onTapDelta(-1);
        }
        expect(c.state.todayCount, 40);
        expect(c.state.bestCount, 40);
        expect(c.state.bestDayKey, '20261101');
        await Future<void>.delayed(Duration.zero);
        await c.dispose();

        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.reload();
        final DailyStatsController again = buildController(
          settings: SettingsRepository(prefs),
        );
        await again.init();
        expect(again.state.bestCount, 40);
        expect(again.state.bestDayKey, '20261101');
        await again.dispose();
      },
    );

    test('la festa per un record annullato si ritira e si riarma', () async {
      final SettingsRepository settings = await a40();
      final DailyStatsController c = buildController(settings: settings);
      await c.init();

      expect(c.onTapDelta(1).recordSurpassed, isTrue); // 41
      await Future<void>.delayed(Duration.zero);
      expect(settings.recordCelebratedWindow, '20261124');

      final DailyTapOutcome back = c.onTapDelta(-1); // 40
      expect(back.recordWithdrawn, isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(settings.recordCelebratedWindow, isNull);

      expect(c.onTapDelta(1).recordSurpassed, isTrue, reason: 'record vero');
      await c.dispose();
    });

    test('a mezzogiorno la serata entra nel record al netto', () async {
      final SettingsRepository settings = await a40();
      final DailyStatsController c = buildController(settings: settings);
      await c.init();
      c.onTapDelta(1);
      c.onTapDelta(1); // 42
      c.onTapDelta(-1); // 41: chiude a 41, non a 42

      now = DateTime(2026, 11, 25, 12, 5);
      await c.rolloverIfNeeded();
      expect(c.state.priorBestCount, 41);
      expect(c.state.priorBestDayKey, '20261124');

      // E il giorno dopo una correzione non lo intacca più.
      c.onTapDelta(-1);
      expect(c.state.bestCount, 41);
      await c.dispose();
    });

    test('aggiornamento: il record al picco delle versioni vecchie resta '
        'finché manca il log', () async {
      final SettingsRepository settings = await settingsWith(<String, Object>{
        kPrefsDailyWindowKey: '20261124',
        kPrefsDailyCount: 40,
        kPrefsBestDayCount: 45,
        kPrefsBestDayKey: '20261124',
      });
      final DailyStatsController c = buildController(settings: settings);
      await c.init();
      expect(c.state.bestCount, 45, reason: 'mai perdere un record vero');
      await Future<void>.delayed(Duration.zero);
      expect(settings.priorBestCount, 45, reason: 'migrato subito');
      await c.dispose();
    });

    test(
      'col log vero il record si ricalcola al netto, serata per serata',
      () async {
        // Il record rimasto a 45 col bug: il log dice che la serata migliore
        // chiusa è il 1/11 con 38, e stasera si è a 40 netti.
        final SettingsRepository settings = await settingsWith(<String, Object>{
          kPrefsDailyWindowKey: '20261124',
          kPrefsDailyCount: 40,
          kPrefsBestDayCount: 45,
          kPrefsBestDayKey: '20261124',
          kPrefsRecordCelebratedWindow: '20261124',
        });
        int hourOf(DateTime t) =>
            t.millisecondsSinceEpoch ~/ Duration.millisecondsPerHour;
        final DailyStatsController c = buildController(
          settings: settings,
          log: _FakeRangeLog(
            sum: 40,
            hourly: <int, int>{
              hourOf(DateTime(2026, 11, 1, 22)): 30,
              hourOf(DateTime(2026, 11, 2, 1)): 8, // stessa serata, dopo le 24
              hourOf(DateTime(2026, 11, 10, 22)): 20,
            },
          ),
        );
        await c.init();

        expect(c.state.priorBestCount, 38);
        expect(c.state.priorBestDayKey, '20261101');
        expect(c.state.bestCount, 40);
        expect(c.state.bestDayKey, '20261124');
        expect(c.state.celebratedThisWindow, isTrue, reason: '40 > 38');
        await Future<void>.delayed(Duration.zero);
        expect(settings.priorBestCount, 38);
        await c.dispose();
      },
    );

    test(
      'se il ricalcolo toglie il record a stasera, la festa si riarma',
      () async {
        final SettingsRepository settings = await settingsWith(<String, Object>{
          kPrefsDailyWindowKey: '20261124',
          kPrefsDailyCount: 40,
          kPrefsBestDayCount: 45,
          kPrefsBestDayKey: '20261124',
          kPrefsRecordCelebratedWindow: '20261124',
        });
        final DailyStatsController c = buildController(
          settings: settings,
          log: _FakeRangeLog(
            sum: 40,
            hourly: <int, int>{
              DateTime(2026, 11, 1, 22).millisecondsSinceEpoch ~/
                      Duration.millisecondsPerHour:
                  42,
            },
          ),
        );
        await c.init();

        expect(c.state.bestCount, 42);
        expect(c.state.bestDayKey, '20261101');
        expect(c.state.celebratedThisWindow, isFalse);
        await Future<void>.delayed(Duration.zero);
        expect(settings.recordCelebratedWindow, isNull);
        expect(c.onTapDelta(1).recordSurpassed, isFalse); // 41
        expect(c.onTapDelta(1).recordSurpassed, isFalse); // 42 pari
        expect(c.onTapDelta(1).recordSurpassed, isTrue); // 43
        await c.dispose();
      },
    );
  });

  group('onTapDelta', () {
    test('somma netta e persistenza in prefs', () async {
      final SettingsRepository settings = await settingsWith(
        <String, Object>{},
      );
      final DailyStatsController c = buildController(settings: settings);
      await c.init();

      c.onTapDelta(1);
      c.onTapDelta(1);
      c.onTapDelta(-1);

      expect(c.state.todayCount, 1);
      // Le scritture sono fire-and-forget: un giro di event loop e sono lì.
      await Future<void>.delayed(Duration.zero);
      expect(settings.dailyCount, 1);
      expect(
        settings.dailyWindowKey,
        '20261124',
        reason: 'la finestra aperta al primo avvio è registrata',
      );
      await c.dispose();
    });

    test('il primissimo mad dog è già un record e si festeggia', () async {
      final SettingsRepository settings = await settingsWith(
        <String, Object>{},
      );
      final DailyStatsController c = buildController(settings: settings);
      await c.init();

      final DailyTapOutcome outcome = c.onTapDelta(1);
      expect(outcome.recordSurpassed, isTrue);
      expect(c.state.bestCount, 1);
      await c.dispose();
    });

    test('la festa parte una volta sola per finestra', () async {
      final SettingsRepository settings = await settingsWith(
        <String, Object>{},
      );
      final DailyStatsController c = buildController(settings: settings);
      await c.init();

      expect(c.onTapDelta(1).recordSurpassed, isTrue);
      expect(c.onTapDelta(1).recordSurpassed, isFalse);
      expect(c.onTapDelta(1).recordSurpassed, isFalse);
      await c.dispose();
    });

    test(
      'a cavallo di mezzogiorno il tap apre da solo la finestra nuova',
      () async {
        final SettingsRepository settings = await settingsWith(
          <String, Object>{},
        );
        final DailyStatsController c = buildController(settings: settings);
        await c.init();
        c.onTapDelta(1);
        expect(c.state.windowKey, '20261124');

        // Il giorno dopo, alle 12:30, arriva il primo tap: nessun timer è
        // scattato (il finto scheduler non scatta da solo), ma la finestra
        // si apre comunque.
        now = DateTime(2026, 11, 25, 12, 30);
        c.onTapDelta(1);

        expect(c.state.windowKey, '20261125');
        expect(c.state.todayCount, 1);
        expect(c.state.bestCount, 1, reason: 'il record di ieri resta');
        await Future<void>.delayed(Duration.zero);
        expect(settings.dailyWindowKey, '20261125');
        expect(settings.dailyCount, 1);
        await c.dispose();
      },
    );

    test(
      'il tap che apre la finestra scrive prima il conteggio, poi la chiave',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final _RecordingSettings settings = _RecordingSettings(
          await SharedPreferences.getInstance(),
        );
        final DailyStatsController c = buildController(settings: settings);
        await c.init();
        c.onTapDelta(1);
        settings.writes.clear();

        now = DateTime(2026, 11, 25, 12, 30);
        c.onTapDelta(1);

        expect(settings.writes, <String>[
          kPrefsDailyCount,
          kPrefsDailyWindowKey,
        ]);
        await c.dispose();
      },
    );
  });

  group('rolloverIfNeeded', () {
    test('è idempotente per chiave di finestra', () async {
      final SettingsRepository settings = await settingsWith(
        <String, Object>{},
      );
      final _FakeRangeLog log = _FakeRangeLog(sum: 3);
      final DailyStatsController c = buildController(
        settings: settings,
        log: log,
      );
      await c.init();
      expect(c.state.todayCount, 3);

      // Mezzogiorno passa; il log della finestra nuova dice 0.
      now = DateTime(2026, 11, 25, 12, 5);
      log.sum = 0;
      await c.rolloverIfNeeded();
      expect(c.state.windowKey, '20261125');

      // Richiamarla non cambia niente: la chiave è il lucchetto.
      log.sum = 99;
      await c.rolloverIfNeeded();
      expect(c.state.todayCount, 0);
      await c.dispose();
    });

    test('la chiusura scrive prima il conteggio, poi la chiave', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final _RecordingSettings settings = _RecordingSettings(
        await SharedPreferences.getInstance(),
      );
      final DailyStatsController c = buildController(settings: settings);
      await c.init();
      settings.writes.clear();

      now = DateTime(2026, 11, 25, 12, 5);
      await c.rolloverIfNeeded();

      expect(settings.writes, <String>[kPrefsDailyCount, kPrefsDailyWindowKey]);
      await c.dispose();
    });

    test('dentro la stessa finestra non fa nulla', () async {
      final SettingsRepository settings = await settingsWith(
        <String, Object>{},
      );
      final DailyStatsController c = buildController(settings: settings);
      await c.init();
      c.onTapDelta(1);

      await c.rolloverIfNeeded();
      expect(c.state.todayCount, 1);
      expect(c.state.windowKey, '20261124');
      await c.dispose();
    });

    test('la celebrazione si riarma a ogni finestra nuova', () async {
      final SettingsRepository settings = await settingsWith(
        <String, Object>{},
      );
      final DailyStatsController c = buildController(settings: settings);
      await c.init();
      expect(c.onTapDelta(1).recordSurpassed, isTrue); // best 1, festeggiato

      now = DateTime(2026, 11, 25, 13);
      await c.rolloverIfNeeded();

      expect(
        c.onTapDelta(1).recordSurpassed,
        isFalse,
        reason: '1 non supera 1',
      );
      expect(c.onTapDelta(1).recordSurpassed, isTrue, reason: '2 supera 1');
      await c.dispose();
    });
  });

  group('record impostato a mano', () {
    int hourOf(DateTime t) =>
        t.millisecondsSinceEpoch ~/ Duration.millisecondsPerHour;

    test('diventa il record e si salva con la sua finestra', () async {
      final SettingsRepository settings = await settingsWith(<String, Object>{
        kPrefsDailyWindowKey: '20261124',
        kPrefsDailyCount: 10,
        kPrefsPriorBestCount: 38,
        kPrefsPriorBestKey: '20261101',
      });
      final DailyStatsController c = buildController(settings: settings);
      await c.init();
      c.setManualRecord(120);

      expect(c.state.bestCount, 120);
      expect(c.state.priorBestDayKey, isNull);
      expect(c.state.todayCount, 10, reason: 'stasera non si tocca');
      await Future<void>.delayed(Duration.zero);
      expect(settings.priorBestCount, 120);
      expect(settings.priorBestKey, isNull);
      expect(settings.manualRecordCount, 120);
      expect(settings.manualRecordKey, '20261124');
      await c.dispose();
    });

    test('al riavvio il ricalcolo dal log non lo sovrascrive', () async {
      final SettingsRepository settings = await settingsWith(<String, Object>{
        kPrefsDailyWindowKey: '20261124',
        kPrefsDailyCount: 10,
      });
      final _FakeRangeLog log = _FakeRangeLog(
        sum: 10,
        hourly: <int, int>{hourOf(DateTime(2026, 11, 1, 22)): 38},
      );
      final DailyStatsController first = buildController(
        settings: settings,
        log: log,
      );
      await first.init();
      expect(first.state.bestCount, 38);
      // Al ribasso: il 38 del log era un conteggio sbagliato.
      first.setManualRecord(30);
      await first.dispose();
      await Future<void>.delayed(Duration.zero);

      final DailyStatsController second = buildController(
        settings: settings,
        log: log,
      );
      await second.init();
      expect(second.state.bestCount, 30);
      expect(second.state.bestDayKey, isNull);
      await second.dispose();
    });

    test('una serata successiva che fa di più lo supera, anche dopo un '
        'riavvio', () async {
      final SettingsRepository settings = await settingsWith(<String, Object>{
        kPrefsDailyWindowKey: '20261124',
        kPrefsDailyCount: 0,
      });
      final DailyStatsController c = buildController(settings: settings);
      await c.init();
      c.setManualRecord(30);
      await c.dispose();
      await Future<void>.delayed(Duration.zero);

      // Il giorno dopo: la serata del 24 ha chiuso a 35.
      now = DateTime(2026, 11, 25, 21);
      final DailyStatsController next = buildController(
        settings: settings,
        log: _FakeRangeLog(
          hourly: <int, int>{
            hourOf(DateTime(2026, 11, 1, 22)): 50, // prima del record a mano
            hourOf(DateTime(2026, 11, 24, 22)): 35,
          },
        ),
      );
      await next.init();
      expect(next.state.bestCount, 35);
      expect(next.state.bestDayKey, '20261124');
      await next.dispose();
    });

    test(
      'sopra stasera la festa si riarma e riparte quando lo si batte',
      () async {
        final SettingsRepository settings = await settingsWith(<String, Object>{
          kPrefsDailyWindowKey: '20261124',
          kPrefsDailyCount: 5,
          kPrefsPriorBestCount: 4,
          kPrefsRecordCelebratedWindow: '20261124',
        });
        final DailyStatsController c = buildController(settings: settings);
        await c.init();
        expect(c.state.celebratedThisWindow, isTrue);

        c.setManualRecord(6);
        expect(c.state.celebratedThisWindow, isFalse);
        await Future<void>.delayed(Duration.zero);
        expect(settings.recordCelebratedWindow, isNull);
        expect(c.onTapDelta(1).recordSurpassed, isFalse); // 6 pari
        expect(c.onTapDelta(1).recordSurpassed, isTrue); // 7
        await c.dispose();
      },
    );
  });
}
