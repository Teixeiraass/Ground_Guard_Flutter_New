import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../controllers/presentation/providers/controllers_provider.dart';
import '../../devices/presentation/providers/devices_provider.dart';
import '../data/sharing_api.dart';

/// Asks for an invite code and joins the property it was made for.
Future<void> showJoinPropertySheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _JoinPropertySheet(),
  );
}

class _JoinPropertySheet extends ConsumerStatefulWidget {
  const _JoinPropertySheet();

  @override
  ConsumerState<_JoinPropertySheet> createState() => _JoinPropertySheetState();
}

class _JoinPropertySheetState extends ConsumerState<_JoinPropertySheet> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final code = _code.text.trim();
    if (code.replaceAll(RegExp(r'[\s-]'), '').length != 8) {
      setState(
        () => _error = 'O código tem 8 letras e números, como ABCD-EFGH.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final name = await ref.read(sharingApiProvider).accept(code);
      await ref.read(controllersProvider.notifier).fetchControllers();
      await ref.read(devicesProvider.notifier).fetchDevices();
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Agora você tem acesso a "$name".')),
      );
    } catch (e) {
      setState(() {
        _busy = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Entrar em uma propriedade',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            'Digite o código que o dono da propriedade te enviou.',
            style: TextStyle(color: Colors.grey.shade700),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _code,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            maxLength: 9,
            style: const TextStyle(fontSize: 22, letterSpacing: 3),
            decoration: InputDecoration(
              hintText: 'ABCD-EFGH',
              errorText: _error,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => _join(),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF173518),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: _busy ? null : _join,
              child: _busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Entrar'),
            ),
          ),
        ],
      ),
    );
  }
}
