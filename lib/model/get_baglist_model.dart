class BagListModel {
  final bool status;
  final int count;
  final List<BagData> bags;

  BagListModel({
    required this.status,
    required this.count,
    required this.bags,
  });

  factory BagListModel.fromJson(Map<String, dynamic> json) {
    return BagListModel(
      status: json['status'] ?? false,
      count: json['count'] ?? 0,
      bags: json['bags'] != null
          ? List<BagData>.from(
              json['bags'].map((x) => BagData.fromJson(x)),
            )
          : [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'status': status,
      'count': count,
      'bags': bags.map((x) => x.toJson()).toList(),
    };
  }
}

class BagData {
  final int id;
  final String modelName;
  final String skuNumber;
  final String bagName;
  final String categoryName;
  final String cameraType;

  BagData({
    required this.id,
    required this.modelName,
    required this.skuNumber,
    required this.bagName,
    required this.categoryName,
    required this.cameraType,
  });

  factory BagData.fromJson(Map<String, dynamic> json) {
    return BagData(
      id: json['id'] ?? 0,
      modelName: json['model_name'] ?? '',
      skuNumber: json['sku_number'] ?? '',
      bagName: json['bag_name'] ?? '',
      categoryName: json['category_name'] ?? '',
      cameraType: json['camera_type'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'model_name': modelName,
      'sku_number': skuNumber,
      'bag_name': bagName,
      'category_name': categoryName,
      'camera_type': cameraType,
    };
  }
}
