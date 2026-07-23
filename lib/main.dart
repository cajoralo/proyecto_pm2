import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/auth/auth_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://gmwsbezbrserbvlpwkqd.supabase.co',
    publishableKey:
        'sb_publishable_LC7nkjREnDBgwB2Lm5qmKw_lGqnH7Yo',
  );

  runApp(const AppFarmacia());
}

class AppFarmacia extends StatelessWidget {
  const AppFarmacia({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'FarmaServices',

      locale: const Locale('es', 'EC'),

      supportedLocales: const [
        Locale('es', 'EC'),
        Locale('es'),
      ],

      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],

      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xff146C43),
        ),
        scaffoldBackgroundColor:
            const Color(0xffF3F6F9),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
        ),
      ),

      home: const AuthGate(),
    );
  }
}