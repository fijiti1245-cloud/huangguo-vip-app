import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  runApp(const HuangguoVIPApp());
}

class HuangguoVIPApp extends StatelessWidget {
  const HuangguoVIPApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '黄果短剧 VIP版',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.amber, brightness: Brightness.dark,
        ),
        useMaterial3: true,
        brightness: Brightness.dark,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final List<Map<String, dynamic>> _dramas = [];
  bool _loading = true;
  String? _loadError;
  int _currentPage = 1;
  final int _totalPages = 144;
  String _filterStatus = 'all';
  String _filterSort = 'hot';
  bool _isVIP = true;

  final List<String> _apiBases = [
    'https://huangguoai.com',
    'https://ctb09.ir95e08v.cc',
  ];

  @override
  void initState() {
    super.initState();
    _loadVIPStatus();
    _loadDramas();
  }

  Future<void> _loadVIPStatus() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _isVIP = prefs.getBool('isVIP') ?? true;
    });
  }

  int? _asInt(dynamic value) =>
      value is num ? value.toInt() : int.tryParse(value.toString());

  double _asDouble(dynamic value) =>
      value is num ? value.toDouble() : double.tryParse(value.toString()) ?? 0;

  Future<void> _loadDramas() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _loadError = null;
    });

    final errors = <String>[];
    for (final apiBase in _apiBases) {
      final host = Uri.parse(apiBase).host;
      try {
        final params = <String, String>{
          'page': _currentPage.toString(),
          'sort': _filterSort,
          if (_filterStatus == 'completed') 'is_finished': '1',
          if (_filterStatus == 'unfinished') 'is_finished': '0',
        };
        final uri = Uri.parse('$apiBase/api/videos').replace(queryParameters: params);
        final response = await http.get(uri, headers: {
          'Accept': 'application/json',
          'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X) AppleWebKit/605.1.15',
        }).timeout(const Duration(seconds: 12));

        if (response.statusCode != 200) {
          errors.add('$host：HTTP ${response.statusCode}');
          continue;
        }
        final data = json.decode(utf8.decode(response.bodyBytes));
        if (data is! Map || data['data'] is! Map) {
          errors.add('$host：接口返回的数据结构不正确');
          continue;
        }
        if (_asInt(data['status']) != 1) {
          errors.add('$host：接口没有返回成功状态 (${data['status']})');
          continue;
        }
        final items = data['data']['items'];
        if (items is! List) {
          errors.add('$host：未返回剧集列表');
          continue;
        }
        final parsed = <Map<String, dynamic>>[];
        for (final item in items) {
          if (item is! Map) continue;
          final id = _asInt(item['id']);
          if (id == null) continue;
          final cover = item['cover']?.toString() ?? '';
          String coverUrl = '';
          try {
            if (cover.isNotEmpty) coverUrl = uri.resolve(cover).toString();
          } catch (_) {}
          parsed.add({
            'id': id,
            'title': item['title']?.toString() ?? '',
            'cover': coverUrl,
            'score': _asDouble(item['score']),
            'episodes': _asInt(item['episode_count']) ?? 1,
            'isFinished': item['is_finished'] == true || _asInt(item['is_finished']) == 1,
            'tags': item['tags'] is List ? item['tags'] : [],
            'desc': item['description']?.toString() ?? '',
          });
        }
        if (parsed.isEmpty) {
          errors.add('$host：接口返回的剧集列表为空或格式不兼容');
          continue;
        }
        if (!mounted) return;
        setState(() {
          if (_currentPage == 1) _dramas.clear();
          for (final drama in parsed) {
            if (!_dramas.any((existing) => existing['id'] == drama['id'])) {
              _dramas.add(drama);
            }
          }
          _loading = false;
          _loadError = null;
        });
        return;
      } on TimeoutException {
        errors.add('$host：连接超时');
      } on FormatException {
        errors.add('$host：响应不是有效 JSON');
      } catch (e) {
        errors.add('$host：网络或数据错误（${e.runtimeType}）');
      }
    }

    if (!mounted) return;
    setState(() {
      _loading = false;
      _loadError = errors.join('\n');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text('黄果短剧'),
            if (_isVIP)
              Container(
                margin: const EdgeInsets.only(left: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.amber,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'VIP',
                  style: TextStyle(
                    color: Colors.black,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _loading ? null : () { _currentPage = 1; _loadDramas(); },
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: _showFilterDialog,
          ),
          IconButton(
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const HistoryPage()),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off, size: 48),
                        const SizedBox(height: 16),
                        const Text('无法加载短剧', style: TextStyle(fontSize: 18)),
                        const SizedBox(height: 12),
                        SelectableText(_loadError!, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        ElevatedButton(onPressed: _loadDramas, child: const Text('重试')),
                      ],
                    ),
                  ),
                )
              : GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                childAspectRatio: 3 / 4,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              padding: const EdgeInsets.all(8),
              itemCount: _dramas.length + (_currentPage < _totalPages ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == _dramas.length) {
                  return Center(
                    child: ElevatedButton(
                      onPressed: () {
                        setState(() {
                          _currentPage++;
                        });
                        _loadDramas();
                      },
                      child: const Text('加载更多'),
                    ),
                  );
                }
                final drama = _dramas[index];
                return DramaCard(
                  drama: drama,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => DetailPage(dramaId: drama['id']),
                    ),
                  ),
                );
              },
            ),
    );
  }

  void _showFilterDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('筛选条件'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('状态'),
            Row(
              children: [
                FilterChip(
                  label: const Text('全部'),
                  selected: _filterStatus == 'all',
                  onSelected: (selected) {
                    setState(() => _filterStatus = 'all');
                  },
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('已完结'),
                  selected: _filterStatus == 'completed',
                  onSelected: (selected) {
                    setState(() => _filterStatus = 'completed');
                  },
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('连载中'),
                  selected: _filterStatus == 'unfinished',
                  onSelected: (selected) {
                    setState(() => _filterStatus = 'unfinished');
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('排序'),
            Row(
              children: [
                FilterChip(
                  label: const Text('热门'),
                  selected: _filterSort == 'hot',
                  onSelected: (selected) {
                    setState(() => _filterSort = 'hot');
                  },
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('最新'),
                  selected: _filterSort == 'new',
                  onSelected: (selected) {
                    setState(() => _filterSort = 'new');
                  },
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() => _currentPage = 1);
              _loadDramas();
              Navigator.pop(context);
            },
            child: const Text('应用'),
          ),
        ],
      ),
    );
  }
}

