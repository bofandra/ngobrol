class DiscussionTopic {
  const DiscussionTopic({
    required this.id,
    required this.title,
    this.context = '',
  });

  final String id;
  final String title;
  final String context;
}

const contributionKinds = ['Question', 'Answer', 'Suggestion'];
const contributionLimit = 2000;

enum ContributionIssue { empty, tooLong }

ContributionIssue? contributionIssue(String body) {
  if (body.isEmpty) return ContributionIssue.empty;
  if (body.runes.length > contributionLimit) return ContributionIssue.tooLong;
  return null;
}
