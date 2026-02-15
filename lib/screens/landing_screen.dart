
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sound_analysis_app/constant/app_color.dart';
import 'package:sound_analysis_app/constant/app_fonts.dart';
import 'package:sound_analysis_app/screens/auth/login/login_screen.dart';
import 'package:sound_analysis_app/screens/auth/singup/singup_screen.dart';


class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key});

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.black,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.only(left: 17,right: 17),
            child: Column(
              children: [
               SizedBox(
                height: 130,
               ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                    Image.asset("assets/icons/logo.png",
                    fit: BoxFit.fitHeight,
                    height: 100,)
                    ],
                  ),
                ),
                SizedBox(
                  height: 100,
                ),
                Text("Welcome to \n Guardian Angel",
                textAlign: TextAlign.center,
                style: primaryFont.copyWith(
                  fontSize: 25,
                  color: AppColors.textWhite,
                  fontWeight: FontWeight.w700
                ),),
                SizedBox(
                  height: 80,
                ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    GestureDetector(
                      onTap: (){
                        Get.to(LoginScreen());
                      },
                      child: Container(
                          height: 50,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Color(0xff232627),
                            borderRadius: BorderRadius.circular(23),
                          ),
                          child: Center(
                            child: Text("Log in",
                      style: primaryFont.copyWith(
                            fontSize: 18,fontWeight: FontWeight.w600,color: Colors.white,)
                            ),
                          ),
                        ),
                    ),
                      SizedBox(
                        height: 20,
                      ),
                      GestureDetector(
                        onTap: (){
                          Get.to(SignupScreen());
                        },
                        child: Container(
                          height: 50,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Color(0xff232627),
                            borderRadius: BorderRadius.circular(23),
                          ),
                          child: Center(
                            child: Text("Sign up",
                                            style: primaryFont.copyWith(
                            fontSize: 18,fontWeight: FontWeight.w600,color: Colors.white,)
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                SizedBox(
                  height: 15,
                ),
                
                SizedBox(
                  height: 25,
                ),
              
              ],
            ),
          ),
        ),
      ),
//       bottomNavigationBar: Padding(
//   padding: const EdgeInsets.only(left: 15, right: 15, bottom: 15),
//   child: Column(
//     mainAxisSize: MainAxisSize.min, // Important for bottom content!
//     crossAxisAlignment: CrossAxisAlignment.center,
//     children: [
//       Text(
//         "Continue With Accounts",

//         style: primaryFont.copyWith(
          
//           fontSize: 13,
//           fontWeight: FontWeight.w500,
//           color: const Color(0xffACADB9),
//         ),
//       ),
//       const SizedBox(height: 20),
//       Row(
//         children: [
//           Expanded(
//             child: Container(
//               height: 48,
//               decoration: BoxDecoration(
//                 color: const Color(0xFF3B1C1A),
//                 borderRadius: BorderRadius.circular(12),
//               ),
//               child: const Center(
//                 child: Text(
//                   "GOOGLE",
//                   style: TextStyle(
//                     color: Color(0xFFE35444),
//                     fontSize: 14,
//                     fontWeight: FontWeight.w600,
//                     letterSpacing: 1.2,
//                   ),
//                 ),
//               ),
//             ),
//           ),
//           const SizedBox(width: 10),
//           Expanded(
//             child: Container(
//               height: 48,
//               decoration: BoxDecoration(
//                 color: const Color(0xFF182444),
//                 borderRadius: BorderRadius.circular(12),
//               ),
//               child: Center(
//                 child: Text(
//                   "FACEBOOK",
//                   style: primaryFont.copyWith(
//                     fontSize: 14,
//                     fontWeight: FontWeight.w600,
//                     color: const Color(0xFF547BD8),
//                     letterSpacing: 1.2,
//                   ),
//                 ),
//               ),
//             ),
//           ),
//         ],
//       ),
//     ],
//   ),
// ),

    );
  }
}