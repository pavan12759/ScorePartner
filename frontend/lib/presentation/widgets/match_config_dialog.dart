import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/match_model.dart';
import '../../data/services/test_match_engine.dart';
import 'match/umpire_picker_section.dart';
import 'places_autocomplete_field.dart';

/// Dialog shown before starting a tournament match to configure match-specific settings
class MatchConfigDialog extends StatefulWidget {
  final String team1Name;
  final String team2Name;
  final int defaultOvers;
  final String? defaultVenue;
  final String matchFormat; // 'T20', 'ODI', 'Test', 'Custom'

  const MatchConfigDialog({
    super.key,
    required this.team1Name,
    required this.team2Name,
    required this.defaultOvers,
    this.defaultVenue,
    this.matchFormat = 'T20',
  });

  @override
  State<MatchConfigDialog> createState() => _MatchConfigDialogState();
}

class _MatchConfigDialogState extends State<MatchConfigDialog> {
  late int _overs;
  int _durationDays = 5;
  int _reserveDays = 0;
  late TextEditingController _venueController;
  double? _venueLatitude;
  double? _venueLongitude;
  bool _needsUmpire = false;
  List<MatchUmpire> _umpires = [];

  @override
  void initState() {
    super.initState();
    _overs = widget.matchFormat == 'Test'
        ? (widget.defaultOvers > 0 ? widget.defaultOvers : 90)
        : widget.defaultOvers;
    _venueController = TextEditingController(text: widget.defaultVenue ?? '');
  }

  @override
  void dispose() {
    _venueController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
      child: Padding(
        padding: EdgeInsets.all(20.w),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            // Header
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(8.w),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryOrange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                  child: Icon(Icons.settings, color: AppTheme.primaryOrange),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Text(
                    'Match Configuration',
                    style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            SizedBox(height: 8.h),
            Text(
              '${widget.team1Name} vs ${widget.team2Name}',
              style: TextStyle(color: th.textSecondary, fontSize: 14.sp),
            ),
            SizedBox(height: 16.h),
            
            // Format Info
            Container(
              padding: EdgeInsets.all(12.w),
              decoration: BoxDecoration(
                color: th.containerColor,
                borderRadius: BorderRadius.circular(8.r),
                border: Border.all(color: th.borderColor),
              ),
              child: Row(
                children: [
                   Icon(
                    widget.matchFormat == 'T20'
                        ? Icons.flash_on
                        : widget.matchFormat == 'ODI'
                            ? Icons.sports_cricket
                            : widget.matchFormat == 'Custom'
                                ? Icons.tune
                                : Icons.shield,
                    size: 20.sp,
                    color: th.textSecondary,
                  ),
                  SizedBox(width: 8.w),
                  Expanded(
                    flex: 3,
                    child: Text(
                      'Format: ${widget.matchFormat}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.bold, color: th.textPrimary),
                    ),
                  ),
                  if (widget.matchFormat == 'Test') ...[
                    SizedBox(width: 8.w),
                    Flexible(
                      flex: 2,
                      child: Text(
                        'Unlimited Overs',
                        textAlign: TextAlign.end,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.sp, color: th.textSecondary),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(height: 24.h),

            // Overs Selection or Test Duration
            if (widget.matchFormat == 'Test') ...[
              const Text(
                'Scheduled Match Duration (Days)',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              SizedBox(height: 8.h),
              Wrap(
                spacing: 8.w,
                runSpacing: 6.h,
                children: [2, 3, 4, 5].map((days) {
                  final selected = _durationDays == days;
                  return ChoiceChip(
                    label: Text('$days Days'),
                    selected: selected,
                    selectedColor: AppTheme.primaryOrange.withOpacity(0.2),
                    onSelected: (_) => setState(() => _durationDays = days),
                  );
                }).toList(),
              ),
              SizedBox(height: 8.h),
              Text(
                'Follow-on lead required: ${TestMatchEngine.followOnThresholdForDuration(matchDurationDays: _durationDays)} runs',
                style: TextStyle(fontSize: 12.sp, color: th.textSecondary),
              ),
              SizedBox(height: 8.h),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  'Reserve Day (+1 day if permitted)',
                  style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w500),
                ),
                value: _reserveDays > 0,
                activeColor: AppTheme.primaryOrange,
                onChanged: (val) => setState(() => _reserveDays = val ? 1 : 0),
              ),
            ] else ...[
              const Text(
                'Overs per Side',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              SizedBox(height: 8.h),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
                decoration: BoxDecoration(
                  color: th.containerColor,
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        onPressed: _overs > 1 ? () => setState(() => _overs--) : null,
                        icon: Icon(Icons.remove_circle_outline),
                        color: AppTheme.primaryOrange,
                      ),
                      SizedBox(width: 16.w),
                      Text(
                        '$_overs',
                        style: TextStyle(
                          fontSize: 32.sp,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryOrange,
                        ),
                      ),
                      SizedBox(width: 16.w),
                      IconButton(
                        onPressed: _overs < 50 ? () => setState(() => _overs++) : null,
                        icon: Icon(Icons.add_circle_outline),
                        color: AppTheme.primaryOrange,
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 8.h),
              Wrap(
                spacing: 8,
                children: (widget.matchFormat == 'T20'
                        ? [10, 12, 15, 20]
                        : widget.matchFormat == 'Custom'
                            ? [5, 6, 8, 10, 12, 15, 20]
                            : [20, 30, 40, 50])
                    .map((o) => ChoiceChip(
                          label: Text('$o'),
                          selected: _overs == o,
                          selectedColor: AppTheme.primaryOrange.withOpacity(0.2),
                          onSelected: (_) => setState(() => _overs = o),
                        ))
                    .toList(),
              ),
            ],
            SizedBox(height: 20.h),

            // Venue Input
            const Text(
              'Venue (Optional)',
              style: TextStyle(fontWeight: FontWeight.w500),
            ),
            SizedBox(height: 8.h),
            PlacesAutocompleteField(
              label: 'Venue (Optional)',
              hint: 'Enter match venue',
              controller: _venueController,
              prioritizeGrounds: true,
              onPlaceSelected: (name, address, lat, lng) {
                setState(() {
                  _venueLatitude = lat;
                  _venueLongitude = lng;
                });
              },
            ),
            SizedBox(height: 16.h),

            UmpirePickerSection(
              needsUmpire: _needsUmpire,
              onNeedsUmpireChanged: (val) => setState(() {
                _needsUmpire = val;
                if (!val) _umpires = [];
              }),
              umpires: _umpires,
              onUmpiresChanged: (list) => setState(() => _umpires = list),
              compact: true,
            ),
            SizedBox(height: 24.h),

            // Actions
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      padding: EdgeInsets.symmetric(vertical: 14.h),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12.r),
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context, {
                        'overs': _overs,
                        'matchDurationDays': _durationDays,
                        'reserveDays': _reserveDays,
                        'venue': _venueController.text.trim().isEmpty 
                            ? null 
                            : _venueController.text.trim(),
                        'latitude': _venueLatitude,
                        'longitude': _venueLongitude,
                        'needsUmpire': _needsUmpire,
                        'umpires': _needsUmpire ? _umpires : const <MatchUmpire>[],
                      });
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryOrange,
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.symmetric(vertical: 14.h),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12.r),
                      ),
                    ),
                    child: const Text('Proceed to Toss', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
            ),
          ],
          ),
        ),
      ),
    );
  }
}
