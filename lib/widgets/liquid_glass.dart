import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import '../motion/ed_motion.dart';
import '../theme/apple_design.dart';
import '../theme/tokens.dart';

/// Shape and spacing of the floating liquid-glass chrome.
///
/// On a phone the mini player and the tab bar are two separate capsules with
/// a visible gap. Desktop uses the same material for the transport capsule.
///
/// The material itself is `liquid_glass_renderer` 1.0.0-dev.2 (Apache-2.0,
/// whynotmake.it): an iOS 27 bevel that refracts the backdrop. See
/// `docs/liquid-glass.md`.
abstract final class LiquidGlassMetrics {
  /// Corner radius of the floating panels. On the short phone capsules this
  /// is nearly a stadium, which is the shape of the system tab bar.
  static const double radius = AppShape.xxl;

  /// Gap between a panel and the window's side edges.
  static const double sideMargin = 12;

  /// Visible gap between the phone's music capsule and the navigation capsule.
  ///
  /// The page shows through this strip. The capsules are not one blended card.
  static const double barGap = 10;

  /// Gap under the lowest panel when the platform reports no bottom inset.
  static const double bottomMargin = 10;

  /// Height of the tab row.
  static const double navHeight = 56;

  /// The selected-tab loupe that used to sit in the nav, measured at c9ef18f.
  ///
  /// It filled one tab inside 6 pt of horizontal padding and 4 pt of
  /// vertical padding, with a 22 pt superellipse corner. The finger lens
  /// uses this box and does not pick a new size.
  static const double selectedLoupePaddingH = 6;
  static const double selectedLoupePaddingV = 4;
  static const double selectedLoupeRadius = 22;
  static const int selectedLoupeTabs = 5;
  static const double selectedLoupeHeight =
      navHeight - selectedLoupePaddingV * 2;

  static double selectedLoupeWidth(double capsuleWidth) =>
      (capsuleWidth - selectedLoupePaddingH * 2) / selectedLoupeTabs;

  /// Breathing room between the last scrolled row and the top capsule.
  static const double contentGap = 12;

  /// Distance from the window's bottom edge to the bottom of the lowest
  /// floating panel: the system inset when there is one, a small margin
  /// otherwise.
  static double bottomGap(BuildContext context) {
    final double safe = MediaQuery.paddingOf(context).bottom;
    return safe > 0 ? safe : bottomMargin;
  }
}

/// How much of a page's bottom edge sits under the floating capsules.
class FloatingDockInset extends InheritedWidget {
  const FloatingDockInset({
    super.key,
    required this.inset,
    required super.child,
  });

  final double inset;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FloatingDockInset>()?.inset ??
      0;

  @override
  bool updateShouldNotify(FloatingDockInset oldWidget) =>
      oldWidget.inset != inset;
}

/// A sliver spacer that ends a [CustomScrollView] above the floating dock.
class FloatingDockSpacer extends StatelessWidget {
  const FloatingDockSpacer({super.key});

  @override
  Widget build(BuildContext context) {
    final double inset = FloatingDockInset.of(context);
    return SliverToBoxAdapter(child: SizedBox(height: inset));
  }
}

/// iOS 27 regular glass, the preset the renderer fits to toolbars and tab bars.
///
/// Slider position 0 keeps the backdrop visible and the bevel refractive.
/// High contrast uses the tinted end of the same preset so labels stay readable.
LiquidGlassSettings liquidGlassSettings(
  BuildContext context, {
  bool lens = false,
}) {
  if (lens) return _lensSettings;
  final bool contrast = MediaQuery.highContrastOf(context);
  final Brightness brightness = Theme.of(context).brightness;
  return LiquidGlassSettings.ios27Regular(
    brightness: brightness,
    tintAmount: contrast ? 1 : 0,
  );
}

LiquidGlassAppearance liquidGlassAppearance(BuildContext context) {
  return LiquidGlassAppearance.ios27Regular(
    brightness: Theme.of(context).brightness,
  );
}

/// The tab-bar loupe from the renderer's example: a clear lens that shows
/// the surface slightly smaller and bends color along the rim.
///
/// Adapted from `LoupeTabBar.defaultLoupeSettings` in
/// `liquid_glass_renderer` 1.0.0-dev.2. The selection slides on EdLazer's
/// critically damped curve; the example's bouncy loupe spring is not used.
const LiquidGlassSettings _lensSettings = LiquidGlassSettings(
  refractionHeight: 15,
  refractionAmount: 10,
  refractionFitsShape: false,
  dispersion: -0.3,
  frost: 0,
  contourStrength: 0.3,
  backdropShrink: 0.14,
);

