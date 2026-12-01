import '../models/attendance_policy.dart';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/models.dart';
import '../services/location_service.dart';
import 'osm_map_view.dart';

class JobsMap extends StatelessWidget {
  const JobsMap({
    super.key,
    required this.center,
    required this.jobs,
    required this.onJobTap,
    this.tileProvider,
    this.interactive = true,
  });
  final GeoPoint center;
  final List<Job> jobs;
  final ValueChanged<Job> onJobTap;
  final TileProvider? tileProvider;
  final bool interactive;
  List<List<Job>> get _groups {
    final groups = <String, List<Job>>{};
    for (final job in jobs) {
      final key =
          '${job.latitude.toStringAsFixed(4)}:${job.longitude.toStringAsFixed(4)}';
      (groups[key] ??= []).add(job);
    }
    return groups.values.toList();
  }

  Future<void> _chooseCluster(BuildContext context, List<Job> group) async {
    final chosen = await showModalBottomSheet<Job>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '${group.length} công trình gần nhau',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final job in group)
              ListTile(
                title: Text(job.title),
                subtitle: Text('${money(job.salaryPerDay)}/ngày'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(context, job),
              ),
          ],
        ),
      ),
    );
    if (chosen != null && context.mounted) onJobTap(chosen);
  }

  @override
  Widget build(BuildContext context) => OsmMapView(
    center: center,
    tileProvider: tileProvider,
    interactive: interactive,
    circles: [
      for (final job in jobs)
        CircleMarker(
          point: LatLng(job.latitude, job.longitude),
          radius: attendanceRadiusMeters,
          useRadiusInMeter: true,
          color: Theme.of(context).colorScheme.primary.withValues(alpha: .10),
          borderColor: Theme.of(context).colorScheme.primary
              .withValues(alpha: .40),
          borderStrokeWidth: 1.5,
        ),
    ],
    fitPoints: jobs.map((j) => GeoPoint(j.latitude, j.longitude)).toList(),
    markers: [
      Marker(
        point: LatLng(center.latitude, center.longitude),
        width: 20,
        height: 20,
        child: Tooltip(
          message: 'Vị trí đang tìm',
          child: Container(
            decoration: BoxDecoration(
              color: Colors.blue,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
            ),
          ),
        ),
      ),
      for (final group in _groups)
        if (group.length > 1)
          Marker(
            point: LatLng(group.first.latitude, group.first.longitude),
            width:
                116 +
                (MediaQuery.textScalerOf(context).scale(12) - 12).clamp(0, 48) *
                    8,
            height:
                52 +
                (MediaQuery.textScalerOf(context).scale(12) - 12).clamp(0, 48) *
                    2,
            child: Semantics(
              button: true,
              label: '${group.length} công trình gần nhau',
              child: FilledButton.tonal(
                key: ValueKey('job-cluster-${group.first.id}'),
                onPressed: () => _chooseCluster(context, group),
                child: Text('${group.length} công trình', maxLines: 1),
              ),
            ),
          )
        else
          for (final job in group)
            Marker(
              point: LatLng(job.latitude, job.longitude),
              width:
                  112 +
                  (MediaQuery.textScalerOf(context).scale(12) - 12).clamp(
                        0,
                        48,
                      ) *
                      8,
              height:
                  56 +
                  (MediaQuery.textScalerOf(context).scale(12) - 12).clamp(
                        0,
                        48,
                      ) *
                      2,
              alignment: Alignment.topCenter,
              child: Tooltip(
                message: '${job.title} · ${money(job.salaryPerDay)}/ngày',
                child: Semantics(
                  button: true,
                  label: 'Công trình ${job.title}',
                  child: GestureDetector(
                    key: ValueKey('job-marker-${job.id}'),
                    onTap: () => onJobTap(job),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x22000000),
                                blurRadius: 8,
                                offset: Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Text(
                            '${(job.salaryPerDay / 1000).toStringAsFixed(job.salaryPerDay % 1000 == 0 ? 0 : 1)}k',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                            maxLines: 1,
                          ),
                        ),
                        Icon(
                          Icons.arrow_drop_down,
                          color: Theme.of(context).colorScheme.primary,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    ],
  );
}
