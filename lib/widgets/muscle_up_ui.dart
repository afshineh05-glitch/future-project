import 'package:flutter/material.dart';
import 'package:future_project/theme/app_theme.dart';
import 'package:future_project/theme/muscle_up_motion.dart';

/// Shared presentation primitives for the locked cinematic MuscleUp identity.
class MuscleUpScreenBackground extends StatelessWidget {
  const MuscleUpScreenBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: RadialGradient(
        center: Alignment(0.78, -0.82),
        radius: 1.45,
        colors: <Color>[
          Color(0x262B2418),
          AppTheme.background,
          Color(0xFF050505),
        ],
      ),
    ),
    child: child,
  );
}

class MuscleUpSectionHeading extends StatelessWidget {
  const MuscleUpSectionHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            if (subtitle case final subtitle?) ...<Widget>[
              const SizedBox(height: 5),
              Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ],
        ),
      ),
      ?trailing,
    ],
  );
}

class MuscleUpPremiumCard extends StatelessWidget {
  const MuscleUpPremiumCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.onTap,
    this.highlighted = false,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[AppTheme.elevatedSurface, AppTheme.surface],
        ),
        borderRadius: BorderRadius.circular(22),
        border: highlighted
            ? Border.all(color: AppTheme.deepGold.withValues(alpha: .72))
            : null,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: highlighted
                ? AppTheme.goldGlow.withValues(alpha: .10)
                : Colors.black.withValues(alpha: .34),
            blurRadius: highlighted ? 22 : 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
    if (onTap == null) return content;
    return MuscleUpPressable(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: content,
        ),
      ),
    );
  }
}

class MuscleUpGoldIcon extends StatelessWidget {
  const MuscleUpGoldIcon({super.key, required this.icon, this.size = 46});
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: AppTheme.goldSurface.withValues(alpha: .72),
      borderRadius: BorderRadius.circular(size * .31),
      boxShadow: <BoxShadow>[
        BoxShadow(
          color: AppTheme.goldGlow.withValues(alpha: .10),
          blurRadius: 14,
        ),
      ],
    ),
    child: Icon(icon, color: AppTheme.metallicGold, size: size * .52),
  );
}

class MuscleUpPrimaryButton extends StatelessWidget {
  const MuscleUpPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onPressed == null ? .48 : 1,
    child: MuscleUpPressable(
      enabled: onPressed != null,
      child: GestureDetector(
        onTap: onPressed,
        behavior: HitTestBehavior.opaque,
        child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: <Color>[AppTheme.goldSurface, Color(0xFF17130C)],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.deepGold),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: AppTheme.goldGlow.withValues(alpha: .13),
                blurRadius: 18,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (icon case final icon?) ...<Widget>[
                Icon(icon, color: AppTheme.brightGold, size: 20),
                const SizedBox(width: 9),
              ],
              Text(
                label,
                style: const TextStyle(
                  color: AppTheme.brightGold,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class MuscleUpSubtleDivider extends StatelessWidget {
  const MuscleUpSubtleDivider({super.key});

  @override
  Widget build(BuildContext context) => Container(
    height: 1,
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        colors: <Color>[
          Colors.transparent,
          AppTheme.subtleBorder,
          Colors.transparent,
        ],
      ),
    ),
  );
}
