import 'dart:js_interop';
import 'package:web/web.dart' as web;

// A link opened in an existing account tab changes only the fragment.
void listenForAccountLinks() {
  web.window.addEventListener(
    'hashchange',
    ((web.Event event) {
      final uri = Uri.base;
      if (uri.path == '/pilot' &&
          (uri.fragment.startsWith('invite=') ||
              uri.fragment.startsWith('reset='))) {
        web.window.location.reload();
      }
    }).toJS,
  );
}

void clearPilotFragment() =>
    web.window.history.replaceState(null, '', '/pilot');

void navigate(String path) => web.window.location.assign(path);
