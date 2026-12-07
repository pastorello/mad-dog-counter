/// Lo storico di partenza del log della versione web.
///
/// Il tablet del locale ha contato per settimane nel browser senza log: il
/// totale c'è, le serate no. Qui si ricostruisce, una volta sola, quello che
/// si può:
///
/// 1. **Subentro dalla cache.** Al primo avvio con un log vuoto, il record
///    di serata e il conteggio di stasera (che le prefs ricordano) diventano
///    tap veri nel log, e un adjust porta la somma del log al totale. Senza
///    questo passo il ricalcolo dal log all'avvio azzererebbe il badge
///    RECORD.
/// 2. **Stima delle serate passate** ([HistoryEstimate], dati in
///    `config.dart`): le serate che il committente ricorda entrano coi loro
///    numeri, il resto del totale si spalma sulle serate libere secondo il
///    peso tipico del giorno della settimana. Si applica una volta per id.
///
/// Il pianificatore è puro (regola d'oro 3): il tempo e lo stato arrivano
/// come argomenti, l'esito è una lista di record. La somma del log dopo
/// l'import torna sempre col totale (regola d'oro 1): fa fede il totale, e
/// un adjust assorbe la differenza.
library;

import '../config.dart';
import '../state/daily_window.dart';
import '../state/tap_stats.dart';
import 'prefs_tap_log.dart';
import 'settings_repository.dart';
import 'tap_log.dart';

/// Le serate passate stimate, come le ha date il committente.
class HistoryEstimate {
  const HistoryEstimate({
    required this.id,
    required this.startKey,
    required this.startValue,
    this.knownNights = const <String, int>{},
  });

  /// Si applica una volta per id: un id nuovo è una stima nuova.
  final String id;

  /// La prima serata contata nel browser (`YYYYMMDD`, chiave di finestra).
  final String startKey;

  /// Il totale impostato a mano quel giorno, prima della serata.
  final int startValue;

  /// Le serate ricordate, chiave di finestra → mad dog netti.
  final Map<String, int> knownNights;
}

/// Divide [total] in parti proporzionali a [weights], con somma esatta
/// (metodo dei resti più grandi; a pari resto vince la prima).
List<int> splitByWeights(int total, List<num> weights) {
  final num sum = weights.fold<num>(0, (num a, num b) => a + b);
  if (total <= 0 || sum <= 0) return List<int>.filled(weights.length, 0);
  final List<double> exact = <double>[
    for (final num w in weights) total * w / sum,
  ];
  final List<int> parts = <int>[for (final double e in exact) e.floor()];
  int left = total - parts.fold<int>(0, (int a, int b) => a + b);
  final List<int> order = List<int>.generate(weights.length, (int i) => i)
    ..sort((int a, int b) {
      final int byRest = (exact[b] - parts[b]).compareTo(exact[a] - parts[a]);
      return byRest != 0 ? byRest : a.compareTo(b);
    });
  for (final int i in order) {
    if (left == 0) break;
    parts[i]++;
    left--;
  }
  return parts;
}

/// [count] tap da +1 sparsi in modo uniforme in `[from, to)`.
List<TapRecord> _spread(int count, DateTime from, DateTime to) {
  if (count <= 0) return const <TapRecord>[];
  final int span = to.difference(from).inMilliseconds;
  return <TapRecord>[
    for (int i = 0; i < count; i++)
      TapRecord(
        id: 0,
        timestamp: from.add(
          Duration(milliseconds: ((i + 0.5) * span / count).floor()),
        ),
        delta: 1,
        type: TapType.tap,
      ),
  ];
}

/// I tap di una serata passata: [count] mad dog distribuiti sulle ore
/// tipiche ([kHistoryEstimateFirstHour], [kHistoryEstimateHourWeights]).
List<TapRecord> nightTaps(String key, int count) {
  final DateTime noon = windowStartOfKey(key);
  final List<int> perHour = splitByWeights(count, kHistoryEstimateHourWeights);
  return <TapRecord>[
    for (int i = 0; i < perHour.length; i++)
      ..._spread(
        perHour[i],
        DateTime(
          noon.year,
          noon.month,
          noon.day,
          kHistoryEstimateFirstHour + i,
        ),
        DateTime(
          noon.year,
          noon.month,
          noon.day,
          kHistoryEstimateFirstHour + i + 1,
        ),
      ),
  ];
}

/// Le chiavi delle serate da [startKey] fino a quella prima di [currentKey].
List<String> _nightsBetween(String startKey, String currentKey) {
  final List<String> keys = <String>[];
  for (
    DateTime noon = windowStartOfKey(startKey);
    dailyWindowKey(noon).compareTo(currentKey) < 0;
    noon = DateTime(noon.year, noon.month, noon.day + 1, kDayRolloverHour)
  ) {
    keys.add(dailyWindowKey(noon));
  }
  return keys;
}

