/// Il conteggio del giorno e il record da battere, in forma pura.
///
/// Regola d'oro 3 (CLAUDE.md): niente storage, niente widget, niente tempo.
/// La finestra corrente arriva da fuori ([dailyWindowKey]); qui c'è solo la
/// domanda «con questo tap, che giornata è e il record com'è messo?».
library;

import 'dart:math' as math;

/// Lo stato del record del giorno. Immutabile.
///
/// Il record non si salva come numero a sé: è il migliore tra il record delle
/// finestre **già chiuse** ([priorBestCount]) e il netto della finestra in
/// corso ([todayCount]). Così una correzione −1 che riporta giù il giornaliero
/// riporta giù anche il record di stasera: se si arriva a 45 per prova e poi
/// si torna a 40, il record non resta 45. Le finestre chiuse invece non si
/// toccano più: il loro netto è storia.
class DailyStats {
  const DailyStats({
    required this.windowKey,
    this.todayCount = 0,
    this.priorBestCount = 0,
    this.priorBestDayKey,
    this.celebratedThisWindow = false,
  });

  /// La finestra corrente (`YYYYMMDD` del mezzogiorno di apertura).
  final String windowKey;

  /// Mad dog della finestra corrente, netto delle correzioni −1.
  /// Può andare sotto zero se si corregge più di quanto si è contato:
  /// a video si mostra [displayCount].
  final int todayCount;

  /// Il record delle finestre già chiuse, senza quella in corso.
  final int priorBestCount;

  /// In che finestra chiusa è stato fatto [priorBestCount]. Null finché non
  /// ce n'è uno.
  final String? priorBestDayKey;

  /// In questa finestra la festa del record è in carica: una sola per
  /// finestra, anche se il totale continua a salire. Si riarma se una
  /// correzione riporta il giornaliero sotto il record (vedi [applyTapDelta]).
  final bool celebratedThisWindow;

  /// La finestra in corso ha il record: lo ha SUPERATO, il pareggio non basta
  /// (a parità vince la serata che lo ha stabilito per prima).
  bool get todayIsRecord => todayCount > priorBestCount;

  /// Il record: la miglior finestra di sempre, stasera compresa al netto.
  int get bestCount => todayIsRecord ? todayCount : priorBestCount;

  /// In che finestra è stato fatto il record. Null finché non ne esiste uno.
  String? get bestDayKey => todayIsRecord ? windowKey : priorBestDayKey;

  /// Il giornaliero da mostrare: pavimento a zero (decisione del committente,
  /// design/mockups/DECISIONS.md → 01).
  int get displayCount => math.max(0, todayCount);

  /// La finestra successiva: quella in corso diventa storia e il suo netto
  /// entra nel record delle finestre chiuse.
  DailyStats openNext(String key, {int todayCount = 0}) => DailyStats(
    windowKey: key,
    todayCount: todayCount,
    priorBestCount: bestCount,
    priorBestDayKey: bestDayKey,
  );

  DailyStats copyWith({
    String? windowKey,
    int? todayCount,
    int? priorBestCount,
    String? priorBestDayKey,
    bool? celebratedThisWindow,
  }) => DailyStats(
    windowKey: windowKey ?? this.windowKey,
    todayCount: todayCount ?? this.todayCount,
    priorBestCount: priorBestCount ?? this.priorBestCount,
    priorBestDayKey: priorBestDayKey ?? this.priorBestDayKey,
    celebratedThisWindow: celebratedThisWindow ?? this.celebratedThisWindow,
  );

  @override
  bool operator ==(Object other) =>
      other is DailyStats &&
      other.windowKey == windowKey &&
      other.todayCount == todayCount &&
      other.priorBestCount == priorBestCount &&
      other.priorBestDayKey == priorBestDayKey &&
      other.celebratedThisWindow == celebratedThisWindow;

  @override
  int get hashCode => Object.hash(
    windowKey,
    todayCount,
    priorBestCount,
    priorBestDayKey,
    celebratedThisWindow,
  );

  @override
  String toString() =>
      'DailyStats($windowKey: $todayCount, best $bestCount @ $bestDayKey'
      '${celebratedThisWindow ? ', celebrato' : ''})';
}

/// Applica un tap (±1) alla finestra corrente.
///
/// Il record segue il **netto** della finestra: sale appena il giornaliero
/// supera il record delle finestre chiuse, e ridiscende con le correzioni −1
/// fino a tornare, al più, al record di prima.
///
/// Se una correzione riporta il giornaliero sotto il record, la festa si
/// riarma: era partita per un record che non c'è più, e deve poter ripartire
/// quando il record verrà battuto davvero.
DailyStats applyTapDelta(DailyStats stats, int delta) =>
    rearmIfNotRecord(stats.copyWith(todayCount: stats.todayCount + delta));

/// Riarma la festa se la finestra in corso non ha (più) il record. Vale dopo
/// una correzione −1 e dopo un riallineamento col log all'avvio.
DailyStats rearmIfNotRecord(DailyStats stats) {
  if (!stats.celebratedThisWindow || stats.todayIsRecord) return stats;
  return DailyStats(
    windowKey: stats.windowKey,
    todayCount: stats.todayCount,
    priorBestCount: stats.priorBestCount,
    priorBestDayKey: stats.priorBestDayKey,
  );
}

/// La festa del record parte con questo tap?
///
/// Vero quando il giornaliero ha appena superato il record delle finestre
/// chiuse e in questa finestra la festa non è in carica. Il record parte da
/// 0, quindi **il primissimo mad dog del primissimo giorno è già un record**
/// (decisione del committente, design/mockups/DECISIONS.md → 01).
bool shouldCelebrateRecord(DailyStats before, DailyStats after) =>
    !before.celebratedThisWindow && after.todayIsRecord;

/// Una correzione −1 ha appena tolto il record alla finestra in corso: la
/// festa, se è in scena, va spenta.
bool recordWithdrawn(DailyStats before, DailyStats after) =>
    before.todayIsRecord && !after.todayIsRecord;

/// Il record delle finestre chiuse ricalcolato serata per serata dal log.
///
/// Senza record a mano è la serata migliore sopra zero (a parità vince la
/// prima, è lei che ha stabilito il record). Con un record impostato a mano
/// ([manualCount] nella finestra [manualKey]) il valore a mano vale per tutto
/// il passato: il log da solo non lo conosce, e lo riscriverebbe al ribasso a
/// ogni avvio. Contano solo le serate da [manualKey] in poi, e solo se lo
/// superano davvero; in quel caso il record torna ad avere la sua serata.
({int count, String? key}) priorBestFromNights(
  Map<String, int> nights, {
  int? manualCount,
  String? manualKey,
}) {
  final bool manual = manualCount != null && manualKey != null;
  int bestCount = manual ? manualCount : 0;
  String? best;
  final List<String> keys = nights.keys.toList()..sort();
  for (final String key in keys) {
    if (manual && key.compareTo(manualKey) < 0) continue;
    if (nights[key]! > bestCount) {
      best = key;
      bestCount = nights[key]!;
    }
  }
  return (count: bestCount, key: best);
}
