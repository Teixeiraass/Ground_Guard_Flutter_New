import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../data/crop_profiles.dart';

/// Asks what is planted and returns the suggested settings, or null if the
/// user closes it.
Future<CropSuggestion?> showCropProfileSheet(
  BuildContext context, {
  String? crop,
  String? phase,
  String? soil,
}) {
  return showModalBottomSheet<CropSuggestion>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _CropProfileSheet(crop: crop, phase: phase, soil: soil),
  );
}

class _CropProfileSheet extends ConsumerStatefulWidget {
  final String? crop;
  final String? phase;
  final String? soil;

  const _CropProfileSheet({this.crop, this.phase, this.soil});

  @override
  ConsumerState<_CropProfileSheet> createState() => _CropProfileSheetState();
}

class _CropProfileSheetState extends ConsumerState<_CropProfileSheet> {
  String? _crop;
  String? _phase;
  String _soil = 'medio';
  CropSuggestion? _suggestion;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _crop = widget.crop;
    _phase = widget.phase;
    _soil = widget.soil ?? 'medio';
    if (_crop != null && _phase != null) _loadSuggestion();
  }

  Future<void> _loadSuggestion() async {
    final crop = _crop, phase = _phase;
    if (crop == null || phase == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = await ref
          .read(cropProfilesApiProvider)
          .suggestion(crop, phase, _soil);
      if (!mounted || crop != _crop || phase != _phase) return;
      setState(() => _suggestion = s);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Não foi possível buscar a sugestão.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(cropCatalogProvider);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        16,
        24,
        24 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: catalogAsync.when(
        loading: () => const SizedBox(
          height: 200,
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (_, _) => const SizedBox(
          height: 200,
          child: Center(child: Text('Não foi possível carregar as culturas.')),
        ),
        data: (catalog) => _buildForm(catalog),
      ),
    );
  }

  Widget _buildForm(CropCatalog catalog) {
    final crop = catalog.crop(_crop);
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'O que está plantado?',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'Sugerimos a umidade e as regas certas para a cultura. Você pode '
            'ajustar depois.',
            style: TextStyle(color: Colors.grey.shade600),
          ),
          const SizedBox(height: 20),
          DropdownButtonFormField<String>(
            initialValue: crop?.key,
            decoration: const InputDecoration(labelText: 'Cultura'),
            items: [
              for (final c in catalog.crops)
                DropdownMenuItem(value: c.key, child: Text(c.name)),
            ],
            onChanged: (v) {
              final selected = catalog.crop(v);
              setState(() {
                _crop = v;
                _phase = selected != null && selected.phases.length == 1
                    ? selected.phases.first.key
                    : null;
                _suggestion = null;
              });
              _loadSuggestion();
            },
          ),
          if (crop != null) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey(crop.key),
              initialValue: crop.phases.any((p) => p.key == _phase)
                  ? _phase
                  : null,
              decoration: const InputDecoration(labelText: 'Fase'),
              items: [
                for (final p in crop.phases)
                  DropdownMenuItem(value: p.key, child: Text(p.name)),
              ],
              onChanged: (v) {
                setState(() {
                  _phase = v;
                  _suggestion = null;
                });
                _loadSuggestion();
              },
            ),
          ],
          const SizedBox(height: 16),
          const Text('Solo', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in catalog.soils)
                ChoiceChip(
                  label: Text(s.name),
                  selected: _soil == s.key,
                  onSelected: (_) {
                    setState(() {
                      _soil = s.key;
                      _suggestion = null;
                    });
                    _loadSuggestion();
                  },
                ),
            ],
          ),
          const SizedBox(height: 20),
          if (_loading) const Center(child: CircularProgressIndicator()),
          if (_error != null)
            Text(_error!, style: const TextStyle(color: Colors.red)),
          if (_suggestion != null) _buildSuggestion(_suggestion!),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _suggestion == null
                  ? null
                  : () => Navigator.pop(context, _suggestion),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              child: const Text('Usar estes valores'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestion(CropSuggestion s) {
    final minutes = (s.irrigationDurationSeconds / 60).round();
    final wait = s.dryTimeMinutes >= 120
        ? '${(s.dryTimeMinutes / 60).round()} h'
        : '${s.dryTimeMinutes} min';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4EA),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Irrigar abaixo de ${s.moistureThreshold}% de umidade'),
          Text('Esperar o solo seco por $wait'),
          Text('Regas de $minutes min, até ${s.maxIrrigationsPerDay} por dia'),
          if (s.notes != null) ...[
            const SizedBox(height: 8),
            Text(s.notes!, style: const TextStyle(fontStyle: FontStyle.italic)),
          ],
        ],
      ),
    );
  }
}
