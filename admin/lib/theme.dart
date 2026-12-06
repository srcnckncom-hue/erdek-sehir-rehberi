import 'package:material_ui/material_ui.dart';

/// Panelin renkleri: siyah-beyaz, sade. Eski adlar (navy, blue, orange) diğer
/// sayfalarda kullanıldığı için korunur; hepsi artık siyah tonları.
abstract final class AdminColors {
  static const ink = Color(0xFF0A0A0A);
  static const navy = ink;
  static const blue = ink;
  static const orange = ink;
  static const background = Color(0xFFF6F6F6);
  static const surface = Colors.white;
  static const border = Color(0xFFE6E6E6);
  static const muted = Color(0xFF6B6B6B);
  static const faint = Color(0xFFF0F0F0);
  static const sidebar = Color(0xFF0A0A0A);
  static const sidebarMuted = Color(0xFF8C8C8C);

  /// Durum renkleri yalnızca küçük işaretlerde (başarılı / hata).
  static const success = Color(0xFF16A34A);
  static const danger = Color(0xFFDC2626);
}

abstract final class AdminTheme {
  static ThemeData get light {
    const scheme = ColorScheme.light(
      primary: AdminColors.ink,
      onPrimary: Colors.white,
      secondary: AdminColors.ink,
      onSecondary: Colors.white,
      surface: AdminColors.surface,
      onSurface: AdminColors.ink,
      surfaceContainerHighest: AdminColors.faint,
      outline: Color(0xFFD4D4D4),
      outlineVariant: AdminColors.border,
      error: AdminColors.danger,
    );
    const radius = BorderRadius.all(Radius.circular(10));
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AdminColors.background,
      splashFactory: NoSplash.splashFactory,
      dividerTheme: const DividerThemeData(color: AdminColors.border, thickness: 1, space: 1),
      cardTheme: const CardThemeData(
        color: AdminColors.surface,
        elevation: 0,
        margin: EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
          side: BorderSide(color: AdminColors.border),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AdminColors.surface,
        foregroundColor: AdminColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AdminColors.ink,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        shape: Border(bottom: BorderSide(color: AdminColors.border)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AdminColors.ink,
          foregroundColor: Colors.white,
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: const RoundedRectangleBorder(borderRadius: radius),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AdminColors.ink,
          minimumSize: const Size(44, 44),
          side: const BorderSide(color: Color(0xFFD4D4D4)),
          shape: const RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AdminColors.ink),
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: AdminColors.surface,
        selectedColor: AdminColors.ink,
        secondarySelectedColor: AdminColors.ink,
        checkmarkColor: Colors.white,
        side: BorderSide(color: Color(0xFFD4D4D4)),
        shape: StadiumBorder(),
        labelStyle: TextStyle(color: AdminColors.ink),
        secondaryLabelStyle: TextStyle(color: Colors.white),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : null),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AdminColors.ink : null),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: AdminColors.ink, linearTrackColor: AdminColors.faint),
      listTileTheme: const ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
      ),
      tooltipTheme: const TooltipThemeData(
        decoration: BoxDecoration(color: AdminColors.ink, borderRadius: BorderRadius.all(Radius.circular(6))),
        textStyle: TextStyle(color: Colors.white, fontSize: 12),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AdminColors.ink,
        contentTextStyle: TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: AdminColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
      ),
    );
  }
}

/// Sayfa içi bölüm başlığı (ince siyah çizgi + başlık + açıklama).
class AdminSectionTitle extends StatelessWidget {
  const AdminSectionTitle(this.title, {super.key, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              width: 3,
              height: subtitle == null ? 18 : 36,
              margin: const EdgeInsets.only(right: 10),
              decoration: const BoxDecoration(
                color: AdminColors.ink,
                borderRadius: BorderRadius.all(Radius.circular(2)),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AdminColors.ink,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (subtitle != null)
                    Text(subtitle!, style: const TextStyle(fontSize: 13, color: AdminColors.muted)),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      );
}
