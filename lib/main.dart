import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const KarigarApp());
}

bool isWorkerCurrentlyActive(Map<String, dynamic> data) {
  final now = DateTime.now();
  final paidUntilTs = data['paidUntil'] as Timestamp?;
  if (paidUntilTs != null) return now.isBefore(paidUntilTs.toDate());
  final trialEndsTs = data['freeTrialEndsAt'] as Timestamp?;
  if (trialEndsTs != null) return now.isBefore(trialEndsTs.toDate());
  return false;
}

DateTime? getActiveUntilDate(Map<String, dynamic> data) {
  final paidUntilTs = data['paidUntil'] as Timestamp?;
  if (paidUntilTs != null) return paidUntilTs.toDate();
  final trialEndsTs = data['freeTrialEndsAt'] as Timestamp?;
  if (trialEndsTs != null) return trialEndsTs.toDate();
  return null;
}

class KarigarApp extends StatelessWidget {
  const KarigarApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'مقامی کاریگر — بھلوال، کوٹ مومن و بیرا',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const WorkersDirectoryScreen(),
    );
  }
}

class WorkersDirectoryScreen extends StatefulWidget {
  const WorkersDirectoryScreen({super.key});
  @override
  State<WorkersDirectoryScreen> createState() => _WorkersDirectoryScreenState();
}

class _WorkersDirectoryScreenState extends State<WorkersDirectoryScreen> {
  String selectedCity = 'بھلوال سٹی';
  String selectedCategory = 'سب';
  final List<String> cities = ['بھلوال سٹی', 'کوٹ مومن', 'بیرا'];
  final List<String> categories = ['سب', 'پلمبر', 'الیکٹریشن', 'مستری', 'لکڑی کا کام'];

