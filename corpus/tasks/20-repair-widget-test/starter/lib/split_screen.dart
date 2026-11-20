import 'package:flutter/material.dart';

import 'bill_split.dart';
import 'money.dart';

class SplitScreen extends StatefulWidget {
  const SplitScreen({super.key});

  @override
  State<SplitScreen> createState() => _SplitScreenState();
}

class _SplitScreenState extends State<SplitScreen> {
  static const _tipChoices = [0, 10, 15, 20];
  static const _maxPeople = 20;

  final _bill = TextEditingController();

  int _tipPercent = 10;
  int _people = 2;

  /// The split that is shown, or `null` while the bill is not an amount.
  BillSplit? _split;

  @override
  void dispose() {
    _bill.dispose();
    super.dispose();
  }

  BillSplit? _computeSplit() {
    final cents = parseCents(_bill.text);
    if (cents == null) return null;
    return BillSplit.of(
      billCents: cents,
      tipPercent: _tipPercent,
      people: _people,
    );
  }

  void _onBillChanged(String _) {
    setState(() {
      _split = _computeSplit();
    });
  }

  void _onTipChanged(int percent) {
    setState(() {
      _tipPercent = percent;
      _split = _computeSplit();
    });
  }

  void _onPeopleChanged(int people) {
    if (people < 1 || people > _maxPeople) return;
    setState(() {
      _people = people;
    });
  }

  void _reset() {
    _bill.clear();
    setState(() {
      _tipPercent = 10;
      _people = 2;
      _split = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final split = _split;
    final showError = _bill.text.trim().isNotEmpty && split == null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Fair share'),
        actions: [
          IconButton(
            tooltip: 'Start over',
            icon: const Icon(Icons.refresh),
            onPressed: _reset,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _bill,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Bill',
              errorText: showError ? 'Enter an amount like 84.50' : null,
            ),
            onChanged: _onBillChanged,
          ),
          const SizedBox(height: 24),
          Text('Tip', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final percent in _tipChoices)
                ChoiceChip(
                  label: Text('$percent%'),
                  selected: _tipPercent == percent,
                  onSelected: (_) => _onTipChanged(percent),
                ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: Text(
                  'People',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              IconButton(
                tooltip: 'One person fewer',
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: _people > 1
                    ? () => _onPeopleChanged(_people - 1)
                    : null,
              ),
              Text('$_people', key: const Key('people')),
              IconButton(
                tooltip: 'One person more',
                icon: const Icon(Icons.add_circle_outline),
                onPressed: _people < _maxPeople
                    ? () => _onPeopleChanged(_people + 1)
                    : null,
              ),
            ],
          ),
          const Divider(height: 48),
          if (split == null)
            const Text('Type the bill to see the shares.')
          else ...[
            _AmountRow(
              label: 'Tip',
              amount: split.tipCents,
              valueKey: const Key('tip'),
            ),
            _AmountRow(
              label: 'Total',
              amount: split.totalCents,
              valueKey: const Key('total'),
            ),
            _AmountRow(
              label: 'Each of ${split.people} pays',
              amount: split.perPersonCents,
              valueKey: const Key('per-person'),
              emphasised: true,
            ),
            if (split.leftOverCents > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${formatCents(split.leftOverCents)} left over for the '
                  'kitty',
                  key: const Key('left-over'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow({
    required this.label,
    required this.amount,
    required this.valueKey,
    this.emphasised = false,
  });

  final String label;
  final int amount;
  final Key valueKey;
  final bool emphasised;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final style = emphasised ? theme.headlineSmall : theme.bodyLarge;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(formatCents(amount), key: valueKey, style: style),
        ],
      ),
    );
  }
}
