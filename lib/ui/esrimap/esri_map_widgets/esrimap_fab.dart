/// ============================================================================
/// File: esrimap_fab.dart
/// Description: Floating Action Button (FAB) cluster widget containing the
///              compass needle, recenter on user/view, and layers toggle buttons.
/// ============================================================================

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Floating action button cluster widget rendered in top-right of map view.
class EsriMapFabCluster extends StatelessWidget {
  /// Whether dark theme mode is active.
  final bool isDark;

  /// Whether a 3D scene mode is active.
  final bool is3D;

  /// Map rotation heading in degrees.
  final double mapRotation;

  /// Whether location tracking button is active.
  final bool isLocationActive;

  /// Whether recenter button is active.
  final bool isRecenterActive;

  /// Callback when layers panel button is pressed.
  final VoidCallback onShowLayersPanel;

  /// Callback when recenter on view button is pressed.
  final VoidCallback onRecenterOnView;

  /// Callback when recenter on user location button is pressed.
  final VoidCallback onRecenterOnUser;

  /// Callback when compass snap-to-north button is pressed.
  final VoidCallback onSnapToNorth;

  /// Callback when zoom in button is pressed.
  final VoidCallback? onZoomIn;

  /// Callback when zoom out button is pressed.
  final VoidCallback? onZoomOut;

  /// Constructs an [EsriMapFabCluster] instance.
  const EsriMapFabCluster({
    Key? key,
    required this.isDark,
    this.is3D = false,
    required this.mapRotation,
    this.isLocationActive = false,
    this.isRecenterActive = false,
    required this.onShowLayersPanel,
    required this.onRecenterOnView,
    required this.onRecenterOnUser,
    required this.onSnapToNorth,
    this.onZoomIn,
    this.onZoomOut,
  }) : super(key: key);

  /// Active state highlight color.
  static const Color ACTIVE_COLOR = Color(0xFFC69214);

  /// Fixed button diameter size.
  static const double SIZE = 48.0;

  /// Height for individual pill button segments.
  static const double BTN_HEIGHT = 44.0;

