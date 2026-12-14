import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_info.dart';

/// About, credits and licences. GPL-3.0 requires the app to show its
/// licence, credit the GPL components it includes, and link to its source.
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(appName, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 4),
          const Text(
            'Enter the moves of a game for both sides, or set up any position, '
            'and get a suggestion for your next move. All analysis runs on '
            'your device.',
          ),
          const SizedBox(height: 24),
          Text('Credits', style: theme.textTheme.titleMedium),
          const _Credit(
            title: 'Stockfish 19',
            detail: 'Chess engine. Copyright (C) 2004-2026 The Stockfish developers. '
                'GPL-3.0. stockfishchess.org',
          ),
          const _Credit(
            title: 'chessground and dartchess',
            detail: 'Chessboard and chess rules from lichess.org. GPL-3.0.',
          ),
          const _Credit(
            title: 'Merida pieces',
            detail: 'Piece set by Armando Hernández Marroquín, as distributed with chessground.',
          ),
          const _Credit(
            title: 'Opening names',
            detail: "From Lichess's list of chess openings "
                '(github.com/lichess-org/chess-openings). Public domain (CC0).',
          ),
          const SizedBox(height: 24),
          Text('Licence', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          const Text(
            'This app is free software: you can redistribute it and/or modify it '
            'under the terms of the GNU General Public License, version 3 or (at your '
            'option) any later version. It is distributed in the hope that it will be '
            'useful, but WITHOUT ANY WARRANTY; without even the implied warranty of '
            'MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.',
          ),
          if (sourceCodeUrl.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Source code', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Row(
              children: [
                const Expanded(child: SelectableText(sourceCodeUrl)),
                IconButton(
                  tooltip: 'Copy link',
                  icon: const Icon(Icons.copy),
                  onPressed: () {
                    Clipboard.setData(const ClipboardData(text: sourceCodeUrl));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Link copied')),
                    );
                  },
                ),
              ],
            ),
          ],
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: () => showLicensePage(
              context: context,
              applicationName: appName,
              applicationLegalese: 'GPL-3.0-or-later',
            ),
            child: const Text('Open-source licences'),
          ),
        ],
      ),
    );
  }
}

class _Credit extends StatelessWidget {
  const _Credit({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          Text(detail),
        ],
      ),
    );
  }
}
