/// La videata dell'andamento: i grafici dei mad dog (v5).
///
/// Si apre dal pannello impostazioni (voce «Andamento») e ne prende il
/// posto a tutto schermo: il grafico vuole larghezza. Il pannello resta
/// aperto sotto, quindi il conteggio resta sospeso come per tutto il
/// pannello; «Indietro» riporta alle impostazioni.
///
/// Quattro grafici, chiesti dal committente: le ultime serate, la serata
/// ora per ora, la media per giorno della settimana, i mesi.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config.dart';
import '../state/counter_provider.dart';
import '../state/daily_window.dart';
import '../state/tap_stats.dart';
import '../state/tap_stats_provider.dart';
import 'widgets/bar_chart.dart';

/// I quattro grafici, nell'ordine dei bottoni.
enum StatsChart { nights, tonight, weekdays, months }

class StatsView extends ConsumerStatefulWidget {
  const StatsView({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<StatsView> createState() => _StatsViewState();
}

class _StatsViewState extends ConsumerState<StatsView> {
  StatsChart _chart = StatsChart.nights;

  static String _labelFor(StatsChart chart) => switch (chart) {
    StatsChart.nights => kStatsTabNights,
    StatsChart.tonight => kStatsTabTonight,
    StatsChart.weekdays => kStatsTabWeekdays,
    StatsChart.months => kStatsTabMonths,
  };

  @override
  Widget build(BuildContext context) {
    final AsyncValue<TapStats> stats = ref.watch(tapStatsProvider);
    final bool demo = stats.value?.source == StatsSource.demo;

    return Padding(
      padding: const EdgeInsets.all(kStatsPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Titolo e chip DEMO vanno a capo se lo schermo è stretto (la demo
          // web si guarda anche da finestre piccole): «Indietro» non deve
          // mai finire fuori.
          Row(
            children: <Widget>[
              Expanded(
                child: Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    const Text(
                      kStatsTitle,
                      style: TextStyle(
                        fontSize: kStatsTitleSize,
                        fontWeight: FontWeight.w800,
                        color: kTextColor,
                        letterSpacing: 1.5,
                      ),
                    ),
                    if (demo) const _DemoBadge(),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              OutlinedButton(
                onPressed: widget.onBack,
                style: OutlinedButton.styleFrom(
                  foregroundColor: kTextColor,
                  side: const BorderSide(color: kSurfaceNavy),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
                ),
                child: const Text(kStatsBack, style: TextStyle(fontSize: 18)),
              ),
            ],
          ),
          if (demo) ...<Widget>[
            const SizedBox(height: 6),
            const Text(
              kStatsDemoNotice,
              style: TextStyle(
                fontSize: kStatsNoteSize,
                color: kCelebrationGold,
              ),
            ),
          ],
          SizedBox(height: demo ? 12 : 20),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final StatsChart chart in StatsChart.values)
                chart == _chart
                    ? FilledButton(
                        onPressed: () {},
                        child: Text(_labelFor(chart)),
                      )
                    : OutlinedButton(
                        onPressed: () => setState(() => _chart = chart),
                        child: Text(_labelFor(chart)),
                      ),
            ],
          ),
          const SizedBox(height: 24),
          Expanded(
            child: stats.when(
              loading: () => const _Message(kStatsLoading),
              error: (Object _, StackTrace _) => const _Message(kStatsError),
              data: (TapStats value) => _body(value),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(TapStats stats) {
    if (stats.source == StatsSource.unavailable) {
      return const _Message(kStatsUnavailable);
    }
    if (stats.isEmpty) return const _Message(kStatsEmpty);

    final DateTime now = ref.read(clockProvider)();
    final _ChartContent content = switch (_chart) {
      StatsChart.nights => _nights(stats),
      StatsChart.tonight => _tonight(stats, now),
      StatsChart.weekdays => _weekdays(stats),
      StatsChart.months => _months(stats),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          content.caption,
          style: const TextStyle(
            fontFamily: kBrandFont,
            fontWeight: FontWeight.w700,
            fontSize: kStatsCaptionSize,
            color: kTextColor,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          content.note ?? '',
          style: const TextStyle(
            fontFamily: kBrandFont,
            fontWeight: FontWeight.w700,
            fontSize: kStatsNoteSize,
            color: kCelebrationGold,
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: content.bars.isEmpty
              ? const _Message(kStatsNoNight)
              : BarChart(bars: content.bars),
        ),
      ],
    );
  }

  _ChartContent _nights(TapStats stats) {
    // In oro la serata record, se è tra quelle mostrate; se è più vecchia,
    // la migliore del periodo, come negli altri grafici.
    final int record = stats.nights.indexWhere(
      (NightTotal night) => night.key == stats.recordKey && night.count > 0,
    );
    final int? gold = record >= 0
        ? record
        : peakIndex(<num>[
            for (final NightTotal night in stats.nights) night.count,
          ]);
    return _ChartContent(
      caption: kStatsCaptionNights,
      note: gold == null
          ? null
          : record >= 0
          ? kStatsNoteRecord
          : kStatsNoteBestNight.replaceAll(
              '{d}',
              _nightName(stats.nights[gold].key),
            ),
      bars: <BarDatum>[
        for (int i = 0; i < stats.nights.length; i++)
          BarDatum(
            label:
                '${stats.nights[i].start.day}/${stats.nights[i].start.month}',
            value: stats.nights[i].count,
            highlight: i == gold,
          ),
      ],
    );
  }

  _ChartContent _tonight(TapStats stats, DateTime now) {
    final int? peak = peakIndex(<num>[
      for (final HourTotal hour in stats.hours) hour.count,
    ]);
    final String? key = stats.shownNightKey;
    final String caption = key == null || key == dailyWindowKey(now)
        ? kStatsCaptionTonight
        : kStatsCaptionLastNight.replaceAll('{d}', _nightName(key));
    return _ChartContent(
      caption: caption,
      note: peak == null
          ? null
          : kStatsNotePeakHour.replaceAll(
              '{d}',
              '${_twoDigits(stats.hours[peak].start.hour)}:00',
            ),
      bars: <BarDatum>[
        for (int i = 0; i < stats.hours.length; i++)
          BarDatum(
            label: _twoDigits(stats.hours[i].start.hour),
            value: stats.hours[i].count,
            highlight: i == peak,
          ),
      ],
    );
  }

  _ChartContent _weekdays(TapStats stats) {
    final int? peak = peakIndex(<num>[
      for (final WeekdayAverage day in stats.weekdays) day.average,
    ]);
    return _ChartContent(
      caption: kStatsCaptionWeekdays,
      note: peak == null
          ? null
          : kStatsNoteBestWeekday.replaceAll(
              '{d}',
              kStatsWeekdayLong[stats.weekdays[peak].weekday - DateTime.monday],
            ),
      bars: <BarDatum>[
        for (int i = 0; i < stats.weekdays.length; i++)
          BarDatum(
            label:
                kStatsWeekdayShort[stats.weekdays[i].weekday - DateTime.monday],
            value: stats.weekdays[i].average,
            highlight: i == peak,
          ),
      ],
    );
  }

  _ChartContent _months(TapStats stats) {
    final int? peak = peakIndex(<num>[
      for (final MonthTotal month in stats.months) month.count,
    ]);
    return _ChartContent(
      caption: kStatsCaptionMonths,
      note: peak == null
          ? null
          : kStatsNoteBestMonth.replaceAll(
              '{d}',
              '${kStatsMonthShort[stats.months[peak].month - 1]} '
                  '${stats.months[peak].year}',
            ),
      bars: <BarDatum>[
        for (int i = 0; i < stats.months.length; i++)
          BarDatum(
            label: kStatsMonthShort[stats.months[i].month - 1],
            value: stats.months[i].count,
            highlight: i == peak,
          ),
      ],
    );
  }

  /// «sabato 5/12»: il giorno del mezzogiorno che ha aperto la serata.
  static String _nightName(String key) {
    final DateTime start = windowStartOfKey(key);
    return '${kStatsWeekdayLong[start.weekday - DateTime.monday]} '
        '${start.day}/${start.month}';
  }

  static String _twoDigits(int value) => value.toString().padLeft(2, '0');
}

class _ChartContent {
  const _ChartContent({required this.caption, required this.bars, this.note});

  final String caption;
  final String? note;
  final List<BarDatum> bars;
}

/// L'etichetta che dice che i numeri sono finti: nella demo web non deve
/// mai esserci dubbio.
class _DemoBadge extends StatelessWidget {
  const _DemoBadge();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: kCelebrationGold, width: 2),
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          kStatsDemoBadge,
          style: TextStyle(
            fontFamily: kBrandFont,
            fontWeight: FontWeight.w700,
            fontSize: kStatsNoteSize,
            color: kCelebrationGold,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: kTextColor, fontSize: 20),
      ),
    );
  }
}
