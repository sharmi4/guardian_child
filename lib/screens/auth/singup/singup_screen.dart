
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sound_analysis_app/constant/app_color.dart';
import 'package:sound_analysis_app/constant/app_fonts.dart';
import 'package:sound_analysis_app/screens/auth/singup/singup_verification_screen.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({Key? key}) : super(key: key);

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  bool isChecked = false;

    bool _obscureText = true;
    bool _obscureconfirnText = true;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
        resizeToAvoidBottomInset: true,

      backgroundColor: Colors.black,
      body: ListView(
        children: [
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 30,
                  ),
                 GestureDetector(
                  onTap: (){
                    Get.back();
                  },
                   child: Container(
                     width: 43,
                     height: 42,
                     decoration: BoxDecoration(
                       color: const Color(0xFF1E1E1E), // dark background
                       borderRadius: BorderRadius.circular(12), // rounded square
                     ),
                     child: Center(
                       child:Padding(
                         padding: const EdgeInsets.only(left: 10),
                         child: Icon(Icons.arrow_back_ios, color: Colors.grey[700]
                         ,),
                       ),
                     ),
                   ),
                 ),
                  const SizedBox(height: 55),
                   Text(
                    "Create Your\nAccount",
                    style: primaryFont.copyWith(
                      color: AppColors.textWhite,
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                       letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 50),
                    Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1E1E), // dark background
              borderRadius: BorderRadius.circular(12),
            ),
            child: TextField(
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
          hintText: 'Full Name',
          hintStyle: primaryFont.copyWith(
            fontSize: 12,
            color: Colors.white54,
          ),
          prefixIcon:  Icon(
            Icons.person_outline_sharp,
            color: Colors.white54,
            size: 22,
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
            const SizedBox(height: 18),
                  Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1E1E), // dark background
              borderRadius: BorderRadius.circular(12),
            ),
            
            child: TextField(
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
          hintText: 'Enter Your Email',
          hintStyle: primaryFont.copyWith(
            fontSize: 12,
            color: Colors.white54,
          ),
          prefixIcon: const Icon(
            Icons.email_outlined,
            color: Colors.white54,
            size: 22,
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          
                  const SizedBox(height: 18),
                  Container(
                     padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E1E1E),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child:  TextField(
                      obscureText: true,
                      style: TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Password',
                        hintStyle: primaryFont.copyWith(color: Colors.white54,
                        fontSize: 12),
                        border: InputBorder.none,
                        prefixIcon: Icon(Icons.lock_outline, color: Colors.white54,
                        size: 22,),
                             suffixIcon: IconButton(
                icon: Icon(
                  _obscureText ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: Colors.white54,
                ),
                onPressed: () {
                  setState(() {
                    _obscureText = !_obscureText;
                  });
                },
              ),
            
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
            ),
                    ),
                  ),
                    const SizedBox(height: 18),
                  Container(
                     padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E1E1E),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child:  TextField(
                      obscureText: true,
                      style: TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Confirm Password',
                        hintStyle: primaryFont.copyWith(color: Colors.white54,
                        fontSize: 12),
                        border: InputBorder.none,
                        prefixIcon: Icon(Icons.lock_outline, color: Colors.white54,
                        size: 22,),
                             suffixIcon: IconButton(
                icon: Icon(
                  _obscureconfirnText ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: Colors.white54,
                ),
                onPressed: () {
                  setState(() {
                    _obscureconfirnText = !_obscureconfirnText;
                  });
                },
              ),
            
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
            ),
                    ),
                  ),
                  ksizedbox10,
                 Row(
                  children: [
                    Checkbox(
                  value: isChecked,
                  onChanged: (bool? value) {
                    setState(() {
                      isChecked = value ?? false;
                    });
                  },
                             ),
                    Text("I’ve read and accepted the terms and \nconditions",
                    style: primaryFont.copyWith(
                       color: Colors.white38,
                      fontSize: 12
                    ),)
                  ],
                 ),
                 
                  
                ],
              ),
            ),
          ),
        ],
      ),

     bottomNavigationBar:  Padding(
       padding: const EdgeInsets.all(16),
       child: Column(
        mainAxisSize: MainAxisSize.min, // This is important!
         children: [
           SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1E1E1E),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () {
                          Get.to(EmailVerificationScreen());
                        },
                        child:  Text("Next", style:primaryFont.copyWith (color: Colors.white,
                        fontSize: 14),
                        ),
                      ),
                    ),
                    ksizedbox10,
                    Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text("Already Have An Account?",
                    style: secondaryFont.copyWith(
                       color: Colors.white38
                    ),),
                    Padding(
                      padding: const EdgeInsets.only(left: 5),
                      child: Text("Sign In",
                      style: secondaryFont.copyWith(
                        fontWeight: FontWeight.w500,
                        color: AppColors.textWhite,
                        
                      ),),
                    )
                  ],
                )
         ],
       ),
     ),
    );
  }
}
