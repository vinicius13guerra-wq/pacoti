import 'package:flutter/material.dart';
import '../screens/splash_screen.dart';
import '../screens/auth_screen.dart';
import '../screens/home_screen.dart';
import '../screens/protocol_screen.dart';
import '../screens/tracking_screen.dart';
import '../screens/residents_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/edit_profile_screen.dart';
import '../screens/privacy_policy_screen.dart';

class AppRoutes {
  static const String splash = '/';
  static const String auth = '/auth';
  static const String home = '/home';
  static const String protocol = '/protocol';
  static const String tracking = '/tracking';
  static const String residents = '/residents';
  static const String settings = '/settings';
  static const String profile = '/profile';
  static const String editProfile = '/edit-profile';
  static const String privacyPolicy = '/privacy-policy';
}

Route<dynamic> generateRoute(RouteSettings settings) {
  switch (settings.name) {
    case AppRoutes.splash:
      return MaterialPageRoute(builder: (_) => const SplashScreen());
    case AppRoutes.auth:
      return MaterialPageRoute(builder: (_) => const AuthScreen());
    case AppRoutes.home:
      return MaterialPageRoute(builder: (_) => const MainScreen(initialIndex: 0));
    case AppRoutes.protocol:
      return MaterialPageRoute(builder: (_) => const MainScreen(initialIndex: 1));
    case AppRoutes.tracking:
      return MaterialPageRoute(builder: (_) => const MainScreen(initialIndex: 2));
    case AppRoutes.residents:
      return MaterialPageRoute(builder: (_) => const MainScreen(initialIndex: 3));
    case AppRoutes.settings:
      return MaterialPageRoute(builder: (_) => const MainScreen(initialIndex: 4));
    case AppRoutes.profile:
      return MaterialPageRoute(builder: (_) => const ProfileScreen());
    case AppRoutes.editProfile:
      return MaterialPageRoute(builder: (_) => const EditProfileScreen());
    case AppRoutes.privacyPolicy:
      return MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen());
    default:
      return MaterialPageRoute(builder: (_) => const SplashScreen());
  }
}

class MainScreen extends StatefulWidget {
  final int initialIndex;

  const MainScreen({
    super.key,
    this.initialIndex = 0,
  });

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  late int _currentIndex;
  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _screens = const [
      HomeScreen(),
      ProtocolScreen(),
      TrackingScreen(),
      ResidentsScreen(),
      SettingsScreen(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Início',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.inventory_2_outlined),
            activeIcon: Icon(Icons.inventory_2),
            label: 'Protocolo',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.search_outlined),
            activeIcon: Icon(Icons.search),
            label: 'Rastreio',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.people_outline),
            activeIcon: Icon(Icons.people),
            label: 'Moradores',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings_outlined),
            activeIcon: Icon(Icons.settings),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
}
