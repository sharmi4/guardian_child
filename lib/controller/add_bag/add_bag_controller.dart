import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sound_analysis_app/constant/app_fonts.dart';
import 'package:sound_analysis_app/model/add_bag/add_bag_model.dart';
import 'package:sound_analysis_app/model/get_baglist_model.dart';
import 'package:sound_analysis_app/network/service/add_bag/add_bag_api_service.dart';

import 'package:sound_analysis_app/network/service/add_bag/get_bag_list_api_service.dart';
import 'package:sound_analysis_app/screens/home/home_screen.dart';

class AddBagController extends GetxController {
  RxBool isLoading = false.obs;

  final AddBagApiService addbagapiservice = AddBagApiService();
  final GetBagListApiService getbaglistApiService = GetBagListApiService();

  RxList<BagData> getbaglistdata = <BagData>[].obs;
  RxInt selectedBagId = 0.obs;
  RxInt selectedBagno = 0.obs;

  Future<void> getBagList() async {
    isLoading(true);
    try {
      final response = await getbaglistApiService.GetbaglistApiService();
      if (response != null && response.statusCode == 200) {
        final data = response.data;
        if (data is Map<String, dynamic> && data['status'] == true) {
          final getbaglistmodel = BagListModel.fromJson(data);
          getbaglistdata.clear();
          getbaglistdata.addAll(getbaglistmodel.bags);
          if (getbaglistdata.isNotEmpty && selectedBagId.value == 0) {
            selectedBagId.value = getbaglistdata.first.id;
          }
        } else {
          Get.rawSnackbar(
            backgroundColor: Colors.orange,
            messageText: const Text(
              'No bags were returned by the server.',
              style: TextStyle(color: Colors.white),
            ),
          );
        }
      } else {
        Get.rawSnackbar(
          backgroundColor: Colors.red,
          messageText: const Text(
            'Could not load bag list. Please try again.',
            style: TextStyle(color: Colors.white),
          ),
        );
      }
    } catch (e) {
      Get.rawSnackbar(
        backgroundColor: Colors.red,
        messageText: Text(
          'Bag list error: $e',
          style: const TextStyle(color: Colors.white),
        ),
      );
    } finally {
      isLoading(false);
    }
  }

  Future<bool> addBag({required AddBagModel addbagmodel}) async {
    isLoading(true);
    try {
      final response = await addbagapiservice.addBagApiService(
        addbagmodel: addbagmodel,
      );

      if (response != null && response.statusCode == 200) {
        final data = response.data;
        final message =
            data is Map<String, dynamic>
                ? (data['message'] ?? 'Bag added successfully')
                : 'Bag added successfully';

        if (data is Map<String, dynamic> && data['status'] == true) {
          Get.rawSnackbar(
            backgroundColor: Colors.green,
            messageText: Text(
              message,
              style: primaryFont.copyWith(color: Colors.white),
            ),
          );
          Get.offAll(() => const DashboardingScreen());
          return true;
        }

        Get.rawSnackbar(
          backgroundColor: Colors.red,
          messageText: Text(
            message,
            style: primaryFont.copyWith(color: Colors.white),
          ),
        );
        return false;
      }

      Get.rawSnackbar(
        backgroundColor: Colors.red,
        messageText: const Text(
          'Unable to add bag right now. Please try again.',
          style: TextStyle(color: Colors.white),
        ),
      );
      return false;
    } catch (e) {
      Get.rawSnackbar(
        backgroundColor: Colors.red,
        messageText: Text(
          'Something went wrong: $e',
          style: const TextStyle(color: Colors.white),
        ),
      );
      return false;
    } finally {
      isLoading(false);
    }
  }
}