const List<BoxShadow> _glassShadows = <BoxShadow>[
  BoxShadow(color: Color(0x24000000), blurRadius: 24, offset: Offset(0, 8)),
];

/// Shared backdrop for sibling [LiquidGlassPanel]s.
///
/// The phone dock puts the music capsule and the tab capsule in one layer so
/// they sample the page once. They are not a blend group, so the gap between
/// them stays open.
class LiquidGlassChrome extends StatelessWidget {
  const LiquidGlassChrome({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassLayer(
      settings: liquidGlassSettings(context),
      defaultAppearance: liquidGlassAppearance(context),
      child: child,
    );
  }
}

/// One floating liquid-glass capsule.
///
/// Delegates the optics to [LiquidGlass.withOwnLayer]. Impeller and Flutter
/// GPU are enabled on every native embedder, including Windows and Linux
/// release builds, so the rim refracts the backdrop. The package still
/// paints [FakeGlass] if that GPU path is unavailable.
///
/// Fine-pointer hover paints a Kyant-style interactive highlight on the glass
/// ([_LiquidGlassPointerGlow]): a soft radial Plus glow that springs after
/// the cursor, matching `liquid_glass_renderer`'s [GlassGlow] look without
/// requiring a press.
///
/// A finger press paints a separate refractive bubble
/// ([_LiquidFingerBubble]). It is the loupe lens from the same package, not
/// the Plus wash, and it follows the contact while the finger stays down.
class LiquidGlassPanel extends StatelessWidget {
  const LiquidGlassPanel({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(LiquidGlassMetrics.radius),
    ),
    this.fingerBubble = true,
  });

  /// The refractive bubble shown under an active finger drag.
  static const Key fingerBubbleKey = ValueKey<String>('liquid-finger-bubble');

  final Widget child;
  final BorderRadius borderRadius;

  /// A touch drag grows a refractive bubble on this capsule.
  ///
  /// The phone tab bar turns this off. Its one loupe is the selection
  /// indicator from the renderer's tab bar: it appears while the finger is
  /// down and is gone at rest.
  final bool fingerBubble;

  @override
  Widget build(BuildContext context) {
    final double radius = borderRadius
        .resolve(Directionality.of(context))
        .topLeft
        .x;
    return LiquidGlass.auto(
      settings: liquidGlassSettings(context),
      appearance: liquidGlassAppearance(context),
      shape: LiquidRoundedSuperellipse(borderRadius: radius),
      shadows: _glassShadows,
      child: _LiquidGlassPointerGlow(
        child: fingerBubble ? _LiquidFingerBubble(child: child) : child,
      ),
    );
  }
}

/// A clear liquid-glass lens that tracks a finger across the capsule.
///
/// Adapted from the package example's loupe (`LiquidGlass.withOwnLayer` with
/// [_lensSettings]) and from [GlassGlow]'s pointer listener. [GlassGlow]
/// itself is a flat radial wash and only runs while a pointer is down, so
/// the desktop hover glow stays separate. This bubble is touch and stylus
/// only: it appears once the contact has slid, sits on its own glass layer,
/// and leaves when the finger lifts.
class _LiquidFingerBubble extends StatefulWidget {
  const _LiquidFingerBubble({required this.child});

  final Widget child;

  @override
  State<_LiquidFingerBubble> createState() => _LiquidFingerBubbleState();
}

class _LiquidFingerBubbleState extends State<_LiquidFingerBubble> {
  static const double _slop = 8;

  int? _pointer;
  Offset? _origin;
  Offset _finger = Offset.zero;
  bool _shown = false;

  bool _isFinger(PointerDeviceKind kind) =>
      kind == PointerDeviceKind.touch || kind == PointerDeviceKind.stylus;

