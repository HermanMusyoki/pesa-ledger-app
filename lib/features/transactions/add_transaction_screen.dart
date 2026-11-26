import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/ledger_repository.dart';
import '../../domain/ledger.dart';
import '../../domain/models.dart';
import '../../domain/validation.dart';
import '../../ui/common.dart';
import '../../ui/money_field.dart';
import 'txn_presenter.dart';

Future<void> openAddTransaction(BuildContext context, {int? editTxnId}) {
  return Navigator.push(
    context,
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => AddTransactionScreen(editTxnId: editTxnId),
    ),
  );
}

enum EntryKind { moneyIn, moneyOut, transfer }

/// Suggested activity when a category is picked and no activity is chosen.
const _activityHints = {
  'Client deposit': 'Client projects',
  'Final payment': 'Client projects',
  'Hosting': 'Client projects',
  'Software & tools': 'Client projects',
  'Salary': 'Employment',
  'Product sale': 'Computer & accessory sales',
  'Stock purchase': 'Computer & accessory sales',
  'Delivery': 'Computer & accessory sales',
  'Groceries': 'Personal',
  'Rent': 'Personal',
  'Transport': 'Personal',
  'Eating out': 'Personal',
};

class AddTransactionScreen extends ConsumerStatefulWidget {
  const AddTransactionScreen({super.key, this.editTxnId});

  final int? editTxnId;

  @override
  ConsumerState<AddTransactionScreen> createState() =>
      _AddTransactionScreenState();
}

