import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/api_client.dart';
import '../models/recording_model.dart';

class PresignedUrlResponse {
  final bool success;
  final String uploadUrl;
  final String fileUrl;
  final String filePath;
  final int expiresIn;
  final String method; // POST or PUT
  final Map<String, dynamic> formFields; // AWS signature fields for multipart POST

  PresignedUrlResponse({
    required this.success,
    required this.uploadUrl,
    required this.fileUrl,
    required this.filePath,
    required this.expiresIn,
    this.method = 'PUT',
    this.formFields = const {},
  });

  factory PresignedUrlResponse.fromJson(Map<String, dynamic> json) {
    // Legacy API response: { success, upload_url, file_url, file_path, expires_in }
    final uploadUrl = (json['upload_url'] ?? '').toString();
    // Legacy uses PUT-to-S3 by default. If the server returns form_fields,
    // we fall back to multipart POST.
    final hasFormFields = json['form_fields'] is Map &&
        (json['form_fields'] as Map).isNotEmpty;
    final method = (json['method'] ?? (hasFormFields ? 'POST' : 'PUT'))
        .toString()
        .toUpperCase();

    String fileUrl = (json['file_url'] ?? '').toString();
    if (fileUrl.isEmpty && uploadUrl.isNotEmpty) {
      final qIndex = uploadUrl.indexOf('?');
      fileUrl = qIndex > 0 ? uploadUrl.substring(0, qIndex) : uploadUrl;
    }

    final formFields = <String, dynamic>{};
    if (json['form_fields'] is Map) {
      (json['form_fields'] as Map).forEach((k, v) {
        formFields[k.toString()] = v;
      });
    }

    return PresignedUrlResponse(
      success: json['success'] as bool? ?? true,
      uploadUrl: uploadUrl,
      fileUrl: fileUrl,
      filePath: (json['file_path'] ?? '').toString(),
      expiresIn: json['expires_in'] is int ? json['expires_in'] as int : 300,
      method: method,
      formFields: formFields,
    );
  }
}

abstract class RecordingUploadDataSource {
  Future<PresignedUrlResponse> getPresignedUrl({
    required int vendorId,
    required String fileName,
    required String mimeType,
    int fileSize,
  });

  Future<bool> uploadToS3({
    required PresignedUrlResponse presigned,
    required String filePath,
    required String mimeType,
  });
}

class RecordingUploadDataSourceImpl implements RecordingUploadDataSource {
  final ApiClient apiClient;

  RecordingUploadDataSourceImpl({required this.apiClient});

  String _getMimeType(String fileName) {
    final extension = fileName.toLowerCase().split('.').last;
    switch (extension) {
      case 'mp3':
        return 'audio/mpeg';
      case 'wav':
        return 'audio/wav';
      case 'm4a':
        return 'audio/mp4';
      case 'aac':
        return 'audio/aac';
      case 'ogg':
        return 'audio/ogg';
      case 'opus':
        return 'audio/opus';
      case 'amr':
        return 'audio/amr';
      case '3gp':
        return 'audio/3gpp';
      case 'flac':
        return 'audio/flac';
      case 'wma':
        return 'audio/x-ms-wma';
      case 'webm':
        return 'audio/webm';
      default:
        return 'audio/mpeg';
    }
  }

  @override
  Future<PresignedUrlResponse> getPresignedUrl({
    required int vendorId,
    required String fileName,
    required String mimeType,
    int fileSize = 0,
  }) async {
    try {
      // Sanitize fileName: replace spaces with underscores and remove + character
      final sanitizedFileName = fileName
          .replaceAll('+', '')
          .replaceAll(' ', '_');

      // If no explicit vendorId was passed (background isolates use 0 fallback),
      // recover it from SharedPreferences.
      int effectiveVendorId = vendorId;
      if (effectiveVendorId == 0) {
        final prefs = await SharedPreferences.getInstance();
        effectiveVendorId = prefs.getInt('vendor_id') ?? 0;
      }

      if (effectiveVendorId == 0) {
        throw Exception('No vendor_id found - please logout and login again');
      }

      final requestBody = {
        'vendor_id': effectiveVendorId,
        'file_name': sanitizedFileName,
        'mime_type': mimeType,
        if (fileSize > 0) 'file_size': fileSize,
      };

      debugPrint('\x1B[32m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\x1B[0m');
      debugPrint('\x1B[32m[API] 🚀 PRESIGNED URL REQUEST\x1B[0m');
      debugPrint('\x1B[32m[API] URL: ${ApiConstants.baseUrl}${ApiConstants.presignedUrl}\x1B[0m');
      debugPrint('\x1B[32m[API] Method: POST\x1B[0m');
      debugPrint('\x1B[32m[API] Vendor ID: $effectiveVendorId\x1B[0m');
      debugPrint('\x1B[32m[API] Auth: Bearer ${apiClient.authToken?.substring(0, 20) ?? "NONE"}...\x1B[0m');
      debugPrint('\x1B[32m[API] Body: $requestBody\x1B[0m');
      debugPrint('\x1B[32m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\x1B[0m');

      final response = await apiClient.dio.post(
        ApiConstants.presignedUrl,
        data: requestBody,
      );

      debugPrint('\x1B[32m[API] ✅ Response: ${response.statusCode} - ${response.data}\x1B[0m');

      if (response.statusCode == 200 || response.statusCode == 201) {
        return PresignedUrlResponse.fromJson(response.data);
      } else {
        throw Exception('Failed to get presigned URL: ${response.statusCode}');
      }
    } on DioException catch (e) {
      debugPrint('\x1B[32m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\x1B[0m');
      debugPrint('\x1B[32m[API] ❌ PRESIGNED URL ERROR\x1B[0m');
      debugPrint('\x1B[32m[API] URL: ${e.requestOptions.uri}\x1B[0m');
      debugPrint('\x1B[32m[API] Status: ${e.response?.statusCode}\x1B[0m');
      debugPrint('\x1B[32m[API] Response: ${e.response?.data}\x1B[0m');
      debugPrint('\x1B[32m[API] Message: ${e.message}\x1B[0m');
      debugPrint('\x1B[32m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\x1B[0m');
      throw Exception('Network error getting presigned URL: ${e.message}');
    }
  }

