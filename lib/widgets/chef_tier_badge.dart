import 'package:flutter/material.dart';

class ChefTierBadge extends StatelessWidget {
  final bool isSuperChef;
  final bool compact;

  const ChefTierBadge({
    super.key,
    required this.isSuperChef,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isSuperChef ? const Color(0xFF6B21A8) : const Color(0xFFD97706);
    final borderColor = isSuperChef ? const Color(0xFFFACC15) : const Color(0xFFFDE68A);
    final fgColor = isSuperChef ? const Color(0xFFFACC15) : Colors.white;
    final label = isSuperChef ? 'SUPER CHEF' : 'CHEF';
    final icon = isSuperChef ? Icons.stars : Icons.verified;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 8,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(compact ? 10 : 16),
        border: Border.all(color: borderColor, width: compact ? 1.0 : 1.2),
        boxShadow: [
          BoxShadow(
            color: bgColor.withValues(alpha: 0.45),
            blurRadius: compact ? 4 : 6,
            offset: compact ? Offset.zero : const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: fgColor, size: compact ? 10 : 12),
          SizedBox(width: compact ? 3 : 4),
          Text(
            label,
            style: TextStyle(
              color: fgColor,
              fontSize: compact ? 9 : 9.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}
