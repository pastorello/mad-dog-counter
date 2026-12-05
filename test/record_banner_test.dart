import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mad_dog_counter/config.dart';
import 'package:mad_dog_counter/data/counter_repository.dart';
import 'package:mad_dog_counter/data/settings_repository.dart';
import 'package:mad_dog_counter/data/tap_log.dart';
import 'package:mad_dog_counter/state/counter_provider.dart';
import 'package:mad_dog_counter/state/daily_stats_provider.dart';
import 'package:mad_dog_counter/ui/counter_screen.dart';
import 'package:mad_dog_counter/ui/effects/record_banner.dart';
import 'package:mad_dog_counter/ui/widgets/daily_stats_badge.dart';
import 'package:mad_dog_counter/ui/widgets/header_title.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// RECORD — Let's celebrate! (v5): la festa del record dura un minuto, prima
/// a tutto schermo e poi in una fascia in alto, e non ferma mai il conteggio.
class _Clock {
  DateTime _now = DateTime(2026, 12, 5, 21);
  DateTime call() => _now;
  void advance(Duration d) => _now = _now.add(d);
}

class _InertTimer implements Timer {
  const _InertTimer();

  @override
  void cancel() {}

  @override
  bool get isActive => false;

  @override
  int get tick => 0;
}

Timer _noSchedule(Duration _, void Function() _) => const _InertTimer();

/// Il tablet di produzione: 1920×1200 fisici, 1280×800 logici.
const Size _tabletPhysical = Size(1920, 1200);
const double _tabletRatio = 1.5;

/// Presa + ritirata: da qui in poi la scritta è ferma nella fascia.
final Duration _settled =
    kRecordBannerTakeoverDuration + kRecordBannerRetreatDuration;

