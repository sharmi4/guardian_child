import 'package:dio/dio.dart';
import 'package:http/http.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sound_analysis_app/getUnsafeDio.dart';
import 'package:sound_analysis_app/network/baseurl/base_url.dart';

class GetBagListApiService extends BaseUrl {

  Future  GetbaglistApiService() async {
    try {
      final dio = getUnsafeDio();

      final prefs = await SharedPreferences.getInstance();
      String? authtoken = prefs.getString("auth_token");

      print("TOKEN => $authtoken");

      final response = await dio.get(
        getbaglist,
        options: Options(
          headers: {
            "Accept": "application/json",
            "Authorization": "Bearer $authtoken",
          },
          validateStatus: (status) => status != null && status <= 500,
        ),
      );

      print("STATUS => ${response.statusCode}");
      print("DATA => ${response.data}");

      return response;
    } catch (e) {
      print("API ERROR => $e");
      return null;
    }
  }
}
