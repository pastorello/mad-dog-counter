/// Le impostazioni regolabili dall'utente.
///
/// Stanno in shared_preferences, non in `config.dart`: lì ci sono solo i loro
/// default (CLAUDE.md → regola d'oro 4). Qui c'è l'unico punto che le legge e
/// le scrive, così il pannello impostazioni e il resto dell'app non toccano
/// mai lo storage direttamente.
library;

import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

class SettingsRepository {
  const SettingsRepository(this._prefs);

  final SharedPreferences _prefs;

  static Future<SettingsRepository> open({SharedPreferences? prefs}) async {
    return SettingsRepository(prefs ?? await SharedPreferences.getInstance());
  }

  /// Interruttore audio degli effetti sonori.
  bool get soundEnabled =>
      _prefs.getBool(kPrefsSoundEnabled) ?? kSoundEnabledDefault;

  Future<void> setSoundEnabled(bool value) async {
    try {
      await _prefs.setBool(kPrefsSoundEnabled, value);
    } catch (_) {
      // Un'impostazione che non si salva è un fastidio, non un disastro:
      // non deve mai propagare.
    }
  }

  /// Ultimo giorno di cui esiste un backup, in formato `YYYYMMDD`.
  /// Null se non è mai stato fatto.
  String? get lastBackupDay => _prefs.getString(kPrefsLastBackupDay);

  Future<void> setLastBackupDay(String day) async {
    try {
      await _prefs.setString(kPrefsLastBackupDay, day);
    } catch (_) {
      // Se non si segna, domani si rifà: un backup in più non fa danni.
    }
  }

  /// Minuti di inattività prima della faccina annoiata.
  int get idleMinutes =>
      _prefs.getInt(kPrefsIdleMinutes) ?? kIdleMinutesDefault;

  Future<void> setIdleMinutes(int value) async {
    try {
      await _prefs.setInt(kPrefsIdleMinutes, value);
    } catch (_) {
      // idem
    }
  }

  /// L'id della stima delle serate passate già caricata nel log (vedi
  /// `history_seed.dart`). Null se non ce n'è mai stata una.
  String? get historyEstimateId => _prefs.getString(kPrefsHistoryEstimateId);

  Future<void> setHistoryEstimateId(String value) async {
    try {
      await _prefs.setString(kPrefsHistoryEstimateId, value);
    } catch (_) {
      // Al prossimo avvio la stima trova le sue serate già occupate e non
      // aggiunge niente: ripeterla non fa danni.
    }
  }

  // --- Record del giorno (cache: quando il log sqflite c'è, fa fede lui) ---

  /// La finestra giornaliera di cui parlano [dailyCount] e
  /// [recordCelebratedWindow]. Null al primissimo avvio.
  String? get dailyWindowKey => _prefs.getString(kPrefsDailyWindowKey);

  Future<void> setDailyWindowKey(String value) async {
    try {
      await _prefs.setString(kPrefsDailyWindowKey, value);
    } catch (_) {
      // Cache: al prossimo avvio si ricalcola dal log.
    }
  }

  /// Conteggio della finestra corrente.
  int get dailyCount => _prefs.getInt(kPrefsDailyCount) ?? 0;

  Future<void> setDailyCount(int value) async {
    try {
      await _prefs.setInt(kPrefsDailyCount, value);
    } catch (_) {
      // idem
    }
  }

  /// Il record storico come lo salvavano le versioni fino alla v5 (stasera
  /// compresa, al picco). Solo lettura: serve a migrare a [priorBestCount].
  int get legacyBestDayCount => _prefs.getInt(kPrefsBestDayCount) ?? 0;

  String? get legacyBestDayKey => _prefs.getString(kPrefsBestDayKey);

  /// Il record delle finestre già chiuse. Null se non è mai stato scritto:
  /// installazione nuova, o aggiornamento da una versione che salvava solo il
  /// record al picco.
  int? get priorBestCount => _prefs.getInt(kPrefsPriorBestCount);

  Future<void> setPriorBestCount(int value) async {
    try {
      await _prefs.setInt(kPrefsPriorBestCount, value);
    } catch (_) {
      // idem
    }
  }

