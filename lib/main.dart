import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  runApp(const KidBankPlusApp());
}

class KidBankPlusApp extends StatelessWidget {
  const KidBankPlusApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KidBank Plus (Offline)',
      theme: ThemeData(useMaterial3: true),
      debugShowCheckedModeBanner: false,
      home: const RootShell(),
    );
  }
}

class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int index = 0;
  late final AppState state;

  @override
  void initState() {
    super.initState();
    state = AppState();
    state.load();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(state: state),
      TransferScreen(state: state),
      HistoryScreen(state: state),
      SettingsScreen(state: state),
    ];

    return Scaffold(
      body: pages[index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'Кошелёк'),
          NavigationDestination(icon: Icon(Icons.compare_arrows_outlined), selectedIcon: Icon(Icons.compare_arrows), label: 'Перевод'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'История'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Настройки'),
        ],
      ),
    );
  }
}

String _nowId() => DateTime.now().microsecondsSinceEpoch.toString();

bool luhnIsValid(String digits) {
  if (!RegExp(r'^\d+$').hasMatch(digits)) return false;
  int sum = 0;
  bool alt = false;
  for (int i = digits.length - 1; i >= 0; i--) {
    int d = int.parse(digits[i]);
    if (alt) {
      d *= 2;
      if (d > 9) d -= 9;
    }
    sum += d;
    alt = !alt;
  }
  return sum % 10 == 0;
}

String maskCard(String number) {
  if (number.length < 16) return number;
  return '${number.substring(0,4)} ${number.substring(4,6)}** **** ${number.substring(number.length-4)}';
}

class CardModel {
  final String id;
  final String name;
  final String number; // 16-19 digits
  double balance;

  CardModel({required this.id, required this.name, required this.number, required this.balance});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'number': number, 'balance': balance};
  factory CardModel.fromJson(Map<String, dynamic> j) => CardModel(id: j['id'], name: j['name'], number: j['number'], balance: (j['balance'] as num).toDouble());
}

class TransferModel {
  final String id;
  final String fromCardId;
  final String toCard; // external card number
  final double amount;
  final String note;
  final DateTime date;
  final String status; // success/cancelled
  final String receipt; // simple receipt code

  TransferModel({
    required this.id,
    required this.fromCardId,
    required this.toCard,
    required this.amount,
    required this.note,
    required this.date,
    required this.status,
    required this.receipt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'fromCardId': fromCardId,
    'toCard': toCard,
    'amount': amount,
    'note': note,
    'date': date.toIso8601String(),
    'status': status,
    'receipt': receipt,
  };

  factory TransferModel.fromJson(Map<String, dynamic> j) => TransferModel(
    id: j['id'],
    fromCardId: j['fromCardId'],
    toCard: j['toCard'],
    amount: (j['amount'] as num).toDouble(),
    note: j['note'] ?? '',
    date: DateTime.parse(j['date']),
    status: j['status'],
    receipt: j['receipt'],
  );
}

class AppState extends ChangeNotifier {
  List<CardModel> cards = [];
  List<TransferModel> transfers = [];
  bool loaded = false;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final cardsStr = p.getString('cards');
    final trStr = p.getString('transfers');
    if (cardsStr == null) {
      // Seed with one demo card
      cards = [
        CardModel(id: _nowId(), name: 'Основная карта', number: '5375414100001234', balance: 1500.00),
      ];
    } else {
      cards = (jsonDecode(cardsStr) as List).map((e) => CardModel.fromJson(Map<String, dynamic>.from(e))).toList();
    }
    transfers = trStr == null
        ? []
        : (jsonDecode(trStr) as List).map((e) => TransferModel.fromJson(Map<String, dynamic>.from(e))).toList();
    loaded = true;
    notifyListeners();
  }

  Future<void> persist() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('cards', jsonEncode(cards.map((e) => e.toJson()).toList()));
    await p.setString('transfers', jsonEncode(transfers.map((e) => e.toJson()).toList()));
  }

  void addCard(CardModel c) {
    cards.add(c);
    persist();
    notifyListeners();
  }

  void editCardBalance(String id, double newBalance) {
    final c = cards.firstWhere((e) => e.id == id);
    c.balance = newBalance;
    persist();
    notifyListeners();
  }

  TransferModel doTransfer({
    required String fromCardId,
    required String toCard,
    required double amount,
    String note = '',
  }) {
    final from = cards.firstWhere((e) => e.id == fromCardId);
    if (amount <= 0) { throw Exception('Сумма должна быть > 0'); }
    if (!luhnIsValid(toCard)) { throw Exception('Неверный номер карты'); }
    if (from.balance < amount) { throw Exception('Недостаточно средств'); }

    from.balance -= amount;
    final t = TransferModel(
      id: _nowId(),
      fromCardId: fromCardId,
      toCard: toCard,
      amount: amount,
      note: note,
      date: DateTime.now(),
      status: 'success',
      receipt: _genReceipt(from.number, toCard, amount),
    );
    transfers.insert(0, t);
    persist();
    notifyListeners();
    return t;
  }

  String _genReceipt(String from, String to, double amount) {
    final raw = '${DateTime.now().millisecondsSinceEpoch}-$from-$to-$amount';
    return raw.hashCode.abs().toString().padLeft(10, '0');
  }
}

