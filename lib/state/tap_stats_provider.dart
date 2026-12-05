/// I dati dei grafici dell'andamento, per la UI (v5).
///
/// Si leggono solo quando la videata è aperta (autoDispose) e mai sul
/// percorso di un tap: il pannello impostazioni, che la contiene, già
/// sospende il conteggio. La query gira sul thread nativo di sqflite.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/tap_log.dart';
import 'counter_provider.dart';
import 'daily_stats_provider.dart';
import 'tap_stats.dart';
import 'tap_stats_sample.dart';

/// La demo web: niente log, grafici coi dati di esempio. Lo decide
/// `buildAppDependencies` (web + log muto) e lo passa come override; la UI
/// non guarda mai `kIsWeb` da sé.
final Provider<bool> statsDemoModeProvider = Provider<bool>((Ref ref) => false);

/// Un errore di lettura resta un errore: niente tentativi automatici, che
/// riempirebbero di timer una videata che mostra già il suo messaggio.
Duration? _noRetry(int retryCount, Object error) => null;

final FutureProvider<TapStats> tapStatsProvider = FutureProvider<TapStats>(
  (Ref ref) async {
    final DateTime now = ref.read(clockProvider)();

    if (ref.read(statsDemoModeProvider)) {
      return buildTapStats(
        sampleHourlyTapNet(now),
        now,
        source: StatsSource.demo,
      );
    }

    final TapLog log = ref.read(tapLogProvider);
    if (log is NoopTapLog) return const TapStats.unavailable();

    final Map<int, int> hourly = await log.hourlyTapNet(
      statsRangeStart(now),
      // Un'ora di margine: i tap arrivati durante la lettura dell'orologio.
      now.add(const Duration(hours: 1)),
    );
    return buildTapStats(
      hourly,
      now,
      // La stessa serata record del badge OGGI/RECORD.
      recordKey: ref.read(dailyStatsControllerProvider)?.state.bestDayKey,
    );
  },
  isAutoDispose: true,
  retry: _noRetry,
);