  String _cleanPhoneForWhatsApp(String rawPhone) {
    final digitsOnly = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.startsWith('92')) return digitsOnly;
    if (digitsOnly.startsWith('0')) return '92${digitsOnly.substring(1)}';
    return '92$digitsOnly';
  }

  Future<void> _makePhoneCall(BuildContext context, String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri(scheme: 'tel', path: cleaned);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('فون کال شروع نہیں ہو سکی۔')),
      );
    }
  }

  Future<void> _openWhatsApp(BuildContext context, String phone, String workerName) async {
    final waNumber = _cleanPhoneForWhatsApp(phone);
    final message = Uri.encodeComponent(
      'السلام علیکم $workerName صاحب، مجھے آپ کا نمبر مقامی کاریگر ایپ سے ملا ہے۔ کیا آپ کام کے لیے دستیاب ہیں؟',
    );
    final uri = Uri.parse('https://wa.me/$waNumber?text=$message');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('واٹس ایپ نہیں کھل سکا۔')),
      );
    }
  }

  Future<void> _showRatingDialog(BuildContext context, String docId, String workerName) async {
    double selectedRating = 5.0;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('$workerName کو ریٹنگ دیں'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('منتخب ریٹنگ: ${selectedRating.toStringAsFixed(1)} ★'),
                  Slider(
                    value: selectedRating,
                    min: 1.0,
                    max: 5.0,
                    divisions: 8,
                    label: selectedRating.toStringAsFixed(1),
                    onChanged: (value) => setDialogState(() => selectedRating = value),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('منسوخ'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final docRef = FirebaseFirestore.instance.collection('workers').doc(docId);
                    await FirebaseFirestore.instance.runTransaction((tx) async {
                      final snap = await tx.get(docRef);
                      if (!snap.exists) return;
                      final data = snap.data() as Map<String, dynamic>;
                      final currentSum = ((data['ratingSum'] ?? 0) as num).toDouble();
                      final currentCount = ((data['ratingCount'] ?? 0) as num).toInt();
                      tx.update(docRef, {
                        'ratingSum': currentSum + selectedRating,
                        'ratingCount': currentCount + 1,
                      });
                    });
                    if (dialogContext.mounted) Navigator.pop(dialogContext);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('آپ کی ریٹنگ شامل کر لی گئی ہے!')),
                      );
                    }
                  },
                  child: const Text('ریٹنگ محفوظ کریں'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final workersStream = FirebaseFirestore.instance
        .collection('workers')
        .where('city', isEqualTo: selectedCity)
        .snapshots();

    return Scaffold(
      appBar: AppBar(
        title: const Text('مقامی کاریگر — بھلوال، کوٹ مومن و بیرا'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const WorkerPortalScreen()),
            ),
            icon: const Icon(Icons.person_add),
            label: const Text('کاریگر اکاؤنٹ'),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: DropdownButtonFormField<String>(
              value: selectedCity,
              decoration: const InputDecoration(
                labelText: 'علاقہ / شہر منتخب کریں',
                border: OutlineInputBorder(),
              ),
              items: cities.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
              onChanged: (val) {
                if (val != null) setState(() => selectedCity = val);
              },
            ),
          ),
          SizedBox(
            height: 46,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final cat = categories[index];
                return ChoiceChip(
                  label: Text(cat),
                  selected: cat == selectedCategory,
                  onSelected: (_) => setState(() => selectedCategory = cat),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: StreamBuilder<QuerySnapshot>>(
              stream: workersStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text('مسئلہ آیا: ${snapshot.error}'));
                }
                final docs = (snapshot.data?.docs ?? []).where((doc) {
                  final data = doc.data();
                  final activeNow = isWorkerCurrentlyActive(data);
                  final catMatch = selectedCategory == 'سب' || data['category'] == selectedCategory;
                  return activeNow && catMatch;
                }).toList();

                if (docs.isEmpty) {
                  return const Center(child: Text('ابھی کوئی فعال کاریگر موجود نہیں۔'));
                }

                return ListView.builder(
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final data = doc.data();
                    final name = (data['name'] ?? 'نامعلوم کاریگر').toString();
                    final category = (data['category'] ?? '').toString();
                    final city = (data['city'] ?? '').toString();
                    final phone = (data['phone'] ?? '').toString();
                    final exp = data['experienceYears'] ?? 0;
                    final sum = ((data['ratingSum'] ?? 0) as num).toDouble();
                    final count = ((data['ratingCount'] ?? 0) as num).toInt();
                    final avgRating = count > 0 ? (sum / count) : 0.0;

                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '$name ($category)',
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  count > 0 ? '${avgRating.toStringAsFixed(1)} ★ ($count)' : 'نئی پروفائل',
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text('علاقہ: $city • تجربہ: $exp سال'),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ElevatedButton.icon(
                                  onPressed: phone.isEmpty ? null : () => _makePhoneCall(context, phone),
                                  icon: const Icon(Icons.call),
                                  label: const Text('کال کریں'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: phone.isEmpty ? null : () => _openWhatsApp(context, phone, name),
                                  icon: const Icon(Icons.chat),
                                  label: const Text('واٹس ایپ'),
                                ),
                                TextButton.icon(
                                  onPressed: () => _showRatingDialog(context, doc.id, name),
                                  icon: const Icon(Icons.star_rate),
                                  label: const Text('ریٹنگ دیں'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
class WorkerPortalScreen extends StatelessWidget {
  const WorkerPortalScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasData) return const WorkerProfileAndSubscriptionScreen();
        return const WorkerAuthScreen();
      },
    );
  }
}

class WorkerAuthScreen extends StatefulWidget {
  const WorkerAuthScreen({super.key});
  @override
  State<WorkerAuthScreen> createState() => _WorkerAuthScreenState();
}

class _WorkerAuthScreenState extends State<WorkerAuthScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool isLogin = true;
  bool isLoading = false;
  String? errorMessage;

  Future<void> _submitAuth() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    if (email.isEmpty || password.length < 6) {
      setState(() {
        isLoading = false;
        errorMessage = 'درست ای میل اور کم از کم 6 حروف کا پاسورڈ درج کریں۔';
      });
      return;
    }
    try {
      if (isLogin) {
        await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: password);
      } else {
        await FirebaseAuth.instance.createUserWithEmailAndPassword(email: email, password: password);
      }
    } on FirebaseAuthException catch (e) {
      setState(() => errorMessage = e.message ?? 'آتھنٹیکیشن میں مسئلہ آیا۔');
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(isLogin ? 'کاریگر لاگ ان' : 'نیا کاریگر اکاؤنٹ بنائیں')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'ای میل ایڈریس', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passwordController,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'پاسورڈ (کم از کم 6 حروف)', border: OutlineInputBorder()),
            ),
            if (errorMessage != null) ...[
              const SizedBox(height: 10),
              Text(errorMessage!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: isLoading ? null : _submitAuth,
                child: isLoading
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(isLogin ? 'لاگ ان کریں' : 'رجسٹر کریں'),
              ),
            ),
            TextButton(
              onPressed: () => setState(() {
                isLogin = !isLogin;
                errorMessage = null;
              }),
              child: Text(isLogin ? 'اکاؤنٹ نہیں ہے؟ نیا اکاؤنٹ بنائیں' : 'پہلے سے اکاؤنٹ ہے؟ لاگ ان کریں'),
            ),
          ],
        ),
      ),
    );
  }
}