  String? get priorBestKey => _prefs.getString(kPrefsPriorBestKey);

  /// Null cancella: il log può dire che nessuna finestra chiusa ha un record.
  Future<void> setPriorBestKey(String? value) async {
    try {
      if (value == null) {
        await _prefs.remove(kPrefsPriorBestKey);
      } else {
        await _prefs.setString(kPrefsPriorBestKey, value);
      }
    } catch (_) {
      // idem
    }
  }

  /// Il record impostato a mano dal pannello. Null se non è mai stato fatto.
  int? get manualRecordCount => _prefs.getInt(kPrefsManualRecordCount);

  /// La finestra in cui è stato impostato [manualRecordCount].
  String? get manualRecordKey => _prefs.getString(kPrefsManualRecordKey);

  /// Prima il numero, poi la chiave: senza la chiave il numero non vale, così
  /// una scrittura a metà non lascia un record a mano senza la sua finestra.
  Future<void> setManualRecord(int count, String windowKey) async {
    try {
      await _prefs.setInt(kPrefsManualRecordCount, count);
      await _prefs.setString(kPrefsManualRecordKey, windowKey);
    } catch (_) {
      // Il record delle finestre chiuse è già scritto: al peggio il prossimo
      // ricalcolo dal log non sa del valore a mano.
    }
  }

  /// La finestra in cui la festa del record è già partita.
  String? get recordCelebratedWindow =>
      _prefs.getString(kPrefsRecordCelebratedWindow);

  Future<void> setRecordCelebratedWindow(String value) async {
    try {
      await _prefs.setString(kPrefsRecordCelebratedWindow, value);
    } catch (_) {
      // Al peggio si festeggia due volte: un dramma sopportabile.
    }
  }

  /// La festa del record si riarma: una correzione ha tolto il record alla
  /// finestra in corso.
  Future<void> clearRecordCelebratedWindow() async {
    try {
      await _prefs.remove(kPrefsRecordCelebratedWindow);
    } catch (_) {
      // Al peggio la festa non riparte stasera.
    }
  }

  // --- Tilt ---

  /// Oltre quanti mad dog in [kTiltWindow] scatta il tilt.
  int get tiltThreshold =>
      _prefs.getInt(kPrefsTiltThreshold) ?? kTiltThresholdDefault;

  Future<void> setTiltThreshold(int value) async {
    try {
      await _prefs.setInt(kPrefsTiltThreshold, value);
    } catch (_) {
      // idem
    }
  }

  /// Quanti secondi resta in scena il tilt.
  int get tiltDurationSeconds =>
      _prefs.getInt(kPrefsTiltDurationSeconds) ?? kTiltDurationSecondsDefault;

  Future<void> setTiltDurationSeconds(int value) async {
    try {
      await _prefs.setInt(kPrefsTiltDurationSeconds, value);
    } catch (_) {
      // idem
    }
  }

  /// Ogni quanti tap di combo piomba il timbro gigante di Ciommo.
  int get ciommoInterval =>
      _prefs.getInt(kPrefsCiommoInterval) ?? kCiommoIntervalDefault;

  Future<void> setCiommoInterval(int value) async {
    try {
      await _prefs.setInt(kPrefsCiommoInterval, value);
    } catch (_) {
      // idem
    }
  }

  /// Il tema stagionale scelto dal pannello (il `dbValue` di `Season`).
  /// Null o sconosciuto ⇒ nessuna stagione.
  String? get season => _prefs.getString(kPrefsSeason);

  Future<void> setSeason(String value) async {
    try {
      await _prefs.setString(kPrefsSeason, value);
    } catch (_) {
      // idem
    }
  }

  /// Il messaggio sotto al TILT. Vuoto ⇒ la UI mostra il default.
  String get tiltMessage =>
      _prefs.getString(kPrefsTiltMessage) ?? kTiltMessageDefault;

  Future<void> setTiltMessage(String value) async {
    try {
      await _prefs.setString(kPrefsTiltMessage, value);
    } catch (_) {
      // idem
    }
  }
}
