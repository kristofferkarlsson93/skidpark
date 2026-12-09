import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../common/feedback/feedback_service.dart';
import '../../../common/feedback/feedback_fallback_dialog.dart';
import '../../../common/shared_widgets/app_brand_title.dart';
import '../../glide_testing/example_data/example_data_installer.dart';

class MorePage extends StatefulWidget {
  const MorePage({super.key});

  @override
  State<MorePage> createState() => _MorePageState();
}

class _MorePageState extends State<MorePage> {
  bool _isComposingFeedback = false;

  static const _developerEmail = FeedbackService.emailAddress;
  static final _privacyPolicyUrl = Uri.https(
    'kristofferkarlsson93.github.io',
    '/glidlabbet-webb/privacy.html',
  );

  Future<void> _openPrivacyPolicy(BuildContext context) async {
    try {
      if (await launchUrl(
        _privacyPolicyUrl,
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } on PlatformException {
      // Show the same message if the system could not launch the browser.
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kunde inte öppna integritetspolicyn.')),
      );
    }
  }

  Future<void> _sendEmail(BuildContext context) async {
    if (_isComposingFeedback) return;
    setState(() => _isComposingFeedback = true);
    try {
      await FeedbackService.compose();
    } catch (error) {
      if (context.mounted) await showFeedbackFallback(context);
    } finally {
      if (mounted) setState(() => _isComposingFeedback = false);
    }
  }

  Future<void> _copyToClipboard(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: _developerEmail));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Adressen kopierad: $_developerEmail'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _resetExampleData(BuildContext context) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Återställ exempeltest?'),
            content: const Text(
              'Det nuvarande exempeltestet ersätts med originalversionen. '
              'Dina egna test och skidor påverkas inte.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Avbryt'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Återställ'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !context.mounted) return;

    try {
      await context.read<ExampleDataInstaller>().reset();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Exempeltestet har återställts.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kunde inte återställa exempeltestet.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const AppBrandTitle(),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth < 400 ? 16.0 : 24.0;
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                20,
                horizontalPadding,
                24,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Mer',
                                  style: theme.textTheme.headlineSmall,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Information, support och appens exempeldata.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          const _BetaBadge(),
                        ],
                      ),
                      const SizedBox(height: 28),
                      Text(
                        'Frågor eller synpunkter?',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Hör av dig om du har frågor eller hittar något som inte fungerar.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _ContactActions(
                        onSendEmail: _isComposingFeedback
                            ? null
                            : () => _sendEmail(context),
                        onCopyEmail: () => _copyToClipboard(context),
                      ),
                      const SizedBox(height: 24),
                      _InfoCard(
                        icon: Icons.mail_outline_rounded,
                        title: 'Skicka med ett glidtest',
                        child: const Text(
                          'Öppna testets meny ⋮ och välj ”Skicka test till Glidlabbet”. '
                          'Du kan granska mejlet och bilagan innan du skickar.',
                        ),
                      ),
                      const SizedBox(height: 8),
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        leading: const Icon(Icons.privacy_tip_outlined),
                        title: const Text('Integritetspolicy'),
                        trailing: const Icon(
                          Icons.open_in_new_rounded,
                          size: 18,
                        ),
                        onTap: () => _openPrivacyPolicy(context),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => _resetExampleData(context),
                        icon: const Icon(Icons.restore_rounded),
                        label: const Text('Återställ exempeltest'),
                      ),
                      const SizedBox(height: 20),
                      _InfoCard(
                        icon: Icons.info_outline_rounded,
                        title: 'Om mätningarna',
                        accentColor: theme.colorScheme.tertiary,
                        child: const Text(
                          'Glidlabbet använder telefonens GPS och rörelsesensorer. '
                          'Mätvärdena kan påverkas av telefonmodell, väder och hur du '
                          'håller telefonen. Använd resultaten för att jämföra trender '
                          'och skillnader tillsammans med din egen erfarenhet.',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BetaBadge extends StatelessWidget {
  const _BetaBadge();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.tertiaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          'BETA',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colors.onTertiaryContainer,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.child,
    this.accentColor,
  });

  final IconData icon;
  final String title;
  final Widget child;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = accentColor ?? theme.colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh.withAlpha(128),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: accent, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(color: accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          DefaultTextStyle(
            style: theme.textTheme.bodyMedium!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
            child: child,
          ),
        ],
      ),
    );
  }
}

class _ContactActions extends StatelessWidget {
  const _ContactActions({required this.onSendEmail, required this.onCopyEmail});

  final VoidCallback? onSendEmail;
  final VoidCallback onCopyEmail;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final useStackedLayout = constraints.maxWidth < 400 || textScale > 1.1;
        final emailButton = FilledButton.icon(
          onPressed: onSendEmail,
          icon: const Icon(Icons.send_rounded, size: 18),
          label: const Text('Skicka feedback'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(double.infinity, 52),
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          ),
        );
        final copyButton = TextButton(
          onPressed: onCopyEmail,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
          child: const Text('Kopiera adress'),
        );

        if (useStackedLayout) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [emailButton, const SizedBox(height: 4), copyButton],
          );
        }

        return Row(
          children: [
            Expanded(flex: 4, child: emailButton),
            const SizedBox(width: 8),
            copyButton,
          ],
        );
      },
    );
  }
}
