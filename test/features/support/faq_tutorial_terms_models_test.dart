import 'package:flutter_test/flutter_test.dart';
import 'package:ground_guard_app/features/support/data/models/faq_model.dart';

void main() {
  test('FaqModel lê os campos da API', () {
    final faq = FaqModel.fromJson({
      'uuid': 'f1',
      'question': 'Como calibro?',
      'answer': 'Assim.',
      'category': null,
      'order_number': 3,
    });
    expect(faq.question, 'Como calibro?');
    expect(faq.answer, 'Assim.');
    expect(faq.category, isNull);
    expect(faq.order, 3);
  });

  test('TutorialModel aceita campos opcionais nulos', () {
    final t = TutorialModel.fromJson({
      'uuid': 't1',
      'title': 'Instalando',
      'description': null,
      'content': 'Passo 1',
      'image_url': null,
      'video_url': 'https://example.com/v',
      'order_number': 1,
    });
    expect(t.title, 'Instalando');
    expect(t.description, isNull);
    expect(t.videoUrl, 'https://example.com/v');
  });

  test('TermsStatusModel: precisa aceitar com documento', () {
    final s = TermsStatusModel.fromJson({
      'needs_acceptance': true,
      'document': {'uuid': 'd1', 'version': '2.0'},
    });
    expect(s.needsAcceptance, isTrue);
    expect(s.document!['uuid'], 'd1');
  });

  test('TermsStatusModel: já aceito, sem documento', () {
    final s = TermsStatusModel.fromJson({
      'needs_acceptance': false,
      'document': null,
    });
    expect(s.needsAcceptance, isFalse);
    expect(s.document, isNull);
  });
}