  void _down(PointerDownEvent event) {
    if (!_isFinger(event.kind)) return;
    _pointer = event.pointer;
    _origin = event.localPosition;
    _finger = event.localPosition;
    _shown = false;
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer || _origin == null) return;
    _finger = event.localPosition;
    if (!_shown && (event.localPosition - _origin!).distance >= _slop) {
      _shown = true;
    }
    if (_shown && mounted) setState(() {});
  }

  void _up(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    _origin = null;
    if (!_shown) return;
    _shown = false;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final Widget bubble = _shown
              ? _placedBubble(constraints.biggest)
              : const SizedBox.shrink();
          return Stack(
            fit: StackFit.passthrough,
            clipBehavior: Clip.none,
            children: <Widget>[widget.child, bubble],
          );
        },
      ),
    );
  }

  Widget _placedBubble(Size size) {
    final double width = LiquidGlassMetrics.selectedLoupeWidth(size.width);
    final double height = LiquidGlassMetrics.selectedLoupeHeight;
    final double left = (_finger.dx - width / 2).clamp(
      0.0,
      math.max(0.0, size.width - width),
    );
    final double top = (_finger.dy - height / 2).clamp(
      0.0,
      math.max(0.0, size.height - height),
    );
    return Positioned(
      key: LiquidGlassPanel.fingerBubbleKey,
      left: left,
      top: top,
      width: width,
      height: height,
      child: const IgnorePointer(
        child: LiquidGlass.withOwnLayer(
          settings: _lensSettings,
          appearance: LiquidGlassAppearance.ios27Clear(),
          shape: LiquidRoundedSuperellipse(
            borderRadius: LiquidGlassMetrics.selectedLoupeRadius,
          ),
          child: SizedBox.expand(),
        ),
      ),
    );
  }
}

/// Pointer-following Plus glow for [LiquidGlassPanel].
///
/// `liquid_glass_renderer`'s [GlassGlow] only lights up while a pointer is
/// down. Desktop music-bar hover needs the same radial Plus lobe without a
/// press, so this tracks [MouseRegion] and paints with [BlendMode.plus] the
/// way Kyant's InteractiveHighlight / the package's [GlassGlowLayer] do
/// (`radius = shortestSide × 1.5`, soft centre falloff).
class _LiquidGlassPointerGlow extends StatefulWidget {
  const _LiquidGlassPointerGlow({required this.child});

  final Widget child;

  @override
  State<_LiquidGlassPointerGlow> createState() =>
      _LiquidGlassPointerGlowState();
}

class _LiquidGlassPointerGlowState extends State<_LiquidGlassPointerGlow>
    with SingleTickerProviderStateMixin {
  static const double _springK = 300;
  static const double _springZeta = 0.5;
  static const double _presenceK = 400;

  late final Ticker _ticker = createTicker(_onTick);
  Duration _lastTick = Duration.zero;

  double _glowX = 0;
  double _glowY = 0;
  double _glowVX = 0;
  double _glowVY = 0;
  double _targetX = 0;
  double _targetY = 0;

  double _presence = 0;
  double _presenceV = 0;
  double _presenceTarget = 0;

  bool _hovering = false;

  bool get _settled =>
      _presenceTarget == 0 &&
      _presence < 0.001 &&
      _glowVX.abs() < 0.05 &&
      _glowVY.abs() < 0.05 &&
      _presenceV.abs() < 0.05;

  void _wake() {
    if (!_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final double dt = _lastTick == Duration.zero
        ? 1 / 60
        : (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    if (dt <= 0 || dt > 0.1) return;

    _stepSpring(
      value: _glowX,
      velocity: _glowVX,
      target: _targetX,
      k: _springK,
      zeta: _springZeta,
      dt: dt,
      out: (double v, double vel) {
        _glowX = v;
        _glowVX = vel;
      },
    );
    _stepSpring(
      value: _glowY,
      velocity: _glowVY,
      target: _targetY,
      k: _springK,
      zeta: _springZeta,
      dt: dt,
      out: (double v, double vel) {
        _glowY = v;
        _glowVY = vel;
      },
    );
    _stepSpring(
      value: _presence,
      velocity: _presenceV,
      target: _presenceTarget,
      k: _presenceK,
      zeta: 1,
      dt: dt,
      out: (double v, double vel) {
        _presence = v;
        _presenceV = vel;
      },
    );

    if (_settled) {
      _presence = _presenceTarget;
      _presenceV = 0;
      _glowVX = 0;
      _glowVY = 0;
      _ticker.stop();
      _lastTick = Duration.zero;
    }
    if (mounted) setState(() {});
  }

  static void _stepSpring({
    required double value,
    required double velocity,
    required double target,
    required double k,
    required double zeta,
    required double dt,
    required void Function(double value, double velocity) out,
  }) {
    final double omega = math.sqrt(k);
    final double damping = 2 * zeta * omega;
    final double force = -k * (value - target) - damping * velocity;
    final double nextV = velocity + force * dt;
    out(value + nextV * dt, nextV);
  }

  void _enter(Offset local) {
    _glowX = local.dx;
    _glowY = local.dy;
    _glowVX = 0;
    _glowVY = 0;
    _targetX = local.dx;
    _targetY = local.dy;
    _presenceTarget = 1;
    _wake();
  }

  void _move(Offset local) {
    _targetX = local.dx;
    _targetY = local.dy;
    _wake();
  }

  void _exit() {
    _hovering = false;
    _presenceTarget = 0;
    _wake();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool animate =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    final bool finePointer = switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.android => false,
      _ => true,
    };
    final Widget content = Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        if (finePointer && _presence > 0.001)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _PointerGlowPainter(
                  position: Offset(_glowX, _glowY),
                  presence: _presence.clamp(0.0, 1.0),
                  dark: Theme.of(context).brightness == Brightness.dark,
                ),
              ),
            ),
          ),
        widget.child,
      ],
    );
    if (!finePointer) return content;
    return MouseRegion(
      onEnter: (PointerEnterEvent event) {
        if (!animate) return;
        _hovering = true;
        _enter(event.localPosition);
      },
      onHover: (PointerHoverEvent event) {
        if (!animate || !_hovering) return;
        _move(event.localPosition);
      },
      onExit: (_) {
        if (!animate) {
          _hovering = false;
          return;
        }
        _exit();
      },
      child: content,
    );
  }
}

