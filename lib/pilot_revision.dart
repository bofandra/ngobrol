import 'package:flutter/foundation.dart';

import 'pilot_graph.dart';
import 'pilot_revision_operation.dart';

export 'pilot_revision_operation.dart';

/// Preview of the requested change. The server validates and publishes independently.
class PilotRevisionPreview {
  PilotRevisionPreview._(
    this.baseVersion,
    Iterable<PilotGraphFactor> factors,
    Iterable<PilotGraphLink> links, {
    this.reversalTargetVersion,
  }) : factors = List.unmodifiable([
         for (final f in factors)
           (
             id: f.id,
             draftId: f.draftId,
             label: f.label,
             definition: f.definition,
             sourceIds: List<String>.unmodifiable(f.sourceIds),
           ),
       ]),
       links = List.unmodifiable([
         for (final l in links)
           (
             id: l.id,
             sourceId: l.sourceId,
             targetId: l.targetId,
             draftId: l.draftId,
             polarity: l.polarity,
             rationale: l.rationale,
             uncertainty: l.uncertainty,
             sourceIds: List<String>.unmodifiable(l.sourceIds),
           ),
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

  static void _validate(
    Iterable<PilotGraphFactor> factors,
    Iterable<PilotGraphLink> links,
  ) {
    final ids = <String>{};
    final labels = <String>{};
    for (final f in factors) {
      final label = _requiredText(
        f.label,
        100,
      ).replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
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
      if (l.id.isEmpty ||
          !linkIds.add(l.id) ||
          !ids.contains(l.sourceId) ||
          !ids.contains(l.targetId) ||
          l.sourceId == l.targetId ||
          !endpoints.add((l.sourceId, l.targetId)) ||
          !const {'+', '-'}.contains(l.polarity)) {
        throw const FormatException('invalid_graph_link');
      }
    }
  }

  /// Applies a batch to a copy; removing a factor never silently removes links.
  /// A caller must explicitly remove every incident link in the same batch.
  static PilotRevisionPreview edit(
    PilotGraph base,
    int expectedVersion,
    List<PilotRevisionOperation> operations,
  ) {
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
      final isFactor =
          op.kind == PilotRevisionKind.updateFactor ||
          op.kind == PilotRevisionKind.removeFactor;
      if (!touched.add((isFactor, op.id))) {
        throw const FormatException('duplicate_revision_target');
      }
      switch (op.kind) {
        case PilotRevisionKind.updateFactor:
          final f = factors[op.id];
          if (f == null) throw const FormatException('unknown_factor');
          final label = op.label == null
              ? f.label
              : _requiredText(op.label!, 100);
          final definition = op.definition == null
              ? f.definition
              : _requiredText(op.definition!, 350);
          changed = changed || label != f.label || definition != f.definition;
          factors[op.id] = (
            id: f.id,
            draftId: f.draftId,
            label: label,
            definition: definition,
            sourceIds: f.sourceIds,
          );
        case PilotRevisionKind.removeFactor:
          if (factors.remove(op.id) == null) {
            throw const FormatException('unknown_factor');
          }
          changed = true;
        case PilotRevisionKind.updateLink:
          final l = links[op.id];
          if (l == null) throw const FormatException('unknown_link');
          final polarity = op.polarity ?? l.polarity;
          final rationale = op.rationale == null
              ? l.rationale
              : _requiredText(op.rationale!, 350);
          final uncertainty = op.uncertainty == null
              ? l.uncertainty
              : _requiredText(op.uncertainty!, 350);
          changed =
              changed ||
              polarity != l.polarity ||
              rationale != l.rationale ||
              uncertainty != l.uncertainty;
          links[op.id] = (
            id: l.id,
            sourceId: l.sourceId,
            targetId: l.targetId,
            draftId: l.draftId,
            polarity: polarity,
            rationale: rationale,
            uncertainty: uncertainty,
            sourceIds: l.sourceIds,
          );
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
  static PilotRevisionPreview reverse(
    PilotGraph base,
    int expectedVersion,
    PilotGraph target,
  ) {
    if (base.version != expectedVersion) {
      throw const FormatException('stale_graph_version');
    }
    if (target.version < 1 || target.version >= base.version) {
      throw const FormatException('invalid_reversal_target');
    }
    _validate(target.factors, target.links);
    if (diff(base, target.factors, target.links).isEmpty) {
      throw const FormatException('empty_revision');
    }
    return PilotRevisionPreview._(
      base.version,
      target.factors,
      target.links,
      reversalTargetVersion: target.version,
    );
  }

  static List<({String? before, String? after})> diff(
    PilotGraph base,
    List<PilotGraphFactor> factors,
    List<PilotGraphLink> links,
  ) {
    Map<String, ({String text, List<String> values})> describe(
      List<PilotGraphFactor> factors,
      List<PilotGraphLink> links,
    ) {
      final labels = {for (final factor in factors) factor.id: factor.label};
      return {
        for (final factor in factors)
          factor.id: (
            text: '${factor.label}\n${factor.definition}',
            values: [factor.label, factor.definition, ...factor.sourceIds],
          ),
        for (final link in links)
          link.id: (
            text:
                '${labels[link.sourceId]} → ${labels[link.targetId]} (${link.polarity})\n'
                '${link.rationale}\nUncertainty · ${link.uncertainty}',
            values: [
              link.sourceId,
              link.targetId,
              labels[link.sourceId]!,
              labels[link.targetId]!,
              link.polarity,
              link.rationale,
              link.uncertainty,
              ...link.sourceIds,
            ],
          ),
      };
    }

    final before = describe(base.factors, base.links);
    final after = describe(factors, links);
    return [
      for (final id in {...before.keys, ...after.keys})
        if (!listEquals(before[id]?.values, after[id]?.values))
          (before: before[id]?.text, after: after[id]?.text),
    ];
  }

  List<({String? before, String? after})> changesFrom(PilotGraph base) =>
      diff(base, factors, links);
}
