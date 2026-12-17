import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Opt-in: animations stop while the window or app cannot be seen. Off
/// unless built with `--dart-define=STILL_WHEN_HIDDEN=true`.
const stillWhenHiddenEnabled = bool.fromEnvironment('STILL_WHEN_HIDDEN');

/// Stops every animation below it while the app cannot be seen: its window
/// hidden in the tray or minimized, or the app in the background. A
/// connection that takes minutes would otherwise keep the connecting arc
/// turning, and the GPU drawing it, for a window nobody looks at.
class StillWhenHidden extends StatefulWidget {
  const StillWhenHidden({
    super.key,
    required this.child,
    this.enabled = stillWhenHiddenEnabled,
  });

  final Widget child;

  /// Off by default; see [stillWhenHiddenEnabled].
  final bool enabled;

  @override
  State<StillWhenHidden> createState() => _StillWhenHiddenState();
}

class _StillWhenHiddenState extends State<StillWhenHidden> {
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    if (widget.enabled) {
      _lifecycle = AppLifecycleListener(
        onStateChange: (_) {
          if (mounted) setState(() {});
        },
      );
    }
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    // Inactive is still on screen: a window without the focus.
    final seen = switch (SchedulerBinding.instance.lifecycleState) {
      AppLifecycleState.hidden ||
      AppLifecycleState.paused ||
      AppLifecycleState.detached => false,
      _ => true,
    };
    return TickerMode(enabled: seen, child: widget.child);
  }
}
