import 'package:material_ui/material_ui.dart';

const ink = Color(0xFF0E1B2E);
const muted = Color(0xFF52607A);
const line = Color(0xFFD9E1EC);
const blue = Color(0xFF0B57D0);
const deep = Color(0xFF083E99);
const tint = Color(0xFFE8F1FF);
const page = Color(0xFFF5F8FC);
const green = Color(0xFF0B6E3D);
const greenTint = Color(0xFFE0F4E8);
const orange = Color(0xFFA84300);
const orangeTint = Color(0xFFFFEFE0);

const _p = 'packages/droply_core/';

TextStyle heading(double size, [Color color = ink]) =>
    TextStyle(fontFamily: '${_p}Baloo2', fontSize: size, fontWeight: FontWeight.w700, height: 1.15, color: color);

TextStyle body(double size, {FontWeight weight = FontWeight.w400, Color color = ink}) =>
    TextStyle(fontFamily: '${_p}Mukta', fontSize: size, fontWeight: weight, height: 1.35, color: color);

ThemeData droplyTheme() {
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  OutlineInputBorder box(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: w));
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: blue, primary: blue, surface: Colors.white, error: orange),
    fontFamily: '${_p}Mukta',
    scaffoldBackgroundColor: Colors.white,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.white, foregroundColor: ink, elevation: 0, scrolledUnderElevation: 0, centerTitle: false,
      titleTextStyle: heading(23), shape: const Border(bottom: BorderSide(color: line)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 52), shape: shape, textStyle: body(17, weight: FontWeight.w700)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52), shape: shape, foregroundColor: blue, side: const BorderSide(color: Color(0xFF9DBDF0)), textStyle: body(17, weight: FontWeight.w700)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: body(17, color: const Color(0xFF5F6D85)),
      border: box(const Color(0xFFA9B6C9)), enabledBorder: box(const Color(0xFFA9B6C9)), focusedBorder: box(blue, 2),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white, indicatorColor: tint, height: 68,
      labelTextStyle: WidgetStatePropertyAll(body(13, weight: FontWeight.w600)),
    ),
    snackBarTheme: SnackBarThemeData(backgroundColor: ink, behavior: SnackBarBehavior.floating, contentTextStyle: body(16, color: Colors.white)),
  );
}
