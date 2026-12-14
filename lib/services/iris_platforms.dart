import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

/// IRIS separates the hourly timetable from live changes. Their common
/// identifier represents one train call at one station.
class IrisPlatforms {
  static final _cache =
      <String, ({DateTime expires, Future<XmlDocument> data})>{};

  static void clearCache() => _cache.clear();

  static Future<XmlDocument> _read(String path, Duration ttl) async {
    final now = DateTime.now();
    _cache.removeWhere((_, entry) => !entry.expires.isAfter(now));
    final cached = _cache[path];
    if (cached != null) return cached.data;

    Future<XmlDocument> load() async {
      final uri = Uri.https('iris.noncd.db.de', '/iris-tts/timetable/$path');
      final response = await http.get(uri).timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) {
        throw http.ClientException('IRIS unavailable', uri);
      }
      final doc = XmlDocument.parse(utf8.decode(response.bodyBytes));
      if (doc.rootElement.name.local != 'timetable') {
        throw const FormatException('Expected an IRIS timetable');
      }
      return doc;
    }

    final future = load();
    _cache[path] = (expires: now.add(ttl), data: future);
    try {
      return await future;
    } catch (_) {
      if (_cache[path]?.data == future) _cache.remove(path);
      rethrow;
    }
  }

  static Future<String?> lookup({
    required String eva,
    required String line,
    required String headsign,
    required DateTime departure,
  }) async {
    String pair(int n) => n.toString().padLeft(2, '0');
    final date =
        '${pair(departure.year % 100)}${pair(departure.month)}${pair(departure.day)}';
    final hour = pair(departure.hour);
    final planned = '$date$hour${pair(departure.minute)}';
    try {
      final boards = await Future.wait([
        _read('plan/$eva/$date/$hour', const Duration(minutes: 30)),
        _read('fchg/$eva', const Duration(seconds: 45)),
      ]);
      if (boards.last.rootElement.getAttribute('eva') != eva) return null;
      String direction(String value) => value
          .toUpperCase()
          .replaceAll('HAUPTBAHNHOF', 'HBF')
          .replaceAll(RegExp(r'[\s()-]'), '');
      final matches = boards.first.rootElement.findElements('s').where((call) {
        final dp = call.getElement('dp');
        if (dp == null ||
            dp.getAttribute('pt') != planned ||
            dp.getAttribute('l') != line ||
            dp.getAttribute('ps') == 'c') {
          return false;
        }
        final destination = dp.getAttribute('ppth')?.split('|').last;
        return destination != null &&
            destination.isNotEmpty &&
            direction(destination) == direction(headsign);
      }).toList();
      if (matches.length != 1) return null;
      final call = matches.single;
      final id = call.getAttribute('id');
      if (id == null) return null;
      final updates = boards.last.rootElement
          .findElements('s')
          .where((s) => s.getAttribute('id') == id)
          .toList();
      if (updates.length > 1) return null;
      final live = updates.firstOrNull?.getElement('dp');
      if (live?.getAttribute('cs') == 'c') return null;
      final track = (live?.getAttribute('cp') ??
              call.getElement('dp')?.getAttribute('pp'))
          ?.trim();
      return track == null || track.isEmpty ? null : track;
    } catch (_) {
      return null;
    }
  }
}
