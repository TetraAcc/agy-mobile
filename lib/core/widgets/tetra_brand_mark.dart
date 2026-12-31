import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/surface_tokens.dart';

/// Normalized Expo-Out (1 - 2^(-9u)) curve for 1 full 360° revolution in a
/// 1.50s cycle (1.32s fast-to-slow spin + 0.18s calm settle at 0° front ridge).
double evalPortalTetraSpinYaw(double cycleT) {
  const double spinFraction = 1320.0 / 1500.0;
  final double u = (cycleT / spinFraction).clamp(0.0, 1.0);
  if (u <= 0.0) return 0.0;
  if (u >= 1.0) return 2.0 * math.pi;
  final double denom = 1.0 - math.pow(2.0, -9.0).toDouble();
  final double eased = (1.0 - math.pow(2.0, -9.0 * u).toDouble()) / denom;
  return eased * 2.0 * math.pi;
}

/// Paints a pure-matte 3D faceted regular tetrahedron projected at +13.2°
/// top-down isometric pitch. At [yaw] == 0, two symmetric front facets meet at
/// a crisp vertical center ridge matching the TetraSync brand silhouette.
void paintTetraFacetedMark(
  Canvas canvas,
  Offset center,
  double radius, {
  required double yaw,
  required Color faceLight,
  required Color faceDark,
  required Color edgeColor,
}) {
  const double yBase = -1.0 / 3.0;
  final double rBase = math.sqrt(8.0 / 9.0);
  const double pitch = 0.23; // +13.2 deg slight top-down isometric view
  final double cosP = math.cos(pitch);
  final double sinP = math.sin(pitch);
  final double cosY = math.cos(yaw);
  final double sinY = math.sin(yaw);

  // Normalized upper-left studio key light (-0.58, 0.48, 0.66)
  const double lx = -0.5797;
  const double ly = 0.4798;
  const double lz = 0.6597;

  final verts = <(double, double, double)>[
    (0.0, 1.0, 0.0),
    (0.0, yBase, rBase),
    (
      rBase * math.sin(2.0 * math.pi / 3.0),
      yBase,
      rBase * math.cos(2.0 * math.pi / 3.0),
    ),
    (
      rBase * math.sin(4.0 * math.pi / 3.0),
      yBase,
      rBase * math.cos(4.0 * math.pi / 3.0),
    ),
  ];

  final tv = <(double, double, double)>[
    for (final v in verts)
      () {
        final x1 = v.$1 * cosY + v.$3 * sinY;
        final z1 = -v.$1 * sinY + v.$3 * cosY;
        final y1 = v.$2;
        final y2 = y1 * cosP - z1 * sinP;
        final z2 = y1 * sinP + z1 * cosP;
        return (x1, y2, z2);
      }(),
  ];

  const faces = <(int, int, int)>[
    (0, 3, 1),
    (0, 1, 2),
    (0, 2, 3),
    (1, 3, 2),
  ];

  final visible = <({
    (double, double, double) p0,
    (double, double, double) p1,
    (double, double, double) p2,
    double depth,
    double shade,
  })>[];

  for (final f in faces) {
    final p0 = tv[f.$1];
    final p1 = tv[f.$2];
    final p2 = tv[f.$3];
    final e1x = p1.$1 - p0.$1;
    final e1y = p1.$2 - p0.$2;
    final e1z = p1.$3 - p0.$3;
    final e2x = p2.$1 - p0.$1;
    final e2y = p2.$2 - p0.$2;
    final e2z = p2.$3 - p0.$3;

    var nx = e1y * e2z - e1z * e2y;
    var ny = e1z * e2x - e1x * e2z;
    var nz = e1x * e2y - e1y * e2x;

    final cxF = (p0.$1 + p1.$1 + p2.$1) / 3.0;
    final cyF = (p0.$2 + p1.$2 + p2.$2) / 3.0;
    final czF = (p0.$3 + p1.$3 + p2.$3) / 3.0;

    // Enforce outward-pointing normal relative to centered origin
    if (nx * cxF + ny * cyF + nz * czF < 0.0) {
      nx = -nx;
      ny = -ny;
      nz = -nz;
    }

    final nLen = math.sqrt(nx * nx + ny * ny + nz * nz);
    if (nLen <= 1e-6) continue;
    nx /= nLen;
    ny /= nLen;
    nz /= nLen;
    if (nz <= 0.01) continue;

    final dot = nx * lx + ny * ly + nz * lz;
    final shade = ((dot + 0.15) / 1.10).clamp(0.0, 1.0);
    visible.add((p0: p0, p1: p1, p2: p2, depth: czF, shade: shade));
  }

  visible.sort((a, b) => a.depth.compareTo(b.depth));

  final double yOffset = radius * 0.20;
  final double strokeW = math.max(0.65, radius * 0.055);
  final fillPaint = Paint()
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;
  final edgePaint = Paint()
    ..style = PaintingStyle.stroke
    ..color = edgeColor
    ..strokeWidth = strokeW
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;

  for (final face in visible) {
    final path = Path()
      ..moveTo(center.dx + face.p0.$1 * radius, center.dy - face.p0.$2 * radius + yOffset)
      ..lineTo(center.dx + face.p1.$1 * radius, center.dy - face.p1.$2 * radius + yOffset)
      ..lineTo(center.dx + face.p2.$1 * radius, center.dy - face.p2.$2 * radius + yOffset)
      ..close();
    fillPaint.color = Color.lerp(faceDark, faceLight, face.shade) ?? faceLight;
    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, edgePaint);
  }
}

