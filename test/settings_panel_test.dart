import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mad_dog_counter/audio/sound_manager.dart';
import 'package:mad_dog_counter/config.dart';
import 'package:mad_dog_counter/data/counter_repository.dart';
import 'package:mad_dog_counter/data/prefs_tap_log.dart';
import 'package:mad_dog_counter/data/settings_repository.dart';
import 'package:mad_dog_counter/data/tap_log.dart';
import 'package:mad_dog_counter/state/counter_provider.dart';
import 'package:mad_dog_counter/state/tap_stats_provider.dart';
import 'package:mad_dog_counter/ui/counter_screen.dart';
import 'package:mad_dog_counter/ui/settings_panel.dart';
import 'package:mad_dog_counter/ui/stats_view.dart';
import 'package:mad_dog_counter/ui/widgets/bar_chart.dart';
import 'package:mad_dog_counter/ui/widgets/panic_button.dart';
import 'package:mad_dog_counter/ui/widgets/settings_gear.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Clock {
  DateTime _now = DateTime(2026);
  DateTime call() => _now;
  void advance(Duration d) => _now = _now.add(d);
}

class _SpySounds implements SoundManager {
  @override
  bool enabled = kSoundEnabledDefault;

  @override
  Future<void> preload() async {}

  @override
  void play(String asset, {double rate = 1.0}) {}

  @override
  void stopAll() {}

  @override
  Future<void> dispose() async {}
}

/// Un log finto che risponde solo alla query dei grafici: niente sqflite
/// vero dentro ai widget test (il suo I/O non avanza nel tempo finto).
class _ChartLog implements TapLog {
  _ChartLog(this.byTime);

  final Map<DateTime, int> byTime;

  @override
  Future<Map<int, int>> hourlyTapNet(DateTime start, DateTime end) async =>
      <int, int>{
        for (final MapEntry<DateTime, int> e in byTime.entries)
          e.key.millisecondsSinceEpoch ~/ Duration.millisecondsPerHour: e.value,
      };

  @override
  Future<void> record(int delta, {TapType type = TapType.tap}) async {}

  @override
  Future<List<TapRecord>> recent({int limit = 100}) async =>
      const <TapRecord>[];

  @override
  Future<int> sumOfDeltas() async => 0;

  @override
  Future<List<TapRecord>> dumpAll() async => const <TapRecord>[];

  @override
  Future<int> sumOfTapDeltasBetween(DateTime start, DateTime end) async => 0;

  @override
  Future<List<DateTime>> incrementTimestampsSince(DateTime since) async =>
      const <DateTime>[];

  @override
  Future<void> close() async {}
}

Future<({LocalCounterRepository repo, _Clock clock, _SpySounds sounds})>
pumpApp(
  WidgetTester tester, {
  int total = 100,
  TapLog? log,
  bool demo = false,
  List<Override> extra = const <Override>[],
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    kPrefsCounterTotal: total,
  });
  final LocalCounterRepository repo = await LocalCounterRepository.open();
  final SettingsRepository settings = await SettingsRepository.open();
  final _Clock clock = _Clock();
  final _SpySounds sounds = _SpySounds();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        counterRepositoryProvider.overrideWithValue(repo),
        settingsRepositoryProvider.overrideWithValue(settings),
        soundManagerProvider.overrideWithValue(sounds),
        clockProvider.overrideWithValue(clock.call),
        if (log != null) tapLogProvider.overrideWithValue(log),
        if (demo) statsDemoModeProvider.overrideWithValue(true),
        ...extra,
      ],
      child: const MaterialApp(home: CounterScreen()),
    ),
  );
  await tester.pump();
  return (repo: repo, clock: clock, sounds: sounds);
}

/// Tiene premuto l'ingranaggio per la durata data.
Future<void> holdGear(WidgetTester tester, Duration duration) async {
  final TestGesture gesture = await tester.startGesture(
    tester.getCenter(find.byType(SettingsGear)),
  );
  await tester.pump(duration);
  await gesture.up();
  await tester.pump();
}

