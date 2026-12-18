import 'dart:typed_data';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api_client.dart';
import '../../models/spot.dart';

class LocatedPhoto {
  const LocatedPhoto({
    required this.bytes,
    required this.latitude,
    required this.longitude,
    required this.accuracy,
  });

  final Uint8List bytes;
  final double latitude;
  final double longitude;
  final double accuracy;
}

class AnalyzedPhoto {
  const AnalyzedPhoto({
    required this.photo,
    required this.photoUrl,
    required this.analysis,
  });

  final LocatedPhoto photo;
  final String photoUrl;
  final PhotoAnalysis analysis;
}

class PhotoFlow {
  const PhotoFlow._();

  static final ImagePicker _picker = ImagePicker();

  static Future<LocatedPhoto?> captureWithLocation() async {
    final file = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 92,
      preferredCameraDevice: CameraDevice.rear,
    );
    if (file == null) return null;
    final position = await currentPosition();
    final bytes = await _compress(file.path);
    return LocatedPhoto(
      bytes: bytes,
      latitude: position.latitude,
      longitude: position.longitude,
      accuracy: position.accuracy,
    );
  }

  static Future<AnalyzedPhoto> analyze({
    required ApiClient api,
    required LocatedPhoto photo,
  }) async {
    final result = await api.uploadPhoto(photo.bytes);
    final rawAnalysis = result['analysis'];
    final photoUrl = result['photoUrl'];
    if (rawAnalysis is! Map<String, dynamic> || photoUrl is! String) {
      throw const ApiException('لم تصل نتيجة الصورة من الخادم.');
    }
    return AnalyzedPhoto(
      photo: photo,
      photoUrl: photoUrl,
      analysis: PhotoAnalysis.fromJson(rawAnalysis),
    );
  }

  static Future<Position> currentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const ApiException('فعّل خدمة الموقع ثم حاول مرة أخرى.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw const ApiException('نحتاج إذن الموقع لتحديد مكان البلاغ.');
    }
    if (permission == LocationPermission.deniedForever) {
      throw const ApiException(
        'إذن الموقع مرفوض نهائيًا. اسمح به من إعدادات الهاتف.',
      );
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.best,
        timeLimit: Duration(seconds: 30),
      ),
    );
  }

  static double distanceMeters({
    required double fromLatitude,
    required double fromLongitude,
    required double toLatitude,
    required double toLongitude,
  }) => Geolocator.distanceBetween(
    fromLatitude,
    fromLongitude,
    toLatitude,
    toLongitude,
  );

  static Future<Uint8List> _compress(String path) async {
    for (final quality in [78, 66, 54, 42]) {
      final result = await FlutterImageCompress.compressWithFile(
        path,
        minWidth: 1400,
        minHeight: 1400,
        quality: quality,
        format: CompressFormat.jpeg,
      );
      if (result != null && result.length <= 2 * 1024 * 1024) return result;
    }
    throw const ApiException('حجم الصورة كبير. التقط صورة أخرى للمكان.');
  }
}
