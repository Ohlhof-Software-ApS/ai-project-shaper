  // Future<void> navigateToFeaturePlanningDetail(FeatureItem feature) async {
  //   // Lightweight, inline detail page to avoid additional files for the prototype
  //   await Navigator.of(context).push(
  //     MaterialPageRoute(
  //       builder: (ctx) {
  //         return Scaffold(
  //           appBar: AppBar(
  //             title: Text('Feature: ${feature.name}'),
  //             actions: [
  //               Padding(
  //                 padding: const EdgeInsets.only(right: 8.0),
  //                 child: Chip(
  //                   avatar: Icon(
  //                     feature.isCore ? Icons.star : Icons.radio_button_unchecked,
  //                     size: 16,
  //                     color: Theme.of(ctx).colorScheme.primary,
  //                   ),
  //                   label: Text(feature.isCore ? 'Core' : 'Secondary'),
  //                 ),
  //               ),
  //             ],
  //           ),
  //           body: ListView(
  //             padding: const EdgeInsets.all(16),
  //             children: [
  //               Text(
  //                 'Overview',
  //                 style: Theme.of(ctx).textTheme.titleLarge,
  //               ),
  //               const SizedBox(height: 8),
  //               Text(
  //                 feature.description,
  //                 style: Theme.of(ctx).textTheme.bodyLarge,
  //               ),
  //               const Divider(height: 32),
  //               Text('Planning', style: Theme.of(ctx).textTheme.titleLarge),
  //               const SizedBox(height: 8),
  //               _SectionCard(
  //                 title: 'Requirements',
  //                 hint: 'Capture functional and non-functional requirements for this feature.',
  //                 onAddPressed: () => ScaffoldMessenger.of(ctx).showSnackBar(
  //                   const SnackBar(content: Text('Adding requirements is coming soon.')),
  //                 ),
  //               ),
  //               const SizedBox(height: 12),
  //               _SectionCard(
  //                 title: 'Acceptance Criteria',
  //                 hint: 'Define “done” with clear, testable statements.',
  //                 onAddPressed: () => ScaffoldMessenger.of(ctx).showSnackBar(
  //                   const SnackBar(content: Text('Adding acceptance criteria is coming soon.')),
  //                 ),
  //               ),
  //               const SizedBox(height: 12),
  //               _SectionCard(
  //                 title: 'Dependencies',
  //                 hint: 'List upstream/downstream work and service integrations.',
  //                 onAddPressed: () => ScaffoldMessenger.of(ctx).showSnackBar(
  //                   const SnackBar(content: Text('Adding dependencies is coming soon.')),
  //                 ),
  //               ),
  //               const SizedBox(height: 12),
  //               _SectionCard(
  //                 title: 'Estimates',
  //                 hint: 'Provide rough estimates or story points for planning.',
  //                 onAddPressed: () => ScaffoldMessenger.of(ctx).showSnackBar(
  //                   const SnackBar(content: Text('Adding estimates is coming soon.')),
  //                 ),
  //               ),
  //               const SizedBox(height: 24),
  //               Align(
  //                 alignment: Alignment.centerRight,
  //                 child: FilledButton.icon(
  //                   onPressed: () => ScaffoldMessenger.of(ctx).showSnackBar(
  //                     const SnackBar(content: Text('Creating tickets is coming soon.')),
  //                   ),
  //                   icon: const Icon(Icons.playlist_add_check_outlined),
  //                   label: const Text('Create tickets (soon)'),
  //                 ),
  //               ),
  //             ],
  //           ),
  //         );
  //       },
  //     ),
  //   );
  // }

  // Future<UpdateResult> updateProject({
  //   required String prompt,
  //   required String existingDescription,
  //   required List<FeatureItem> features,
  // }) async {
  //   String stripMarkdown(String input) {
  //     // Simple markdown stripping for prototype purposes
  //     var text = input
  //         .replaceAll(RegExp(r"```[\s\S]*?```", multiLine: true), ' ') // code fences
  //         .replaceAll(RegExp(r"`([^`]*)`"), r"$1") // inline code
  //         .replaceAll(RegExp(r"^\s{0,3}#{1,6}\s+", multiLine: true), '') // headings
  //         .replaceAll(RegExp(r"\*\*|__|\*|_"), '') // emphasis
  //         .replaceAll(RegExp(r"^>\s?", multiLine: true), '') // blockquotes
  //         .replaceAll(RegExp(r"^\s*[-+*]\s+", multiLine: true), '• ') // unordered lists
  //         .replaceAll(RegExp(r"^\s*\d+\.\s+", multiLine: true), '• '); // ordered lists
  //     text = text.replaceAll(RegExp(r"\n{3,}"), '\n\n');
  //     return text.trim();
  //   }

  //   List<FeatureItem> dedupeByName(List<FeatureItem> list) {
  //     final map = <String, FeatureItem>{};
  //     for (final f in list) {
  //       final key = f.name.trim().toLowerCase().replaceAll(RegExp(r"\s+"), ' ');
  //       if (!map.containsKey(key)) {
  //         map[key] = f;
  //       } else {
  //         final existing = map[key]!;
  //         // Prefer core; else prefer longer description
  //         final preferred = (f.isCore && !existing.isCore)
  //             ? f
  //             : (!f.isCore && existing.isCore)
  //                 ? existing
  //                 : (f.description.length >= existing.description.length ? f : existing);
  //         map[key] = preferred;
  //       }
  //     }
  //     return map.values.toList();
  //   }

  //   try {
  //     final safePrompt = prompt.trim();
  //     final safeDesc = stripMarkdown(existingDescription).substring(
  //       0,
  //       min(2000, stripMarkdown(existingDescription).length),
  //     );

  //     // Prototype: call the simulator with timeout and sanitize outputs
  //     final raw = await simulateUpdateProject(
  //       prompt: safePrompt,
  //       existingDescription: safeDesc,
  //       existingFeatures: features,
  //     ).timeout(const Duration(seconds: 30));

  //     final updatedDescription = stripMarkdown(raw.updatedDescription)
  //         .replaceAll(RegExp(r"\s+"), ' ')
  //         .trim();

  //     final updatedFeatures = dedupeByName(
  //       raw.updatedFeatures
  //           .map((f) => f.copyWith(
  //                 name: f.name.trim(),
  //                 description: stripMarkdown(f.description).trim(),
  //                 isCore: f.isCore,
  //               ))
  //           .where((f) => f.name.isNotEmpty)
  //           .toList(),
  //     );

  //     // Ensure we keep at least one core feature
  //     final hasCore = updatedFeatures.any((f) => f.isCore);
  //     if (!hasCore && updatedFeatures.isNotEmpty) {
  //       updatedFeatures.first = updatedFeatures.first.copyWith(isCore: true);
  //     }

  //     return UpdateResult(
  //       updatedDescription: updatedDescription.isEmpty ? safeDesc : updatedDescription,
  //       updatedFeatures: updatedFeatures.isEmpty ? List<FeatureItem>.from(features) : updatedFeatures,
  //     );
  //   } catch (e) {
  //     if (mounted) {
  //       ScaffoldMessenger.of(context).showSnackBar(
  //         SnackBar(content: Text('Failed to update project. Using previous content. ($e)')),
  //       );
  //     }
  //     return UpdateResult(
  //       updatedDescription: existingDescription,
  //       updatedFeatures: List<FeatureItem>.from(features),
  //     );
  //   }
  // }

  // Future<RatingResult> rateProject({
  //   required String description,
  //   required List<FeatureItem> features,
  // }) async {
  //   String sanitize(String input) => input.replaceAll(RegExp(r"\s+"), ' ').trim();

  //   try {
  //     final res = await simulateRatePlanning(
  //       description: description,
  //       features: features,
  //     ).timeout(const Duration(seconds: 20));

  //     double clampScore(double v) => v.clamp(0.0, 10.0);

  //     final score = double.parse(clampScore(res.score).toStringAsFixed(1));
  //     final reasoning = sanitize(res.reasoning);
  //     final guidance = sanitize(res.guidance);

  //     return RatingResult(
  //       score: score,
  //       reasoning: reasoning.isEmpty ? 'Automated assessment completed.' : reasoning,
  //       guidance: guidance.isEmpty ? 'Add measurable success metrics and clarify ownership.' : guidance,
  //       timestamp: DateTime.now(),
  //     );
  //   } catch (e) {
  //     if (mounted) {
  //       ScaffoldMessenger.of(context).showSnackBar(
  //         SnackBar(content: Text('Rating failed. Showing a basic heuristic instead. ($e)')),
  //       );
  //     }
  //     // Basic fallback heuristic
  //     final clarityScore = min(10.0, 5 + description.length / 140);
  //     final coverageScore = min(10.0, 4 + features.length * 1.2);
  //     final score = double.parse(((clarityScore * 0.6) + (coverageScore * 0.4)).toStringAsFixed(1));
  //     return RatingResult(
  //       score: score,
  //       reasoning: 'Fallback: estimated from description length and feature count.',
  //       guidance: score >= 8.0
  //           ? 'Strong plan. Refine acceptance criteria and delivery milestones.'
  //           : 'Add measurable success metrics and clarify ownership for each core feature.',
  //       timestamp: DateTime.now(),
  //     );
  //   }
  // }

  // Future<UpdateResult> autoCompleteProject({
  //   required String? prompt,
  //   required String description,
  //   required List<FeatureItem> features,
  //   required RatingResult? rating,
  // }) async {
  //   String stripMarkdown(String input) {
  //     var text = input
  //         .replaceAll(RegExp(r"```[\s\S]*?```", multiLine: true), ' ')
  //         .replaceAll(RegExp(r"`([^`]*)`"), r"$1")
  //         .replaceAll(RegExp(r"^\s{0,3}#{1,6}\s+", multiLine: true), '')
  //         .replaceAll(RegExp(r"\*\*|__|\*|_"), '')
  //         .replaceAll(RegExp(r"^>\s?", multiLine: true), '')
  //         .replaceAll(RegExp(r"^\s*[-+*]\s+", multiLine: true), '• ')
  //         .replaceAll(RegExp(r"^\s*\d+\.\s+", multiLine: true), '• ');
  //     text = text.replaceAll(RegExp(r"\n{3,}"), '\n\n');
  //     return text.trim();
  //   }

  //   List<FeatureItem> dedupeByName(List<FeatureItem> list) {
  //     final map = <String, FeatureItem>{};
  //     for (final f in list) {
  //       final key = f.name.trim().toLowerCase().replaceAll(RegExp(r"\s+"), ' ');
  //       if (!map.containsKey(key)) {
  //         map[key] = f;
  //       } else {
  //         final existing = map[key]!;
  //         final preferred = (f.isCore && !existing.isCore)
  //             ? f
  //             : (!f.isCore && existing.isCore)
  //                 ? existing
  //                 : (f.description.length >= existing.description.length ? f : existing);
  //         map[key] = preferred;
  //       }
  //     }
  //     return map.values.toList();
  //   }

  //   try {
  //     final raw = await simulateAutoComplete(
  //       prompt: (prompt ?? '').trim().isEmpty ? null : (prompt ?? '').trim(),
  //       description: description,
  //       features: features,
  //       rating: rating,
  //     ).timeout(const Duration(seconds: 45));

  //     final sanitizedDesc = stripMarkdown(raw.updatedDescription)
  //         .replaceAll(RegExp(r"\s+"), ' ')
  //         .trim();

  //     // Merge returned features and ensure there are no duplicates by name
  //     final merged = dedupeByName(
  //       raw.updatedFeatures
  //           .map((f) => f.copyWith(
  //                 name: f.name.trim(),
  //                 description: stripMarkdown(f.description).trim(),
  //               ))
  //           .where((f) => f.name.isNotEmpty)
  //           .toList(),
  //     );

  //     // Keep a balanced split: ensure at least 1 core and at least 1 secondary when possible
  //     final hasCore = merged.any((f) => f.isCore);
  //     final hasSecondary = merged.any((f) => !f.isCore);
  //     if (!hasCore && merged.isNotEmpty) {
  //       merged.first = merged.first.copyWith(isCore: true);
  //     }
  //     if (!hasSecondary && merged.length > 1) {
  //       merged.last = merged.last.copyWith(isCore: false);
  //     }

  //     return UpdateResult(
  //       updatedDescription: sanitizedDesc.isEmpty ? stripMarkdown(description) : sanitizedDesc,
  //       updatedFeatures: merged.isEmpty ? List<FeatureItem>.from(features) : merged,
  //     );
  //   } catch (e) {
  //     if (mounted) {
  //       ScaffoldMessenger.of(context).showSnackBar(
  //         SnackBar(content: Text('Auto-complete failed. Using original plan. ($e)')),
  //       );
  //     }
  //     return UpdateResult(
  //       updatedDescription: description,
  //       updatedFeatures: List<FeatureItem>.from(features),
  //     );
  //   }
  // }

// // Helper UI widget used by navigateToFeaturePlanningDetail's inline page
// class _SectionCard extends StatelessWidget {
//   final String title;
//   final String hint;
//   final VoidCallback onAddPressed;
//   const _SectionCard({required this.title, required this.hint, required this.onAddPressed});

//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
//     return Card(
//       elevation: 1,
//       child: Padding(
//         padding: const EdgeInsets.all(12),
//         child: Column(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             Row(
//               children: [
//                 Text(title, style: theme.textTheme.titleMedium),
//                 const Spacer(),
//                 OutlinedButton.icon(
//                   onPressed: onAddPressed,
//                   icon: const Icon(Icons.add),
//                   label: const Text('Add'),
//                 ),
//               ],
//             ),
//             const SizedBox(height: 8),
//             Text(hint, style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor)),
//           ],
//         ),
//       ),
//     );
//   }
// }
