// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:typed_data';

/// Save bytes in the browser with no extra click or intermediate page.
/// The JWT is fetched by [AdminApiService] first, so the download itself is a
/// Blob URL and needs no token in the URL.
void downloadBytes(List<int> bytes, String filename) {
  final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  final url = html.Url.createObjectUrlFromBlob(
    html.Blob(<dynamic>[data], 'application/json'),
  );
  final anchor = html.AnchorElement(href: url)
    ..download = filename
    ..style.display = 'none';
  html.document.body?.children.add(anchor);
  anchor.click();
  anchor.remove();
  html.Url.revokeObjectUrl(url);
}
