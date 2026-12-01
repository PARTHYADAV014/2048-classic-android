import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'app_storage.dart';
import 'games/quick_switch_launcher.dart';
import 'storage/portal_prefs.dart';
import 'system_guard.dart';

/// Settings for the quick-switch triggers and the dot button.
///
/// Opened by long-pressing the dot on the portal screen. The screen reports
/// back through [Navigator.pop]: `'reload'` asks the portal to refresh the
/// page, `'reset'` asks it to clear everything and jump straight to the board,
/// and a plain close returns `null`.
class QuickSwitchSettingsScreen extends StatefulWidget {
  const QuickSwitchSettingsScreen({super.key, this.webController});

  /// Live web view, used only to unregister page service workers on reset.
  final InAppWebViewController? webController;

  @override
  State<QuickSwitchSettingsScreen> createState() =>
      _QuickSwitchSettingsScreenState();
}

class _QuickSwitchSettingsScreenState extends State<QuickSwitchSettingsScreen> {
  static const Color _accent = Color(0xFF8F7A66);
  static const Color _page = Color(0xFFFAF8EF);

  PortalPrefs? _prefs;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final prefs = await PortalPrefs.load();
    if (!mounted) return;
    setState(() => _prefs = prefs);
  }

  Future<void> _commit() async {
    await _prefs?.save();
  }

  // ------------------------------------------------------------- access pin

  Future<void> _showChangePinDialog() async {
    final currentController = TextEditingController();
    final newController = TextEditingController();
    String? error;

    await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (builderContext, setDialogState) => AlertDialog(
          title: const Text('Change access pin'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: currentController,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Current pin'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: newController,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'New pin'),
              ),
              if (error != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  error!,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                ),
              ],
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final stored = await AppStorage.readAccessPin();
                if (currentController.text.trim() != stored) {
                  setDialogState(() => error = 'Current pin is incorrect.');
                  return;
                }
                final next = newController.text.trim();
                if (next.length < 4) {
                  setDialogState(
                    () => error = 'New pin must be at least 4 characters.',
                  );
                  return;
                }
                await AppStorage.writeAccessPin(next);
                if (builderContext.mounted) {
                  Navigator.of(builderContext).pop(true);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    currentController.dispose();
    newController.dispose();
  }

  // ------------------------------------------------------------ portal data

  void _reloadPortalPage() {
    Navigator.of(context).pop('reload');
  }

  Future<void> _resetPortalData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reset all portal data?'),
        content: const Text(
          'This clears the page cookies, stored data and cached files. '
          'You will be signed out until you log in again.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade600),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await CookieManager.instance().deleteAllCookies();
      await SystemGuard.flushCookies();
      await WebStorageManager.instance().deleteAllData();
      await InAppWebViewController.clearAllCache();
      await _unregisterServiceWorkers();
    } finally {
      if (mounted) setState(() => _busy = false);
    }

    if (!mounted) return;
    Navigator.of(context).pop('reset');
  }

  Future<void> _unregisterServiceWorkers() async {
    final controller = widget.webController;
    if (controller == null) return;
    try {
      await controller.evaluateJavascript(source: '''
(function () {
  try {
    if (navigator.serviceWorker && navigator.serviceWorker.getRegistrations) {
      navigator.serviceWorker.getRegistrations().then(function (regs) {
        for (var i = 0; i < regs.length; i++) { regs[i].unregister(); }
      });
    }
  } catch (e) {}
})();
''');
    } catch (_) {
      // A missing page or dead renderer simply means there is nothing to do.
    }
  }

  // ------------------------------------------------------------------- ui

  @override
  Widget build(BuildContext context) {
    final prefs = _prefs;
    return Scaffold(
      backgroundColor: _page,
      appBar: AppBar(
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        title: const Text(
          'Quick-switch settings',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: prefs == null
          ? const Center(child: CircularProgressIndicator())
          : AbsorbPointer(
              absorbing: _busy,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: <Widget>[
                  _sectionTitle('Access'),
                  Card(
                    margin: EdgeInsets.zero,
                    child: ListTile(
                      leading: const Icon(Icons.password_rounded),
                      title: const Text('Change access pin'),
                      subtitle: const Text(
                        'Enter the current pin, then set a new one.',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _showChangePinDialog,
                    ),
                  ),
                  const SizedBox(height: 18),
                  _sectionTitle('Timing & sensitivity'),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
                      child: Column(
                        children: <Widget>[
                          _sliderTile(
                            title: 'Auto-lock timeout',
                            valueLabel: '${prefs.autoLockSeconds}s',
                            value: prefs.autoLockSeconds.toDouble(),
                            min: PortalPrefs.minAutoLockSeconds.toDouble(),
                            max: PortalPrefs.maxAutoLockSeconds.toDouble(),
                            divisions: PortalPrefs.maxAutoLockSeconds -
                                PortalPrefs.minAutoLockSeconds,
                            onChanged: (v) =>
                                setState(() => prefs.autoLockSeconds = v.round()),
                            onChangeEnd: (v) {
                              prefs.autoLockSeconds =
                                  PortalPrefs.clampAutoLock(v.round());
                              unawaited(_commit());
                            },
                          ),
                          _sliderTile(
                            title: 'Shake sensitivity',
                            valueLabel:
                                '${prefs.shakeThreshold.toStringAsFixed(1)} m/s²',
                            value: prefs.shakeThreshold,
                            min: PortalPrefs.minShakeThreshold,
                            max: PortalPrefs.maxShakeThreshold,
                            divisions: 35,
                            onChanged: (v) =>
                                setState(() => prefs.shakeThreshold = v),
                            onChangeEnd: (v) {
                              prefs.shakeThreshold = PortalPrefs.clampShake(v);
                              unawaited(_commit());
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _sectionTitle('Dot button'),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
                      child: Column(
                        children: <Widget>[
                          _sliderTile(
                            title: 'Dot opacity',
                            valueLabel: prefs.dotOpacity.toStringAsFixed(2),
                            value: prefs.dotOpacity,
                            min: PortalPrefs.minDotOpacity,
                            max: PortalPrefs.maxDotOpacity,
                            divisions: 16,
                            onChanged: (v) =>
                                setState(() => prefs.dotOpacity = v),
                            onChangeEnd: (v) {
                              prefs.dotOpacity = PortalPrefs.clampOpacity(v);
                              unawaited(_commit());
                            },
                          ),
                          _sliderTile(
                            title: 'Dot top offset',
                            valueLabel: '${prefs.dotTopOffset.round()}px',
                            value: prefs.dotTopOffset,
                            min: PortalPrefs.minDotTopOffset,
                            max: PortalPrefs.maxDotTopOffset,
                            divisions: 160,
                            onChanged: (v) =>
                                setState(() => prefs.dotTopOffset = v),
                            onChangeEnd: (v) {
                              prefs.dotTopOffset = PortalPrefs.clampDotTop(v);
                              unawaited(_commit());
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _sectionTitle('Locks'),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Column(
                      children: <Widget>[
                        _switchTile(
                          title: 'Face-Down Flip Lock',
                          value: prefs.flipLockEnabled,
                          onChanged: (v) {
                            setState(() => prefs.flipLockEnabled = v);
                            unawaited(_commit());
                          },
                        ),
                        _divider(),
                        _switchTile(
                          title: 'Double-Press Volume Down Lock',
                          value: prefs.volumeDoubleEnabled,
                          onChanged: (v) {
                            setState(() => prefs.volumeDoubleEnabled = v);
                            unawaited(_commit());
                          },
                        ),
                        _divider(),
                        _switchTile(
                          title: 'Two-Finger Swipe Lock',
                          value: prefs.twoFingerEnabled,
                          onChanged: (v) {
                            setState(() => prefs.twoFingerEnabled = v);
                            unawaited(_commit());
                          },
                        ),
                        _divider(),
                        _switchTile(
                          title: 'Three-Finger Tap Lock',
                          value: prefs.threeFingerEnabled,
                          onChanged: (v) {
                            setState(() => prefs.threeFingerEnabled = v);
                            unawaited(_commit());
                          },
                        ),
                        _divider(),
                        _switchTile(
                          title: 'Notification Shade / Focus-Loss Lock',
                          value: prefs.focusLossEnabled,
                          onChanged: (v) {
                            setState(() => prefs.focusLossEnabled = v);
                            unawaited(_commit());
                          },
                        ),
                        _divider(),
                        _switchTile(
                          title: 'System Back Button Lock',
                          value: prefs.backButtonLockEnabled,
                          onChanged: (v) {
                            setState(() => prefs.backButtonLockEnabled = v);
                            unawaited(_commit());
                          },
                        ),
                        _divider(),
                        _switchTile(
                          title: 'Clear media cache on quick-switch',
                          value: prefs.clearCacheOnSwitch,
                          onChanged: (v) {
                            setState(() => prefs.clearCacheOnSwitch = v);
                            unawaited(_commit());
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  _sectionTitle('Quick-switch game'),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                      child: DropdownButtonFormField<String>(
                        initialValue: prefs.quickSwitchGame,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Quick-Switch Game',
                          helperText: 'The game that opens on instant exit.',
                          border: InputBorder.none,
                        ),
                        items: PortalPrefs.quickSwitchGameOptions
                            .map(
                              (key) => DropdownMenuItem<String>(
                                value: key,
                                child: Text(quickSwitchGameLabels[key] ?? key),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => prefs.quickSwitchGame = value);
                          unawaited(_commit());
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _sectionTitle('Portal'),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _reloadPortalPage,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Reload Portal Page'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.red.shade600,
                      ),
                      onPressed: _busy ? null : _resetPortalData,
                      icon: const Icon(Icons.delete_forever_rounded),
                      label: const Text('Reset All Portal Data'),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 2),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.1,
          color: _accent,
        ),
      ),
    );
  }

  Widget _divider() =>
      const Divider(height: 1, thickness: 0.6, indent: 16, endIndent: 16);

  Widget _switchTile({
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      value: value,
      activeThumbColor: _accent,
      onChanged: onChanged,
    );
  }

  Widget _sliderTile({
    required String title,
    required String valueLabel,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
    required ValueChanged<double> onChangeEnd,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              valueLabel,
              style: const TextStyle(
                color: _accent,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max).toDouble(),
          min: min,
          max: max,
          divisions: divisions,
          label: valueLabel,
          activeColor: _accent,
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
        ),
      ],
    );
  }
}