  @override
  Widget build(BuildContext context) {
    final bgColor = Theme.of(context).scaffoldBackgroundColor;
    final fgColor = isDark ? Colors.white : Colors.grey[800]!;

    final recenterColor = isRecenterActive ? ACTIVE_COLOR : fgColor;

    final isAccessibleNav = MediaQuery.of(context).accessibleNavigation;
    final hasZoomCallbacks = onZoomIn != null && onZoomOut != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Compass needle button
        if (mapRotation.abs() > 0.01) ...[
          Material(
            elevation: 4,
            color: bgColor,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: Semantics(
              button: true,
              label: 'Snap to true north',
              child: GestureDetector(
                onTap: onSnapToNorth,
                behavior: HitTestBehavior.opaque,
                child: SizedBox(
                  width: SIZE,
                  height: SIZE,
                  child: Center(
                    child: ExcludeSemantics(
                      child: CustomPaint(
                        size: const Size(24, 24),
                        painter: _CompassNeedlePainter(
                          rotationDegrees: mapRotation,
                          southColor: fgColor.withValues(alpha: 0.35),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],

        // Center Map (Center on Campus)
        _circleButton(
          svgAsset: 'assets/esri_map_assets/Center-Trident.svg',
          semanticsLabel: 'Center on campus',
          color: recenterColor,
          bgColor: bgColor,
          onTap: onRecenterOnView,
        ),
        const SizedBox(height: 10),

        // Zoom Accessibility Buttons (Only shown when VoiceOver/TalkBack is active)
        if (isAccessibleNav && hasZoomCallbacks) ...[
          _circleButton(icon: Icons.add, semanticsLabel: 'Zoom in', color: fgColor, bgColor: bgColor, onTap: onZoomIn!),
          const SizedBox(height: 10),
          _circleButton(
            icon: Icons.remove,
            semanticsLabel: 'Zoom out',
            color: fgColor,
            bgColor: bgColor,
            onTap: onZoomOut!,
          ),
          const SizedBox(height: 10),
        ],

        // Map displays (Layers)
        _circleButton(
          customIcon: CustomPaint(
            size: const Size(20, 20),
            painter: _MapDisplaysIconPainter(color: fgColor),
          ),
          semanticsLabel: 'Map layers and displays',
          color: fgColor,
          bgColor: bgColor,
          onTap: onShowLayersPanel,
        ),
      ],
    );
  }

  static Widget _circleButton({
    IconData? icon,
    String? svgAsset,
    Widget? customIcon,
    String? semanticsLabel,
    required Color color,
    required Color bgColor,
    required VoidCallback onTap,
  }) {
    Widget iconWidget;
    if (customIcon != null) {
      iconWidget = customIcon;
    } else if (svgAsset != null) {
      iconWidget = SvgPicture.asset(
        svgAsset,
        width: 22,
        height: 22,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      );
    } else {
      iconWidget = Icon(icon, size: 22, color: color);
    }

    Widget accessibleIcon = ExcludeSemantics(child: iconWidget);
    if (semanticsLabel != null) {
      accessibleIcon = Semantics(button: true, label: semanticsLabel, child: accessibleIcon);
    }

    return Material(
      elevation: 4,
      color: bgColor,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: SIZE,
          height: SIZE,
          child: Center(child: accessibleIcon),
        ),
      ),
    );
  }
}

/// Floating action button cluster rendered on the top-left of the map view.
class EsriMapLeftFabCluster extends StatelessWidget {
  /// Whether dark theme mode is active.
  final bool isDark;

  /// Whether the transit route panel is open.
  final bool isTransitPanelOpen;

  /// Whether the map points layer selector panel is open.
  final bool isMapPointsPanelOpen;

  /// Callback when the transit button is pressed, or null to hide it.
  final VoidCallback? onTransitPressed;

  /// Callback when the map points button is pressed, or null to hide it.
  final VoidCallback? onMapPointsPressed;

  /// Constructs an [EsriMapLeftFabCluster] instance.
  const EsriMapLeftFabCluster({
    super.key,
    required this.isDark,
    required this.isTransitPanelOpen,
    this.isMapPointsPanelOpen = false,
    this.onTransitPressed,
    this.onMapPointsPressed,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = Theme.of(context).scaffoldBackgroundColor;
    final fgColor = isDark ? Colors.white : Colors.grey[800]!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (onTransitPressed != null)
          EsriMapFabCluster._circleButton(
            icon: Icons.directions_bus,
            semanticsLabel: 'Transit routes',
            color: isTransitPanelOpen ? EsriMapFabCluster.ACTIVE_COLOR : fgColor,
            bgColor: bgColor,
            onTap: onTransitPressed!,
          ),
        if (onTransitPressed != null && onMapPointsPressed != null) const SizedBox(height: 10),
        if (onMapPointsPressed != null)
          KeyedSubtree(
            key: const Key('esri_campus_points_fab'),
            child: EsriMapFabCluster._circleButton(
              icon: Icons.place,
              semanticsLabel: 'Campus Points',
              color: isMapPointsPanelOpen ? EsriMapFabCluster.ACTIVE_COLOR : fgColor,
              bgColor: bgColor,
              onTap: onMapPointsPressed!,
            ),
          ),
      ],
    );
  }
}

class _MapDisplaysIconPainter extends CustomPainter {
  final Color color;
  _MapDisplaysIconPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeJoin = StrokeJoin.miter
      ..strokeCap = StrokeCap.square;

    final double w = size.width;
    final double h = size.height;

    final path = Path();

    // Top Diamond
    // Stop the diamond much earlier to leave a clear gap for the + sign
    path.moveTo(w * 0.40, h * 0.20); // Start at top, slightly left
    path.lineTo(w * 0.15, h * 0.40); // Down-left to left point
    path.lineTo(w * 0.50, h * 0.65); // Down-right to bottom point
    path.lineTo(w * 0.70, h * 0.50); // Up-right, stopping early

    // Bottom Diamond (V shape)
    path.moveTo(w * 0.15, h * 0.60); // Left start
    path.lineTo(w * 0.50, h * 0.85); // Bottom point
    path.lineTo(w * 0.85, h * 0.60); // Right end

    canvas.drawPath(path, paint);

    // Plus sign
    // Positioned solidly in the top right
    final cx = w * 0.80;
    final cy = h * 0.20;
    final r = w * 0.14;

    final plusPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.square;

    canvas.drawLine(Offset(cx - r, cy), Offset(cx + r, cy), plusPaint);
    canvas.drawLine(Offset(cx, cy - r), Offset(cx, cy + r), plusPaint);
  }

  @override
  bool shouldRepaint(covariant _MapDisplaysIconPainter oldDelegate) => oldDelegate.color != color;
}

/// Floating action button for "Center on Me" rendered in bottom-right of map view.
class EsriMapLocationFab extends StatelessWidget {
  final bool isDark;
  final bool isLocationActive;
  final bool isUserVisible;
  final bool isLoading;
  final double? bearingToUser;
  final double mapRotation;
  final VoidCallback onRecenterOnUser;

  const EsriMapLocationFab({
    Key? key,
    required this.isDark,
    this.isLocationActive = false,
    this.isUserVisible = false,
    this.isLoading = false,
    this.bearingToUser,
    this.mapRotation = 0.0,
    required this.onRecenterOnUser,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final bgColor = Theme.of(context).scaffoldBackgroundColor;
    final fgColor = isDark ? Colors.white : Colors.grey[800]!;

    final activeBgColor = isDark ? Colors.blue[900]!.withValues(alpha: 0.5) : const Color(0xFFE8F0FE);

    Widget iconWidget;
    if (isLoading) {
      iconWidget = SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          valueColor: AlwaysStoppedAnimation<Color>(Colors.blue[600]!),
        ),
      );
    } else if (isLocationActive || isUserVisible || bearingToUser != null) {
      double totalRotation = 0;
      if (!isLocationActive && bearingToUser != null) totalRotation = bearingToUser!;

      iconWidget = Stack(
        alignment: Alignment.center,
        children: [
          // Light blue halo
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(shape: BoxShape.circle, color: activeBgColor),
          ),
          // Directional Triangle (only if inactive and user is not visible)
          if (!isLocationActive && !isUserVisible && bearingToUser != null)
            Transform.rotate(
              angle: totalRotation.isNaN ? 0.0 : totalRotation,
              child: Container(
                width: 30,
                height: 30,
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 2.0),
                  child: CustomPaint(
                    size: const Size(10, 8),
                    painter: _DirectionArrowPainter(color: Colors.blue[600]!),
                  ),
                ),
              ),
            ),
          // The blue dot
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.blue[600],
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 2)],
            ),
          ),
        ],
      );
    } else {
      iconWidget = Icon(Icons.explore_outlined, size: 26, color: fgColor);
    }

    String semanticsLabel;
    if (isLoading) {
      semanticsLabel = 'Center on my location, acquiring GPS signal';
    } else if (isLocationActive) {
      semanticsLabel = 'Tracking your location';
    } else {
      semanticsLabel = 'Center on my location';
    }

    return Material(
      elevation: 4,
      color: bgColor,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        label: semanticsLabel,
        child: InkWell(
          onTap: onRecenterOnUser,
          child: SizedBox(
            width: EsriMapFabCluster.SIZE,
            height: EsriMapFabCluster.SIZE,
            child: Center(child: ExcludeSemantics(child: iconWidget)),
          ),
        ),
      ),
    );
  }
}

class _DirectionArrowPainter extends CustomPainter {
  final Color color;
  _DirectionArrowPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _DirectionArrowPainter oldDelegate) => oldDelegate.color != color;
}

class _CompassNeedlePainter extends CustomPainter {
  final double rotationDegrees;
  final Color southColor;

  const _CompassNeedlePainter({required this.rotationDegrees, required this.southColor});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final tipDist = size.height * 0.46;
    final halfWidth = size.width * 0.18;

    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(-rotationDegrees * math.pi / 180);

    final northPath = Path()
      ..moveTo(0, -tipDist)
      ..lineTo(halfWidth, 0)
      ..lineTo(-halfWidth, 0)
      ..close();

    final southPath = Path()
      ..moveTo(0, tipDist)
      ..lineTo(halfWidth, 0)
      ..lineTo(-halfWidth, 0)
      ..close();

    canvas.drawPath(northPath, Paint()..color = Colors.red);
    canvas.drawPath(southPath, Paint()..color = southColor);

    canvas.restore();
  }

  @override
  bool shouldRepaint(_CompassNeedlePainter old) {
    final isRotationChanged = old.rotationDegrees != rotationDegrees;
    final isColorChanged = old.southColor != southColor;
    return isRotationChanged || isColorChanged;
  }
}
