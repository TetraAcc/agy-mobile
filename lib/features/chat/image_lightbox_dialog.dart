import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/app_colors.dart';

/// Opens an immersive full-screen image lightbox with optional [heroTag],
/// pinch-to-zoom, tap-outside dismiss, and vertical swipe-down-to-dismiss
/// spring physics when at 1x zoom.
Future<void> showImmersiveImageLightbox(
  BuildContext context, {
  required String imageUrl,
  required String title,
  Map<String, String>? headers,
  Object? heroTag,
  VoidCallback? onOpenExternal,
}) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (ctx, animation, secondaryAnimation) {
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: _ImmersiveImageLightboxPage(
            imageUrl: imageUrl,
            title: title,
            headers: headers,
            heroTag: heroTag,
            onOpenExternal: onOpenExternal,
          ),
        );
      },
    ),
  );
}

class _ImmersiveImageLightboxPage extends StatefulWidget {
  final String imageUrl;
  final String title;
  final Map<String, String>? headers;
  final Object? heroTag;
  final VoidCallback? onOpenExternal;

  const _ImmersiveImageLightboxPage({
    required this.imageUrl,
    required this.title,
    this.headers,
    this.heroTag,
    this.onOpenExternal,
  });

  @override
  State<_ImmersiveImageLightboxPage> createState() =>
      _ImmersiveImageLightboxPageState();
}

class _ImmersiveImageLightboxPageState
    extends State<_ImmersiveImageLightboxPage> {
  final TransformationController _transformCtrl = TransformationController();
  double _dragDy = 0.0;
  bool _dragging = false;

  bool get _isAtBaseZoom {
    final scale = _transformCtrl.value.getMaxScaleOnAxis();
    return scale <= 1.04;
  }

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  void _handleVerticalDragStart(DragStartDetails details) {
    if (!_isAtBaseZoom) return;
    setState(() => _dragging = true);
  }

  void _handleVerticalDragUpdate(DragUpdateDetails details) {
    if (!_dragging) return;
    setState(() {
      // Allow downward pull freely, slight upward resistance.
      final next = _dragDy + details.delta.dy;
      _dragDy = next < 0 ? next * 0.28 : next;
    });
  }

  void _handleVerticalDragEnd(DragEndDetails details) {
    if (!_dragging) return;
    final velocity = details.primaryVelocity ?? 0.0;
    if (_dragDy > 76 || velocity > 480) {
      HapticFeedback.selectionClick();
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _dragging = false;
      _dragDy = 0.0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pullProgress = (_dragDy.abs() / 280.0).clamp(0.0, 1.0);
    final backdropAlpha = (0.88 * (1.0 - pullProgress * 0.65)).clamp(0.18, 0.90);
    final imageScale = (1.0 - pullProgress * 0.22).clamp(0.76, 1.0);

    Widget img = Image.network(
      widget.imageUrl,
      headers: widget.headers,
      fit: BoxFit.contain,
    );
    if (widget.heroTag != null) {
      img = Hero(tag: widget.heroTag!, child: img);
    }

    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: backdropAlpha),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Tap outside backdrop to dismiss
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).pop(),
            onVerticalDragStart: _handleVerticalDragStart,
            onVerticalDragUpdate: _handleVerticalDragUpdate,
            onVerticalDragEnd: _handleVerticalDragEnd,
            child: AnimatedContainer(
              duration: _dragging
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: Curves.easeOutBack,
              transform: Matrix4.identity()
                ..translateByDouble(0.0, _dragDy, 0.0, 1.0)
                ..scaleByDouble(imageScale, imageScale, 1.0, 1.0),
              transformAlignment: Alignment.center,
              child: InteractiveViewer(
                transformationController: _transformCtrl,
                panEnabled: true,
                scaleEnabled: true,
                minScale: 0.85,
                maxScale: 4.5,
                child: Center(
                  child: GestureDetector(
                    // Prevent tap on image itself from closing unless desired,
                    // while allowing double-tap to reset/zoom.
                    onTap: () {},
                    onDoubleTap: () {
                      setState(() {
                        if (_isAtBaseZoom) {
                          _transformCtrl.value = Matrix4.identity()
                            ..scaleByDouble(2.0, 2.0, 1.0, 1.0);
                        } else {
                          _transformCtrl.value = Matrix4.identity();
                        }
                      });
                    },
                    child: img,
                  ),
                ),
              ),
            ),
          ),

          // Top floating frosted toolbar
          Positioned(
            top: MediaQuery.paddingOf(context).top + 10,
            left: 14,
            right: 14,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 140),
              opacity: _dragging ? 0.0 : 1.0,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                        decoration: BoxDecoration(
                          color: AppColors.darkCard.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.image_outlined,
                              size: 15,
                              color: Colors.white70,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.darkTextPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (widget.onOpenExternal != null)
                              IconButton(
                                tooltip: context.l10n.chatLightboxOpenNewTab,
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                padding: EdgeInsets.zero,
                                icon: const Icon(
                                  Icons.open_in_new_rounded,
                                  size: 17,
                                  color: Colors.white70,
                                ),
                                onPressed: widget.onOpenExternal,
                              ),
                            IconButton(
                              tooltip: context.l10n.chatLightboxCloseHint,
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              padding: EdgeInsets.zero,
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 19,
                                color: Colors.white,
                              ),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
