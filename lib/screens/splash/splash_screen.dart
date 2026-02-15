
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sound_analysis_app/constant/app_fonts.dart';
import 'package:sound_analysis_app/screens/onboarding/screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({Key? key}) : super(key: key);

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();

    // Make the app fullscreen
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    // Initialize animation
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );

    _animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOut,
    );

    _controller.forward();
     // Auto navigate after 3 seconds
  Future.delayed( Duration(seconds: 3), () {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) =>OnboardingScreen() ), // Replace with your screen
    );
  });

  }

  @override
  void dispose() {
    _controller.dispose();

    // Restore system UI overlays when leaving the screen
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Background mesh effect
          Positioned.fill(
            child: Opacity(
              opacity: 0.4,
              child: Image.asset(
                'assets/images/splash_background.png',
                fit: BoxFit.cover,
              ),
            ),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Spacer(flex: 2),
              // Animated logo
              Center(
                child: FadeTransition(
                  opacity: _animation,
                  child: ScaleTransition(
                    scale: _animation,
                    child: Image.asset(
                      'assets/icons/logo_with_text.png',
                      height: 100,
                    ),
                  ),
                ),
              ),
              const Spacer(flex: 2),
              // Bottom tagline and version
              FadeTransition(
                opacity: _animation,
                child: Column(
                  children: [
                    Text(
                      '—  YOUR ULTIMATE PROTECTOR  —',
                      style: primaryFont.copyWith(
                        color: Colors.white54,
                        fontSize: 12,
                        letterSpacing: 1.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Version 1.0',
                      style: primaryFont.copyWith(
                        color: Colors.white30,
                        fontSize: 10,
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
