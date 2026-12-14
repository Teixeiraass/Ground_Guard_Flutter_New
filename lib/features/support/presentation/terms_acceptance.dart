import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/routes/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import 'providers/support_provider.dart';

bool _checking = false;

/// Asks the user to accept the current terms when the API says they haven't
/// accepted this version yet (first login or a new version was published).
/// Failures are silent: the check runs again on the next app start.
Future<void> ensureTermsAccepted(BuildContext context, WidgetRef ref) async {
  if (_checking) return;
  _checking = true;
  try {
    final status = await ref.read(supportRepositoryProvider).getTermsStatus();
    final doc = status.document;
    if (!status.needsAcceptance || doc == null || !context.mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => PopScope(
        canPop: false,
        child: _TermsSheet(
          uuid: doc['uuid'] as String,
          title: doc['title'] as String? ?? 'Termos de uso',
          version: doc['version'] as String? ?? '',
        ),
      ),
    );
  } catch (_) {
    // Network hiccup: don't block the app, try again next time.
  } finally {
    _checking = false;
  }
}

class _TermsSheet extends ConsumerStatefulWidget {
  final String uuid;
  final String title;
  final String version;

  const _TermsSheet({
    required this.uuid,
    required this.title,
    required this.version,
  });

  @override
  ConsumerState<_TermsSheet> createState() => _TermsSheetState();
}

class _TermsSheetState extends ConsumerState<_TermsSheet> {
  bool _agreed = false;
  bool _saving = false;
  String? _error;

  Future<void> _accept() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(supportRepositoryProvider)
          .acceptLegalDocument(widget.uuid);
      ref.invalidate(termsStatusProvider);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Não foi possível registrar o aceite. Tente de novo.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.mintAccent.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.gavel_rounded, color: AppColors.primary),
            ),
            const SizedBox(height: 16),
            Text(
              widget.title,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              widget.version.isEmpty
                  ? 'Para continuar usando o Ground Guard, leia e aceite os termos de uso.'
                  : 'Os termos de uso foram atualizados (versão ${widget.version}). '
                        'Para continuar usando o Ground Guard, leia e aceite.',
              style: const TextStyle(
                fontSize: 14,
                height: 1.4,
                color: AppColors.outline,
              ),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () =>
                  Navigator.pushNamed(context, AppRoutes.termsAndServices),
              icon: const Icon(Icons.description_outlined),
              label: const Text('Ler os termos completos'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
                padding: EdgeInsets.zero,
              ),
            ),
            const SizedBox(height: 4),
            CheckboxListTile(
              value: _agreed,
              onChanged: _saving
                  ? null
                  : (v) => setState(() => _agreed = v ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: AppColors.primary,
              title: const Text(
                'Li e aceito os termos de uso',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.error),
                ),
              ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _agreed && !_saving ? _accept : null,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: const Size.fromHeight(54),
                shape: const StadiumBorder(),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Aceitar e continuar',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
            ),
            Center(
              child: TextButton(
                onPressed: _saving
                    ? null
                    : () {
                        Navigator.pop(context);
                        ref.read(authProvider.notifier).logout();
                      },
                child: const Text(
                  'Não aceito, sair da conta',
                  style: TextStyle(color: AppColors.outline),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
