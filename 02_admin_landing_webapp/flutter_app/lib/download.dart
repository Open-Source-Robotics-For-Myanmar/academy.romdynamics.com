// Browser-first file download API. Resolves to the `dart:html`
// implementation on web and to an inert stub everywhere else.
export 'download_stub.dart' if (dart.library.html) 'download_web.dart';
