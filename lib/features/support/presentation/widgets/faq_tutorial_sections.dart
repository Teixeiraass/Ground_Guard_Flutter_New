import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/util/api_config.dart';
import '../../../../core/util/safe_urls.dart';
import '../../data/models/faq_model.dart';
import '../providers/support_provider.dart';

const _ink = Color(0xFF1D3520);

Widget _sectionTitle(String text) => Padding(
  padding: const EdgeInsets.only(bottom: 16),
  child: Text(
    text,
    style: const TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.bold,
      color: _ink,
    ),
  ),
);

/// Step-by-step guides from the API. Hidden when there are none, so an
/// empty catalogue never shows a blank section.
class TutorialsSection extends ConsumerWidget {
  const TutorialsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tutorials = ref.watch(tutorialsProvider).valueOrNull ?? const [];
    if (tutorials.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('Tutoriais'),
          SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: tutorials.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) =>
                  _TutorialCard(tutorial: tutorials[i]),
            ),
          ),
        ],
      ),
    );
  }
}

class _TutorialCard extends StatelessWidget {
  final TutorialModel tutorial;
  const _TutorialCard({required this.tutorial});

  @override
  Widget build(BuildContext context) {
    final hasVideo = httpsUri(tutorial.videoUrl) != null;

    return SizedBox(
      width: 220,
      child: Material(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TutorialDetailPage(tutorial: tutorial),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  hasVideo
                      ? Icons.play_circle_outline_rounded
                      : Icons.menu_book_rounded,
                  color: AppColors.mintAccent,
                  size: 28,
                ),
                const Spacer(),
                Text(
                  tutorial.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if ((tutorial.description ?? '').isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    tutorial.description!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TutorialDetailPage extends StatelessWidget {
  final TutorialModel tutorial;
  const TutorialDetailPage({super.key, required this.tutorial});

  Future<void> _openVideo(BuildContext context) async {
    final uri = httpsUri(tutorial.videoUrl);
    final ok =
        uri != null &&
        await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        ).catchError((_) => false);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível abrir o vídeo.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = tutorial.imageUrl;
    final hasVideo = httpsUri(tutorial.videoUrl) != null;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Tutorial'), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if ((image ?? '').isNotEmpty) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Image.network(
                  image!.startsWith('http')
                      ? image
                      : ApiConfig.getFullImageUrl(image),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      const ColoredBox(color: AppColors.surfaceContainer),
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
          Text(
            tutorial.title,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          if ((tutorial.description ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              tutorial.description!,
              style: const TextStyle(fontSize: 14, color: AppColors.outline),
            ),
          ],
          if (hasVideo) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => _openVideo(context),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Assistir vídeo'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: const Size.fromHeight(50),
                shape: const StadiumBorder(),
              ),
            ),
          ],
          const SizedBox(height: 20),
          Text(
            tutorial.content,
            style: const TextStyle(fontSize: 15, height: 1.55, color: _ink),
          ),
        ],
      ),
    );
  }
}

/// Frequently asked questions as an accordion. Hidden when empty.
class FaqSection extends ConsumerWidget {
  const FaqSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final faqs = ref.watch(faqsProvider).valueOrNull ?? const <FaqModel>[];
    if (faqs.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('Perguntas frequentes'),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < faqs.length; i++) ...[
                  if (i > 0)
                    const Divider(height: 1, indent: 20, endIndent: 20),
                  Theme(
                    data: Theme.of(
                      context,
                    ).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: const EdgeInsets.symmetric(horizontal: 20),
                      childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                      iconColor: AppColors.primary,
                      collapsedIconColor: AppColors.outline,
                      expandedAlignment: Alignment.centerLeft,
                      title: Text(
                        faqs[i].question,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                      children: [
                        Text(
                          faqs[i].answer,
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.45,
                            color: Color(0xFF424840),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
