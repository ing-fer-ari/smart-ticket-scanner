import 'package:material_ui/material_ui.dart';

/// Logo de altona Diagnostics. El PNG tiene fondo blanco, así que se muestra sobre una
/// placa blanca redondeada para que se vea bien también en el tema oscuro.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.height = 32});

  static const asset = 'assets/images/altona_logo.png';

  /// Alto del logo (sin el margen de la placa).
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'altona Diagnostics',
      image: true,
      child: DecoratedBox(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(height * 0.3)),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: height * 0.3, vertical: height * 0.15),
          child: Image.asset(asset, height: height, fit: BoxFit.contain, excludeFromSemantics: true),
        ),
      ),
    );
  }
}
