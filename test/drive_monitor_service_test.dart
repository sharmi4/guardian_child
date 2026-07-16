import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sound_analysis_app/network/service/drive_monitor_service.dart';

void main() {
  test('video upload service basic initialization', () async {
    // Basic test to ensure DriveMonitorService can be instantiated
    final service = DriveMonitorService();
    expect(service, isNotNull);
  });
}
