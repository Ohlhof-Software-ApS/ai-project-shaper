// feature_planning_detail_page.dart

import 'package:flutter/material.dart';
import 'planning_models.dart';

class FeaturePlanningDetailPage extends StatelessWidget {
  final FeatureItem feature;
  const FeaturePlanningDetailPage({super.key, required this.feature});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Feature: ${feature.name}'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: Chip(
              avatar: Icon(
                feature.isCore ? Icons.star : Icons.radio_button_unchecked,
                size: 16,
                color: Theme.of(context).colorScheme.primary,
              ),
              label: Text(feature.isCore ? 'Core' : 'Secondary'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Overview', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(feature.description, style: Theme.of(context).textTheme.bodyLarge),
          const Divider(height: 32),
          Text('Planning', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          _SectionCard(
            title: 'Requirements',
            hint: 'Capture functional and non-functional requirements for this feature.',
            onAddPressed: () => ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('Adding requirements is coming soon.'))),
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: 'Acceptance Criteria',
            hint: 'Define “done” with clear, testable statements.',
            onAddPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Adding acceptance criteria is coming soon.'))),
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: 'Dependencies',
            hint: 'List upstream/downstream work and service integrations.',
            onAddPressed: () => ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('Adding dependencies is coming soon.'))),
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: 'Estimates',
            hint: 'Provide rough estimates or story points for planning.',
            onAddPressed: () => ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('Adding estimates is coming soon.'))),
          ),
          const SizedBox(height: 24),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: () => ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Creating tickets is coming soon.'))),
              icon: const Icon(Icons.playlist_add_check_outlined),
              label: const Text('Create tickets (soon)'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String hint;
  final VoidCallback onAddPressed;
  const _SectionCard({required this.title, required this.hint, required this.onAddPressed});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                const Spacer(),
                OutlinedButton.icon(
                  onPressed: onAddPressed,
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(hint, style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor)),
          ],
        ),
      ),
    );
  }
}
