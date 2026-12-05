/// Log append-only dei tap su sqflite.
///
/// Alimenta le statistiche di fase 2 e dà uno storico retroattivo al giorno in
/// cui arriverà il backend. È scritto **fire-and-forget**: se una insert
/// fallisce il conteggio non ne risente mai (regola d'oro 2).
library;

import 'package:sqflite/sqflite.dart';

import '../config.dart';

/// Tipo di record nel log.
enum TapType {
  /// Tap normale sul contatore: delta ±1.
  tap,

  /// Impostazione manuale del totale dal pannello: delta arbitrario.
  adjust;

  String get dbValue => name;
}

/// Una riga del log.
class TapRecord {
  const TapRecord({
    required this.id,
    required this.timestamp,
    required this.delta,
    required this.type,
  });

  final int id;
  final DateTime timestamp;
  final int delta;
  final TapType type;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'ts': timestamp.millisecondsSinceEpoch,
    'delta': delta,
    'type': type.dbValue,
  };

  factory TapRecord.fromRow(Map<String, Object?> row) => TapRecord(
    id: row['id']! as int,
    timestamp: DateTime.fromMillisecondsSinceEpoch(row['ts']! as int),
    delta: row['delta']! as int,
    type: TapType.values.firstWhere(
      (TapType t) => t.dbValue == row['type'],
      orElse: () => TapType.tap,
    ),
  );
}

/// Accesso al log dei tap.
abstract class TapLog {
  /// Registra un movimento. Non deve mai propagare eccezioni al chiamante.
  Future<void> record(int delta, {TapType type = TapType.tap});

  /// Legge gli ultimi record, dal più recente.
  Future<List<TapRecord>> recent({int limit = 100});

  /// Somma di tutti i delta registrati. Serve al sanity check di avvio.
  Future<int> sumOfDeltas();

  /// Tutto il log, dal più vecchio. È il dump che finisce nel backup: per
  /// ricostruire la storia servono tutti i tap, non gli ultimi cento.
  Future<List<TapRecord>> dumpAll();

  /// Somma dei delta dei soli tap (`type='tap'`) con timestamp in
  /// `[start, end)`. È il conteggio netto di una finestra giornaliera
  /// (mezzogiorno → mezzogiorno): gli adjust restano fuori, sono correzioni
  /// di storia, non cicchetti.
  Future<int> sumOfTapDeltasBetween(DateTime start, DateTime end);

  /// Gli istanti dei soli incrementi (+1) da [since] in poi, dal più
  /// vecchio. È il seed della finestra del tilt dopo un riavvio.
  Future<List<DateTime>> incrementTimestampsSince(DateTime since);

  /// Il netto dei soli tap (`type='tap'`) ora per ora, con timestamp in
  /// `[start, end)`. Chiave: l'ora epoch (`ts ~/ millisecondsPerHour`),
  /// cioè un'ora assoluta, non l'ora del giorno; valore: la somma dei delta.
  /// Le ore senza tap non compaiono. È la materia prima dei grafici
  /// dell'andamento: serate, ore, giorni della settimana e mesi si
  /// ricavano da qui in Dart puro (`state/tap_stats.dart`).
  ///
  /// Le ore epoch coincidono con le ore locali dove il fuso è a ore intere
  /// (l'Italia, anche con l'ora legale): la conversione in ora locale si fa
  /// in Dart, non in SQL.
  Future<Map<int, int>> hourlyTapNet(DateTime start, DateTime end);

  Future<void> close();
}

/// Implementazione sqflite.
class SqfliteTapLog implements TapLog {
  SqfliteTapLog._(this._db, this._clock);

  final Database _db;

  /// L'orologio con cui si timbrano le righe. Iniettabile: i test delle
  /// query a intervallo devono poter scrivere tap "di ieri".
  final DateTime Function() _clock;

