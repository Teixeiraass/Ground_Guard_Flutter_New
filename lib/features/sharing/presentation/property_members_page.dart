import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../controllers/data/models/controller_device_model.dart';
import '../data/sharing_api.dart';

const _green = Color(0xFF173518);
const _dark = Color(0xFF1D3520);
const _danger = Color(0xFFBA1A1A);

/// Who else can see or operate a property, and invites to bring people in.
/// Only the owner opens it.
class PropertyMembersPage extends ConsumerWidget {
  final ControllerDeviceModel controller;

  const PropertyMembersPage({super.key, required this.controller});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sharing = ref.watch(propertySharingProvider(controller.uuid));

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7F2),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF4F4EF),
        elevation: 0,
        iconTheme: const IconThemeData(color: _green),
        title: const Text(
          'Pessoas com acesso',
          style: TextStyle(color: _green, fontWeight: FontWeight.bold),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _green,
        foregroundColor: Colors.white,
        onPressed: () => _invite(context, ref),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Convidar'),
      ),
      body: RefreshIndicator(
        onRefresh: () =>
            ref.refresh(propertySharingProvider(controller.uuid).future),
        child: sharing.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(
            padding: const EdgeInsets.all(24),
            children: [Text('Não foi possível carregar: $e')],
          ),
          data: (data) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
            children: [
              Text(
                controller.name,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: _dark,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Convide família, funcionários ou o agrônomo. Cada pessoa usa a própria conta.',
                style: TextStyle(color: Colors.grey.shade700),
              ),
              const SizedBox(height: 20),
              const _SectionTitle('MEMBROS'),
              if (data.members.isEmpty)
                const _EmptyHint(
                  'Ninguém além de você ainda. Toque em Convidar para gerar um código.',
                ),
              ...data.members.map(
                (m) => _MemberTile(controller: controller, member: m),
              ),
              if (data.invites.isNotEmpty) ...[
                const SizedBox(height: 20),
                const _SectionTitle('CONVITES AGUARDANDO'),
                ...data.invites.map(
                  (i) => _InviteTile(controller: controller, invite: i),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _invite(BuildContext context, WidgetRef ref) async {
    final role = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'O que a pessoa poderá fazer?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              for (final role in [PropertyRole.operator, PropertyRole.viewer])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    role == PropertyRole.operator
                        ? Icons.water_drop_rounded
                        : Icons.visibility_rounded,
                    color: _green,
                  ),
                  title: Text(PropertyRole.label(role)),
                  subtitle: Text(PropertyRole.describe(role)),
                  onTap: () => Navigator.pop(context, role),
                ),
            ],
          ),
        ),
      ),
    );
    if (role == null || !context.mounted) return;

    try {
      final invite = await ref
          .read(sharingApiProvider)
          .createInvite(controller.uuid, role);
      ref.invalidate(propertySharingProvider(controller.uuid));
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => _InviteCodeDialog(
          code: invite.code ?? '',
          role: role,
          propertyName: controller.name,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}

class _InviteCodeDialog extends StatelessWidget {
  final String code;
  final String role;
  final String propertyName;

  const _InviteCodeDialog({
    required this.code,
    required this.role,
    required this.propertyName,
  });

  String get _message =>
      'Você foi convidado para acompanhar "$propertyName" no Ground Guard '
      'como ${PropertyRole.label(role).toLowerCase()}. No app, toque em '
      '"Entrar com código" e digite: $code (vale por 3 dias).';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Código do convite'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SelectableText(
            code,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              letterSpacing: 4,
              color: _green,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Envie este código para a pessoa. Ele vale por 3 dias e só pode ser usado uma vez.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: _message));
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Mensagem copiada. Cole no WhatsApp ou SMS.'),
              ),
            );
          },
          child: const Text('Copiar mensagem'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: _green),
          onPressed: () => Navigator.pop(context),
          child: const Text('Pronto'),
        ),
      ],
    );
  }
}

class _MemberTile extends ConsumerWidget {
  final ControllerDeviceModel controller;
  final PropertyMember member;

  const _MemberTile({required this.controller, required this.member});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFFE8EFE3),
          child: Text(
            member.fullName.isNotEmpty ? member.fullName[0].toUpperCase() : '?',
            style: const TextStyle(color: _green, fontWeight: FontWeight.bold),
          ),
        ),
        title: Text(member.fullName.isEmpty ? member.email : member.fullName),
        subtitle: Text('${PropertyRole.label(member.role)} · ${member.email}'),
        trailing: PopupMenuButton<String>(
          onSelected: (action) => _act(context, ref, action),
          itemBuilder: (_) => [
            if (member.role != PropertyRole.operator)
              const PopupMenuItem(
                value: PropertyRole.operator,
                child: Text('Tornar operador'),
              ),
            if (member.role != PropertyRole.viewer)
              const PopupMenuItem(
                value: PropertyRole.viewer,
                child: Text('Tornar visualizador'),
              ),
            const PopupMenuItem(
              value: 'remove',
              child: Text('Remover acesso', style: TextStyle(color: _danger)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _act(BuildContext context, WidgetRef ref, String action) async {
    final api = ref.read(sharingApiProvider);
    try {
      if (action == 'remove') {
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Remover acesso?'),
            content: Text(
              '${member.fullName} deixa de ver esta propriedade, e os agendamentos que criou nela param.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Remover', style: TextStyle(color: _danger)),
              ),
            ],
          ),
        );
        if (ok != true) return;
        await api.removeMember(controller.uuid, member.userUuid);
      } else {
        await api.updateRole(controller.uuid, member.userUuid, action);
      }
      ref.invalidate(propertySharingProvider(controller.uuid));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}

class _InviteTile extends ConsumerWidget {
  final ControllerDeviceModel controller;
  final PropertyInvite invite;

  const _InviteTile({required this.controller, required this.invite});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expires = invite.expiresAt?.toLocal();
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        leading: const Icon(Icons.mail_outline_rounded, color: _green),
        title: Text(
          'Convite de ${PropertyRole.label(invite.role).toLowerCase()}',
        ),
        subtitle: expires == null
            ? null
            : Text(
                'Vale até ${expires.day.toString().padLeft(2, '0')}/'
                '${expires.month.toString().padLeft(2, '0')} às '
                '${expires.hour.toString().padLeft(2, '0')}:'
                '${expires.minute.toString().padLeft(2, '0')}',
              ),
        trailing: TextButton(
          onPressed: () async {
            try {
              await ref
                  .read(sharingApiProvider)
                  .revokeInvite(controller.uuid, invite.uuid);
              ref.invalidate(propertySharingProvider(controller.uuid));
            } catch (e) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text('$e')));
            }
          },
          child: const Text('Cancelar', style: TextStyle(color: _danger)),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: Colors.grey,
        letterSpacing: 0.5,
      ),
    ),
  );
}

class _EmptyHint extends StatelessWidget {
  final String text;
  const _EmptyHint(this.text);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Text(text, style: TextStyle(color: Colors.grey.shade700)),
  );
}
