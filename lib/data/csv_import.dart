/// Import dello storico dei tap da un file CSV (anche esportato da Excel).
///
/// Formato (docs/IMPORT_STORICO.md): una riga per tap, o per gruppo di tap
/// nello stesso minuto.
///
/// ```
/// data;ora;quanti
/// 21/11/2026;23:15;1
/// 21/11/2026;23:16;3
/// ```
///
/// - Separatore `;` (quello di Excel in italiano), `,` o tabulazione.
/// - Data `GG/MM/AAAA` (anche `GG-MM-AAAA`, `GG.MM.AAAA`) o `AAAA-MM-GG`;
///   data e ora possono stare nella stessa cella (`21/11/2026 23:15`).
/// - Ora `HH:MM` o `HH:MM:SS`.
/// - `quanti` facoltativo: se manca vale 1.
/// - L'intestazione è facoltativa; le righe vuote si ignorano.
///
/// Regole (regola d'oro 1): l'import **non cambia mai il totale**. I tap
/// importati sono storia già contata dentro al numero sul contatore: un
/// adjust di segno opposto tiene la somma del log uguale al totale. Le
/// serate che il log ha già si saltano, così un import ripetuto non conta
/// due volte. Tutto qui è puro (regola d'oro 3): il tempo arriva come
/// argomento.
library;

import '../config.dart';
import '../state/daily_window.dart';
import 'tap_log.dart';

/// Una riga letta: un istante e quanti mad dog in quell'istante.
class CsvTapRow {
  const CsvTapRow(this.at, this.count);

  final DateTime at;
  final int count;
}

/// L'esito della lettura del file.
class CsvParseResult {
  const CsvParseResult({required this.rows, required this.badLines});

  final List<CsvTapRow> rows;

  /// I numeri (da 1) delle righe non vuote che non si sono lette,
  /// intestazione esclusa.
  final List<int> badLines;
}

final RegExp _dmy = RegExp(r'^(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4})$');
final RegExp _ymd = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$');
final RegExp _hms = RegExp(r'^(\d{1,2})[:.](\d{2})(?:[:.](\d{2}))?$');

DateTime? _parseDate(String s) {
  final RegExpMatch? dmy = _dmy.firstMatch(s);
  final RegExpMatch? ymd = dmy == null ? _ymd.firstMatch(s) : null;
  if (dmy == null && ymd == null) return null;
  final int y = int.parse(dmy?.group(3) ?? ymd!.group(1)!);
  final int m = int.parse(dmy?.group(2) ?? ymd!.group(2)!);
  final int d = int.parse(dmy?.group(1) ?? ymd!.group(3)!);
  final DateTime date = DateTime(y, m, d);
  // 31/02 non esiste: DateTime lo farebbe diventare 3 marzo.
  if (date.year != y || date.month != m || date.day != d) return null;
  return date;
}

Duration? _parseTime(String s) {
  final RegExpMatch? t = _hms.firstMatch(s);
  if (t == null) return null;
  final int h = int.parse(t.group(1)!);
  final int m = int.parse(t.group(2)!);
  final int sec = int.parse(t.group(3) ?? '0');
  if (h > 23 || m > 59 || sec > 59) return null;
  return Duration(hours: h, minutes: m, seconds: sec);
}

String _separatorOf(String line) {
  if (line.contains(';')) return ';';
  if (line.contains('\t')) return '\t';
  return ',';
}

/// Legge il testo di un CSV. Non solleva mai: le righe illeggibili finiscono
/// in [CsvParseResult.badLines].
CsvParseResult parseTapCsv(String text) {
  final List<CsvTapRow> rows = <CsvTapRow>[];
  final List<int> bad = <int>[];
  final List<String> lines = text
      .replaceFirst('﻿', '') // il BOM che Excel mette in testa
      .split(RegExp(r'\r\n|\r|\n'));
  bool firstContent = true;

  for (int i = 0; i < lines.length; i++) {
    final String line = lines[i].trim();
    if (line.isEmpty) continue;
    final List<String> cells = line
        .split(_separatorOf(line))
        .map((String c) => c.trim().replaceAll('"', ''))
        .toList();
    final CsvTapRow? row = _parseCells(cells);
    if (row != null) {
      rows.add(row);
    } else if (!firstContent) {
      bad.add(i + 1);
    }
    firstContent = false;
  }
  return CsvParseResult(rows: rows, badLines: bad);
}

