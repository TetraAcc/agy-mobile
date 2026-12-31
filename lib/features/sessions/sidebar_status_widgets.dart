import 'package:flutter/material.dart';

import '../../core/config/app_runtime_config.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/surface_tokens.dart';

/// Dialog for renaming a session title with inline validation and async save state.
class RenameSessionDialog extends StatefulWidget {
  final String initialTitle;
  final bool isDark;
  final Future<String?> Function(String nextTitle) onSubmit;

  const RenameSessionDialog({
    super.key,
    required this.initialTitle,
    required this.isDark,
    required this.onSubmit,
  });

  @override
  State<RenameSessionDialog> createState() => _RenameSessionDialogState();
}

class _RenameSessionDialogState extends State<RenameSessionDialog> {
  late final TextEditingController _controller;
  bool _saving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialTitle);
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initialTitle.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final nextTitle = _controller.text.trim();
    if (nextTitle.isEmpty) {
      setState(() => _errorText = context.l10n.sidebarRenameEmptyError);
      return;
    }
    if (nextTitle == widget.initialTitle) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _saving = true;
      _errorText = null;
    });
    final err = await widget.onSubmit(nextTitle);
    if (!mounted) return;
    if (err != null && err.isNotEmpty) {
      setState(() {
        _saving = false;
        _errorText = err;
      });
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.surfaces;
    final l10n = context.l10n;
    return AlertDialog(
      backgroundColor: tokens.elevatedBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        l10n.sidebarRenameTitle,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const ValueKey('rename_session_input'),
            controller: _controller,
            autofocus: true,
            maxLength: 200,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: l10n.sidebarRenameHint,
              errorText: _errorText,
              counterText: '',
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(l10n.commonCancel, style: TextStyle(color: tokens.textSecondary)),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? l10n.sidebarSaving : l10n.commonSave),
        ),
      ],
    );
  }
}

/// Subtle breathing status dot used on project group headers when sessions are running.
class ProjectBreathingDot extends StatefulWidget {
  final Color color;
  final int count;
  final bool? enableAnimations;

  const ProjectBreathingDot({
    super.key,
    required this.color,
    this.count = 1,
    this.enableAnimations,
  });

  @override
  State<ProjectBreathingDot> createState() => _ProjectBreathingDotState();
}

class _ProjectBreathingDotState extends State<ProjectBreathingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
      value: 0.5,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final allow = (widget.enableAnimations ?? AppRuntimeConfig.of(context).enableAmbientAnimations) &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (allow) {
      if (!_controller.isAnimating) {
        _controller.repeat(reverse: true);
      }
    } else {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      _controller.value = 0.5;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: context.l10n.sidebarProjectRunningTooltip(widget.count),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final t = Curves.easeInOut.transform(_controller.value);
              return SizedBox(
                width: 14,
                height: 14,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Transform.scale(
                      scale: 0.75 + 0.50 * t,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: widget.color.withValues(alpha: 0.42 - 0.28 * t),
                        ),
                      ),
                    ),
                    child!,
                  ],
                ),
              );
            },
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color,
                boxShadow: [
                  BoxShadow(
                    color: widget.color.withValues(alpha: 0.45),
                    blurRadius: 4,
                  ),
                ],
              ),
            ),
          ),
          if (widget.count > 1) ...[
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 0.5),
              decoration: BoxDecoration(
                color: widget.color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${widget.count}',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: widget.color,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Pulsing indicator dot for actively running sessions in the sidebar list.
class RunningSessionPulseDot extends StatefulWidget {
  final Color color;
  final bool? enableAnimations;

  const RunningSessionPulseDot({
    super.key,
    required this.color,
    this.enableAnimations,
  });

  @override
  State<RunningSessionPulseDot> createState() => _RunningSessionPulseDotState();
}

class _RunningSessionPulseDotState extends State<RunningSessionPulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnim;
  late final Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
      value: 0.35,
    );
    _scaleAnim = Tween<double>(begin: 1.0, end: 2.1).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
    _fadeAnim = Tween<double>(begin: 0.55, end: 0.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final allow = (widget.enableAnimations ?? AppRuntimeConfig.of(context).enableAmbientAnimations) &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (allow) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      _controller.value = 0.35;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 10,
      height: 10,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ScaleTransition(
            scale: _scaleAnim,
            child: FadeTransition(
              opacity: _fadeAnim,
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color,
                ),
              ),
            ),
          ),
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color,
            ),
          ),
        ],
      ),
    );
  }
}
