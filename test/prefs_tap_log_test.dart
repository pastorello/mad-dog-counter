import 'package:flutter_test/flutter_test.dart';
import 'package:mad_dog_counter/config.dart';
import 'package:mad_dog_counter/data/prefs_tap_log.dart';
import 'package:mad_dog_counter/data/tap_log.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// [PrefsTapLog]: il log dei tap della versione web, nel localStorage.
/// Stesso contratto di [SqfliteTapLog] (vedi tap_log_test.dart), più la
/// persistenza tra un'apertura e l'altra e l'import dello storico.
void main() {
  late DateTime now;
  DateTime clock() => now;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    now = DateTime(2026, 12, 5, 22, 30);
  });

  Future<PrefsTapLog> open() => PrefsTapLog.open(clock: clock);

  test('un log appena creato è vuoto', () async {
    final PrefsTapLog log = await open();
    expect(await log.sumOfDeltas(), 0);
    expect(await log.recent(), isEmpty);
    expect(await log.dumpAll(), isEmpty);
  });

  test('tap, correzioni e adjust sopravvivono a una riapertura', () async {
    final PrefsTapLog log = await open();
    await log.record(1);
    now = now.add(const Duration(seconds: 5));
    await log.record(-1);
    now = now.add(const Duration(seconds: 5));
    await log.record(1);
    await log.record(239338, type: TapType.adjust);
    await log.record(3); // un delta insolito resta quello

    final PrefsTapLog again = await open();
    final List<TapRecord> all = await again.dumpAll();
    expect(all.map((TapRecord r) => r.delta), <int>[1, -1, 1, 239338, 3]);
    expect(all.map((TapRecord r) => r.type), <TapType>[
      TapType.tap,
      TapType.tap,
      TapType.tap,
      TapType.adjust,
      TapType.tap,
    ]);
    expect(all.first.timestamp, DateTime(2026, 12, 5, 22, 30));
    expect(await again.sumOfDeltas(), 239342);
  });

  test('recent: dal più recente, col limit', () async {
    final PrefsTapLog log = await open();
    for (int i = 0; i < 5; i++) {
      now = now.add(const Duration(minutes: 1));
      await log.record(i + 1, type: TapType.adjust);
    }
    final List<TapRecord> last = await log.recent(limit: 2);
    expect(last.map((TapRecord r) => r.delta), <int>[5, 4]);
  });

  test('un mese per chiave: un tap riscrive solo il suo mese', () async {
    final PrefsTapLog log = await open();
    now = DateTime(2026, 11, 30, 23);
    await log.record(1);
    now = DateTime(2026, 12, 1, 0, 30);
    await log.record(1);

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(kPrefsTapLogMonths), <String>[
      '202611',
      '202612',
    ]);
    expect(prefs.getString('${kPrefsTapLogMonthPrefix}202611'), isNotEmpty);
    expect(prefs.getString('${kPrefsTapLogMonthPrefix}202612'), isNotEmpty);
  });

  test('le query a intervallo contano solo i tap', () async {
    final PrefsTapLog log = await open();
    now = DateTime(2026, 12, 5, 21, 10);
    await log.record(1);
    await log.record(1);
    now = DateTime(2026, 12, 5, 22, 10);
    await log.record(1);
    await log.record(-1);
    await log.record(1);
    await log.record(500, type: TapType.adjust);

    final DateTime from = DateTime(2026, 12, 5, 12);
    final DateTime to = DateTime(2026, 12, 6, 12);
    expect(await log.sumOfTapDeltasBetween(from, to), 3);

    final int h21 =
        DateTime(2026, 12, 5, 21).millisecondsSinceEpoch ~/
        Duration.millisecondsPerHour;
    expect(await log.hourlyTapNet(from, to), <int, int>{h21: 2, h21 + 1: 1});

    final List<DateTime> increments = await log.incrementTimestampsSince(
      DateTime(2026, 12, 5, 22),
    );
    expect(increments, hasLength(2));
  });

  test('importRecords mette in ordine anche i record del passato', () async {
    final PrefsTapLog log = await open();
    await log.record(1); // 5/12 22:30
    final bool ok = await log.importRecords(<TapRecord>[
      TapRecord(
        id: 0,
        timestamp: DateTime(2026, 11, 20, 23),
        delta: 1,
        type: TapType.tap,
      ),
      TapRecord(
        id: 0,
        timestamp: DateTime(2026, 11, 1, 12),
        delta: 1000,
        type: TapType.adjust,
      ),
    ]);
    expect(ok, isTrue);

    final List<TapRecord> all = await (await open()).dumpAll();
    expect(all.map((TapRecord r) => r.timestamp), <DateTime>[
      DateTime(2026, 11, 1, 12),
      DateTime(2026, 11, 20, 23),
      DateTime(2026, 12, 5, 22, 30),
    ]);
    expect(all.map((TapRecord r) => r.id), <int>[1, 2, 3]);
  });

  test('una riga illeggibile si salta, le altre restano', () async {
    final PrefsTapLog log = await open();
    await log.record(1);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String key = '${kPrefsTapLogMonthPrefix}202612';
    await prefs.setString(key, '${prefs.getString(key)};zz?;;');

    final PrefsTapLog again = await open();
    expect(await again.sumOfDeltas(), 1);
  });
}
