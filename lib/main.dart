import 'dart:io';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';

const appName = 'Spark Music';
const lime = Color(0xFFC3F53C), ink = Color(0xFF0E0E0E);
final player = AudioPlayer();
final favs = ValueNotifier<Set<String>>({});

Future<File> favFile() async =>
    File('${(await getApplicationDocumentsDirectory()).path}/favs.txt');

Future<void> toggleFav(String id) async {
  final s = {...favs.value};
  if (!s.remove(id)) s.add(id);
  favs.value = s;
  await (await favFile()).writeAsString(s.join('\n'));
}

String title(AssetEntity a) => (a.title ?? 'أغنية').replaceAll(RegExp(r'\.[^.]+$'), '');

Future<void> play(List<AssetEntity> list, int i) async {
  await player.setAudioSource(
      ConcatenatingAudioSource(children: [
        for (final a in list)
          AudioSource.uri(Uri.parse('content://media/external/audio/media/${a.id}'),
              tag: MediaItem(id: a.id, title: title(a), artist: appName))
      ]),
      initialIndex: i);
  await player.setLoopMode(LoopMode.all);
  player.play();
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
      androidNotificationChannelId: 'com.sadeem.audio',
      androidNotificationChannelName: appName,
      androidNotificationOngoing: true);
  final f = await favFile();
  if (await f.exists()) favs.value = (await f.readAsLines()).toSet();
  runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      title: appName,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: ink,
          colorScheme: const ColorScheme.dark(primary: lime, onPrimary: ink)),
      builder: (_, c) => Directionality(textDirection: TextDirection.rtl, child: c!),
      home: const Home()));
}

Widget cover(double s) => Container(
    width: s,
    height: s,
    decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(s * .23),
        border: Border.all(color: Colors.white38),
        gradient: const LinearGradient(colors: [lime, Color(0xFF1F2A0B)])),
    child: Icon(Icons.music_note_rounded, size: s / 2, color: ink));

Widget glass(Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
        color: Colors.white.withOpacity(.09),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: Colors.white.withOpacity(.18))),
        child: child));

Widget songList(List<AssetEntity> l) => l.isEmpty
    ? const Center(child: Text('لا توجد أغانٍ هنا'))
    : ValueListenableBuilder<Set<String>>(
        valueListenable: favs,
        builder: (_, f, __) => ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: l.length,
            itemBuilder: (_, i) => glass(ListTile(
                leading: cover(46),
                title: Text(title(l[i]), maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: IconButton(
                    onPressed: () => toggleFav(l[i].id),
                    icon: Icon(f.contains(l[i].id) ? Icons.favorite : Icons.favorite_border)),
                onTap: () => play(l, i)))));

Widget playButton(double size) => StreamBuilder<bool>(
    stream: player.playingStream,
    builder: (_, s) {
      final on = s.data ?? false;
      return IconButton.filled(
          iconSize: size,
          onPressed: () => on ? player.pause() : player.play(),
          icon: Icon(on ? Icons.pause_rounded : Icons.play_arrow_rounded));
    });

Widget withSong(Widget Function(BuildContext, MediaItem) build) =>
    StreamBuilder<SequenceState?>(
        stream: player.sequenceStateStream,
        builder: (c, s) {
          final tag = s.data?.currentSource?.tag;
          return tag is MediaItem ? build(c, tag) : const SizedBox.shrink();
        });

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<AssetEntity> songs = [];
  int tab = 0;
  String query = '';
  bool loading = true, denied = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final p = await PhotoManager.requestPermissionExtend(
        requestOption: const PermissionRequestOption(
            androidPermission:
                AndroidPermission(type: RequestType.audio, mediaLocation: false)));
    var found = <AssetEntity>[];
    if (p.hasAccess) {
      final paths = await PhotoManager.getAssetPathList(type: RequestType.audio, onlyAll: true);
      if (paths.isNotEmpty) {
        final count = await paths.first.assetCountAsync;
        final all = await paths.first.getAssetListRange(start: 0, end: count);
        found = all.where((a) => a.duration >= 30).toList()
          ..sort((a, b) => b.createDateTime.compareTo(a.createDateTime));
      }
    }
    if (!mounted) return;
    setState(() {
      songs = found;
      denied = !p.hasAccess;
      loading = false;
    });
  }

  Widget home() => Column(children: [
        Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              const Expanded(
                  child: Text('صوتك، عالمك',
                      style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold))),
              FilledButton.icon(
                  onPressed: songs.isEmpty
                      ? null
                      : () => play([...songs]..shuffle(), 0),
                  icon: const Icon(Icons.shuffle),
                  label: const Text('عشوائي'))
            ])),
        const Text('أضيفت مؤخرًا'),
        Expanded(child: songList(songs.take(20).toList())),
      ]);

  Widget all() => Column(children: [
        Padding(
            padding: const EdgeInsets.all(12),
            child: TextFormField(
                initialValue: query,
                onChanged: (v) => setState(() => query = v),
                decoration: const InputDecoration(
                    hintText: 'ابحث عن أغنية', prefixIcon: Icon(Icons.search)))),
        Expanded(
            child: songList(songs
                .where((a) => title(a).toLowerCase().contains(query.toLowerCase()))
                .toList())),
      ]);

  Widget folders() {
    final map = <String, List<AssetEntity>>{};
    for (final a in songs) {
      (map[a.relativePath ?? 'أخرى'] ??= []).add(a);
    }
    return ListView(padding: const EdgeInsets.all(12), children: [
      for (final e in map.entries)
        glass(ListTile(
            leading: const Icon(Icons.folder, color: lime),
            title: Text(e.key, textDirection: TextDirection.ltr),
            subtitle: Text('${e.value.length} أغنية'),
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => Scaffold(
