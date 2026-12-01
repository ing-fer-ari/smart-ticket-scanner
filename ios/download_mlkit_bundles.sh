#!/bin/sh
# Descarga el modelo latino de ML Kit para iOS (LatinOCRResources.bundle).
#
# Con Swift Package Manager los recursos del modelo no se copian solos al
# paquete de la app. Ejecutar en macOS desde la carpeta del proyecto:
#
#   sh ios/download_mlkit_bundles.sh
#
# y luego, en Xcode: Runner > Build Phases > Copy Bundle Resources > "+" >
# Add Other… > ios/MLKitResources/LatinOCRResources.bundle (sin copiar).
set -e
VERSION="9.0.3"
DEST="$(cd "$(dirname "$0")" && pwd)/MLKitResources"
mkdir -p "$DEST"
cd "$DEST"
if [ -d "LatinOCRResources.bundle" ]; then
  echo "LatinOCRResources.bundle ya existe en $DEST"
  exit 0
fi
curl -fL -o LatinOCRResources.bundle.zip \
  "https://github.com/d-date/google-mlkit-swiftpm/releases/download/${VERSION}/LatinOCRResources.bundle.zip"
unzip -q LatinOCRResources.bundle.zip
rm LatinOCRResources.bundle.zip
echo "Listo: $DEST/LatinOCRResources.bundle"
