/// La schermata unica dell'app.
///
/// Scheletro MVP: numerone, zone di tap, bandierina. Il motore effetti,
/// il pulsante panico e il pannello impostazioni arrivano dopo — le loro
/// posizioni nel layout sono già riservate qui.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config.dart';
import '../state/counter_provider.dart';
import '../state/effect_triggers.dart';
import '../state/effects_provider.dart';
import '../state/season.dart';
import '../state/settings_provider.dart';
import 'effects/ciommo_slam.dart';
import 'effects/combo_overlay.dart';
import 'effects/combo_rain.dart';
import 'effects/effect_catalog.dart';
import 'effects/hearts_burst.dart';
import 'effects/idle_clouds.dart';
import 'effects/idle_face.dart';
import 'effects/record_banner.dart';
import 'effects/seasonal_background.dart';
import 'effects/tilt_overlay.dart';
import 'settings_panel.dart';
import 'widgets/big_number.dart';
import 'widgets/daily_stats_badge.dart';
import 'widgets/dutch_flag_divider.dart';
import 'widgets/header_title.dart';
import 'widgets/homd_brand_mark.dart';
import 'widgets/panic_button.dart';
import 'widgets/settings_gear.dart';
import 'widgets/splash_overlay.dart';

class CounterScreen extends ConsumerStatefulWidget {
  const CounterScreen({super.key});

  @override
  ConsumerState<CounterScreen> createState() => _CounterScreenState();
}

class _CounterScreenState extends ConsumerState<CounterScreen> {
  DateTime? _lastTap;
  bool _settingsOpen = false;
  bool _splashVisible = true;

  void _openSettings() {
    // Equivalente a un killAll() silenzioso: gli effetti in corso si fermano,
    // ma senza l'esplosione del pulsante panico.
    ref.read(effectsEngineProvider).killAll(silent: true);
    setState(() => _settingsOpen = true);
  }

  void _closeSettings() {
    // Il debounce riparte da qui: il primo tap dopo la chiusura non deve
    // essere scartato perche' "troppo vicino" a quello di tre minuti fa.
    _lastTap = null;
    setState(() => _settingsOpen = false);
  }

  /// Debounce contro i doppi tocchi hardware, senza penalizzare le combo.
  bool _debounced() {
    final DateTime now = ref.read(clockProvider)();
    final DateTime? last = _lastTap;
    if (last != null && now.difference(last) < kTapDebounce) return true;
    _lastTap = now;
    return false;
  }

  void _onIncrement() {
    if (_settingsOpen || _debounced()) return;
    HapticFeedback.lightImpact();
    ref.read(counterActionsProvider).increment();
  }

  void _onDecrement() {
    if (_settingsOpen || _debounced()) return;
    HapticFeedback.selectionClick();
    ref.read(counterActionsProvider).decrement();
  }

