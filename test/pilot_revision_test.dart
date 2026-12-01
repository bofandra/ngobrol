import 'package:flutter_test/flutter_test.dart';
import 'package:ngobrol/pilot_graph.dart';
import 'package:ngobrol/pilot_revision.dart';

PilotGraphFactor factor(String id, String label) => (
  id: id, draftId: 'draft', label: label, definition: 'Definition',
  sourceIds: ['post-1'],
);

PilotGraphLink link() => (
  id: 'link-1', sourceId: 'a', targetId: 'b', draftId: 'draft',
  polarity: '+', rationale: 'Hypothesis', uncertainty: 'Needs evidence',
  sourceIds: ['post-1'],
);

PilotGraph graph(int version, {bool withLink = true}) => PilotGraph(
  version: version,
  review: PilotReview(
    draftId: 'draft', reviewerId: 'reviewer', baseVersion: version - 1,
    decision: PilotReviewDecision.accept, rationale: 'Synthetic review',
    createdAt: DateTime.utc(2026, 11, 29),
  ),
  factors: [factor('a', 'Traffic'), factor('b', 'Travel time')],
  links: [if (withLink) link()],
);

void main() {
  test('preview preserves original IDs and does not mutate the base', () {
    final base = graph(2);
    final preview = PilotRevisionPreview.edit(base, 2, [
      const PilotRevisionOperation.updateFactor('a', label: 'Vehicle traffic'),
      const PilotRevisionOperation.updateLink('link-1', polarity: '-'),
    ]);
    expect(preview.factors.first.label, 'Vehicle traffic');
    expect(preview.factors.first.id, 'a');
    expect(preview.factors.first.sourceIds, ['post-1']);
    expect(preview.links.single.polarity, '-');
    expect(base.factors.first.label, 'Traffic');
    expect(base.links.single.polarity, '+');
    expect(() => preview.factors.clear(), throwsUnsupportedError);
    expect(() => preview.factors.first.sourceIds.clear(), throwsUnsupportedError);
  });

  test('factor deletion requires explicit incident link deletion', () {
    final base = graph(2);
    expect(() => PilotRevisionPreview.edit(base, 2, [
      const PilotRevisionOperation.removeFactor('a'),
    ]), throwsFormatException);
    final preview = PilotRevisionPreview.edit(base, 2, [
      const PilotRevisionOperation.removeFactor('a'),
      const PilotRevisionOperation.removeLink('link-1'),
    ]);
    expect(preview.factors.single.id, 'b');
    expect(preview.links, isEmpty);
    expect(base.links, hasLength(1));
  });

  test('rejects stale, unknown, duplicate and no-op changes', () {
    final base = graph(2);
    for (final operations in <List<PilotRevisionOperation>>[
      [const PilotRevisionOperation.removeLink('missing')],
      [const PilotRevisionOperation.updateFactor('a', label: 'Traffic')],
      [const PilotRevisionOperation.updateFactor('a', label: 'New'),
       const PilotRevisionOperation.removeFactor('a')],
      [const PilotRevisionOperation.updateFactor('a', label: ' travel  TIME ')],
      [const PilotRevisionOperation.updateLink('link-1', polarity: '?')],
      [const PilotRevisionOperation.updateFactor('a', label: ' ')],
      [],
    ]) {
      expect(() => PilotRevisionPreview.edit(base, 2, operations),
          throwsFormatException);
    }
    expect(() => PilotRevisionPreview.edit(base, 1, [
      const PilotRevisionOperation.removeLink('link-1'),
    ]), throwsFormatException);
  });

  test('historical snapshot is previewed without replacing the base', () {
    final base = graph(2);
    final target = graph(1, withLink: false);
    final preview = PilotRevisionPreview.reverse(base, 2, target);
    expect(preview.baseVersion, 2);
    expect(preview.reversalTargetVersion, 1);
    expect(preview.links, isEmpty);
    expect(base.links, hasLength(1));
    expect(() => PilotRevisionPreview.reverse(base, 2, base),
        throwsFormatException);
    expect(() => PilotRevisionPreview.reverse(base, 1, target),
        throwsFormatException);
  });

  test('operation payload refers to canonical ID, not label', () {
    expect(const PilotRevisionOperation.updateLink('link-1', polarity: '-').toJson(),
      {'op': 'update_link', 'id': 'link-1', 'polarity': '-'});
  });
}
