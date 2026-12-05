/// RECORD — Let's celebrate! La festa del record del giorno (v5).
///
/// Il committente voleva festeggiare di più: una scritta grossa e invadente
/// che resta un minuto. La scena ha due tempi:
/// 1. **la presa** ([kRecordBannerTakeoverDuration]): la scritta copre tutto
///    lo schermo, numerone compreso, sotto un velo scuro, coi coriandoli che
///    sparano dagli angoli e la scritta che pulsa;
/// 2. **la fascia**: si ritira in alto, tra il badge del giornaliero e il
///    numerone, e ci resta ferma fino alla fine del minuto. Il numero torna
///    leggibile mentre si continua a contare.
///
/// Stato persistente del motore (`recordBannerActive`), non un effetto in
/// coda: lo accende e lo spegne [EffectsEngine]. La radice è un
/// [IgnorePointer]: i tap la attraversano e contano (regola d'oro 2).
library;

import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:flutter/widgets.dart';

import '../../config.dart';

/// Il rettangolo della scritta durante la presa: quasi tutto lo schermo.
Rect recordTakeoverRect(Size screen) => Rect.fromLTRB(
  screen.width * kRecordBannerTakeoverInsetX,
  screen.height * kRecordBannerTakeoverInsetY,
  screen.width * (1 - kRecordBannerTakeoverInsetX),
  screen.height * (1 - kRecordBannerTakeoverInsetY),
);

/// La fascia: parte sotto al badge OGGI/RECORD, che deve restare leggibile,
/// e finisce poco sopra al numerone.
Rect recordBandRect(Size screen) {
  const double top = kBadgeTop + kBadgeTextSize + kRecordBannerBandGap;
  final double bottom = math.max(
    top + 1,
    screen.height * kRecordBannerBandBottomFraction,
  );
  return Rect.fromLTRB(
    kRecordBannerBandSideInset,
    top,
    math.max(
      kRecordBannerBandSideInset + 1,
      screen.width - kRecordBannerBandSideInset,
    ),
    bottom,
  );
}

/// A che punto è la ritirata verso la fascia, dato il tempo dall'inizio
/// della scena: 0 per tutta la presa, poi sale fino a 1 e ci resta.
double recordRetreatProgress(Duration elapsed) {
  if (elapsed <= kRecordBannerTakeoverDuration) return 0;
  final double t =
      (elapsed - kRecordBannerTakeoverDuration).inMicroseconds /
      kRecordBannerRetreatDuration.inMicroseconds;
  return Curves.easeInOutCubic.transform(t.clamp(0.0, 1.0));
}

/// Colori dei coriandoli: gli stessi dei fuochi. Niente bianco puro, niente
/// rosa (UX_UI_SPEC → palette).
const List<Color> _confettiColors = <Color>[
  kCelebrationGold,
  kPrimaryRed,
  kTextColor,
  kAccentBlue,
];

const TextStyle _titleStyle = TextStyle(
  fontFamily: kDisplayFont,
  fontSize: kRecordBannerTitleSize,
  height: 1,
  color: kCelebrationGold,
  shadows: <Shadow>[
    Shadow(color: kPrimaryRed, blurRadius: 24),
    Shadow(color: kCelebrationGold, blurRadius: 48),
  ],
);

const TextStyle _subtitleStyle = TextStyle(
  fontFamily: kBrandFont,
  fontWeight: FontWeight.w700,
  fontSize: kRecordBannerSubtitleSize,
  height: 1.1,
  letterSpacing: 3,
  color: kTextColor,
  shadows: <Shadow>[Shadow(color: kBackground, blurRadius: 12)],
);

/// Nella fascia, in riga, il sottotitolo cresce: accanto a RECORD deve
/// leggersi da dietro al bancone.
final TextStyle _inlineSubtitleStyle = _subtitleStyle.copyWith(
  fontSize: kRecordBannerInlineSubtitleSize,
);

class RecordBanner extends StatefulWidget {
  const RecordBanner({super.key, required this.comboActive});

  /// C'è una combo in corso: nella fase a fascia la scritta si fa da parte,
  /// perché moltiplicatore e testi della combo stanno nella stessa zona.
  final bool comboActive;

  @override
  State<RecordBanner> createState() => _RecordBannerState();
}

