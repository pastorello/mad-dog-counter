import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Apre il selettore file del browser e ne restituisce il testo (UTF-8).
/// Null se si annulla o se la lettura fallisce: mai un'eccezione.
Future<String?> pickTextFile() async {
  final Completer<String?> done = Completer<String?>();
  final web.HTMLInputElement input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.csv,.txt,text/csv,text/plain';

  void finish(String? value) {
    if (!done.isCompleted) done.complete(value);
  }

  input.onchange = ((web.Event _) {
    final web.FileList? files = input.files;
    if (files == null || files.length == 0) {
      finish(null);
      return;
    }
    files
        .item(0)!
        .text()
        .toDart
        .then(
          (JSString text) => finish(text.toDart),
          onError: (Object _) => finish(null),
        );
  }).toJS;
  // Annullare il selettore: dove il browser lo segnala, si chiude subito.
  input.addEventListener('cancel', ((web.Event _) => finish(null)).toJS);

  try {
    input.click();
  } catch (_) {
    finish(null);
  }
  return done.future;
}

/// Ricarica la pagina: l'app riparte e rilegge il log appena importato.
void reloadPage() => web.window.location.reload();
