import 'package:permission_handler/permission_handler.dart';

enum CameraAccess { granted, denied, permanentlyDenied, restricted }

/// Manejo de permisos de cámara (Android: CAMERA; iOS: NSCameraUsageDescription).
/// La galería usa el selector del sistema (Photo Picker en Android 13+, PHPicker en
/// iOS) que no requiere permisos de almacenamiento.
class PermissionService {
  Future<CameraAccess> cameraStatus() async => _map(await Permission.camera.status);

  /// Pide el permiso si todavía se puede pedir.
  Future<CameraAccess> requestCamera() async {
    final status = await Permission.camera.status;
    if (status.isGranted || status.isLimited) return CameraAccess.granted;
    if (status.isPermanentlyDenied) return CameraAccess.permanentlyDenied;
    if (status.isRestricted) return CameraAccess.restricted;
    return _map(await Permission.camera.request());
  }

  Future<bool> openSystemSettings() => openAppSettings();

  CameraAccess _map(PermissionStatus s) {
    if (s.isGranted || s.isLimited) return CameraAccess.granted;
    if (s.isPermanentlyDenied) return CameraAccess.permanentlyDenied;
    if (s.isRestricted) return CameraAccess.restricted;
    return CameraAccess.denied;
  }
}
