import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mad_dog_counter/config.dart';
import 'package:mad_dog_counter/data/settings_repository.dart';
import 'package:mad_dog_counter/data/tap_log.dart';
import 'package:mad_dog_counter/state/daily_stats_provider.dart';
import 'package:mad_dog_counter/ui/widgets/record_field.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoTimer implements Timer {
  @override
  void cancel() {}

  @override
  bool get isActive => false;

  @override
  int get tick => 0;
}

Future<({DailyStatsController controller, SettingsRepository settings})>
pumpField(WidgetTester tester, {int today = 0, int prior = 0}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    kPrefsDailyWindowKey: '20261124',
    kPrefsDailyCount: today,
    kPrefsPriorBestCount: prior,
  });
  final SettingsRepository settings = await SettingsRepository.open();
  final DailyStatsController controller = DailyStatsController(
    settings: settings,
    log: const NoopTapLog(),
    clock: () => DateTime(2026, 11, 24, 21),
    scheduler: (Duration _, void Function() _) => _NoTimer(),
  );
  await controller.init();
  addTearDown(controller.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [dailyStatsControllerProvider.overrideWithValue(controller)],
      child: const MaterialApp(home: Scaffold(body: RecordField())),
    ),
  );
  await tester.pump();
  return (controller: controller, settings: settings);
}

void main() {
  testWidgets('senza il controller del record non compare', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: RecordField())),
      ),
    );
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('mostra il record attuale', (WidgetTester tester) async {
    await pumpField(tester, today: 3, prior: 38);
    expect(find.text('Record attuale: 38'), findsOneWidget);
  });

  testWidgets('vecchio → nuovo, poi la conferma lo imposta', (
    WidgetTester tester,
  ) async {
    final r = await pumpField(tester, today: 3, prior: 38);

    await tester.enterText(find.byType(TextField), '120');
    await tester.tap(find.text(kSettingsApply));
    await tester.pump();
    expect(find.text('38 → 120'), findsOneWidget);
    expect(r.controller.state.bestCount, 38, reason: 'non ancora');

    await tester.tap(find.text(kSettingsConfirm));
    await tester.pump();
    expect(r.controller.state.bestCount, 120);
    expect(find.text('Record attuale: 120'), findsOneWidget);
    expect(r.settings.manualRecordCount, 120);
  });

  testWidgets('annulla non tocca il record', (WidgetTester tester) async {
    final r = await pumpField(tester, prior: 38);

    await tester.enterText(find.byType(TextField), '5');
    await tester.tap(find.text(kSettingsApply));
    await tester.pump();
    await tester.tap(find.text(kSettingsCancel));
    await tester.pump();

    expect(r.controller.state.bestCount, 38);
    expect(r.settings.manualRecordCount, isNull);
  });

  testWidgets('sotto il conteggio di stasera viene rifiutato', (
    WidgetTester tester,
  ) async {
    final r = await pumpField(tester, today: 50, prior: 38);

    await tester.enterText(find.byType(TextField), '40');
    await tester.tap(find.text(kSettingsApply));
    await tester.pump();

    expect(
      find.text(kSettingsRecordBelowTonight.replaceAll('{today}', '50')),
      findsOneWidget,
    );
    expect(find.text(kSettingsConfirm), findsNothing);
    expect(r.controller.state.bestCount, 50);
  });

  testWidgets('un campo vuoto viene rifiutato', (WidgetTester tester) async {
    await pumpField(tester);
    await tester.tap(find.text(kSettingsApply));
    await tester.pump();
    expect(find.text(kSettingsInvalidNumber), findsOneWidget);
  });
}
