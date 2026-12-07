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

/// La demo web: finché il log non ha tap (o non c'è), grafici coi dati di
/// esempio. Lo decide `buildAppDependencies` (vero solo nel browser) e lo
/// passa come override; la UI non guarda mai `kIsWeb` da sé.
final Provider<bool> statsDemoModeProvider = Provider<bool>((Ref ref) => false);

/// Un errore di lettura resta un errore: niente tentativi automatici, che
/// riempirebbero di timer una videata che mostra già il suo messaggio.
Duration? _noRetry(int retryCount, Object error) => null;

final FutureProvider<TapStats> tapStatsProvider = FutureProvider<TapStats>(
  (Ref ref) async {
    final DateTime now = ref.read(clockProvider)();

    final TapLog log = ref.read(tapLogProvider);
    final bool demoAllowed = ref.read(statsDemoModeProvider);
    TapStats demo() =>
        buildTapStats(sampleHourlyTapNet(now), now, source: StatsSource.demo);

    if (log is NoopTapLog) {
      return demoAllowed ? demo() : const TapStats.unavailable();
    }

    final Map<int, int> hourly = await log.hourlyTapNet(
      statsRangeStart(now),
      // Un'ora di margine: i tap arrivati durante la lettura dell'orologio.
      now.add(const Duration(hours: 1)),
    );
    // Nel browser un log senza tap è la demo vista da un visitatore nuovo,
    // non il tablet del locale: meglio grafici d'esempio che tutti piatti.
    if (demoAllowed && hourly.values.every((int net) => net == 0)) {
      return demo();
    }
    final DailyStatsController? daily = ref.read(dailyStatsControllerProvider);
    return buildTapStats(
      hourly,
      now,
      // La stessa serata record del badge OGGI/RECORD, anche quando non ce
      // n'è una (il record impostato a mano).
      recordKey: daily?.state.bestDayKey,
      recordKeyKnown: daily != null,
    );
  },
  isAutoDispose: true,
  retry: _noRetry,
);