  @override
  Widget build(BuildContext context) {
    // Il totale è già in memoria all'avvio, quindi lo stream non passa mai da
    // uno stato di caricamento visibile. Il fallback esiste solo per sicurezza.
    final int total = ref
        .watch(counterTotalProvider)
        .maybeWhen(
          data: (int value) => value,
          // Non kInitialCount: il repository ha già il totale in memoria, e
          // partire da zero per un frame farebbe rollare il numerone da 0 al
          // totale salvato a ogni avvio.
          orElse: () => ref.read(counterRepositoryProvider).total,
        );

    // Tiene vivo il controllo del backup finché la schermata è a video.
    ref.watch(backupWatcherProvider);

    final EffectsState effects = ref
        .watch(effectsStateProvider)
        .maybeWhen(
          data: (EffectsState value) => value,
          orElse: () => const EffectsState(),
        );

    return Scaffold(
      backgroundColor: kBackground,
      body: Stack(
        children: <Widget>[
          // Lo sfondo stagionale (v2): atmosfera dietro a TUTTO, scelto a
          // mano dal pannello (voce «Stagione»). kBackground resta const:
          // questo layer ci si appoggia sopra.
          Positioned.fill(
            child: Consumer(
              builder: (BuildContext context, WidgetRef ref, Widget? _) {
                final Season season = ref.watch(
                  settingsProvider.select((SettingsState s) => s.season),
                );
                return SeasonalBackground(season: season);
              },
            ),
          ),

          // Il numerone sta sotto: le zone di tap ci passano sopra.
          // RepaintBoundary perche' rolla a ogni tap e ha un glow sfocato
          // (raster costoso): senza confine, ogni suo frame sporca anche
          // marchio e bagliore della combo (P2 dell'audit prestazioni).
          Positioned.fill(
            child: Center(
              child: RepaintBoundary(
                child: BigNumber(
                  total: total,
                  effect: effects.current,
                  boobsActive: effects.boobsActive,
                ),
              ),
            ),
          ),

          // Zone di tap invisibili, larghe tutto lo schermo in altezza.
          Positioned.fill(
            child: Row(
              children: <Widget>[
                Expanded(
                  flex: (kDecrementZoneWidthFraction * 100).round(),
                  child: _TapZone(
                    onTap: _onDecrement,
                    highlight: kAccentBlue,
                    child: const Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: EdgeInsets.only(left: 24),
                        child: Icon(
                          Icons.chevron_left,
                          size: 48,
                          color: Color(0x33F0F0F0),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  flex: ((1 - kDecrementZoneWidthFraction) * 100).round(),
                  child: _TapZone(onTap: _onIncrement, highlight: kPrimaryRed),
                ),
              ],
            ),
          ),

          // Bandierina olandese: separatore firma del brand.
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: DutchFlagDivider(),
          ),

          // L'intestazione al bordo alto: si dissolve quando la fascia
          // serve agli eventi (combo, effetti in coda, faccina). Sta sotto
          // ai layer degli effetti: quando convivono, loro passano davanti.
          Positioned(
            top: kTopOverlayTop,
            left: 0,
            right: 0,
            child: HeaderTitle(
              visible:
                  !effects.combo.isActive &&
                  effects.current == null &&
                  !effects.idleFaceVisible &&
                  !effects.idleWaking &&
                  !effects.recordBannerActive,
            ),
          ),

          // Il badge del record: sempre a schermo, angolo opposto al panico.
          const Positioned(
            top: kBadgeTop,
            left: kBadgeLeft,
            child: DailyStatsBadge(),
          ),

          // La pioggia di bicchierini: evento a sé, non annidato
          // nell'overlay della combo. Oggi parte insieme a lei, ma le due
          // cose hanno soglie separate e possono prendere cadenze diverse
          // senza toccarsi. Sta piu' in basso di tutti nello stack: e'
          // atmosfera di sfondo, non deve mai passare davanti ai timbri.
          //
          // Cede il passo agli effetti in coda (`effects.current`): quando
          // entrano in scena i fuochi o lo strike, la pioggia si ritira.
          // E' la piu' bassa in priorita' di tutto il layer effetti — e'
          // contorno, e non deve rubare frame al momento epico.
          Positioned.fill(
            child: ComboRain(
              active: effects.combo.isActive && effects.current == null,
            ),
          ),

          // L'overlay della combo: sotto agli effetti in coda, sopra il
          // numerone.
          Positioned.fill(child: ComboOverlay(combo: effects.combo)),

          // I cuoricini delle tette: partono quando la coppia di 8 si forma e
          // ricadono con la gravità. Stanno sopra al numerone perché devono
          // passargli davanti.
          if (effects.boobsActive) const Positioned.fill(child: HeartsBurst()),

          // Le nuvole dietro la faccina: vivono e muoiono con lei, ma
          // spariscono un istante prima (solo idleFaceVisible, non
          // idleWaking) — quando arriva il tap il cielo si schiarisce subito.
          if (effects.idleFaceVisible)
            const Positioned.fill(child: IdleClouds()),

          // La faccina annoiata: sopra il numerone, sotto agli effetti.
          // RepaintBoundary perche' respira in loop (P2 dell'audit
          // prestazioni): non deve sporcare il resto a ogni frame.
          if (effects.idleFaceVisible || effects.idleWaking)
            Positioned.fill(
              child: RepaintBoundary(
                child: IdleFace(waking: effects.idleWaking),
              ),
            ),

          // L'overlay a tutto schermo dell'effetto in scena, per gli effetti
          // che ne hanno uno. Quelli che trasformano solo le cifre agiscono
          // dentro al numerone.
          if (effects.current case final EffectKind kind)
            if (effectOverlays[kind] case final WidgetBuilder build)
              Positioned.fill(child: IgnorePointer(child: build(context))),

          // Il marchio del locale, fisso in basso al centro: in alto al
          // centro ci vanno il moltiplicatore e i testi della combo. Sta
          // sopra agli effetti in coda perché non deve sparire mai (solo il
          // timbro centrale di Ciommo gli passa davanti, finché dura la
          // combo), e non intercetta tocchi: la zona +1 sopra di lui conta
          // come tutto il resto.
          const Positioned(
            bottom: kHomdMarkBottom,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(child: RepaintBoundary(child: HomdBrandMark())),
            ),
          ),

          // Il timbro gigante di Ciommo: piomba a ogni multiplo
          // dell'intervallo (dal pannello). Deriva dallo stato combo lato
          // UI; il ta-daa lo suona il motore. Dalla v4 i timbri sono alti
          // metà monitor e restano finché dura la combo; il terzo posto è
          // al centro, sotto la scritta: sta SOPRA il marchio, che torna
          // libero quando la combo sfuma.
          //
          // La chiave tiene vivo lo stato dei timbri quando sopra di lui
          // compare o sparisce l'overlay di un effetto in coda (Frank, i
          // fuochi…): senza, lo Stack lo ricreava da capo e i timbri
          // ripiombavano tutti insieme.
          Positioned.fill(
            key: const ValueKey<String>('ciommo-slam'),
            child: Consumer(
              builder: (BuildContext context, WidgetRef ref, Widget? _) {
                final int interval = ref.watch(
                  settingsProvider.select(
                    (SettingsState s) => s.ciommoInterval,
                  ),
                );
                final int serial = effects.combo.isActive
                    ? effects.combo.count ~/ interval
                    : 0;
                // Quando esce Frank (decine, v6) il timbro di destra gli
                // lascia il posto.
                return CiommoSlamOverlay(
                  serial: serial,
                  frankOnStage: effects.current == EffectKind.cowboyStencil,
                );
              },
            ),
          ),

          // La scena TILT: sopra il marchio e gli effetti, ma SOTTO panico e
          // ingranaggio (le vie d'uscita restano libere). La radice è un
          // IgnorePointer: i tap la attraversano e contano — la regola d'oro
          // 2 non si tocca.
          if (effects.tiltActive)
            Positioned.fill(
              child: Consumer(
                builder: (BuildContext context, WidgetRef ref, Widget? _) {
                  final SettingsState settings = ref.watch(settingsProvider);
                  return TiltOverlay(
                    message: settings.effectiveTiltMessage,
                    duration: Duration(seconds: settings.tiltDurationSeconds),
                  );
                },
              ),
            ),

          // La festa del record (v5): "RECORD Let's celebrate!" per un
          // minuto, prima a tutto schermo e poi in una fascia in alto. Sta
          // sopra a tilt, effetti e timbri — è l'evento più raro della
          // serata — ma sotto panico e ingranaggio, che restano le vie
          // d'uscita. Radice IgnorePointer: i tap la attraversano e contano.
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedSwitcher(
                duration: kRecordBannerFadeInDuration,
                reverseDuration: kRecordBannerFadeOutDuration,
                child: effects.recordBannerActive
                    ? RecordBanner(comboActive: effects.combo.isActive)
                    : const SizedBox.shrink(),
              ),
            ),
          ),

          // Il pulsante panico sta sopra le zone di tap: i suoi tocchi non
          // devono mai finire nel contatore.
          Positioned(
            top: 0,
            right: 0,
            child: PanicButton(
              onPressed: () => ref.read(effectsEngineProvider).killAll(),
            ),
          ),

          // L'esplosione copre tutto, pulsante panico compreso.
          if (effects.panicking) const Positioned.fill(child: PanicBlast()),

          // Ingranaggio impostazioni: angolo basso destro, lontano dal
          // pulsante panico quanto basta da non confonderli.
          Positioned(
            bottom: 0,
            right: 0,
            child: SettingsGear(onLongPress: _openSettings),
          ),

          // Il pannello copre tutto: mentre e' aperto non si conta.
          if (_settingsOpen)
            Positioned.fill(child: SettingsPanel(onClose: _closeSettings)),

          // Lo splash sta sopra a tutto ma non intercetta i tocchi: il
          // contatore sotto è già vivo, e un tap mentre il logo è a video
          // conta comunque.
          if (_splashVisible)
            Positioned.fill(
              child: SplashOverlay(
                onFinished: () => setState(() => _splashVisible = false),
              ),
            ),
        ],
      ),
    );
  }
}

/// Zona di tap invisibile che si illumina appena al tocco.
class _TapZone extends StatefulWidget {
  const _TapZone({required this.onTap, required this.highlight, this.child});

  final VoidCallback onTap;
  final Color highlight;
  final Widget? child;

  @override
  State<_TapZone> createState() => _TapZoneState();
}

class _TapZoneState extends State<_TapZone> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: () {
        setState(() => _pressed = false);
        widget.onTap();
      },
      child: AnimatedContainer(
        duration: kTapPulseDuration,
        color: _pressed
            ? widget.highlight.withValues(alpha: 0.12)
            : Colors.transparent,
        child: widget.child,
      ),
    );
  }
}
