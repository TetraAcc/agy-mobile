import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/surface_tokens.dart';
import '../../models/official_model.dart';

/// Vector brand icon for Gemini, Claude, GPT, etc. — crisp on all platforms
/// with zero network latency and no emoji rendering inconsistencies.
class ModelBrandIcon extends StatelessWidget {
  final String brand; // 'gemini' | 'claude' | 'gpt' | 'other'
  final double size;
  final bool isOrchestrator;

  const ModelBrandIcon({
    super.key,
    required this.brand,
    this.size = 15,
    this.isOrchestrator = false,
  });

  static String _normalizeBrand(String raw) {
    final low = raw.trim().toLowerCase();
    if (low.isEmpty) return 'other';
    if (low == 'orchestrator' || low.contains('orchestrator')) return 'orchestrator';
    if (low == 'claude' ||
        low.contains('claude') ||
        low.contains('opus') ||
        low.contains('sonnet') ||
        low.contains('haiku') ||
        low == '🧠') {
      return 'claude';
    }
    if (low == 'gpt' || low.contains('gpt') || low.contains('openai') || low == '🌐') {
      return 'gpt';
    }
    if (low == 'gemini' ||
        low.contains('gemini') ||
        low.contains('neon') ||
        low.contains('carbon') ||
        low.contains('helium') ||
        low.contains('hydrogen') ||
        low == '✦' ||
        low == '⚡') {
      return 'gemini';
    }
    return low;
  }

  @override
  Widget build(BuildContext context) {
    final normalized = _normalizeBrand(brand);
    Widget iconWidget;
    if (isOrchestrator || normalized == 'orchestrator') {
      iconWidget = CustomPaint(
        size: Size.square(size),
        painter: const _OrchestratorIconPainter(),
      );
    } else {
      switch (normalized) {
        case 'claude':
          iconWidget = CustomPaint(
            size: Size.square(size),
            painter: const _ClaudeIconPainter(),
          );
        case 'gpt':
          iconWidget = CustomPaint(
            size: Size.square(size),
            painter: const _GptIconPainter(),
          );
        case 'gemini':
          iconWidget = CustomPaint(
            size: Size.square(size),
            painter: const _GeminiIconPainter(),
          );
        default:
          iconWidget = Icon(
            Icons.auto_awesome_rounded,
            size: size,
            color: Theme.of(context).colorScheme.primary,
          );
      }
    }

    return SizedBox(width: size, height: size, child: Center(child: iconWidget));
  }
}

/// Official Antigravity Orchestrator vector icon (24x24 viewBox):
/// three interlocking circles (r=5.5, r=7.0 knockout gaps) representing
/// Gemini (top 4-color gradient mesh), Claude (bottom-left #D97757),
/// and OpenAI/GPT (bottom-right #10A37F).
class _OrchestratorIconPainter extends CustomPainter {
  const _OrchestratorIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final dim = math.min(size.width, size.height);
    final s = dim / 24.0;
    final dx = (size.width - dim) / 2.0;
    final dy = (size.height - dim) / 2.0;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(s, s);

    final topCenter = const Offset(12.0, 8.0);
    final leftCenter = const Offset(8.0, 15.0);
    final rightCenter = const Offset(16.0, 15.0);
    const r = 5.5;
    const cutoutR = 7.0;

    final topRect = Rect.fromCircle(center: topCenter, radius: r);
    final topPath = Path()..addOval(topRect);
    final topCutout = Path()..addOval(Rect.fromCircle(center: topCenter, radius: cutoutR));
    final leftPath = Path()..addOval(Rect.fromCircle(center: leftCenter, radius: r));
    final leftCutout = Path()..addOval(Rect.fromCircle(center: leftCenter, radius: cutoutR));
    final rightPath = Path()..addOval(Rect.fromCircle(center: rightCenter, radius: r));

    // 1. Top circle: Gemini 4-color gradient mesh (base periwinkle-blue + soft color glows)
    canvas.save();
    canvas.clipPath(topPath);

    final basePaint = Paint()
      ..isAntiAlias = true
      ..shader = const LinearGradient(
        begin: Alignment(-0.43, 0.34),
        end: Alignment(0.61, -0.54),
        colors: [
          Color(0xFF4893FC),
          Color(0xFF4893FC),
          Color(0xFF969DFF),
          Color(0xFFBD99FE),
        ],
        stops: [0.0, 0.27, 0.777, 1.0],
      ).createShader(topRect);
    canvas.drawRect(topRect, basePaint);

