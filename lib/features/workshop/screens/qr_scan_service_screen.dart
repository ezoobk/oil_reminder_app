import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../models/oil_reminder_config.dart';
import '../../../models/user_settings.dart';
import '../../../services/reminder_calculator.dart';
import '../../../theme/addad_theme.dart';
import '../../../widgets/oil_combo_field.dart';
import '../models/workshop_models.dart';
import '../services/loyalty_engine.dart';
import '../services/workshop_outbox.dart';
import '../services/workshop_remote.dart';
import '../services/workshop_storage_service.dart';

class QrScanServiceScreen extends StatefulWidget {
  const QrScanServiceScreen({
    super.key,
    required this.workshop,
    required this.staffAccount,
    required this.rules,
    required this.existingRecords,
    required this.storage,
    this.initialQrData,
    this.remote,
    this.outbox,
  });

  final WorkshopProfile workshop;
  final UserAccount staffAccount;
  final List<LoyaltyRule> rules;
  final List<WorkshopServiceRecord> existingRecords;
  final WorkshopStorageService storage;
  final CarQrData? initialQrData;

  /// When set and enabled, the change is recorded on the server, which
  /// counts the visit and the reward.
  final WorkshopRemote? remote;

  /// With a queue, a change that cannot reach the server waits on the device.
  final WorkshopOutbox? outbox;

  @override
  State<QrScanServiceScreen> createState() => _QrScanServiceScreenState();
}

class _QrScanServiceScreenState extends State<QrScanServiceScreen> {
  final _manualInputCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  final _odometerCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  MobileScannerController? _scannerController;
  bool _showCamera = false;
  bool _saving = false;
  String? _scanError;

  CarQrData? _qrData;
  LocalCarMatch? _localMatch;
  LoyaltyEvaluationResult? _loyaltyEval;
  bool _applyReward = true;
  LoyaltyRule? _selectedReward;

  bool get _onServer =>
      widget.remote?.isEnabledFor(widget.workshop.id) ?? false;

  /// One id per change on this screen, so a retry after a lost connection
  /// does not record it twice.
  final String _logId = const Uuid().v4();

  DateTime _servicedAt = DateTime.now();
  WorkshopServiceKind _kind = WorkshopServiceKind.oilChange;
  bool get _isOil => _kind.isOilChange;

  /// This visit goes on the loyalty card (the workshop's card rules).
  bool get _countsOnCard => widget.workshop.loyaltyAnyService || _isOil;
  String _oilBrand = '';
  String _oilType = '5W-30';
  bool _oilFilterChanged = true;
  bool _airFilterChanged = false;
  int _nextIntervalKm = 5000;
  int _nextIntervalMonths = 6;

