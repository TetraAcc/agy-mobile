import 'dart:math' as math;

import 'package:flutter/material.dart';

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

  @override
  Widget build(BuildContext context) {
    final normalized = brand.trim().toLowerCase();
    Widget iconWidget;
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
      case 'orchestrator':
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

    if (!isOrchestrator) {
      return SizedBox(width: size, height: size, child: Center(child: iconWidget));
    }
    return SizedBox(
      width: size + 2,
      height: size + 2,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Center(child: iconWidget),
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: 5.5,
              height: 5.5,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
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

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final outerR = math.min(size.width, size.height) * 0.46;
    final innerR = outerR * 0.18;

    final paint = Paint()
      ..color = const Color(0xFFD97757)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(1.3, size.width * 0.115)
      ..isAntiAlias = true;

    const rays = 10;
    for (var i = 0; i < rays; i++) {
      final angle = (i * 2 * math.pi / rays) - math.pi / 2;
      final rLen = (i % 2 == 0) ? outerR : outerR * 0.82;
      canvas.drawLine(
        Offset(cx + innerR * math.cos(angle), cy + innerR * math.sin(angle)),
        Offset(cx + rLen * math.cos(angle), cy + rLen * math.sin(angle)),
        paint,
      );
    }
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
