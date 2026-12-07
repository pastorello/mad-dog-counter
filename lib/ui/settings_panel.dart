/// Il pannello impostazioni.
///
/// Overlay scuro sopra la schermata, con la tipografia secondaria: nel
/// pannello serve leggibilità, non il lettering brush (UX_UI_SPEC → Layout).
///
/// Contenuto volutamente minimale (FUNCTIONAL_SPEC → Pannello impostazioni):
/// le voci sono solo quelle approvate dal committente — totale, audio, idle,
/// e i parametri di tilt (soglia, durata, messaggio) aggiunti con le
/// modifiche v2 (design/mockups/DECISIONS.md), più la videata «Andamento»
/// coi grafici, chiesta con la v5, e l'import dello storico da CSV (solo
/// nella versione web, chiesto dal committente il 7/12/2026).
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config.dart';
import '../data/csv_import.dart';
import '../data/prefs_tap_log.dart';
import '../data/tap_log.dart';
import '../state/counter_provider.dart';
import '../state/tap_stats.dart';
import '../state/season.dart';
import '../state/settings_provider.dart';
import 'platform/text_file.dart' as platform;
import 'stats_view.dart';
import 'widgets/record_field.dart';

/// Il selettore del file da importare e il ricaricamento della pagina dopo
/// l'import. Provider per poterli sostituire nei test.
final Provider<Future<String?> Function()> textFilePickerProvider =
    Provider<Future<String?> Function()>((Ref ref) => platform.pickTextFile);
final Provider<void Function()> pageReloaderProvider =
    Provider<void Function()>((Ref ref) => platform.reloadPage);

