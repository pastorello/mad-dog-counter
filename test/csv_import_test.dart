import 'package:flutter_test/flutter_test.dart';
import 'package:mad_dog_counter/config.dart';
import 'package:mad_dog_counter/data/csv_import.dart';
import 'package:mad_dog_counter/data/tap_log.dart';

/// L'import dello storico da CSV. Regola d'oro 1: l'import non cambia mai
/// il totale e non conta due volte la stessa serata.
void main() {
  group('parseTapCsv', () {
    test('il formato di Excel in italiano, con intestazione e BOM', () {
      final CsvParseResult r = parseTapCsv(
        '﻿data;ora;quanti\r\n'
        '21/11/2026;23:15;1\r\n'
        '21/11/2026;23:16;3\r\n'
        '\r\n',
      );
      expect(r.badLines, isEmpty);
      expect(r.rows.map((CsvTapRow x) => x.at), <DateTime>[
        DateTime(2026, 11, 21, 23, 15),
        DateTime(2026, 11, 21, 23, 16),
      ]);
      expect(r.rows.map((CsvTapRow x) => x.count), <int>[1, 3]);
    });

    test('virgole, ISO, secondi, data e ora in una cella, quanti assente', () {
      final CsvParseResult r = parseTapCsv(
        '2026-11-21,23:15:30\n'
        '"22/11/2026 00:05",2\n'
        '22.11.2026\t01.10\n',
      );
      expect(r.badLines, isEmpty);
      expect(r.rows.map((CsvTapRow x) => x.at), <DateTime>[
        DateTime(2026, 11, 21, 23, 15, 30),
        DateTime(2026, 11, 22, 0, 5),
        DateTime(2026, 11, 22, 1, 10),
      ]);
      expect(r.rows.map((CsvTapRow x) => x.count), <int>[1, 2, 1]);
    });

    test('le righe sbagliate si contano, le buone restano', () {
      final CsvParseResult r = parseTapCsv(
        'data;ora\n'
        '31/02/2026;23:00\n' // il 31 febbraio non esiste
        '21/11/2026;25:00\n' // ora impossibile
        '21/11/2026;23:00;0\n' // quanti deve essere almeno 1
        '21/11/2026;23:00;-1\n'
        '21/11/2026;23:00;1\n',
      );
      expect(r.rows, hasLength(1));
      expect(r.badLines, <int>[2, 3, 4, 5]);
    });

    test('senza intestazione la prima riga è un dato', () {
      expect(parseTapCsv('21/11/2026;23:00').rows, hasLength(1));
    });
  });

  group('planCsvImport', () {
    final DateTime now = DateTime(2026, 12, 7, 23, 30);

    List<CsvTapRow> rows(Map<DateTime, int> m) => <CsvTapRow>[
      for (final MapEntry<DateTime, int> e in m.entries)
        CsvTapRow(e.key, e.value),
    ];

    test('i tap sono compensati da un adjust: il totale non cambia', () {
      final CsvImportPlan plan = planCsvImport(
        rows: rows(<DateTime, int>{
          DateTime(2026, 11, 22, 1, 10): 1, // serata del 21
          DateTime(2026, 11, 21, 23, 15): 2,
          DateTime(2026, 11, 28, 22): 5,
        }),
        loggedNights: const <String, int>{},
        now: now,
      );
      expect(plan.taps, 8);
      expect(plan.nights, 2);
      expect(plan.first, '20261121');
      expect(plan.last, '20261128');
      expect(plan.records.fold<int>(0, (int a, TapRecord r) => a + r.delta), 0);
      final TapRecord adjust = plan.records.first;
      expect(adjust.type, TapType.adjust);
      expect(adjust.delta, -8);
      expect(
        adjust.timestamp,
        DateTime(2026, 11, 21, 23, 15).subtract(kCsvImportAdjustLead),
      );
      // I tap, in ordine di tempo, dopo l'adjust.
      expect(plan.records.skip(1).map((TapRecord r) => r.timestamp), <DateTime>[
        DateTime(2026, 11, 21, 23, 15),
        DateTime(2026, 11, 22, 1, 10),
        DateTime(2026, 11, 28, 22),
      ]);
    });

    test('le serate già nel log si saltano: niente doppioni', () {
      final CsvImportPlan plan = planCsvImport(
        rows: rows(<DateTime, int>{
          DateTime(2026, 11, 21, 23): 4,
          DateTime(2026, 11, 22, 0, 30): 1, // stessa serata, dopo mezzanotte
          DateTime(2026, 11, 28, 22): 5,
        }),
        loggedNights: const <String, int>{'20261121': 254},
        now: now,
      );
      expect(plan.taps, 5);
      expect(plan.nights, 1);
      expect(plan.skippedNights, 1);
    });

    test('stasera e il futuro non si importano', () {
      final CsvImportPlan plan = planCsvImport(
        rows: rows(<DateTime, int>{
          DateTime(2026, 12, 7, 21): 3, // stasera: la conta il log dal vivo
          DateTime(2026, 12, 9, 21): 3,
        }),
        loggedNights: const <String, int>{},
        now: now,
      );
      expect(plan.isEmpty, isTrue);
      expect(plan.records, isEmpty);
      expect(plan.futureRows, 2);
    });
  });
}