class _PointerGlowPainter extends CustomPainter {
  const _PointerGlowPainter({
    required this.position,
    required this.presence,
    required this.dark,
  });

  final Offset position;
  final double presence;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || presence <= 0) return;

    final double flat = (dark ? 0.10 : 0.08) * presence;
    final double radial = (dark ? 0.18 : 0.15) * presence;

    if (flat > 0.001) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..color = Color.fromRGBO(255, 255, 255, flat)
          ..blendMode = BlendMode.plus,
      );
    }

    final double glowRadius = size.shortestSide * 1.5;
    if (radial <= 0.001 || glowRadius <= 0) return;

    final Offset centre = Offset(
      position.dx.clamp(0.0, size.width),
      position.dy.clamp(0.0, size.height),
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = RadialGradient(
          colors: <Color>[
            Color.fromRGBO(255, 255, 255, radial),
            Color.fromRGBO(255, 255, 255, radial),
            const Color.fromRGBO(255, 255, 255, 0),
          ],
          stops: const <double>[0, 0.5, 1],
        ).createShader(Rect.fromCircle(center: centre, radius: glowRadius)),
    );
  }

  @override
  bool shouldRepaint(_PointerGlowPainter oldDelegate) =>
      oldDelegate.position != position ||
      oldDelegate.presence != presence ||
      oldDelegate.dark != dark;
}

/// One destination of a [LiquidGlassNavBar].
@immutable
class LiquidGlassDestination {
  const LiquidGlassDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// The phone tab row inside a [LiquidGlassPanel].
///
/// Resting selection is the accent on the icon and label. There is no
/// leftover lens. Holding and sliding grows one clear loupe, the same
/// settings as `LoupeTabBar` in `liquid_glass_renderer`, and that loupe
/// follows the finger. Releasing selects the tab underneath and the loupe
/// leaves. Icons cross-fade. Nothing overshoots.
class LiquidGlassNavBar extends StatefulWidget {
  const LiquidGlassNavBar({
    super.key,
    required this.selectedIndex,
    required this.destinations,
    required this.onDestinationSelected,
  });

  /// The loupe shown only while a finger is dragging across the bar.
  static const Key dragLensKey = ValueKey<String>('liquid-nav-drag-lens');

  final int selectedIndex;
  final List<LiquidGlassDestination> destinations;
  final ValueChanged<int> onDestinationSelected;

  static const Duration _slide = Duration(milliseconds: 200);