class DramaCard extends StatelessWidget {
  final Map<String, dynamic> drama;
  final VoidCallback onTap;

  const DramaCard({super.key, required this.drama, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Image.network(
                drama['cover'],
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    color: Colors.grey[800],
                    child: const Center(child: Text('封面暂不可用', style: TextStyle(fontSize: 11, color: Colors.grey))),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    drama['title'],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.amber,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          drama['score'].toStringAsFixed(1),
                          style: const TextStyle(fontSize: 10, color: Colors.black),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        drama['isFinished'] ? '全${drama['episodes']}集' : '更新至${drama['episodes']}集',
                        style: const TextStyle(fontSize: 10, color: Colors.grey),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DetailPage extends StatefulWidget {
  final int dramaId;

  const DetailPage({super.key, required this.dramaId});

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  Map<String, dynamic>? _drama;
  List<int> _episodes = [];
  bool _loading = true;

  Uri get _webUrl => Uri.https('huangguoai.com', '/video/${widget.dramaId}/');

  void _openWebPlayer() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => WebPlayerPage(
      url: _webUrl,
      title: _drama?['title']?.toString() ?? '网页播放器',
    )));
  }

  int _intValue(dynamic value, [int fallback = 0]) =>
      value is num ? value.toInt() : int.tryParse(value.toString()) ?? fallback;

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() => _loading = true);

