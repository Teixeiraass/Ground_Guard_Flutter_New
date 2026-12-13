import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:ground_guard_app/components/controller_picker_pill.dart';
import 'package:ground_guard_app/core/routes/app_routes.dart';
import 'package:ground_guard_app/core/theme/app_colors.dart';
import '../../../controllers/presentation/providers/controllers_provider.dart';
import '../providers/devices_provider.dart';

class AddDeviceQrCodePage extends ConsumerStatefulWidget {
  const AddDeviceQrCodePage({super.key});

  @override
  ConsumerState<AddDeviceQrCodePage> createState() =>
      _AddDeviceQrCodePageState();
}

class _AddDeviceQrCodePageState extends ConsumerState<AddDeviceQrCodePage> {
  late MobileScannerController cameraController;
  final TextEditingController _manualCodeController = TextEditingController();
  final TextEditingController _deviceNameController = TextEditingController();
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    cameraController = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      facing: CameraFacing.back,
    );
  }

  @override
  void dispose() {
    cameraController.dispose();
    _manualCodeController.dispose();
    _deviceNameController.dispose();
    super.dispose();
  }

  Future<void> _handleDeviceLink(String deviceId) async {
    if (_isProcessing) return;

    final selectedController = ref.read(selectedControllerProvider);
    if (selectedController == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Cadastre uma Controladora antes de adicionar sensores.',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      Navigator.pushNamed(context, AppRoutes.addControllerBluetooth);
      return;
    }

    setState(() => _isProcessing = true);

    try {
      final linkedDevice = await ref
          .read(devicesProvider.notifier)
          .linkDevice(deviceId, controllerUuid: selectedController.uuid);
      if (mounted) {
        _showDeviceNameModal(linkedDevice.uuid);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Erro ao vincular: '
              '${e.toString().replaceFirst('Exception: ', '')}',
            ),
          ),
        );
      }
    }
  }

  Future<void> _handleDeviceNaming(String deviceUuid, String name) async {
    try {
      await ref.read(devicesProvider.notifier).updateName(deviceUuid, name);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sensor configurado com sucesso!')),
        );
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.main,
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Erro ao definir nome: ${e.toString().replaceAll("Exception: ", "")}',
            ),
          ),
        );
      }
    }
  }

  void _showDeviceNameModal(String deviceId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom + 32,
          top: 32,
          left: 24,
          right: 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Nome do Sensor',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: Color(0xFF173518),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Dê um nome para identificar este ponto de monitoramento no solo (ex: Sensor Horta).',
              style: TextStyle(fontSize: 14, color: Colors.grey),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _deviceNameController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Ex: Sensor Canteiro Central',
                filled: true,
                fillColor: const Color(0xFFF4F4EF),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                prefixIcon: const Icon(
                  Icons.edit_note_rounded,
                  color: Color(0xFF173518),
                ),
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                final name = _deviceNameController.text.trim();
                if (name.isNotEmpty) {
                  Navigator.pop(context);
                  _handleDeviceNaming(deviceId, name);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF173518),
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 56),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: const Text(
                'Salvar e Continuar',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showManualInputModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom + 32,
          top: 32,
          left: 24,
          right: 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Digitar código do Sensor',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF173518),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _manualCodeController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Ex: GG-SNS-XXXX',
                filled: true,
                fillColor: const Color(0xFFF4F4EF),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                prefixIcon: const Icon(
                  Icons.qr_code_rounded,
                  color: Color(0xFF173518),
                ),
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                final code = _manualCodeController.text.trim();
                if (code.isNotEmpty) {
                  Navigator.pop(context);
                  _handleDeviceLink(code);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF173518),
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 56),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: const Text(
                'Confirmar Sensor',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return QrScanView(
      processing: _isProcessing,
      onBack: () => Navigator.pop(context),
      onManualEntry: _showManualInputModal,
      torch: ValueListenableBuilder<MobileScannerState>(
        valueListenable: cameraController,
        builder: (context, state, _) => GlassCircleButton(
          icon: state.torchState == TorchState.on
              ? Icons.flashlight_off_rounded
              : Icons.flashlight_on_rounded,
          active: state.torchState == TorchState.on,
          onTap: () => cameraController.toggleTorch(),
        ),
      ),
      camera: MobileScanner(
        controller: cameraController,
        errorBuilder: (context, error) => _CameraError(
          denied: error.errorCode == MobileScannerErrorCode.permissionDenied,
          onManualEntry: _showManualInputModal,
        ),
        onDetect: (capture) {
          final barcodes = capture.barcodes;
          if (barcodes.isNotEmpty && !_isProcessing) {
            final code = barcodes.first.rawValue;
            if (code != null) {
              _handleDeviceLink(code);
            }
          }
        },
      ),
    );
  }
}

