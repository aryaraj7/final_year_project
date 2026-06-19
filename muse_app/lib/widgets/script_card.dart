import 'package:flutter/material.dart';
import '../models/script_model.dart';
import '../theme/app_theme.dart';
import 'stat_card.dart';

class ScriptCard extends StatelessWidget {
  final ScriptModel script;
  final VoidCallback? onTap;
  final bool selectable;
  final bool isSelected;
  final VoidCallback? onToggleSelect;

  const ScriptCard({
    super.key,
    required this.script,
    this.onTap,
    this.selectable = false,
    this.isSelected = false,
    this.onToggleSelect,
  });

  Color get _statusColor {
    switch (script.status) {
      case ScriptStatus.unassigned:
        return AppColors.warning;
      case ScriptStatus.assigned:
        return AppColors.info;
      case ScriptStatus.evaluated:
        return AppColors.success;
    }
  }

  Color get _statusSurface {
    switch (script.status) {
      case ScriptStatus.unassigned:
        return AppColors.warningSurface;
      case ScriptStatus.assigned:
        return AppColors.infoSurface;
      case ScriptStatus.evaluated:
        return AppColors.successSurface;
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: selectable ? onToggleSelect : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primarySurface : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.border,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            if (selectable)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.primary
                          : AppColors.textHint,
                      width: 2,
                    ),
                  ),
                  child: isSelected
                      ? const Icon(Icons.check, size: 14, color: Colors.white)
                      : null,
                ),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          script.subjectName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      StatusBadge(
                        label: script.statusLabel,
                        color: _statusColor,
                        surface: _statusSurface,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.tag, size: 12,
                          color: AppColors.textHint),
                      const SizedBox(width: 4),
                      Text(
                        'ID: ${script.maskingId.substring(0, 8).toUpperCase()}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                          fontFamily: 'monospace',
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Icon(Icons.book_outlined, size: 12,
                          color: AppColors.textHint),
                      const SizedBox(width: 4),
                      Text(
                        script.subjectCode,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  if (script.status == ScriptStatus.evaluated &&
                      script.totalMarks != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.grade_outlined, size: 12,
                            color: AppColors.success),
                        const SizedBox(width: 4),
                        Text(
                          'Total: ${script.totalMarks} marks',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.success,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (script.evaluatorName != null &&
                      script.status != ScriptStatus.unassigned) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.person_outlined, size: 12,
                            color: AppColors.textHint),
                        const SizedBox(width: 4),
                        Text(
                          script.evaluatorName!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (!selectable)
              const Icon(Icons.chevron_right,
                  color: AppColors.textHint, size: 20),
          ],
        ),
      ),
    );
  }
}