void main() {
  Future<({LocalCounterRepository repo, _Clock clock})> pumpApp(
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = _tabletPhysical;
    tester.view.devicePixelRatio = _tabletRatio;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues(<String, Object>{
      kPrefsCounterTotal: 0,
    });
    final LocalCounterRepository repo = await LocalCounterRepository.open();
    final SettingsRepository settings = await SettingsRepository.open();
    final _Clock clock = _Clock();
    final DailyStatsController daily = DailyStatsController(
      settings: settings,
      log: const NoopTapLog(),
      clock: clock.call,
      scheduler: _noSchedule,
    );
    await daily.init();
    addTearDown(daily.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          counterRepositoryProvider.overrideWithValue(repo),
          settingsRepositoryProvider.overrideWithValue(settings),
          clockProvider.overrideWithValue(clock.call),
          dailyStatsControllerProvider.overrideWithValue(daily),
        ],
        child: const MaterialApp(home: CounterScreen()),
      ),
    );
    await tester.pump();
    return (repo: repo, clock: clock);
  }

  Size screenOf(WidgetTester tester) =>
      tester.view.physicalSize / tester.view.devicePixelRatio;

  Future<void> tapIncrement(
    WidgetTester tester,
    _Clock clock, [
    int times = 1,
  ]) async {
    final Size size = screenOf(tester);
    for (int i = 0; i < times; i++) {
      clock.advance(kTapDebounce * 2);
      await tester.tapAt(Offset(size.width * 0.8, size.height / 2));
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  final Finder title = find.text(kRecordBannerTitle);
  final Finder subtitle = find.text(kRecordBannerSubtitle);

  group('la scena', () {
    testWidgets('il primo record mette in scena la scritta', (
      WidgetTester tester,
    ) async {
      final r = await pumpApp(tester);
      expect(find.byType(RecordBanner), findsNothing);

      // Il primo giorno il primo mad dog è già un record.
      await tapIncrement(tester, r.clock);
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(RecordBanner), findsOneWidget);
      expect(title, findsOneWidget);
      expect(subtitle, findsOneWidget);
    });

    testWidgets('i tap contano durante la presa e nella fascia', (
      WidgetTester tester,
    ) async {
      final r = await pumpApp(tester);
      await tapIncrement(tester, r.clock);

      // Durante la presa a tutto schermo.
      await tester.pump(const Duration(seconds: 2));
      await tapIncrement(tester, r.clock, 3);
      expect(r.repo.total, 4);

      // Nella fascia.
      await tester.pump(_settled);
      expect(find.byType(RecordBanner), findsOneWidget);
      await tapIncrement(tester, r.clock, 2);
      expect(r.repo.total, 6);
    });

    testWidgets('nella fascia sta tra il badge e il numerone', (
      WidgetTester tester,
    ) async {
      final r = await pumpApp(tester);
      await tapIncrement(tester, r.clock);
      await tester.pump(_settled + const Duration(milliseconds: 100));

      final Rect band = recordBandRect(screenOf(tester));
      final Rect words = tester.getRect(title);
      expect(words.top, greaterThanOrEqualTo(band.top - 0.5));
      expect(words.bottom, lessThanOrEqualTo(band.bottom + 0.5));

      final Rect badge = tester.getRect(find.byType(DailyStatsBadge));
      expect(
        words.top,
        greaterThanOrEqualTo(badge.bottom),
        reason: 'il badge OGGI/RECORD resta leggibile',
      );
    });

    testWidgets(
      'l animazione si ferma: la fascia non ridisegna per un minuto',
      (WidgetTester tester) async {
        final r = await pumpApp(tester);
        await tapIncrement(tester, r.clock);

        // pumpAndSettle termina solo se niente gira più in loop.
        await tester.pumpAndSettle();
        expect(title, findsOneWidget, reason: 'il minuto non è finito');
      },
    );

    testWidgets('dopo un minuto se ne va e torna l intestazione', (
      WidgetTester tester,
    ) async {
      final r = await pumpApp(tester);
      await tapIncrement(tester, r.clock);
      await tester.pump(const Duration(seconds: 1));

      AnimatedOpacity header() => tester.widget<AnimatedOpacity>(
        find.descendant(
          of: find.byType(HeaderTitle),
          matching: find.byType(AnimatedOpacity),
        ),
      );
      expect(header().opacity, 0, reason: 'la fascia alta è della festa');

      await tester.pump(kRecordBannerDuration);
      await tester.pumpAndSettle();
      expect(find.byType(RecordBanner), findsNothing);
      expect(header().opacity, 1);
    });

    testWidgets('con la combo in corso la fascia si fa da parte', (
      WidgetTester tester,
    ) async {
      final r = await pumpApp(tester);
      await tapIncrement(tester, r.clock);
      await tester.pumpAndSettle();

      double wordsOpacity() => tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(of: title, matching: find.byType(AnimatedOpacity))
                .first,
          )
          .opacity;
      expect(wordsOpacity(), 1);

      await tapIncrement(tester, r.clock, kComboMinCount);
      await tester.pump();
      expect(wordsOpacity(), kRecordBannerComboDimOpacity);

      // La combo scade: la scritta torna piena.
      await tester.pump(kComboWindow + const Duration(milliseconds: 50));
      await tester.pump();
      expect(wordsOpacity(), 1);
    });
  });

  group('vie d uscita', () {
    testWidgets('il panico resta raggiungibile e spegne la festa', (
      WidgetTester tester,
    ) async {
      final r = await pumpApp(tester);
      await tapIncrement(tester, r.clock);
      await tester.pump(const Duration(seconds: 1));
      expect(r.repo.total, 1);

      final Size size = screenOf(tester);
      await tester.tapAt(Offset(size.width - 20, 20));
      await tester.pump();
      expect(r.repo.total, 1, reason: 'il panico non conta');

      await tester.pump(kRecordBannerFadeOutDuration + kPanicBlastDuration);
      await tester.pumpAndSettle();
      expect(find.byType(RecordBanner), findsNothing);
    });
  });

  group('geometria', () {
    for (final Size screen in const <Size>[Size(1280, 800), Size(1920, 1200)]) {
      test('fascia sotto il badge e sopra il numerone a $screen', () {
        final Rect band = recordBandRect(screen);
        expect(band.top, greaterThanOrEqualTo(kBadgeTop + kBadgeTextSize));
        // Il numerone, quando è limitato dall'altezza, parte da qui; se è
        // limitato dalla larghezza è più piccolo e parte più in basso.
        final double numberTop =
            screen.height * (1 - kBigNumberHeightFraction) / 2;
        expect(band.bottom, lessThanOrEqualTo(numberTop));
        expect(band.height, greaterThan(100), reason: 'bella grossa');
      });

      test('la presa copre il centro dello schermo a $screen', () {
        final Rect takeover = recordTakeoverRect(screen);
        expect(takeover.contains(screen.center(Offset.zero)), isTrue);
        expect(takeover.height, greaterThan(screen.height * 0.8));
      });
    }

    test('la ritirata parte dopo la presa e arriva a 1', () {
      expect(recordRetreatProgress(Duration.zero), 0);
      expect(recordRetreatProgress(kRecordBannerTakeoverDuration), 0);
      expect(recordRetreatProgress(_settled), 1);
      expect(recordRetreatProgress(kRecordBannerDuration), 1);

      double last = 0;
      for (int ms = 0; ms <= _settled.inMilliseconds; ms += 50) {
        final double p = recordRetreatProgress(Duration(milliseconds: ms));
        expect(p, greaterThanOrEqualTo(last));
        last = p;
      }
    });
  });
}
