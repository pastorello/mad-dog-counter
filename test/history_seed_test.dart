import 'package:flutter_test/flutter_test.dart';
import 'package:mad_dog_counter/config.dart';
import 'package:mad_dog_counter/data/history_seed.dart';
import 'package:mad_dog_counter/data/prefs_tap_log.dart';
import 'package:mad_dog_counter/data/settings_repository.dart';
import 'package:mad_dog_counter/data/tap_log.dart';
import 'package:mad_dog_counter/state/daily_window.dart';
import 'package:mad_dog_counter/state/tap_stats.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lo storico ricostruito per il log della versione web. Regola d'oro 1:
/// dopo l'import la somma del log torna sempre col totale.
void main() {
  // Lunedì 7/12/2026, sera: la finestra in corso è 20261207.
  final DateTime now = DateTime(2026, 12, 7, 23, 30);

  int sum(List<TapRecord> r) =>
      r.fold<int>(0, (int a, TapRecord t) => a + t.delta);

  Map<String, int> nightsOf(List<TapRecord> r) {
    final Map<String, int> out = <String, int>{};
    for (final TapRecord t in r) {
      if (t.type != TapType.tap) continue;
      final String key = dailyWindowKey(t.timestamp);
      out[key] = (out[key] ?? 0) + t.delta;
    }
    return out;
  }

  group('splitByWeights', () {
    test('somma esatta, proporzioni rispettate', () {
      expect(splitByWeights(10, <num>[1, 1, 1]), <int>[4, 3, 3]);
      expect(splitByWeights(100, <num>[0, 1, 3]), <int>[0, 25, 75]);
      expect(splitByWeights(7, <num>[2, 5]).fold<int>(0, (a, b) => a + b), 7);
    });

    test('niente da dividere, o pesi tutti a zero: tutti zero', () {
      expect(splitByWeights(0, <num>[1, 2]), <int>[0, 0]);
      expect(splitByWeights(-5, <num>[1, 2]), <int>[0, 0]);
      expect(splitByWeights(9, <num>[0, 0]), <int>[0, 0]);
    });
  });

  test('nightTaps: tutti nella serata giusta, nelle ore tipiche', () {
    final List<TapRecord> taps = nightTaps('20261121', 254);
    expect(taps, hasLength(254));
    expect(taps.every((TapRecord t) => t.delta == 1), isTrue);
    expect(nightsOf(taps), <String, int>{'20261121': 254});
    for (final TapRecord t in taps) {
      expect(
        t.timestamp.isBefore(DateTime(2026, 11, 21, kHistoryEstimateFirstHour)),
        isFalse,
      );
    }
  });

  group('subentro dalla cache (log vuoto)', () {
    test('record e stasera diventano tap, l\'adjust porta al totale', () {
      final List<TapRecord> plan = planHistorySeed(
        now: now,
        total: 5000,
        logIsEmpty: true,
        logSum: 0,
        loggedNights: const <String, int>{},
        cachedBestKey: '20261121',
        cachedBestCount: 254,
        cachedTodayKey: '20261207',
        cachedTodayCount: 40,
      );
      expect(sum(plan), 5000);
      expect(nightsOf(plan), <String, int>{'20261121': 254, '20261207': 40});
      expect(
        plan.where((TapRecord t) => t.type == TapType.adjust).single.delta,
        5000 - 254 - 40,
      );
    });

    test('i tap di stasera stanno fuori dalla finestra del tilt', () {
      final List<TapRecord> plan = planHistorySeed(
        now: now,
        total: 100,
        logIsEmpty: true,
        logSum: 0,
        loggedNights: const <String, int>{},
        cachedTodayKey: '20261207',
        cachedTodayCount: 100,
      );
      final DateTime tiltFrom = now.subtract(kTiltWindow);
      for (final TapRecord t in plan.where((t) => t.type == TapType.tap)) {
        expect(t.timestamp.isBefore(tiltFrom), isTrue);
      }
    });

    test('un conteggio di una finestra vecchia non diventa stasera', () {
      final List<TapRecord> plan = planHistorySeed(
        now: now,
        total: 100,
        logIsEmpty: true,
        logSum: 0,
        loggedNights: const <String, int>{},
        cachedTodayKey: '20261205',
        cachedTodayCount: 60,
      );
      expect(nightsOf(plan), isEmpty);
      expect(sum(plan), 100);
    });

    test('browser nuovo, totale zero: niente da scrivere', () {
      expect(
        planHistorySeed(
          now: now,
          total: 0,
          logIsEmpty: true,
          logSum: 0,
          loggedNights: const <String, int>{},
        ),
        isEmpty,
      );
    });
  });

  group('stima delle serate passate', () {
    const HistoryEstimate estimate = HistoryEstimate(
      id: 'stima-1',
      startKey: '20261115', // domenica
      startValue: 3000,
      knownNights: <String, int>{'20261128': 230},
    );

    test('ricordate coi loro numeri, il resto spalmato, somma = totale', () {
      final List<TapRecord> plan = planHistorySeed(
        now: now,
        total: 5000,
        logIsEmpty: true,
        logSum: 0,
        loggedNights: const <String, int>{},
        cachedBestKey: '20261121',
        cachedBestCount: 254,
        cachedTodayKey: '20261207',
        cachedTodayCount: 40,
        estimate: estimate,
      );
      final Map<String, int> nights = nightsOf(plan);
      expect(sum(plan), 5000);
      expect(nights['20261121'], 254);
      expect(nights['20261128'], 230);
      expect(nights['20261207'], 40);
      // Il lunedì (peso 0) resta vuoto, prima dell'inizio niente.
      expect(nights.containsKey('20261116'), isFalse);
      expect(
        nights.keys.every((String k) => k.compareTo('20261115') >= 0),
        isTrue,
      );
      // Nessuna serata stimata batte il record.
      for (final MapEntry<String, int> n in nights.entries) {
        if (n.key != '20261121') expect(n.value, lessThan(254));
      }
      // Tutto il resto del totale è nelle serate: l'adjust è il punto di
      // partenza, alla prima serata.
      final TapRecord adjust = plan.singleWhere(
        (TapRecord t) => t.type == TapType.adjust,
      );
      expect(adjust.delta, 3000);
      expect(adjust.timestamp, windowStartOfKey('20261115'));
    });

    test('le serate già nel log non si toccano e contano nel resto', () {
      final List<TapRecord> plan = planHistorySeed(
        now: now,
        total: 5000,
        logIsEmpty: false,
        logSum: 3500,
        loggedNights: const <String, int>{'20261121': 254, '20261205': 246},
        cachedBestKey: '20261121',
        cachedBestCount: 254,
        estimate: estimate,
      );
      final Map<String, int> nights = nightsOf(plan);
      expect(nights.containsKey('20261121'), isFalse);
      expect(nights.containsKey('20261205'), isFalse);
      expect(3500 + sum(plan), 5000);
      expect(
        nights.values.fold<int>(0, (int a, int b) => a + b),
        5000 - 3000 - 254 - 246,
      );
    });

    test('stima che non sta nel totale: niente serate inventate', () {
      final List<TapRecord> plan = planHistorySeed(
        now: now,
        total: 3100,
        logIsEmpty: true,
        logSum: 0,
        loggedNights: const <String, int>{},
        estimate: estimate,
      );
      // 3000 di partenza + 230 ricordati > 3100: si mette solo il ricordato.
      expect(nightsOf(plan), <String, int>{'20261128': 230});
      expect(sum(plan), 3100);
    });
  });

  group('seedHistoryIfNeeded', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kPrefsPriorBestKey: '20261121',
        kPrefsPriorBestCount: 254,
        kPrefsDailyWindowKey: '20261207',
        kPrefsDailyCount: 40,
      });
    });

    test('una volta sola: il secondo avvio non aggiunge niente', () async {
      final PrefsTapLog log = await PrefsTapLog.open(clock: () => now);
      final SettingsRepository settings = await SettingsRepository.open();
      const HistoryEstimate estimate = HistoryEstimate(
        id: 'stima-1',
        startKey: '20261115',
        startValue: 3000,
      );

      for (int run = 0; run < 2; run++) {
        await seedHistoryIfNeeded(
          log: log,
          settings: settings,
          total: 5000,
          now: now,
          estimate: estimate,
        );
      }

      expect(await log.sumOfDeltas(), 5000);
      expect(settings.historyEstimateId, 'stima-1');
      final Map<String, int> nights = nightlyNet(
        await log.hourlyTapNet(DateTime(2026), DateTime(2027)),
      );
      expect(nights['20261121'], 254);
      expect(nights['20261207'], 40);
    });

    test('su un log che non accetta import non fa niente', () async {
      final SettingsRepository settings = await SettingsRepository.open();
      await seedHistoryIfNeeded(
        log: const NoopTapLog(),
        settings: settings,
        total: 5000,
        now: now,
      );
      expect(settings.historyEstimateId, isNull);
    });
  });
}