class WorkerProfileAndSubscriptionScreen extends StatefulWidget {
  const WorkerProfileAndSubscriptionScreen({super.key});
  @override
  State<WorkerProfileAndSubscriptionScreen> createState() => _WorkerProfileAndSubscriptionScreenState();
}

class _WorkerProfileAndSubscriptionScreenState extends State<WorkerProfileAndSubscriptionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _experienceController = TextEditingController();
  final _trxIdController = TextEditingController();

  String selectedCity = 'بھلوال سٹی';
  String selectedCategory = 'پلمبر';
  bool isSaving = false;
  bool isSubmittingPayment = false;

  final List<String> cities = ['بھلوال سٹی', 'کوٹ مومن', 'بیرا'];
  final List<String> categories = ['پلمبر', 'الیکٹریشن', 'مستری', 'لکڑی کا کام'];

  @override
  void initState() {
    super.initState();
    _loadExistingProfile();
  }

  Future<void> _loadExistingProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final doc = await FirebaseFirestore.instance.collection('workers').doc(user.uid).get();
    if (doc.exists && doc.data() != null && mounted) {
      final data = doc.data()!;
      setState(() {
        _nameController.text = data['name'] ?? '';
        _phoneController.text = data['phone'] ?? '';
        _experienceController.text = (data['experienceYears'] ?? '').toString();
        if (cities.contains(data['city'])) selectedCity = data['city'];
        if (categories.contains(data['category'])) selectedCategory = data['category'];
      });
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    setState(() => isSaving = true);
    try {
      final docRef = FirebaseFirestore.instance.collection('workers').doc(user.uid);
      final existingDoc = await docRef.get();
      final profileData = <String, dynamic>{
        'uid': user.uid,
        'email': user.email,
        'name': _nameController.text.trim(),
        'phone': _phoneController.text.trim(),
        'category': selectedCategory,
        'city': selectedCity,
        'experienceYears': int.tryParse(_experienceController.text.trim()) ?? 0,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (!existingDoc.exists) {
        profileData['freeTrialEndsAt'] = Timestamp.fromDate(DateTime.now().add(const Duration(days: 90)));
        profileData['paidUntil'] = null;
        profileData['ratingSum'] = 0.0;
        profileData['ratingCount'] = 0;
        profileData['createdAt'] = FieldValue.serverTimestamp();
      }
      await docRef.set(profileData, SetOptions(merge: true));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('پروفائل محفوظ ہو گئی!')));
      }
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  Future<void> _submitMonthlySubscription(Map<String, dynamic>? workerData) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final trxId = _trxIdController.text.trim();
    if (trxId.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('براہِ کرم 500 روپے کی ٹرانزیکشن آئی ڈی درج کریں۔')),
      );
      return;
    }
    setState(() => isSubmittingPayment = true);
    try {
      final now = DateTime.now();
      final currentPaidUntil = (workerData?['paidUntil'] as Timestamp?)?.toDate();
      final baseDate = (currentPaidUntil != null && currentPaidUntil.isAfter(now)) ? currentPaidUntil : now;
      final nextPaidUntil = baseDate.add(const Duration(days: 30));

      await FirebaseFirestore.instance.collection('subscription_payments').add({
        'workerUid': user.uid,
        'workerName': _nameController.text.trim(),
        'amountPkr': 500,
        'transactionId': trxId,
        'status': 'submitted',
        'newPaidUntil': Timestamp.fromDate(nextPaidUntil),
        'createdAt': FieldValue.serverTimestamp(),
      });

      await FirebaseFirestore.instance.collection('workers').doc(user.uid).set(
        {'paidUntil': Timestamp.fromDate(nextPaidUntil), 'updatedAt': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );

      _trxIdController.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('500 روپے ماہانہ سبسکرپشن کی میعاد 30 دن بڑھا دی گئی ہے!')),
        );
      }
    } finally {
      if (mounted) setState(() => isSubmittingPayment = false);
    }
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return 'موجود نہیں';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _experienceController.dispose();
    _trxIdController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      appBar: AppBar(
        title: const Text('پروفائل اور 500 روپے ماہانہ پلان'),
        actions: [
          IconButton(icon: const Icon(Icons.logout), onPressed: () => FirebaseAuth.instance.signOut()),
        ],
      ),
      body: user == null
          ? const Center(child: Text('براہِ کرم لاگ ان کریں۔'))
          : StreamBuilder<DocumentSnapshot>>(
              stream: FirebaseFirestore.instance.collection('workers').doc(user.uid).snapshots(),
              builder: (context, snapshot) {
                final data = snapshot.data?.data();
                final activeNow = data != null && isWorkerCurrentlyActive(data);
                final activeUntil = data != null ? getActiveUntilDate(data) : null;

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                activeNow
                                    ? 'پروفائل اسٹیٹس: فعال (لسٹ میں نظر آ رہی ہے)'
                                    : 'پروفائل اسٹیٹس: غیر فعال (میعاد ختم — 500 روپے ماہانہ درکار)',
                                style: TextStyle(fontWeight: FontWeight.bold, color: activeNow ? Colors.green : Colors.red),
                              ),
                              const SizedBox(height: 4),
                              Text('فعال ہونے کی آخری تاریخ: ${_formatDate(activeUntil)}'),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text('کاریگر کی معلومات', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Form(
                        key: _formKey,
                        child: Column(
                          children: [
                            TextFormField(
                              controller: _nameController,
                              decoration: const InputDecoration(labelText: 'کاریگر کا پورا نام', border: OutlineInputBorder()),
                              validator: (v) => (v == null || v.trim().isEmpty) ? 'نام درج کریں' : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _phoneController,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(labelText: 'فون / واٹس ایپ نمبر', border: OutlineInputBorder()),
                              validator: (v) => (v == null || v.trim().length < 10) ? 'درست فون نمبر درج کریں' : null,
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              value: selectedCategory,
                              decoration: const InputDecoration(labelText: 'کام کی کیٹیگری', border: OutlineInputBorder()),
                              items: categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => selectedCategory = v);
                              },
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              value: selectedCity,
                              decoration: const InputDecoration(labelText: 'علاقہ / شہر', border: OutlineInputBorder()),
                              items: cities.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => selectedCity = v);
                              },
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _experienceController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'تجربہ (سالوں میں)', border: OutlineInputBorder()),
                              validator: (v) => (v == null || int.tryParse(v.trim()) == null) ? 'سالوں کی تعداد درج کریں' : null,
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: isSaving ? null : _saveProfile,
                                child: isSaving
                                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                    : const Text('پروفائل محفوظ کریں'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 28),
                      const Text('ماہانہ سبسکرپشن (500 روپے / ماہ)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      const Text('پہلے 3 ماہ مفت ہیں۔ اس کے بعد ہر ماہ 500 روپے ادا کر کے ٹرانزیکشن آئی ڈی درج کریں تاکہ پروفائل 30 دن فعال رہے۔'),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _trxIdController,
                        decoration: const InputDecoration(labelText: 'JazzCash / Easypaisa / بینک ٹرانزیکشن آئی ڈی', border: OutlineInputBorder()),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: isSubmittingPayment ? null : () => _submitMonthlySubscription(data),
                          child: isSubmittingPayment
                              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('500 روپے ادائیگی کی تصدیق کریں (+30 دن)'),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

