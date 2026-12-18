import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/spot.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.code});

  final String message;
  final int? statusCode;
  final String? code;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({SupabaseClient? client})
    : _supabase = client ?? Supabase.instance.client;

  final SupabaseClient _supabase;

  String? get currentUserId => _supabase.auth.currentUser?.id;

  Future<List<Spot>> listSpots() async {
    try {
      final rows = await _supabase
          .from('cleanup_spots')
          .select()
          .order('created_at', ascending: false);
      return (rows as List)
          .whereType<Map<String, dynamic>>()
          .map(Spot.fromJson)
          .toList(growable: false);
    } on PostgrestException catch (e) {
      throw ApiException(e.message);
    } catch (_) {
      throw const ApiException('تعذّر تحميل المواقع. تحقق من الاتصال.');
    }
  }

  Future<CommunityTotals> getCommunity() async {
    try {
      final data = await _supabase.rpc('get_community_totals');
      if (data is Map<String, dynamic>) {
        return CommunityTotals.fromJson(data);
      }
      return const CommunityTotals();
    } on PostgrestException catch (e) {
      throw ApiException(e.message);
    } catch (_) {
      throw const ApiException('تعذّر قراءة إحصاءات المجتمع.');
    }
  }

  Future<Spot> getSpot(int id) async {
    try {
      final row = await _supabase
          .from('cleanup_spots')
          .select()
          .eq('id', id)
          .single();
      return Spot.fromJson(row);
    } on PostgrestException catch (e) {
      throw ApiException(e.message);
    } catch (_) {
      throw const ApiException('تعذّر قراءة بيانات الموقع.');
    }
  }

  Future<CleanupTeam> getCleanupTeam(int id) async {
    try {
      final data = await _supabase.rpc(
        'get_cleanup_team',
        params: {'p_spot_id': id},
      );
      return CleanupTeam.fromJson(data as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      throw ApiException(e.message);
    }
  }

  Future<CleanupTeam> requestJoin(int id) async {
    try {
      final data = await _supabase.rpc(
        'request_join_cleanup',
        params: {'p_spot_id': id},
      );
      return CleanupTeam.fromJson(data as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      throw ApiException(e.message);
    }
  }

  Future<CleanupTeam> decideJoin({
    required int id,
    required String memberId,
    required bool approve,
  }) async {
    try {
      final data = await _supabase.rpc(
        'decide_join_cleanup',
        params: {
          'p_spot_id': id,
          'p_member_id': memberId,
          'p_approve': approve,
        },
      );
      return CleanupTeam.fromJson(data as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      throw ApiException(e.message);
    }
  }

  Future<Map<String, dynamic>> beginArrival(int id) async {
    return {'ticket': 'supabase-arrival-$id'};
  }

  Future<CleanupTeam> confirmArrival({
    required int id,
    required String ticket,
    required String photoUrl,
    required double latitude,
    required double longitude,
    required double? accuracy,
  }) async {
    try {
      final photoId = await _findPhotoIdByUrl(photoUrl);
      final data = await _supabase.rpc(
        'confirm_spot_arrival',
        params: {
          'p_spot_id': id,
          'p_photo_id': photoId,
          'p_lat': latitude,
          'p_lng': longitude,
        },
      );
      return CleanupTeam.fromJson(data as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      throw ApiException(e.message);
    }
  }

  Future<Spot> releaseCleanup(int id) async {
    try {
      final data = await _supabase.rpc(
        'release_spot_cleanup',
        params: {'p_spot_id': id},
      );
      return Spot.fromJson(data as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      throw ApiException(e.message);
    }
  }

  Future<({Spot spot, int awardedPoints})> cleanSpot({
    required int id,
    required String photoUrl,
    required double latitude,
    required double longitude,
  }) async {
    try {
      final photoId = await _findPhotoIdByUrl(photoUrl);
      final data = await _supabase.rpc(
        'complete_spot_cleanup',
        params: {
          'p_spot_id': id,
          'p_photo_id': photoId,
          'p_lat': latitude,
          'p_lng': longitude,
        },
      );
      final map = data as Map<String, dynamic>;
      return (
        spot: Spot.fromJson(map['spot'] as Map<String, dynamic>),
        awardedPoints: (map['awardedPoints'] as num?)?.toInt() ?? 0,
      );
    } on PostgrestException catch (e) {
      throw ApiException(e.message);
    }
  }

  Future<MyImpact> getMyImpact() async {
    try {
      final data = await _supabase.rpc('get_my_impact');
      return MyImpact.fromJson(data as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      throw ApiException(e.message);
    }
  }

  Future<bool> hasPhone() async {
    final uid = currentUserId;
    if (uid == null) return false;
    try {
      final row = await _supabase
          .from('profiles')
          .select('phone')
          .eq('id', uid)
          .maybeSingle();
      final phone = row?['phone'] as String?;
      return phone != null && phone.trim().isNotEmpty;
    } on PostgrestException catch (e) {
      throw ApiException(e.message);
    }
  }

  Future<void> savePhone(String phone) async {
    final uid = currentUserId;
    if (uid == null) throw const ApiException('يجب تسجيل الدخول أولاً.');
    final cleaned = phone.trim();
    if (cleaned.length < 7) {
      throw const ApiException('أدخل رقم هاتف صحيح.');
    }
    try {
      await _supabase
          .from('profiles')
          .upsert({'id': uid, 'phone': cleaned, 'updated_at': DateTime.now().toIso8601String()});
    } on PostgrestException catch (e) {
      throw ApiException(e.message);
    }
  }

  Future<Map<String, dynamic>> checkNearby({
    required double latitude,
    required double longitude,
  }) async {
    try {
      final data = await _supabase.rpc(
        'check_nearby_spot',
        params: {'p_lat': latitude, 'p_lng': longitude},
      );
      return data as Map<String, dynamic>;
    } on PostgrestException catch (e) {
      throw ApiException(e.message);
    }
  }

  Future<Map<String, dynamic>> uploadPhoto(Uint8List bytes) async {
    final uid = currentUserId;
    if (uid == null) throw const ApiException('يجب تسجيل الدخول أولاً.');
    if (bytes.length > 2 * 1024 * 1024) {
      throw const ApiException('حجم الصورة أكبر من ٢ ميغابايت.');
    }

    final hash = sha256.convert(bytes).toString();
    final path = '$uid/${DateTime.now().millisecondsSinceEpoch}_$hash.jpg';

    try {
      await _supabase.storage.from('cleanup-photos').uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: false,
            ),
          );

      final publicUrl = _supabase.storage
          .from('cleanup-photos')
          .getPublicUrl(path);

      final inserted = await _supabase
          .from('cleanup_photos')
          .insert({
            'owner_id': uid,
            'storage_path': path,
            'public_url': publicUrl,
            'hash': hash,
          })
          .select('id')
          .single();

      final photoId = inserted['id'] as String;

      final fnResp = await _supabase.functions.invoke(
        'analyze-photo',
        body: {'photoId': photoId, 'publicUrl': publicUrl},
      );

      if (fnResp.status != 200) {
        await _supabase.from('cleanup_photos').delete().eq('id', photoId);
        final errData = fnResp.data;
        final msg = errData is Map && errData['error'] is String
            ? errData['error'] as String
            : 'تعذّر تحليل الصورة.';
        throw ApiException(msg, statusCode: fnResp.status);
      }

      final payload = fnResp.data as Map<String, dynamic>;
      return {
        'id': photoId,
        'photoUrl': publicUrl,
        'analysis': payload['analysis'],
      };
    } on StorageException catch (e) {
      throw ApiException(e.message);
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        throw const ApiException('هذه الصورة مرفوعة مسبقاً. التقط صورة جديدة.');
      }
      throw ApiException(e.message);
    } on FunctionException catch (e) {
      throw ApiException(e.details?.toString() ?? 'تعذّر تحليل الصورة.');
    }
  }

  Future<Spot> createSpot({
    required String title,
    required String description,
    required double latitude,
    required double longitude,
    required String photoUrl,
  }) async {
    try {
      final photoId = await _findPhotoIdByUrl(photoUrl);
      final data = await _supabase.rpc(
        'create_cleanup_spot',
        params: {
          'p_title': title,
          'p_description': description,
          'p_lat': latitude,
          'p_lng': longitude,
          'p_photo_id': photoId,
        },
      );
      return Spot.fromJson(data as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      throw ApiException(e.message);
    }
  }

  Future<String> _findPhotoIdByUrl(String publicUrl) async {
    final row = await _supabase
        .from('cleanup_photos')
        .select('id')
        .eq('public_url', publicUrl)
        .maybeSingle();
    if (row == null || row['id'] is! String) {
      throw const ApiException('تعذّر العثور على سجل الصورة.');
    }
    return row['id'] as String;
  }

  String publicUrl(String path) => path;
}