  @override
  Future<bool> uploadToS3({
    required PresignedUrlResponse presigned,
    required String filePath,
    required String mimeType,
  }) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        throw Exception('File not found: $filePath');
      }

      final fileSize = await file.length();
      _logBlue('📦 File size: ${(fileSize / 1024).toStringAsFixed(1)} KB');
      _logBlue('📦 Method: ${presigned.method}');
      _logBlue('📦 Upload URL: ${presigned.uploadUrl}');

      // Use a separate Dio instance for S3 upload (no interceptors = no auth header)
      final s3Dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 300),
        receiveTimeout: const Duration(seconds: 60),
      ));

      int lastProgress = 0;
      Response response;

      if (presigned.method == 'POST' && presigned.formFields.isNotEmpty) {
        // Multipart POST fallback (if backend returns form_fields)
        final formMap = <String, dynamic>{};

        presigned.formFields.forEach((key, value) {
          formMap[key] = value.toString();
        });

        _logBlue('📦 Form fields: ${formMap.keys.toList()}');

        formMap['file'] = await MultipartFile.fromFile(
          filePath,
          filename: file.path.split('/').last,
          contentType: DioMediaType.parse(mimeType),
        );

        final formData = FormData.fromMap(formMap);

        response = await s3Dio.post(
          presigned.uploadUrl,
          data: formData,
          options: Options(headers: {}),
          onSendProgress: (sent, total) {
            final progress = ((sent / total) * 100).toInt();
            if (progress >= lastProgress + 20 || progress == 100) {
              _logBlue('📤 Upload progress: $progress% ($sent / $total bytes)');
              lastProgress = progress;
            }
          },
        );
      } else {
        // Legacy default: PUT raw bytes to the presigned URL.
        final fileBytes = await file.readAsBytes();
        response = await s3Dio.put(
          presigned.uploadUrl,
          data: fileBytes,
          options: Options(
            headers: {
              'Content-Type': mimeType,
              'Content-Length': fileSize.toString(),
            },
            contentType: mimeType,
            requestEncoder: (request, options) => fileBytes,
          ),
          onSendProgress: (sent, total) {
            final progress = ((sent / total) * 100).toInt();
            if (progress >= lastProgress + 20 || progress == 100) {
              _logBlue('📤 Upload progress: $progress% ($sent / $total bytes)');
              lastProgress = progress;
            }
          },
        );
      }

      _logBlue('📤 S3 Response: ${response.statusCode}');
      return response.statusCode == 200 ||
          response.statusCode == 201 ||
          response.statusCode == 204;
    } on DioException catch (e) {
      if (e.type == DioExceptionType.sendTimeout) {
        _logRed('❌ Upload timed out - slow network');
      } else if (e.type == DioExceptionType.connectionTimeout) {
        _logRed('❌ Connection timed out');
      }
      throw Exception('Failed to upload to S3: ${e.message}');
    } catch (e) {
      throw Exception('Error uploading to S3: $e');
    }
  }

  void _logBlue(String message) {
    print('\x1B[34m$message\x1B[0m');
  }

  Future<RecordingModel?> uploadRecording({
    required RecordingModel recording,
    required int vendorId,
  }) async {
    try {
      final mimeType = _getMimeType(recording.fileName);

      _logGreen('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
      _logGreen('📤 UPLOADING: ${recording.fileName}');
      _logGreen('   Phone: ${recording.phoneNumber ?? 'Unknown'}');

      // Get actual file size from disk if recording.fileSize is 0
      int actualFileSize = recording.fileSize;
      if (actualFileSize == 0) {
        try {
          final f = File(recording.playablePath);
          if (await f.exists()) {
            actualFileSize = await f.length();
          }
        } catch (_) {}
      }

      final presignedResponse = await getPresignedUrl(
        vendorId: vendorId,
        fileName: recording.fileName,
        mimeType: mimeType,
        fileSize: actualFileSize,
      );

      final playPath = recording.playablePath;
      final uploadSuccess = await uploadToS3(
        presigned: presignedResponse,
        filePath: playPath,
        mimeType: mimeType,
      );

      if (uploadSuccess) {
        _logGreen('✅ SUCCESS: Uploaded to S3');
        _logGreen('   S3 Path: ${presignedResponse.filePath}');
        _logGreen('   File URL: ${presignedResponse.fileUrl}');
        _logGreen('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');

        return recording.copyWith(
          isUploaded: true,
          uploadUrl: presignedResponse.fileUrl,
          s3Path: presignedResponse.filePath,
          uploadedAt: DateTime.now(),
        );
      } else {
        _logRed('❌ FAILED: Upload to S3 failed');
        return null;
      }
    } catch (e) {
      _logRed('❌ ERROR: $e');
      return null;
    }
  }

  void _logGreen(String message) {
    print('\x1B[32m$message\x1B[0m');
  }

  void _logRed(String message) {
    print('\x1B[31m$message\x1B[0m');
  }
}
