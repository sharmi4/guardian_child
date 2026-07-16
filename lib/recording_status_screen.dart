import 'package:flutter/material.dart';

class RecordingStatusScreen extends StatelessWidget {
  final String status;
  const RecordingStatusScreen({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recording Status')),
      body: Center(
        child: Text(
          status,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}