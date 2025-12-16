import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:just_audio/just_audio.dart';

import 'models/track.dart';
import 'services/itunes_service.dart';
import 'services/lyric_service.dart';

void main() {
  runApp(const MusicApp());
}

class MusicApp extends StatelessWidget {
  const MusicApp({super.key});

  @override
  Widget build(BuildContext context) {
    final baseTheme = ThemeData(
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFFFF6B35), // Orange accent
        brightness: Brightness.light,
      ),
      useMaterial3: true,
      scaffoldBackgroundColor: Colors.white, // White background
      textTheme: GoogleFonts.poppinsTextTheme(ThemeData.light().textTheme),
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'offline_music_app',
      theme: baseTheme,
      home: const MusicHome(),
    );
  }
}

class MusicHome extends StatefulWidget {
  const MusicHome({super.key});

  @override
  State<MusicHome> createState() => _MusicHomeState();
}

class _MusicHomeState extends State<MusicHome> {
  final _service = ItunesService();
  final _lyricService = LyricService();
  final _player = AudioPlayer();

  bool _loading = false;
  bool _buffering = false;
  String? _error;
  List<Track> _tracks = const [];
  List<Track> _currentList = const [];
  Track? _current;
  int? _currentIndex;
  final Set<String> _favoriteIds = {};
  final List<Track> _favorites = [];
  final List<Track> _recentlyPlayed = [];
  final List<String> _searchHistory = [];

  // Shuffle and Repeat modes
  bool _shuffleMode = false;
  LoopMode _repeatMode = LoopMode.off;
  List<Track> _originalList = [];

