# Liquid glass

The floating music bar and the phone tab bar use
[`liquid_glass_renderer`](https://pub.dev/packages/liquid_glass_renderer)
**1.0.0-dev.2** (Apache-2.0).

- Repository: <https://github.com/whynotmake-it/flutter_liquid_glass>
- Package path: `packages/liquid_glass_renderer`
- Publisher: whynotmake.it
- License text shipped with the app: `licenses/liquid_glass_renderer/LICENSE`
- The package also carries Inigo Quilez's SDF notice and a Flutter shader
  notice, copied beside that license.

EdLazer does not reimplement the bevel. Each capsule is a
`LiquidGlass` on one shared layer, using the package's fitted iOS 27
**regular** preset (`LiquidGlassSettings.ios27Regular` and
`LiquidGlassAppearance.ios27Regular` at slider position 0). That is the
material the renderer matches to toolbars and tab bars: the backdrop stays
visible, with a light frost, and the bevel refracts it. A finger that slides on the music capsule grows a clear circular lens,
the loupe settings in `LiquidOval`, and that lens leaves when the finger
lifts. It is separate from the desktop hover glow, which is the package's
Plus wash (`GlassGlow`) and does not refract. The phone tab bar does not
keep a lens on the selected tab. While the finger is down, one loupe —
the same settings as `LoupeTabBar` in
`example/lib/bottom_bar/loupe_tab_bar.dart` — follows the contact and
selects the tab underneath on release. At rest only the accent marks the
selection.

Full refraction needs Impeller and the preview Flutter GPU API. Impeller is
the default renderer on every native platform in Flutter 3.47. Flutter GPU
is a separate switch. The package paints `FakeGlass` wherever that switch
is off: frost, tint and a rim, with no backdrop bend.

Flutter 3.47.0 could turn Flutter GPU on for iOS, Android and macOS
(`FLTEnableFlutterGPU`, `io.flutter.embedding.android.EnableFlutterGPU`),
and those three are set. Its Windows and Linux embedders only exposed
`set_impeller_switch` / `fl_dart_project_set_enable_impeller`. Release
builds on those desktops ignore `--enable-flutter-gpu`, so a 3.47.0
AppImage or Windows zip stayed on `FakeGlass`.

Flutter 3.47.9 adds the missing project setting
(`fl_dart_project_set_enable_flutter_gpu` on Linux,
`DartProject::set_enable_flutter_gpu` on Windows). EdLazer calls both, so
the release AppImage and the Windows zip use the same refractive renderer
as Android, iOS and macOS. `flutter test` passes `--enable-impeller` and
`--enable-flutter-gpu` (the tester otherwise stays on software rendering)
and fails if a glass surface is still `FakeGlass`.

Other maintained packages were checked and not used for this path:

- `liquid_glass_renderer` 0.2.x is the old shader line. 1.0 replaced it
  and is the version fitted to iOS 27 glass.
- `liquid_glass_widgets` (MIT) documents Windows and Linux as
  `GlassQuality.standard`, which its own docs say does not refract the
  content behind the glass.

High contrast uses the regular preset at full tint so the labels stay
readable.
