enum Status { draft, active, archived }

const _labels = {Status.draft: 'Draft', Status.active: 'Active'};

class Holder {
  const Holder(this.status);

  final Status status;
}

String label(Status status) => _labels[status]!;

String labelOf(Holder? holder) => _labels[holder!.status]!;

String? known(Status status) =>
    _labels.containsKey(status) ? _labels[status]! : null;