  int _tabIndex = 0;
  String _activeTag = 'Nhạc Việt';
  String _currentTerm = 'nhạc việt';
  final _homeTags = const ['Nhạc Việt', 'Ballad', 'Remix', 'Acoustic', 'Indie'];
  final _exploreTags = const ['Top Hits', 'US-UK', 'K-Pop', 'EDM', 'Lofi'];
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _initAudio();
    _loadHome();
  }

  Future<void> _initAudio() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());

    _player.playerStateStream.listen((state) {
      setState(() {
        _buffering = state.processingState == ProcessingState.loading ||
            state.processingState == ProcessingState.buffering;
      });
    });
  }

  Future<void> _loadHome() async {
    _activeTag = 'Nhạc Việt';
    _currentTerm = 'nhạc việt';
    await _search(_currentTerm);
  }

  Future<void> _loadExplore() async {
    _activeTag = 'Top Hits';
    _currentTerm = 'global top hits';
    await _search(_currentTerm);
  }

  Future<void> _loadByTag(String tag) async {
    String term = _currentTerm;
    if (_tabIndex == 0) {
      switch (tag) {
        case 'Ballad':
          term = 'nhạc việt ballad';
          break;
        case 'Remix':
          term = 'nhạc việt remix';
          break;
        case 'Acoustic':
          term = 'nhạc việt acoustic';
          break;
        case 'Indie':
          term = 'indie viet';
          break;
        default:
          term = 'nhạc việt';
      }
    } else if (_tabIndex == 1) {
      switch (tag) {
        case 'US-UK':
          term = 'us uk hits';
          break;
        case 'K-Pop':
          term = 'kpop hits';
          break;
        case 'EDM':
          term = 'edm hits';
          break;
        case 'Lofi':
          term = 'lofi chill';
          break;
        default:
          term = 'top hits world';
      }
    }
    _activeTag = tag;
    _currentTerm = term;
    await _search(term);
  }

  Future<void> _search(String term) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await _service.search(term);
      setState(() {
        _tracks = items;
      });
      _addToSearchHistory(term);
    } catch (e) {
      setState(() {
        _error = e.toString();
      });
    } finally {
      setState(() {
        _loading = false;
      });
    }
  }

  Future<void> _play(Track track, int index, {required List<Track> source}) async {
    try {
      setState(() {
        _current = track;
        _currentIndex = index;
        _currentList = List<Track>.from(source);
        _buffering = true;
        
        // Add to recently played
        _recentlyPlayed.removeWhere((t) => t.id == track.id);
        _recentlyPlayed.insert(0, track);
        if (_recentlyPlayed.length > 50) {
          _recentlyPlayed.removeLast();
        }
      });
      await _player.setUrl(track.previewUrl);
      await _player.play();
      
      // Handle repeat mode
      _player.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed) {
          if (_repeatMode == LoopMode.one) {
            _player.seek(Duration.zero);
            _player.play();
          } else if (_repeatMode == LoopMode.all) {
            _playNext();
          }
        }
      });
    } catch (e) {
      setState(() {
        _error = 'Không phát được: $e';
      });
    }
  }

  Future<void> _togglePlay(Track track, int index, {required List<Track> source}) async {
    if (_current?.id == track.id && _player.playing) {
      await _player.pause();
      setState(() {});
      return;
    }
    await _play(track, index, source: source);
  }

  Future<void> _playNext() async {
    if (_currentIndex == null || _currentList.isEmpty) return;
    int nextIndex;
    if (_shuffleMode) {
      nextIndex = DateTime.now().millisecondsSinceEpoch % _currentList.length;
    } else {
      nextIndex = (_currentIndex! + 1) % _currentList.length;
    }
    await _play(_currentList[nextIndex], nextIndex, source: _currentList);
  }

  Future<void> _playPrev() async {
    if (_currentIndex == null || _currentList.isEmpty) return;
    int prevIndex;
    if (_shuffleMode) {
      prevIndex = DateTime.now().millisecondsSinceEpoch % _currentList.length;
    } else {
      prevIndex = (_currentIndex! - 1 + _currentList.length) % _currentList.length;
    }
    await _play(_currentList[prevIndex], prevIndex, source: _currentList);
  }

  void _toggleShuffle() {
    setState(() {
      _shuffleMode = !_shuffleMode;
      if (_shuffleMode && _currentList.isNotEmpty) {
        _originalList = List<Track>.from(_currentList);
        _currentList.shuffle();
        if (_currentIndex != null) {
          final currentTrack = _originalList[_currentIndex!];
          _currentIndex = _currentList.indexWhere((t) => t.id == currentTrack.id);
        }
      } else if (!_shuffleMode && _originalList.isNotEmpty) {
        if (_currentIndex != null && _currentIndex! < _originalList.length) {
          final currentTrack = _currentList[_currentIndex!];
          _currentList = List<Track>.from(_originalList);
          _currentIndex = _originalList.indexWhere((t) => t.id == currentTrack.id);
        } else {
          _currentList = List<Track>.from(_originalList);
        }
      }
    });
  }

  void _toggleRepeat() {
    setState(() {
      switch (_repeatMode) {
        case LoopMode.off:
          _repeatMode = LoopMode.one;
          _player.setLoopMode(LoopMode.one);
          break;
        case LoopMode.one:
          _repeatMode = LoopMode.all;
          _player.setLoopMode(LoopMode.all);
          break;
        case LoopMode.all:
          _repeatMode = LoopMode.off;
          _player.setLoopMode(LoopMode.off);
          break;
      }
    });
  }

  void _addToSearchHistory(String term) {
    if (term.trim().isEmpty) return;
    setState(() {
      _searchHistory.remove(term.trim());
      _searchHistory.insert(0, term.trim());
      if (_searchHistory.length > 10) {
        _searchHistory.removeLast();
      }
    });
  }

  void _clearSearchHistory() {
    setState(() {
      _searchHistory.clear();
    });
  }

  void _toggleFavorite(Track track) {
    setState(() {
      if (_favoriteIds.contains(track.id)) {
        _favoriteIds.remove(track.id);
        _favorites.removeWhere((t) => t.id == track.id);
      } else {
        _favoriteIds.add(track.id);
        // tránh trùng
        _favorites.removeWhere((t) => t.id == track.id);
        _favorites.add(track);
      }
    });
  }

  void _showNowPlaying() {
    final track = _current;
    if (track == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StreamBuilder<PlayerState>(
          stream: _player.playerStateStream,
          builder: (context, _) {
            final playingTrack = _current;
            if (playingTrack == null) {
              return const SizedBox.shrink();
            }
            final isPlaying = _player.playing;
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: 20 + MediaQuery.of(context).viewPadding.bottom,
              ),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.97,
                child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Color(0xFFFFC299).withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                  const SizedBox(height: 20),
                  Builder(builder: (context) {
                    final size = MediaQuery.of(context).size;
                    final imgSize =
                        (size.width - 40).clamp(240.0, 380.0); // responsive
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.network(
                        playingTrack.imageUrl,
                        width: imgSize,
                        height: imgSize,
                        fit: BoxFit.cover,
                      ),
                    );
                  }),
                  const SizedBox(height: 20),
                  Column(
                    children: [
                      Text(
                        playingTrack.name,
                        style: const TextStyle(
                          color: Color(0xFFFF6B35),
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${playingTrack.artist} • ${playingTrack.album}',
                        style: GoogleFonts.poppins(
                          color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                          fontSize: 16,
                          fontWeight: FontWeight.w400,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                      const SizedBox(height: 14),
                      _buildProgressBar(),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            iconSize: 24,
                            onPressed: _toggleShuffle,
                            icon: Icon(
                              _shuffleMode ? Icons.shuffle : Icons.shuffle_outlined,
                            ),
                            color: _shuffleMode ? const Color(0xFFFF6B35) : Color(0xFFFF6B35).withValues(alpha: 0.6),
                            tooltip: 'Shuffle',
                          ),
                          IconButton(
                            iconSize: 24,
                            onPressed: _toggleRepeat,
                            icon: Icon(
                              _repeatMode == LoopMode.one 
                                  ? Icons.repeat_one 
                                  : _repeatMode == LoopMode.all
                                      ? Icons.repeat
                                      : Icons.repeat_outlined,
                            ),
                            color: _repeatMode != LoopMode.off ? const Color(0xFFFF6B35) : Color(0xFFFF6B35).withValues(alpha: 0.6),
                            tooltip: 'Repeat',
                          ),
                          IconButton(
                            iconSize: 24,
                            onPressed: () => _toggleFavorite(playingTrack),
                            icon: Icon(
                              _favoriteIds.contains(playingTrack.id)
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                            ),
                            color: const Color(0xFFFF6B35),
                          ),
                      const SizedBox(width: 12),
                          IconButton(
                            iconSize: 30,
                            onPressed: _playPrev,
                            icon: const Icon(Icons.skip_previous),
                            color: const Color(0xFFFF6B35),
                          ),
                      const SizedBox(width: 20),
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFFFC299), Color(0xFFFFE0CC)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0xFFFFC299).withValues(alpha: 0.5),
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: IconButton(
                              iconSize: 28,
                              onPressed: () => _togglePlay(
                                playingTrack,
                                _currentIndex ?? 0,
                                source: _currentList,
                              ),
                              icon: Icon(
                                isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                color: const Color(0xFFFF6B35),
                              ),
                            ),
                          ),
                      const SizedBox(width: 20),
                          IconButton(
                            iconSize: 30,
                            onPressed: _playNext,
                            icon: const Icon(Icons.skip_next),
                            color: const Color(0xFFFF6B35),
                          ),
                          IconButton(
                            iconSize: 26,
                            onPressed: _showQueue,
                            icon: const Icon(Icons.queue_music),
                            color: const Color(0xFFFF6B35),
                          ),
                          IconButton(
                            iconSize: 26,
                            onPressed: () => _showLyrics(playingTrack),
                            icon: const Icon(Icons.lyrics),
                            color: const Color(0xFFFF6B35),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      _buildVolume(),
                      const SizedBox(height: 120),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showQueue() {
    if (_currentList.isEmpty || _currentIndex == null) return;
    final upcoming = _currentList.skip(_currentIndex! + 1).toList();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (ctx, controller) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Sẽ phát tiếp',
                    style: TextStyle(
                      color: Color(0xFFFF6B35),
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (upcoming.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(8.0),
                      child: Text(
                        'Hết danh sách.',
                        style: TextStyle(color: Color(0xFFFF6B35)),
                      ),
                    )
                  else
                    Expanded(
                      child: ListView.builder(
                        controller: controller,
                        itemCount: upcoming.length,
                        itemBuilder: (context, i) {
                          final t = upcoming[i];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                t.imageUrl,
                                width: 48,
                                height: 48,
                                fit: BoxFit.cover,
                              ),
                            ),
                            title: Text(
                              t.name,
                              style: const TextStyle(color: Color(0xFFFF6B35)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              t.artist,
                              style: TextStyle(
                                color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: IconButton(
                              icon:
                                  const Icon(Icons.play_arrow, color: Color(0xFFFF6B35)),
                              onPressed: () {
                                Navigator.of(context).pop();
                                final idx = _currentList.indexWhere(
                                    (e) => e.id == t.id);
                                if (idx != -1) {
                                  _play(t, idx, source: _currentList);
                                }
                              },
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showLyrics(Track track) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return FutureBuilder<String?>(
          future: _lyricService.getLyrics(track.artist, track.name),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(context).viewPadding.bottom,
                ),
                child: const SizedBox(
                  height: 200,
                  child: Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFF6B35)),
                    ),
                  ),
                ),
              );
            }

            final lyrics = snapshot.data;
            if (lyrics == null || lyrics.isEmpty) {
              return Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 20,
                  bottom: 20 + MediaQuery.of(context).viewPadding.bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Color(0xFFFFC299).withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Icon(
                      Icons.music_off,
                      size: 64,
                      color: Color(0xFFFF6B35),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Không tìm thấy lời bài hát',
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFFF6B35),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Lời bài hát cho "${track.name}" chưa có sẵn',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              );
            }

            return DraggableScrollableSheet(
              initialChildSize: 0.9,
              minChildSize: 0.5,
              maxChildSize: 0.95,
              expand: false,
              builder: (ctx, controller) {
                return Padding(
                  padding: EdgeInsets.only(
                    left: 20,
                    right: 20,
                    top: 20,
                    bottom: 20 + MediaQuery.of(context).viewPadding.bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Color(0xFFFFC299).withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(
                              track.imageUrl,
                              width: 60,
                              height: 60,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track.name,
                                  style: GoogleFonts.poppins(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFFFF6B35),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  track.artist,
                                  style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Expanded(
                        child: SingleChildScrollView(
                          controller: controller,
                          child: Text(
                            lyrics,
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              height: 1.8,
                              color: const Color(0xFFFF6B35),
                              letterSpacing: 0.3,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildVolume() {
    return StreamBuilder<double>(
      stream: _player.volumeStream,
      builder: (context, snapshot) {
        final vol = snapshot.data ?? _player.volume;
        return Row(
          children: [
            const Icon(Icons.volume_down, color: Color(0xFFFF6B35)),
            Expanded(
              child: Slider(
                value: vol,
                max: 1.0,
                min: 0.0,
                onChanged: (v) => _player.setVolume(v),
                activeColor: const Color(0xFFFFC299),
                inactiveColor: Color(0xFFFFC299).withValues(alpha: 0.3),
              ),
            ),
            const Icon(Icons.volume_up, color: Color(0xFFFF6B35)),
          ],
        );
      },
    );
  }

  StreamBuilder<Duration> _buildProgressBar() {
    return StreamBuilder<Duration>(
      stream: _player.positionStream,
      builder: (context, snapshot) {
        final pos = snapshot.data ?? Duration.zero;
        final total = _player.duration ?? Duration.zero;
        return Column(
          children: [
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 7),
              ),
              child: Slider(
                value: pos.inMilliseconds.toDouble().clamp(
                      0,
                      total.inMilliseconds.toDouble().clamp(1, double.infinity),
                    ),
                max: total.inMilliseconds
                    .toDouble()
                    .clamp(1, double.infinity),
                onChanged: (v) =>
                    _player.seek(Duration(milliseconds: v.toInt())),
                activeColor: const Color(0xFFFFC299),
                inactiveColor: Color(0xFFFFC299).withValues(alpha: 0.3),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _formatDuration(pos),
                    style: TextStyle(
                      color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    _formatDuration(total),
                    style: TextStyle(
                      color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Stack(
          children: [
            _buildGradient(),
            Column(
              children: [
                _buildTopAppBar(),
                _buildSearchBar(),
                Expanded(child: _buildTabContent()),
                _buildMiniPlayer(),
                _buildBottomNav(),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabContent() {
    switch (_tabIndex) {
      case 0:
        return _buildFeedPage(
          title: 'Nhạc Việt',
          subtitle: 'Dành cho bạn',
          tags: _homeTags,
          onRefresh: _loadHome,
        );
      case 1:
        return _buildExplorePage();
      case 2:
        return _buildLibraryPage();
      default:
        return _buildSearchPage();
    }
  }

  Widget _buildFeedPage({
    required String title,
    required String subtitle,
    required List<String> tags,
    required Future<void> Function() onRefresh,
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(title, subtitle, onRefresh),
          const SizedBox(height: 14),
          _buildChips(tags),
          const SizedBox(height: 20),
          if (_recentlyPlayed.isNotEmpty) ...[
            _buildRecentlyPlayedSection(),
            const SizedBox(height: 20),
          ],
          if (_favorites.isNotEmpty) ...[
            _buildCollectionSection(),
            const SizedBox(height: 20),
          ],
          _buildHeroCard(),
          const SizedBox(height: 12),
          _buildListContent(),
        ],
      ),
    );
  }

  Widget _buildRecentlyPlayedSection() {
    if (_recentlyPlayed.isEmpty) return const SizedBox.shrink();
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Gần đây',
              style: GoogleFonts.poppins(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: const Color(0xFFFF6B35),
              ),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  _recentlyPlayed.clear();
                });
              },
              child: Text(
                'Xóa',
                style: GoogleFonts.poppins(
                  color: const Color(0xFFFFC299),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 180,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _recentlyPlayed.length > 5 ? 5 : _recentlyPlayed.length,
            separatorBuilder: (context, index) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final track = _recentlyPlayed[index];
              final isCurrent = _current?.id == track.id && _player.playing;
              return GestureDetector(
                onTap: () {
                  final idx = _tracks.indexWhere((t) => t.id == track.id);
                  if (idx != -1) {
                    _togglePlay(track, idx, source: _tracks);
                  }
                },
                child: Container(
                  width: 140,
                  decoration: BoxDecoration(
                    gradient: isCurrent
                        ? LinearGradient(
                            colors: [
                              Color(0xFFFFC299).withValues(alpha: 0.3),
                              Color(0xFFFFE0CC).withValues(alpha: 0.2),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : LinearGradient(
                            colors: [
                              Colors.white.withValues(alpha: 0.1),
                              Colors.white.withValues(alpha: 0.05),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isCurrent
                          ? Color(0xFFFFC299).withValues(alpha: 0.5)
                          : Colors.white.withValues(alpha: 0.15),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isCurrent
                            ? Color(0xFFFFC299).withValues(alpha: 0.3)
                            : Color(0xFFFFC299).withValues(alpha: 0.3),
                        blurRadius: 15,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: Color(0xFFFFC299).withValues(alpha: 0.3),
                                blurRadius: 15,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.network(
                                  track.imageUrl,
                                  fit: BoxFit.cover,
                                ),
                                if (isCurrent)
                                  Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Colors.transparent,
                                          Color(0xFFFFC299).withValues(alpha: 0.6),
                                        ],
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  bottom: 6,
                                  right: 6,
                                  child: Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [Color(0xFFFFC299), Color(0xFFFFE0CC)],
                                      ),
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Color(0xFFFFC299).withValues(alpha: 0.3),
                                          blurRadius: 8,
                                        ),
                                      ],
                                    ),
                                    child: IconButton(
                                      padding: EdgeInsets.zero,
                                      icon: Icon(
                                        isCurrent && _player.playing
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                      onPressed: () {
                                        final idx = _tracks.indexWhere((t) => t.id == track.id);
                                        if (idx != -1) {
                                          _togglePlay(track, idx, source: _tracks);
                                        }
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track.name,
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFFFF6B35),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              track.artist,
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                fontWeight: FontWeight.w400,
                                color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildExplorePage() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Khám phá',
                    style: GoogleFonts.poppins(
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFFFF6B35),
                      letterSpacing: -1.5,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Khám phá âm nhạc thế giới',
                    style: GoogleFonts.poppins(
                      color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                      fontSize: 16,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
              Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFC299), Color(0xFFFFE0CC)],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0xFFFFC299).withValues(alpha: 0.4),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: IconButton(
                  onPressed: _loading ? null : _loadExplore,
                  icon: _loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            valueColor: AlwaysStoppedAnimation<Color>(const Color(0xFFFF6B35)),
                          ),
                        )
                      : const Icon(Icons.refresh_rounded, size: 22),
                  color: const Color(0xFFFF6B35),
                  tooltip: 'Làm mới',
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          _buildChips(_exploreTags),
          const SizedBox(height: 24),
          if (_tracks.isNotEmpty) ...[
            _buildFeaturedSection(),
            const SizedBox(height: 24),
            Text(
              'Tất cả bài hát',
              style: GoogleFonts.poppins(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            _buildGridList(),
          ] else if (_loading)
            const SizedBox(
              height: 300,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Color(0xFFFF6B35)),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  children: [
                    Icon(
                      Icons.music_off_rounded,
                      size: 64,
                      color: Colors.white.withValues(alpha: 0.3),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Chưa có bài hát nào',
                      style: GoogleFonts.poppins(
                        color: Colors.white.withValues(alpha: 0.5),
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 160),
        ],
      ),
    );
  }

  Widget _buildFeaturedSection() {
    if (_tracks.isEmpty) return const SizedBox.shrink();
    final featuredTrack = _tracks.first;
    return GestureDetector(
      onTap: () => _togglePlay(featuredTrack, 0, source: _tracks),
      child: Container(
        height: 200,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFFFC299).withValues(alpha: 0.3),
              Color(0xFFFFE0CC).withValues(alpha: 0.2),
              Colors.white.withValues(alpha: 0.1),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.2),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Color(0xFFFFC299).withValues(alpha: 0.3),
              blurRadius: 30,
              offset: const Offset(0, 15),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -20,
              top: -20,
              child: Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 20,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Image.network(
                    featuredTrack.imageUrl,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 24,
              bottom: 24,
              right: 120,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'Nổi bật',
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    featuredTrack.name,
                    style: GoogleFonts.poppins(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      height: 1.2,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    featuredTrack.artist,
                    style: GoogleFonts.poppins(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Positioned(
              right: 24,
              bottom: 24,
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFC299), Color(0xFFFFE0CC)],
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0xFFFFC299).withValues(alpha: 0.5),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: IconButton(
                  icon: Icon(
                    _current?.id == featuredTrack.id && _player.playing
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                  onPressed: () => _togglePlay(featuredTrack, 0, source: _tracks),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGridList() {
    if (_tracks.length <= 1) {
      return const SizedBox.shrink();
    }
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 0.75,
      ),
      itemCount: _tracks.length - 1,
      itemBuilder: (context, index) {
        final trackIndex = index + 1;
        if (trackIndex >= _tracks.length) {
          return const SizedBox.shrink();
        }
        final track = _tracks[trackIndex]; // Skip first track (featured)
        final isCurrent = _current?.id == track.id && _player.playing;
        return GestureDetector(
          onTap: () => _togglePlay(track, trackIndex, source: _tracks),
          child: Container(
            decoration: BoxDecoration(
              gradient: isCurrent
                  ? LinearGradient(
                      colors: [
                        Color(0xFFFFC299).withValues(alpha: 0.3),
                        Color(0xFFFFE0CC).withValues(alpha: 0.2),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : LinearGradient(
                      colors: [
                        Colors.white.withValues(alpha: 0.1),
                        Colors.white.withValues(alpha: 0.05),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isCurrent
                    ? Color(0xFFFFC299).withValues(alpha: 0.5)
                    : Colors.white.withValues(alpha: 0.15),
                width: 1.5,
              ),
              boxShadow: isCurrent
                  ? [
                      BoxShadow(
                        color: Color(0xFFFFC299).withValues(alpha: 0.3),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ]
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 15,
                        offset: const Offset(0, 5),
                      ),
                    ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.4),
                          blurRadius: 15,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.network(
                            track.imageUrl,
                            fit: BoxFit.cover,
                          ),
                          if (isCurrent)
                            Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Color(0xFFFFC299).withValues(alpha: 0.6),
                                  ],
                                ),
                              ),
                            ),
                          Positioned(
                            bottom: 8,
                            right: 8,
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFFFFC299), Color(0xFFFFE0CC)],
                                ),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.3),
                                    blurRadius: 10,
                                  ),
                                ],
                              ),
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                icon: Icon(
                                  isCurrent && _player.playing
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                onPressed: () => _togglePlay(track, trackIndex, source: _tracks),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.name,
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        track.artist,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                          color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSearchPage() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(
            'Tìm kiếm',
            'Nghệ sĩ, bài hát, lời bài hát',
            () => _search(_currentTerm),
          ),
          const SizedBox(height: 16),
          if (_tracks.isEmpty && _searchHistory.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Lịch sử tìm kiếm',
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFFFF6B35),
                  ),
                ),
                TextButton(
                  onPressed: _clearSearchHistory,
                  child: Text(
                    'Xóa',
                    style: GoogleFonts.poppins(
                      color: const Color(0xFFFFC299),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _searchHistory.map((term) {
                return GestureDetector(
                  onTap: () {
                    _searchController.text = term;
                    _activeTag = 'Tìm kiếm';
                    _currentTerm = term;
                    _search(term);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Color(0xFFFFC299).withValues(alpha: 0.2),
                          Color(0xFFFFE0CC).withValues(alpha: 0.15),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Color(0xFFFFC299).withValues(alpha: 0.4),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.history,
                          size: 16,
                          color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          term,
                          style: GoogleFonts.poppins(
                            color: const Color(0xFFFF6B35),
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),
          ],
          _buildListContent(),
        ],
      ),
    );
  }

  Widget _buildLibraryPage() {
    if (_favorites.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.library_music, color: Color(0xFFFF6B35), size: 64),
            const SizedBox(height: 12),
            const Text(
              'Thư viện trống',
              style: TextStyle(
                color: Color(0xFFFF6B35),
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Nhấn icon trái nút play để lưu bài hát.',
              style: TextStyle(color: Color(0xFFFF6B35).withValues(alpha: 0.7)),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
      itemCount: _favorites.length,
      separatorBuilder: (context, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final track = _favorites[index];
        final isCurrent = _current?.id == track.id && _player.playing;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _togglePlay(track, index, source: _favorites),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Color(0xFFFFC299).withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isCurrent ? Color(0xFFFF6B35).withValues(alpha: 0.7) : Color(0xFFFFC299).withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    track.imageUrl,
                    width: 60,
                    height: 60,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        track.artist,
                        style: TextStyle(
                          color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                IconButton(
                  onPressed: () => _toggleFavorite(track),
                  icon: const Icon(Icons.delete_outline),
                  color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                ),
                _buildPlayButton(track, index: index, source: _favorites),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.95),
            Colors.white.withValues(alpha: 0.8),
            Colors.transparent,
          ],
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFC299), Color(0xFFFFE0CC)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0xFFFFC299).withValues(alpha: 0.4),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(Icons.music_note_rounded, color: Color(0xFFFF6B35), size: 24),
              ),
              const SizedBox(width: 12),
              Text(
                'offline_music_app',
                style: GoogleFonts.poppins(
                  color: const Color(0xFFFF6B35),
                  fontWeight: FontWeight.w700,
                  fontSize: 24,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGradient() {
    return IgnorePointer(
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white,
              const Color(0xFFFFE0CC),
              Colors.white,
            ],
            stops: [0.0, 0.5, 1.0],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    String title,
    String subtitle,
    Future<void> Function() onRefresh,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: GoogleFonts.poppins(
                fontSize: 32,
                fontWeight: FontWeight.w800,
                color: const Color(0xFFFF6B35),
                letterSpacing: -1,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: GoogleFonts.poppins(
                color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                fontSize: 15,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Color(0xFFFFC299).withValues(alpha: 0.3),
                Color(0xFFFFE0CC).withValues(alpha: 0.2),
              ],
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Color(0xFFFFC299).withValues(alpha: 0.4),
              width: 1,
            ),
          ),
          child: IconButton(
            onPressed: _loading ? null : onRefresh,
            icon: _loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFFC299)),
                    ),
                  )
                : const Icon(Icons.refresh_rounded, size: 22),
            color: const Color(0xFFFF6B35),
            tooltip: 'Làm mới',
          ),
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: [
              Colors.white.withValues(alpha: 0.15),
              Colors.white.withValues(alpha: 0.08),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.2),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Color(0xFFFFC299).withValues(alpha: 0.2),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: TextField(
          controller: _searchController,
          onSubmitted: (value) {
            if (value.trim().isNotEmpty) {
              _activeTag = 'Tìm kiếm';
              _currentTerm = value.trim();
              _search(value.trim());
              setState(() {
                _tabIndex = 3;
              });
            }
          },
          onTap: () {
            if (_tabIndex != 3) {
              setState(() {
                _tabIndex = 3;
              });
            }
          },
          style: GoogleFonts.poppins(
            color: const Color(0xFFFF6B35),
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: 'Tìm kiếm bài hát, nghệ sĩ...',
            hintStyle: GoogleFonts.poppins(
              color: Color(0xFFFF6B35).withValues(alpha: 0.5),
              fontSize: 15,
              fontWeight: FontWeight.w400,
            ),
            prefixIcon: Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFFC299), Color(0xFFFFE0CC)],
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.search_rounded, color: Color(0xFFFF6B35), size: 20),
            ),
            filled: true,
            fillColor: Colors.transparent,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
          ),
        ),
      ),
    );
  }

  Widget _buildChips(List<String> tags) {
    return SizedBox(
      height: 60,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: tags.length,
        separatorBuilder: (context, index) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final tag = tags[index];
          final selected = tag == _activeTag;
          return GestureDetector(
            onTap: () => _loadByTag(tag),
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  gradient: selected
                      ? const LinearGradient(
                          colors: [Color(0xFFFFC299), Color(0xFFFFE0CC)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : LinearGradient(
                          colors: [
                            Colors.white.withValues(alpha: 0.12),
                            Colors.white.withValues(alpha: 0.08),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: selected
                        ? Color(0xFFFFC299).withValues(alpha: 0.6)
                        : Colors.white.withValues(alpha: 0.2),
                    width: 1.5,
                  ),
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: Color(0xFFFFC299).withValues(alpha: 0.4),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : [
                          BoxShadow(
                            color: Color(0xFFFFC299).withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                ),
                child: Text(
                  tag,
                  style: GoogleFonts.poppins(
                    color: selected ? Colors.white : const Color(0xFFFF6B35),
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCollectionSection() {
    if (_favorites.isEmpty) return const SizedBox.shrink();
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Bộ sưu tập',
              style: GoogleFonts.poppins(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: const Color(0xFFFF6B35),
              ),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  _tabIndex = 2; // Chuyển sang tab Thư viện
                });
              },
              child: Text(
                'Xem tất cả',
                style: GoogleFonts.poppins(
                  color: const Color(0xFFFFC299),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 180,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _favorites.length > 5 ? 5 : _favorites.length,
            separatorBuilder: (context, index) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final track = _favorites[index];
              final isCurrent = _current?.id == track.id && _player.playing;
              return GestureDetector(
                onTap: () => _togglePlay(track, index, source: _favorites),
                child: Container(
                  width: 140,
                  decoration: BoxDecoration(
                    gradient: isCurrent
                        ? LinearGradient(
                            colors: [
                              Color(0xFFFFC299).withValues(alpha: 0.3),
                              Color(0xFFFFE0CC).withValues(alpha: 0.2),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : LinearGradient(
                            colors: [
                              Colors.white.withValues(alpha: 0.1),
                              Colors.white.withValues(alpha: 0.05),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isCurrent
                          ? Color(0xFFFFC299).withValues(alpha: 0.5)
                          : Colors.white.withValues(alpha: 0.15),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isCurrent
                            ? Color(0xFFFFC299).withValues(alpha: 0.3)
                            : Color(0xFFFFC299).withValues(alpha: 0.3),
                        blurRadius: 15,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: Color(0xFFFFC299).withValues(alpha: 0.3),
                                blurRadius: 15,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.network(
                                  track.imageUrl,
                                  fit: BoxFit.cover,
                                ),
                                if (isCurrent)
                                  Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Colors.transparent,
                                          Color(0xFFFFC299).withValues(alpha: 0.6),
                                        ],
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  bottom: 6,
                                  right: 6,
                                  child: Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [Color(0xFFFFC299), Color(0xFFFFE0CC)],
                                      ),
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Color(0xFFFFC299).withValues(alpha: 0.3),
                                          blurRadius: 8,
                                        ),
                                      ],
                                    ),
                                    child: IconButton(
                                      padding: EdgeInsets.zero,
                                      icon: Icon(
                                        isCurrent && _player.playing
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                      onPressed: () => _togglePlay(track, index, source: _favorites),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track.name,
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              track.artist,
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                fontWeight: FontWeight.w400,
                                color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHeroCard() {
    // Ưu tiên hiển thị bài hát từ favorites, sau đó là current, cuối cùng là tracks
    final track = _current ?? 
                  (_favorites.isNotEmpty ? _favorites.first : null) ??
                  (_tracks.isNotEmpty ? _tracks.first : null);
    return Container(
      height: 260,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.12),
            Colors.white.withValues(alpha: 0.06),
            Color(0xFFFFC299).withValues(alpha: 0.1),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.15),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0xFFFFC299).withValues(alpha: 0.3),
            blurRadius: 30,
            offset: const Offset(0, 15),
            spreadRadius: -5,
          ),
          BoxShadow(
            color: Color(0xFFFFC299).withValues(alpha: 0.3),
            blurRadius: 25,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: track == null
          ? const Center(
              child: Text('Đang tải...', style: TextStyle(color: const Color(0xFFFF6B35))),
            )
          : Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.network(
                    track.imageUrl,
                    width: 140,
                    height: 140,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _togglePlay(track, 0, source: _tracks),
                        child: Text(
                          track.name,
                          style: GoogleFonts.poppins(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFFFF6B35),
                            height: 1.3,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _togglePlay(track, 0, source: _tracks),
                        child: Text(
                          track.artist,
                          style: GoogleFonts.poppins(
                            color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        track.album,
                        style: GoogleFonts.poppins(
                          color: Color(0xFFFF6B35).withValues(alpha: 0.6),
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                          IconButton(
                            onPressed: () => _toggleFavorite(track),
                            icon: Icon(
                              _favoriteIds.contains(track.id)
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                              color: const Color(0xFFFF6B35),
                            ),
                          ),
                          _buildPlayButton(
                            track,
                            large: true,
                            index: 0,
                            source: _tracks,
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              'Preview 30s',
                              style: TextStyle(
                                color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
    ).animate().fadeIn(duration: 400.ms, curve: Curves.easeOut);
  }

  Widget _buildListContent() {
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          _error!,
          style: const TextStyle(color: const Color(0xFFFF6B35)),
        ),
      );
    }

    if (_loading && _tracks.isEmpty) {
      return const SizedBox(
        height: 200,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Column(
      children: _tracks.asMap().entries.map((entry) {
        final index = entry.key;
        final track = entry.value;
        final isCurrent = _current?.id == track.id && _player.playing;
        return Padding(
          padding: EdgeInsets.only(bottom: index < _tracks.length - 1 ? 12 : 160),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _togglePlay(track, index, source: _tracks),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: isCurrent
                    ? LinearGradient(
                        colors: [
                          Color(0xFFFFC299).withValues(alpha: 0.2),
                          Color(0xFFFFE0CC).withValues(alpha: 0.15),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
                color: isCurrent ? null : Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isCurrent
                      ? Color(0xFFFFC299).withValues(alpha: 0.4)
                      : Colors.white.withValues(alpha: 0.1),
                  width: 1.5,
                ),
                boxShadow: isCurrent
                    ? [
                        BoxShadow(
                          color: Color(0xFFFFC299).withValues(alpha: 0.2),
                          blurRadius: 15,
                          offset: const Offset(0, 5),
                        ),
                      ]
                    : [],
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      track.imageUrl,
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.name,
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                            color: const Color(0xFFFF6B35),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${track.artist} • ${track.album}',
                          style: GoogleFonts.poppins(
                            color: Color(0xFFFF6B35).withValues(alpha: 0.6),
                            fontSize: 14,
                            fontWeight: FontWeight.w400,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton(
                    onPressed: () => _toggleFavorite(track),
                    icon: Icon(
                      _favoriteIds.contains(track.id)
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: _favoriteIds.contains(track.id)
                          ? const Color(0xFFFF6B35)
                          : Color(0xFFFF6B35).withValues(alpha: 0.7),
                    ),
                    color: Colors.transparent,
                  ),
                  _buildPlayButton(track, index: index, source: _tracks),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }


  Widget _buildPlayButton(
    Track track, {
    bool large = false,
    required List<Track> source,
    required int index,
  }) {
    final isCurrent = _current?.id == track.id;
    final isPlaying = isCurrent && _player.playing;

    return Container(
      decoration: BoxDecoration(
        gradient: large
            ? LinearGradient(
                colors: [
                  Colors.white,
                  Colors.white.withValues(alpha: 0.95),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
                : isCurrent && isPlaying
                ? LinearGradient(
                    colors: [
                      Color(0xFFFFC299).withValues(alpha: 0.2),
                      Color(0xFFFFE0CC).withValues(alpha: 0.15),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : LinearGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0.2),
                      Colors.white.withValues(alpha: 0.1),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
        borderRadius: BorderRadius.circular(large ? 16 : 12),
          border: Border.all(
            color: Colors.transparent,
            width: 0,
          ),
          boxShadow: large
              ? [
                  BoxShadow(
                    color: Color(0xFFFFC299).withValues(alpha: 0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ]
              : [],
      ),
      child: IconButton(
        style: IconButton.styleFrom(
          padding: EdgeInsets.all(large ? 20 : 14),
        ),
        onPressed:
            _buffering ? null : () => _togglePlay(track, index, source: source),
        icon: _buffering && isCurrent
            ? SizedBox(
                width: large ? 24 : 18,
                height: large ? 24 : 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    large ? const Color(0xFFFF6B35) : const Color(0xFFFFC299),
                  ),
                ),
              )
            : Icon(
                isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: large ? Colors.white : const Color(0xFFFF6B35),
                size: large ? 32 : 24,
              ),
      ),
    );
  }

  Widget _buildMiniPlayer() {
    final track = _current;
    if (track == null) {
      return const SizedBox.shrink();
    }
    final isPlaying = _player.playing;
    return GestureDetector(
      onTap: _showNowPlaying,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.white.withValues(alpha: 0.12),
              Colors.white.withValues(alpha: 0.06),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isPlaying
                ? Color(0xFFFFC299).withValues(alpha: 0.4)
                : Colors.white.withValues(alpha: 0.15),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: isPlaying
                  ? Color(0xFFFFC299).withValues(alpha: 0.2)
                  : Color(0xFFFFC299).withValues(alpha: 0.3),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                track.imageUrl,
                width: 56,
                height: 56,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.name,
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    track.artist,
                    style: GoogleFonts.poppins(
                      color: Color(0xFFFF6B35).withValues(alpha: 0.7),
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: () => _toggleFavorite(track),
              icon: Icon(
                _favoriteIds.contains(track.id)
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                    color: _favoriteIds.contains(track.id)
                    ? const Color(0xFFFF6B35)
                    : Color(0xFFFF6B35).withValues(alpha: 0.7),
                size: 24,
              ),
            ),
            Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFFC299), Color(0xFFFFE0CC)],
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color(0xFFFFC299).withValues(alpha: 0.4),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: IconButton(
                onPressed: () =>
                    _togglePlay(track, _currentIndex ?? 0, source: _currentList),
                icon: Icon(
                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: const Color(0xFFFF6B35),
                  size: 24,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomNav() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.95),
            Colors.white,
          ],
        ),
        border: Border(
          top: BorderSide(
            color: Colors.white.withValues(alpha: 0.15),
            width: 1,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0xFFFFC299).withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _navItem(Icons.home_rounded, 'Trang chủ', 0),
            _navItem(Icons.explore_rounded, 'Khám phá', 1),
            _navItem(Icons.library_music_rounded, 'Thư viện', 2),
            _navItem(Icons.search_rounded, 'Tìm kiếm', 3),
          ],
        ),
      ),
    );
  }

  Widget _navItem(IconData icon, String label, int index) {
    final selected = _tabIndex == index;
    return GestureDetector(
      onTap: () {
        setState(() {
          _tabIndex = index;
        });
        if (index == 0) _loadHome();
        if (index == 1) _loadExplore();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
            color: selected
                ? Color(0xFFFFC299).withValues(alpha: 0.2)
                : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: selected ? const Color(0xFFFF6B35) : Color(0xFFFF6B35).withValues(alpha: 0.7),
              size: 26,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: GoogleFonts.poppins(
                color: selected ? const Color(0xFFFF6B35) : Color(0xFFFF6B35).withValues(alpha: 0.7),
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
