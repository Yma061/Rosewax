import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

/// Présentation au premier lancement (3 écrans).
class OnboardingPage extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingPage({super.key, required this.onDone});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _controller = PageController();
  int _page = 0;
  static const _count = 3;

  Future<void> _finish() async {
    (await SharedPreferences.getInstance()).setBool('onboarding_done', true);
    widget.onDone();
  }

  void _next() {
    if (_page < _count - 1) {
      _controller.nextPage(duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    } else {
      _finish();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loc = context.watch<AppLocalizations>();
    final isLast = _page == _count - 1;
    final accent = context.isDark ? kAccentRose : kAccentMauve;

    final steps = [
      _Step(
        art: Image.asset('assets/illustration.png', width: 240, height: 240),
        title: loc.t('onb1_title'),
        body: loc.t('onb1_body'),
      ),
      _Step(
        art: _IconArt(icon: Icons.laptop_windows_rounded, color: kAccentSilver),
        title: loc.t('onb2_title'),
        body: loc.t('onb2_body'),
        action: OutlinedButton.icon(
          onPressed: () => launchUrl(Uri.parse('https://rosewax.fr'),
              mode: LaunchMode.externalApplication),
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: Text(loc.t('onb2_cta')),
          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 22)),
        ),
      ),
      _Step(
        art: _IconArt(icon: Icons.wifi_rounded, color: accent),
        title: loc.t('onb3_title'),
        body: loc.t('onb3_body'),
      ),
    ];

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Align(
            alignment: Alignment.topRight,
            child: AnimatedOpacity(
              opacity: isLast ? 0 : 1,
              duration: const Duration(milliseconds: 200),
              child: TextButton(
                onPressed: isLast ? null : _finish,
                child: Text(loc.t('onb_skip'), style: TextStyle(color: context.muted)),
              ),
            ),
          ),
          Expanded(
            child: PageView(
              controller: _controller,
              onPageChanged: (i) => setState(() => _page = i),
              children: steps,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              _count,
              (i) => AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: i == _page ? 22 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i == _page ? kAccentRose : context.line,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
          const SizedBox(height: 26),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _next,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 54)),
                child: Text(loc.t(isLast ? 'onb_start' : 'onb_next')),
              ),
            ),
          ),
          const SizedBox(height: 28),
        ]),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final Widget art;
  final String title;
  final String body;
  final Widget? action;
  const _Step({required this.art, required this.title, required this.body, this.action});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height * 0.6),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          art,
          const SizedBox(height: 32),
          Text(title, textAlign: TextAlign.center, style: display(26)),
          const SizedBox(height: 14),
          Text(body,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, color: context.muted, height: 1.5)),
          if (action != null) ...[const SizedBox(height: 24), action!],
        ]),
      ),
    );
  }
}

class _IconArt extends StatelessWidget {
  final IconData icon;
  final Color color;
  const _IconArt({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        width: 150,
        height: 150,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.13), shape: BoxShape.circle),
        child: Icon(icon, size: 68, color: color),
      );
}
