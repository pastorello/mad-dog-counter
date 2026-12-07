import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mad_dog_counter/audio/sound_manager.dart';
import 'package:mad_dog_counter/bootstrap.dart';
import 'package:mad_dog_counter/config.dart';
import 'package:mad_dog_counter/data/backup_service.dart';
import 'package:mad_dog_counter/data/counter_repository.dart';
import 'package:mad_dog_counter/data/prefs_tap_log.dart';
import 'package:mad_dog_counter/data/tap_log.dart';
import 'package:mad_dog_counter/state/daily_window.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// L'inizializzazione in [buildAppDependencies] e' la rete di sicurezza piu'
/// delicata dell'app: se sqflite, l'audio o la storage esterna non si
/// aprono, il contatore deve partire comunque (regola d'oro 2). Ogni passo
/// e' iniettabile apposta per esercitare quei fallback qui, senza toccare
/// `runApp()`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('log', () {
    test(
      'se sqflite non si apre, cade su NoopTapLog e si conta lo stesso',
      () async {
        final AppDependencies deps = await buildAppDependencies(
          openLog: () async => throw Exception('sqflite offeso'),
          createSounds: SilentSoundManager.new,
          resolveBackupDirectory: () async => null,
        );

        expect(deps.log, isA<NoopTapLog>());
        expect(deps.repository, isA<LocalCounterRepository>());
      },
    );

    test(
      "se sqflite si apre, il log aperto e' quello passato al repository",
      () async {
        const NoopTapLog fakeLog = NoopTapLog();
        final AppDependencies deps = await buildAppDependencies(
          openLog: () async => fakeLog,
          createSounds: SilentSoundManager.new,
          resolveBackupDirectory: () async => null,
        );

        expect(deps.log, same(fakeLog));
      },
    );
  });

  group('grafici della demo web', () {
    Future<AppDependencies> build({required bool isWeb, required bool logOk}) {
      return buildAppDependencies(
        openLog: () async =>
            logOk ? _SumLog(0) : throw Exception('niente sqflite'),
        createSounds: SilentSoundManager.new,
        resolveBackupDirectory: () async => null,
        isWeb: isWeb,
      );
    }

    test('nel browser: dati di esempio ammessi (a log vuoto)', () async {
      expect((await build(isWeb: true, logOk: false)).demoStats, isTrue);
      expect((await build(isWeb: true, logOk: true)).demoStats, isTrue);
    });

    test('sul tablet: mai dati inventati', () async {
      expect((await build(isWeb: false, logOk: false)).demoStats, isFalse);
      expect((await build(isWeb: false, logOk: true)).demoStats, isFalse);
    });
  });

  group('log della versione web', () {
    test(
      'nel browser il log va nelle prefs e parte dal record già salvato',
      () async {
        final DateTime now = DateTime.now();
        final DateTime tenDaysAgo = DateTime(
          now.year,
          now.month,
          now.day - 10,
          kDayRolloverHour,
        );
        SharedPreferences.setMockInitialValues(<String, Object>{
          kPrefsCounterTotal: 5000,
          kPrefsDailyWindowKey: dailyWindowKey(now),
          kPrefsDailyCount: 12,
          kPrefsPriorBestKey: dailyWindowKey(tenDaysAgo),
          kPrefsPriorBestCount: 254,
        });

        final AppDependencies deps = await buildAppDependencies(
          createSounds: SilentSoundManager.new,
          resolveBackupDirectory: () async => null,
          isWeb: true,
          historyEstimate: null,
        );
        // Il ricalcolo del record dal log è fire-and-forget: lo si aspetta.
        for (int i = 0; i < 20; i++) {
          await Future<void>.delayed(Duration.zero);
        }

        expect(deps.log, isA<PrefsTapLog>());
        expect(await deps.log.sumOfDeltas(), 5000);
        expect(deps.dailyStats.state.priorBestCount, 254);
        expect(
          deps.dailyStats.state.priorBestDayKey,
          dailyWindowKey(tenDaysAgo),
        );
        expect(deps.dailyStats.state.todayCount, 12);
      },
    );
  });

  group('audio', () {
    test('se non si inizializza, cade su SilentSoundManager', () async {
      final AppDependencies deps = await buildAppDependencies(
        openLog: () async => const NoopTapLog(),
        createSounds: () => throw Exception('audio offeso'),
        resolveBackupDirectory: () async => null,
      );

      expect(deps.sounds, isA<SilentSoundManager>());
    });

    test(
      "se si inizializza, e' quello scelto ad avere enabled sincronizzato",
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          kPrefsSoundEnabled: false,
        });
        final SilentSoundManager fakeSounds = SilentSoundManager();
        final AppDependencies deps = await buildAppDependencies(
          openLog: () async => const NoopTapLog(),
          createSounds: () => fakeSounds,
          resolveBackupDirectory: () async => null,
        );

        expect(deps.sounds, same(fakeSounds));
        expect(deps.sounds.enabled, isFalse);
      },
    );
  });

  group('backup', () {
    test('se la storage esterna non c\'e\', il backup e\' assente', () async {
      final AppDependencies deps = await buildAppDependencies(
        openLog: () async => const NoopTapLog(),
        createSounds: SilentSoundManager.new,
        resolveBackupDirectory: () async => null,
      );

      expect(deps.backup, isNull);
    });

    test(
      'se risolvere la storage esterna solleva, il backup e\' assente',
      () async {
        final AppDependencies deps = await buildAppDependencies(
          openLog: () async => const NoopTapLog(),
          createSounds: SilentSoundManager.new,
          resolveBackupDirectory: () async => throw Exception('storage offesa'),
        );

        expect(deps.backup, isNull);
      },
    );

    test('percorso felice: il backup usa il totale e il giorno veri', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kPrefsCounterTotal: 239338,
      });
      final Directory tempDir = await Directory.systemTemp.createTemp(
        'bootstrap_test',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final AppDependencies deps = await buildAppDependencies(
        openLog: () async => const NoopTapLog(),
        createSounds: SilentSoundManager.new,
        resolveBackupDirectory: () async => tempDir,
      );

      expect(deps.backup, isNotNull);
      await deps.backup!.backupIfNeeded();

      final String today = BackupService.dayKey(DateTime.now());
      final File file = File(
        '${tempDir.path}/$kBackupDirName/${BackupService.fileNameFor(today)}',
      );
      expect(file.existsSync(), isTrue);

      final Map<String, Object?> saved =
          jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      expect(saved[kPrefsCounterTotal], 239338);
    });
  });

  test("il repository parte gia' pronto a contare", () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      kPrefsCounterTotal: 7,
    });

    final AppDependencies deps = await buildAppDependencies(
      openLog: () async => const NoopTapLog(),
      createSounds: SilentSoundManager.new,
      resolveBackupDirectory: () async => null,
    );

    expect(deps.repository.total, 7);
  });

  group('sanity check d\'avvio (startupLogDiscrepancy)', () {
    test('quando log e totale tornano, silenzio', () async {
      expect(await startupLogDiscrepancy(_SumLog(42), 42), isNull);
    });

    test('quando divergono, restituisce la somma del log', () async {
      expect(await startupLogDiscrepancy(_SumLog(40), 42), 40);
    });

    test('un NoopTapLog non fa mai scattare l\'allarme', () async {
      // Col log muto la divergenza e' ovvia e non dice niente.
      expect(await startupLogDiscrepancy(const NoopTapLog(), 42), isNull);
    });

    test('un log che esplode non fa esplodere l\'avvio', () async {
      expect(
        await startupLogDiscrepancy(_SumLog(0, explode: true), 42),
        isNull,
      );
    });
  });
}

/// Log finto con la somma programmata. IMPLEMENTA TapLog (non estende
/// NoopTapLog) di proposito: il check tratta i Noop come "nessun log".
class _SumLog implements TapLog {
  _SumLog(this.sum, {this.explode = false});

  final int sum;
  final bool explode;

  @override
  Future<int> sumOfDeltas() async {
    if (explode) throw StateError('sqflite offeso');
    return sum;
  }

  @override
  Future<void> record(int delta, {TapType type = TapType.tap}) async {}

  @override
  Future<List<TapRecord>> recent({int limit = 100}) async =>
      const <TapRecord>[];

  @override
  Future<List<TapRecord>> dumpAll() async => const <TapRecord>[];

  @override
  Future<int> sumOfTapDeltasBetween(DateTime start, DateTime end) async => 0;

  @override
  Future<List<DateTime>> incrementTimestampsSince(DateTime since) async =>
      const <DateTime>[];

  @override
  Future<Map<int, int>> hourlyTapNet(DateTime start, DateTime end) async =>
      const <int, int>{};

  @override
  Future<void> close() async {}
}
