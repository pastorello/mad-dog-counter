import 'package:flutter_test/flutter_test.dart';
import 'package:mad_dog_counter/config.dart';
import 'package:mad_dog_counter/ui/widgets/bar_chart.dart';

void main() {
  group('niceCeiling', () {
    test('senza valori positivi la cima è 1: niente divisioni per zero', () {
      expect(niceCeiling(0), 1);
      expect(niceCeiling(-5), 1);
    });

    test('un valore già tondo è la sua cima', () {
      expect(niceCeiling(1), 1);
      expect(niceCeiling(200), 200);
      expect(niceCeiling(3000), 3000);
    });

    test('sale al passo tondo successivo', () {
      expect(niceCeiling(28), 30);
      expect(niceCeiling(194), 200);
      expect(niceCeiling(254), 300);
      expect(niceCeiling(3088), 4000);
      expect(niceCeiling(9.5), 10);
    });

    test('la barra più alta riempie almeno due terzi del grafico', () {
      for (int value = 1; value <= 100000; value++) {
        final double ceiling = niceCeiling(value.toDouble());
        expect(ceiling, greaterThanOrEqualTo(value));
        expect(value / ceiling, greaterThan(0.6), reason: '$value');
      }
    });

    test('i passi finiscono a 10, così si passa alla decina dopo', () {
      expect(kChartCeilingSteps.last, 10);
    });
  });

  group('showsLabel', () {
    List<int> shown(int count, int every, List<int> highlighted) => <int>[
      for (int i = 0; i < count; i++)
        if (showsLabel(i, every, highlighted)) i,
    ];

    test('poche barre: tutte le etichette', () {
      expect(shown(7, 1, const <int>[5]), <int>[0, 1, 2, 3, 4, 5, 6]);
    });

    test('tante barre: una ogni N', () {
      expect(shown(10, 2, const <int>[]), <int>[0, 2, 4, 6, 8]);
    });

    test(
      'la barra evidenziata ha sempre la sua e le vicine le fanno posto',
      () {
        expect(shown(10, 2, const <int>[5]), <int>[0, 2, 5, 8]);
        expect(shown(10, 2, const <int>[4]), <int>[0, 2, 4, 6, 8]);
        expect(shown(30, 3, const <int>[16]), <int>[
          0,
          3,
          6,
          9,
          12,
          16,
          21,
          24,
          27,
        ]);
      },
    );
  });
}