  @override
  State<LiquidGlassNavBar> createState() => _LiquidGlassNavBarState();
}

class _LiquidGlassNavBarState extends State<LiquidGlassNavBar> {
  bool _dragging = false;
  double _fingerX = 0;
  Size _size = Size.zero;

  int _tabAt(Offset local) {
    final int count = widget.destinations.length;
    if (_size.width <= 0 || count == 0) return widget.selectedIndex;
    final double slot = _size.width / count;
    return (local.dx / slot).floor().clamp(0, count - 1);
  }

  void _track(Offset local) {
    setState(() {
      _dragging = true;
      _fingerX = local.dx;
    });
  }

  void _release(Offset local) {
    final int tab = _tabAt(local);
    setState(() => _dragging = false);
    widget.onDestinationSelected(tab);
  }

  void _cancel() {
    if (!_dragging) return;
    setState(() => _dragging = false);
  }

  @override
  Widget build(BuildContext context) {
    final AppleSemanticColors apple = AppleSemanticColors.of(context);
    final Duration duration = EdMotion.durationOf(
      context,
      LiquidGlassNavBar._slide,
    );
    final TextStyle base =
        (Theme.of(context).textTheme.labelSmall ?? const TextStyle()).copyWith(
          fontSize: 10.5,
          height: 1.1,
          fontWeight: FontWeight.w400,
          letterSpacing: 0,
        );
    final int count = widget.destinations.length;
    final int index = widget.selectedIndex.clamp(0, count - 1);
    return SizedBox(
      height: LiquidGlassMetrics.navHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            _size = Size(constraints.maxWidth, constraints.maxHeight);
            // Same box as the old selected loupe: one padded tab, 48 pt tall.
            final double slot = count == 0 ? 0 : constraints.maxWidth / count;
            final double lensHeight = math.min(
              constraints.maxHeight,
              LiquidGlassMetrics.selectedLoupeHeight,
            );
            final double left = (_fingerX - slot / 2).clamp(
              0.0,
              math.max(0.0, constraints.maxWidth - slot),
            );
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (TapUpDetails details) =>
                  _release(details.localPosition),
              onHorizontalDragDown: (DragDownDetails details) =>
                  _track(details.localPosition),
              onHorizontalDragUpdate: (DragUpdateDetails details) =>
                  _track(details.localPosition),
              onHorizontalDragEnd: (DragEndDetails details) =>
                  _release(Offset(_fingerX, 0)),
              onHorizontalDragCancel: _cancel,
              child: Stack(
                children: <Widget>[
                  if (_dragging && slot > 0)
                    Positioned(
                      key: LiquidGlassNavBar.dragLensKey,
                      left: left,
                      top: (constraints.maxHeight - lensHeight) / 2,
                      height: lensHeight,
                      width: slot,
                      child: const IgnorePointer(
                        child: LiquidGlass.withOwnLayer(
                          settings: _lensSettings,
                          appearance: LiquidGlassAppearance.ios27Clear(),
                          shape: LiquidRoundedSuperellipse(
                            borderRadius:
                                LiquidGlassMetrics.selectedLoupeRadius,
                          ),
                          child: SizedBox.expand(),
                        ),
                      ),
                    ),
                  Row(
                    children: <Widget>[
                      for (int i = 0; i < count; i++)
                        Expanded(
                          child: _NavItem(
                            destination: widget.destinations[i],
                            selected: i == index,
                            duration: duration,
                            selectedColor: apple.accent,
                            color: apple.label.withValues(alpha: .86),
                            style: base,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.destination,
    required this.selected,
    required this.duration,
    required this.selectedColor,
    required this.color,
    required this.style,
  });

  final LiquidGlassDestination destination;
  final bool selected;
  final Duration duration;
  final Color selectedColor;
  final Color color;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final Color tint = selected ? selectedColor : color;
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      excludeSemantics: true,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          AnimatedSwitcher(
            duration: duration,
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            child: Icon(
              selected ? destination.selectedIcon : destination.icon,
              key: ValueKey<bool>(selected),
              size: 23,
              color: tint,
            ),
          ),
          const SizedBox(height: 2),
          AnimatedDefaultTextStyle(
            duration: duration,
            curve: Curves.easeOut,
            style: style.copyWith(color: tint),
            child: Text(
              destination.label,
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
            ),
          ),
        ],
      ),
    );
  }
}
