/// Log dei tap su shared_preferences: quello della versione web.
///
/// Nel browser sqflite non c'è, ma shared_preferences sì (sotto c'è il
/// localStorage, lo stesso posto dove vive già il totale). Il tablet del
/// locale gira col browser: senza questo log i grafici dell'andamento e il
/// ricalcolo del record non avrebbero niente da leggere.
///
/// Stesso contratto di [SqfliteTapLog], stessa regola: fire-and-forget,
/// mai un'eccezione verso chi conta (regola d'oro 2).
///
/// **Formato.** Un record è `<ts in base 36><codice>`: `+` e `-` sono i tap
/// da ±1 (quasi tutti), `*<delta>` un tap con un altro delta, `=<delta>` un
/// adjust. I codici stanno fuori dall'alfabeto della base 36. I record stanno in una stringa per mese ([kPrefsTapLogMonthPrefix]
/// + `YYYYMM`), separati da `;`: un tap riscrive solo il mese in corso, e un
/// anno di serate sta comodo sotto al limite del localStorage. L'elenco dei
/// mesi presenti è in [kPrefsTapLogMonths].
library;

import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import 'tap_log.dart';

/// Un log che accetta record con un istante scelto da chi li scrive: serve
/// a ricostruire lo storico stimato delle serate passate (vedi
/// `history_seed.dart`). Il conteggio normale passa sempre da [record].
abstract class HistoryImportableLog implements TapLog {
  /// Aggiunge [records] (id ignorati) e li persiste. Non solleva mai: se
  /// non riesce, risponde false e il log resta com'era.
  Future<bool> importRecords(List<TapRecord> records);
}

class _Entry {
  const _Entry(this.ts, this.delta, this.type);

  final int ts;
  final int delta;
  final TapType type;

  String encode() {
    final String time = ts.toRadixString(36);
    if (type == TapType.adjust) return '$time=$delta';
    if (delta == 1) return '$time+';
    if (delta == -1) return '$time-';
    return '$time*$delta';
  }

  static _Entry? decode(String raw) {
    final int code = raw.indexOf(RegExp(r'[+\-*=]'));
    if (code <= 0) return null;
    final int? ts = int.tryParse(raw.substring(0, code), radix: 36);
    if (ts == null) return null;
    final String rest = raw.substring(code);
    if (rest == '+') return _Entry(ts, 1, TapType.tap);
    if (rest == '-') return _Entry(ts, -1, TapType.tap);
    final int? delta = int.tryParse(rest.substring(1));
    if (delta == null) return null;
    return _Entry(ts, delta, rest[0] == '=' ? TapType.adjust : TapType.tap);
  }
}

class PrefsTapLog implements HistoryImportableLog {
  PrefsTapLog._(this._prefs, this._clock, this._months);

  final SharedPreferences _prefs;
  final DateTime Function() _clock;

  /// Tutto il log in memoria, mese per mese, ogni mese in ordine di tempo.
  /// Si legge una volta all'apertura: le query poi non toccano lo storage.
  final Map<String, List<_Entry>> _months;

  static Future<PrefsTapLog> open({
    SharedPreferences? prefs,
    DateTime Function() clock = DateTime.now,
  }) async {
    final SharedPreferences store =
        prefs ?? await SharedPreferences.getInstance();
    final Map<String, List<_Entry>> months = <String, List<_Entry>>{};
    for (final String month
        in store.getStringList(kPrefsTapLogMonths) ?? const <String>[]) {
      final String raw =
          store.getString('$kPrefsTapLogMonthPrefix$month') ?? '';
      final List<_Entry> entries = <_Entry>[
        for (final String part in raw.split(';'))
          if (part.isNotEmpty) ?_Entry.decode(part),
      ]..sort((_Entry a, _Entry b) => a.ts.compareTo(b.ts));
      months[month] = entries;
    }
    return PrefsTapLog._(store, clock, months);
  }

  static String _monthOf(int ts) {
    final DateTime t = DateTime.fromMillisecondsSinceEpoch(ts);
    return '${t.year.toString().padLeft(4, '0')}'
        '${t.month.toString().padLeft(2, '0')}';
  }

  /// Tutti i record dal più vecchio, con gli id in ordine di tempo.
  List<_Entry> get _all {
    final List<String> keys = _months.keys.toList()..sort();
    return <_Entry>[for (final String k in keys) ..._months[k]!];
  }

