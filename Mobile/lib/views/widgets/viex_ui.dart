import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class ViexPalette {
  static const orange = Color(0xFFFF9651);
  static const blue = Color(0xFF0176A9);
  static const muted = Color(0xFF919191);
  static const lightGrey = Color(0xFFD9D9D9);
}

void showPendingFeature(BuildContext context, String feature) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('$feature: pendiente de integración. Esta es una demostración de UI.')),
  );
}

class ViexPillButton extends StatelessWidget {
  const ViexPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.background = ViexPalette.orange,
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
      height: 52,
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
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

class ViexSocialButton extends StatelessWidget {
  const ViexSocialButton({
    super.key,
    required this.provider,
    required this.verb,
    required this.onPressed,
  });

  final String provider;
  final String verb;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final isApple = provider == 'Apple';
    return SizedBox(
      height: 57,
      width: 290,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Image.asset(
          isApple ? 'assets/figma/apple.png' : 'assets/figma/google.png',
          width: 30,
          height: 30,
          errorBuilder: (context, error, stackTrace) => Icon(
            isApple ? Icons.apple : Icons.g_mobiledata,
            size: 30,
            color: isApple ? Colors.white : Colors.blue,
          ),
        ),
        label: Text('$verb con $provider', style: const TextStyle(fontSize: 14)),
        style: OutlinedButton.styleFrom(
          backgroundColor: isApple ? Colors.black : Colors.white,
          foregroundColor: isApple ? Colors.white : Colors.black,
          side: BorderSide(color: isApple ? Colors.black : ViexPalette.muted),
          shape: const StadiumBorder(),
        ),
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
    this.validator,
  });

  final String label;
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final String? iconAsset;
  final TextInputType? keyboardType;
  final bool obscureText;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 9),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          obscureText: obscureText,
          validator: validator,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: Color(0xFFB4B4B4)),
            prefixIcon: iconAsset == null
                ? Icon(icon, color: ViexPalette.muted)
                : Padding(
                    padding: const EdgeInsets.all(10),
                    child: Image.asset(iconAsset!, width: 26, height: 26,
                      errorBuilder: (context, error, stackTrace) =>
                          Icon(icon, color: ViexPalette.muted)),
                  ),
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(15),
              borderSide: const BorderSide(color: Color(0xFF747474)),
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

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        height: 72,
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0xFFB7B7B7))),
          color: Colors.white,
        ),
        child: Row(
          children: [
            _item(context, Icons.home, 'Inicio', 0, () => context.go('/inicio')),
            _item(context, Icons.search, 'Explorar', 1, () => context.go('/explorar')),
            _item(context, Icons.calendar_month_outlined, 'Itinerarios', 2,
                () => context.go('/itinerarios')),
            _item(context, Icons.account_circle_outlined, 'Perfil', 3,
                () => showPendingFeature(context, 'Perfil')),
          ],
        ),
      ),
    );
  }

  Widget _item(BuildContext context, IconData icon, String label, int index,
      VoidCallback onPressed) {
    return Expanded(
      child: IconButton(
        tooltip: label,
        onPressed: onPressed,
        isSelected: active == index,
        icon: Icon(icon, size: 38,
            color: active == index ? const Color(0xFF49B8F5) : Colors.grey.shade600),
      ),
    );
  }
}

class ViexExperienceImage extends StatelessWidget {
  const ViexExperienceImage({super.key, required this.asset, this.height = 160});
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
        child: const Icon(Icons.landscape_outlined, color: Colors.grey, size: 38),
      ),
    );
  }
}
