class FaqModel {
  final String uuid;
  final String question;
  final String answer;
  final String? category;
  final int order;

  const FaqModel({
    required this.uuid,
    required this.question,
    required this.answer,
    this.category,
    this.order = 0,
  });

  factory FaqModel.fromJson(Map<String, dynamic> json) => FaqModel(
    uuid: json['uuid'] as String? ?? '',
    question: json['question'] as String? ?? '',
    answer: json['answer'] as String? ?? '',
    category: json['category'] as String?,
    order: (json['order_number'] as num?)?.toInt() ?? 0,
  );
}

class TutorialModel {
  final String uuid;
  final String title;
  final String? description;
  final String content;
  final String? imageUrl;
  final String? videoUrl;
  final String? category;
  final int order;

  const TutorialModel({
    required this.uuid,
    required this.title,
    required this.content,
    this.description,
    this.imageUrl,
    this.videoUrl,
    this.category,
    this.order = 0,
  });

  factory TutorialModel.fromJson(Map<String, dynamic> json) => TutorialModel(
    uuid: json['uuid'] as String? ?? '',
    title: json['title'] as String? ?? '',
    description: json['description'] as String?,
    content: json['content'] as String? ?? '',
    imageUrl: json['image_url'] as String?,
    videoUrl: json['video_url'] as String?,
    category: json['category'] as String?,
    order: (json['order_number'] as num?)?.toInt() ?? 0,
  );
}

class TermsStatusModel {
  final bool needsAcceptance;
  final Map<String, dynamic>? document;

  const TermsStatusModel({required this.needsAcceptance, this.document});

  factory TermsStatusModel.fromJson(Map<String, dynamic> json) =>
      TermsStatusModel(
        needsAcceptance: json['needs_acceptance'] as bool? ?? false,
        document: json['document'] as Map<String, dynamic>?,
      );
}
