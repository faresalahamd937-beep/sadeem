 import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';

const lime = Color(0xFFC3F53C), ink = Color(0xFF0E0E0E);
final player = AudioPlayer();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.sadeem.audio',
    androidNotificationChannelName: 'تشغيل الموسيقى',
    androidNotificationOngoing: true,
  );
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'سديم',
    theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: ink,
        colorScheme: const ColorScheme.dark(primary: lime, onPrimary: ink)),
    builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
    home: const Home(),
  ));
}

Widget glass(Widget child) => ClipRRect(
    borderRadius: BorderRadius.circular(22),
    child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Material(
            color: Colors.white.withOpacity(.09),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: BorderSide(color: Colors.white.withOpacity(.18))),
            child: child)));

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<File> songs = [];
  String query = '';

  String name(File f) => f.uri.pathSegments.last.replaceAll(RegExp(r'\.[^.]+$'), '');

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<Directory> folder() async =>
      Directory('${(await getApplicationDocumentsDirectory()).path}/songs').create();

  Future<void> load() async {
    final files = (await folder()).listSync().whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    if (!mounted) return;
    setState(() => songs = files);
    if (files.isEmpty) return;
    await player.setAudioSource(ConcatenatingAudioSource(children: [
      for (final f in files)
        AudioSource.uri(f.uri, tag: MediaItem(id: f.path, title: name(f), artist: 'سديم'))
    ]));
    await player.setLoopMode(LoopMode.all);
  }

  Future<void> add() async {
    final picked = await openFiles(acceptedTypeGroups: [
      const XTypeGroup(label: 'audio', mimeTypes: ['audio/*'])
    ]);
    if (picked.isEmpty) return;
    final dir = await folder();
    for (final x in picked) {
      await x.saveTo('${dir.path}/${x.name}');
    }
    await load();
  }

  Widget playButton(double size) => StreamBuilder<bool>(
      stream: player.playingStream,
      builder: (_, s) {
        final on = s.data ?? false;
        return IconButton.filled(
            iconSize: size,
            tooltip: on ? 'إيقاف مؤقت' : 'تشغيل',
            onPressed: () => on ? player.pause() : player.play(),
            icon: Icon(on ? Icons.pause_rounded : Icons.play_arrow_rounded));
      });

  Widget cover(double size) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * .23),
          gradient: const LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [lime, Color(0xFF1F2A0B)])),
      child: Icon(Icons.music_note_rounded, size: size / 2, color: ink));

  void openPlayer() => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: ink,
      builder: (_) => StreamBuilder<int?>(
          stream: player.currentIndexStream,
          builder: (_, s) {
            final i = s.data ?? 0;
            return SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: Column(children: [
                  cover(260),
                  const SizedBox(height: 24),
                  Text(name(songs[i]), maxLines: 2, style: const TextStyle(fontSize: 22)),
                  StreamBuilder<Duration>(
                      stream: player.positionStream,
                      builder: (_, p) {
                        final total = player.duration?.inMilliseconds.toDouble() ?? 1;
                        final now = (p.data?.inMilliseconds.toDouble() ?? 0).clamp(0.0, total);
                        return Slider(
                            max: total,
                            value: now,
                            onChanged: (v) => player.seek(Duration(milliseconds: v.round())));
                      }),
                  Directionality(
                      textDirection: TextDirection.ltr,
                      child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                        IconButton(iconSize: 40, onPressed: player.seekToPrevious, icon: const Icon(Icons.skip_previous_rounded)),
                        playButton(48),
                        IconButton(iconSize: 40, onPressed: player.seekToNext, icon: const Icon(Icons.skip_next_rounded)),
                      ])),
                ]));
          }));

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (var i = 0; i < songs.length; i++)
        if (name(songs[i]).toLowerCase().contains(query.toLowerCase())) i
    ];
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
            gradient: RadialGradient(
                center: Alignment.topRight, radius: 1.1, colors: [Color(0xFF37470F), ink])),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Row(children: [
                const Expanded(child: Text('صوتك، عالمك', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold))),
                IconButton.filled(tooltip: 'إضافة أغانٍ', onPressed: add, icon: const Icon(Icons.add)),
              ]),
              const SizedBox(height: 12),
              TextField(
                  onChanged: (v) => setState(() => query = v),
                  decoration: const InputDecoration(hintText: 'ابحث عن أغنية', prefixIcon: Icon(Icons.search))),
              const SizedBox(height: 12),
              Expanded(
                child: songs.isEmpty
                    ? const Center(child: Text('اضغط + لإضافة أغانٍ من هاتفك'))
                    : ListView.builder(
                        itemCount: shown.length,
                        itemBuilder: (_, n) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: glass(ListTile(
                                leading: cover(46),
                                title: Text(name(songs[shown[n]]), maxLines: 1),
                                onTap: () async {
                                  await player.seek(Duration.zero, index: shown[n]);
                                  player.play();
                                })))),
              ),
              if (songs.isNotEmpty)
                StreamBuilder<int?>(
                    stream: player.currentIndexStream,
                    builder: (_, s) => glass(ListTile(
                        onTap: openPlayer,
                        leading: cover(44),
                        title: Text(name(songs[s.data ?? 0]), maxLines: 1),
                        trailing: playButton(26)))),
            ]),
          ),
        ),
      ),
    );
  }
}