    try {
      final response = await http.get(
        _webUrl,
        headers: {
          'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X) AppleWebKit/605.1.15',
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final html = utf8.decode(response.bodyBytes);
        final match = RegExp(r'<script[^>]*id="videoInitialData"[^>]*>(.*?)</script>', dotAll: true)
            .firstMatch(html);
        if (match != null) {
          final jsonStr = match.group(1)!;
          final data = json.decode(jsonStr);
          final tracking = data['tracking'] as Map<String, dynamic>?;
          final totalEp = _intValue(tracking?['total_episode'], _intValue(data['episode_count'], 1));
          final rawSources = data['epPlaySrcs'];
          final epPlaySrcs = <String, dynamic>{};
          if (rawSources is Map) {
            for (final entry in rawSources.entries) {
              final key = entry.key.toString();
              final value = entry.value;
              if (int.tryParse(key) != null && value is String && value.isNotEmpty) {
                final url = Uri.tryParse(value);
                if (url != null && url.scheme == 'https' && url.host.isNotEmpty) {
                  epPlaySrcs[key] = value;
                }
              }
            }
          }
          final availableEps = epPlaySrcs.length;
          final isFinished = data['is_finished'] == true || _intValue(data['is_finished']) == 1 || (totalEp > 0 && availableEps >= totalEp);

          if (!mounted) return;
          setState(() {
            _drama = {
              'id': widget.dramaId,
              'title': data['title'] ?? '',
              'cover': data['posterSrc'] ?? '',
              'desc': data['description'] ?? '',
              'tags': data['tags'] is List ? data['tags'] : [],
              'totalEpisodes': totalEp,
              'availableEpisodes': availableEps,
              'isFinished': isFinished,
              'epPlaySrcs': epPlaySrcs,
              'score': data['score'] ?? 0,
            };
            _episodes = epPlaySrcs.keys
                .map((e) => int.parse(e))
                .toList()
              ..sort();
            _loading = false;
          });
        }
      }
    } catch (e) {
      print('Detail error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_drama?['title'] ?? '短剧详情'),
        actions: [IconButton(tooltip: '网页播放器', onPressed: _openWebPlayer, icon: const Icon(Icons.play_circle_outline))],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _drama == null
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [const Text('详情加载失败'), ElevatedButton(onPressed: _loadDetail, child: const Text('重试')), FilledButton(onPressed: _openWebPlayer, child: const Text('打开网页播放器'))]))
              : SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if ((_drama!['cover'] as String).isNotEmpty)
                        Image.network(_drama!['cover'], height: 220, width: double.infinity, fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const SizedBox(height: 72, child: Center(child: Text('封面暂不可用')))),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _drama!['title'],
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Text(
                                  _drama!['isFinished'] ? '已完结' : '连载中',
                                  style: const TextStyle(color: Colors.amber),
                                ),
                                const SizedBox(width: 16),
                                Text(
                                  _drama!['isFinished']
                                      ? '全${_drama!['totalEpisodes']}集'
                                      : '更新至${_drama!['availableEpisodes']}集',
                                ),
                                const SizedBox(width: 16),
                                Text('${_drama!['score']}分'),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: (_drama!['tags'] as List<dynamic>)
                                  .map((tag) => Chip(
                                        label: Text(tag.toString()),
                                        backgroundColor: Colors.amber.withOpacity(0.2),
                                      ))
                                  .toList(),
                            ),
                            const SizedBox(height: 16),
                            Text(_drama!['desc']),
                            const SizedBox(height: 24),
                            const Text(
                              '剧集列表',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(width: double.infinity, child: FilledButton.icon(
                              onPressed: _openWebPlayer,
                              icon: const Icon(Icons.play_circle_outline),
                              label: const Text('打开网页选集与播放'),
                            )),
                            if (_episodes.isEmpty)
                              const Padding(padding: EdgeInsets.only(top: 8), child: Text('请在网页播放器中选择剧集。')),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _episodes
                                  .map((ep) => ElevatedButton(
                                        onPressed: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) => PlayerPage(
                                              dramaId: widget.dramaId,
                                              episode: ep,
                                              epPlaySrcs: _drama!['epPlaySrcs'],
                                              dramaTitle: _drama!['title'],
                                            ),
                                          ),
                                        ),
                                        child: Text('第$ep集'),
                                      ))
                                  .toList(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}

class WebPlayerPage extends StatefulWidget {
  final Uri url;
  final String title;

  const WebPlayerPage({super.key, required this.url, required this.title});

  @override
  State<WebPlayerPage> createState() => _WebPlayerPageState();
}

class _WebPlayerPageState extends State<WebPlayerPage> {
  late final WebViewController _controller;
  int _progress = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (request) {
          final target = Uri.tryParse(request.url);
          return target != null && target.scheme == 'https'
              ? NavigationDecision.navigate
              : NavigationDecision.prevent;
        },
        onPageStarted: (_) {
          if (mounted) setState(() { _error = null; _progress = 0; });
        },
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
        onPageFinished: (_) {
          if (mounted) setState(() => _progress = 100);
        },
        onWebResourceError: (error) {
          if (mounted && error.isForMainFrame == true) {
            setState(() {
              _error = '网页加载失败（${error.errorCode}）';
              _progress = 100;
            });
          }
        },
      ))
      ..loadRequest(widget.url);
  }

  Future<void> _openInBrowser() async {
    try {
      final opened = await launchUrl(widget.url, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('无法打开外部浏览器')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('无法打开外部浏览器')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.title, overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(tooltip: '刷新', icon: const Icon(Icons.refresh), onPressed: () => _controller.reload()),
        IconButton(tooltip: '在浏览器中打开', icon: const Icon(Icons.open_in_browser), onPressed: _openInBrowser),
      ],
    ),
    body: Column(children: [
      if (_progress < 100) LinearProgressIndicator(value: _progress / 100),
      Expanded(
        child: _error == null
          ? WebViewWidget(controller: _controller)
          : Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(_error!),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: () => _controller.loadRequest(widget.url), child: const Text('重试')),
              TextButton(onPressed: _openInBrowser, child: const Text('在浏览器中打开')),
            ])),
      ),
    ]),
  );
}

