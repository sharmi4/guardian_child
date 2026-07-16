import 'package:flutter/material.dart';
import '../controller/alarm_controller.dart';

class AlarmStatusWidget extends StatefulWidget {
  const AlarmStatusWidget({Key? key}) : super(key: key);

  @override
  State<AlarmStatusWidget> createState() => _AlarmStatusWidgetState();
}

class _AlarmStatusWidgetState extends State<AlarmStatusWidget> {
  final AlarmController _alarmController = AlarmController();

  @override
  void initState() {
    super.initState();
    _alarmController.init();
  }

  @override
  void dispose() {
    _alarmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _alarmController,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Motion: ${_alarmController.motionStateLabel}', style: TextStyle(fontSize: 18)),
            Text('Accel: ${_alarmController.accelMagnitude.toStringAsFixed(1)} m/s²', style: TextStyle(fontSize: 18)),
            Text('Gyro: ${_alarmController.gyroMagnitude.toStringAsFixed(1)} rad/s', style: TextStyle(fontSize: 18)),
            Text('Running: ${_alarmController.isRunningMotion}', style: TextStyle(fontSize: 18)),
            Text('Panic motion: ${_alarmController.isPanicMotion}', style: TextStyle(fontSize: 18)),
            Text('Step Count: ${_alarmController.stepCount}', style: TextStyle(fontSize: 18)),
            Text('Decibel: ${_alarmController.decibel.toStringAsFixed(1)} dB', style: TextStyle(fontSize: 18)),
            Text('Loud: ${_alarmController.isLoud}', style: TextStyle(fontSize: 18)),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
