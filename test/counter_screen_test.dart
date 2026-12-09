import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mad_dog_counter/audio/sound_manager.dart';
import 'package:mad_dog_counter/config.dart';
import 'package:mad_dog_counter/data/counter_repository.dart';
import 'package:mad_dog_counter/state/counter_provider.dart';
import 'package:mad_dog_counter/ui/counter_screen.dart';
import 'package:mad_dog_counter/data/settings_repository.dart';
import 'package:mad_dog_counter/state/combo_machine.dart';
import 'package:confetti/confetti.dart';
import 'package:mad_dog_counter/ui/effects/boobs_digits.dart';
import 'package:mad_dog_counter/ui/effects/ciommo_slam.dart';
import 'package:mad_dog_counter/ui/effects/combo_overlay.dart';
import 'package:mad_dog_counter/ui/effects/combo_rain.dart';
import 'package:mad_dog_counter/ui/effects/idle_clouds.dart';
import 'package:mad_dog_counter/ui/effects/idle_face.dart';
import 'package:mad_dog_counter/ui/widgets/big_number.dart';
import 'package:mad_dog_counter/ui/widgets/panic_button.dart';
import 'package:mad_dog_counter/ui/widgets/homd_brand_mark.dart';
import 'package:mad_dog_counter/ui/widgets/homd_mark.dart';
import 'package:mad_dog_counter/ui/widgets/rolling_digit.dart';
import 'package:mad_dog_counter/ui/widgets/splash_overlay.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<LocalCounterRepository> repoWith(int total) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    kPrefsCounterTotal: total,
  });
  return LocalCounterRepository.open();
}

/// Orologio pilotato a mano: il debounce dei tap non deve dipendere da quanto
/// e' veloce la macchina che esegue i test.
class FakeClock {
  DateTime _now = DateTime(2026);

  DateTime call() => _now;

  void advance(Duration d) => _now = _now.add(d);
}

Future<FakeClock> pumpScreen(
  WidgetTester tester,
  CounterRepository repo, {
  SoundManager? sounds,
}) async {
  final FakeClock clock = FakeClock();
  final SettingsRepository settings = await SettingsRepository.open();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        counterRepositoryProvider.overrideWithValue(repo),
        settingsRepositoryProvider.overrideWithValue(settings),
        clockProvider.overrideWithValue(clock.call),
        if (sounds != null) soundManagerProvider.overrideWithValue(sounds),
      ],
      child: const MaterialApp(home: CounterScreen()),
    ),
  );
  await tester.pump();
  return clock;
}

/// I timbri di Ciommo e solo loro: dalla v6 alle decine entra anche lo
/// stencil del cowboy, che è un'altra immagine.
Finder ciommoStamps() => find.descendant(
  of: find.byType(CiommoSlamOverlay),
  matching: find.byType(Image),
);

