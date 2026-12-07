import 'package:flutter_test/flutter_test.dart';
import 'package:mad_dog_counter/state/daily_stats.dart';

void main() {
  const DailyStats fresh = DailyStats(windowKey: '20261124');

  group('applyTapDelta', () {
    test('il +1 fa salire il giornaliero', () {
      expect(applyTapDelta(fresh, 1).todayCount, 1);
    });

    test('il -1 scala il conteggio del giorno', () {
      final DailyStats due = applyTapDelta(applyTapDelta(fresh, 1), 1);
      expect(applyTapDelta(due, -1).todayCount, 1);
    });

    test('il record si aggiorna appena superato', () {
      final DailyStats after = applyTapDelta(fresh, 1);
      expect(after.bestCount, 1);
      expect(after.bestDayKey, '20261124');
    });

    test('il record di stasera segue il netto: il -1 lo riporta giù', () {
      // Il caso del committente: si sta a 40 col record a 40, si mettono 5
      // cicchetti per prova e poi si tolgono. Il record non resta a 45.
      const DailyStats a40 = DailyStats(
        windowKey: '20261124',
        todayCount: 40,
        priorBestCount: 40,
        priorBestDayKey: '20261101',
      );
      DailyStats s = a40;
      for (int i = 0; i < 5; i++) {
        s = applyTapDelta(s, 1);
      }
      expect(s.bestCount, 45);
      expect(s.bestDayKey, '20261124');
      for (int i = 0; i < 5; i++) {
        s = applyTapDelta(s, -1);
      }
      expect(s.todayCount, 40);
      expect(s.bestCount, 40);
      expect(
        s.bestDayKey,
        '20261101',
        reason: 'al pareggio il record resta alla serata che lo ha fatto',
      );
    });

    test('il record di stasera scende solo fino al record di prima', () {
      const DailyStats conStoria = DailyStats(
        windowKey: '20261124',
        todayCount: 12,
        priorBestCount: 10,
        priorBestDayKey: '20261101',
      );
      DailyStats s = conStoria;
      for (int i = 0; i < 5; i++) {
        s = applyTapDelta(s, -1);
      }
      expect(s.todayCount, 7);
      expect(s.bestCount, 10);
      expect(s.bestDayKey, '20261101');
    });

    test('senza storia, il record di stasera scende fino a zero', () {
      final DailyStats record = applyTapDelta(fresh, 1); // best 1
      final DailyStats dopo = applyTapDelta(record, -1); // today 0
      expect(dopo.bestCount, 0);
      expect(dopo.bestDayKey, isNull);
    });

    test('le finestre chiuse non si toccano: openNext le consolida', () {
      final DailyStats ieri = applyTapDelta(
        const DailyStats(windowKey: '20261123', todayCount: 29),
        1,
      );
      final DailyStats oggi = ieri.openNext('20261124');
      expect(oggi.todayCount, 0);
      expect(oggi.priorBestCount, 30);
      expect(oggi.priorBestDayKey, '20261123');
      final DailyStats corretto = applyTapDelta(oggi, -1);
      expect(corretto.bestCount, 30, reason: 'il -1 corregge oggi, non ieri');
    });

    test('sotto il record il best resta quello vecchio', () {
      const DailyStats conStoria = DailyStats(
        windowKey: '20261124',
        priorBestCount: 10,
        priorBestDayKey: '20261101',
      );
      final DailyStats after = applyTapDelta(conStoria, 1);
      expect(after.bestCount, 10);
      expect(after.bestDayKey, '20261101');
    });
  });

  group('shouldCelebrateRecord', () {
    test('il primissimo mad dog del primissimo giorno è già un record', () {
      // Decisione del committente (DECISIONS.md → 01): il record parte da 0
      // e si festeggia anche il primo giorno.
      final DailyStats after = applyTapDelta(fresh, 1);
      expect(shouldCelebrateRecord(fresh, after), isTrue);
    });

    test('la celebrazione scatta una volta sola per finestra', () {
      final DailyStats celebrato = applyTapDelta(
        fresh,
        1,
      ).copyWith(celebratedThisWindow: true);
      final DailyStats oltre = applyTapDelta(celebrato, 1);
      expect(shouldCelebrateRecord(celebrato, oltre), isFalse);
    });

    test('sotto il record non si celebra', () {
      const DailyStats conStoria = DailyStats(
        windowKey: '20261124',
        todayCount: 3,
        priorBestCount: 10,
      );
      final DailyStats after = applyTapDelta(conStoria, 1);
      expect(shouldCelebrateRecord(conStoria, after), isFalse);
    });

    test('al pareggio non si celebra: il record va SUPERATO', () {
      const DailyStats pari = DailyStats(
        windowKey: '20261124',
        todayCount: 9,
        priorBestCount: 10,
      );
      final DailyStats after = applyTapDelta(pari, 1); // 10 == 10
      expect(shouldCelebrateRecord(pari, after), isFalse);
    });
  });

  group('festa del record annullata', () {
    const DailyStats a40 = DailyStats(
      windowKey: '20261124',
      todayCount: 40,
      priorBestCount: 40,
      priorBestDayKey: '20261101',
    );

    test('la correzione che toglie il record la ritira e la riarma', () {
      final DailyStats prima = applyTapDelta(
        a40,
        1,
      ).copyWith(celebratedThisWindow: true); // 41, festa partita
      final DailyStats dopo = applyTapDelta(prima, -1); // 40
      expect(recordWithdrawn(prima, dopo), isTrue);
      expect(dopo.celebratedThisWindow, isFalse);
      // Il record vero, più tardi, si festeggia.
      final DailyStats vero = applyTapDelta(dopo, 1);
      expect(shouldCelebrateRecord(dopo, vero), isTrue);
    });

    test('una correzione che resta sopra il record non tocca la festa', () {
      DailyStats s = a40;
      s = applyTapDelta(applyTapDelta(s, 1), 1); // 42
      s = s.copyWith(celebratedThisWindow: true);
      final DailyStats dopo = applyTapDelta(s, -1); // 41: ancora record
      expect(recordWithdrawn(s, dopo), isFalse);
      expect(dopo.celebratedThisWindow, isTrue);
      expect(shouldCelebrateRecord(dopo, applyTapDelta(dopo, 1)), isFalse);
    });

    test('sotto il record una correzione non ritira niente', () {
      final DailyStats sotto = applyTapDelta(a40, -1);
      expect(recordWithdrawn(a40, sotto), isFalse);
    });
  });

  group('displayCount', () {
    test('il giornaliero mostrato non scende mai sotto zero', () {
      final DailyStats negativo = applyTapDelta(fresh, -1);
      expect(negativo.todayCount, -1, reason: 'il conteggio vero è netto');
      expect(negativo.displayCount, 0, reason: 'a video c\'è il pavimento');
    });
  });

  group('priorBestFromNights (record a mano)', () {
    const Map<String, int> nights = <String, int>{
      '20261101': 38,
      '20261110': 20,
      '20261124': 25,
      '20261201': 60,
    };

    test('senza record a mano vince la serata migliore', () {
      expect(priorBestFromNights(nights), (count: 60, key: '20261201'));
    });

    test('a parità vince la prima serata', () {
      expect(
        priorBestFromNights(const <String, int>{'20261101': 5, '20261102': 5}),
        (count: 5, key: '20261101'),
      );
    });

    test('log vuoto: nessun record', () {
      expect(priorBestFromNights(const <String, int>{}), (count: 0, key: null));
    });

    test('il record a mano vale per tutte le serate prima della sua', () {
      // Impostato a 30 il 10/11: il 38 del 1/11 non conta più.
      expect(
        priorBestFromNights(
          const <String, int>{'20261101': 38, '20261124': 25},
          manualCount: 30,
          manualKey: '20261110',
        ),
        (count: 30, key: null),
      );
    });

    test('anche al ribasso: il log non lo riporta su', () {
      expect(
        priorBestFromNights(
          const <String, int>{'20261101': 38},
          manualCount: 10,
          manualKey: '20261124',
        ),
        (count: 10, key: null),
      );
    });

    test('una serata dalla sua in poi che fa di più lo supera', () {
      expect(
        priorBestFromNights(nights, manualCount: 50, manualKey: '20261110'),
        (count: 60, key: '20261201'),
      );
    });

    test('la serata in cui è stato impostato conta, il pareggio no', () {
      expect(
        priorBestFromNights(
          const <String, int>{'20261124': 31},
          manualCount: 30,
          manualKey: '20261124',
        ),
        (count: 31, key: '20261124'),
      );
      expect(
        priorBestFromNights(
          const <String, int>{'20261124': 30},
          manualCount: 30,
          manualKey: '20261124',
        ),
        (count: 30, key: null),
      );
    });

    test('un numero senza la sua finestra non vale', () {
      expect(priorBestFromNights(nights, manualCount: 5), (
        count: 60,
        key: '20261201',
      ));
    });
  });
}
