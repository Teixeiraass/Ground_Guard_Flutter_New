import 'package:flutter/material.dart';

class GardenCard extends StatefulWidget {
  final IconData icon;
  final String title;
  final String humidity;
  final Color humidityColor;
  final bool enabled;
  final Color iconBg;
  final bool isOnline;

  /// Starts/stops irrigation. Null disables the switch.
  final Future<void> Function(bool start)? onToggle;
  final VoidCallback? onSettings;

  const GardenCard({
    super.key,
    required this.icon,
    required this.title,
    required this.humidity,
    required this.humidityColor,
    required this.enabled,
    required this.iconBg,
    this.isOnline = false,
    this.onToggle,
    this.onSettings,
  });

  @override
  State<GardenCard> createState() => _GardenCardState();
}

class _GardenCardState extends State<GardenCard> {
  // Shown while the command is in flight so the switch doesn't snap back.
  bool? _pending;

  Future<void> _toggle(bool value) async {
    setState(() => _pending = value);
    try {
      await widget.onToggle!(value);
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final icon = widget.icon;
    final title = widget.title;
    final humidity = widget.humidity;
    final humidityColor = widget.humidityColor;
    final iconBg = widget.iconBg;
    final isOnline = widget.isOnline;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F5EF),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, size: 20, color: const Color(0xFF214225)),
              ),
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  color: isOnline ? Colors.green : Colors.red,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Color(0xFF214225),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: isOnline ? humidityColor : Colors.grey.shade400,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  humidity,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SizedBox(
                height: 24,
                child: Transform.scale(
                  scale: 0.8,
                  alignment: Alignment.centerLeft,
                  child: Switch(
                    value: _pending ?? widget.enabled,
                    onChanged: widget.onToggle == null || _pending != null
                        ? null
                        : _toggle,
                    activeThumbColor: Colors.white,
                    activeTrackColor: const Color(0xFF123E15),
                  ),
                ),
              ),
              if (widget.onSettings != null)
                InkResponse(
                  onTap: widget.onSettings,
                  radius: 20,
                  child: Icon(
                    Icons.settings_outlined,
                    size: 20,
                    color: Colors.grey.shade600,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