void main() {
  testWidgets('mostra una cifra per ogni carattere del totale', (
    WidgetTester tester,
  ) async {
    await pumpScreen(tester, await repoWith(1234));
    for (final String digit in <String>['1', '2', '3', '4']) {
      expect(find.text(digit), findsOneWidget);
    }
  });

  testWidgets('un tap nella zona destra incrementa', (
    WidgetTester tester,
  ) async {
    final LocalCounterRepository repo = await repoWith(10);
    await pumpScreen(tester, repo);

    final Size size = tester.view.physicalSize / tester.view.devicePixelRatio;
    await tester.tapAt(Offset(size.width * 0.8, size.height / 2));
    await tester.pumpAndSettle();

    expect(repo.total, 11);
  });

  testWidgets('un tap nella zona sinistra decrementa', (
    WidgetTester tester,
  ) async {
    final LocalCounterRepository repo = await repoWith(10);
    await pumpScreen(tester, repo);

    final Size size = tester.view.physicalSize / tester.view.devicePixelRatio;
    await tester.tapAt(Offset(size.width * 0.1, size.height / 2));
    await tester.pumpAndSettle();

    expect(repo.total, 9);
  });

  testWidgets('a zero il tap di decremento non porta sotto zero', (
    WidgetTester tester,
  ) async {
    final LocalCounterRepository repo = await repoWith(0);
    await pumpScreen(tester, repo);

    final Size size = tester.view.physicalSize / tester.view.devicePixelRatio;
    await tester.tapAt(Offset(size.width * 0.1, size.height / 2));
    await tester.pumpAndSettle();

    expect(repo.total, 0);
    expect(
      find.text('0'),
      findsNWidgets(kCounterDigits),
      reason: 'a zero il tabellone mostra 000000',
    );
  });

  group('pulsante panico', () {
    testWidgets('il suo tap NON conta come incremento', (
      WidgetTester tester,
    ) async {
      final LocalCounterRepository repo = await repoWith(10);
      await pumpScreen(tester, repo);

      await tester.tap(find.byType(PanicButton));
      await tester.pump();

      expect(
        repo.total,
        10,
        reason: 'il kill switch tocca solo gli effetti, mai il contatore',
      );
    });

    testWidgets('mostra l esplosione a tutto schermo', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, await repoWith(10));
      expect(find.byType(PanicBlast), findsNothing);

      await tester.tap(find.byType(PanicButton));
      await tester.pump();

      expect(find.byType(PanicBlast), findsOneWidget);

      // L'esplosione si esaurisce da sola e lascia la schermata pulita.
      await tester.pump(kPanicBlastDuration);
      await tester.pumpAndSettle();
      expect(find.byType(PanicBlast), findsNothing);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('0'), findsNWidgets(kCounterDigits - 1));
    });

    testWidgets('sta sopra la zona +1: un tap sull angolo non incrementa', (
      WidgetTester tester,
    ) async {
      final LocalCounterRepository repo = await repoWith(10);
      await pumpScreen(tester, repo);

      // Tocco proprio nell'angolo alto destro, dove finisce la zona +1.
      final Size size = tester.view.physicalSize / tester.view.devicePixelRatio;
      await tester.tapAt(Offset(size.width - 20, 20));
      await tester.pump();

      expect(repo.total, 10);
    });
  });

  group('overlay della combo', () {
    /// Tap ravvicinati ma oltre il debounce: e' il tapping di una combo.
    Future<void> tapIncrement(
      WidgetTester tester,
      FakeClock clock,
      int times,
    ) async {
      final Size size = tester.view.physicalSize / tester.view.devicePixelRatio;
      for (int i = 0; i < times; i++) {
        await tester.tapAt(Offset(size.width * 0.8, size.height / 2));
        clock.advance(kTapDebounce * 2);
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    testWidgets('il moltiplicatore compare dal secondo tap', (
      WidgetTester tester,
    ) async {
      final FakeClock clock = await pumpScreen(tester, await repoWith(0));
      expect(find.text('x$kComboMinCount'), findsNothing);

      // Un tap solo non e' ancora una combo.
      await tapIncrement(tester, clock, 1);
      await tester.pump();
      expect(find.text('x1'), findsNothing);

      await tapIncrement(tester, clock, 1);
      await tester.pump();
      expect(find.text('x$kComboMinCount'), findsOneWidget);
    });

    /// I bicchierini che cadono. `ComboRain` sta sempre nell'albero (e' un
    /// evento a se', montato di suo in CounterScreen): quello che conta e'
    /// se sta disegnando qualcosa.
    Finder rainDrops() => find.descendant(
      of: find.byType(ComboRain),
      matching: find.byType(CustomPaint),
    );

    testWidgets('la pioggia di bicchierini parte con la combo', (
      WidgetTester tester,
    ) async {
      final FakeClock clock = await pumpScreen(tester, await repoWith(0));
      expect(rainDrops(), findsNothing, reason: 'a riposo non piove');

      await tapIncrement(tester, clock, kComboMinCount);
      await tester.pump();

      expect(rainDrops(), findsNWidgets(kComboRainDropCount));
    });

    /// La regressione da cui nasce questo giro: la pioggia si era mangiata i
    /// timbri. Sono due eventi distinti e devono convivere.
    testWidgets('pioggia e timbro di Ciommo convivono', (
      WidgetTester tester,
    ) async {
      final FakeClock clock = await pumpScreen(tester, await repoWith(0));
      await tapIncrement(tester, clock, kCiommoIntervalDefault);
      await tester.pump();

      expect(rainDrops(), findsNWidgets(kComboRainDropCount));
      expect(ciommoStamps(), findsOneWidget, reason: 'il timbro c e');
    });

    testWidgets('alla soglia compare il testo celebrativo', (
      WidgetTester tester,
    ) async {
      final FakeClock clock = await pumpScreen(tester, await repoWith(0));
      await tapIncrement(tester, clock, kComboThresholds[0]);
      await tester.pump();

      expect(find.text(kComboTexts[0]), findsOneWidget);
    });

    /// v3, dopo l'anteprima: i corpi delle due righe non sono più fissi, si
    /// ricavano dall'altezza del monitor e insieme ne prendono metà.
    testWidgets('le due righe della combo prendono meta monitor', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final FakeClock clock = await pumpScreen(tester, await repoWith(0));
      await tapIncrement(tester, clock, kComboThresholds[0]);
      await tester.pump();

      final double multiplier = tester
          .widget<Text>(find.text('x${kComboThresholds[0]}'))
          .style!
          .fontSize!;
      final double text = tester
          .widget<Text>(find.text(kComboTexts[0]))
          .style!
          .fontSize!;
      expect(
        multiplier + text,
        closeTo(1200 * kComboBlockHeightFraction, 1),
        reason: 'i corpi si ricavano dall altezza del monitor',
      );
    });

    testWidgets('al multiplo dell intervallo piomba il timbro gigante', (
      WidgetTester tester,
    ) async {
      final FakeClock clock = await pumpScreen(tester, await repoWith(0));
      expect(ciommoStamps(), findsNothing);

      await tapIncrement(tester, clock, kCiommoIntervalDefault - 1);
      await tester.pump();
      expect(
        ciommoStamps(),
        findsNothing,
        reason: 'sotto il multiplo niente timbro',
      );

      await tapIncrement(tester, clock, 1);
      await tester.pump();

      expect(
        ciommoStamps(),
        findsOneWidget,
        reason: 'un timbro al multiplo esatto',
      );
    });

    /// Il bagliore è dello schermo, non della sola area sotto il numerone:
    /// anche la fascia sinistra del -1 si deve scaldare.
    testWidgets('il bagliore copre tutto, zona -1 compresa', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final FakeClock clock = await pumpScreen(tester, await repoWith(0));
      await tapIncrement(tester, clock, kComboMinCount);
      await tester.pump();

      expect(
        tester.getRect(find.byKey(kComboGlowKey)),
        const Rect.fromLTWH(0, 0, 1920, 1200),
      );
    });

    /// Lo slam resta monumentale (DECISIONS → 02): dalla v4 è alto metà
    /// monitor e RESTA finché dura la combo. Può coprire un pezzo di
    /// numerone — è la battuta, non un bug.
    testWidgets('lo slam copre il numerone e resta finche dura la combo', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final FakeClock clock = await pumpScreen(tester, await repoWith(0));
      await tester.pump(kSplashHold);
      await tester.pumpAndSettle();

      await tapIncrement(tester, clock, kCiommoIntervalDefault);
      await tester.pump(kCiommoSlamInDuration);

      // Centro e taglia restano fermi sotto rotazione e scala: il rect di
      // layout si ricostruisce da lì (getRect darebbe il rect ruotato).
      final Rect timbro = Rect.fromCenter(
        center: tester.getCenter(ciommoStamps()),
        width: tester.getSize(ciommoStamps()).width,
        height: tester.getSize(ciommoStamps()).height,
      );
      final Rect numerone = tester.getRect(find.byType(BigNumber));
      expect(
        timbro.overlaps(numerone),
        isTrue,
        reason: 'il timbro piomba sopra le cifre',
      );
      // getSize legge il layout, non il rect ruotato. L'asset è ritagliato
      // al filo della line-art: l'altezza del box È quella del disegno.
      expect(
        tester.getSize(ciommoStamps()).height,
        closeTo(1200 * 0.5, 1),
        reason: 'il timbro e alto meta schermo',
      );

      // Un tap in mezzo tiene viva la combo (finestra 2 s) senza cambiare
      // il serial (6 ~/ 5 == 1): il timbro non sfuma, resta lì.
      await tapIncrement(tester, clock, 1);
      await tester.pump(kComboWindow * 0.9);
      expect(ciommoStamps(), findsOneWidget);
      final Opacity pieno = tester.widget<Opacity>(
        find.ancestor(of: ciommoStamps(), matching: find.byType(Opacity)).first,
      );
      expect(pieno.opacity, 1, reason: 'finche dura la combo il timbro resta');

      // Finita la combo sfuma con lei e poi si smonta.
      await tester.pump(kComboWindow * 0.1);
      await tester.pump();
      await tester.pump(kComboDismissDelay);
      await tester.pump();
      expect(ciommoStamps(), findsNothing);
    });

    /// Il giro dei tre posti (v3), tutti alti metà monitor e tutti a video
    /// insieme (v4): sinistra, destra, centro. I laterali si appoggiano
    /// sulla bandierina; il centrale sta tutto sotto la scritta della combo.
    testWidgets('i timbri si accumulano: sinistra, destra, poi al centro', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // Si parte da 4: il primo timbro cade a 9, prima della decina. Al 10
      // entra Frank (v6), che finché resta in scena si prende il posto di
      // destra: per vedere il timbro di destra lo si lascia uscire.
      final FakeClock clock = await pumpScreen(tester, await repoWith(4));
      await tester.pump(kSplashHold);
      await tester.pumpAndSettle();

      final Finder timbri = ciommoStamps();
      Offset centro(int i) => tester.getCenter(timbri.at(i));
      double altezza(int i) => tester.getSize(timbri.at(i)).height;

      void expectSideOnFlag(int i, String posto) {
        expect(
          altezza(i),
          closeTo(1200 * 0.5, 1),
          reason: 'il timbro $posto e alto meta schermo',
        );
        expect(
          centro(i).dy + altezza(i) * kCiommoSlamReachDown,
          lessThanOrEqualTo(1200 - kDutchFlagHeight + 0.5),
          reason: 'il timbro $posto, ruotato, non scavalca la bandierina',
        );
      }

      // Primo multiplo: timbro a sinistra.
      await tapIncrement(tester, clock, kCiommoIntervalDefault);
      await tester.pump(kCiommoSlamInDuration);
      expect(timbri, findsOneWidget);
      expect(centro(0).dx, lessThan(1920 / 3), reason: 'il primo a sinistra');
      expectSideOnFlag(0, 'a sinistra');

      // Al 10 entra Frank: la combo resta viva con un tap a metà, intanto
      // lui esce.
      await tapIncrement(tester, clock, 1);
      for (int i = 0; i < 2; i++) {
        clock.advance(kCowboyStencilDuration ~/ 2);
        await tester.pump(kCowboyStencilDuration ~/ 2);
        await tapIncrement(tester, clock, 1);
      }
      await tester.pump(kCiommoSlamInDuration);

      // Secondo multiplo: quello a sinistra resta, arriva quello a destra.
      await tapIncrement(tester, clock, kCiommoIntervalDefault - 3);
      await tester.pump(kCiommoSlamInDuration);
      expect(timbri, findsNWidgets(2), reason: 'il primo non se ne va');
      expect(centro(1).dx, greaterThan(1920 * 2 / 3), reason: 'a destra');
      expectSideOnFlag(1, 'a destra');

      // Terzo multiplo: al centro, grande quanto gli altri, sotto la
      // scritta della combo.
      await tapIncrement(tester, clock, kCiommoIntervalDefault);
      await tester.pump(kCiommoSlamInDuration);
      expect(timbri, findsNWidgets(3), reason: 'tre timbri insieme');
      expect(centro(2).dx, closeTo(1920 / 2, 1), reason: 'il terzo e centrato');
      expect(altezza(2), closeTo(1200 * 0.5, 1));
      final double fondoScritta = find
          .descendant(
            of: find.byType(ComboOverlay),
            matching: find.byType(Text),
          )
          .evaluate()
          .map((Element e) => tester.getRect(find.byWidget(e.widget)).bottom)
          .reduce((double a, double b) => a > b ? a : b);
      expect(
        centro(2).dy - altezza(2) * kCiommoSlamReachUp,
        greaterThanOrEqualTo(fondoScritta),
        reason: 'il cappello del timbro centrale sta sotto la scritta',
      );

      // Quarto multiplo: il giro ricomincia, sempre tre timbri a video.
      // Strada facendo si passa dal 20: finché c'è Frank il timbro di
      // destra gli lascia il posto, poi torna.
      await tapIncrement(tester, clock, kCiommoIntervalDefault);
      await tester.pump(kCiommoSlamInDuration);
      expect(timbri, findsNWidgets(2), reason: 'a destra adesso c e Frank');
      for (int i = 0; i < 2; i++) {
        clock.advance(kCowboyStencilDuration ~/ 2);
        await tester.pump(kCowboyStencilDuration ~/ 2);
        await tapIncrement(tester, clock, 1);
      }
      expect(timbri, findsNWidgets(3), reason: 'uno per posto, mai di piu');
    });

    testWidgets('lo slam non intercetta i tap: sotto si continua a contare', (
      WidgetTester tester,
    ) async {
      final LocalCounterRepository repo = await repoWith(0);
      final FakeClock clock = await pumpScreen(tester, repo);

      await tapIncrement(tester, clock, kCiommoIntervalDefault);
      await tester.pump(kCiommoSlamInDuration);
      expect(ciommoStamps(), findsOneWidget);

      await tapIncrement(tester, clock, 2);
      expect(
        repo.total,
        kCiommoIntervalDefault + 2,
        reason: 'il timbro e scenografia: il conteggio non si ferma mai',
      );
    });

    testWidgets('scaduta la finestra la combo sfuma via, poi si smonta', (
      WidgetTester tester,
    ) async {
      final FakeClock clock = await pumpScreen(tester, await repoWith(0));
      // Fuori lo splash: ha un suo AnimatedOpacity, che confonderebbe le
      // asserzioni piu' sotto se fosse ancora a meta' dissolvenza.
      await tester.pump(kSplashHold);
      await tester.pumpAndSettle();

      await tapIncrement(tester, clock, kComboThresholds[0]);
      await tester.pump();
      expect(find.text(kComboTexts[0]), findsOneWidget);

      await tester.pump(kComboWindow);
      await tester.pump();

      // Il testo esce di scena con la dissolvenza, non di scatto: resta nel
      // tree mentre l'opacita' scende.
      final ComboOverlay overlay = tester.widget<ComboOverlay>(
        find.byType(ComboOverlay),
      );
      expect(overlay.combo, ComboState.idle);
      expect(find.text(kComboTexts[0]), findsOneWidget);

      // Solo quello dell'overlay: la pioggia ha il suo, ed e' un evento a
      // parte con la sua dissolvenza.
      final Finder overlayFade = find.descendant(
        of: find.byType(ComboOverlay),
        matching: find.byType(AnimatedOpacity),
      );

      await tester.pump(kComboFadeDuration);
      expect(tester.widget<AnimatedOpacity>(overlayFade).opacity, 0);
      // A dissolvenza visiva conclusa e' ancora montato: si smonta solo
      // dopo kComboDismissDelay, non subito (il margine copre anche
      // l'uscita dei timbri).
      expect(overlayFade, findsOneWidget);

      // A dissolvenza (bagliore/testo e timbri) davvero conclusa, l'overlay
      // si smonta: non resta in scena per sempre (P3 dell'audit
      // prestazioni). Lo smontaggio e' un Timer, non un'animazione: non
      // schedula frame da solo, quindi va superato con un pump esplicito e
      // non con pumpAndSettle (che si fermerebbe appena i ticker si
      // esauriscono).
      await tester.pump(kComboDismissDelay - kComboFadeDuration);
      expect(overlayFade, findsNothing);
      expect(find.text(kComboTexts[0]), findsNothing);
      // Anche la pioggia si smonta per conto suo, senza restare a girare a
      // vuoto per il resto della sessione.
      expect(rainDrops(), findsNothing);
    });
  });

  group('Frank e i timbri di Ciommo (v6)', () {
    Future<void> tapIncrement(
      WidgetTester tester,
      FakeClock clock,
      int times,
    ) async {
      final Size size = tester.view.physicalSize / tester.view.devicePixelRatio;
      for (int i = 0; i < times; i++) {
        await tester.tapAt(Offset(size.width * 0.8, size.height / 2));
        clock.advance(kTapDebounce * 2);
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    testWidgets('quando esce Frank il timbro di destra non c e', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // Da 10, dieci tap di combo: al 15 il timbro a sinistra, al 20 quello
      // di destra cadrebbe insieme a Frank.
      final FakeClock clock = await pumpScreen(tester, await repoWith(10));
      await tester.pump(kSplashHold);
      await tester.pumpAndSettle();

      await tapIncrement(tester, clock, kCiommoIntervalDefault);
      await tester.pump(kCiommoSlamInDuration);
      expect(ciommoStamps(), findsOneWidget, reason: 'il primo, a sinistra');

      await tapIncrement(tester, clock, kCiommoIntervalDefault);
      await tester.pump(kCiommoSlamInDuration);
      expect(
        ciommoStamps(),
        findsOneWidget,
        reason: 'a destra c e Frank, non il timbro',
      );
      expect(tester.getCenter(ciommoStamps()).dx, lessThan(1920 / 3));

      // Frank se ne va ma la combo e ancora viva (un tap ogni tanto): il
      // timbro di destra non spunta in ritardo.
      for (int i = 0; i < 3; i++) {
        clock.advance(const Duration(milliseconds: 900));
        await tester.pump(const Duration(milliseconds: 900));
        await tapIncrement(tester, clock, 1);
      }
      expect(
        ciommoStamps(),
        findsOneWidget,
        reason: 'Frank e uscito, il timbro di destra resta ceduto',
      );

      await tester.pump(kComboWindow * 2);
      await tester.pumpAndSettle();
    });
  });

  group('numerone', () {
    /// Il totale vero del pub e' a sei cifre: se il numerone non si adatta
    /// alla larghezza, sfora lo schermo proprio sul device di produzione.
    testWidgets('un totale a sei cifre non sfora la larghezza', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpScreen(tester, await repoWith(239338));
      await tester.pumpAndSettle();

      // Un overflow di RenderFlex verrebbe raccolto come eccezione del test.
      expect(tester.takeException(), isNull);
      expect(find.text('9'), findsOneWidget);
    });

    /// Con gli zeri davanti gli slot sono sempre sei, quindi il numerone non
    /// cambia piu' dimensione da un totale all'altro: e' un tabellone fisso.
    testWidgets('la dimensione non dipende dal totale', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpScreen(tester, await repoWith(7));
      await tester.pumpAndSettle();
      expect(
        find.text('0'),
        findsNWidgets(kCounterDigits - 1),
        reason: 'il 7 arriva imbottito di zeri',
      );
      final double conUnaCifra = tester
          .widget<Text>(find.text('7'))
          .style!
          .fontSize!;

      await pumpScreen(tester, await repoWith(239338));
      await tester.pumpAndSettle();
      final double conSeiCifre = tester
          .widget<Text>(find.text('2'))
          .style!
          .fontSize!;

      expect(conUnaCifra, conSeiCifre);
      expect(
        conUnaCifra,
        1920 * kBigNumberWidthFraction / kCounterDigits / kDigitSlotRatio,
        reason: 'con sei slot comanda sempre la larghezza',
      );
    });
  });

  group('easter egg a schermo', () {
    Future<void> tapOnce(WidgetTester tester) async {
      final Size size = tester.view.physicalSize / tester.view.devicePixelRatio;
      await tester.tapAt(Offset(size.width * 0.8, size.height / 2));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
    }

    testWidgets('arrivare a 100 accende i fuochi', (WidgetTester tester) async {
      await pumpScreen(tester, await repoWith(99));
      expect(find.byType(ConfettiWidget), findsNothing);

      await tapOnce(tester);

      expect(find.byType(ConfettiWidget), findsWidgets);
      await tester.pump(kFireworksDuration);
      await tester.pumpAndSettle();
    });

    testWidgets('lo strike scrive STRIKE! in alto', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, await repoWith(999));
      expect(find.text(kStrikeText), findsNothing);

      await tapOnce(tester);
      // La parola arriva con la palla, non prima.
      expect(find.text(kStrikeText), findsNothing);

      await tester.pump(kStrikeImpactDelay);
      expect(find.text(kStrikeText), findsOneWidget);

      await tester.pump(kStrikeDuration);
      await tester.pumpAndSettle();
      expect(find.text(kStrikeText), findsNothing);
    });

    testWidgets('a 20 lo stencil del cowboy entra da in basso a destra', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final Finder stencil = find.byWidgetPredicate((Widget w) {
        if (w is! Image) return false;
        final ImageProvider<Object> image = w.image;
        final ImageProvider<Object> inner = image is ResizeImage
            ? image.imageProvider
            : image;
        return inner is AssetImage && inner.assetName == kImgCowboyStencil;
      });

      await pumpScreen(tester, await repoWith(19));
      await tester.pump(kSplashHold);
      await tester.pumpAndSettle();
      expect(stencil, findsNothing);

      await tapOnce(tester);
      expect(stencil, findsOneWidget);
      // Appena partito e' quasi tutto fuori dal bordo destro...
      final double startLeft = tester.getRect(stencil).left;
      expect(startLeft, greaterThan(1920 * 0.85));

      // A meta' scena e' fermo nell'angolo in basso a destra, appoggiato
      // sulla bandierina.
      await tester.pump(kCowboyStencilDuration ~/ 2);
      final Rect rest = tester.getRect(stencil);
      expect(rest.right, closeTo(1920 - kCowboyStencilRightMargin, 1));
      expect(rest.bottom, closeTo(1200 - kDutchFlagHeight, 1));
      expect(rest.height, closeTo(1200 * kCowboyStencilHeightFraction, 1));
      // ...e per arrivarci e' scivolato verso sinistra.
      expect(rest.left, lessThan(startLeft));

      await tester.pump(kCowboyStencilDuration);
      await tester.pumpAndSettle();
      expect(stencil, findsNothing, reason: 'se ne va a fine effetto');
    });

    testWidgets('arrivare a 1000 fa lo strike, non i fuochi', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, await repoWith(999));
      await tapOnce(tester);

      expect(
        find.byType(ConfettiWidget),
        findsNothing,
        reason: 'lo strike assorbe i fuochi',
      );
      // La palla e' l'unico CustomPaint dell'overlay dello strike.
      expect(find.byType(CustomPaint), findsWidgets);

      await tester.pump(kStrikeDuration);
      await tester.pumpAndSettle();
    });

    testWidgets('scendere a 100 non accende niente', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, await repoWith(101));

      final Size size = tester.view.physicalSize / tester.view.devicePixelRatio;
      await tester.tapAt(Offset(size.width * 0.1, size.height / 2));
      await tester.pump();

      expect(find.byType(ConfettiWidget), findsNothing);
    });

    testWidgets('salire su una coppia di 8 trasforma le cifre', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, await repoWith(87));
      expect(find.byType(BoobsDigits), findsNothing);

      await tapOnce(tester); // 88
      await tester.pump(kBoobsMorphDuration);

      expect(find.byType(BoobsDigits), findsOneWidget);
    });

    testWidgets('quando la coppia si rompe le cifre tornano normali', (
      WidgetTester tester,
    ) async {
      final LocalCounterRepository repo = await repoWith(87);
      final FakeClock clock = await pumpScreen(tester, repo);

      await tapOnce(tester); // 88
      await tester.pump(kBoobsMorphDuration);
      expect(find.byType(BoobsDigits), findsOneWidget);

      clock.advance(kTapDebounce * 2);
      await tapOnce(tester); // 89: la coppia sparisce
      await tester.pump(kBoobsMorphDuration);
      await tester.pumpAndSettle();

      expect(find.byType(BoobsDigits), findsNothing);
      expect(repo.total, 89);
    });

    testWidgets('in 888 si trasforma una coppia sola', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, await repoWith(887));
      await tapOnce(tester); // 888
      await tester.pump(kBoobsMorphDuration);

      expect(find.byType(BoobsDigits), findsOneWidget);
      expect(
        find.text('8'),
        findsWidgets,
        reason: 'il terzo 8 resta una cifra',
      );
    });

    /// La v3 della scena: dopo morph, posa ed espansione fino ai bordi, le
    /// tette spariscono da sole anche se il totale resta fermo su 88.
    testWidgets('le tette esplodono a tutto schermo e poi spariscono', (
      WidgetTester tester,
    ) async {
      final LocalCounterRepository repo = await repoWith(87);
      await pumpScreen(tester, repo);

      await tapOnce(tester); // 88
      await tester.pump(kBoobsMorphDuration);
      expect(find.byType(BoobsDigits), findsOneWidget);

      // Il ticker di posa+espansione parte col primo frame dopo il morph.
      await tester.pump();

      // A metà di posa+espansione il disegno è ancora in scena.
      await tester.pump(kBoobsBlowUpDuration * 0.5);
      expect(find.byType(BoobsDigits), findsOneWidget);

      // A corsa finita la scena si chiude da sola: nessun tap in mezzo. Il
      // controller completa al primo tick OLTRE la durata, da qui i 32 ms.
      await tester.pump(kBoobsBlowUpDuration * 0.5);
      await tester.pump(const Duration(milliseconds: 32));

      expect(repo.total, 88, reason: 'il totale non si e mosso');
      expect(
        find.byType(BoobsDigits),
        findsNothing,
        reason: 'niente tette parcheggiate sull 88 fermo',
      );
      expect(
        find.text('8'),
        findsNWidgets(2),
        reason: 'le cifre sono tornate cifre',
      );
    });

    /// La v4 della scena: il disegno vive nell'Overlay dell'app, sopra a
    /// tutto, e a fine corsa è alto quanto lo schermo.
    testWidgets('le tette passano sopra a tutto e arrivano ai bordi', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpScreen(tester, await repoWith(87));
      await tester.pump(kSplashHold);
      await tester.pumpAndSettle();

      await tapOnce(tester); // 88
      await tester.pump(kBoobsMorphDuration);
      await tester.pump();

      // Il disegno non sta nell'albero di rendering della schermata (dove
      // combo, timbri, marchio e splash gli passerebbero davanti): sta
      // nell'Overlay, dipinto dopo tutta la route.
      final RenderBox disegno = tester.renderObject<RenderBox>(
        find.byKey(kBoobsDrawingKey),
      );
      final RenderObject schermata = tester.renderObject(find.byType(Scaffold));
      bool sottoLaSchermata = false;
      for (RenderObject? p = disegno.parent; p != null; p = p.parent) {
        if (p == schermata) sottoLaSchermata = true;
      }
      expect(sottoLaSchermata, isFalse, reason: 'nessun layer gli sta sopra');

      // Appena prima della fine: il contorno disegnato tocca sopra e sotto.
      await tester.pump(kBoobsBlowUpDuration * 0.99);
      final RenderBox finale = tester.renderObject<RenderBox>(
        find.byKey(kBoobsDrawingKey),
      );
      final Rect aSchermo = MatrixUtils.transformRect(
        finale.getTransformTo(null),
        boobsPaintedBounds(finale.size),
      );
      expect(aSchermo.top, closeTo(0, 2), reason: 'tocca il bordo alto');
      expect(aSchermo.bottom, closeTo(1200, 2), reason: 'e quello basso');
      expect(aSchermo.center.dx, closeTo(1920 / 2, 2), reason: 'centrata');
    });

    testWidgets('le tette sopra a tutto non rubano i tap', (
      WidgetTester tester,
    ) async {
      final LocalCounterRepository repo = await repoWith(87);
      final FakeClock clock = await pumpScreen(tester, repo);

      await tapOnce(tester); // 88
      await tester.pump(kBoobsMorphDuration);
      await tester.pump();
      await tester.pump(kBoobsBlowUpDuration * 0.6);
      expect(find.byKey(kBoobsDrawingKey), findsOneWidget);

      clock.advance(kTapDebounce * 2);
      await tapOnce(tester);
      expect(repo.total, 89, reason: 'il tap attraversa il disegno e conta');
    });
  });

  group('faccina annoiata', () {
    // La faccina respira in loop, quindi pumpAndSettle non tornerebbe mai:
    // qui si avanza sempre a colpi di pump espliciti.
    testWidgets('compare dopo i minuti di inattivita', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, await repoWith(42));
      expect(find.byType(IdleFace), findsNothing);

      await tester.pump(const Duration(minutes: kIdleMinutesDefault));
      await tester.pump();

      expect(find.byType(IdleFace), findsOneWidget);
    });

    testWidgets(
      'le nuvole compaiono con la faccina e spariscono al risveglio',
      (WidgetTester tester) async {
        final LocalCounterRepository repo = await repoWith(42);
        await pumpScreen(tester, repo);
        expect(find.byType(IdleClouds), findsNothing);

        await tester.pump(const Duration(minutes: kIdleMinutesDefault));
        await tester.pump();
        expect(find.byType(IdleClouds), findsOneWidget);

        final Size size =
            tester.view.physicalSize / tester.view.devicePixelRatio;
        await tester.tapAt(Offset(size.width * 0.8, size.height / 2));
        await tester.pump();

        // Il cielo si schiarisce subito: la faccina e' ancora in scena a
        // esplodere di gioia, le nuvole no.
        expect(find.byType(IdleFace), findsOneWidget);
        expect(find.byType(IdleClouds), findsNothing);
      },
    );

    testWidgets('sta in cima, non in mezzo al numerone', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpScreen(tester, await repoWith(10));
      await tester.pump(const Duration(minutes: kIdleMinutesDefault));
      await tester.pump();

      expect(find.byType(IdleFace), findsOneWidget);
      // IdleFace occupa tutto lo schermo: quello che conta è dove finisce il
      // disegno, cioè il riquadro da kIdleFaceSize.
      final Rect faccia = tester.getRect(
        find.descendant(
          of: find.byType(IdleFace),
          matching: find.byWidgetPredicate(
            (Widget w) => w is SizedBox && w.height == kIdleFaceSize,
          ),
        ),
      );
      expect(
        faccia.center.dy,
        lessThan(1200 / 2),
        reason: 'la faccina vive nella metà alta dello schermo',
      );
      expect(faccia.top, closeTo(kIdleFaceTop, 12), reason: 'sta in cima');
    });

    testWidgets('un tap la sveglia e la manda via', (
      WidgetTester tester,
    ) async {
      final LocalCounterRepository repo = await repoWith(42);
      await pumpScreen(tester, repo);
      await tester.pump(const Duration(minutes: kIdleMinutesDefault));
      await tester.pump();
      expect(find.byType(IdleFace), findsOneWidget);

      final Size size = tester.view.physicalSize / tester.view.devicePixelRatio;
      await tester.tapAt(Offset(size.width * 0.8, size.height / 2));
      await tester.pump();

      // Durante il risveglio e' ancora in scena: sta esplodendo di gioia.
      expect(find.byType(IdleFace), findsOneWidget);
      expect(tester.widget<IdleFace>(find.byType(IdleFace)).waking, isTrue);

      await tester.pump(kIdleWakeDuration);
      await tester.pump();

      expect(find.byType(IdleFace), findsNothing);
      expect(repo.total, 43, reason: 'il tap che sveglia conta comunque');
    });

    testWidgets('non compare finche si continua a contare', (
      WidgetTester tester,
    ) async {
      final FakeClock clock = await pumpScreen(tester, await repoWith(0));
      final Size size = tester.view.physicalSize / tester.view.devicePixelRatio;

      // Un tap ogni mezzo tempo di attesa: il conto non arriva mai in fondo.
      for (int i = 0; i < 4; i++) {
        await tester.pump(const Duration(minutes: kIdleMinutesDefault ~/ 2));
        clock.advance(kTapDebounce * 2);
        await tester.tapAt(Offset(size.width * 0.8, size.height / 2));
        await tester.pump();
      }

      expect(find.byType(IdleFace), findsNothing);
    });
  });

  group('roll delle cifre', () {
    Future<void> tapZone(WidgetTester tester, double fraction) async {
      final Size size = tester.view.physicalSize / tester.view.devicePixelRatio;
      await tester.tapAt(Offset(size.width * fraction, size.height / 2));
      await tester.pump();
    }

    testWidgets('a riposo non c e nessun roll in corso', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, await repoWith(1234));

      for (final RollingDigit slot in tester.widgetList<RollingDigit>(
        find.byType(RollingDigit),
      )) {
        expect(slot.progress, 1);
      }
    });

    testWidgets('dopo un tap la cifra vecchia e la nuova convivono', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, await repoWith(1234));

      await tapZone(tester, 0.8); // 1235
      await tester.pump(kDigitRollDuration ~/ 2);

      expect(find.text('4'), findsOneWidget, reason: 'la vecchia esce');
      expect(find.text('5'), findsOneWidget, reason: 'la nuova entra');
    });

    testWidgets('rollano solo le cifre che cambiano', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, await repoWith(1234));

      await tapZone(tester, 0.8); // 1235: cambiano solo le unita
      await tester.pump(kDigitRollDuration ~/ 2);

      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('finito il roll resta solo il numero nuovo', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, await repoWith(1234));

      await tapZone(tester, 0.8);
      await tester.pump(kDigitRollDuration);
      await tester.pump();

      expect(find.text('5'), findsOneWidget);
      expect(find.text('4'), findsNothing);
    });

    testWidgets('il verso segue il conteggio', (WidgetTester tester) async {
      final FakeClock clock = await pumpScreen(tester, await repoWith(1234));

      await tapZone(tester, 0.8); // +1
      await tester.pump(kDigitRollDuration ~/ 2);
      expect(
        tester
            .widgetList<RollingDigit>(find.byType(RollingDigit))
            .last
            .rollingUp,
        isTrue,
      );

      await tester.pump(kDigitRollDuration);
      clock.advance(kTapDebounce * 2);

      await tapZone(tester, 0.1); // -1
      await tester.pump(kDigitRollDuration ~/ 2);
      expect(
        tester
            .widgetList<RollingDigit>(find.byType(RollingDigit))
            .last
            .rollingUp,
        isFalse,
        reason: 'in discesa il roll va al contrario',
      );
    });

    testWidgets('passando a una cifra in piu le unita restano unita', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, await repoWith(99));

      await tapZone(tester, 0.8); // 100
      await tester.pump(kDigitRollDuration ~/ 2);

      final List<RollingDigit> slots = tester
          .widgetList<RollingDigit>(find.byType(RollingDigit))
          .toList();
      expect(slots, hasLength(kCounterDigits));
      expect(
        slots[3].previous,
        '0',
        reason: 'la cifra nuova sale dallo zero di riempimento',
      );
      expect(slots[3].current, '1');
      expect(slots.last.previous, '9');
      expect(slots.last.current, '0');
    });

    testWidgets('un tap durante un roll riparte dal numero visibile', (
      WidgetTester tester,
    ) async {
      final FakeClock clock = await pumpScreen(tester, await repoWith(10));

      await tapZone(tester, 0.8); // 11
      await tester.pump(kDigitRollDuration ~/ 3); // roll ancora in corso
      clock.advance(kTapDebounce * 2);
      await tapZone(tester, 0.8); // 12, mentre il primo rolla ancora

      await tester.pump(kDigitRollDuration ~/ 2);
      final RollingDigit unita = tester
          .widgetList<RollingDigit>(find.byType(RollingDigit))
          .last;
      expect(unita.previous, '1', reason: 'si riparte da quello che si vede');
      expect(unita.current, '2');
    });
  });

  group('marchio HoMD', () {
    /// Il marchio si rimpicciolisce sugli schermi stretti o bassi per non
    /// finire sul numerone ne' sotto ai timbri di Ciommo. Sul tablet di
    /// produzione, pero', quei tetti non devono mordere: il logo ci va a
    /// grandezza piena, che e' la ragione per cui e' stato ingrandito.
    testWidgets('sul tablet di produzione e a grandezza piena', (
      WidgetTester tester,
    ) async {
      // Prima la grandezza naturale, su una superficie cosi' ampia che
      // nessuno dei due tetti puo' entrare in gioco.
      tester.view.physicalSize = const Size(4000, 4000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: HomdBrandMark())),
        ),
      );
      await tester.pumpAndSettle();
      final Size naturale = tester.getSize(find.byType(HomdBrandMark));

      // Poi nella schermata vera, sul device di produzione.
      tester.view.physicalSize = const Size(1920, 1200);
      await pumpScreen(tester, await repoWith(1234));
      await tester.pump(kSplashHold);
      await tester.pumpAndSettle();

      expect(
        tester.getSize(find.byType(HomdBrandMark)).height,
        closeTo(naturale.height, 0.5),
        reason: 'sul Galaxy Tab il marchio non viene rimpicciolito',
      );
    });

    testWidgets('resta in basso al centro anche dopo lo splash', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpScreen(tester, await repoWith(1234));
      await tester.pump(kSplashHold);
      await tester.pumpAndSettle();

      expect(find.byType(SplashOverlay), findsNothing);
      expect(find.byType(HomdBrandMark), findsOneWidget);

      // Il marchio completo (bicchiere + wordmark + tagline): e' l'intero
      // blocco a stare ancorato in basso al centro, non il solo bicchiere,
      // che ora sta piu' in alto dentro al blocco per lasciare posto al
      // testo sotto di se'.
      final Rect mark = tester.getRect(find.byType(HomdBrandMark));
      expect(mark.center.dx, closeTo(1920 / 2, 1));
      expect(mark.bottom, closeTo(1200 - kHomdMarkBottom, 1));
    });

    testWidgets('non ruba tap alla zona +1', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final LocalCounterRepository repo = await repoWith(10);
      await pumpScreen(tester, repo);
      await tester.pump(kSplashHold);
      await tester.pumpAndSettle();

      await tester.tapAt(tester.getCenter(find.byType(HomdBrandMark)));
      await tester.pumpAndSettle();

      expect(repo.total, 11, reason: 'il marchio e decorativo, il tap passa');
    });
  });

  group('splash', () {
    Future<void> waitOutSplash(WidgetTester tester) async {
      await tester.pump(kSplashHold);
      // La dissolvenza parte al frame dopo che il timer e' scaduto, e
      // onEnd arriva alla fine di quella: pumpAndSettle le copre entrambe.
      await tester.pumpAndSettle();
    }

    testWidgets('all avvio mostra il logo', (WidgetTester tester) async {
      await pumpScreen(tester, await repoWith(239338));

      expect(find.byType(SplashOverlay), findsOneWidget);

      // Scoperti dentro lo splash: sotto, il marchio in fondo alla
      // schermata ha la sua copia di bicchiere/wordmark/tagline
      // (HomdBrandMark), quindi le find.text vanno cercate solo dentro
      // l'albero dello splash per non trovarne due.
      Finder inSplash(Finder matching) =>
          find.descendant(of: find.byType(SplashOverlay), matching: matching);

      expect(inSplash(find.byType(HomdMark)), findsOneWidget);
      expect(inSplash(find.text(kBrandNameLine1)), findsOneWidget);
      expect(inSplash(find.text(kBrandNameLine2)), findsOneWidget);
      expect(inSplash(find.text(kBrandPub)), findsOneWidget);
      expect(inSplash(find.text(kBrandTagline)), findsOneWidget);

      await waitOutSplash(tester);
    });

    testWidgets('poi svanisce e lascia il contatore', (
      WidgetTester tester,
    ) async {
      await pumpScreen(tester, await repoWith(1234));
      await waitOutSplash(tester);

      expect(find.byType(SplashOverlay), findsNothing);
      expect(find.text('4'), findsOneWidget);
    });

    testWidgets('un tap mentre il logo e a video conta lo stesso', (
      WidgetTester tester,
    ) async {
      // E' il punto che conta: lo splash non deve mai mangiare un cicchetto.
      final LocalCounterRepository repo = await repoWith(100);
      await pumpScreen(tester, repo);
      expect(find.byType(SplashOverlay), findsOneWidget);

      final Size size = tester.view.physicalSize / tester.view.devicePixelRatio;
      await tester.tapAt(Offset(size.width * 0.8, size.height / 2));
      await tester.pump();

      expect(repo.total, 101);
      await waitOutSplash(tester);
    });

    testWidgets('il logo sta dentro allo schermo del tablet', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpScreen(tester, await repoWith(239338));
      await tester.pump();

      expect(tester.takeException(), isNull);
      await waitOutSplash(tester);
    });

    testWidgets('e ci sta anche su uno schermo stretto', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(800, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpScreen(tester, await repoWith(239338));
      await tester.pump();

      expect(tester.takeException(), isNull);
      await waitOutSplash(tester);
    });
  });
}
