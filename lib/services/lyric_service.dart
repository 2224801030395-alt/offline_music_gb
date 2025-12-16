import 'dart:convert';
import 'package:http/http.dart' as http;

class LyricService {
  LyricService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Lấy lyric từ API (sử dụng lyrics.ovh API hoặc mock data)
  Future<String?> getLyrics(String artist, String title) async {
    try {
      // Thử lấy từ lyrics.ovh API
      final uri = Uri.https(
        'api.lyrics.ovh',
        '/v1/${Uri.encodeComponent(artist)}/${Uri.encodeComponent(title)}',
      );

      final response = await _client.get(uri).timeout(
        const Duration(seconds: 5),
        onTimeout: () => throw Exception('Timeout'),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final lyrics = data['lyrics'] as String?;
        if (lyrics != null && lyrics.isNotEmpty) {
          return lyrics;
        }
      }
    } catch (e) {
      // Nếu API không có, trả về mock lyric
      return _getMockLyrics(artist, title);
    }

    return _getMockLyrics(artist, title);
  }

  /// Mock lyric cho demo
  String? _getMockLyrics(String artist, String title) {
    // Trả về một số lyric mẫu dựa trên tên bài hát
    final mockLyrics = {
      'nhạc việt': '''
[Verse 1]
Đây là lời bài hát mẫu
Cho bài hát Việt Nam
Tình yêu và cuộc sống
Luôn gắn bó bên nhau

[Chorus]
Hãy cùng nhau hát lên
Những giai điệu yêu thương
Để tâm hồn bay cao
Trong những khúc nhạc hay

[Verse 2]
Mỗi ngày trôi qua
Có những niềm vui mới
Âm nhạc là người bạn
Luôn bên cạnh chúng ta
''',
      'ballad': '''
[Verse 1]
Những giai điệu nhẹ nhàng
Đưa ta về với kỷ niệm xưa
Những khoảnh khắc đẹp đẽ
Vẫn còn mãi trong tim

[Chorus]
Ballad buồn, ballad vui
Kể về những câu chuyện đời
Mỗi nốt nhạc đều có ý nghĩa
Trong từng lời ca

[Verse 2]
Đêm về nghe lại
Những bài hát yêu thương
Để tìm lại cảm xúc
Của những ngày xa xưa
''',
    };

    // Tìm lyric phù hợp hoặc trả về lyric mặc định
    final lowerTitle = title.toLowerCase();
    final lowerArtist = artist.toLowerCase();

    for (final entry in mockLyrics.entries) {
      if (lowerTitle.contains(entry.key) || lowerArtist.contains(entry.key)) {
        return entry.value;
      }
    }

    // Trả về lyric mặc định
    return '''
[Verse 1]
Đây là lời bài hát
Của bài hát bạn đang nghe
Hãy thưởng thức giai điệu
Và cảm nhận từng lời ca

[Chorus]
Hát lên những giai điệu
Để tâm hồn bay cao
Âm nhạc là ngôn ngữ
Của tình yêu và cuộc sống

[Verse 2]
Mỗi bài hát kể một câu chuyện
Về tình yêu, về cuộc sống
Hãy lắng nghe và cảm nhận
Những điều tuyệt vời nhất

[Bridge]
Khi âm nhạc vang lên
Trái tim ta rung động
Những cảm xúc chân thật
Được thể hiện qua từng nốt nhạc

[Outro]
Hãy để âm nhạc
Dẫn lối tâm hồn bạn
Đến những nơi tuyệt đẹp
Trong thế giới của âm thanh
''';
  }
}