class PlayerPage extends StatefulWidget {
  final int dramaId;
  final int episode;
  final Map<String, dynamic> epPlaySrcs;
  final String dramaTitle;

  const PlayerPage({
    super.key,
    required this.dramaId,
    required this.episode,
    required this.epPlaySrcs,
    required this.dramaTitle,
  });

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  VideoPlayerController? _controller;
  bool _loading = true;
  String? _playerError;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _initPlayer();
    _startProgressTimer();
  }

  Future<void> _initPlayer() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _playerError = null;
    });
    try {
      final videoUrl = widget.epPlaySrcs[widget.episode.toString()];
      if (videoUrl is! String || videoUrl.isEmpty) {
        throw const FormatException('未找到播放地址');
      }

      await _controller?.dispose();
      if (!mounted) return;
      final controller = VideoPlayerController.networkUrl(Uri.parse(videoUrl));
      _controller = controller;
      await controller.initialize().timeout(const Duration(seconds: 25));
      if (!mounted) return;
      await controller.play();
      final prefs = await SharedPreferences.getInstance();
      final savedTime = prefs.getDouble('progress_${widget.dramaId}_${widget.episode}');
      if (!mounted) return;
      if (savedTime != null && savedTime > 0) {
        await controller.seekTo(Duration(seconds: savedTime.toInt()));
      }
      if (!mounted) return;
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _playerError = '视频加载失败（${e.runtimeType}）';
        _loading = false;
      });
    }
  }

  void _startProgressTimer() {
    _timer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (_controller != null && _controller!.value.isInitialized) {
        _saveProgress();
      }
    });
  }

  Future<void> _saveProgress() async {
    if (_controller != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(
        'progress_${widget.dramaId}_${widget.episode}',
        _controller!.value.position.inSeconds.toDouble(),
      );
      await prefs.setInt('last_drama_id', widget.dramaId);
      await prefs.setInt('last_episode', widget.episode);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.dramaTitle} - 第${widget.episode}集'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _playerError != null || _controller == null
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_playerError ?? '视频不可用'), ElevatedButton(onPressed: _initPlayer, child: const Text('重试'))]))
              : Column(
              children: [
                AspectRatio(
                  aspectRatio: _controller!.value.aspectRatio,
                  child: VideoPlayer(_controller!),
                ),
                VideoProgressIndicator(_controller!, allowScrubbing: true),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.replay_10),
                      onPressed: () => _controller!.seekTo(
                        _controller!.value.position - const Duration(seconds: 10),
                      ),
                    ),
                    IconButton(
                      icon: Icon(_controller!.value.isPlaying ? Icons.pause : Icons.play_arrow),
                      onPressed: () {
                        setState(() {
                          _controller!.value.isPlaying
                              ? _controller!.pause()
                              : _controller!.play();
                        });
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.forward_10),
                      onPressed: () => _controller!.seekTo(
                        _controller!.value.position + const Duration(seconds: 10),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  List<Map<String, dynamic>> _history = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final lastDramaId = prefs.getInt('last_drama_id');
    final lastEpisode = prefs.getInt('last_episode');

    if (lastDramaId != null && lastEpisode != null) {
      setState(() {
        _history = [
          {
            'dramaId': lastDramaId,
            'episode': lastEpisode,
          }
        ];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('观看历史'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete),
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.remove('last_drama_id');
              await prefs.remove('last_episode');
              setState(() => _history.clear());
            },
          ),
        ],
      ),
      body: _history.isEmpty
          ? const Center(child: Text('暂无观看历史'))
          : ListView.builder(
              itemCount: _history.length,
              itemBuilder: (context, index) {
                final item = _history[index];
                return ListTile(
                  title: Text('短剧 ID: ${item['dramaId']}'),
                  subtitle: Text('第${item['episode']}集'),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => DetailPage(dramaId: item['dramaId']),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