void main() {
  group('apertura', () {
    testWidgets('un tap semplice non apre niente', (WidgetTester tester) async {
      await pumpApp(tester);

      await tester.tap(find.byType(SettingsGear));
      await tester.pump();

      expect(find.byType(SettingsPanel), findsNothing);
    });

    testWidgets('una pressione breve non basta', (WidgetTester tester) async {
      await pumpApp(tester);

      await holdGear(tester, kSettingsLongPress - const Duration(seconds: 1));

      expect(find.byType(SettingsPanel), findsNothing);
    });

    testWidgets('la pressione lunga apre il pannello', (
      WidgetTester tester,
    ) async {
      await pumpApp(tester);

      await holdGear(tester, kSettingsLongPress);
      await tester.pumpAndSettle();

      expect(find.byType(SettingsPanel), findsOneWidget);
      expect(find.text(kSettingsTitle), findsOneWidget);
    });

    testWidgets('il tap sull ingranaggio non conta come incremento', (
      WidgetTester tester,
    ) async {
      final r = await pumpApp(tester, total: 100);

      await tester.tap(find.byType(SettingsGear));
      await tester.pump();

      expect(r.repo.total, 100);
    });
  });

  group('mentre e aperto', () {
    testWidgets('i tap sul contatore sono disabilitati', (
      WidgetTester tester,
    ) async {
      final r = await pumpApp(tester, total: 100);
      await holdGear(tester, kSettingsLongPress);
      await tester.pumpAndSettle();

      final Size size = tester.view.physicalSize / tester.view.devicePixelRatio;
      await tester.tapAt(Offset(size.width * 0.8, size.height / 2));
      await tester.pump();

      expect(r.repo.total, 100, reason: 'il pannello copre le zone di tap');
    });

    testWidgets('gli effetti si fermano senza esplosione', (
      WidgetTester tester,
    ) async {
      await pumpApp(tester);
      await holdGear(tester, kSettingsLongPress);
      await tester.pumpAndSettle();

      expect(
        find.byType(PanicBlast),
        findsNothing,
        reason: 'e un killAll silenzioso, non il pulsante panico',
      );
    });
  });

  group('imposta contatore', () {
    Future<void> openAndType(WidgetTester tester, String value) async {
      await holdGear(tester, kSettingsLongPress);
      await tester.pumpAndSettle();
      // Il primo TextField del pannello: "Imposta contatore" (il secondo è
      // il messaggio del tilt).
      await tester.enterText(find.byType(TextField).first, value);
      await tester.tap(find.text(kSettingsApply));
      await tester.pumpAndSettle();
    }

    testWidgets('mostra vecchio → nuovo prima di applicare', (
      WidgetTester tester,
    ) async {
      final r = await pumpApp(tester, total: 100);
      await openAndType(tester, '239338');

      expect(find.text('100 → 239338'), findsOneWidget);
      expect(
        r.repo.total,
        100,
        reason: 'niente e cambiato finche non si conferma',
      );
    });

    testWidgets('la conferma applica il nuovo totale', (
      WidgetTester tester,
    ) async {
      final r = await pumpApp(tester, total: 100);
      await openAndType(tester, '239338');

      await tester.tap(find.text(kSettingsConfirm));
      await tester.pumpAndSettle();

      expect(r.repo.total, 239338);
    });

    testWidgets('annulla non tocca il totale', (WidgetTester tester) async {
      final r = await pumpApp(tester, total: 100);
      await openAndType(tester, '239338');

      await tester.tap(find.text(kSettingsCancel));
      await tester.pumpAndSettle();

      expect(r.repo.total, 100);
      expect(find.text('100 → 239338'), findsNothing);
    });

    testWidgets('un valore fuori scala viene rifiutato', (
      WidgetTester tester,
    ) async {
      final r = await pumpApp(tester, total: 100);
      await openAndType(tester, '999999999999');

      expect(find.text(kSettingsInvalidNumber), findsOneWidget);
      expect(r.repo.total, 100);
    });

    testWidgets('un campo vuoto viene rifiutato', (WidgetTester tester) async {
      final r = await pumpApp(tester, total: 100);
      await openAndType(tester, '');

      expect(find.text(kSettingsInvalidNumber), findsOneWidget);
      expect(r.repo.total, 100);
    });
  });

  group('audio', () {
    testWidgets('l interruttore ha effetto subito sul SoundManager', (
      WidgetTester tester,
    ) async {
      final r = await pumpApp(tester);
      await holdGear(tester, kSettingsLongPress);
      await tester.pumpAndSettle();

      expect(r.sounds.enabled, isTrue);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(r.sounds.enabled, isFalse);
    });

    testWidgets('la scelta finisce nelle preferenze', (
      WidgetTester tester,
    ) async {
      await pumpApp(tester);
      await holdGear(tester, kSettingsLongPress);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(kPrefsSoundEnabled), isFalse);
    });
  });

  group('minuti di idle', () {
    testWidgets('parte dal default e si puo alzare', (
      WidgetTester tester,
    ) async {
      await pumpApp(tester);
      await holdGear(tester, kSettingsLongPress);
      await tester.pumpAndSettle();

      expect(find.text('$kIdleMinutesDefault'), findsOneWidget);

      // Il primo stepper del pannello è quello dell'idle (poi soglia e
      // durata del tilt).
      await tester.tap(find.byIcon(Icons.add_circle_outline).first);
      await tester.pumpAndSettle();

      expect(find.text('${kIdleMinutesDefault + 1}'), findsOneWidget);
    });
  });

  group('chiusura', () {
    testWidgets('Chiudi e l unica uscita e restituisce il contatore', (
      WidgetTester tester,
    ) async {
      final r = await pumpApp(tester, total: 100);
      await holdGear(tester, kSettingsLongPress);
      await tester.pumpAndSettle();

      // Col pannello cresciuto (voci tilt e Ciommo), sullo schermo piccolo
      // dei test il Chiudi sta sotto la piega: va portato in vista.
      await tester.ensureVisible(find.text(kSettingsClose));
      await tester.pumpAndSettle();
      await tester.tap(find.text(kSettingsClose));
      await tester.pumpAndSettle();

      expect(find.byType(SettingsPanel), findsNothing);

      final Size size = tester.view.physicalSize / tester.view.devicePixelRatio;
      await tester.tapAt(Offset(size.width * 0.8, size.height / 2));
      await tester.pumpAndSettle();

      expect(
        r.repo.total,
        101,
        reason: 'il primo tap dopo la chiusura non deve essere scartato',
      );
    });
  });

  group('voci del tilt', () {
    testWidgets('soglia e durata ci sono e si regolano a passi di 10', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpApp(tester);
      await holdGear(tester, kSettingsLongPress);
      await tester.pumpAndSettle();

      expect(find.text(kSettingsTiltThresholdLabel), findsOneWidget);
      expect(find.text(kSettingsTiltDurationLabel), findsOneWidget);
      expect(find.text('$kTiltThresholdDefault'), findsOneWidget);
      expect(find.text('$kTiltDurationSecondsDefault'), findsOneWidget);

      // I bottoni + nell'ordine del pannello: idle, soglia tilt, durata tilt.
      await tester.tap(find.byIcon(Icons.add_circle_outline).at(1));
      await tester.pump();
      expect(
        find.text('${kTiltThresholdDefault + 10}'),
        findsOneWidget,
        reason: 'la soglia sale a passi di 10',
      );

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(kPrefsTiltThreshold), kTiltThresholdDefault + 10);
    });

    testWidgets('l intervallo di Ciommo si regola a passi di 1', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpApp(tester);
      await holdGear(tester, kSettingsLongPress);
      await tester.pumpAndSettle();

      expect(find.text(kSettingsCiommoIntervalLabel), findsOneWidget);
      expect(find.text('$kCiommoIntervalDefault'), findsOneWidget);

      // I bottoni − nell'ordine del pannello: idle, soglia, durata, Ciommo.
      await tester.tap(find.byIcon(Icons.remove_circle_outline).at(3));
      await tester.pump();

      expect(find.text('${kCiommoIntervalDefault - 1}'), findsOneWidget);
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(kPrefsCiommoInterval), kCiommoIntervalDefault - 1);
    });

    testWidgets('il messaggio del tilt si salva mentre si scrive', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpApp(tester);
      await holdGear(tester, kSettingsLongPress);
      await tester.pumpAndSettle();

      expect(find.text(kSettingsTiltMessageLabel), findsOneWidget);

      // Il secondo TextField del pannello: il primo è "Imposta contatore".
      await tester.enterText(
        find.byType(TextField).at(1),
        'PIANO COI CICCHETTI',
      );
      await tester.pump();

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(kPrefsTiltMessage), 'PIANO COI CICCHETTI');
    });
  });

  group('andamento', () {
    // Il clock dei test segna il 1° gennaio 2026 a mezzanotte: la serata
    // in corso è quella di San Silvestro.
    _ChartLog someNights() => _ChartLog(<DateTime, int>{
      DateTime(2025, 12, 26, 22): 40, // venerdì: la serata migliore
      DateTime(2025, 12, 27, 23): 25,
      DateTime(2025, 12, 31, 22): 5,
      DateTime(2025, 12, 31, 23): 12,
    });

    /// Il tablet di produzione, 1280×800 logici: i grafici vogliono spazio.
    void useTablet(WidgetTester tester) {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.5;
      addTearDown(tester.view.reset);
    }

    Future<void> openStats(WidgetTester tester) async {
      await holdGear(tester, kSettingsLongPress);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(kSettingsStatsButton));
      await tester.tap(find.text(kSettingsStatsButton));
      await tester.pumpAndSettle();
    }

    List<BarDatum> bars(WidgetTester tester) =>
        tester.widget<BarChart>(find.byType(BarChart)).bars;

    testWidgets('si apre dal pannello e Indietro ci riporta', (
      WidgetTester tester,
    ) async {
      useTablet(tester);
      await pumpApp(tester, log: someNights());
      await openStats(tester);

      expect(find.byType(StatsView), findsOneWidget);
      expect(find.text(kStatsTitle), findsOneWidget);
      expect(find.byType(BarChart), findsOneWidget);

      await tester.tap(find.text(kStatsBack));
      await tester.pumpAndSettle();
      expect(find.byType(StatsView), findsNothing);
      expect(find.text(kSettingsTitle), findsOneWidget);
    });

    testWidgets('quattro grafici, uno per bottone', (
      WidgetTester tester,
    ) async {
      useTablet(tester);
      await pumpApp(tester, log: someNights());
      await openStats(tester);

      expect(bars(tester), hasLength(kStatsNightsCount));

      await tester.tap(find.text(kStatsTabTonight));
      await tester.pumpAndSettle();
      expect(bars(tester).map((BarDatum b) => b.label), <String>['22', '23']);
      expect(bars(tester).map((BarDatum b) => b.value), <num>[5, 12]);
      expect(bars(tester).last.highlight, isTrue, reason: 'ora di punta');

      await tester.tap(find.text(kStatsTabWeekdays));
      await tester.pumpAndSettle();
      expect(bars(tester), hasLength(DateTime.daysPerWeek));
      expect(
        bars(tester).singleWhere((BarDatum b) => b.highlight).label,
        kStatsWeekdayShort[DateTime.friday - DateTime.monday],
      );

      await tester.tap(find.text(kStatsTabMonths));
      await tester.pumpAndSettle();
      expect(bars(tester), hasLength(kStatsMonthsCount));
      expect(bars(tester).last.value, 82, reason: 'dicembre 2025');
    });

    testWidgets('la serata record è in oro', (WidgetTester tester) async {
      useTablet(tester);
      await pumpApp(tester, log: someNights());
      await openStats(tester);

      final BarDatum record = bars(tester)
          .singleWhere((BarDatum b) => b.highlight);
      expect(record.label, '26/12');
      expect(record.value, 40);
      expect(find.text(kStatsNoteRecord), findsOneWidget);
    });

    testWidgets('senza log sul dispositivo: un messaggio, niente numeri', (
      WidgetTester tester,
    ) async {
      useTablet(tester);
      await pumpApp(tester);
      await openStats(tester);

      expect(find.text(kStatsUnavailable), findsOneWidget);
      expect(find.byType(BarChart), findsNothing);
      expect(find.text(kStatsDemoBadge), findsNothing);
    });

    testWidgets('nella demo web: dati di esempio etichettati DEMO', (
      WidgetTester tester,
    ) async {
      useTablet(tester);
      await pumpApp(tester, demo: true);
      await openStats(tester);

      expect(find.text(kStatsDemoBadge), findsOneWidget);
      expect(bars(tester).where((BarDatum b) => b.value > 0), isNotEmpty);
      expect(
        bars(tester).where((BarDatum b) => b.highlight),
        hasLength(1),
        reason: 'anche nella demo una serata è in oro',
      );
    });

    testWidgets('nel browser con dei tap nel log: dati veri, niente DEMO', (
      WidgetTester tester,
    ) async {
      useTablet(tester);
      await pumpApp(
        tester,
        demo: true,
        log: _ChartLog(<DateTime, int>{DateTime(2025, 12, 27, 23): 25}),
      );
      await openStats(tester);

      expect(find.text(kStatsDemoBadge), findsNothing);
      expect(
        bars(tester).where((BarDatum b) => b.value > 0).map((b) => b.value),
        <num>[25],
      );
    });

    testWidgets(
      'record più vecchio delle serate mostrate: in oro la migliore',
      (WidgetTester tester) async {
        useTablet(tester);
        await pumpApp(
          tester,
          log: _ChartLog(<DateTime, int>{
            DateTime(2025, 6, 6, 22): 300, // il record, mesi fa
            DateTime(2025, 12, 20, 23): 18,
            DateTime(2025, 12, 27, 23): 25, // sabato: la migliore delle 30
          }),
        );
        await openStats(tester);

        final BarDatum best = bars(tester)
            .singleWhere((BarDatum b) => b.highlight);
        expect(best.label, '27/12');
        expect(find.text(kStatsNoteRecord), findsNothing);
        expect(
          find.text(kStatsNoteBestNight.replaceAll('{d}', 'sabato 27/12')),
          findsOneWidget,
        );
      },
    );

    testWidgets('su uno schermo stretto non sfora niente', (
      WidgetTester tester,
    ) async {
      // La demo web si guarda anche da una finestra piccola: 640×480 logici.
      tester.view.physicalSize = const Size(640, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpApp(tester, demo: true);
      await openStats(tester);

      // Un overflow sarebbe un'eccezione di layout e farebbe fallire il test.
      expect(tester.takeException(), isNull);
      expect(find.text(kStatsDemoBadge), findsOneWidget);
      final Rect back = tester.getRect(find.text(kStatsBack));
      expect(back.right, lessThanOrEqualTo(640));
      for (final String tab in <String>[
        kStatsTabNights,
        kStatsTabTonight,
        kStatsTabWeekdays,
        kStatsTabMonths,
      ]) {
        expect(tester.getRect(find.text(tab)).right, lessThanOrEqualTo(640));
      }
    });

    testWidgets('coi grafici aperti i tap non contano', (
      WidgetTester tester,
    ) async {
      useTablet(tester);
      final r = await pumpApp(tester, total: 100, log: someNights());
      await openStats(tester);

      final Size size = tester.view.physicalSize / tester.view.devicePixelRatio;
      r.clock.advance(kTapDebounce * 2);
      await tester.tapAt(Offset(size.width * 0.8, size.height / 2));
      await tester.pump();
      expect(r.repo.total, 100);
    });
  });

  group('import storico CSV', () {
    const String csv =
        'data;ora;quanti\n'
        '21/11/2025;23:15;2\n'
        '21/11/2025;23:40;1\n'
        'boh;;\n';

    Future<void> openPanel(WidgetTester tester) async {
      await holdGear(tester, kSettingsLongPress);
      await tester.pumpAndSettle();
    }

    testWidgets('con un log sqflite (tablet Android) non compare', (
      WidgetTester tester,
    ) async {
      await pumpApp(tester);
      await openPanel(tester);
      expect(find.text(kSettingsImportButton), findsNothing);
    });

    testWidgets('riepilogo, conferma, import e ricarica', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1340, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final _ImportLog log = _ImportLog();
      int reloads = 0;
      await pumpApp(
        tester,
        log: log,
        extra: <Override>[
          textFilePickerProvider.overrideWithValue(() async => csv),
          pageReloaderProvider.overrideWithValue(() => reloads++),
        ],
      );
      await openPanel(tester);

      await tester.ensureVisible(find.text(kSettingsImportButton));
      await tester.tap(find.text(kSettingsImportButton));
      await tester.pumpAndSettle();

      expect(
        find.text(
          kSettingsImportSummary
              .replaceAll('{taps}', '3')
              .replaceAll('{nights}', '1')
              .replaceAll('{first}', '21/11/2025')
              .replaceAll('{last}', '21/11/2025'),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          kSettingsImportBad.replaceAll('{n}', '1').replaceAll('{line}', '4'),
        ),
        findsOneWidget,
      );
      expect(log.imported, isEmpty, reason: 'niente prima della conferma');

      await tester.ensureVisible(find.text(kSettingsImportConfirm));
      await tester.tap(find.text(kSettingsImportConfirm));
      await tester.pumpAndSettle();

      expect(
        log.imported.fold<int>(0, (int a, TapRecord r) => a + r.delta),
        0,
        reason: 'il totale non cambia: i tap sono compensati da un adjust',
      );
      expect(reloads, 1);
    });

    testWidgets('Annulla non scrive niente', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1340, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final _ImportLog log = _ImportLog();
      await pumpApp(
        tester,
        log: log,
        extra: <Override>[
          textFilePickerProvider.overrideWithValue(() async => csv),
          pageReloaderProvider.overrideWithValue(() {}),
        ],
      );
      await openPanel(tester);
      await tester.ensureVisible(find.text(kSettingsImportButton));
      await tester.tap(find.text(kSettingsImportButton));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(kSettingsImportCancel));
      await tester.tap(find.text(kSettingsImportCancel));
      await tester.pumpAndSettle();

      expect(log.imported, isEmpty);
      expect(find.text(kSettingsImportButton), findsOneWidget);
    });
  });
}

/// Un log che accetta import e li tiene in memoria.
class _ImportLog implements HistoryImportableLog {
  final List<TapRecord> imported = <TapRecord>[];

  @override
  Future<bool> importRecords(List<TapRecord> records) async {
    imported.addAll(records);
    return true;
  }

  @override
  Future<void> record(int delta, {TapType type = TapType.tap}) async {}

  @override
  Future<List<TapRecord>> recent({int limit = 100}) async =>
      const <TapRecord>[];

  @override
  Future<int> sumOfDeltas() async => 0;

  @override
  Future<List<TapRecord>> dumpAll() async => const <TapRecord>[];

  @override
  Future<int> sumOfTapDeltasBetween(DateTime start, DateTime end) async => 0;

  @override
  Future<List<DateTime>> incrementTimestampsSince(DateTime since) async =>
      const <DateTime>[];

  @override
  Future<Map<int, int>> hourlyTapNet(DateTime start, DateTime end) async =>
      const <int, int>{};

  @override
  Future<void> close() async {}
}
