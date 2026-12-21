import 'package:flutter/material.dart';

import '../theme/khemra_theme.dart';

class KhemraAppBar extends StatelessWidget implements PreferredSizeWidget {
  const KhemraAppBar({
    super.key,
    this.title = 'ខេមរាបុត្រ',
    this.onLeadingPressed,
    this.leadingIcon = Icons.chevron_left_rounded,
    this.leadingTooltip = 'Back',
    this.onMenuPressed,
    this.extraAction,
  });

  final String title;
  final VoidCallback? onLeadingPressed;
  final IconData leadingIcon;
  final String leadingTooltip;
  final VoidCallback? onMenuPressed;
  final Widget? extraAction;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: KhemraColors.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1, color: KhemraColors.border),
      ),
      leading: onLeadingPressed == null
          ? null
          : IconButton(
              icon: Icon(
                leadingIcon,
                color: KhemraColors.navyPrimary,
                size: 26,
              ),
              tooltip: leadingTooltip,
              onPressed: onLeadingPressed,
            ),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: KhemraColors.navyPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          fontFamilyFallback: KhemraTheme.fontFallbacks,
        ),
      ),
      actions: [
        ?extraAction,
        if (onMenuPressed != null)
          IconButton(
            icon: const Icon(
              Icons.menu_rounded,
              color: KhemraColors.navyPrimary,
              size: 24,
            ),
            tooltip: 'Menu',
            onPressed: onMenuPressed,
          ),
        const SizedBox(width: 4),
      ],
    );
  }
}
