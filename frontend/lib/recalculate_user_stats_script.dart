import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'data/services/api_service.dart';
import 'presentation/providers/auth_provider.dart';

/// Recalculates career stats and stars for the current authenticated user
/// via the secure backend endpoint (required under Firestore security rules).
Future<void> runUserStatsRecalculationScript(BuildContext context, String userId) async {
  try {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Recalculating your stats from completed matches...'),
          duration: Duration(seconds: 4),
        ),
      );
    }

    final result = await ApiService.instance.recalculateMyStats();
    final processed = (result['processedMatches'] as num?)?.toInt() ?? 0;

    if (context.mounted) {
      await Provider.of<AuthProvider>(context, listen: false).refreshUser();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Recalculation Complete! $processed matches processed.'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    }
  } catch (e, stackTrace) {
    debugPrint('❌ Error during recalculation: $e');
    debugPrint('$stackTrace');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Recalculation Error: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}
