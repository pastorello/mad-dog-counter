/// L'andamento dei mad dog: le aggregazioni dietro ai grafici (v5).
///
/// Regola d'oro 3 (CLAUDE.md): funzioni pure, niente storage, niente
/// orologio di sistema. La materia prima è il netto ora per ora del log
/// ([TapLog.hourlyTapNet]: ora epoch → somma dei delta dei soli tap); da lì
/// si ricavano le serate, le ore di una serata, la media per giorno della
/// settimana e i totali per mese.
///
/// La **serata** è la finestra del record del giorno, da mezzogiorno a
/// mezzogiorno (`daily_window.dart`): il venerdì notte conta come venerdì,
/// e le due di notte del 1° febbraio stanno ancora nella serata del 31
/// gennaio, quindi in gennaio.
///
/// I netti possono essere negativi (correzioni senza tap nella stessa ora o
/// serata): a video si fermano a zero, come il giornaliero del badge.
library;

import 'dart:math' as math;

import '../config.dart';
import 'daily_window.dart';

/// Da dove arrivano i numeri dei grafici.
enum StatsSource {
  /// Il log dei tap del tablet: dati veri.
  log,

  /// Dati di esempio della demo web, dove il log non esiste. A video
  /// portano un'etichetta DEMO: non devono mai passare per veri.
  demo,

  /// Il log non c'è (sqflite non disponibile sul dispositivo): nessun
  /// grafico, solo un messaggio.
  unavailable,
}

/// Una serata e quanti mad dog ha fatto.
class NightTotal {
  const NightTotal({required this.key, required this.count});

  /// La chiave della finestra (`YYYYMMDD` del mezzogiorno di apertura).
  final String key;
  final int count;

  /// Il mezzogiorno che l'ha aperta.
  DateTime get start => windowStartOfKey(key);
}

/// Un'ora di una serata.
class HourTotal {
  const HourTotal({required this.start, required this.count});

  /// L'inizio dell'ora, in ora locale.
  final DateTime start;
  final int count;
}

/// La media per serata di un giorno della settimana.
class WeekdayAverage {
  const WeekdayAverage({
    required this.weekday,
    required this.average,
    required this.nights,
  });

  /// [DateTime.monday] … [DateTime.sunday].
  final int weekday;
  final double average;

  /// Su quante serate è calcolata la media.
  final int nights;
}

/// Un mese e quanti mad dog ha fatto.
class MonthTotal {
  const MonthTotal({
    required this.year,
    required this.month,
    required this.count,
  });

  final int year;
  final int month;
  final int count;
}

/// Tutto quello che serve alla videata dell'andamento.
class TapStats {
  const TapStats({
    required this.source,
    this.nights = const <NightTotal>[],
    this.shownNightKey,
    this.hours = const <HourTotal>[],
    this.weekdays = const <WeekdayAverage>[],
    this.months = const <MonthTotal>[],
    this.recordKey,
  });

  /// Nessun grafico possibile: il log non c'è.
  const TapStats.unavailable() : this(source: StatsSource.unavailable);

  final StatsSource source;

  /// Le ultime serate, dalla più vecchia (in corso compresa).
  final List<NightTotal> nights;

  /// La serata mostrata nel grafico ora per ora: quella in corso se ha già
  /// dei tap, altrimenti l'ultima che ne ha avuti.
  final String? shownNightKey;

  /// Le ore di [shownNightKey], dalla prima all'ultima con dei tap.
  final List<HourTotal> hours;

  /// Lunedì … domenica.
  final List<WeekdayAverage> weekdays;

  /// Gli ultimi mesi, dal più vecchio (in corso compreso).
  final List<MonthTotal> months;

  /// La serata record da evidenziare in oro: la stessa del badge.
  final String? recordKey;

  /// Nessun tap nell'intervallo: i grafici sarebbero tutti piatti.
  bool get isEmpty =>
      nights.every((NightTotal n) => n.count == 0) &&
      months.every((MonthTotal m) => m.count == 0);
}

/// Da dove leggere il log per i grafici: il primo mezzogiorno del mese di
/// [kStatsMonthsCount] mesi fa (in corso compreso). Copre i mesi e, di gran
/// lunga, le ultime [kStatsNightsCount] serate.
DateTime statsRangeStart(DateTime now) {
  final DateTime current = windowStartFor(now);
  return DateTime(
    current.year,
    current.month - (kStatsMonthsCount - 1),
    1,
    kDayRolloverHour,
  );
}

/// L'inizio, in ora locale, dell'ora epoch [hour].
DateTime hourStart(int hour) =>
    DateTime.fromMillisecondsSinceEpoch(hour * Duration.millisecondsPerHour);

/// Il netto di ogni serata che ha avuto dei tap, per chiave di finestra.
Map<String, int> nightlyNet(Map<int, int> hourly) {
  final Map<String, int> nights = <String, int>{};
  hourly.forEach((int hour, int net) {
    final String key = dailyWindowKey(hourStart(hour));
    nights[key] = (nights[key] ?? 0) + net;
  });
  return nights;
}

/// La chiave della serata aperta [daysBack] mezzogiorni prima di quella in
/// corso. Indietro col calendario, non a colpi di 24 ore (cambio d'ora).
String _nightKeyBefore(DateTime now, int daysBack) {
  final DateTime start = windowStartFor(now);
  return dailyWindowKey(
    DateTime(start.year, start.month, start.day - daysBack, kDayRolloverHour),
  );
}

/// Le ultime [count] serate, dalla più vecchia; quelle senza tap valgono 0.
List<NightTotal> lastNights(
  Map<String, int> nightly,
  DateTime now, {
  int count = kStatsNightsCount,
}) {
  return <NightTotal>[
    for (int back = count - 1; back >= 0; back--)
      () {
        final String key = _nightKeyBefore(now, back);
        return NightTotal(key: key, count: math.max(0, nightly[key] ?? 0));
      }(),
  ];
}

