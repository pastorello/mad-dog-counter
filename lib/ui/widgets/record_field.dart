/// Il campo «Imposta record» del pannello impostazioni (chiesto dal
/// committente il 7/12/2026).
///
/// Gemello di «Imposta contatore»: si scrive il numero, si conferma vedendo
/// "vecchio → nuovo". Il record è quello del badge RECORD, la serata migliore
/// di sempre; scritto a mano non ha una serata a cui appartenere, e il
/// ricalcolo dal log all'avvio lo rispetta (vedi [priorBestFromNights]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config.dart';
import '../../state/daily_stats.dart';
import '../../state/daily_stats_provider.dart';

class RecordField extends ConsumerStatefulWidget {
  const RecordField({super.key});

  @override
  ConsumerState<RecordField> createState() => _RecordFieldState();
}

class _RecordFieldState extends ConsumerState<RecordField> {
  final TextEditingController _field = TextEditingController();

  /// Il valore in attesa di conferma: finché non è null si vede
  /// "vecchio → nuovo" invece del campo.
  int? _pending;
  String? _error;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _prepare(DailyStats stats) {
    final int? parsed = int.tryParse(_field.text.trim());
    String? error;
    if (parsed == null || parsed < kMinCount || parsed > kMaxSettableTotal) {
      error = kSettingsInvalidNumber;
    } else if (parsed < stats.displayCount) {
      error = kSettingsRecordBelowTonight.replaceAll(
        '{today}',
        '${stats.displayCount}',
      );
    }
    setState(() {
      _error = error;
      _pending = error == null ? parsed : null;
    });
  }

  void _confirm() {
    final int? value = _pending;
    if (value == null) return;
    ref.read(dailyStatsControllerProvider)?.setManualRecord(value);
    _field.clear();
    setState(() => _pending = null);
  }

  @override
  Widget build(BuildContext context) {
    final DailyStatsController? controller = ref.watch(
      dailyStatsControllerProvider,
    );
    // Senza il controller del record non c'è nessun record da impostare.
    if (controller == null) return const SizedBox.shrink();
    final DailyStats stats = ref
        .watch(dailyStatsProvider)
        .maybeWhen(
          data: (DailyStats value) => value,
          orElse: () => controller.state,
        );

    if (_pending case final int pending) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text(
            kSettingsRecordLabel,
            style: TextStyle(color: kTextColor, fontSize: 18),
          ),
          const SizedBox(height: 12),
          Text(
            '${stats.bestCount} → $pending',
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
                  onPressed: () => setState(() => _pending = null),
                  child: const Text(kSettingsCancel),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _confirm,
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
                controller: _field,
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                ],
                style: const TextStyle(color: kTextColor, fontSize: 20),
                decoration: const InputDecoration(
                  labelText: kSettingsRecordLabel,
                  hintText: kSettingsRecordHint,
                  labelStyle: TextStyle(color: kTextColor),
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: kSurfaceNavy),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton(
              onPressed: () => _prepare(stats),
              child: const Text(kSettingsApply),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _error ??
                kSettingsRecordCurrent.replaceAll(
                  '{record}',
                  '${stats.bestCount}',
                ),
            style: TextStyle(
              color: _error == null ? kTextColor : kPrimaryRed,
              fontSize: 14,
            ),
          ),
        ),
      ],
    );
  }
}
