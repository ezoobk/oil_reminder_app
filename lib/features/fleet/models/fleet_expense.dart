import 'dart:typed_data';

import 'package:flutter/material.dart';

/// What the money was spent on; matches vehicle_expenses.category.
enum ExpenseCategory {
  oil('زيت وفلاتر', Icons.water_drop_outlined),
  fuel('وقود', Icons.local_gas_station_outlined),
  maintenance('صيانة', Icons.build_outlined),
  tires('إطارات', Icons.trip_origin),
  documents('وثائق ورسوم', Icons.description_outlined),
  other('أخرى', Icons.more_horiz);

  const ExpenseCategory(this.label, this.icon);

  final String label;
  final IconData icon;

  static ExpenseCategory fromName(String? name) => ExpenseCategory.values
      .firstWhere((c) => c.name == name, orElse: () => ExpenseCategory.other);
}

/// One expense on one vehicle (fuel, tyres, a repair, a fee...).
class FleetExpense {
  const FleetExpense({
    required this.id,
    required this.vehicleId,
    required this.category,
    required this.amountLyd,
    required this.spentOn,
    this.odometerKm,
    this.description = '',
    this.vendor = '',
    this.receiptPath,
    this.synced = false,
    this.pendingPhoto,
  });

  /// A UUID, so the same row can be sent to the server more than once.
  final String id;
  final String vehicleId;
  final ExpenseCategory category;
  final double amountLyd;
  final DateTime spentOn;
  final int? odometerKm;
  final String description;
  final String vendor;

  /// The invoice photo in the private bucket car-photos, if any.
  final String? receiptPath;

  /// False until the server has the row.
  final bool synced;

  /// An invoice photo that could not be sent yet; the service keeps it
  /// on the phone and sends it on the next sync. Never stored in the row.
  final Uint8List? pendingPhoto;

  /// No expense comes near this; anything above is a typing slip.
  static const double maxAmountLyd = 10000000;

  String get title =>
      description.trim().isNotEmpty ? description.trim() : category.label;

  FleetExpense copyWith({bool? synced, String? receiptPath}) => FleetExpense(
        id: id,
        vehicleId: vehicleId,
        category: category,
        amountLyd: amountLyd,
        spentOn: spentOn,
        odometerKm: odometerKm,
        description: description,
        vendor: vendor,
        receiptPath: receiptPath ?? this.receiptPath,
        synced: synced ?? this.synced,
      );

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// The row for public.vehicle_expenses.
  Map<String, dynamic> toRow() => {
        'id': id,
        'vehicle_id': vehicleId,
        'category': category.name,
        'amount_lyd': amountLyd,
        'spent_on': _date(spentOn),
        'odometer_km': odometerKm,
        'description': description.trim(),
        'vendor': vendor.trim(),
        'receipt_path': receiptPath,
      };

  factory FleetExpense.fromRow(Map<String, dynamic> row) => FleetExpense(
        id: row['id'] as String,
        vehicleId: row['vehicle_id'] as String,
        category: ExpenseCategory.fromName(row['category'] as String?),
        amountLyd: (row['amount_lyd'] as num?)?.toDouble() ?? 0,
        spentOn: DateTime.tryParse(row['spent_on'] as String? ?? '') ??
            DateTime.now(),
        odometerKm: (row['odometer_km'] as num?)?.toInt(),
        description: row['description'] as String? ?? '',
        vendor: row['vendor'] as String? ?? '',
        receiptPath: row['receipt_path'] as String?,
        synced: true,
      );

  Map<String, dynamic> toJson() => {...toRow(), 'synced': synced};

  factory FleetExpense.fromJson(Map<String, dynamic> json) =>
      FleetExpense.fromRow(json).copyWith(synced: json['synced'] == true);
}

/// «1,250.500 د.ل» → shown without the thousandths when they are zero.
String formatLyd(double amount) {
  final whole = amount.truncate();
  final fraction = ((amount - whole) * 1000).round();
  final digits = whole.toString();
  final grouped = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) grouped.write(',');
    grouped.write(digits[i]);
  }
  final text = fraction == 0
      ? grouped.toString()
      : '$grouped.${fraction.toString().padLeft(3, '0')}';
  return '$text د.ل';
}
