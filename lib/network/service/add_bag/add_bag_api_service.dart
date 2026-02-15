import 'dart:io';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sound_analysis_app/getUnsafeDio.dart';
import 'package:sound_analysis_app/model/add_bag/add_bag_model.dart';
import 'package:sound_analysis_app/network/baseurl/base_url.dart';

class AddBagApiService extends BaseUrl {


  Future addBagApiService({required AddBagModel addbagmodel})async{

    dynamic responseJson;
    try{
       final dio = getUnsafeDio();
      final prefs = await SharedPreferences.getInstance();

      String?authtoken = prefs.getString('auth_token');
      var response = await dio.post(
  addbagUrl,
  options: Options(
    headers: {
      "Accept": "application/json",
      "Content-Type": "application/json",
      "Authorization": "Bearer $authtoken",
    },
     validateStatus: (status) => status != null && status <= 500,
  ),
  data: {
    "sku_number": addbagmodel.sku_number,
    "unique_id": addbagmodel.unique_id,
    "bag_name": addbagmodel.bag_name,
  },
);

      print(":::::::::::::::Add Bag Api Service:::::::<Status Code>::::::::::::");
      print(response.statusCode);
      print(response.data);
      responseJson = response;
      
      
    }
    on SocketException{
      print("no internet");
    }
    return responseJson;

  }
}