/// Shared minimalist 3D faceted tetrahedron brand mark used by both the desktop
/// shell topbar (static) and the floating Portal Capsule (static / spinning).
class TetraBrandMark extends StatelessWidget {
  final double size;
  final double yaw;
  final Color? faceLight;
  final Color? faceDark;
  final Color? edgeColor;

  const TetraBrandMark({
    super.key,
    this.size = 19,
    this.yaw = 0.0,
    this.faceLight,
    this.faceDark,
    this.edgeColor,
  });

  static ({Color light, Color dark, Color edge}) resolvePalette(
    BuildContext context, {
    bool? isDarkOverride,
  }) {
    final isDark = isDarkOverride ?? (Theme.of(context).brightness == Brightness.dark);
    final tokens = context.surfaces;
    if (isDark) {
      return (
        light: Color.lerp(tokens.textPrimary, tokens.canvasBg, 0.05)!,
        dark: Color.lerp(tokens.textSecondary, tokens.canvasBg, 0.28)!,
        edge: tokens.textPrimary.withValues(alpha: 0.30),
      );
    }
    return (
      light: tokens.textPrimary,
      dark: tokens.textSecondary,
      edge: tokens.textPrimary.withValues(alpha: 0.22),
    );
  }

  @override
  Widget build(BuildContext context) {
    final resolved = resolvePalette(context);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _TetraBrandMarkPainter(
          yaw: yaw,
          faceLight: faceLight ?? resolved.light,
          faceDark: faceDark ?? resolved.dark,
          edgeColor: edgeColor ?? resolved.edge,
        ),
      ),
    );
  }
}

class _TetraBrandMarkPainter extends CustomPainter {
  final double yaw;
  final Color faceLight;
  final Color faceDark;
  final Color edgeColor;

  const _TetraBrandMarkPainter({
    required this.yaw,
    required this.faceLight,
    required this.faceDark,
    required this.edgeColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width, size.height) * 0.44;
    paintTetraFacetedMark(
      canvas,
      Offset(size.width / 2, size.height / 2),
      r,
      yaw: yaw,
      faceLight: faceLight,
      faceDark: faceDark,
      edgeColor: edgeColor,
    );
  }

  @override
  bool shouldRepaint(covariant _TetraBrandMarkPainter oldDelegate) =>
      oldDelegate.yaw != yaw ||
      oldDelegate.faceLight != faceLight ||
      oldDelegate.faceDark != faceDark ||
      oldDelegate.edgeColor != edgeColor;
}
