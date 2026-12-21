import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/whatsapp_channel.dart';

const _whatsappGreen = Color(0xFF1F8F4E);

/// Critical alerts on WhatsApp. Hidden while the server can't send them.
class WhatsappChannelCard extends ConsumerStatefulWidget {
  const WhatsappChannelCard({super.key});

  @override
  ConsumerState<WhatsappChannelCard> createState() =>
      _WhatsappChannelCardState();
}

class _WhatsappChannelCardState extends ConsumerState<WhatsappChannelCard> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _busy = false;
  bool _editing = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(
    Future<void> Function(WhatsappChannelApi api) action,
  ) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(ref.read(whatsappChannelApiProvider));
      ref.invalidate(whatsappChannelProvider);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final channel = ref.watch(whatsappChannelProvider);
    return channel.maybeWhen(
      data: (c) => c.available ? _card(c) : const SizedBox.shrink(),
      orElse: () => const SizedBox.shrink(),
    );
  }

  Widget _card(WhatsappChannel c) {
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _whatsappGreen.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.chat_rounded, color: _whatsappGreen),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Alertas no WhatsApp',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
              if (c.verified && !_editing)
                Switch(
                  value: c.enabled,
                  activeThumbColor: _whatsappGreen,
                  onChanged: _busy
                      ? null
                      : (v) => _run((api) => api.setEnabled(v)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Só o que precisa de você agora: irrigação que falhou, sensor offline, solo seco e bateria fraca.',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
          ),
          const SizedBox(height: 12),
          if (c.verified && !_editing) ..._verified(c),
          if (!c.verified && c.codePending && !_editing) ..._askCode(c),
          if ((!c.verified && !c.codePending) || _editing) ..._askPhone(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
        ],
      ),
    );
  }

  List<Widget> _verified(WhatsappChannel c) => [
    Text('Número: ${c.phone ?? ''}'),
    Row(
      children: [
        TextButton(
          onPressed: _busy ? null : () => setState(() => _editing = true),
          child: const Text('Trocar número'),
        ),
        TextButton(
          onPressed: _busy ? null : () => _run((api) => api.remove()),
          child: const Text('Remover', style: TextStyle(color: Colors.red)),
        ),
      ],
    ),
  ];

  List<Widget> _askPhone() => [
    TextField(
      controller: _phone,
      keyboardType: TextInputType.phone,
      decoration: const InputDecoration(
        labelText: 'Seu WhatsApp com DDD',
        hintText: '(11) 99999-8888',
        border: OutlineInputBorder(),
      ),
    ),
    const SizedBox(height: 8),
    Row(
      children: [
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: _whatsappGreen),
          onPressed: _busy
              ? null
              : () => _run((api) async {
                  await api.sendCode(_phone.text);
                  if (mounted) setState(() => _editing = false);
                }),
          child: const Text('Enviar código'),
        ),
        if (_editing)
          TextButton(
            onPressed: () => setState(() => _editing = false),
            child: const Text('Cancelar'),
          ),
      ],
    ),
  ];

  List<Widget> _askCode(WhatsappChannel c) => [
    Text('Enviamos um código de 6 dígitos para ${c.phone ?? 'seu WhatsApp'}.'),
    const SizedBox(height: 8),
    TextField(
      controller: _code,
      keyboardType: TextInputType.number,
      maxLength: 6,
      decoration: const InputDecoration(
        labelText: 'Código',
        border: OutlineInputBorder(),
      ),
    ),
    Row(
      children: [
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: _whatsappGreen),
          onPressed: _busy
              ? null
              : () => _run((api) => api.confirm(_code.text)),
          child: const Text('Confirmar'),
        ),
        TextButton(
          onPressed: _busy ? null : () => setState(() => _editing = true),
          child: const Text('Outro número'),
        ),
      ],
    ),
  ];
}
