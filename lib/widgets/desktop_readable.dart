import 'package:flutter/material.dart';

class DesktopReadable extends StatelessWidget {
  final Widget child;
  final double scale;

  const DesktopReadable({super.key, required this.child, this.scale = 1.08});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.size.width < 1000) return child;
    return MediaQuery(
      data: media.copyWith(textScaler: TextScaler.linear(scale)),
      child: child,
    );
  }
}
