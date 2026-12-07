import 'package:flutter_test/flutter_test.dart';
import 'package:mad_dog_counter/config.dart';
import 'package:mad_dog_counter/state/daily_window.dart';
import 'package:mad_dog_counter/state/tap_stats.dart';

/// Le aggregazioni dei grafici dell'andamento (v5).
///
/// I tempi si scrivono in ora locale e si convertono in ore epoch come fa il
/// log: così i test valgono in ogni fuso a ore intere — UTC in CI,
/// Europe/Rome sul Mac, con o senza ora legale.
int hourOf(DateTime t) =>
    t.millisecondsSinceEpoch ~/ Duration.millisecondsPerHour;

Map<int, int> taps(Map<DateTime, int> byTime) {
  final Map<int, int> hourly = <int, int>{};
  byTime.forEach((DateTime t, int net) {
    hourly[hourOf(t)] = (hourly[hourOf(t)] ?? 0) + net;
  });
  return hourly;
}

/// Un tap netto in ogni ora epoch di `[start, end)`.
Map<int, int> everyHour(DateTime start, DateTime end) => <int, int>{
  for (int h = hourOf(start); h < hourOf(end); h++) h: 1,
};

void main() {
  // Sabato 5 dicembre 2026, sera: la serata in corso è aperta da oggi.
  final DateTime saturdayNight = DateTime(2026, 12, 5, 21);

  test('sanità del calendario usato nei test', () {
    expect(DateTime(2026, 12, 4).weekday, DateTime.friday);
    expect(DateTime(2026, 12, 5).weekday, DateTime.saturday);
  });

  group('nightlyNet: la serata va da mezzogiorno a mezzogiorno', () {
    test('le 23 e l una sono la stessa serata, le 11 e le 12 no', () {
      final Map<String, int> nights = nightlyNet(
        taps(<DateTime, int>{
          DateTime(2026, 12, 4, 23): 3,
          DateTime(2026, 12, 5, 1): 2,
          DateTime(2026, 12, 5, 11): 1,
          DateTime(2026, 12, 5, 12): 4,
        }),
      );
      expect(nights, <String, int>{'20261204': 6, '20261205': 4});
    });

    test('i netti si sommano, anche sotto zero', () {
      final Map<String, int> nights = nightlyNet(
        taps(<DateTime, int>{
          DateTime(2026, 12, 4, 21): 3,
          DateTime(2026, 12, 4, 22): -5,
        }),
      );
      expect(nights['20261204'], -2);
    });

    for (final ({String name, DateTime start, DateTime end}) dst
        in <({String name, DateTime start, DateTime end})>[
          (
            name: 'ottobre (25 ore a Roma)',
            start: DateTime(2026, 10, 24, 12),
            end: DateTime(2026, 10, 25, 12),
          ),
          (
            name: 'marzo (23 ore a Roma)',
            start: DateTime(2026, 3, 28, 12),
            end: DateTime(2026, 3, 29, 12),
          ),
        ]) {
      test('cambio d ora di ${dst.name}: ogni ora una volta sola', () {
        final Map<int, int> hourly = everyHour(dst.start, dst.end);
        final int hours = dst.end.difference(dst.start).inHours;
        final String key = dailyWindowKey(dst.start);

        expect(nightlyNet(hourly), <String, int>{key: hours});
        // Ottobre: le due di notte capitano due volte e restano due barre.
        expect(hoursOfNight(hourly, key), hasLength(hours));
      });
    }
  });

  group('lastNights', () {
    test('trenta serate, dalla più vecchia, buchi a zero', () {
      final List<NightTotal> nights = lastNights(<String, int>{
        '20261205': 10,
        '20261201': 4,
        '20261103': 99, // più vecchia di trenta serate: fuori
      }, saturdayNight);

      expect(nights, hasLength(kStatsNightsCount));
      expect(nights.first.key, '20261106');
      expect(nights.last.key, '20261205');
      expect(nights.last.count, 10);
      expect(nights.firstWhere((NightTotal n) => n.key == '20261201').count, 4);
      expect(nights.where((NightTotal n) => n.count > 0), hasLength(2));
    });

    test('prima di mezzogiorno la serata in corso è quella di ieri', () {
      final List<NightTotal> nights = lastNights(
        const <String, int>{},
        DateTime(2026, 12, 6, 3),
        count: 2,
      );
      expect(nights.map((NightTotal n) => n.key), <String>[
        '20261204',
        '20261205',
      ]);
    });

    test('le serate sotto zero si fermano a zero', () {
      final List<NightTotal> nights = lastNights(
        <String, int>{'20261205': -3},
        saturdayNight,
        count: 1,
      );
      expect(nights.single.count, 0);
    });

    test('a cavallo del cambio d ora va indietro di calendario', () {
      final List<NightTotal> nights = lastNights(
        const <String, int>{},
        DateTime(2026, 3, 30, 21),
        count: 3,
      );
      expect(nights.map((NightTotal n) => n.key), <String>[
        '20260328',
        '20260329',
        '20260330',
      ]);
    });
  });

  group('shownNightKey', () {
    test('la serata in corso, se ha già dei tap', () {
      expect(
        shownNightKey(<String, int>{
          '20261204': 30,
          '20261205': 2,
        }, saturdayNight),
        '20261205',
      );
    });

    test('prima dell apertura, l ultima serata con dei tap', () {
      expect(
        shownNightKey(<String, int>{
          '20261201': 5,
          '20261203': 30,
        }, saturdayNight),
        '20261203',
      );
    });

    test('senza nessun tap, la serata in corso', () {
      expect(shownNightKey(const <String, int>{}, saturdayNight), '20261205');
    });
  });

  group('hoursOfNight', () {
    test('dalla prima all ultima ora con tap, senza buchi', () {
      final List<HourTotal> hours = hoursOfNight(
        taps(<DateTime, int>{
          DateTime(2026, 12, 4, 21): 3,
          DateTime(2026, 12, 4, 23): 1,
          DateTime(2026, 12, 5, 1): 2,
          DateTime(2026, 12, 5, 21): 50, // un'altra serata: fuori
        }),
        '20261204',
      );
      expect(hours.map((HourTotal h) => h.start), <DateTime>[
        DateTime(2026, 12, 4, 21),
        DateTime(2026, 12, 4, 22),
        DateTime(2026, 12, 4, 23),
        DateTime(2026, 12, 5),
        DateTime(2026, 12, 5, 1),
      ]);
      expect(hours.map((HourTotal h) => h.count), <int>[3, 0, 1, 0, 2]);
    });

    test('una serata senza tap non ha ore', () {
      expect(hoursOfNight(const <int, int>{}, '20261205'), isEmpty);
    });

    test('le ore sotto zero si fermano a zero', () {
      final List<HourTotal> hours = hoursOfNight(
        taps(<DateTime, int>{DateTime(2026, 12, 4, 21): -2}),
        '20261204',
      );
      expect(hours.single.count, 0);
    });
  });

  group('weekdayAverages', () {
    test('il venerdì notte conta come venerdì', () {
      final List<WeekdayAverage> days = weekdayAverages(
        nightlyNet(
          taps(<DateTime, int>{
            DateTime(2026, 12, 4, 22): 10,
            DateTime(2026, 12, 5, 2): 10, // sabato alle 2: ancora venerdì
          }),
        ),
        '20261205',
      );
      final WeekdayAverage friday = days[DateTime.friday - DateTime.monday];
      expect(friday.weekday, DateTime.friday);
      expect(friday.average, 20);
      expect(friday.nights, 1);
      expect(days[DateTime.saturday - DateTime.monday].nights, 0);
    });

    test('media delle sole serate concluse e aperte', () {
      final List<WeekdayAverage> days = weekdayAverages(<String, int>{
        '20261120': 10, // venerdì
        '20261127': 20, // venerdì
        '20261204': 99, // venerdì, ma è la serata in corso: fuori
        '20261130': 0, // lunedì a zero: pub chiuso, fuori
        '20261123': -4, // lunedì sotto zero: fuori
      }, '20261204');

      expect(days, hasLength(DateTime.daysPerWeek));
      expect(days.first.weekday, DateTime.monday);
      expect(days.last.weekday, DateTime.sunday);

      final WeekdayAverage friday = days[DateTime.friday - DateTime.monday];
      expect(friday.average, 15);
      expect(friday.nights, 2);

      final WeekdayAverage monday = days.first;
      expect(monday.average, 0);
      expect(monday.nights, 0);
    });
  });

  group('monthlyTotals', () {
    test('la serata del 31 gennaio va in gennaio, anche alle 2 di notte', () {
      final List<MonthTotal> months = monthlyTotals(
        nightlyNet(
          taps(<DateTime, int>{
            DateTime(2026, 1, 31, 22): 3,
            DateTime(2026, 2, 1, 1): 5,
            DateTime(2026, 2, 1, 13): 2,
          }),
        ),
        DateTime(2026, 2, 10, 21),
        count: 2,
      );
      expect(
        months.map((MonthTotal m) => (m.year, m.month, m.count)),
        <(int, int, int)>[(2026, 1, 8), (2026, 2, 2)],
      );
    });

    test('dodici mesi a cavallo dell anno, dal più vecchio', () {
      final List<MonthTotal> months = monthlyTotals(<String, int>{
        '20261224': 40,
        '20270102': 7,
      }, DateTime(2027, 1, 15, 21));
      expect(months, hasLength(kStatsMonthsCount));
      expect((months.first.year, months.first.month), (2026, 2));
      expect((months.last.year, months.last.month), (2027, 1));
      expect(months.last.count, 7);
      expect(months[months.length - 2].count, 40);
    });

    test('il mese in corso è quello della serata in corso', () {
      // Le 3 del 1° dicembre: la serata è ancora quella del 30 novembre.
      final List<MonthTotal> months = monthlyTotals(
        const <String, int>{},
        DateTime(2026, 12, 1, 3),
        count: 1,
      );
      expect((months.single.year, months.single.month), (2026, 11));
    });

    test('le serate sotto zero non tolgono niente al mese', () {
      final List<MonthTotal> months = monthlyTotals(
        <String, int>{'20261201': 10, '20261202': -4},
        saturdayNight,
        count: 1,
      );
      expect(months.single.count, 10);
    });
  });

  group('statsRangeStart', () {
    test('il primo mezzogiorno di undici mesi prima del mese in corso', () {
      expect(statsRangeStart(saturdayNight), DateTime(2026, 1, 1, 12));
      // Capodanno prima di mezzogiorno: la serata è ancora di dicembre.
      expect(
        statsRangeStart(DateTime(2027, 1, 1, 3)),
        DateTime(2026, 1, 1, 12),
      );
      expect(
        statsRangeStart(DateTime(2027, 1, 1, 13)),
        DateTime(2026, 2, 1, 12),
      );
    });

    test('copre sempre le serate del grafico', () {
      final List<NightTotal> nights = lastNights(
        const <String, int>{},
        saturdayNight,
      );
      expect(
        nights.first.start.isBefore(statsRangeStart(saturdayNight)),
        isFalse,
      );
    });
  });

  group('picchi', () {
    test('bestNightKey: la migliore sopra zero, a parità la prima', () {
      expect(
        bestNightKey(<String, int>{
          '20261205': 30,
          '20261128': 30,
          '20261201': 10,
        }),
        '20261128',
      );
      expect(bestNightKey(<String, int>{'20261205': 0}), isNull);
      expect(bestNightKey(const <String, int>{}), isNull);
    });

    test('peakIndex: il primo massimo sopra zero', () {
      expect(peakIndex(<num>[0, 3, 3, 1]), 1);
      expect(peakIndex(<num>[0, 0]), isNull);
      expect(peakIndex(const <num>[]), isNull);
      expect(peakIndex(<num>[0.5, 2.5]), 1);
    });
  });

  group('buildTapStats', () {
    test('mette insieme tutti i grafici', () {
      final TapStats stats = buildTapStats(
        taps(<DateTime, int>{
          DateTime(2026, 11, 27, 22): 40,
          DateTime(2026, 12, 4, 23): 25,
          DateTime(2026, 12, 5, 21): 3,
        }),
        saturdayNight,
      );
      expect(stats.source, StatsSource.log);
      expect(stats.isEmpty, isFalse);
      expect(stats.nights, hasLength(kStatsNightsCount));
      expect(stats.shownNightKey, '20261205');
      expect(stats.hours.single.count, 3);
      expect(stats.weekdays[DateTime.friday - DateTime.monday].average, 32.5);
      expect(stats.months.last.count, 28);
      expect(stats.recordKey, '20261127', reason: 'la migliore trovata');
    });

    test('il record del badge vince sulla migliore trovata', () {
      final TapStats stats = buildTapStats(
        taps(<DateTime, int>{DateTime(2026, 12, 4, 23): 25}),
        saturdayNight,
        recordKey: '20250101',
      );
      expect(stats.recordKey, '20250101');
    });

    test('un record a mano senza serata: nessuna barra in oro', () {
      final TapStats stats = buildTapStats(
        taps(<DateTime, int>{DateTime(2026, 12, 4, 23): 25}),
        saturdayNight,
        recordKeyKnown: true,
      );
      expect(stats.recordKey, isNull);
    });

    test('senza tap è vuoto', () {
      final TapStats stats = buildTapStats(const <int, int>{}, saturdayNight);
      expect(stats.isEmpty, isTrue);
      expect(stats.nights, hasLength(kStatsNightsCount));
    });

    test('non disponibile: niente grafici', () {
      const TapStats stats = TapStats.unavailable();
      expect(stats.source, StatsSource.unavailable);
      expect(stats.isEmpty, isTrue);
    });
  });
}
