/// Scegliere un file di testo dal dispositivo e ricaricare la pagina.
///
/// Servono solo alla versione web (import dello storico da CSV): sul tablet
/// Android il log è sqflite e l'import non si offre. L'implementazione vera
/// è in `text_file_web.dart`; altrove ci sono stub che non fanno niente.
library;

export 'text_file_stub.dart' if (dart.library.js_interop) 'text_file_web.dart';
