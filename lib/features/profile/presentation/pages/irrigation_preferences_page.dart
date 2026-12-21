import 'package:ground_guard_app/features/crops/data/crop_profiles.dart';
import 'package:ground_guard_app/features/crops/presentation/crop_profile_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../devices/presentation/providers/devices_provider.dart';
import '../../../devices/data/models/device_model.dart';
import '../../../irrigation/presentation/providers/irrigation_provider.dart';
import '../../../irrigation/data/models/irrigation_preference_model.dart';

class IrrigationPreferencesPage extends ConsumerStatefulWidget {
  const IrrigationPreferencesPage({super.key});

  @override
  ConsumerState<IrrigationPreferencesPage> createState() =>
      _IrrigationPreferencesPageState();
}

class _IrrigationPreferencesPageState
    extends ConsumerState<IrrigationPreferencesPage> {
  int _selectedDeviceIndex = 0;
  final TextEditingController _waitTimeController = TextEditingController();
  final FocusNode _waitTimeFocusNode = FocusNode();
  final TextEditingController _flowController = TextEditingController();
  final FocusNode _flowFocusNode = FocusNode();

  @override
  void dispose() {
    _waitTimeController.dispose();
    _waitTimeFocusNode.dispose();
    _flowController.dispose();
    _flowFocusNode.dispose();
    super.dispose();
  }

  void _update(String deviceUuid, Map<String, dynamic> json) {
    ref
        .read(irrigationPreferenceProvider(deviceUuid).notifier)
        .updateLocalPreference(IrrigationPreferenceModel.fromJson(json));
  }

  @override
  Widget build(BuildContext context) {
    final devicesAsync = ref.watch(devicesProvider);

    String selectedDeviceUuid = '';
    if (_selectedDeviceIndex > 0) {
      devicesAsync.whenData((devices) {
        if (_selectedDeviceIndex - 1 < devices.length) {
          selectedDeviceUuid = devices[_selectedDeviceIndex - 1].uuid;
        }
      });
    }

    final preferenceAsync = ref.watch(
      irrigationPreferenceProvider(selectedDeviceUuid),
    );

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pop(context),
          ),
          title: const Text('Preferências por Dispositivo'),
          centerTitle: true,
        ),
        body: devicesAsync.when(
          data: (devices) => SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildDeviceSelector(devices),
                const SizedBox(height: 32),
                _buildTopCard(),
                const SizedBox(height: 32),
                preferenceAsync.when(
                  data: (pref) {
                    // Sync wait time controller with backend value only if not focused
                    if (_waitTimeController.text !=
                            pref.dryTimeMinutes.toString() &&
                        !_waitTimeFocusNode.hasFocus) {
                      _waitTimeController.text = pref.dryTimeMinutes.toString();
                    }
                    final flowText = pref.flowRateLpm == null
                        ? ''
                        : _formatLpm(pref.flowRateLpm!);
                    if (_flowController.text != flowText &&
                        !_flowFocusNode.hasFocus) {
                      _flowController.text = flowText;
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildCropCard(pref, selectedDeviceUuid),
                        const SizedBox(height: 32),
                        _buildSectionTitle(
                          Icons.timer_outlined,
                          'Tempo de Irrigação',
                        ),
                        const SizedBox(height: 16),
                        _buildDurationCard(pref, selectedDeviceUuid),
                        const SizedBox(height: 32),
                        _buildSectionTitle(
                          Icons.water_drop_outlined,
                          'Limite Diário de Água',
                        ),
                        const SizedBox(height: 16),
                        _buildLimitCard(pref, selectedDeviceUuid),
                        const SizedBox(height: 32),
                        _buildSectionTitle(
                          Icons.auto_fix_high_outlined,
                          'Automação Inteligente',
                        ),
                        const SizedBox(height: 16),
                        _buildAutomationCard(pref, selectedDeviceUuid),
                        const SizedBox(height: 16),
                        _buildMoistureCard(pref, selectedDeviceUuid),
                        const SizedBox(height: 16),
                        _buildWaitTimeCard(pref, selectedDeviceUuid),
                        if (pref.enabled) ...[
                          const SizedBox(height: 16),
                          _buildHourWindowCard(pref, selectedDeviceUuid),
                          const SizedBox(height: 16),
                          _buildRainCard(pref, selectedDeviceUuid),
                          if (pref.uuid.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _buildAutoStatusCard(pref),
                          ],
                        ],
                        const SizedBox(height: 32),
                        _buildSectionTitle(
                          Icons.speed_outlined,
                          'Vazão da Válvula',
                        ),
                        const SizedBox(height: 16),
                        _buildFlowCard(pref, selectedDeviceUuid),
                        const SizedBox(height: 42),
                        _buildSaveButton(pref, selectedDeviceUuid),
                      ],
                    );
                  },
                  loading: () => const Center(
                    child: Padding(
                      padding: EdgeInsets.all(40.0),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                  error: (err, stack) => Center(
                    child: Text('Erro ao carregar preferências: $err'),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, stack) =>
              Center(child: Text('Erro ao carregar preferências: $err')),
        ),
      ),
    );
  }

  Widget _buildDeviceSelector(List<DeviceModel> devices) {
    final allOptions = ['Visão Geral', ...devices.map((d) => d.name)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.local_florist_outlined,
              size: 18,
              color: AppColors.primary,
            ),
            const SizedBox(width: 8),
            Text(
              'SELECIONAR DISPOSITIVO',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                letterSpacing: 1.1,
                fontWeight: FontWeight.bold,
                color: AppColors.primary.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: List.generate(allOptions.length, (index) {
              final isSelected = _selectedDeviceIndex == index;
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: ChoiceChip(
                  label: Text(allOptions[index]),
                  selected: isSelected,
                  onSelected: (selected) {
                    if (selected) {
                      setState(() {
                        _selectedDeviceIndex = index;
                        _waitTimeController.clear();
                      });
                    }
                  },
                  selectedColor: AppColors.primary,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(
                    color: isSelected ? Colors.white : AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: isSelected
                          ? AppColors.primary
                          : AppColors.outline.withValues(alpha: 0.2),
                    ),
                  ),
                  showCheckmark: false,
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _buildTopCard() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -20,
            top: 20,
            child: Icon(
              Icons.water_drop_rounded,
              size: 140,
              color: AppColors.primary.withValues(alpha: 0.05),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Configurações',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: 250,
                  child: Text(
                    'Ajuste os parâmetros de Irrigação específicos para este dispositivo.',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade600,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(IconData icon, String title) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: 12),
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppColors.primary,
          ),
        ),
      ],
    );
  }

  Widget _buildDurationCard(IrrigationPreferenceModel pref, String deviceUuid) {
    int durationMin = (pref.irrigationDurationSeconds / 60).round();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Duração de cada ciclo de rega nesta zona.',
            style: TextStyle(fontSize: 14, color: Colors.grey),
          ),
          const SizedBox(height: 20),
          Center(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF9F9F6),
                borderRadius: BorderRadius.circular(30),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove),
                    onPressed: () {
                      final updated = pref.toJson();
                      final newSec = pref.irrigationDurationSeconds - 60;
                      // The API needs at least 1 minute.
                      updated['irrigation_duration_seconds'] = newSec < 60
                          ? 60
                          : newSec;
                      ref
                          .read(
                            irrigationPreferenceProvider(deviceUuid).notifier,
                          )
                          .updateLocalPreference(
                            IrrigationPreferenceModel.fromJson(updated),
                          );
                    },
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$durationMin min',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.add, color: AppColors.primary),
                    onPressed: () {
                      final updated = pref.toJson();
                      updated['irrigation_duration_seconds'] =
                          pref.irrigationDurationSeconds + 60;
                      ref
                          .read(
                            irrigationPreferenceProvider(deviceUuid).notifier,
                          )
                          .updateLocalPreference(
                            IrrigationPreferenceModel.fromJson(updated),
                          );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLimitCard(IrrigationPreferenceModel pref, String deviceUuid) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Máximo de irrigações/dia',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              Text(
                '${pref.maxIrrigationsPerDay}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppColors.primary,
              inactiveTrackColor: const Color(0xFFEEEEE9),
              thumbColor: AppColors.primary,
              overlayColor: AppColors.primary.withValues(alpha: 0.1),
              trackHeight: 6,
            ),
            child: Slider(
              value: pref.maxIrrigationsPerDay.toDouble().clamp(1, 10),
              min: 1,
              max: 10,
              divisions: 9,
              onChanged: (value) {
                final updated = pref.toJson();
                updated['max_irrigations_per_day'] = value.toInt();
                ref
                    .read(irrigationPreferenceProvider(deviceUuid).notifier)
                    .updateLocalPreference(
                      IrrigationPreferenceModel.fromJson(updated),
                    );
              },
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('1', style: TextStyle(fontSize: 10, color: Colors.grey)),
                Text('10', style: TextStyle(fontSize: 10, color: Colors.grey)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAutomationCard(
    IrrigationPreferenceModel pref,
    String deviceUuid,
  ) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(
              color: Color(0xFFEFF4EA),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.touch_app, color: Color(0xFF274029)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Irrigação Automática',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(
                  pref.irrigationMode == 'INTELIGENTE'
                      ? 'Baseado na umidade do dispositivo'
                      : 'Modo Manual',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
          Switch(
            value: pref.enabled,
            onChanged: (value) {
              final updated = pref.toJson();
              updated['enabled'] = value;
              // Set mode to MANUAL if disabled, INTELIGENTE if enabled as per your rule
              updated['irrigation_mode'] = value ? 'INTELIGENTE' : 'MANUAL';
              ref
                  .read(irrigationPreferenceProvider(deviceUuid).notifier)
                  .updateLocalPreference(
                    IrrigationPreferenceModel.fromJson(updated),
                  );
            },
            activeThumbColor: Colors.white,
            activeTrackColor: AppColors.primary,
          ),
        ],
      ),
    );
  }

  Widget _buildWaitTimeCard(IrrigationPreferenceModel pref, String deviceUuid) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.hourglass_bottom, size: 20, color: Colors.brown),
              const SizedBox(width: 12),
              const Text(
                'Tempo de Espera',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Tempo que o solo deve permanecer seco nesta zona antes de disparar o ciclo.',
            style: TextStyle(
              fontSize: 13,
              color: Colors.grey.shade600,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF9F9F6),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFEEEEE9)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _waitTimeController,
                    focusNode: _waitTimeFocusNode,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                    onChanged: (value) {
                      final parsed = int.tryParse(value) ?? 1;
                      final minutes = parsed < 1 ? 1 : parsed;
                      final updated = pref.toJson();
                      updated['dry_time_minutes'] = minutes;
                      ref
                          .read(
                            irrigationPreferenceProvider(deviceUuid).notifier,
                          )
                          .updateLocalPreference(
                            IrrigationPreferenceModel.fromJson(updated),
                          );
                    },
                    decoration: const InputDecoration(
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
                const Text('min', style: TextStyle(color: Colors.grey)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _formatLpm(double lpm) => lpm == lpm.roundToDouble()
      ? lpm.toStringAsFixed(0)
      : lpm.toStringAsFixed(1).replaceAll('.', ',');

  Widget _buildMoistureCard(IrrigationPreferenceModel pref, String deviceUuid) {
    final value = pref.moistureThreshold.clamp(10, 90);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Umidade mínima do solo',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                '$value%',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Abaixo deste valor a zona precisa de água.',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
          ),
          Slider(
            value: value.toDouble(),
            min: 10,
            max: 90,
            divisions: 16,
            activeColor: AppColors.primary,
            onChanged: (v) {
              final updated = pref.toJson();
              updated['moisture_threshold'] = v.round();
              _update(deviceUuid, updated);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFlowCard(IrrigationPreferenceModel pref, String deviceUuid) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quantos litros por minuto saem quando esta zona irriga. '
            'Usado para calcular o consumo de água. Para medir, encha um '
            'balde por 1 minuto.',
            style: TextStyle(
              fontSize: 13,
              color: Colors.grey.shade600,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF9F9F6),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFEEEEE9)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _flowController,
                    focusNode: _flowFocusNode,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      hintText: 'Ex.: 12',
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                    onChanged: (value) {
                      final parsed = double.tryParse(
                        value.trim().replaceAll(',', '.'),
                      );
                      final updated = pref.toJson();
                      if (parsed != null && parsed > 0 && parsed <= 1000) {
                        updated['flow_rate_lpm'] = parsed;
                      } else {
                        updated.remove('flow_rate_lpm');
                      }
                      _update(deviceUuid, updated);
                    },
                  ),
                ),
                const Text('L/min', style: TextStyle(color: Colors.grey)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCropCard(IrrigationPreferenceModel pref, String deviceUuid) {
    final catalog = ref.watch(cropCatalogProvider).value;
    final described = catalog?.describe(pref.crop, pref.cropPhase);
    return InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: () async {
        final suggestion = await showCropProfileSheet(
          context,
          crop: pref.crop,
          phase: pref.cropPhase,
          soil: pref.soilType,
        );
        if (suggestion == null || !mounted) return;
        _applyChanges(pref, deviceUuid, suggestion.toPreferenceChanges());
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Valores sugeridos aplicados. Toque em Salvar.'),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF4EA),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            const Icon(Icons.eco_outlined, color: Color(0xFF274029)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    described ?? 'O que está plantado?',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    described == null
                        ? 'Escolha a cultura e o solo para receber os valores '
                              'ideais.'
                        : 'Toque para trocar a fase ou a cultura.',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.grey),
          ],
        ),
      ),
    );
  }

  void _applyChanges(
    IrrigationPreferenceModel pref,
    String deviceUuid,
    Map<String, dynamic> changes,
  ) {
    final updated = pref.toJson()..addAll(changes);
    ref
        .read(irrigationPreferenceProvider(deviceUuid).notifier)
        .updateLocalPreference(IrrigationPreferenceModel.fromJson(updated));
  }

  BoxDecoration get _cardDecoration => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(24),
  );

  Widget _buildRainCard(IrrigationPreferenceModel pref, String deviceUuid) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration,
      child: Row(
        children: [
          const Icon(Icons.umbrella_outlined, color: Color(0xFF274029)),
          const SizedBox(width: 16),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pular se for chover',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 4),
                Text(
                  'Não irriga quando a previsão indica chuva nas próximas '
                  'horas. Usa a localização do sensor no mapa.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
          Switch(
            value: pref.skipWhenRain,
            onChanged: (v) =>
                _applyChanges(pref, deviceUuid, {'skip_when_rain': v}),
            activeThumbColor: Colors.white,
            activeTrackColor: AppColors.primary,
          ),
        ],
      ),
    );
  }

  TimeOfDay _parseHour(String? value, TimeOfDay fallback) {
    final parts = value?.split(':');
    if (parts == null || parts.length < 2) return fallback;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return fallback;
    return TimeOfDay(hour: h, minute: m);
  }

  String _formatHour(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pickHour(
    IrrigationPreferenceModel pref,
    String deviceUuid, {
    required bool start,
  }) async {
    final startTime = _parseHour(
      pref.startHour,
      const TimeOfDay(hour: 5, minute: 0),
    );
    final endTime = _parseHour(
      pref.endHour,
      const TimeOfDay(hour: 9, minute: 0),
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: start ? startTime : endTime,
    );
    if (picked == null || !mounted) return;
    _applyChanges(pref, deviceUuid, {
      'start_hour': _formatHour(start ? picked : startTime),
      'end_hour': _formatHour(start ? endTime : picked),
    });
  }

  Widget _buildHourWindowCard(
    IrrigationPreferenceModel pref,
    String deviceUuid,
  ) {
    final anyTime = !pref.hasHourWindow;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.schedule, color: Color(0xFF274029)),
              const SizedBox(width: 16),
              const Expanded(
                child: Text(
                  'Horário permitido',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              const Text(
                'Qualquer hora',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              Switch(
                value: anyTime,
                onChanged: (v) => _applyChanges(
                  pref,
                  deviceUuid,
                  v
                      ? {'start_hour': null, 'end_hour': null}
                      : {'start_hour': '05:00', 'end_hour': '09:00'},
                ),
                activeThumbColor: Colors.white,
                activeTrackColor: AppColors.primary,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            anyTime
                ? 'Irriga assim que o solo pedir, a qualquer hora.'
                : 'Só irriga dentro deste horário. Regar cedo ou no fim da '
                      'tarde perde menos água para o sol.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
          if (!anyTime) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pickHour(pref, deviceUuid, start: true),
                    child: Text('Das ${pref.startHour}'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pickHour(pref, deviceUuid, start: false),
                    child: Text('Até ${pref.endHour}'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Explains what automatic mode is doing right now, from the server.
  Widget _buildAutoStatusCard(IrrigationPreferenceModel pref) {
    String two(int v) => v.toString().padLeft(2, '0');
    String when(DateTime d) =>
        '${two(d.day)}/${two(d.month)} às ${two(d.hour)}:${two(d.minute)}';

    final lines = <String>[
      if (pref.drySince != null)
        'Solo abaixo da meta desde ${when(pref.drySince!)}.'
      else
        'Solo na umidade certa, aguardando.',
      'Irrigações automáticas hoje: ${pref.autoRunsToday} de '
          '${pref.maxIrrigationsPerDay}.',
      if (pref.lastAutoRunAt != null)
        'Última irrigação automática: ${when(pref.lastAutoRunAt!)}.',
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4EA),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.insights_outlined, color: Color(0xFF274029)),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Situação agora',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                for (final line in lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      line,
                      style: const TextStyle(fontSize: 13, height: 1.4),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSaveButton(IrrigationPreferenceModel pref, String deviceUuid) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton.icon(
        onPressed: () async {
          if (deviceUuid.isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Selecione um dispositivo para salvar.'),
              ),
            );
            return;
          }

          try {
            await ref
                .read(irrigationPreferenceProvider(deviceUuid).notifier)
                .savePreference(pref);
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Preferências salvas com sucesso!'),
                ),
              );
              Navigator.pop(context);
            }
          } catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Erro ao salvar preferências: $e')),
              );
            }
          }
        },
        icon: const Icon(Icons.save_outlined),
        label: const Text('Salvar Preferências'),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(99),
          ),
        ),
      ),
    );
  }
}
