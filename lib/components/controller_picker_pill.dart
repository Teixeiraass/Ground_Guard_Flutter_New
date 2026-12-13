import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/routes/app_routes.dart';
import '../core/theme/app_colors.dart';
import '../features/controllers/data/models/controller_device_model.dart';
import '../features/controllers/presentation/providers/controllers_provider.dart';

/// Frosted pill showing the selected controller; tapping it opens a sheet to
/// switch. [dark] is for camera/map backgrounds where white text reads better.
class ControllerPickerPill extends ConsumerWidget {
  final String label;
  final bool dark;
  final VoidCallback? onChanged;

  const ControllerPickerPill({
    super.key,
    this.label = 'CONTROLADORA',
    this.dark = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedControllerProvider);
    final controllers = ref.watch(controllersProvider).valueOrNull ?? const [];
    final hasControllers = controllers.isNotEmpty;

    final fg = dark ? Colors.white : AppColors.primary;
    final muted = dark ? Colors.white70 : AppColors.outline;

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Material(
          color: dark
              ? Colors.black.withValues(alpha: 0.35)
              : Colors.white.withValues(alpha: 0.92),
          child: InkWell(
            onTap: hasControllers
                ? () => _openPicker(context, ref, controllers, selected)
                : () => Navigator.pushNamed(
                    context,
                    AppRoutes.addControllerBluetooth,
                  ),
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: dark
                      ? Colors.white.withValues(alpha: 0.18)
                      : Colors.black.withValues(alpha: 0.04),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: dark
                          ? Colors.white.withValues(alpha: 0.15)
                          : AppColors.mintAccent.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.developer_board_rounded,
                      size: 20,
                      color: fg,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 0.8,
                            fontWeight: FontWeight.w700,
                            color: muted,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          hasControllers
                              ? (selected?.name ?? 'Selecionar')
                              : 'Cadastrar controladora',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: fg,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    hasControllers
                        ? Icons.unfold_more_rounded
                        : Icons.add_rounded,
                    size: 20,
                    color: muted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openPicker(
    BuildContext context,
    WidgetRef ref,
    List<ControllerDeviceModel> controllers,
    ControllerDeviceModel? selected,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainer,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 16, 8, 8),
                child: Text(
                  'Escolha a controladora',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1D3520),
                  ),
                ),
              ),
              for (final c in controllers)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  selected: c.uuid == selected?.uuid,
                  selectedTileColor: AppColors.mintAccent.withValues(
                    alpha: 0.35,
                  ),
                  leading: Icon(
                    Icons.circle,
                    size: 12,
                    color: c.isOnline ? AppColors.success : AppColors.outline,
                  ),
                  title: Text(
                    c.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1D3520),
                    ),
                  ),
                  subtitle: Text(c.isOnline ? 'Online' : 'Offline'),
                  trailing: c.uuid == selected?.uuid
                      ? const Icon(
                          Icons.check_rounded,
                          color: AppColors.primary,
                        )
                      : null,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    if (c.uuid != selected?.uuid) {
                      ref.read(selectedControllerProvider.notifier).state = c;
                      onChanged?.call();
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