/// La serata da mostrare ora per ora: quella in corso se ha già dei tap
/// (anche solo correzioni), altrimenti l'ultima che ne ha avuti. Prima
/// dell'apertura del pub "stasera" sarebbe vuota: meglio ieri sera, con la
/// didascalia che lo dice. Senza nessun tap, la serata in corso.
String shownNightKey(Map<String, int> nightly, DateTime now) {
  final String current = dailyWindowKey(now);
  if (nightly.containsKey(current) || nightly.isEmpty) return current;
  final List<String> keys = nightly.keys.toList()..sort();
  return keys.last;
}

/// Le ore della serata [key], dalla prima all'ultima con dei tap, senza
/// buchi in mezzo. Si cammina sulle ore epoch, non sull'ora del giorno: col
/// cambio d'ora di ottobre le due di notte capitano due volte, e devono
/// restare due barre.
List<HourTotal> hoursOfNight(Map<int, int> hourly, String key) {
  final List<int> own = <int>[
    for (final int hour in hourly.keys)
      if (dailyWindowKey(hourStart(hour)) == key) hour,
  ]..sort();
  if (own.isEmpty) return const <HourTotal>[];
  return <HourTotal>[
    for (int hour = own.first; hour <= own.last; hour++)
      HourTotal(start: hourStart(hour), count: math.max(0, hourly[hour] ?? 0)),
  ];
}

/// La media per serata di ogni giorno della settimana, da lunedì a
/// domenica. Il giorno è quello del mezzogiorno di apertura.
///
/// Entrano solo le serate **concluse** con almeno un mad dog netto: quella
/// in corso ([currentKey]) abbasserebbe la media del suo giorno mentre la
/// serata è ancora a metà, e una serata a zero vuol dire pub chiuso — non
/// un giorno fiacco.
List<WeekdayAverage> weekdayAverages(
  Map<String, int> nightly,
  String currentKey,
) {
  final List<int> sums = List<int>.filled(DateTime.daysPerWeek, 0);
  final List<int> counts = List<int>.filled(DateTime.daysPerWeek, 0);
  nightly.forEach((String key, int net) {
    if (key == currentKey || net <= 0) return;
    final int index = windowStartOfKey(key).weekday - DateTime.monday;
    sums[index] += net;
    counts[index]++;
  });
  return <WeekdayAverage>[
    for (int i = 0; i < DateTime.daysPerWeek; i++)
      WeekdayAverage(
        weekday: DateTime.monday + i,
        average: counts[i] == 0 ? 0 : sums[i] / counts[i],
        nights: counts[i],
      ),
  ];
}

/// Gli ultimi [count] mesi, dal più vecchio, compreso quello della serata
/// in corso. Una serata sta nel mese del suo mezzogiorno di apertura.
List<MonthTotal> monthlyTotals(
  Map<String, int> nightly,
  DateTime now, {
  int count = kStatsMonthsCount,
}) {
  final Map<int, int> byMonth = <int, int>{};
  nightly.forEach((String key, int net) {
    final DateTime start = windowStartOfKey(key);
    final int slot = start.year * 12 + start.month - 1;
    byMonth[slot] = (byMonth[slot] ?? 0) + math.max(0, net);
  });
  final DateTime current = windowStartFor(now);
  return <MonthTotal>[
    for (int back = count - 1; back >= 0; back--)
      () {
        final DateTime month = DateTime(current.year, current.month - back);
        return MonthTotal(
          year: month.year,
          month: month.month,
          count: byMonth[month.year * 12 + month.month - 1] ?? 0,
        );
      }(),
  ];
}

/// La serata migliore dell'intervallo, se ce n'è una sopra zero. A parità
/// vince la prima: è lei che ha stabilito il record.
String? bestNightKey(Map<String, int> nightly) {
  String? best;
  int bestCount = 0;
  final List<String> keys = nightly.keys.toList()..sort();
  for (final String key in keys) {
    if (nightly[key]! > bestCount) {
      best = key;
      bestCount = nightly[key]!;
    }
  }
  return best;
}

/// L'indice del valore più alto, se ce n'è uno sopra zero (a parità vince
/// il primo). È la barra da indorare: ora di punta, giorno e mese migliori.
int? peakIndex(List<num> values) {
  int? peak;
  num best = 0;
  for (int i = 0; i < values.length; i++) {
    if (values[i] > best) {
      peak = i;
      best = values[i];
    }
  }
  return peak;
}

/// Mette insieme tutti i grafici a partire dal netto ora per ora.
///
/// [recordKey] è la serata record del badge (il record storico, che può
/// essere più vecchio dei dati letti); senza, vince la migliore trovata.
/// Con [recordKeyKnown] il badge ha l'ultima parola anche quando dice
/// "nessuna serata": è il record impostato a mano, che non ha una serata da
/// indorare, e la migliore del log non è il record.
TapStats buildTapStats(
  Map<int, int> hourly,
  DateTime now, {
  String? recordKey,
  bool recordKeyKnown = false,
  StatsSource source = StatsSource.log,
}) {
  final Map<String, int> nightly = nightlyNet(hourly);
  final String shown = shownNightKey(nightly, now);
  return TapStats(
    source: source,
    nights: lastNights(nightly, now),
    shownNightKey: shown,
    hours: hoursOfNight(hourly, shown),
    weekdays: weekdayAverages(nightly, dailyWindowKey(now)),
    months: monthlyTotals(nightly, now),
    recordKey: recordKeyKnown ? recordKey : recordKey ?? bestNightKey(nightly),
  );
}
