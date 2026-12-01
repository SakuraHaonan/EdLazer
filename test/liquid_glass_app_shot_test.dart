import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:edlazer_nextgen/data/audio_quality.dart';
import 'package:edlazer_nextgen/data/catalog.dart';
import 'package:edlazer_nextgen/data/models.dart';
import 'package:edlazer_nextgen/gateway/gateway.dart';
import 'package:edlazer_nextgen/legacy/legacy_player_bar.dart';
import 'package:edlazer_nextgen/legacy/legacy_shell.dart';
import 'package:edlazer_nextgen/legacy/legacy_theme.dart';
import 'package:edlazer_nextgen/state/app_state.dart';
import 'package:edlazer_nextgen/widgets/liquid_glass.dart';

const List<Track> _recent = <Track>[
  Track(
    id: '1',
    title: 'パベル',
    artist: 'いよわ',
    album: 'パベル',
    duration: Duration(minutes: 2, seconds: 26),
    coverSeed: 3,
  ),
  Track(
    id: '2',
    title: '秒針を噛む',
    artist: 'ずっと真夜中でいいのに。',
    album: '秒針を噛む',
    duration: Duration(minutes: 3, seconds: 40),
    coverSeed: 8,
  ),
  Track(
    id: '3',
    title: '夜に駆ける',
    artist: 'YOASOBI',
    album: 'THE BOOK',
    duration: Duration(minutes: 4, seconds: 19),
    coverSeed: 12,
  ),
  Track(
    id: '4',
    title: 'Pretender',
    artist: 'Official髭男dism',
    album: 'Traveler',
    duration: Duration(minutes: 4, seconds: 27),
    coverSeed: 21,
  ),
];

Playlist _playlist(int index) => Playlist(
  id: 'playlist-$index',
  name: '歌单 $index',
  trackIds: const <String>['1'],
  coverSeed: index + 4,
  trackCount: 18,
);

Album _album(int index) => Album(
  id: 'album-$index',
  title: '新发行 $index',
  artist: '艺术家 $index',
  year: '2026',
  coverSeed: index + 30,
  note: '新专辑',
);

class _Gateway extends NeteaseGateway {
  @override
  Future<Set<int>> likedSongIds(int uid) async => <int>{};
}

class _Catalog extends Catalog {
  _Catalog() : super(gateway: _Gateway());

  @override
  HomeFeed? get home => HomeFeed(
    recommended: <Playlist>[for (int i = 0; i < 6; i++) _playlist(i)],
    featuredTracks: _recent,
    quick: _recent,
    playlists: <Playlist>[for (int i = 0; i < 6; i++) _playlist(i)],
    albums: <Album>[for (int i = 0; i < 4; i++) _album(i)],
    editorialPlaylists: <Playlist>[for (int i = 6; i < 9; i++) _playlist(i)],
  );

  @override
  Future<HomeFeed?> loadHome({int? userId}) async => home;

  @override
  Future<String?> audioUrlFor(
    Track track, {
    AudioQuality quality = AudioQuality.exhigh,
  }) async => 'https://example.invalid/${track.id}.mp3';

  @override
  Future<GatewayLyrics?> lyricsFor(Track track) async => null;
}

List<MusicChart> _charts() => <MusicChart>[
  for (int i = 0; i < 3; i++)
    MusicChart(
      id: 'chart-$i',
      title: i == 0 ? '飙升榜' : '热歌榜 $i',
      source: 'EdLazer',
      issueLabel: '第 ${i + 12} 期',
      accent: 0xFF5B8CFF + i * 0x001010,
      entries: <ChartEntry>[
        for (final Track track in _recent)
          ChartEntry(
            rank: _recent.indexOf(track) + 1,
            title: track.title,
            artist: track.artist,
            track: track,
          ),
      ],
    ),
];

Widget _app(AppState state, {required Brightness brightness}) {
  final ThemeData theme = buildLegacyTheme(brightness: brightness);
  return MaterialApp(
    theme: theme,
    darkTheme: theme,
    themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
    builder: (BuildContext context, Widget? child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: RepaintBoundary(
        key: const ValueKey<String>('chrome-shot'),
        child: child!,
      ),
    ),
    home: LegacyShell(state: state),
  );
}

Future<void> _capture(WidgetTester tester, String name) async {
  await tester.pump();
  final RenderRepaintBoundary boundary = tester
      .renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey<String>('chrome-shot')),
      );
  final ui.Image image = (await tester.runAsync<ui.Image>(
    () => boundary.toImage(pixelRatio: 2),
  ))!;
  final ByteData? data = await tester.runAsync<ByteData?>(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  image.dispose();
  final File file = File('build/chrome-shots/$name.png');
  await tester.runAsync(() async {
    await file.parent.create(recursive: true);
    await file.writeAsBytes(data!.buffer.asUint8List(), flush: true);
  });
}

Future<void> _loadScreenshotFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final FontLoader miSans = FontLoader('MiSans');
  for (final String name in <String>[
    'MiSans-Light.ttf',
    'MiSans-Normal.ttf',
    'MiSans-Regular.ttf',
    'MiSans-Medium.ttf',
    'MiSans-Semibold.ttf',
    'MiSans-Bold.ttf',
  ]) {
    miSans.addFont(rootBundle.load('assets/fonts/$name'));
  }
  await miSans.load();
  final String? root = Platform.environment['FLUTTER_ROOT'];
  final File icons = File(
    '${root ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (!icons.existsSync()) {
    throw StateError('MaterialIcons font not found at ${icons.path}');
  }
  final Uint8List bytes = await icons.readAsBytes();
  final FontLoader material = FontLoader('MaterialIcons')
    ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
  await material.load();
}