class HomeScreen extends StatefulWidget {
  final AppState state;
  const HomeScreen({super.key, required this.state});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    return AnimatedBuilder(
      animation: s,
      builder: (context, _) {
        final total = s.cards.fold<double>(0.0, (p, c) => p + c.balance);
        return SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  const Text('KidBank Plus', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                  const Spacer(),
                  IconButton(onPressed: _addCard, icon: const Icon(Icons.add_card)),
                ],
              ),
              const SizedBox(height: 10),
              _TotalCard(sum: total),
              const SizedBox(height: 12),
              const Text('Мои карты', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              for (final c in s.cards) _CardTile(card: c, onEdit: () => _editBalance(c)),
              const SizedBox(height: 20),
              const Text('Быстрые действия', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _ActionChip(icon: Icons.compare_arrows, label: 'Перевод', onTap: () => DefaultTabController.of(context)),
                  _ActionChip(icon: Icons.qr_code, label: 'Мой QR', onTap: _showMyQR),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  void _addCard() async {
    final name = TextEditingController();
    final number = TextEditingController();
    final balance = TextEditingController(text: '0');
    final s = widget.state;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Новая карта'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(decoration: const InputDecoration(labelText: 'Название', border: OutlineInputBorder()), controller: name),
            const SizedBox(height: 10),
            TextField(decoration: const InputDecoration(labelText: 'Номер карты (16-19 цифр)', border: OutlineInputBorder()), controller: number, keyboardType: TextInputType.number),
            const SizedBox(height: 10),
            TextField(decoration: const InputDecoration(labelText: 'Начальный баланс (₴)', border: OutlineInputBorder()), controller: balance, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () {
            final n = name.text.trim().isEmpty ? 'Моя карта' : name.text.trim();
            final numStr = number.text.trim();
            final bal = double.tryParse(balance.text.replaceAll(',', '.')) ?? 0.0;
            if (RegExp(r'^\d{16,19}$').hasMatch(numStr) && luhnIsValid(numStr)) {
              s.addCard(CardModel(id: _nowId(), name: n, number: numStr, balance: bal));
              Navigator.pop(ctx, true);
            }
          }, child: const Text('Добавить'))
        ],
      ),
    );
  }

  void _editBalance(CardModel c) async {
    final ctrl = TextEditingController(text: c.balance.toStringAsFixed(2));
    final ok = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Баланс: ${c.name}'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Новый баланс (₴)', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(onPressed: () {
            final v = double.tryParse(ctrl.text.replaceAll(',', '.'));
            if (v != null) Navigator.pop(ctx, v);
          }, child: const Text('Сохранить')),
        ],
      ),
    );
    if (ok != null) {
      widget.state.editCardBalance(c.id, ok);
    }
  }

  void _showMyQR() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('QR вашей карты'),
        content: QrImageView(
          data: 'kidbank:${DateTime.now().millisecondsSinceEpoch}',
          size: 220,
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Закрыть'))],
      ),
    );
  }
}

class _TotalCard extends StatelessWidget {
  final double sum;
  const _TotalCard({required this.sum});

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Всего средств', style: TextStyle(fontSize: 14)),
            const SizedBox(height: 6),
            Text('${sum.toStringAsFixed(2)} ₴', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

class _CardTile extends StatelessWidget {
  final CardModel card;
  final VoidCallback onEdit;
  const _CardTile({required this.card, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.credit_card),
        title: Text(card.name),
        subtitle: Text(maskCard(card.number)),
        trailing: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('${card.balance.toStringAsFixed(2)} ₴', style: const TextStyle(fontWeight: FontWeight.w600)),
            TextButton(onPressed: onEdit, child: const Text('Редактировать')),
          ],
        ),
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ActionChip({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon), const SizedBox(width: 8), Text(label)]),
      ),
    );
  }
}

