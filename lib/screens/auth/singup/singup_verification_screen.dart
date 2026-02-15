
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pin_code_fields/pin_code_fields.dart';
import 'package:sound_analysis_app/constant/app_color.dart';
import 'package:sound_analysis_app/constant/app_fonts.dart';


class EmailVerificationScreen extends StatefulWidget {
  @override
  _EmailVerificationScreenState createState() => _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  TextEditingController otpController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1C1C1E),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
               GestureDetector(
              onTap: (){
                Get.back();
              },
               child: Container(
                 width: 43,
                 height: 42,
                 decoration: BoxDecoration(
                   color:Colors.black, // dark background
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
              Spacer(),
              Center(
                child: Container(
                  padding: EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.black,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ksizedbox10,
                        Text("Verify Email Address",
                            style: primaryFont.copyWith(
                    
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                              color:AppColors.textWhite,
                            )),
                        SizedBox(height: 10),
                        Text("We Have Sent Code To Your Email address",
                            style: primaryFont.copyWith(
                              color: Colors.grey,
                              fontSize: 12,
                            )
                            ),
                        SizedBox(height: 25),
                        Text("abcxyz@gmail.com",
                          style: primaryFont.copyWith(
                              color: Colors.grey,
                              fontSize: 12,
                            )
                            ),
                        SizedBox(height: 24),
                        PinCodeTextField(
                          appContext: context,
                          length: 4,
                          controller: otpController,
                          onChanged: (value) {},
                          obscureText: false,
                          animationType: AnimationType.fade,
                          pinTheme: PinTheme(
                            shape: PinCodeFieldShape.box,
                            borderRadius: BorderRadius.circular(10),
                            fieldHeight: 50,
                            fieldWidth: 50,
                            activeColor: Colors.white54,
                            inactiveColor: Colors.white54,
                            selectedColor: Colors.white54,
                          ),
                          textStyle: TextStyle(color: Colors.white),
                        ),
                        SizedBox(height: 30),
                        GestureDetector(
                          onTap: (){
                            //Get.to(AddyourbagScreen());
                          },
                          child: Container(
                            height: 50,
                            width:double.infinity ,
                            decoration: BoxDecoration(
                              color: Color(0xff1B1E20),
                              borderRadius: BorderRadius.circular(15)
                            ),
                            child: Center(
                              child: Text("Verify",
                              style: primaryFont.copyWith(
                                color: AppColors.textWhite,
                                fontWeight: FontWeight.w500
                              ),
                              ),
                            ),
                          ),
                        ),
                        // ElevatedButton(
                        //   onPressed: () {
                        //     // Handle verification logic
                        //   },
                        //   style: ElevatedButton.styleFrom(
                        //     backgroundColor: Colors.white,
                        //     foregroundColor: Colors.black,
                        //     minimumSize: Size(double.infinity, 50),
                        //   ),
                        //   child: Text("Verify"),
                        // ),
                        SizedBox(height: 20),
                        Container(
                          height: 50,
                          width:double.infinity ,
                          decoration: BoxDecoration(
                            color: Color(0xff1B1E20),
                            borderRadius: BorderRadius.circular(15)
                          ),
                          child: Center(
                            child: Text("Send Again",
                            style: primaryFont.copyWith(
                              color: AppColors.textWhite,
                              fontWeight: FontWeight.w500
                            ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}
