import 'dart:ui';


import 'package:flutter/material.dart';
import 'package:sound_analysis_app/constant/app_color.dart';
import 'package:sound_analysis_app/constant/app_fonts.dart';

class DeviceConnetedScreen extends StatefulWidget {
  const DeviceConnetedScreen({Key? key}) : super(key: key);

  @override
  State<DeviceConnetedScreen> createState() => _DeviceConnetedScreenState();
}

class _DeviceConnetedScreenState extends State<DeviceConnetedScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            // crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    backgroundImage: AssetImage('assets/images/profile_image.png'), // Replace with network or asset image
                    radius: 20,
                  ),
                  const SizedBox(width: 10),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Good Morning,',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        'Natarajan Perumal',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Icon(Icons.help_outline, color: Colors.white54),
                ],
              ),
            SizedBox(
              height: 100,
            ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                   Text(
                    textAlign: TextAlign.center,
                    'Yay! Your bag is now connected',
                    style: primaryFont.copyWith(
                      fontSize: 28,
                          letterSpacing: -0.56,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                
              ksizedbox30,
                Stack(
                children: [
                  Image.asset(
                    'assets/images/bag 2 1 (1).png',
                    fit: BoxFit.fill,
                    height: 200,
                  ),
                  Positioned(
                    right: 75,
                    top: 15,
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: const Color(0xFF009306),
                      child: Center(
                        child: Image.asset(
                          "assets/images/link.png",
                          height: 12,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ksizedbox20,
            Text("AI Smart Bag (Backpack) Connected!",
            style: primaryFont.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.textWhite,
              fontSize: 15
            ),)

                ],
              ),
             
            ],
          ),
        ),
      ),
         bottomNavigationBar: SafeArea(
  child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        minimumSize: Size(344, 55),
                        backgroundColor: Color(0x80232627),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      onPressed: () {
                          //Get.to(BottomBar());
                       //Get.to(DataSharedActivatedScreen());
                      },
                      child:  Text("Proceed to home", 
                      style:primaryFont.copyWith (color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      height: 1.0, // 100% line-height
    letterSpacing: -0.32, // -2% of 16px = -0.32
                      ),
                      ),
                    ),
                  ),
        SizedBox(height: 20),
         SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        minimumSize: Size(344, 55),
                        backgroundColor: Color(0x80232627),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      onPressed: () {
                       // Get.to(ShareBagInfoScreen());
                      
                      },
                      child:  Text("Share bag info", 
                      style:primaryFont.copyWith (color: Color(0xffB1B1B1),
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      height: 1.0, // 100% line height
    letterSpacing: 0.0, // 0% letter spacing
                      ),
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
