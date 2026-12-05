/// Dati di esempio per i grafici della demo web (v5).
///
/// Nel browser il log dei tap non esiste (niente sqflite): senza dati finti
/// il committente, che valuta le modifiche sulla demo di GitHub Pages,
/// vedrebbe solo grafici vuoti. Questi numeri non arrivano MAI sul tablet e
/// a video portano sempre l'etichetta DEMO ([StatsSource.demo]).
///
/// Puro e deterministico: ogni serata ha il suo seme, ricavato dalla sua
/// chiave, quindi lo stesso giorno dà sempre gli stessi numeri qualunque
/// sia "adesso".
library;

import 'dart:math' as math;

import '../config.dart';
import 'daily_window.dart';
import 'tap_stats.dart';

/// Il netto ora per ora, nello stesso formato di [TapLog.hourlyTapNet], da
/// [statsRangeStart] fino a [now] escluso: niente tap nel futuro.
Map<int, int> sampleHourlyTapNet(DateTime now) {
  final Map<int, int> hourly = <int, int>{};
  final int weightSum = kStatsDemoHourWeights.fold(0, (int a, int b) => a + b);
  final int nowHour =
      now.millisecondsSinceEpoch ~/ Duration.millisecondsPerHour;
  final DateTime last = windowStartFor(now);

  for (
    DateTime night = statsRangeStart(now);
    !night.isAfter(last);
    night = DateTime(night.year, night.month, night.day + 1, kDayRolloverHour)
  ) {
    final int base = kStatsDemoWeekdayBase[night.weekday - DateTime.monday];
    if (base == 0) continue; // pub chiuso
    final math.Random random = math.Random(
      kStatsDemoSeed + int.parse(dailyWindowKey(night)),
    );
    final double jitter = 1 + (random.nextDouble() * 2 - 1) * kStatsDemoJitter;
    final int total = (base * jitter).round();

    for (int i = 0; i < kStatsDemoHourWeights.length; i++) {
      final DateTime start = DateTime(
        night.year,
        night.month,
        night.day,
        kStatsDemoFirstHour + i,
      );
      final int hour =
          start.millisecondsSinceEpoch ~/ Duration.millisecondsPerHour;
      if (hour >= nowHour) break;
      final int net = (total * kStatsDemoHourWeights[i] / weightSum).round();
      if (net > 0) hourly[hour] = (hourly[hour] ?? 0) + net;
    }
  }
  return hourly;
}
