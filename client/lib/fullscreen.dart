// File: lib/fullscreen.dart
// Asks the phone's browser for fullscreen, so the browser's address and
// tool bars don't take room from the player page. Browsers only allow it
// in answer to a tap, so ClientApp calls requestFullscreen on the first
// pointer up, and again after the player leaves fullscreen.
//
// Where the browser has no Fullscreen API for pages (Safari on iPhone)
// this does nothing; adding the page to the home screen gets the same
// effect there (see web/manifest.json and the meta tags in index.html).

import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Asks for fullscreen unless the page already is, or the browser can't.
/// Never throws: a refusal leaves the page as it was.
void requestFullscreen() {
  try {
    final document = web.document;
    if (!document.fullscreenEnabled || document.fullscreenElement != null) {
      return;
    }
    document.documentElement?.requestFullscreen().toDart.catchError(
      (Object _) => null,
    );
  } on Object {
    // Older browsers without the API.
  }
}
