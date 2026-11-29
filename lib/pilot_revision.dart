import 'pilot_graph.dart';

/// Pure, non-authoritative preview for edits to existing canonical items.
/// The server must independently check membership, source posts, base version,
/// permissions, request idempotency and the complete resulting graph.
enum PilotRevisionKind { updateFactor, removeFactor, updateLink, removeLink }

class PilotRevisionOperation {
  const PilotRevisionOperation.updateFactor(this.id, {this.label, this.definition})
      : kind = PilotRevisionKind.updateFactor,
        polarity = null, rationale = null, uncertainty = null;

  const PilotRevisionOperation.removeFactor(this.id)
      : kind = PilotRevisionKind.removeFactor,
        label = null, definition = null, polarity = null, rationale = null,
        uncertainty = null;

  const PilotRevisionOperation.updateLink(this.id,
      {this.polarity, this.rationale, this.uncertainty})
      : kind = PilotRevisionKind.updateLink,
        label = null, definition = null;

  const PilotRevisionOperation.removeLink(this.id)
      : kind = PilotRevisionKind.removeLink,
        label = null, definition = null, polarity = null, rationale = null,
        uncertainty = null;

  final PilotRevisionKind kind;
  final String id;
  final String? label, definition, polarity, rationale, uncertainty;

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

class PilotRevisionPreview {
  PilotRevisionPreview._(this.baseVersion, Iterable<PilotGraphFactor> factors,
      Iterable<PilotGraphLink> links, {this.reversalTargetVersion})
      : factors = List.unmodifiable([
          for (final f in factors)
            (id: f.id, draftId: f.draftId, label: f.label,
              definition: f.definition, sourceIds: List<String>.unmodifiable(f.sourceIds)),
        ]),
        links = List.unmodifiable([
          for (final l in links)
            (id: l.id, sourceId: l.sourceId, targetId: l.targetId,
              draftId: l.draftId, polarity: l.polarity, rationale: l.rationale,
              uncertainty: l.uncertainty, sourceIds: List<String>.unmodifiable(l.sourceIds)),
        ]);

  final int baseVersion;
  final int? reversalTargetVersion;
  final List<PilotGraphFactor> factors;
  final List<PilotGraphLink> links;

  static String _requiredText(String value, int limit) {
    final clean = value.trim();
    if (clean.isEmpty || clean.runes.length > limit) {
      throw const FormatException('invalid_revision_text');
    }
    return clean;
  }

  static void _validate(Iterable<PilotGraphFactor> factors,
      Iterable<PilotGraphLink> links) {
    final ids = <String>{};
    final labels = <String>{};
    for (final f in factors) {
      final label = _requiredText(f.label, 100)
          .replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
      _requiredText(f.definition, 350);
      if (f.id.isEmpty || !ids.add(f.id) || !labels.add(label)) {
        throw const FormatException('factor_conflict');
      }
    }
    // The current backend requires a nonempty committed factor list.
    if (ids.isEmpty) throw const FormatException('empty_graph');
    final linkIds = <String>{};
    final endpoints = <(String, String)>{};
    for (final l in links) {
      _requiredText(l.rationale, 350);
      _requiredText(l.uncertainty, 350);
      if (l.id.isEmpty || !linkIds.add(l.id) ||
          !ids.contains(l.sourceId) || !ids.contains(l.targetId) ||
          l.sourceId == l.targetId ||
          !endpoints.add((l.sourceId, l.targetId)) ||
          !const {'+', '-'}.contains(l.polarity)) {
        throw const FormatException('invalid_graph_link');
      }
    }
  }

  /// Applies a batch to a copy; removing a factor never silently removes links.
  /// A caller must explicitly remove every incident link in the same batch.
  static PilotRevisionPreview edit(PilotGraph base, int expectedVersion,
      List<PilotRevisionOperation> operations) {
    if (base.version != expectedVersion) {
      throw const FormatException('stale_graph_version');
    }
    if (operations.isEmpty || operations.length > 20) {
      throw const FormatException('invalid_revision_size');
    }
    _validate(base.factors, base.links);
    final factors = {for (final f in base.factors) f.id: f};
    final links = {for (final l in base.links) l.id: l};
    final touched = <(bool, String)>{};
    var changed = false;
    for (final op in operations) {
      final isFactor = op.kind == PilotRevisionKind.updateFactor ||
          op.kind == PilotRevisionKind.removeFactor;
      if (!touched.add((isFactor, op.id))) {
        throw const FormatException('duplicate_revision_target');
      }
      switch (op.kind) {
        case PilotRevisionKind.updateFactor:
          final f = factors[op.id];
          if (f == null) throw const FormatException('unknown_factor');
          final label = _requiredText(op.label ?? f.label, 100);
          final definition = _requiredText(op.definition ?? f.definition, 350);
          changed = changed || label != f.label || definition != f.definition;
          factors[op.id] = (id: f.id, draftId: f.draftId, label: label,
              definition: definition, sourceIds: f.sourceIds);
        case PilotRevisionKind.removeFactor:
          if (factors.remove(op.id) == null) {
            throw const FormatException('unknown_factor');
          }
          changed = true;
        case PilotRevisionKind.updateLink:
          final l = links[op.id];
          if (l == null) throw const FormatException('unknown_link');
          final polarity = op.polarity ?? l.polarity;
          final rationale = _requiredText(op.rationale ?? l.rationale, 350);
          final uncertainty = _requiredText(op.uncertainty ?? l.uncertainty, 350);
          changed = changed || polarity != l.polarity ||
              rationale != l.rationale || uncertainty != l.uncertainty;
          links[op.id] = (id: l.id, sourceId: l.sourceId, targetId: l.targetId,
              draftId: l.draftId, polarity: polarity, rationale: rationale,
              uncertainty: uncertainty, sourceIds: l.sourceIds);
        case PilotRevisionKind.removeLink:
          if (links.remove(op.id) == null) {
            throw const FormatException('unknown_link');
          }
          changed = true;
      }
    }
    if (!changed) throw const FormatException('empty_revision');
    _validate(factors.values, links.values);
    return PilotRevisionPreview._(base.version, factors.values, links.values);
  }

  /// Only preview a historical snapshot obtained by the caller for the same
  /// topic. The server must load the authoritative snapshot by topic/version;
  /// it must never publish this client-supplied snapshot directly.
  static PilotRevisionPreview reverse(PilotGraph base, int expectedVersion,
      PilotGraph target) {
    if (base.version != expectedVersion) {
      throw const FormatException('stale_graph_version');
    }
    if (target.version < 1 || target.version >= base.version) {
      throw const FormatException('invalid_reversal_target');
    }
    _validate(target.factors, target.links);
    return PilotRevisionPreview._(base.version, target.factors, target.links,
        reversalTargetVersion: target.version);
  }
}