class _AddTransactionScreenState extends ConsumerState<AddTransactionScreen> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _fee = TextEditingController();
  final _note = TextEditingController();
  final _project = TextEditingController();
  final _item = TextEditingController();
  final _qty = TextEditingController(text: '1');
  final _unit = TextEditingController();

  EntryKind _kind = EntryKind.moneyIn;
  String _date = todayIso();
  int? _accountId;
  int? _toAccountId;
  int? _activityId;
  int? _categoryId;
  int? _batchId;
  Txn? _editing;

  bool _saving = false;
  bool _submitted = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ledger = ref.read(ledgerProvider).requireValue;
    final active = ledger.accounts.where((a) => !a.archived).toList();
    _accountId = active.isEmpty ? null : active.first.id;
    if (widget.editTxnId != null) _loadForEdit(ledger, widget.editTxnId!);
  }

  void _loadForEdit(Ledger ledger, int id) {
    final t = ledger.txnById[id];
    if (t == null) return;
    _editing = t;
    _kind = switch (t.type) {
      TxnType.income || TxnType.sale => EntryKind.moneyIn,
      TxnType.expense || TxnType.stockPurchase => EntryKind.moneyOut,
      TxnType.transfer => EntryKind.transfer,
    };
    _date = t.date;
    _accountId = t.accountId;
    _toAccountId = t.toAccountId;
    _activityId = t.activityId;
    _categoryId = t.categoryId;
    _note.text = t.note ?? '';
    _project.text = t.project ?? '';
    _amount.text = formatMinorForInput(t.amountMinor);
    if (t.feeMinor > 0) _fee.text = formatMinorForInput(t.feeMinor);
    if (t.type == TxnType.stockPurchase) {
      final b = ledger.batchForPurchase(t.id);
      if (b != null) {
        _item.text = b.itemName;
        _qty.text = '${b.quantity}';
        _unit.text = formatMinorForInput(b.unitCostMinor);
      }
    }
    if (t.type == TxnType.sale) {
      final lines = ledger.linesForSale(t.id);
      if (lines.isNotEmpty) {
        _batchId = lines.first.batchId;
        _qty.text = '${lines.first.quantity}';
        _unit.text = formatMinorForInput(lines.first.unitPriceMinor);
      }
    }
  }

  @override
  void dispose() {
    for (final c in [_amount, _fee, _note, _project, _item, _qty, _unit]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _isEdit => _editing != null;

  String? _systemKey(Ledger l) => l.categoryById[_categoryId]?.systemKey;
  bool _isPurchase(Ledger l) =>
      _kind == EntryKind.moneyOut &&
      _systemKey(l) == SystemCategory.stockPurchase;
  bool _isSale(Ledger l) =>
      _kind == EntryKind.moneyIn && _systemKey(l) == SystemCategory.productSale;

  void _pickCategory(Ledger l, int id) {
    setState(() {
      _categoryId = id;
      final name = l.categoryById[id]?.name;
      final hint = _activityHints[name];
      if (_activityId == null && hint != null) {
        for (final a in l.activities) {
          if (a.name == hint && !a.archived) _activityId = a.id;
        }
      }
      if (_isSale(l) && _batchId == null) {
        final inStock = l.batchesInStock;
        if (inStock.isNotEmpty) _batchId = inStock.first.id;
      }
    });
  }

  Future<void> _pickDate() async {
    final current = parseIsoDate(_date);
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 366)),
    );
    if (picked != null) setState(() => _date = toIsoDate(picked));
  }

  // ---------------------------------------------------------------------------
  // Save
  // ---------------------------------------------------------------------------

  String? _chipErrors(Ledger l) {
    if (_kind == EntryKind.transfer) {
      return validateTransferAccounts(_accountId, _toAccountId);
    }
    if (_categoryId == null) return 'Choose a category';
    if (_activityId == null) return 'Choose an activity';
    if (_isSale(l) && _batchId == null) return 'Choose the stock you sold';
    if (_accountId == null) return 'Choose an account';
    return null;
  }

  Future<void> _save(Ledger l) async {
    if (_saving) return; // Guards against double taps.
    setState(() {
      _submitted = true;
      _error = null;
    });
    final formOk = _form.currentState!.validate();
    final chipError = _chipErrors(l);
    if (!formOk || chipError != null) {
      setState(() => _error = chipError ?? 'Check the highlighted fields');
      return;
    }

    setState(() => _saving = true);
    final repo = ref.read(repositoryProvider);
    final editId = _editing?.id;
    try {
      if (_kind == EntryKind.transfer) {
        await repo.saveTransfer(
          TransferInput(
            date: _date,
            fromAccountId: _accountId!,
            toAccountId: _toAccountId!,
            amountMinor: parseKshToMinor(_amount.text)!,
            feeMinor: _fee.text.trim().isEmpty
                ? 0
                : parseKshToMinor(_fee.text)!,
            activityId: _activityId,
            note: _note.text,
          ),
          editId: editId,
        );
      } else if (_isPurchase(l)) {
        await repo.savePurchase(
          PurchaseInput(
            date: _date,
            itemName: _item.text,
            quantity: int.parse(_qty.text),
            unitCostMinor: parseKshToMinor(_unit.text)!,
            accountId: _accountId!,
            activityId: _activityId!,
            note: _note.text,
            project: _project.text,
          ),
          editId: editId,
        );
      } else if (_isSale(l)) {
        await repo.saveSale(
          SaleInput(
            date: _date,
            batchId: _batchId!,
            quantity: int.parse(_qty.text),
            unitPriceMinor: parseKshToMinor(_unit.text)!,
            accountId: _accountId!,
            activityId: _activityId!,
            note: _note.text,
            project: _project.text,
          ),
          editId: editId,
        );
      } else {
        await repo.saveMoneyEntry(
          MoneyEntryInput(
            type: _kind == EntryKind.moneyIn ? TxnType.income : TxnType.expense,
            date: _date,
            amountMinor: parseKshToMinor(_amount.text)!,
            accountId: _accountId!,
            activityId: _activityId!,
            categoryId: _categoryId!,
            note: _note.text,
            project: _project.text,
          ),
          editId: editId,
        );
      }
      if (!mounted) return;
      Navigator.pop(context);
      showMessage(context, _isEdit ? 'Changes saved' : 'Transaction saved');
    } on LedgerException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final ledger = ref.watch(ledgerProvider).value;
    if (ledger == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit transaction' : 'Add transaction'),
      ),
      body: Form(
        key: _form,
        autovalidateMode: _submitted
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            SegmentedButton<EntryKind>(
              segments: const [
                ButtonSegment(
                  value: EntryKind.moneyIn,
                  label: Text('Money in'),
                  icon: Icon(Icons.south_west),
                ),
                ButtonSegment(
                  value: EntryKind.moneyOut,
                  label: Text('Money out'),
                  icon: Icon(Icons.north_east),
                ),
                ButtonSegment(
                  value: EntryKind.transfer,
                  label: Text('Transfer'),
                  icon: Icon(Icons.swap_horiz),
                ),
              ],
              selected: {_kind},
              showSelectedIcon: false,
              onSelectionChanged: _isEdit
                  ? null
                  : (s) => setState(() {
                      _kind = s.first;
                      _categoryId = null;
                      _batchId = null;
                      _error = null;
                    }),
            ),
            if (_isEdit)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'The type of an entry cannot be changed. Delete it and add a new one instead.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 16),
            if (_kind == EntryKind.transfer)
              ..._transferFields(ledger)
            else
              ..._entryFields(ledger),
            const SizedBox(height: 12),
            _DateField(date: _date, onTap: _pickDate),
            const SizedBox(height: 16),
            TextFormField(
              controller: _note,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. Acme landing page',
              ),
              textCapitalization: TextCapitalization.sentences,
              maxLength: 200,
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _ErrorBox(message: _error!),
                ),
              FilledButton(
                onPressed: _saving ? null : () => _save(ledger),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                child: _saving
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : Text(_isEdit ? 'Save changes' : 'Save'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _transferFields(Ledger l) {
    final accounts = _accountOptions(l);
    final personal = l.activities.where((a) => !a.archived).toList();
    final hasFee = (parseKshToMinor(_fee.text) ?? 0) > 0;
    return [
      _ChipGroup<int>(
        label: 'From',
        options: accounts,
        selected: _accountId,
        onSelected: (id) => setState(() => _accountId = id),
        showError: _submitted && _accountId == null,
      ),
      _ChipGroup<int>(
        label: 'To',
        options: accounts,
        selected: _toAccountId,
        onSelected: (id) => setState(() => _toAccountId = id),
        showError:
            _submitted && (_toAccountId == null || _toAccountId == _accountId),
        errorText: _toAccountId != null && _toAccountId == _accountId
            ? 'Choose a different account'
            : null,
      ),
      const SizedBox(height: 8),
      MoneyField(controller: _amount, label: 'Amount moved', large: true),
      const SizedBox(height: 16),
      MoneyField(
        controller: _fee,
        label: 'Fee (optional)',
        allowZero: true,
        required: false,
        helperText: 'Taken from the "From" account and counted as spending',
        onChanged: (_) => setState(() {}),
      ),
      if (hasFee) ...[
        const SizedBox(height: 8),
        _ChipGroup<int>(
          label: 'Fee is for',
          options: [for (final a in personal) (a.id, a.name, null)],
          selected: _activityId,
          onSelected: (id) => setState(() => _activityId = id),
        ),
      ],
    ];
  }

  List<Widget> _entryFields(Ledger l) {
    final direction = _kind == EntryKind.moneyIn
        ? CategoryDirection.moneyIn
        : CategoryDirection.moneyOut;
    final categories = l.categories
        .where(
          (c) =>
              c.direction == direction && (!c.archived || c.id == _categoryId),
        )
        .where(
          (c) =>
              c.systemKey != SystemCategory.transactionFees ||
              _kind == EntryKind.moneyOut,
        )
        .toList();
    final activities = l.activities
        .where((a) => !a.archived || a.id == _activityId)
        .toList();
    final editingStock =
        _editing?.type == TxnType.stockPurchase ||
        _editing?.type == TxnType.sale;
    final stockKeys = {
      SystemCategory.productSale,
      SystemCategory.stockPurchase,
    };

    return [
      _ChipGroup<int>(
        label: 'Category',
        options: [
          for (final c in categories)
            // Switching an existing entry to or from stock would change its type.
            if (!_isEdit || editingStock == stockKeys.contains(c.systemKey))
              (
                c.id,
                c.name,
                c.systemKey == SystemCategory.productSale ||
                        c.systemKey == SystemCategory.stockPurchase
                    ? Icons.inventory_2_outlined
                    : null,
              ),
        ],
        selected: _categoryId,
        onSelected: (id) => _pickCategory(l, id),
        showError: _submitted && _categoryId == null,
      ),
      _ChipGroup<int>(
        label: 'Activity',
        options: [
          for (final a in activities)
            (
              a.id,
              a.name,
              a.isBusiness ? Icons.work_outline : Icons.person_outline,
            ),
        ],
        selected: _activityId,
        onSelected: (id) => setState(() => _activityId = id),
        showError: _submitted && _activityId == null,
      ),
      const SizedBox(height: 8),
      if (_isPurchase(l))
        ..._purchaseFields(l)
      else if (_isSale(l))
        ..._saleFields(l)
      else
        MoneyField(controller: _amount, label: 'Amount', large: true),
      const SizedBox(height: 12),
      _ChipGroup<int>(
        label: _kind == EntryKind.moneyIn ? 'Received into' : 'Paid from',
        options: _accountOptions(l),
        selected: _accountId,
        onSelected: (id) => setState(() => _accountId = id),
        showError: _submitted && _accountId == null,
      ),
      const SizedBox(height: 8),
      _Suggest(
        controller: _project,
        options: l.projectNames,
        label: 'Project (optional)',
        hint: 'Tag related payments and costs, e.g. Acme website',
        icon: Icons.tag,
      ),
    ];
  }

  List<Widget> _purchaseFields(Ledger l) {
    final qty = int.tryParse(_qty.text) ?? 0;
    final unit = parseKshToMinor(_unit.text) ?? 0;
    final batch = _editing == null ? null : l.batchForPurchase(_editing!.id);
    final sold = batch == null ? 0 : l.soldQuantity(batch.id);
    final itemNames = {for (final b in l.batches) b.itemName}.toList()..sort();
    return [
      _Suggest(
        controller: _item,
        options: itemNames,
        label: 'Item',
        hint: 'e.g. HP EliteBook 840 G5, USB-C charger',
        validator: (v) => validateRequiredText(v, 'the item name'),
      ),
      const SizedBox(height: 16),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: QuantityField(
              controller: _qty,
              onChanged: (_) => setState(() {}),
              helperText: sold > 0 ? '$sold already sold' : null,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: MoneyField(
              controller: _unit,
              label: 'Unit cost',
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      ),
      if (qty > 0 && unit > 0)
        _InfoLine(
          icon: Icons.calculate_outlined,
          text: 'Total paid: ${formatKsh(qty * unit)}',
        ),
      if (sold > 0)
        const _InfoLine(
          icon: Icons.info_outline,
          text: 'Changing the unit cost changes the profit on sales already recorded.',
        ),
    ];
  }

  List<Widget> _saleFields(Ledger l) {
    final editingBatchId = _editing?.type == TxnType.sale ? _batchId : null;
    final batches = [
      ...l.batchesInStock,
      if (editingBatchId != null &&
          !l.batchesInStock.any((b) => b.id == editingBatchId))
        l.batchById[editingBatchId]!,
    ];
    if (batches.isEmpty) {
      return [
        Card(
          child: EmptyState(
            icon: Icons.inventory_2_outlined,
            title: 'No stock to sell',
            message:
                'Record a stock purchase first (Money out → Stock purchase).',
          ),
        ),
      ];
    }
    final selected = l.batchById[_batchId];
    final qty = int.tryParse(_qty.text) ?? 0;
    final price = parseKshToMinor(_unit.text) ?? 0;

    int available(StockBatch b) {
      var n = l.remainingQuantity(b.id);
      if (_editing != null) {
        for (final line in l.linesForSale(_editing!.id)) {
          if (line.batchId == b.id) n += line.quantity;
        }
      }
      return n;
    }

    return [
      Text('Stock sold', style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: 6),
      RadioGroup<int>(
        groupValue: _batchId,
        onChanged: (id) => setState(() => _batchId = id),
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final b in batches)
                RadioListTile<int>(
                  value: b.id,
                  title: Text(b.itemName),
                  subtitle: Text(
                    '${available(b)} available · cost ${formatKsh(b.unitCostMinor)} each · '
                    'bought ${shortDate(l.txnById[b.txnId]?.date ?? _date)}',
                  ),
                ),
            ],
          ),
        ),
      ),
      if (_submitted && _batchId == null)
        Padding(
          padding: const EdgeInsets.only(top: 4, left: 12),
          child: Text(
            'Choose the stock you sold',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      const SizedBox(height: 16),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: QuantityField(
              controller: _qty,
              label: 'Quantity sold',
              onChanged: (_) => setState(() {}),
              helperText: selected == null
                  ? null
                  : 'Max ${available(selected)}',
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: MoneyField(
              controller: _unit,
              label: 'Price per unit',
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      ),
      if (selected != null && qty > 0 && price > 0) ...[
        _InfoLine(
          icon: Icons.calculate_outlined,
          text: 'Total received: ${formatKsh(qty * price)}',
        ),
        _InfoLine(
          icon: Icons.trending_up,
          text:
              'Gross profit: ${formatKsh(qty * (price - selected.unitCostMinor))}'
              '${qty > available(selected) ? '  ·  only ${available(selected)} available' : ''}',
        ),
      ],
    ];
  }

  List<(int, String, IconData?)> _accountOptions(Ledger l) => [
    for (final a in l.accounts)
      if (!a.archived || a.id == _accountId || a.id == _toAccountId)
        (a.id, a.name, accountIcon(a.kind)),
  ];
}

class _ChipGroup<T> extends StatelessWidget {
  const _ChipGroup({
    required this.label,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.showError = false,
    this.errorText,
  });

  final String label;
  final List<(T, String, IconData?)> options;
  final T? selected;
  final ValueChanged<T> onSelected;
  final bool showError;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        container: true,
        label: label,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: showError ? scheme.error : null),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final (value, text, icon) in options)
                  ChoiceChip(
                    label: Text(text),
                    avatar: icon == null || selected == value
                        ? null
                        : Icon(icon, size: 18),
                    selected: selected == value,
                    onSelected: (_) => onSelected(value),
                  ),
              ],
            ),
            if (showError)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  errorText ?? 'Choose ${label.toLowerCase()}',
                  style: TextStyle(color: scheme.error, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({required this.date, required this.onTap});

  final String date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Date',
          prefixIcon: Icon(Icons.calendar_today_outlined),
        ),
        child: Text('${shortDate(date)} · ${longDate(date)}'),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(color: color)),
          ),
        ],
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: scheme.onErrorContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Text field with suggestions from earlier entries.
class _Suggest extends StatefulWidget {
  const _Suggest({
    required this.controller,
    required this.options,
    required this.label,
    this.hint,
    this.icon,
    this.validator,
  });

  final TextEditingController controller;
  final List<String> options;
  final String label;
  final String? hint;
  final IconData? icon;
  final FormFieldValidator<String>? validator;

  @override
  State<_Suggest> createState() => _SuggestState();
}

class _SuggestState extends State<_Suggest> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: _focus,
      optionsBuilder: (value) {
        final q = value.text.trim().toLowerCase();
        if (q.isEmpty) return const [];
        return widget.options.where(
          (o) => o.toLowerCase().contains(q) && o.toLowerCase() != q,
        );
      },
      fieldViewBuilder: (context, c, focus, onSubmit) => TextFormField(
        controller: c,
        focusNode: focus,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: widget.hint,
          prefixIcon: widget.icon == null ? null : Icon(widget.icon),
        ),
        validator: widget.validator,
      ),
      optionsViewBuilder: (context, onSelected, opts) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220, maxWidth: 360),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: [
                for (final o in opts)
                  ListTile(title: Text(o), onTap: () => onSelected(o)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