class SettingsPanel extends ConsumerStatefulWidget {
  const SettingsPanel({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  ConsumerState<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends ConsumerState<SettingsPanel> {
  final TextEditingController _totalField = TextEditingController();
  late final TextEditingController _tiltMessageField;

  /// Il valore in attesa di conferma. Finché non è null, il pannello mostra
  /// "vecchio → nuovo" invece del campo.
  int? _pendingTotal;
  String? _error;

  /// La videata dei grafici è aperta al posto delle impostazioni. Lo stato
  /// del pannello (campi compresi) resta qui sotto, pronto al ritorno.
  bool _statsOpen = false;

  /// L'import CSV in attesa di conferma, con le righe non lette del file.
  CsvImportPlan? _importPlan;
  List<int> _importBadLines = const <int>[];
  String? _importMessage;
  bool _importBusy = false;

  @override
  void initState() {
    super.initState();
    _tiltMessageField = TextEditingController(
      text: ref.read(settingsProvider).tiltMessage,
    );
  }

  @override
  void dispose() {
    _totalField.dispose();
    _tiltMessageField.dispose();
    super.dispose();
  }

  void _prepare() {
    final int? parsed = int.tryParse(_totalField.text.trim());
    if (parsed == null || parsed < kMinCount || parsed > kMaxSettableTotal) {
      setState(() {
        _error = kSettingsInvalidNumber;
        _pendingTotal = null;
      });
      return;
    }
    setState(() {
      _error = null;
      _pendingTotal = parsed;
    });
  }

  void _confirm() {
    final int? value = _pendingTotal;
    if (value == null) return;
    ref.read(counterActionsProvider).setTotal(value);
    _totalField.clear();
    setState(() => _pendingTotal = null);
  }

  Future<void> _pickCsv() async {
    final TapLog log = ref.read(tapLogProvider);
    if (log is! HistoryImportableLog || _importBusy) return;
    setState(() {
      _importBusy = true;
      _importMessage = null;
    });
    try {
      final String? text = await ref.read(textFilePickerProvider)();
      if (text == null || !mounted) return;
      final CsvParseResult parsed = parseTapCsv(text);
      final DateTime now = ref.read(clockProvider)();
      final Map<String, int> logged = nightlyNet(
        await log.hourlyTapNet(
          DateTime.fromMillisecondsSinceEpoch(0),
          now.add(const Duration(days: 1)),
        ),
      );
      final CsvImportPlan plan = planCsvImport(
        rows: parsed.rows,
        loggedNights: logged,
        now: now,
      );
      if (!mounted) return;
      setState(() {
        _importPlan = plan;
        _importBadLines = parsed.badLines;
      });
    } catch (_) {
      if (mounted) setState(() => _importMessage = kSettingsImportFailed);
    } finally {
      if (mounted) setState(() => _importBusy = false);
    }
  }

  Future<void> _confirmImport() async {
    final CsvImportPlan? plan = _importPlan;
    final TapLog log = ref.read(tapLogProvider);
    if (plan == null || plan.isEmpty || log is! HistoryImportableLog) return;
    setState(() => _importBusy = true);
    final bool ok = await log.importRecords(plan.records);
    if (!mounted) return;
    setState(() {
      _importBusy = false;
      _importPlan = null;
      _importMessage = ok
          ? kSettingsImportDone.replaceAll('{taps}', '${plan.taps}')
          : kSettingsImportFailed;
    });
    // Il record e i grafici si rileggono dal log all'avvio: si riparte.
    if (ok) ref.read(pageReloaderProvider)();
  }

  @override
  Widget build(BuildContext context) {
    final SettingsState settings = ref.watch(settingsProvider);
    final int currentTotal = ref
        .watch(counterTotalProvider)
        .maybeWhen(
          data: (int value) => value,
          // Non kInitialCount: il repository ha già il totale in memoria, e
          // partire da zero per un frame farebbe rollare il numerone da 0 al
          // totale salvato a ogni avvio.
          orElse: () => ref.read(counterRepositoryProvider).total,
        );

    // I grafici prendono tutto lo schermo: vogliono larghezza, non la
    // colonna da 560 delle impostazioni.
    if (_statsOpen) {
      return Material(
        color: kBackground,
        child: SafeArea(
          child: StatsView(onBack: () => setState(() => _statsOpen = false)),
        ),
      );
    }

    // Material e non ColoredBox: i controlli del pannello (l'interruttore
    // audio, i bottoni) dipingono l'ink sul Material più vicino, e un
    // ColoredBox glielo coprirebbe.
    return Material(
      // Fondo pieno, non semitrasparente: mentre il pannello è aperto i tap
      // sul contatore sono disabilitati, e deve vedersi che lo sono.
      color: kBackground,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Text(
                    kSettingsTitle,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: kTextColor,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 28),

                  _CounterField(
                    controller: _totalField,
                    currentTotal: currentTotal,
                    pendingTotal: _pendingTotal,
                    error: _error,
                    onPrepare: _prepare,
                    onConfirm: _confirm,
                    onCancel: () => setState(() => _pendingTotal = null),
                  ),
                  const SizedBox(height: 24),

                  // Il record della serata migliore, scritto a mano.
                  const RecordField(),
                  const SizedBox(height: 24),

                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      kSettingsAudioLabel,
                      style: TextStyle(color: kTextColor, fontSize: 18),
                    ),
                    value: settings.soundEnabled,
                    activeThumbColor: kPrimaryRed,
                    onChanged: (bool value) => ref
                        .read(settingsProvider.notifier)
                        .setSoundEnabled(value),
                  ),
                  const Divider(color: kSurfaceNavy),

                  _IntStepper(
                    label: kSettingsIdleLabel,
                    value: settings.idleMinutes,
                    min: kIdleMinutesMin,
                    max: kIdleMinutesMax,
                    onChanged: (int value) => ref
                        .read(settingsProvider.notifier)
                        .setIdleMinutes(value),
                  ),
                  const Divider(color: kSurfaceNavy),

                  // I parametri del tilt: soglia e durata a passi di 10 (gli
                  // estremi sono larghi, ±1 sarebbe una tortura), messaggio
                  // libero. La finestra di osservazione (2 ore) è fissa.
                  _IntStepper(
                    label: kSettingsTiltThresholdLabel,
                    value: settings.tiltThreshold,
                    min: kTiltThresholdMin,
                    max: kTiltThresholdMax,
                    step: 10,
                    onChanged: (int value) => ref
                        .read(settingsProvider.notifier)
                        .setTiltThreshold(value),
                  ),
                  _IntStepper(
                    label: kSettingsTiltDurationLabel,
                    value: settings.tiltDurationSeconds,
                    min: kTiltDurationSecondsMin,
                    max: kTiltDurationSecondsMax,
                    step: 10,
                    onChanged: (int value) => ref
                        .read(settingsProvider.notifier)
                        .setTiltDurationSeconds(value),
                  ),
                  _IntStepper(
                    label: kSettingsCiommoIntervalLabel,
                    value: settings.ciommoInterval,
                    min: kCiommoIntervalMin,
                    max: kCiommoIntervalMax,
                    onChanged: (int value) => ref
                        .read(settingsProvider.notifier)
                        .setCiommoInterval(value),
                  ),
                  const SizedBox(height: 8),

                  // Il tema stagionale: scelta manuale, l'elenco crescerà.
                  _SeasonPicker(
                    value: settings.season,
                    onChanged: (Season value) =>
                        ref.read(settingsProvider.notifier).setSeason(value),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _tiltMessageField,
                    textCapitalization: TextCapitalization.characters,
                    style: const TextStyle(color: kTextColor, fontSize: 18),
                    decoration: const InputDecoration(
                      labelText: kSettingsTiltMessageLabel,
                      hintText: kTiltMessageDefault,
                      labelStyle: TextStyle(color: kTextColor),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: kSurfaceNavy),
                      ),
                    ),
                    onChanged: (String value) => ref
                        .read(settingsProvider.notifier)
                        .setTiltMessage(value),
                  ),
                  const SizedBox(height: 32),

                  // Import dello storico da CSV: solo se il log lo permette
                  // (la versione web). Sul tablet Android non compare.
                  if (ref.read(tapLogProvider) is HistoryImportableLog) ...[
                    _CsvImport(
                      plan: _importPlan,
                      badLines: _importBadLines,
                      message: _importMessage,
                      busy: _importBusy,
                      onPick: _pickCsv,
                      onConfirm: _confirmImport,
                      onCancel: () => setState(() => _importPlan = null),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // I grafici dell'andamento (v5): una videata, non una via
                  // d'uscita — da lì si torna qui.
                  OutlinedButton(
                    onPressed: () => setState(() => _statsOpen = true),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kTextColor,
                      side: const BorderSide(color: kSurfaceNavy),
                      padding: const EdgeInsets.symmetric(vertical: 18),
                    ),
                    child: const Text(
                      kSettingsStatsButton,
                      style: TextStyle(fontSize: 18),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Unico modo per uscire: nessun altro elemento di navigazione.
                  FilledButton(
                    onPressed: widget.onClose,
                    style: FilledButton.styleFrom(
                      backgroundColor: kPrimaryRed,
                      foregroundColor: kTextColor,
                      padding: const EdgeInsets.symmetric(vertical: 18),
                    ),
                    child: const Text(
                      kSettingsClose,
                      style: TextStyle(fontSize: 18),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _dayOf(String key) =>
    '${key.substring(6, 8)}/${key.substring(4, 6)}/${key.substring(0, 4)}';

/// «Importa storico (CSV)»: il bottone, poi il riepilogo da confermare.
class _CsvImport extends StatelessWidget {
  const _CsvImport({
    required this.plan,
    required this.badLines,
    required this.message,
    required this.busy,
    required this.onPick,
    required this.onConfirm,
    required this.onCancel,
  });

  final CsvImportPlan? plan;
  final List<int> badLines;
  final String? message;
  final bool busy;
  final VoidCallback onPick;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    const TextStyle text = TextStyle(color: kTextColor, fontSize: 16);
    final CsvImportPlan? current = plan;
    if (current == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          OutlinedButton(
            onPressed: busy ? null : onPick,
            style: OutlinedButton.styleFrom(
              foregroundColor: kTextColor,
              side: const BorderSide(color: kSurfaceNavy),
              padding: const EdgeInsets.symmetric(vertical: 18),
            ),
            child: const Text(
              kSettingsImportButton,
              style: TextStyle(fontSize: 18),
            ),
          ),
          if (message case final String m) ...<Widget>[
            const SizedBox(height: 8),
            Text(m, style: text),
          ],
        ],
      );
    }

    final List<String> lines = <String>[
      if (current.isEmpty)
        kSettingsImportNothing
      else ...<String>[
        kSettingsImportSummary
            .replaceAll('{taps}', '${current.taps}')
            .replaceAll('{nights}', '${current.nights}')
            .replaceAll('{first}', _dayOf(current.first!))
            .replaceAll('{last}', _dayOf(current.last!)),
        kSettingsImportTotalUnchanged,
      ],
      if (current.skippedNights > 0)
        kSettingsImportSkipped.replaceAll('{n}', '${current.skippedNights}'),
      if (current.futureRows > 0)
        kSettingsImportFuture.replaceAll('{n}', '${current.futureRows}'),
      if (badLines.isNotEmpty)
        kSettingsImportBad
            .replaceAll('{n}', '${badLines.length}')
            .replaceAll('{line}', '${badLines.first}'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final String line in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(line, style: text),
          ),
        const SizedBox(height: 6),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                onPressed: busy ? null : onCancel,
                style: OutlinedButton.styleFrom(
                  foregroundColor: kTextColor,
                  side: const BorderSide(color: kSurfaceNavy),
                  padding: const EdgeInsets.symmetric(vertical: 18),
                ),
                child: const Text(kSettingsImportCancel),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: busy || current.isEmpty ? null : onConfirm,
                style: FilledButton.styleFrom(
                  backgroundColor: kPrimaryRed,
                  foregroundColor: kTextColor,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                ),
                child: const Text(kSettingsImportConfirm),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Campo "Imposta contatore", con la conferma esplicita vecchio → nuovo.
///
/// È la manovra con cui si subentra al vecchio counter il giorno
/// dell'installazione: sbagliarla vuol dire riscrivere la storia del pub, e la
/// conferma esiste per quello.
class _CounterField extends StatelessWidget {
  const _CounterField({
    required this.controller,
    required this.currentTotal,
    required this.pendingTotal,
    required this.error,
    required this.onPrepare,
    required this.onConfirm,
    required this.onCancel,
  });

  final TextEditingController controller;
  final int currentTotal;
  final int? pendingTotal;
  final String? error;
  final VoidCallback onPrepare;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    if (pendingTotal case final int pending) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text(
            kSettingsCounterLabel,
            style: TextStyle(color: kTextColor, fontSize: 18),
          ),
          const SizedBox(height: 12),
          Text(
            '$currentTotal → $pending',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: kCelebrationGold,
              fontSize: 26,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: onCancel,
                  child: const Text(kSettingsCancel),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: onConfirm,
                  child: const Text(kSettingsConfirm),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                ],
                style: const TextStyle(color: kTextColor, fontSize: 20),
                decoration: const InputDecoration(
                  labelText: kSettingsCounterLabel,
                  hintText: kSettingsCounterHint,
                  labelStyle: TextStyle(color: kTextColor),
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: kSurfaceNavy),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton(
              onPressed: onPrepare,
              child: const Text(kSettingsApply),
            ),
          ],
        ),
        if (error case final String message)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              message,
              style: const TextStyle(color: kPrimaryRed, fontSize: 14),
            ),
          ),
      ],
    );
  }
}