Future<AppState> _state() async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'edlazer_recent_tracks_v1': jsonEncode(
      _recent.map((Track track) => track.toJson()).toList(),
    ),
  });
  final AppState state = AppState(catalog: _Catalog());
  await state.bootstrap();
  state.discoveryCharts = _charts();
  state.playQueue(_recent);
  return state;
}

void main() {
  setUpAll(() async {
    await _loadScreenshotFonts();
    await LiquidGlass.precache();
  });

  testWidgets('real home refracts through the split bars', (tester) async {
    for (final Brightness brightness in <Brightness>[
      Brightness.dark,
      Brightness.light,
    ]) {
      final String tone = brightness == Brightness.dark ? 'dark' : 'light';
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      final AppState state = await tester.runAsync(_state) ?? await _state();
      addTearDown(state.dispose);
      await tester.pumpWidget(_app(state, brightness: brightness));
      for (var frame = 0; frame < 40; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.text('最近播放'), findsOneWidget);
      expect(find.text('为你推荐的新发行'), findsOneWidget);
      expect(find.byType(LiquidGlassNavBar), findsOneWidget);
      expect(find.byKey(LiquidGlassNavBar.dragLensKey), findsNothing);
      expect(find.byType(LiquidGlassPanel), findsNWidgets(2));
      expect(
        find.byType(FakeGlass),
        findsNothing,
        reason: 'The home bars must refract. FakeGlass does not.',
      );
      final Rect music = tester.getRect(find.byType(LegacyPlayerBar));
      final Rect nav = tester.getRect(find.byType(LiquidGlassNavBar));
      expect(
        music.bottom,
        lessThanOrEqualTo(nav.top - LiquidGlassMetrics.barGap + 0.5),
      );
      await _capture(tester, 'app-home-phone-$tone');
      final Rect bar = tester.getRect(find.byType(LegacyPlayerBar));
      final TestGesture finger = await tester.startGesture(
        bar.centerLeft + const Offset(28, 0),
        kind: PointerDeviceKind.touch,
      );
      await finger.moveBy(const Offset(150, 0));
      await tester.pump();
      expect(find.byKey(LiquidGlassPanel.fingerBubbleKey), findsOneWidget);
      final Size musicLens = tester.getSize(
        find.byKey(LiquidGlassPanel.fingerBubbleKey),
      );
      expect(musicLens.height, LiquidGlassMetrics.selectedLoupeHeight);
      expect(
        musicLens.width,
        closeTo(LiquidGlassMetrics.selectedLoupeWidth(bar.width), 0.5),
      );
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await _capture(tester, 'follow-loupe-music-$tone');
      await finger.up();
      await tester.pump();
      final TestGesture navFinger = await tester.startGesture(
        nav.centerLeft + const Offset(20, 0),
        kind: PointerDeviceKind.touch,
      );
      await navFinger.moveBy(const Offset(140, 0));
      await tester.pump();
      expect(find.byKey(LiquidGlassNavBar.dragLensKey), findsOneWidget);
      expect(find.byKey(LiquidGlassPanel.fingerBubbleKey), findsNothing);
      final Size navLens = tester.getSize(
        find.byKey(LiquidGlassNavBar.dragLensKey),
      );
      expect(navLens.height, LiquidGlassMetrics.selectedLoupeHeight);
      expect(
        navLens.width,
        closeTo(LiquidGlassMetrics.selectedLoupeWidth(nav.width), 0.5),
      );
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await _capture(tester, 'follow-loupe-nav-$tone');
      await navFinger.up();
      await tester.pump();
      expect(find.byKey(LiquidGlassNavBar.dragLensKey), findsNothing);
      for (
        var step = 0;
        step < 8 && find.text('排行榜').evaluate().isEmpty;
        step++
      ) {
        await tester.dragFrom(const Offset(180, 420), const Offset(0, -420));
        await tester.pump();
      }
      expect(find.text('排行榜'), findsOneWidget);
      await _capture(tester, 'app-charts-phone-$tone');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }

    for (final Brightness brightness in <Brightness>[
      Brightness.dark,
      Brightness.light,
    ]) {
      final String tone = brightness == Brightness.dark ? 'dark' : 'light';
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      tester.view.viewPadding = FakeViewPadding.zero;
      tester.view.padding = FakeViewPadding.zero;
      final AppState state = await tester.runAsync(_state) ?? await _state();
      addTearDown(state.dispose);
      await tester.pumpWidget(_app(state, brightness: brightness));
      for (var frame = 0; frame < 20; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.byType(LiquidGlassNavBar), findsNothing);
      expect(find.byType(LiquidGlassPanel), findsOneWidget);
      expect(find.byType(FakeGlass), findsNothing);
      await _capture(tester, 'app-home-desktop-$tone');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
    addTearDown(tester.view.reset);
    expect(tester.takeException(), isNull);
  });
}
