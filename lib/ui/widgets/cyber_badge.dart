import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class CyberBadge extends StatelessWidget {
  const CyberBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.monospace = true,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.38), width: 0.85),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11.5, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: monospace
                ? AppTheme.pixel(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                  )
                : AppTheme.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
          ),
        ],
      ),
    );
  }
}
