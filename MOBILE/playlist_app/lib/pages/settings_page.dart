import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_localizations.dart';
import '../services/music_service.dart';
import '../theme/app_theme.dart';
import '../theme/theme_provider.dart';
import '../services/quality_service.dart';
import 'onboarding_page.dart';

const kAppVersion = '3.2.0';
const kSiteUrl = 'https://rosewax.fr';
const kGithubUrl = 'https://github.com/Yma061/Rosewax';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final loc = context.watch<AppLocalizations>();
    final theme = context.watch<ThemeProvider>();
    final music = context.watch<MusicService>();

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        children: [
          Text(loc.t('settings_title'), style: display(28)),
          const SizedBox(height: 22),

          _Section(title: loc.t('settings_look'), children: [
            SwitchListTile(
              secondary: const Icon(Icons.dark_mode_outlined),
              title: Text(loc.t('settings_dark')),
              value: theme.isDark,
              onChanged: theme.setDark,
            ),
            ListTile(
              leading: const Icon(Icons.translate_rounded),
              title: Text(loc.t('settings_lang')),
              trailing: SegmentedButton<String>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: kAccentRose,
                  selectedForegroundColor: kOnAccent,
                  visualDensity: VisualDensity.compact,
                ),
                segments: const [
                  ButtonSegment(value: 'fr', label: Text('FR')),
                  ButtonSegment(value: 'en', label: Text('EN')),
                ],
                selected: {loc.lang},
                onSelectionChanged: (s) => loc.setLang(s.first),
              ),
            ),
          ]),

          _Section(title: loc.t('settings_sound'), children: [
            SwitchListTile(
              secondary: const Icon(Icons.equalizer_rounded),
              title: Text(loc.t('normalize')),
              subtitle: Text(loc.t('normalize_sub')),
              value: music.normalize,
              onChanged: music.setNormalize,
            ),
          ]),

          _Section(title: loc.t('settings_quality'), children: [
            Builder(builder: (context) {
              final q = context.watch<QualityService>();
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      selectedBackgroundColor: kAccentRose,
                      selectedForegroundColor: kOnAccent,
                    ),
                    segments: [
                      ButtonSegment(value: 0, label: Text(loc.t('quality_original'))),
                      const ButtonSegment(value: 128, label: Text('128 kbps')),
                      const ButtonSegment(value: 96, label: Text('96 kbps')),
                    ],
                    selected: {q.kbps},
                    onSelectionChanged: (s) => q.setKbps(s.first),
                  ),
                  const SizedBox(height: 10),
                  Text(loc.t('quality_sub_${q.kbps}'), style: const TextStyle(fontSize: 14)),
                  const SizedBox(height: 4),
                  Text(loc.t('quality_note'), style: TextStyle(fontSize: 12.5, color: context.muted)),
                ]),
              );
            }),
          ]),

          _Section(title: loc.t('settings_storage'), children: [
            FutureBuilder<int>(
              // La clé relance le calcul quand les playlists changent.
              key: ValueKey(music.playlists.fold<int>(0, (s, p) => s + p.tracks.length)),
              future: music.storageUsed(),
              builder: (context, snap) => ListTile(
                leading: const Icon(Icons.sd_storage_outlined),
                title: Text(loc.t('settings_storage_tile')),
                subtitle: Text(loc.t('settings_storage_sub', {
                  'n': music.playlists.length,
                  'size': snap.hasData ? _fmtSize(snap.data!, loc.lang) : '…',
                })),
              ),
            ),
          ]),

          _Section(title: loc.t('settings_about'), children: [
            ListTile(
              leading: Image.asset('assets/logo.png', width: 28, height: 28),
              title: const Text('Rosewax'),
              subtitle: Text(loc.t('settings_version', {'v': kAppVersion})),
            ),
            _LinkTile(icon: Icons.language_rounded, label: loc.t('settings_site'), url: kSiteUrl),
            _LinkTile(icon: Icons.code_rounded, label: loc.t('settings_github'), url: kGithubUrl),
            ListTile(
              leading: const Icon(Icons.auto_stories_outlined),
              title: Text(loc.t('settings_onboarding')),
              onTap: () {
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (ctx) => OnboardingPage(onDone: () => Navigator.of(ctx).pop()),
                ));
              },
            ),
          ]),
        ],
      ),
    );
  }

  static String _fmtSize(int bytes, String lang) {
    final u = lang == 'fr' ? ['Ko', 'Mo', 'Go'] : ['KB', 'MB', 'GB'];
    if (bytes >= 1 << 30) return '${(bytes / (1 << 30)).toStringAsFixed(1)} ${u[2]}';
    if (bytes >= 1 << 20) return '${(bytes / (1 << 20)).toStringAsFixed(0)} ${u[1]}';
    return '${(bytes / 1024).toStringAsFixed(0)} ${u[0]}';
  }
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Section({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(title.toUpperCase(),
              style: TextStyle(
                  fontSize: 11.5, letterSpacing: 1.2, fontWeight: FontWeight.w600, color: context.muted)),
        ),
        Container(
          decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(18)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        ),
      ]),
    );
  }
}

class _LinkTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String url;
  const _LinkTile({required this.icon, required this.label, required this.url});

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon),
        title: Text(label),
        trailing: Icon(Icons.open_in_new_rounded, size: 18, color: context.muted),
        onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
      );
}