/// Square scan window, shared by the dim overlay, the corner frame and the
/// scan line so they always line up.
Rect qrScanWindow(Size size) {
  final side = math.min(size.width * 0.68, 300.0);
  return Rect.fromCenter(
    center: Offset(size.width / 2, size.height * 0.46),
    width: side,
    height: side,
  );
}

/// Everything drawn over the camera. Kept apart from [MobileScanner] so it
/// can be rendered (and tested) without a real camera.
class QrScanView extends StatefulWidget {
  final Widget camera;
  final Widget torch;
  final bool processing;
  final VoidCallback onBack;
  final VoidCallback onManualEntry;

  const QrScanView({
    super.key,
    required this.camera,
    required this.torch,
    required this.processing,
    required this.onBack,
    required this.onManualEntry,
  });

  @override
  State<QrScanView> createState() => _QrScanViewState();
}

class _QrScanViewState extends State<QrScanView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scan = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.of(context).padding;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            final window = qrScanWindow(size);

            return Stack(
              children: [
                Positioned.fill(child: widget.camera),
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _scan,
                      builder: (context, _) => CustomPaint(
                        painter: ScannerOverlayPainter(
                          window: window,
                          progress: Curves.easeInOut.transform(_scan.value),
                          scanning: !widget.processing,
                        ),
                      ),
                    ),
                  ),
                ),

                // Top bar + controller picker.
                Positioned(
                  top: padding.top + 8,
                  left: 16,
                  right: 16,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          GlassCircleButton(
                            icon: Icons.arrow_back_rounded,
                            onTap: widget.onBack,
                          ),
                          const Expanded(
                            child: Column(
                              children: [
                                Text(
                                  'Adicionar sensor',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Sensor de solo',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          widget.torch,
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Center(
                        child: ControllerPickerPill(
                          dark: true,
                          label: 'VINCULAR À CONTROLADORA',
                        ),
                      ),
                    ],
                  ),
                ),

                // Hint under the window.
                Positioned(
                  top: window.bottom + 24,
                  left: 32,
                  right: 32,
                  child: Column(
                    children: [
                      Text(
                        widget.processing
                            ? 'Código lido!'
                            : 'Aponte para o QR code do sensor',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.processing
                            ? 'Só um instante.'
                            : 'Enquadre o código dentro da moldura. '
                                  'A leitura é automática.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),

                // Manual entry.
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: padding.bottom + 16,
                  child: _Glass(
                    radius: 28,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'QR code apagado ou sem câmera?',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            onPressed: widget.processing
                                ? null
                                : widget.onManualEntry,
                            icon: const Icon(Icons.keyboard_rounded, size: 20),
                            label: const Text('Digitar código do sensor'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.mintAccent,
                              foregroundColor: AppColors.primary,
                              minimumSize: const Size.fromHeight(52),
                              textStyle: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                              shape: const StadiumBorder(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                if (widget.processing)
                  Positioned.fill(
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: 0.45),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 20,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.6,
                                  color: AppColors.primary,
                                ),
                              ),
                              SizedBox(width: 14),
                              Text(
                                'Vinculando sensor...',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Glass extends StatelessWidget {
  final Widget child;
  final double radius;
  const _Glass({required this.child, this.radius = 999});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: child,
        ),
      ),
    );
  }
}

class GlassCircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  const GlassCircleButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Material(
          color: active
              ? AppColors.mintAccent
              : Colors.black.withValues(alpha: 0.35),
          shape: CircleBorder(
            side: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 46,
              height: 46,
              child: Icon(
                icon,
                size: 22,
                color: active ? AppColors.primary : Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CameraError extends StatelessWidget {
  final bool denied;
  final VoidCallback onManualEntry;
  const _CameraError({required this.denied, required this.onManualEntry});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF0F1F10),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.no_photography_outlined,
                color: Colors.white70,
                size: 40,
              ),
              const SizedBox(height: 12),
              Text(
                denied
                    ? 'Sem permissão para usar a câmera'
                    : 'Não foi possível abrir a câmera',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                denied
                    ? 'Libere a câmera nos Ajustes do celular ou digite o código do sensor.'
                    : 'Você ainda pode digitar o código do sensor.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: onManualEntry,
                child: const Text(
                  'Digitar código',
                  style: TextStyle(
                    color: AppColors.mintAccent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ScannerOverlayPainter extends CustomPainter {
  final Rect window;
  final double progress;
  final bool scanning;

  ScannerOverlayPainter({
    required this.window,
    required this.progress,
    required this.scanning,
  });

  static const _radius = 28.0;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      window,
      const Radius.circular(_radius),
    );

    // Dim everything but the window.
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path()..addRRect(rrect),
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.58),
    );

    // Faint full outline.
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: 0.25),
    );

    // Corner brackets that follow the rounded corners.
    final corners = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..color = AppColors.mintAccent;
    const arm = 30.0;
    const r = _radius;
    final l = window.left, t = window.top, rt = window.right, b = window.bottom;

    canvas.drawPath(
      Path()
        ..moveTo(l, t + r + arm)
        ..lineTo(l, t + r)
        ..arcToPoint(Offset(l + r, t), radius: const Radius.circular(r))
        ..lineTo(l + r + arm, t),
      corners,
    );
    canvas.drawPath(
      Path()
        ..moveTo(rt - r - arm, t)
        ..lineTo(rt - r, t)
        ..arcToPoint(Offset(rt, t + r), radius: const Radius.circular(r))
        ..lineTo(rt, t + r + arm),
      corners,
    );
    canvas.drawPath(
      Path()
        ..moveTo(rt, b - r - arm)
        ..lineTo(rt, b - r)
        ..arcToPoint(Offset(rt - r, b), radius: const Radius.circular(r))
        ..lineTo(rt - r - arm, b),
      corners,
    );
    canvas.drawPath(
      Path()
        ..moveTo(l + r + arm, b)
        ..lineTo(l + r, b)
        ..arcToPoint(Offset(l, b - r), radius: const Radius.circular(r))
        ..lineTo(l, b - r - arm),
      corners,
    );

    if (!scanning) return;

    // Sweeping scan line with a soft glow trailing it.
    canvas.save();
    canvas.clipRRect(rrect);
    final inset = window.deflate(18);
    final y = inset.top + inset.height * progress;
    final glow = Rect.fromLTRB(window.left, y - 46, window.right, y);
    canvas.drawRect(
      glow,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.mintAccent.withValues(alpha: 0),
            AppColors.mintAccent.withValues(alpha: 0.22),
          ],
        ).createShader(glow),
    );
    final line = Rect.fromLTRB(inset.left, y - 1.5, inset.right, y + 1.5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(line, const Radius.circular(2)),
      Paint()
        ..shader = LinearGradient(
          colors: [
            AppColors.mintAccent.withValues(alpha: 0),
            AppColors.mintAccent,
            AppColors.mintAccent.withValues(alpha: 0),
          ],
        ).createShader(line),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ScannerOverlayPainter old) =>
      old.window != window ||
      old.progress != progress ||
      old.scanning != scanning;
}
