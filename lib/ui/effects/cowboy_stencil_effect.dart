/// Effetto delle decine — lo stencil del cowboy (v6).
///
/// A ogni decina che non sia un multiplo di 100 (10, 20 … 90, 110 …) il
/// personaggio, ritagliato dall'illustrazione del committente, entra
/// dall'angolo in basso a destra scorrendo verso sinistra, resta un attimo
/// appoggiato sulla bandierina olandese e se ne torna da dove è venuto. Il
/// "Yeehaw!" lo suona il motore (catalogo).
///
/// È scenografia pura (regola d'oro 2): radice [IgnorePointer], sotto si
/// continua a contare.
library;

import 'package:material_ui/material_ui.dart';

import '../../config.dart';

Widget buildCowboyStencilOverlay(BuildContext context) =>
    const _CowboyStencil();

/// Quanto lo stencil è ancora fuori scena verso destra, all'avanzamento
/// [t] (da 0 a 1): 1 = tutto fuori dal bordo destro, 0 = a riposo.
///
/// Entra con un filo di rimbalzo (easeOutBack, che può scendere poco sotto
/// lo 0: sconfina appena a sinistra e torna), resta fermo, poi esce
/// accelerando verso destra.
double cowboyStencilOffscreen(double t) {
  final double p = t.clamp(0.0, 1.0);
  if (p < kCowboyStencilInFraction) {
    return 1 - Curves.easeOutBack.transform(p / kCowboyStencilInFraction);
  }
  final double outStart = 1 - kCowboyStencilOutFraction;
  if (p > outStart) {
    return Curves.easeInCubic.transform(
      (p - outStart) / kCowboyStencilOutFraction,
    );
  }
  return 0;
}

class _CowboyStencil extends StatefulWidget {
  const _CowboyStencil();

  @override
  State<_CowboyStencil> createState() => _CowboyStencilState();
}

class _CowboyStencilState extends State<_CowboyStencil>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: kCowboyStencilDuration,
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final Size screen = constraints.biggest;
          if (!screen.isFinite || screen.isEmpty) {
            return const SizedBox.shrink();
          }
          final double height = screen.height * kCowboyStencilHeightFraction;
          final double width = height * kCowboyStencilAspect;
          // Da fuori scena a riposo: larghezza dello stencil più il margine.
          final double travel = width + kCowboyStencilRightMargin;
          // L'asset è 681x720: senza cacheHeight verrebbe decodificato a
          // piena risoluzione e poi scalato (P1 dell'audit prestazioni).
          final int cacheHeight =
              (height * MediaQuery.devicePixelRatioOf(context)).round();

          return Stack(
            children: <Widget>[
              Positioned(
                right: kCowboyStencilRightMargin,
                bottom: kDutchFlagHeight,
                width: width,
                height: height,
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (BuildContext context, Widget? child) =>
                        Transform.translate(
                          offset: Offset(
                            travel * cowboyStencilOffscreen(_controller.value),
                            0,
                          ),
                          child: child,
                        ),
                    child: Image.asset(
                      kImgCowboyStencil,
                      fit: BoxFit.contain,
                      alignment: Alignment.bottomCenter,
                      cacheHeight: cacheHeight,
                      // Un asset mancante non deve mai rompere la scena.
                      errorBuilder: (BuildContext _, Object _, StackTrace? _) =>
                          const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
