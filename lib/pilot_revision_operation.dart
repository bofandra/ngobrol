enum PilotRevisionKind { updateFactor, removeFactor, updateLink, removeLink }

class PilotRevisionOperation {
  const PilotRevisionOperation.updateFactor(
    this.id, {
    this.label,
    this.definition,
  }) : kind = PilotRevisionKind.updateFactor,
       polarity = null,
       rationale = null,
       uncertainty = null;

  const PilotRevisionOperation.removeFactor(this.id)
    : kind = PilotRevisionKind.removeFactor,
      label = null,
      definition = null,
      polarity = null,
      rationale = null,
      uncertainty = null;

  const PilotRevisionOperation.updateLink(
    this.id, {
    this.polarity,
    this.rationale,
    this.uncertainty,
  }) : kind = PilotRevisionKind.updateLink,
       label = null,
       definition = null;

  const PilotRevisionOperation.removeLink(this.id)
    : kind = PilotRevisionKind.removeLink,
      label = null,
      definition = null,
      polarity = null,
      rationale = null,
      uncertainty = null;

  final PilotRevisionKind kind;
  final String id;
  final String? label, definition, polarity, rationale, uncertainty;

  factory PilotRevisionOperation.fromRow(Map row) {
    final id = row['id'] as String;
    return switch (row['op']) {
      'update_factor' => PilotRevisionOperation.updateFactor(
        id,
        label: row['label'] as String?,
        definition: row['definition'] as String?,
      ),
      'remove_factor' => PilotRevisionOperation.removeFactor(id),
      'update_link' => PilotRevisionOperation.updateLink(
        id,
        polarity: row['polarity'] as String?,
        rationale: row['rationale'] as String?,
        uncertainty: row['uncertainty'] as String?,
      ),
      'remove_link' => PilotRevisionOperation.removeLink(id),
      _ => throw const FormatException('Unknown revision operation.'),
    };
  }

  Map<String, Object> toJson() => {
    'op': switch (kind) {
      PilotRevisionKind.updateFactor => 'update_factor',
      PilotRevisionKind.removeFactor => 'remove_factor',
      PilotRevisionKind.updateLink => 'update_link',
      PilotRevisionKind.removeLink => 'remove_link',
    },
    'id': id,
    if (label != null) 'label': label!,
    if (definition != null) 'definition': definition!,
    if (polarity != null) 'polarity': polarity!,
    if (rationale != null) 'rationale': rationale!,
    if (uncertainty != null) 'uncertainty': uncertainty!,
  };
}
