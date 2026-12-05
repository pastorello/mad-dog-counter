import 'package:flutter_test/flutter_test.dart';
import 'package:mad_dog_counter/config.dart';
import 'package:mad_dog_counter/state/tap_stats.dart';
import 'package:mad_dog_counter/state/tap_stats_sample.dart';

/// I dati di esempio della demo web: devono riempire tutti e quattro i
/// grafici, restare uguali a ogni apertura e non stare nel futuro.
void main() {
  final DateTime saturdayNight = DateTime(2026, 12, 5, 22, 30);

  test('deterministici: stessi numeri a ogni apertura', () {
    expect(
      sampleHourlyTapNet(saturdayNight),
      sampleHourlyTapNet(saturdayNight),
    );
  });

  test('una serata passata non cambia col passare del tempo', () {
    final int friday =
        DateTime(2026, 12, 4, 23).millisecondsSinceEpoch ~/
        Duration.millisecondsPerHour;
    expect(
      sampleHourlyTapNet(saturdayNight)[friday],
      sampleHourlyTapNet(DateTime(2026, 12, 20, 21))[friday],
    );
  });

  test('niente tap nel futuro', () {
    final int nowHour =
        saturdayNight.millisecondsSinceEpoch ~/ Duration.millisecondsPerHour;
    expect(
      sampleHourlyTapNet(saturdayNight).keys.every((int h) => h < nowHour),
      isTrue,
    );
  });

  test('riempiono tutti e quattro i grafici', () {
    final TapStats stats = buildTapStats(
      sampleHourlyTapNet(saturdayNight),
      saturdayNight,
      source: StatsSource.demo,
    );
    expect(stats.source, StatsSource.demo);
    expect(stats.nights.where((NightTotal n) => n.count > 0), isNotEmpty);
    expect(stats.hours, isNotEmpty, reason: 'stasera è già cominciata');
    expect(stats.months, hasLength(kStatsMonthsCount));
    expect(stats.months.every((MonthTotal m) => m.count > 0), isTrue);
    expect(stats.recordKey, isNotNull);

    // Il lunedì il pub è chiuso: niente media; il sabato è la sera migliore.
    expect(stats.weekdays.first.nights, 0);
    expect(
      peakIndex(<num>[
        for (final WeekdayAverage d in stats.weekdays) d.average,
      ]),
      DateTime.saturday - DateTime.monday,
    );
  });

  test('il profilo copre la settimana e la serata', () {
    expect(kStatsDemoWeekdayBase, hasLength(DateTime.daysPerWeek));
    expect(kStatsDemoHourWeights, isNotEmpty);
  });
}
