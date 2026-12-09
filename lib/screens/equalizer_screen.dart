import 'package:flutter/material.dart';

import '../services/library_controller.dart';
import '../services/player_controller.dart';

class EqualizerScreen extends StatefulWidget {
  final LibraryController library;
  final PlayerController player;

  const EqualizerScreen({
    super.key,
    required this.library,
    required this.player,
  });

  @override
  State<EqualizerScreen> createState() => _EqualizerScreenState();
}

class _EqualizerScreenState extends State<EqualizerScreen> {
  @override
  void initState() {
    super.initState();
    widget.player.refreshEqParams();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('均衡器与音效')),
      body: AnimatedBuilder(
        animation: widget.player,
        builder: (context, _) {
          if (!widget.player.eqSupported) {
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      '当前平台（iOS / Windows）没有可用的系统级均衡器接口。'
                      '原生 5 段均衡器目前在 Android 上可用；其他平台仍可使用音量、播放速度等音效调节。',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('音量'),
                Slider(
                  value: widget.player.volume,
                  onChanged: (v) => widget.player.setVolume(v),
                ),
                const Text('播放速度'),
                Slider(
                  value: widget.player.speed,
                  min: 0.5,
                  max: 3.0,
                  divisions: 25,
                  label: '${widget.player.speed.toStringAsFixed(2)}x',
                  onChanged: (v) => widget.player.setSpeed(v),
                ),
              ],
            );
          }
          final bands = widget.player.eqBands;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SwitchListTile(
                title: const Text('启用均衡器'),
                value: widget.player.eqEnabled,
                onChanged: (v) => widget.player.setEqEnabled(v),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['平坦', '低音增强', '人声', '摇滚', '电子', '高音增强']
                    .map(
                      (name) => ActionChip(
                        label: Text(name),
                        onPressed: () => widget.player.applyEqPreset(name),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 16),
              if (bands.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('正在读取系统均衡器频段…')),
                )
              else
                ...bands.asMap().entries.map(
                      (entry) => Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Column(
                            children: [
                              Text(
                                '${entry.value.centerFrequency >= 1000 ? (entry.value.centerFrequency / 1000).toStringAsFixed(1) + ' kHz' : entry.value.centerFrequency.toStringAsFixed(0) + ' Hz'}',
                              ),
                              Slider(
                                value: entry.value.gain.clamp(-15.0, 15.0).toDouble(),
                                min: -15,
                                max: 15,
                                divisions: 30,
                                label: '${entry.value.gain.toStringAsFixed(1)} dB',
                                onChanged: (v) =>
                                    widget.player.setEqGain(entry.key, v),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
            ],
          );
        },
      ),
    );
  }
}