class TransferScreen extends StatefulWidget {
  final AppState state;
  const TransferScreen({super.key, required this.state});

  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  String? fromId;
  final toController = TextEditingController();
  final amountController = TextEditingController();
  final noteController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    return AnimatedBuilder(
      animation: s,
      builder: (context, _) {
        final cards = s.cards;
        fromId ??= cards.isNotEmpty ? cards.first.id : null;
        return SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Перевод на карту (оффлайн симуляция)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: fromId,
                items: cards.map((c) => DropdownMenuItem(value: c.id, child: Text('${c.name} — ${c.balance.toStringAsFixed(2)} ₴'))).toList(),
                onChanged: (v) => setState(() => fromId = v),
                decoration: const InputDecoration(labelText: 'Списать с карты', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: toController,
                decoration: const InputDecoration(labelText: 'Карта получателя (16–19 цифр)', border: OutlineInputBorder()),
                keyboardType: TextInputType.number,
                maxLength: 19,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountController,
                decoration: const InputDecoration(labelText: 'Сумма (₴)', border: OutlineInputBorder()),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                decoration: const InputDecoration(labelText: 'Комментарий (необязательно)', border: OutlineInputBorder()),
                maxLength: 80,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(onPressed: _doTransfer, icon: const Icon(Icons.send), label: const Text('Отправить')),
              const SizedBox(height: 8),
              const Text('Важно: это учебная симуляция. Денежные средства не двигаются, интернет не используется.', style: TextStyle(fontSize: 12)),
            ],
          ),
        );
      },
    );
  }

  void _doTransfer() async {
    try {
      final s = widget.state;
      if (fromId == null) return;
      final to = toController.text.replaceAll(' ', '');
      final amount = double.tryParse(amountController.text.replaceAll(',', '.')) ?? -1;
      final note = noteController.text.trim();
      final t = s.doTransfer(fromCardId: fromId!, toCard: to, amount: amount, note: note);
      showDialog(context: context, builder: (ctx) => _ReceiptDialog(t: t, state: s));
      toController.clear();
      amountController.clear();
      noteController.clear();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }
}

class _ReceiptDialog extends StatelessWidget {
  final TransferModel t;
  final AppState state;
  const _ReceiptDialog({required this.t, required this.state});

  @override
  Widget build(BuildContext context) {
    final from = state.cards.firstWhere((c) => c.id == t.fromCardId);
    return AlertDialog(
      title: const Text('Квитанция перевода'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Статус: ${t.status}'),
          const SizedBox(height: 6),
          Text('Отправитель: ${from.name}'),
          Text('С карты: ${maskCard(from.number)}'),
          Text('Получатель: ${maskCard(t.toCard)}'),
          Text('Сумма: ${t.amount.toStringAsFixed(2)} ₴'),
          Text('Дата: ${t.date.toLocal()}'),
          const SizedBox(height: 10),
          const Text('Код квитанции:'),
          SelectableText(t.receipt, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Center(child: QrImageView(data: 'kidbank:receipt:${t.receipt}', size: 140)),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Готово'))],
    );
  }
}

class HistoryScreen extends StatelessWidget {
  final AppState state;
  const HistoryScreen({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final list = state.transfers;
        return SafeArea(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            itemBuilder: (ctx, i) {
              final t = list[i];
              final from = state.cards.firstWhere((c) => c.id == t.fromCardId, orElse: () => CardModel(id: '', name: 'Удалено', number: '', balance: 0));
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.arrow_upward),
                  title: Text('Перевод ${t.amount.toStringAsFixed(2)} ₴'),
                  subtitle: Text('${from.name} → ${maskCard(t.toCard)}\n${t.date.toLocal()}'),
                  isThreeLine: true,
                  trailing: Text(t.status),
                  onTap: () => showDialog(context: context, builder: (ctx) => _ReceiptDialog(t: t, state: state)),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class SettingsScreen extends StatelessWidget {
  final AppState state;
  const SettingsScreen({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Настройки', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          ListTile(
            leading: const Icon(Icons.cleaning_services_outlined),
            title: const Text('Сбросить данные'),
            subtitle: const Text('Очистить карты и историю (необратимо)'),
            onTap: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Подтверждение'),
                  content: const Text('Удалить все карты и историю?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
                  ],
                ),
              );
              if (ok == true) {
                final p = await SharedPreferences.getInstance();
                await p.remove('cards');
                await p.remove('transfers');
                // ignore: use_build_context_synchronously
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Данные сброшены')));
                // reload
                state.load();
              }
            },
          ),
          const SizedBox(height: 20),
          const Text('О приложении'),
          const Text('KidBank Plus — офлайн симулятор банковского клиента для обучения детей финансам. '
              'Приложение не связано и не аффилировано с какими-либо реальными банками. '
              'Все операции являются учебной имитацией без реального движения денег.'),
        ],
      ),
    );
  }
}