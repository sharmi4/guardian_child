
import 'package:flutter/material.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';
import 'package:get/get.dart';
import 'package:sound_analysis_app/constant/app_color.dart';
import 'package:sound_analysis_app/constant/app_fonts.dart';
import 'package:sound_analysis_app/screens/landing_screen.dart';
import 'package:sound_analysis_app/screens/onboarding/widget.dart';


class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int currentPage = 0;

  void nextPage() {
    if (currentPage < contents.length - 1) {
      _controller.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
        Get.to(LandingScreen());
      // Navigate to login/home screen
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Padding(
          padding:  EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            children: [
              Align(
                alignment: Alignment.topRight,
                child: TextButton(
                  onPressed: () {
                    Get.to(LandingScreen());
                    // Skip to home/login
                  },
                  child: const Text(
                    "Skip",
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: contents.length,
                  onPageChanged: (index) {
                    setState(() => currentPage = index);
                  },
                  itemBuilder: (context, index) {
                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(10.0),
                          child: PhysicalModel(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                            elevation: 8,
                            shadowColor: AppColors.grey,
                            clipBehavior: Clip.antiAlias,
                            child: Image.asset(
                              contents[index].image,
                              height: 380,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        SmoothPageIndicator(
  controller: _controller,
  count: contents.length,
  effect: CustomizableEffect(
    spacing: 8.0,
    dotDecoration: DotDecoration(
      width: 10,
      height: 10,
      color: Colors.white54,
      borderRadius: BorderRadius.circular(16),
    ),
    activeDotDecoration: DotDecoration(
      width: 12,
      height: 12,
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      // Simulating shadow using a decorated image or semi-transparent outer glow is not supported
    ),
  ),
),
                        const SizedBox(height: 32),
                        Text(
                          contents[index].discription,
                          textAlign: TextAlign.center,
                          style: primaryFont.copyWith(
                            color: Colors.white,
                            fontSize: 20,
                            height: 1.4,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.grey.shade800,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: nextPage,
                  child: Text(
                    currentPage == contents.length - 1 ? "Next" : "Next",
                    style: const TextStyle(color: Colors.white),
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
