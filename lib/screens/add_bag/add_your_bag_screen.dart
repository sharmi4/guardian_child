import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sound_analysis_app/constant/app_fonts.dart';
import 'package:sound_analysis_app/controller/add_bag/add_bag_controller.dart';
import 'package:sound_analysis_app/model/add_bag/add_bag_model.dart';
import 'package:uuid/uuid.dart';

class AddyourbagScreen extends StatefulWidget {
  const AddyourbagScreen({super.key});

  @override
  State<AddyourbagScreen> createState() => _AddyourbagScreenState();
}

class _AddyourbagScreenState extends State<AddyourbagScreen> {
  final AddBagController controller = Get.put(AddBagController());

  @override
  void initState() {
    super.initState();
    controller.getBagList();
  }

  String generateBagUniqueId() {
    final uuid = Uuid();
    return "BAG-${uuid.v4().substring(0, 8).toUpperCase()}";
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white70),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.white30),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.purpleAccent),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              /// 🔹 HEADER
              Row(
                children: const [
                  CircleAvatar(
                    backgroundImage: AssetImage(
                      'assets/images/profile_image.png',
                    ),
                    radius: 20,
                  ),
                  SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Good Morning,",
                        style: TextStyle(color: Colors.white70),
                      ),
                      Text(
                        "Natarajan Perumal",
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  Spacer(),
                  Icon(Icons.help_outline, color: Colors.white54),
                ],
              ),

              const SizedBox(height: 50),

              /// 🔹 TITLE
              Text(
                "Welcome to\nGuardian Angel!",
                textAlign: TextAlign.center,
                style: primaryFont.copyWith(
                  fontSize: 26,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 10),

              Text(
                "Connect your AI Smart Bag and stay safe",
                style: primaryFont.copyWith(color: Colors.white60),
              ),

              const SizedBox(height: 40),

              /// 🔹 BAG DROPDOWN
              Obx(() {
                return DropdownButtonFormField<int>(
                  dropdownColor: Colors.grey[900],
                  decoration: _inputDecoration("Select Bag"),
                  value:
                      controller.selectedBagId.value == 0
                          ? null
                          : controller.selectedBagId.value,
                  items:
                      controller.getbaglistdata.map((bag) {
                        return DropdownMenuItem<int>(
                          value: bag.id,
                          child: Text(
                            bag.bagName,
                            style: const TextStyle(color: Colors.white),
                          ),
                        );
                      }).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      controller.selectedBagId.value = value;
                    }
                  },
                );
              }),

              const SizedBox(height: 20),

              /// 🔹 SKU (READ ONLY)
              Obx(() {
                final selectedBag = controller.getbaglistdata.firstWhereOrNull(
                  (b) => b.id == controller.selectedBagId.value,
                );

                return TextFormField(
                  readOnly: true,
                  style: const TextStyle(color: Colors.white),
                  decoration: _inputDecoration("Bag SKU"),
                  controller: TextEditingController(
                    text: selectedBag?.skuNumber ?? '',
                  ),
                );
              }),

              const SizedBox(height: 40),

              /// 🔹 ADD BAG BUTTON
              Obx(() {
                return SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed:
                        controller.isLoading.value
                            ? null
                            : () async {
                              if (controller.selectedBagId.value == 0) {
                                Get.rawSnackbar(
                                  backgroundColor: Colors.red,
                                  messageText: const Text(
                                    'Please select a bag',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                );
                                return;
                              }

                              if (controller.getbaglistdata.isEmpty) {
                                Get.rawSnackbar(
                                  backgroundColor: Colors.orange,
                                  messageText: const Text(
                                    'Bag list is still loading. Please wait a moment.',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                );
                                return;
                              }

                              final selectedBag = controller.getbaglistdata
                                  .firstWhereOrNull(
                                    (b) =>
                                        b.id == controller.selectedBagId.value,
                                  );

                              if (selectedBag == null) {
                                Get.rawSnackbar(
                                  backgroundColor: Colors.red,
                                  messageText: const Text(
                                    'Selected bag was not found. Please try again.',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                );
                                return;
                              }

                              final addBagModel = AddBagModel(
                                unique_id: generateBagUniqueId(),
                                bag_name: selectedBag.bagName,
                                sku_number: selectedBag.skuNumber,
                              );

                              await controller.addBag(addbagmodel: addBagModel);
                            },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.purpleAccent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child:
                        controller.isLoading.value
                            ? const CircularProgressIndicator(
                              color: Colors.white,
                            )
                            : const Text(
                              'Add Bag',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}
