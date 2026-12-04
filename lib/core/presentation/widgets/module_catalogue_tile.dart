import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/presentation/theme.dart';
import '../../navigation/module_definition.dart';

class ModuleCatalogueTile extends StatelessWidget {
  const ModuleCatalogueTile({
    super.key,
    required this.module,
    required this.accessLabels,
    required this.onTap,
  });

  final ModuleDefinition module;
  final List<String> accessLabels;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final access = accessLabels.isEmpty
        ? 'No access'
        : accessLabels.join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfacePrimary,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppTheme.brandPrimaryTint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    module.code,
                    style: const TextStyle(
                      fontFamily: AppTheme.fontHeading,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.brandSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              module.acronym,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: AppTheme.fontBody,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.brandSecondary,
                              ),
                            ),
                          ),
                          if (module.source ==
                              ModuleDataSource.unavailable) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF4D6),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'Service pending',
                                style: TextStyle(
                                  fontFamily: AppTheme.fontBody,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF795000),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          const Icon(
                            Icons.chevron_right,
                            size: 18,
                            color: AppTheme.textTertiary,
                          ),
                        ],
                      ),
                      const SizedBox(height: 1),
                      Text(
                        module.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppTheme.fontHeading,
                          fontSize: 15,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        module.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppTheme.fontBody,
                          fontSize: 12,
                          height: 1.45,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Your access: $access',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppTheme.fontBody,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ModuleCatalogueEntryTile extends StatelessWidget {
  const ModuleCatalogueEntryTile({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppTheme.surfacePrimary,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: () => context.push('/modules'),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppTheme.brandPrimaryTint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.grid_view_outlined,
                    size: 20,
                    color: AppTheme.brandSecondary,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Module catalogue',
                        style: TextStyle(
                          fontFamily: AppTheme.fontHeading,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Find your cooperative modules by code, acronym, or name',
                        style: TextStyle(
                          fontFamily: AppTheme.fontBody,
                          fontSize: 12,
                          height: 1.45,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: AppTheme.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