    void drawGlow(Offset center, double radius, Color color, double alpha) {
      final rect = Rect.fromCircle(center: center, radius: radius);
      final paint = Paint()
        ..isAntiAlias = true
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha),
            color.withValues(alpha: alpha * 0.45),
            color.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect);
      canvas.drawCircle(center, radius, paint);
    }

    // Exact color zones derived from Google's OrchestratorIcon mesh:
    drawGlow(const Offset(10.8, 3.2), 5.6, const Color(0xFFFC413D), 0.96); // Red top-left
    drawGlow(const Offset(7.2, 7.6), 4.6, const Color(0xFFFBBC04), 0.95); // Yellow left
    drawGlow(const Offset(7.8, 8.6), 3.2, const Color(0xFFFFEE48), 0.78); // Bright yellow core
    drawGlow(const Offset(9.2, 11.8), 5.0, const Color(0xFF00B95C), 0.95); // Green bottom-left
    drawGlow(const Offset(15.6, 7.6), 5.6, const Color(0xFF3186FF), 0.95); // Vivid blue right
    drawGlow(const Offset(13.6, 4.4), 3.8, const Color(0xFF749BFF), 0.55); // Soft periwinkle highlight
    canvas.restore();

    // 2. Bottom-left circle: Claude terracotta (#D97757) masked by top cutout
    final maskedLeft = Path.combine(PathOperation.difference, leftPath, topCutout);
    canvas.drawPath(
      maskedLeft,
      Paint()
        ..color = const Color(0xFFD97757)
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );

    // 3. Bottom-right circle: GPT emerald (#10A37F) masked by top & bottom-left cutouts
    final maskedRight = Path.combine(
      PathOperation.difference,
      Path.combine(PathOperation.difference, rightPath, topCutout),
      leftCutout,
    );
    canvas.drawPath(
      maskedRight,
      Paint()
        ..color = const Color(0xFF10A37F)
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GeminiIconPainter extends CustomPainter {
  const _GeminiIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;
    final r = math.min(w, h) * 0.48;

    // 4-point concave Gemini star path
    final path = Path()
      ..moveTo(cx, cy - r)
      ..quadraticBezierTo(cx, cy, cx + r, cy)
      ..quadraticBezierTo(cx, cy, cx, cy + r)
      ..quadraticBezierTo(cx, cy, cx - r, cy)
      ..quadraticBezierTo(cx, cy, cx, cy - r)
      ..close();

    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: r);
    final shader = const SweepGradient(
      startAngle: -math.pi / 2,
      endAngle: math.pi * 1.5,
      colors: [
        Color(0xFFEA4335), // Google Red (top)
        Color(0xFF4285F4), // Google Blue (right)
        Color(0xFF34A853), // Google Green (bottom)
        Color(0xFFFBBC04), // Google Yellow (left)
        Color(0xFFEA4335),
      ],
      stops: [0.0, 0.28, 0.54, 0.78, 1.0],
    ).createShader(rect);

    final paint = Paint()
      ..shader = shader
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ClaudeIconPainter extends CustomPainter {
  const _ClaudeIconPainter();

  /// Official Anthropic Claude sunburst path (100x100 viewBox).
  static final Path _claudePath = _buildClaudePath();

  static Path _buildClaudePath() {
    return Path()
      ..moveTo(19.60, 66.50)
      ..lineTo(39.30, 55.50)
      ..lineTo(39.60, 54.50)
      ..lineTo(39.30, 54.00)
      ..lineTo(38.30, 54.00)
      ..lineTo(35.00, 53.80)
      ..lineTo(23.80, 53.50)
      ..lineTo(14.00, 53.00)
      ..lineTo(4.50, 52.50)
      ..lineTo(2.10, 52.00)
      ..lineTo(0.00, 49.00)
      ..lineTo(0.20, 47.50)
      ..lineTo(2.20, 46.20)
      ..lineTo(5.10, 46.40)
      ..lineTo(11.40, 46.90)
      ..lineTo(20.90, 47.50)
      ..lineTo(27.80, 47.90)
      ..lineTo(38.00, 49.10)
      ..lineTo(39.60, 49.10)
      ..lineTo(39.80, 48.40)
      ..lineTo(39.30, 48.00)
      ..lineTo(38.90, 47.60)
      ..lineTo(29.00, 41.00)
      ..lineTo(18.40, 34.00)
      ..lineTo(12.80, 29.90)
      ..lineTo(9.80, 27.90)
      ..lineTo(8.30, 25.90)
      ..lineTo(7.70, 21.70)
      ..lineTo(10.40, 18.70)
      ..lineTo(14.10, 19.00)
      ..lineTo(15.00, 19.20)
      ..lineTo(18.70, 22.10)
      ..lineTo(26.70, 28.20)
      ..lineTo(37.00, 36.00)
      ..lineTo(38.50, 37.20)
      ..lineTo(39.10, 36.80)
      ..lineTo(39.20, 36.50)
      ..lineTo(38.50, 35.40)
      ..lineTo(33.00, 25.00)
      ..lineTo(27.00, 14.60)
      ..lineTo(24.30, 10.30)
      ..lineTo(23.60, 7.70)
      ..cubicTo(23.30, 6.70, 23.20, 5.70, 23.20, 4.70)
      ..lineTo(26.20, 0.50)
      ..lineTo(28.00, 0.00)
      ..lineTo(32.20, 0.60)
      ..lineTo(33.80, 2.00)
      ..lineTo(36.40, 8.00)
      ..lineTo(40.50, 17.30)
      ..lineTo(47.00, 29.90)
      ..lineTo(49.00, 33.70)
      ..lineTo(50.00, 37.10)
      ..lineTo(50.30, 38.10)
      ..lineTo(51.00, 38.10)
      ..lineTo(51.00, 37.60)
      ..lineTo(51.50, 30.40)
      ..lineTo(52.50, 21.70)
      ..lineTo(53.50, 10.50)
      ..lineTo(53.80, 7.30)
      ..lineTo(55.40, 3.50)
      ..lineTo(58.40, 1.50)
      ..lineTo(61.00, 2.60)
      ..lineTo(63.00, 5.50)
      ..lineTo(62.70, 7.30)
      ..lineTo(61.60, 15.00)
      ..lineTo(59.00, 27.10)
      ..lineTo(57.50, 35.30)
      ..lineTo(58.40, 35.30)
      ..lineTo(59.40, 34.20)
      ..lineTo(63.50, 28.80)
      ..lineTo(70.40, 20.20)
      ..lineTo(73.40, 16.70)
      ..lineTo(77.00, 13.00)
      ..lineTo(79.30, 11.20)
      ..lineTo(83.60, 11.20)
      ..lineTo(86.70, 15.90)
      ..lineTo(85.30, 20.80)
      ..lineTo(80.90, 26.40)
      ..lineTo(77.20, 31.10)
      ..lineTo(71.90, 38.20)
      ..lineTo(68.70, 43.90)
      ..lineTo(69.00, 44.30)
      ..lineTo(69.70, 44.30)
      ..lineTo(81.70, 41.70)
      ..lineTo(88.10, 40.60)
      ..lineTo(95.70, 39.30)
      ..lineTo(99.20, 40.90)
      ..lineTo(99.60, 42.50)
      ..lineTo(98.20, 45.90)
      ..lineTo(90.00, 47.90)
      ..lineTo(80.40, 49.90)
      ..lineTo(66.10, 53.20)
      ..lineTo(65.90, 53.30)
      ..lineTo(66.10, 53.60)
      ..lineTo(72.50, 54.20)
      ..lineTo(75.30, 54.40)
      ..lineTo(82.10, 54.40)
      ..lineTo(94.70, 55.40)
      ..lineTo(98.00, 57.40)
      ..lineTo(99.90, 60.10)
      ..lineTo(99.60, 62.10)
      ..lineTo(94.50, 64.70)
      ..lineTo(87.70, 63.10)
      ..lineTo(71.70, 59.30)
      ..lineTo(66.30, 58.00)
      ..lineTo(65.50, 58.00)
      ..lineTo(65.50, 58.40)
      ..lineTo(70.10, 62.90)
      ..lineTo(78.40, 70.40)
      ..lineTo(89.00, 80.10)
      ..lineTo(89.50, 82.50)
      ..lineTo(88.20, 84.50)
      ..lineTo(86.80, 84.30)
      ..lineTo(77.60, 77.30)
      ..lineTo(74.00, 74.30)
      ..lineTo(66.00, 67.50)
      ..lineTo(65.50, 67.50)
      ..lineTo(65.50, 68.20)
      ..lineTo(67.30, 70.90)
      ..lineTo(77.10, 85.60)
      ..lineTo(77.60, 90.10)
      ..lineTo(76.90, 91.50)
      ..lineTo(74.30, 92.50)
      ..lineTo(71.60, 91.90)
      ..lineTo(65.80, 83.90)
      ..lineTo(59.80, 74.90)
      ..lineTo(55.10, 66.70)
      ..lineTo(54.60, 67.10)
      ..lineTo(51.70, 97.30)
      ..lineTo(50.40, 98.80)
      ..lineTo(47.40, 100.00)
      ..lineTo(44.90, 98.00)
      ..lineTo(43.50, 95.00)
      ..lineTo(44.90, 88.80)
      ..lineTo(46.50, 80.80)
      ..lineTo(47.80, 74.40)
      ..lineTo(49.00, 66.50)
      ..lineTo(49.70, 63.90)
      ..lineTo(49.70, 63.70)
      ..lineTo(49.00, 63.70)
      ..lineTo(43.00, 72.00)
      ..lineTo(34.00, 84.30)
      ..lineTo(26.80, 91.90)
      ..lineTo(25.10, 92.60)
      ..lineTo(22.10, 91.10)
      ..lineTo(22.40, 88.30)
      ..lineTo(24.00, 86.00)
      ..lineTo(34.00, 73.20)
      ..lineTo(40.00, 65.30)
      ..lineTo(44.00, 60.70)
      ..lineTo(43.90, 60.20)
      ..lineTo(43.60, 60.20)
      ..lineTo(17.20, 77.40)
      ..lineTo(12.50, 78.00)
      ..lineTo(10.50, 76.00)
      ..lineTo(10.70, 73.00)
      ..lineTo(11.70, 72.00)
      ..lineTo(19.70, 66.50)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final dim = math.min(size.width, size.height);
    final s = dim / 100.0;
    final dx = (size.width - dim) / 2.0;
    final dy = (size.height - dim) / 2.0;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(s, s);
    canvas.drawPath(
      _claudePath,
      Paint()
        ..color = const Color(0xFFD97757)
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GptIconPainter extends CustomPainter {
  const _GptIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = math.min(size.width, size.height) * 0.25;
    final orbit = math.min(size.width, size.height) * 0.20;
    final paint = Paint()
      ..color = const Color(0xFF10A37F)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, size.width * 0.10)
      ..isAntiAlias = true;

    for (var i = 0; i < 6; i++) {
      final angle = i * math.pi / 3;
      canvas.drawCircle(
        Offset(cx + orbit * math.cos(angle), cy + orbit * math.sin(angle)),
        r,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Editorial turn header for assistant turns in bubble-less Warm Editorial mode.
/// Renders the actual turn model's official brand vector icon (Gemini / Claude / GPT)
/// paired with its formatted display name for clear speaker separation.
class EditorialAiTurnHeader extends StatelessWidget {
  final String modelId;
  final List<OfficialModelOption> catalog;

  const EditorialAiTurnHeader({
    super.key,
    required this.modelId,
    this.catalog = const <OfficialModelOption>[],
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.surfaces;
    final cleanId = modelId.trim();
    final brand = cleanId.isNotEmpty ? inferModelBrand(cleanId, catalog) : 'other';
    final isOrch = cleanId.isNotEmpty && isOrchestratorModel(cleanId, catalog);
    final displayName = cleanId.isNotEmpty
        ? formatModelDisplayName(cleanId, catalog)
        : 'AI';

    return Padding(
      key: const ValueKey('editorial_ai_turn_header'),
      padding: const EdgeInsets.only(top: 2, bottom: 10),
      child: Row(
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: tokens.elevatedBg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: tokens.hairlineStrong, width: 0.8),
            ),
            alignment: Alignment.center,
            child: ModelBrandIcon(
              brand: brand,
              size: 14,
              isOrchestrator: isOrch,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