CsvTapRow? _parseCells(List<String> cells) {
  if (cells.isEmpty) return null;
  DateTime? date;
  Duration? time;
  int next;
  // Data e ora nella stessa cella, o in due.
  final List<String> first = cells[0].split(RegExp(r'\s+'));
  if (first.length == 2) {
    date = _parseDate(first[0]);
    time = _parseTime(first[1]);
    next = 1;
  } else {
    date = _parseDate(cells[0]);
    time = cells.length > 1 ? _parseTime(cells[1]) : null;
    next = 2;
  }
  if (date == null || time == null) return null;

  int count = 1;
  if (cells.length > next && cells[next].isNotEmpty) {
    final int? n = int.tryParse(cells[next]);
    if (n == null || n < 1) return null;
    count = n;
  }
  return CsvTapRow(DateTime(date.year, date.month, date.day).add(time), count);
}

/// Cosa farà l'import, da mostrare prima di confermare.
class CsvImportPlan {
  const CsvImportPlan({
    required this.records,
    required this.taps,
    required this.nights,
    required this.skippedNights,
    required this.futureRows,
    this.first,
    this.last,
  });

  /// I record da scrivere (tap e l'adjust che li compensa).
  final List<TapRecord> records;

  /// Mad dog importati e serate in cui cadono.
  final int taps;
  final int nights;

  /// Serate saltate perché il log le ha già.
  final int skippedNights;

  /// Righe saltate perché nel futuro o nella serata in corso.
  final int futureRows;

  /// La prima e l'ultima serata importata (chiavi `YYYYMMDD`).
  final String? first;
  final String? last;

  bool get isEmpty => taps == 0;
}

/// Prepara l'import di [rows] in un log che ha già i tap di [loggedNights]
/// (netto per serata). Le serate già presenti e quella in corso si saltano.
CsvImportPlan planCsvImport({
  required List<CsvTapRow> rows,
  required Map<String, int> loggedNights,
  required DateTime now,
}) {
  final String currentKey = dailyWindowKey(now);
  final Set<String> skipped = <String>{};
  final Set<String> nights = <String>{};
  final List<TapRecord> taps = <TapRecord>[];
  int future = 0;
  int count = 0;

  for (final CsvTapRow row in rows) {
    final String key = dailyWindowKey(row.at);
    if (key.compareTo(currentKey) >= 0) {
      future++;
      continue;
    }
    if ((loggedNights[key] ?? 0) != 0) {
      skipped.add(key);
      continue;
    }
    nights.add(key);
    count += row.count;
    taps.add(
      TapRecord(id: 0, timestamp: row.at, delta: row.count, type: TapType.tap),
    );
  }
  taps.sort((TapRecord a, TapRecord b) => a.timestamp.compareTo(b.timestamp));
  final List<String> sorted = nights.toList()..sort();

  return CsvImportPlan(
    records: taps.isEmpty
        ? const <TapRecord>[]
        : <TapRecord>[
            // Il totale non cambia: questi mad dog ci sono già dentro.
            TapRecord(
              id: 0,
              timestamp: taps.first.timestamp.subtract(kCsvImportAdjustLead),
              delta: -count,
              type: TapType.adjust,
            ),
            ...taps,
          ],
    taps: count,
    nights: nights.length,
    skippedNights: skipped.length,
    futureRows: future,
    first: sorted.isEmpty ? null : sorted.first,
    last: sorted.isEmpty ? null : sorted.last,
  );
}
