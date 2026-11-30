import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Offline tips & rules viewer.
///
/// The HTML is embedded in the bundle and rendered with [InAppWebView] from
/// [InAppWebViewInitialData]; the game never loads anything from the network.
class TipsViewerScreen extends StatelessWidget {
  const TipsViewerScreen({super.key});

  static const List<String> _tips = <String>[
    'Swipe up, down, left or right to slide every tile at once.',
    'Two tiles with the same number merge into one and add to your score.',
    'Keep your biggest tile in a corner and build the rest around it.',
    'Try to keep one line free so you always have room to move.',
    'A new tile appears after every move, most of the time it is a 2.',
    'Undo gives you a single step back when a move goes wrong.',
    'Reaching 2048 wins the round, but you can keep playing for a higher score.',
  ];

  static String _offlineHtml() {
    final buffer = StringBuffer();
    buffer.writeln('<!DOCTYPE html><html><head>');
    buffer.writeln('<meta name="viewport" content="width=device-width, initial-scale=1.0">');
    buffer.writeln('<style>');
    buffer.writeln('body{margin:0;padding:20px;background:#FAF8EF;color:#4B4237;');
    buffer.writeln('font-family:-apple-system,Roboto,Helvetica,Arial,sans-serif;}');
    buffer.writeln('h1{font-size:22px;margin:0 0 4px 0;color:#8F7A66;}');
    buffer.writeln('p.sub{margin:0 0 18px 0;opacity:.75;font-size:13px;}');
    buffer.writeln('ol{padding-left:20px;margin:0;}');
    buffer.writeln('li{background:#EFE7DC;margin:0 0 10px 0;padding:12px 14px;');
    buffer.writeln('border-radius:10px;font-size:15px;line-height:1.4;}');
    buffer.writeln('</style></head><body>');
    buffer.writeln('<h1>2048 Classic &middot; Tips</h1>');
    buffer.writeln('<p class="sub">All of this is stored inside the app, no external page is loaded.</p>');
    buffer.writeln('<ol>');
    for (final tip in _tips) {
      buffer.writeln('<li>$tip</li>');
    }
    buffer.writeln('</ol></body></html>');
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Game tips'),
        backgroundColor: const Color(0xFFBBADA0),
        foregroundColor: Colors.white,
      ),
      body: InAppWebView(
        initialData: InAppWebViewInitialData(data: _offlineHtml()),
        initialSettings: InAppWebViewSettings(
          javaScriptEnabled: false,
          transparentBackground: false,
        ),
      ),
    );
  }
}
