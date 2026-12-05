/// Un grafico a barre, disegnato a mano (v5).
///
/// Ai grafici dell'andamento bastano le barre: niente pacchetto di charting
/// (una dipendenza in più, costruita su `flutter/material` che il progetto ha
/// lasciato per `material_ui`), e palette e font restano quelli del brand.
/// Barre rosse, quella da notare in oro; griglia navy; numeri in Passion One
/// come il numerone, etichette in Oswald.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../config.dart';

/// Una barra: l'etichetta sotto, il valore (che si scrive arrotondato) e se
/// va evidenziata.
@immutable
class BarDatum {
  const BarDatum({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final num value;
  final bool highlight;

  @override
  bool operator ==(Object other) =>
      other is BarDatum &&
      other.label == label &&
      other.value == value &&
      other.highlight == highlight;

  @override
  int get hashCode => Object.hash(label, value, highlight);
}

class BarChart extends StatelessWidget {
  const BarChart({super.key, required this.bars});

  final List<BarDatum> bars;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(painter: _BarChartPainter(bars), size: Size.infinite),
    );
  }
}

/// Il primo numero "tondo" (1; 1,5; 2; 2,5; 3; 4; 5; 6; 8 × 10ⁿ) non sotto
/// [value]: la cima della griglia. Passi fitti, così la barra più alta
/// riempie almeno due terzi del grafico invece di fermarsi a metà.
@visibleForTesting
double niceCeiling(double value) {
  if (value <= 0) return 1;
  final double magnitude = math
      .pow(10, (math.log(value) / math.ln10).floor())
      .toDouble();
  for (final double step in kChartCeilingSteps) {
    if (step * magnitude >= value) return step * magnitude;
  }
  return 10 * magnitude;
}

/// Se la barra [index] scrive la sua etichetta: una ogni [every] barre, più
/// quelle [highlighted] (sempre). Un'etichetta normale troppo vicina a una
/// evidenziata si toglie, se no le date si accavallano.
@visibleForTesting
bool showsLabel(int index, int every, List<int> highlighted) {
  if (highlighted.contains(index)) return true;
  if (index % every != 0) return false;
  return !highlighted.any((int h) => (index - h).abs() < every);
}

class _BarChartPainter extends CustomPainter {
  _BarChartPainter(this.bars);

  final List<BarDatum> bars;

  static const TextStyle _labelStyle = TextStyle(
    fontFamily: kBrandFont,
    fontWeight: FontWeight.w700,
    fontSize: kChartLabelSize,
    color: kBadgeLabelColor,
  );

  static const TextStyle _valueStyle = TextStyle(
    fontFamily: kCounterFont,
    fontWeight: FontWeight.w700,
    fontSize: kChartValueSize,
    color: kTextColor,
  );

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty || size.isEmpty) return;

    final double top = kChartValueBand;
    final double bottom = size.height - kChartLabelBand;
    final double height = bottom - top;
    if (height <= 0) return;

    final double maxValue = bars
        .map((BarDatum b) => b.value.toDouble())
        .fold(0, math.max);
    final double ceiling = niceCeiling(maxValue);

    // La griglia: righe orizzontali, la base più marcata.
    final Paint grid = Paint()
      ..color = kSurfaceNavy
      ..strokeWidth = 1;
    for (int i = 1; i <= kChartGridLines; i++) {
      final double y = bottom - height * i / kChartGridLines;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    canvas.drawLine(
      Offset(0, bottom),
      Offset(size.width, bottom),
      grid..strokeWidth = 2,
    );

    final double slot = size.width / bars.length;
    final double barWidth = slot * (1 - kChartBarGapFraction);
    final int labelEvery = math.max(1, (kChartMinLabelSpacing / slot).ceil());
    final bool showValues = slot >= kChartMinValueSpacing;
    final List<int> highlighted = <int>[
      for (int i = 0; i < bars.length; i++)
        if (bars[i].highlight) i,
    ];

    for (int i = 0; i < bars.length; i++) {
      final BarDatum bar = bars[i];
      final double centre = slot * (i + 0.5);
      final double value = math.max(0, bar.value.toDouble());
      final double barHeight = height * value / ceiling;

      if (barHeight > 0) {
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(
              centre - barWidth / 2,
              bottom - barHeight,
              barWidth,
              barHeight,
            ),
            topLeft: const Radius.circular(kChartBarRadius),
            topRight: const Radius.circular(kChartBarRadius),
          ),
          Paint()..color = bar.highlight ? kCelebrationGold : kPrimaryRed,
        );
      }

      // Il valore sopra la barra, se c'è posto (o se è la barra da notare).
      if (value > 0 && (showValues || bar.highlight)) {
        _drawText(
          canvas,
          '${value.round()}',
          bar.highlight
              ? _valueStyle.copyWith(color: kCelebrationGold)
              : _valueStyle,
          Offset(centre, bottom - barHeight - 4),
          above: true,
        );
      }

      // L'etichetta sotto: una ogni tanto se le barre sono tante, ma quella
      // da notare sempre, e le vicine le fanno posto.
      if (showsLabel(i, labelEvery, highlighted)) {
        _drawText(
          canvas,
          bar.label,
          bar.highlight
              ? _labelStyle.copyWith(color: kCelebrationGold)
              : _labelStyle,
          Offset(centre, bottom + 6),
        );
      }
    }
  }

  void _drawText(
    Canvas canvas,
    String text,
    TextStyle style,
    Offset anchor, {
    bool above = false,
  }) {
    final TextPainter painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    painter.paint(
      canvas,
      Offset(
        anchor.dx - painter.width / 2,
        above ? anchor.dy - painter.height : anchor.dy,
      ),
    );
    painter.dispose();
  }

  @override
  bool shouldRepaint(_BarChartPainter oldDelegate) =>
      !listEquals(oldDelegate.bars, bars);
}