  /// Apre (e se serve crea) il database del log.
  static Future<SqfliteTapLog> open({
    String? path,
    DateTime Function() clock = DateTime.now,
  }) async {
    final String dbPath = path ?? kTapLogDatabase;
    final Database db = await openDatabase(
      dbPath,
      version: kTapLogSchemaVersion,
      onCreate: (Database db, int version) async {
        await db.execute('''
          CREATE TABLE taps (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            ts INTEGER NOT NULL,
            delta INTEGER NOT NULL,
            type TEXT NOT NULL DEFAULT 'tap'
          )
        ''');
        await db.execute('CREATE INDEX idx_taps_ts ON taps (ts)');
      },
    );
    return SqfliteTapLog._(db, clock);
  }

  @override
  Future<void> record(int delta, {TapType type = TapType.tap}) async {
    // Fire-and-forget: il log non deve MAI far fallire un tap.
    try {
      await _db.insert('taps', <String, Object?>{
        'ts': _clock().millisecondsSinceEpoch,
        'delta': delta,
        'type': type.dbValue,
      });
    } catch (_) {
      // Silenzio voluto: perdere una riga di log è accettabile,
      // perdere un tap no.
    }
  }

  @override
  Future<List<TapRecord>> recent({int limit = 100}) async {
    final List<Map<String, Object?>> rows = await _db.query(
      'taps',
      orderBy: 'ts DESC, id DESC',
      limit: limit,
    );
    return rows.map(TapRecord.fromRow).toList();
  }

  @override
  Future<int> sumOfDeltas() async {
    final List<Map<String, Object?>> rows = await _db.rawQuery(
      'SELECT COALESCE(SUM(delta), 0) AS total FROM taps',
    );
    return (rows.first['total'] as int?) ?? 0;
  }

  @override
  Future<List<TapRecord>> dumpAll() async {
    final List<Map<String, Object?>> rows = await _db.query(
      'taps',
      orderBy: 'ts ASC, id ASC',
    );
    return rows.map(TapRecord.fromRow).toList();
  }

  @override
  Future<int> sumOfTapDeltasBetween(DateTime start, DateTime end) async {
    // Usa idx_taps_ts: niente migrazione di schema.
    final List<Map<String, Object?>> rows = await _db.rawQuery(
      'SELECT COALESCE(SUM(delta), 0) AS total FROM taps '
      'WHERE ts >= ? AND ts < ? AND type = ?',
      <Object?>[
        start.millisecondsSinceEpoch,
        end.millisecondsSinceEpoch,
        TapType.tap.dbValue,
      ],
    );
    return (rows.first['total'] as int?) ?? 0;
  }

  @override
  Future<List<DateTime>> incrementTimestampsSince(DateTime since) async {
    final List<Map<String, Object?>> rows = await _db.rawQuery(
      'SELECT ts FROM taps WHERE ts >= ? AND delta > 0 AND type = ? '
      'ORDER BY ts ASC, id ASC',
      <Object?>[since.millisecondsSinceEpoch, TapType.tap.dbValue],
    );
    return rows
        .map(
          (Map<String, Object?> row) =>
              DateTime.fromMillisecondsSinceEpoch(row['ts']! as int),
        )
        .toList();
  }

  @override
  Future<Map<int, int>> hourlyTapNet(DateTime start, DateTime end) async {
    // Usa idx_taps_ts come le altre query a intervallo: niente migrazione.
    // In SQLite intero / intero è una divisione intera.
    final List<Map<String, Object?>> rows = await _db.rawQuery(
      'SELECT ts / ? AS h, SUM(delta) AS net FROM taps '
      'WHERE ts >= ? AND ts < ? AND type = ? GROUP BY h',
      <Object?>[
        Duration.millisecondsPerHour,
        start.millisecondsSinceEpoch,
        end.millisecondsSinceEpoch,
        TapType.tap.dbValue,
      ],
    );
    return <int, int>{
      for (final Map<String, Object?> row in rows)
        row['h']! as int: (row['net'] as int?) ?? 0,
    };
  }

  @override
  Future<void> close() => _db.close();
}

/// Log che non scrive nulla. Usato quando sqflite non è disponibile e nei test
/// che non riguardano il log: il contatore deve funzionare comunque.
class NoopTapLog implements TapLog {
  const NoopTapLog();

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