/// La riga del tema stagionale: un'etichetta e una scelta secca fra i temi.
class _SeasonPicker extends StatelessWidget {
  const _SeasonPicker({required this.value, required this.onChanged});

  final Season value;
  final ValueChanged<Season> onChanged;

  static String _labelFor(Season season) => switch (season) {
    Season.none => kSeasonNoneLabel,
    Season.halloween => kSeasonHalloweenLabel,
    Season.christmas => kSeasonChristmasLabel,
  };

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        const Expanded(
          child: Text(
            kSettingsSeasonLabel,
            style: TextStyle(color: kTextColor, fontSize: 18),
          ),
        ),
        for (final Season season in Season.values)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: season == value
                ? FilledButton(onPressed: () {}, child: Text(_labelFor(season)))
                : OutlinedButton(
                    onPressed: () => onChanged(season),
                    child: Text(_labelFor(season)),
                  ),
          ),
      ],
    );
  }
}

/// Riga numerica con i bottoni ±: era `_IdleMinutes`, generalizzata quando
/// il pannello ha guadagnato i parametri del tilt.
class _IntStepper extends StatelessWidget {
  const _IntStepper({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.step = 1,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: kTextColor, fontSize: 18),
          ),
        ),
        IconButton(
          onPressed: value > min ? () => onChanged(value - step) : null,
          icon: const Icon(Icons.remove_circle_outline, color: kTextColor),
        ),
        SizedBox(
          width: 56,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: const TextStyle(color: kTextColor, fontSize: 20),
          ),
        ),
        IconButton(
          onPressed: value < max ? () => onChanged(value + step) : null,
          icon: const Icon(Icons.add_circle_outline, color: kTextColor),
        ),
      ],
    );
  }
}