  bool get _supportsCamera {
    if (kIsWeb) return true;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialQrData != null) {
      _applyParsedQrData(widget.initialQrData!);
    } else if (_supportsCamera) {
      _showCamera = true;
      _scannerController = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
      );
    }
  }

  @override
  void dispose() {
    _scannerController?.dispose();
    _manualInputCtrl.dispose();
    _phoneCtrl.dispose();
    _odometerCtrl.dispose();
    _priceCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _applyParsedQrData(CarQrData parsed) async {
    setState(() {
      _scanError = null;
      _showCamera = false;
    });

    final match = await widget.storage.lookupLocalCustomerCar(parsed);
    final completedVisits = LoyaltyEngine.countCompletedVisits(
      records: widget.existingRecords,
      scope: widget.workshop.loyaltyTrackingScope,
      anyService: widget.workshop.loyaltyAnyService,
      expiryMonths: widget.workshop.loyaltyExpiryMonths,
      carCode: parsed.code,
      carId: parsed.carId.isNotEmpty ? parsed.carId : (match?.car.id ?? ''),
      customerUsername: parsed.username.isNotEmpty
          ? parsed.username
          : (match?.account.username ?? ''),
    );
    final eval = LoyaltyEngine.evaluate(
      rules: widget.rules,
      completedVisits: completedVisits,
    );

    if (!mounted) return;
    setState(() {
      _qrData = parsed;
      _localMatch = match;
      _loyaltyEval = eval;
      _selectedReward =
          eval.earnedRewards.isNotEmpty ? eval.earnedRewards.first : null;
      _applyReward = _selectedReward != null;

      if (match != null) {
        final car = match.car;
        _odometerCtrl.text = car.currentKm.toString();
        _oilBrand = car.lastFilledOilBrand;
        final lastType = car.lastFilledOilType;
        if (lastType.isNotEmpty) _oilType = lastType;
        _nextIntervalKm = car.intervalKm;
        _nextIntervalMonths = car.intervalMonths;
      }
    });
  }

  bool _resolving = false;

  void _handleRawCode(String raw) {
    final parsed = ReminderCalculator.parseCarQrPayload(raw);
    if (parsed == null) {
      setState(() {
        _scanError =
            'الكود غير صالح. امسح «رمز سيارتك» من تطبيق الزبون، أو اكتب الرمز الظاهر تحته (مثل ADD-7KQ4-M2XP).';
      });
      return;
    }
    if (parsed.isToken) {
      _resolveToken(parsed.token);
      return;
    }
    _applyParsedQrData(parsed);
  }

  Future<void> _applyResolved(ResolvedCar car) async {
    await _applyParsedQrData(car.data);
    if (!mounted) return;
    setState(() {
      if (car.oilBrand.isNotEmpty) _oilBrand = car.oilBrand;
      if (car.oilType.isNotEmpty) _oilType = car.oilType;
      if (car.intervalKm != null) _nextIntervalKm = car.intervalKm!;
      if (car.intervalMonths != null) {
        _nextIntervalMonths = car.intervalMonths!;
      }
    });
  }

  /// The customer's registered phone, exactly: the server returns their cars.
  Future<void> _searchByPhone() async {
    if (_resolving) return;
    final phone = _phoneCtrl.text.trim();
    if (phone.isEmpty) return;
    final remote = widget.remote;
    if (remote == null || !remote.isEnabledFor(widget.workshop.id)) {
      setState(() => _scanError =
          'البحث بالهاتف يعمل عبر الخادم. سجّل الدخول بحساب الورشة وأنت متصل بالإنترنت.');
      return;
    }
    setState(() {
      _resolving = true;
      _scanError = null;
    });
    try {
      final cars = await remote.findCarsByPhone(phone);
      if (!mounted) return;
      if (cars.isEmpty) {
        setState(() => _scanError =
            'لا يوجد زبون مسجّل بهذا الرقم، أو ليس له سيارة في التطبيق بعد.');
        return;
      }
      // The search is over while the person chooses.
      setState(() => _resolving = false);
      final car = cars.length == 1 ? cars.single : await _pickCar(cars);
      if (car == null || !mounted) return;
      setState(() => _showCamera = false);
      await _applyResolved(car);
    } on WorkshopRemoteRejected catch (e) {
      if (mounted) setState(() => _scanError = e.arabicMessage);
    } catch (_) {
      if (mounted) {
        setState(() => _scanError =
            'تعذّر الاتصال بالخادم للبحث. تأكد من الإنترنت وحاول مجدداً.');
      }
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  Future<ResolvedCar?> _pickCar(List<ResolvedCar> cars) {
    return showModalBottomSheet<ResolvedCar>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'أي سيارة؟',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            for (final c in cars)
              ListTile(
                leading: const Icon(Icons.directions_car_outlined),
                title: Text(c.data.displayCarName),
                subtitle: c.data.plate.isEmpty
                    ? null
                    : Text('اللوحة ${c.data.plate}'),
                onTap: () => Navigator.pop(ctx, c),
              ),
          ],
        ),
      ),
    );
  }

  /// The car code means nothing by itself: the server says which car it is.
  Future<void> _resolveToken(String token) async {
    if (_resolving) return;
    final remote = widget.remote;
    if (remote == null || !remote.isEnabledFor(widget.workshop.id)) {
      setState(() => _scanError =
          'هذا الرمز يُقرأ عبر الخادم. سجّل الدخول بحساب الورشة وأنت متصل بالإنترنت.');
      return;
    }
    setState(() {
      _resolving = true;
      _scanError = null;
      _showCamera = false;
    });
    try {
      final car = await remote.resolveCarQr(token);
      if (!mounted) return;
      await _applyResolved(car);
    } on WorkshopRemoteRejected catch (e) {
      if (mounted) setState(() => _scanError = e.arabicMessage);
    } catch (_) {
      if (mounted) {
        setState(() => _scanError =
            'تعذّر الاتصال بالخادم لقراءة الرمز. تأكد من الإنترنت وامسحه مجدداً.');
      }
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  void _resetToScan() {
    setState(() {
      _qrData = null;
      _localMatch = null;
      _loyaltyEval = null;
      _selectedReward = null;
      _scanError = null;
      if (_supportsCamera) {
        _scannerController ??= MobileScannerController(
          detectionSpeed: DetectionSpeed.noDuplicates,
        );
        _showCamera = true;
      }
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _servicedAt,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (picked != null) {
      setState(() => _servicedAt = picked);
    }
  }

  Future<void> _submitService() async {
    if (_saving || _qrData == null) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final odometer = int.tryParse(_odometerCtrl.text.trim());
    if (odometer == null || odometer < 0) return;

    final price = double.tryParse(_priceCtrl.text.trim());
    final rewardToApply = _applyReward ? _selectedReward : null;

    setState(() => _saving = true);
    final remote = widget.remote;
    if (remote != null && remote.isEnabledFor(widget.workshop.id)) {
      await _submitRemote(remote, odometer: odometer, price: price);
      return;
    }
    try {
      final result = await widget.storage.recordOilChangeService(
        workshop: widget.workshop,
        staffAccount: widget.staffAccount,
        qrData: _qrData!,
        servicedAt: _servicedAt,
        odometerKm: odometer,
        oilBrand: _oilBrand,
        oilType: _oilType,
        oilFilterChanged: _oilFilterChanged,
        airFilterChanged: _airFilterChanged,
        nextIntervalKm: _nextIntervalKm,
        nextIntervalMonths: _nextIntervalMonths,
        notes: _notesCtrl.text,
        price: price,
        appliedReward: _countsOnCard ? rewardToApply : null,
        kind: _kind,
      );

      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذر حفظ بيانات الخدمة'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _submitRemote(
    WorkshopRemote remote, {
    required int odometer,
    required double? price,
  }) async {
    final qr = _qrData!;
    void fail(String message) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
    }

    if (!Uuid.isValidUUID(
        fromString: qr.carId, validationMode: ValidationMode.nonStrict)) {
      fail('هذا رمز قديم. اطلب من الزبون فتح التطبيق ليحدّث رمز سيارته، '
          'ثم امسحه مجدداً.');
      return;
    }
    try {
      final res = await remote.recordOilChange(
        logId: _logId,
        vehicleId: qr.carId,
        odometerKm: odometer,
        performedOn: _servicedAt,
        oilBrand: _oilBrand,
        oilType: _oilType,
        oilFilterChanged: _oilFilterChanged,
        airFilterChanged: _airFilterChanged,
        nextIntervalKm: _nextIntervalKm,
        nextIntervalMonths: _nextIntervalMonths,
        notes: _notesCtrl.text.trim(),
        costLyd: price,
        kind: _kind,
      );
      if (!mounted) return;
      Navigator.of(context).pop(RecordServiceResult(
        record: WorkshopServiceRecord(
          id: _logId,
          workshopId: widget.workshop.id,
          customerUsername: qr.username,
          carId: qr.carId,
          carCode: qr.code,
          carSummary: qr.displayCarName,
          plateNumber: qr.plate,
          servicedAt: _servicedAt,
          odometerKm: odometer,
          oilBrand: _isOil ? _oilBrand : '',
          oilType: _isOil ? _oilType : '',
          oilFilterChanged: _isOil && _oilFilterChanged,
          airFilterChanged: _airFilterChanged,
          nextIntervalKm: _nextIntervalKm,
          nextIntervalMonths: _nextIntervalMonths,
          price: price,
          visitNumber: res.visitNumber ?? 0,
          appliedRewardLabel: res.rewards.join(' + '),
          serviceKind: _kind,
        ),
        syncedToLocalCustomerCar: false,
        pendingApproval: res.isPending,
      ));
    } on WorkshopRemoteRejected catch (e) {
      fail(e.arabicMessage);
    } catch (_) {
      final outbox = widget.outbox;
      if (outbox == null) {
        fail('لا اتصال بالخادم، فلم تُحفظ التغييرة. تأكد من الاتصال واضغط '
            'حفظ مرة أخرى.');
        return;
      }
      await outbox.add(
        widget.workshop.id,
        QueuedChange(
          logId: _logId,
          vehicleId: qr.carId,
          carSummary: qr.displayCarName,
          odometerKm: odometer,
          performedOn: _servicedAt,
          oilBrand: _oilBrand,
          oilType: _oilType,
          oilFilterChanged: _oilFilterChanged,
          airFilterChanged: _airFilterChanged,
          nextIntervalKm: _nextIntervalKm,
          nextIntervalMonths: _nextIntervalMonths,
          notes: _notesCtrl.text.trim(),
          costLyd: price,
          kind: _kind,
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(RecordServiceResult(
        record: WorkshopServiceRecord(
          id: _logId,
          workshopId: widget.workshop.id,
          carId: qr.carId,
          carCode: qr.code,
          carSummary: qr.displayCarName,
          servicedAt: _servicedAt,
          odometerKm: odometer,
          oilType: _isOil ? _oilType : '',
          visitNumber: 0,
          serviceKind: _kind,
        ),
        syncedToLocalCustomerCar: false,
        queued: true,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _qrData == null ? 'مسح كود السيارة (QR)' : 'تسجيل تغييرة الزيت',
        ),
        actions: [
          if (_qrData != null)
            TextButton.icon(
              onPressed: _resetToScan,
              icon: const Icon(Icons.qr_code_scanner, size: 18),
              label: const Text('مسح آخر'),
            ),
        ],
      ),
      body: SafeArea(
        child: _qrData == null
            ? _buildScannerView(colorScheme)
            : _buildServiceForm(colorScheme),
      ),
    );
  }

  Widget _buildScannerView(ColorScheme colorScheme) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_showCamera && _scannerController != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: 270,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MobileScanner(
                    controller: _scannerController,
                    onDetect: (capture) {
                      for (final barcode in capture.barcodes) {
                        final raw = barcode.rawValue;
                        if (raw != null && raw.trim().isNotEmpty) {
                          _handleRawCode(raw);
                          break;
                        }
                      }
                    },
                    errorBuilder: (context, error) {
                      return Container(
                        color: colorScheme.surfaceContainerHighest,
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.videocam_off_outlined,
                              size: 42,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'تعذر تشغيل الكاميرا على هذا الجهاز.\nيمكنك لصق بيانات رمز QR أو إدخال كود السيارة يدوياً بالأسفل.',
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  Center(
                    child: Container(
                      width: 190,
                      height: 190,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.85),
                          width: 2.5,
                        ),
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.qr_code_2,
                  size: 52,
                  color: colorScheme.primary,
                ),
                const SizedBox(height: 8),
                const Text(
                  'أدخل كود السيارة أو الصق بيانات رمز QR المنسوخة من حساب الزبون',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (_scanError != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _scanError!,
              style: TextStyle(color: colorScheme.onErrorContainer),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'إدخال أو لصق الكود يدوياً',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _manualInputCtrl,
                  textDirection: TextDirection.ltr,
                  maxLines: 3,
                  minLines: 1,
                  decoration: const InputDecoration(
                    labelText: 'كود السيارة أو محتوى QR',
                    hintText: 'مثال: ADD-7KQ4-M2XP',
                    prefixIcon: Icon(Icons.qr_code),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => _handleRawCode(_manualInputCtrl.text),
                  icon: const Icon(Icons.search),
                  label: const Text('قراءة بيانات السيارة'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'أو ابحث برقم هاتف الزبون',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  'الرقم المسجّل في حسابه كاملاً. تظهر سياراته لتختار منها.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    labelText: 'رقم هاتف الزبون',
                    hintText: '0912345678',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                  onSubmitted: (_) => _searchByPhone(),
                ),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: _resolving ? null : _searchByPhone,
                  icon: _resolving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.person_search_outlined),
                  label: const Text('بحث'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildServiceForm(ColorScheme colorScheme) {
    final qr = _qrData!;
    final eval = _loyaltyEval!;
    final carName = _localMatch?.car.carName ?? qr.displayCarName;

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Card(
            elevation: 0,
            color: colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: colorScheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: colorScheme.primaryContainer,
                        foregroundColor: colorScheme.onPrimaryContainer,
                        child: const Icon(Icons.directions_car),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              carName,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            if (qr.username.isNotEmpty)
                              Text(
                                'الزبون: @${qr.username}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: colorScheme.primary),
                              ),
                          ],
                        ),
                      ),
                      if (_countsOnCard)
                        Chip(
                          label: Text('الزيارة #${eval.upcomingVisitNumber}'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (qr.code.isNotEmpty)
                        _InfoPill(label: 'الكود: ${qr.code}'),
                      if (qr.plate.isNotEmpty)
                        _InfoPill(label: 'اللوحة: ${qr.plate}'),
                      if (_localMatch != null)
                        const _InfoPill(label: 'مرتبط بحساب محلي'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'نوع الخدمة',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final k in WorkshopServiceKind.values)
                ChoiceChip(
                  label: Text(k.arabicLabel),
                  selected: _kind == k,
                  onSelected: (_) => setState(() => _kind = k),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (!_countsOnCard) ...[
            Text(
              'هذه الخدمة لا تُحتسب على بطاقة الولاء: ورشتك تحتسب تغيير الزيت فقط.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 12),
          ] else if (eval.hasEarnedReward) ...[
            Material(
              color: AddadColors.goldBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: AddadColors.gold, width: 1.5),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: const BoxDecoration(
                              color: AddadColors.gold,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.card_giftcard,
                              color: AddadColors.petrol,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'مكافأة ولاء مستحقة',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF5E3E06),
                                  ),
                                ),
                                Text(
                                  'تنبيه ولاء: الزبون في التغييرة رقم ${eval.upcomingVisitNumber}! '
                                  'ويستحق ${eval.earnedRewards.map((r) => r.rewardSummary).join(' و')}.',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.6,
                                    color: Color(0xFF5E3E06),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    // On the server the reward is recorded with the visit.
                    if (!_onServer && eval.earnedRewards.length > 1) ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<LoyaltyRule>(
                        initialValue: _selectedReward,
                        decoration: const InputDecoration(
                          labelText: 'اختر المكافأة المراد صرفها',
                        ),
                        items: eval.earnedRewards
                            .map(
                              (r) => DropdownMenuItem(
                                value: r,
                                child: Text('${r.title} (${r.rewardSummary})'),
                              ),
                            )
                            .toList(),
                        onChanged: (val) =>
                            setState(() => _selectedReward = val),
                      ),
                    ],
                    if (!_onServer)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _applyReward,
                        onChanged: (val) =>
                            setState(() => _applyReward = val ?? false),
                        title: Text(
                          'تطبيق وصرف المكافأة الآن (${_selectedReward?.rewardSummary ?? ''})',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ] else if (eval.nextRule != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colorScheme.secondaryContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.loyalty_outlined,
                    color: colorScheme.onSecondaryContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'الزيارات السابقة: ${eval.completedVisits} • بعد هذه التغييرة سيبقى ${(eval.visitsUntilNextRule! - 1).clamp(0, 999)} تغييرات للحصول على: ${eval.nextRule!.rewardSummary}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSecondaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          TextFormField(
            controller: _odometerCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'قراءة العداد الحالية (كم) *',
              prefixIcon: Icon(Icons.speed_outlined),
            ),
            validator: (value) {
              final numVal = int.tryParse((value ?? '').trim());
              if (numVal == null || numVal < 0) {
                return 'أدخل قراءة عداد صحيحة';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: _pickDate,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: _isOil ? 'تاريخ التغيير' : 'تاريخ الخدمة',
                prefixIcon: const Icon(Icons.calendar_today_outlined),
              ),
              child: Text(ReminderCalculator.formatArabicDate(_servicedAt)),
            ),
          ),
          const SizedBox(height: 12),
          if (_isOil) ...[
            OilComboField(
              key: ValueKey('brand-${qr.code}'),
              labelText: 'ماركة / اسم الزيت (اختياري)',
              hintText: 'اختر ماركة الزيت',
              options: OilOptions.brands,
              initialValue: _oilBrand,
              prefixIcon: Icons.local_gas_station_outlined,
              customHintText: 'اكتب اسم الزيت',
              onChanged: (val) => _oilBrand = val,
            ),
            const SizedBox(height: 12),
            OilComboField(
              key: ValueKey('type-${qr.code}'),
              labelText: 'نوع / لزوجة الزيت *',
              hintText: 'اختر لزوجة الزيت',
              options: OilOptions.viscosities,
              initialValue: _oilType,
              prefixIcon: Icons.oil_barrel_outlined,
              isRequired: true,
              requiredMessage: 'يرجى اختيار نوع / لزوجة الزيت',
              customHintText: 'مثال: 5W-30',
              onChanged: (val) => _oilType = val,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('فلتر الزيت'),
                    value: _oilFilterChanged,
                    onChanged: (v) =>
                        setState(() => _oilFilterChanged = v ?? false),
                  ),
                ),
                Expanded(
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('فلتر الهواء'),
                    value: _airFilterChanged,
                    onChanged: (v) =>
                        setState(() => _airFilterChanged = v ?? false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'التغيير القادم بعد',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
            ),
            const SizedBox(height: 8),
            _IntervalChips(
              label: 'المسافة',
              values: {3000, 5000, 7000, 10000, _nextIntervalKm}.toList()
                ..sort(),
              selected: _nextIntervalKm,
              labelOf: (km) => ReminderCalculator.formatNumber(km),
              onSelected: (km) => setState(() => _nextIntervalKm = km),
            ),
            const SizedBox(height: 8),
            _IntervalChips(
              label: 'المدة',
              values: {3, 6, 9, 12, _nextIntervalMonths}.toList()..sort(),
              selected: _nextIntervalMonths,
              labelOf: (m) => m == 12
                  ? '12 شهراً'
                  : m >= 3 && m <= 10
                      ? '$m أشهر'
                      : '$m شهر',
              onSelected: (m) => setState(() => _nextIntervalMonths = m),
            ),
          ] else
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('فلتر الهواء'),
              value: _airFilterChanged,
              onChanged: (v) => setState(() => _airFilterChanged = v ?? false),
            ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _priceCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'المبلغ / التكلفة (اختياري)',
              prefixIcon: Icon(Icons.payments_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _notesCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'ملاحظات الورشة (اختياري)',
              prefixIcon: Icon(Icons.notes_outlined),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _saving ? null : _submitService,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_circle_outline),
            label: Text(
              _countsOnCard &&
                      eval.hasEarnedReward &&
                      (_onServer || _applyReward)
                  ? 'اعتماد ${_isOil ? 'التغييرة' : 'الخدمة'} وتطبيق المكافأة'
                  : _isOil
                      ? 'اعتماد وحفظ تغييرة الزيت'
                      : 'اعتماد وحفظ الخدمة',
            ),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall,
      ),
    );
  }
}

/// One row of choices for the next change («3,000 · 5,000 · …»).
class _IntervalChips extends StatelessWidget {
  const _IntervalChips({
    required this.label,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
  });

  final String label;
  final List<int> values;
  final int selected;
  final String Function(int) labelOf;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: label,
      container: true,
      child: Row(
        children: [
          for (var i = 0; i < values.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: ChoiceChip(
                label: SizedBox(
                  width: double.infinity,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(labelOf(values[i])),
                  ),
                ),
                selected: values[i] == selected,
                showCheckmark: false,
                selectedColor: theme.colorScheme.primary,
                labelStyle: TextStyle(
                  color: values[i] == selected
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.onSurface,
                  fontWeight:
                      values[i] == selected ? FontWeight.w600 : FontWeight.w400,
                ),
                side: values[i] == selected ? BorderSide.none : null,
                onSelected: (_) => onSelected(values[i]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
