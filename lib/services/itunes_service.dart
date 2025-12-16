import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/track.dart';

class ItunesService {
  ItunesService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<List<Track>> search(String term, {int limit = 30}) async {
    final uri = Uri.https(
      'itunes.apple.com',
      '/search',
      {
        'term': term,
        'entity': 'song',
        'limit': '$limit',
      },
    );

    final res = await _client.get(uri);
    if (res.statusCode != 200) {
      throw Exception('iTunes API error: ${res.statusCode} ${res.body}');
    }

    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final results = body['results'] as List<dynamic>? ?? [];
    return results
        .map((e) => Track.fromItunesJson(e as Map<String, dynamic>))
        .where((t) => t.hasPreview)
        .toList();
  }

  Future<List<Track>> trending({int limit = 30}) {
    // mặc định lấy từ khóa phổ biến để có preview ổn định
    return search('top hits', limit: limit);
  }
}