  Future<void> _persist(Iterable<String> months) async {
    final List<String> index = _months.keys.toList()..sort();
    await _prefs.setStringList(kPrefsTapLogMonths, index);
    for (final String month in months) {
      await _prefs.setString(
        '$kPrefsTapLogMonthPrefix$month',
        _months[month]!.map((_Entry e) => e.encode()).join(';'),
      );
    }
  }

  void _insert(_Entry entry) {
    final List<_Entry> list = _months.putIfAbsent(
      _monthOf(entry.ts),
      () => <_Entry>[],
    );
    // Quasi sempre in coda; un import può cadere in mezzo.
    int at = list.length;
    while (at > 0 && list[at - 1].ts > entry.ts) {
      at--;
    }
    list.insert(at, entry);
  }

  @override
  Future<void> record(int delta, {TapType type = TapType.tap}) async {
    try {
      final _Entry entry = _Entry(_clock().millisecondsSinceEpoch, delta, type);
      _insert(entry);
      await _persist(<String>[_monthOf(entry.ts)]);
    } catch (_) {
      // Come sqflite: perdere una riga di log è accettabile, un tap no.
    }
  }

  @override
  Future<bool> importRecords(List<TapRecord> records) async {
    if (records.isEmpty) return true;
    final Map<String, List<_Entry>> before = <String, List<_Entry>>{
      for (final MapEntry<String, List<_Entry>> m in _months.entries)
        m.key: List<_Entry>.of(m.value),
    };
    final Set<String> touched = <String>{};
    try {
      for (final TapRecord r in records) {
        final _Entry entry = _Entry(
          r.timestamp.millisecondsSinceEpoch,
          r.delta,
          r.type,
        );
        _insert(entry);
        touched.add(_monthOf(entry.ts));
      }
      await _persist(touched);
      return true;
    } catch (_) {
      // Tutto o niente in memoria; nello storage può essere rimasto un mese
      // a metà, e lo si riscrive com'era.
      _months
        ..clear()
        ..addAll(before);
      try {
        for (final String month in touched) {
          if (!_months.containsKey(month)) {
            await _prefs.remove('$kPrefsTapLogMonthPrefix$month');
          }
        }
        await _persist(touched.where(_months.containsKey));
      } catch (_) {}
      return false;
    }
  }

  TapRecord _toRecord(_Entry e, int id) => TapRecord(
    id: id,
    timestamp: DateTime.fromMillisecondsSinceEpoch(e.ts),
    delta: e.delta,
    type: e.type,
  );

  @override
  Future<List<TapRecord>> recent({int limit = 100}) async {
    final List<_Entry> all = _all;
    final List<TapRecord> out = <TapRecord>[];
    for (int i = all.length - 1; i >= 0 && out.length < limit; i--) {
      out.add(_toRecord(all[i], i + 1));
    }
    return out;
  }

  @override
  Future<int> sumOfDeltas() async =>
      _all.fold<int>(0, (int sum, _Entry e) => sum + e.delta);

  @override
  Future<List<TapRecord>> dumpAll() async {
    final List<_Entry> all = _all;
    return <TapRecord>[
      for (int i = 0; i < all.length; i++) _toRecord(all[i], i + 1),
    ];
  }

  Iterable<_Entry> _tapsBetween(DateTime start, DateTime end) {
    final int from = start.millisecondsSinceEpoch;
    final int to = end.millisecondsSinceEpoch;
    return _all.where(
      (_Entry e) => e.type == TapType.tap && e.ts >= from && e.ts < to,
    );
  }

  @override
  Future<int> sumOfTapDeltasBetween(DateTime start, DateTime end) async =>
      _tapsBetween(start, end).fold<int>(0, (int s, _Entry e) => s + e.delta);

  @override
  Future<List<DateTime>> incrementTimestampsSince(DateTime since) async {
    final int from = since.millisecondsSinceEpoch;
    return <DateTime>[
      for (final _Entry e in _all)
        if (e.type == TapType.tap && e.delta > 0 && e.ts >= from)
          DateTime.fromMillisecondsSinceEpoch(e.ts),
    ];
  }

  @override
  Future<Map<int, int>> hourlyTapNet(DateTime start, DateTime end) async {
    final Map<int, int> hourly = <int, int>{};
    for (final _Entry e in _tapsBetween(start, end)) {
      final int hour = e.ts ~/ Duration.millisecondsPerHour;
      hourly[hour] = (hourly[hour] ?? 0) + e.delta;
    }
    return hourly;
  }

  @override
  Future<void> close() async {}
}