class _RecordBannerState extends State<RecordBanner>
    with SingleTickerProviderStateMixin {
  /// Presa + ritirata. Solo `forward()`, mai `repeat()`: finita la
  /// ritirata la fascia è ferma e il tablet non ridisegna per un minuto.
  late final AnimationController _scene;
  late final ConfettiController _left;
  late final ConfettiController _right;

  @override
  void initState() {
    super.initState();
    _scene = AnimationController(
      vsync: this,
      duration: kRecordBannerTakeoverDuration + kRecordBannerRetreatDuration,
    )..forward();
    _left = ConfettiController(duration: kRecordBannerConfettiDuration)..play();
    _right = ConfettiController(duration: kRecordBannerConfettiDuration)
      ..play();
  }

  @override
  void dispose() {
    _scene.dispose();
    _left.dispose();
    _right.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final Size size = constraints.biggest;
          final Rect takeover = recordTakeoverRect(size);
          final Rect band = recordBandRect(size);
          return AnimatedBuilder(
            animation: _scene,
            builder: (BuildContext context, Widget? _) {
              final Duration elapsed = _scene.duration! * _scene.value;
              final double retreat = recordRetreatProgress(elapsed);
              final bool settled = retreat >= 1;
              return Stack(
                children: <Widget>[
                  if (!settled)
                    Positioned.fill(
                      child: Opacity(
                        opacity: 1 - retreat,
                        child: const _TakeoverBackdrop(),
                      ),
                    ),
                  if (!settled)
                    Positioned.fill(
                      child: Opacity(
                        opacity: 1 - retreat,
                        child: _ConfettiBlasts(left: _left, right: _right),
                      ),
                    ),
                  // Il fondo della fascia: entra con la ritirata.
                  if (retreat > 0)
                    Positioned.fromRect(
                      rect: band,
                      child: AnimatedOpacity(
                        opacity: settled && widget.comboActive
                            ? kRecordBannerComboDimOpacity
                            : retreat,
                        duration: kRecordBannerComboDimDuration,
                        child: const _BandBackdrop(),
                      ),
                    ),
                  Positioned.fromRect(
                    rect: Rect.lerp(takeover, band, retreat)!,
                    child: AnimatedOpacity(
                      opacity: settled && widget.comboActive
                          ? kRecordBannerComboDimOpacity
                          : 1,
                      duration: kRecordBannerComboDimDuration,
                      child: Transform.scale(
                        scale: _scale(elapsed, retreat),
                        child: RepaintBoundary(
                          child: FittedBox(child: _words(retreat)),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  /// Entrata elastica, poi una pulsazione che si spegne con la ritirata.
  double _scale(Duration elapsed, double retreat) {
    final double seconds = elapsed.inMicroseconds / 1e6;
    final double entrance = Curves.elasticOut.transform(
      (elapsed.inMicroseconds / kRecordBannerEntranceDuration.inMicroseconds)
          .clamp(0.0, 1.0),
    );
    final double pulse =
        1 +
        kRecordBannerPulseAmplitude *
            math.sin(2 * math.pi * kRecordBannerPulseHz * seconds) *
            (1 - retreat);
    return entrance * pulse;
  }

  /// Due righe durante la presa, una riga sola nella fascia (che è larga e
  /// bassa: in riga la scritta viene più grossa). Il cambio avviene a metà
  /// ritirata, in dissolvenza incrociata.
  Widget _words(double retreat) {
    if (retreat < 0.5) {
      return Opacity(
        opacity: 1 - retreat * 2,
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(kRecordBannerTitle, style: _titleStyle),
            Text(kRecordBannerSubtitle, style: _subtitleStyle),
          ],
        ),
      );
    }
    return Opacity(
      opacity: retreat * 2 - 1,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          const Text(kRecordBannerTitle, style: _titleStyle),
          const SizedBox(width: kRecordBannerInlineGap),
          Text(kRecordBannerSubtitle, style: _inlineSubtitleStyle),
        ],
      ),
    );
  }
}

/// Velo scuro e alone caldo: il numerone si intravede sotto la festa.
class _TakeoverBackdrop extends StatelessWidget {
  const _TakeoverBackdrop();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: kBackground.withValues(alpha: kRecordBannerVeilAlpha),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            radius: kComboGlowRadius,
            colors: <Color>[
              kCelebrationGold.withValues(alpha: 0.28),
              kPrimaryRed.withValues(alpha: 0.14),
              const Color(0x00000000),
            ],
            stops: const <double>[0.0, 0.45, 1.0],
          ),
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// Il fondo della fascia: scuro al centro, sfumato ai lati, filettato d'oro
/// sopra e sotto. Tiene leggibile la scritta su stagioni e combo.
class _BandBackdrop extends StatelessWidget {
  const _BandBackdrop();

  @override
  Widget build(BuildContext context) {
    final Color dark = kBackground.withValues(alpha: kRecordBannerBandAlpha);
    final Color rule = kCelebrationGold.withValues(alpha: 0.6);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[
            dark.withValues(alpha: 0),
            dark,
            dark,
            dark.withValues(alpha: 0),
          ],
          stops: const <double>[0, 0.12, 0.88, 1],
        ),
        border: Border.symmetric(
          horizontal: BorderSide(
            color: rule,
            width: kRecordBannerBandRuleWidth,
          ),
        ),
      ),
      child: const SizedBox.expand(),
    );
  }
}

/// Le due salve di coriandoli dagli angoli bassi, come i fuochi.
class _ConfettiBlasts extends StatelessWidget {
  const _ConfettiBlasts({required this.left, required this.right});

  final ConfettiController left;
  final ConfettiController right;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: <Widget>[
        Align(
          alignment: Alignment.bottomLeft,
          child: _blast(left, -kFireworksBlastAngle),
        ),
        Align(
          alignment: Alignment.bottomRight,
          child: _blast(right, -(math.pi - kFireworksBlastAngle)),
        ),
      ],
    );
  }

  // Stessa taratura dei fuochi dei multipli di 100: riuso, non una svista.
  Widget _blast(ConfettiController controller, double direction) {
    return ConfettiWidget(
      confettiController: controller,
      blastDirection: direction,
      emissionFrequency: kFireworksEmissionFrequency,
      numberOfParticles: kFireworksParticles,
      maxBlastForce: kFireworksBlastForceMax,
      minBlastForce: kFireworksBlastForceMin,
      particleDrag: kFireworksDrag,
      gravity: kFireworksGravity,
      colors: _confettiColors,
    );
  }
}
