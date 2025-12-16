class Track {
  Track({
    required this.id,
    required this.name,
    required this.artist,
    required this.album,
    required this.imageUrl,
    required this.previewUrl,
    required this.durationSeconds,
  });

  final String id;
  final String name;
  final String artist;
  final String album;
  final String imageUrl;
  final String previewUrl;
  final int durationSeconds;

  bool get hasPreview => previewUrl.isNotEmpty;

  factory Track.fromItunesJson(Map<String, dynamic> json) {
    final art = (json['artworkUrl100'] as String? ?? '')
        .replaceAll('100x100', '400x400');
    final durationMs = json['trackTimeMillis'] as int? ?? 0;
    return Track(
      id: json['trackId']?.toString() ?? '',
      name: json['trackName'] as String? ?? 'Untitled',
      artist: json['artistName'] as String? ?? 'Unknown',
      album: json['collectionName'] as String? ?? '',
      imageUrl: art,
      previewUrl: json['previewUrl'] as String? ?? '',
      durationSeconds: (durationMs / 1000).round(),
    );
  }
}

