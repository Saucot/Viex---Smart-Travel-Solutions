import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class ViexPalette {
  static const blue = Color(0xFF0176A9);
  static const blueDeep = Color(0xFF00577D);
  static const cyan = Color(0xFF00B8D9);
  static const sky = Color(0xFFD9F4F7);
  // Las superficies existentes conservan su función con los tonos institucionales.
  static const sand = Color(0xFFE5F4F8);
  static const ivory = Color(0xFFF5F7F9);
  static const ink = Color(0xFF222936);
  static const muted = Color(0xFF515B6A);
  static const lightGrey = Color(0xFFD9E2EA);
  static const controlOutline = Color(0xFF788592);
  static const success = Color(0xFF176545);
  static const error = Color(0xFF9B3831);
  static const warning = Color(0xFF8A4B08);
  static const orange = Color(0xFFFF9651);
  static const medal = Color(0xFF806019);
  static const terracotta = Color(0xFF865932);
}

class ViexPillButton extends StatelessWidget {
  const ViexPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.background = ViexPalette.blue,
    this.foreground = Colors.white,
    this.borderColor,
  });

  final String label;
  final VoidCallback onPressed;
  final Color background;
  final Color foreground;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          minimumSize: const Size(0, 52),
          shape: StadiumBorder(
            side: borderColor == null
                ? BorderSide.none
                : BorderSide(color: borderColor!),
          ),
        ),
        child: Text(label, style: const TextStyle(fontSize: 19)),
      ),
    );
  }
}

class ViexField extends StatelessWidget {
  const ViexField({
    super.key,
    required this.label,
    required this.controller,
    required this.hint,
    this.icon = Icons.person_outline,
    this.iconAsset,
    this.keyboardType,
    this.obscureText = false,
    this.enabled = true,
    this.suffixIcon,
    this.validator,
  });

  final String label;
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final String? iconAsset;
  final TextInputType? keyboardType;
  final bool obscureText;
  final bool enabled;
  final Widget? suffixIcon;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 9),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          obscureText: obscureText,
          enabled: enabled,
          validator: validator,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: ViexPalette.muted),
            suffixIcon: suffixIcon,
            prefixIcon: iconAsset == null
                ? Icon(icon, color: ViexPalette.muted)
                : Padding(
                    padding: const EdgeInsets.all(10),
                    child: Image.asset(
                      iconAsset!,
                      width: 26,
                      height: 26,
                      errorBuilder: (context, error, stackTrace) =>
                          Icon(icon, color: ViexPalette.muted),
                    ),
                  ),
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(15),
              borderSide: const BorderSide(color: ViexPalette.controlOutline),
            ),
          ),
        ),
      ],
    );
  }
}

class ViexBottomNav extends StatelessWidget {
  const ViexBottomNav({super.key, required this.active});
  final int active;
  static const paths = ['/inicio', '/explorar', '/itinerarios', '/misiones'];

  @override
  Widget build(BuildContext context) => NavigationBar(
    height: 70,
    selectedIndex: active,
    onDestinationSelected: (index) {
      if (index != active) context.go(paths[index]);
    },
    destinations: const [
      NavigationDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home),
        label: 'Inicio',
      ),
      NavigationDestination(
        icon: Icon(Icons.explore_outlined),
        selectedIcon: Icon(Icons.explore),
        label: 'Explorar',
      ),
      NavigationDestination(
        icon: Icon(Icons.map_outlined),
        selectedIcon: Icon(Icons.map),
        label: 'Itinerarios',
      ),
      NavigationDestination(
        icon: Icon(Icons.flag_outlined),
        selectedIcon: Icon(Icons.flag),
        label: 'Misiones',
      ),
    ],
  );
}

class ViexExperienceImage extends StatelessWidget {
  const ViexExperienceImage({
    super.key,
    required this.asset,
    this.height = 160,
  });
  final String asset;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      asset,
      fit: BoxFit.cover,
      height: height,
      width: double.infinity,
      errorBuilder: (context, error, stackTrace) => Container(
        height: height,
        color: const Color(0xFFECECEC),
        alignment: Alignment.center,
        child: const Icon(
          Icons.landscape_outlined,
          color: Colors.grey,
          size: 38,
        ),
      ),
    );
  }
}

class ViexPasswordVisibilityButton extends StatelessWidget {
  const ViexPasswordVisibilityButton({
    super.key,
    required this.show,
    required this.label,
    required this.onPressed,
  });

  final bool show;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: '${show ? 'Ocultar' : 'Mostrar'} $label',
      onPressed: onPressed,
      icon: Icon(show ? Icons.visibility_off : Icons.visibility),
    );
  }
}

class ViexAuthDivider extends StatelessWidget {
  const ViexAuthDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Expanded(child: Divider(color: ViexPalette.lightGrey)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Text('o', style: TextStyle(color: ViexPalette.muted)),
        ),
        Expanded(child: Divider(color: ViexPalette.lightGrey)),
      ],
    );
  }
}

class ViexGoogleButton extends StatelessWidget {
  const ViexGoogleButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        backgroundColor: Colors.white,
        foregroundColor: ViexPalette.ink,
        side: const BorderSide(color: ViexPalette.controlOutline),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ExcludeSemantics(
            child: Image.asset(
              'assets/figma/google.png',
              width: 22,
              height: 22,
              errorBuilder: (_, _, _) => const Icon(
                Icons.account_circle_outlined,
                size: 22,
                color: ViexPalette.blueDeep,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(label, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}
