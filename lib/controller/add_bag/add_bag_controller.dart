import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sound_analysis_app/constant/app_fonts.dart';
import 'package:sound_analysis_app/model/add_bag/add_bag_model.dart';
import 'package:sound_analysis_app/model/get_baglist_model.dart';
import 'package:sound_analysis_app/network/service/add_bag/add_bag_api_service.dart';
import 'package:dio/dio.dart'as dio;
import 'package:sound_analysis_app/network/service/add_bag/get_bag_list_api_service.dart';
import 'package:sound_analysis_app/screens/home/home_screen.dart';

class AddBagController extends GetxController {

  RxBool isLoading = false.obs;

  AddBagApiService addbagapiservice = AddBagApiService();

  //get bag list 

  GetBagListApiService getbaglistApiService = GetBagListApiService();

RxList<BagData> getbaglistdata = <BagData>[].obs;


RxInt selectedBagId = 0.obs;
RxInt selectedBagno = 0.obs;


  

   getBagList()async{
    isLoading(true);
    dio.Response<dynamic> response = await getbaglistApiService.GetbaglistApiService();
    isLoading(false);
    if(response.statusCode==200&&response.data["status"]==true){
       BagListModel getbaglistmodel = BagListModel.fromJson(response.data);
        getbaglistdata.clear();

      // ✅ Add list correctly
      getbaglistdata.addAll(getbaglistmodel.bags);
    }else{

    }
    

   }


addBag({required AddBagModel addbagmodel}) async {
  isLoading(true);
  try {
    dio.Response<dynamic> response = await addbagapiservice.addBagApiService(
      addbagmodel: addbagmodel,
    );
    isLoading(false);

    if (response.statusCode == 200 && response.data["status"] == true) {
      Get.rawSnackbar(
        backgroundColor: Colors.green,
        messageText: Text(
          response.data['message'],
          style: primaryFont.copyWith(color: Colors.white),
        ),
      );
      Get.to(DashboardingScreen());
    } else {
      Get.rawSnackbar(
        backgroundColor: Colors.red,
        messageText: Text(
          response.data['message'] ?? "Failed to add bag",
          style: primaryFont.copyWith(color: Colors.white),
        ),
      );
    }
  } catch (e) {
    isLoading(false);
    Get.rawSnackbar(
      backgroundColor: Colors.red,
      messageText: Text(
        "Something went wrong: $e",
        style: primaryFont.copyWith(color: Colors.white),
      ),
    );
  }
}

}