/// I record da aggiungere al log. Vuoto se non c'è niente da fare.
///
/// - [logIsEmpty], [logSum], [loggedNights]: lo stato del log adesso
///   ([loggedNights] è il netto dei soli tap per serata, come [nightlyNet]).
/// - [cachedBestKey]/[cachedBestCount]: il record delle serate chiuse
///   secondo le prefs; [cachedTodayKey]/[cachedTodayCount]: il conteggio
///   della finestra salvata. Diventano tap solo se il log è vuoto; il
///   record fa anche da tetto alle serate stimate.
/// - [estimate]: la stima da applicare, o null se è già applicata.
List<TapRecord> planHistorySeed({
  required DateTime now,
  required int total,
  required bool logIsEmpty,
  required int logSum,
  required Map<String, int> loggedNights,
  String? cachedBestKey,
  int? cachedBestCount,
  String? cachedTodayKey,
  int cachedTodayCount = 0,
  HistoryEstimate? estimate,
}) {
  final String currentKey = dailyWindowKey(now);
  final Map<String, int> nights = <String, int>{};
  int tonight = 0;

  if (logIsEmpty) {
    if (cachedBestKey != null &&
        (cachedBestCount ?? 0) > 0 &&
        cachedBestKey.compareTo(currentKey) < 0) {
      nights[cachedBestKey] = cachedBestCount!;
    }
    if (cachedTodayKey == currentKey && cachedTodayCount > 0) {
      tonight = cachedTodayCount;
    }
  }

  if (estimate != null && estimate.startKey.compareTo(currentKey) < 0) {
    bool taken(String key) =>
        nights.containsKey(key) || (loggedNights[key] ?? 0) != 0;

    estimate.knownNights.forEach((String key, int count) {
      if (count > 0 &&
          key.compareTo(estimate.startKey) >= 0 &&
          key.compareTo(currentKey) < 0 &&
          !taken(key)) {
        nights[key] = count;
      }
    });

    int counted = tonight;
    loggedNights.forEach((String key, int net) {
      if (key.compareTo(estimate.startKey) >= 0) counted += net;
    });
    for (final int n in nights.values) {
      counted += n;
    }
    final int remaining = total - estimate.startValue - counted;

    final List<String> free = <String>[
      for (final String key in _nightsBetween(estimate.startKey, currentKey))
        if (!taken(key) && _weekdayWeight(key) > 0) key,
    ];
    final List<int> parts = splitByWeights(remaining, <num>[
      for (final String key in free) _weekdayWeight(key),
    ]);
    // Una serata stimata non può battere il record vero: il di più resta
    // nell'adjust, non diventa una serata inventata da festeggiare.
    final int? cap = (cachedBestCount ?? 0) > 0 ? cachedBestCount! - 1 : null;
    for (int i = 0; i < free.length; i++) {
      final int part = cap == null || parts[i] <= cap ? parts[i] : cap;
      if (part > 0) nights[free[i]] = part;
    }
  }

  final List<TapRecord> taps = <TapRecord>[
    for (final String key in nights.keys.toList()..sort())
      ...nightTaps(key, nights[key]!),
    // Stasera: dall'apertura della finestra a prima della finestra del
    // tilt, così il riavvio non lo fa scattare con tap ricostruiti.
    ...() {
      final DateTime open = windowStartFor(now);
      final DateTime beforeTilt = now.subtract(kTiltWindow);
      return _spread(
        tonight,
        open,
        beforeTilt.isAfter(open) ? beforeTilt : open.add(_oneMinute),
      );
    }(),
  ];

  if (taps.isEmpty && !(logIsEmpty && total != 0)) return const <TapRecord>[];

  final int added = taps.length; // tutti +1
  final int adjust = total - logSum - added;
  if (adjust == 0) return taps;

  final DateTime adjustAt = estimate != null
      ? windowStartOfKey(estimate.startKey)
      : taps.isEmpty
      ? now
      : taps
            .map((TapRecord t) => t.timestamp)
            .reduce((DateTime a, DateTime b) => a.isBefore(b) ? a : b)
            .subtract(_oneMinute);
  return <TapRecord>[
    TapRecord(id: 0, timestamp: adjustAt, delta: adjust, type: TapType.adjust),
    ...taps,
  ];
}

const Duration _oneMinute = Duration(minutes: 1);

num _weekdayWeight(String key) =>
    kHistoryEstimateWeekdayWeights[windowStartOfKey(key).weekday -
        DateTime.monday];

/// Applica subentro e stima, se servono. Mai un'eccezione: se qualcosa va
/// storto il log resta com'era e l'app conta lo stesso (regola d'oro 2).
Future<void> seedHistoryIfNeeded({
  required TapLog log,
  required SettingsRepository settings,
  required int total,
  required DateTime now,
  HistoryEstimate? estimate,
}) async {
  if (log is! HistoryImportableLog) return;
  try {
    final bool logIsEmpty = (await log.recent(limit: 1)).isEmpty;
    final HistoryEstimate? pending =
        estimate != null && settings.historyEstimateId != estimate.id
        ? estimate
        : null;
    if (!logIsEmpty && pending == null) return;

    final List<TapRecord> plan = planHistorySeed(
      now: now,
      total: total,
      logIsEmpty: logIsEmpty,
      logSum: await log.sumOfDeltas(),
      loggedNights: nightlyNet(
        await log.hourlyTapNet(
          DateTime.fromMillisecondsSinceEpoch(0),
          now.add(const Duration(days: 1)),
        ),
      ),
      // Le prefs di prima della v5.1 hanno solo il record al picco.
      cachedBestKey: settings.priorBestKey ?? settings.legacyBestDayKey,
      cachedBestCount: settings.priorBestCount ?? settings.legacyBestDayCount,
      cachedTodayKey: settings.dailyWindowKey,
      cachedTodayCount: settings.dailyCount,
      estimate: pending,
    );
    final bool ok = await log.importRecords(plan);
    if (ok && pending != null) {
      await settings.setHistoryEstimateId(pending.id);
    }
  } catch (_) {
    // Niente storico ricostruito: i grafici partiranno da stasera.
  }
}
