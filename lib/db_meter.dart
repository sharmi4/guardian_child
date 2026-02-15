import 'package:flutter/material.dart';

class DbMeter extends StatelessWidget {
  final double db;
  const DbMeter({super.key, required this.db});

  @override
  Widget build(BuildContext context) {
    final color = db >= 85
        ? Colors.red
        : db >= 70
            ? Colors.orange
            : Colors.green;

    return Column(
      children: [
        Text(
          "${db.toStringAsFixed(1)} dB",
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        LinearProgressIndicator(
          value: (db / 120).clamp(0, 1),
          backgroundColor: Colors.grey.shade300,
          color: color,
        )
      ],
    );
  }
}
