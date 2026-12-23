import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:fpdart/fpdart.dart';

import 'package:ciro_chat_app/core/network/dio_client.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/chat/domain/entities/message.dart';
import 'package:ciro_chat_app/features/chat/domain/entities/chat_session.dart';
import 'package:ciro_chat_app/features/auth/data/datasources/auth_local_data_source.dart';

abstract class ChatRemoteDataSource {
  Future<void> connect();
  Future<void> disconnect();
  void sendMessage(String text);

  Future<Either<Failure, String>> createPrivateChatRoom(String targetUserId);
  Future<Either<Failure, Map<String, String>>> syncMessageStatuses(
    List<String> clientMessageIds,
  );
  Future<Either<Failure, Map<String, dynamic>>> uploadFile(File file);
  Future<Either<Failure, List<ChatSession>>> fetchRooms();
  Future<Either<Failure, List<Message>>> fetchRoomMessages(String roomId);
  // Group chat API endpoints
  Future<Either<Failure, Map<String, dynamic>>> createGroup(
    String groupName,
    List<String> participants,
    String? avatarUrl,
  );
  Future<Either<Failure, void>> addParticipants(
    String roomId,
    List<String> participants,
  );
  Future<Either<Failure, void>> removeParticipant(
    String roomId,
    String participantId,
  );
  Future<Either<Failure, String?>> leaveGroup(String roomId);
  Future<Either<Failure, void>> updateGroup(
    String roomId, {
    String? name,
    String? avatarUrl,
  });

  // Block User API endpoints
  Future<Either<Failure, void>> blockUser(String targetUserId);
  Future<Either<Failure, void>> unblockUser(String targetUserId);
  Future<Either<Failure, List<String>>> getBlockList();
}

@LazySingleton(as: ChatRemoteDataSource)
class ChatRemoteDataSourceImpl implements ChatRemoteDataSource {
  final DioClient _dioClient;
  final AuthLocalDataSource _authLocalDataSource;

  // Incoming messages belong to ChatCubit alone: SocketService.onNewMessage
  // holds one handler, and a second owner here silently replaced it.
  ChatRemoteDataSourceImpl(this._dioClient, this._authLocalDataSource);

  @override
  Future<void> connect() async {
    // SocketService manages the connection globally, so we no longer manually connect here.
    // The AuthCubit calls _socketService.connect(token) directly.
  }

  @override
  Future<void> disconnect() async {
    // SocketService manages the connection globally.
  }

  @override
  void sendMessage(String text) {
    // Left empty. The Cubit uses _socketService directly to send messages
    // with correct roomId, messageId, etc.
  }

  // ── Helper ──────────────────────────────────────────────────────────────

  Dio get _dio => _dioClient.dio;

  // ── Group Chat API Endpoints ──────────────────────────────────────────────

  @override
  Future<Either<Failure, Map<String, dynamic>>> createGroup(
    String groupName,
    List<String> participants,
    String? avatarUrl,
  ) async {
    try {
      final response = await _dio.post(
        '/chat/group/create', // Assuming standard modular monolith path
        data: {
          'name': groupName,
          'participants': participants,
          'avatarUrl': avatarUrl,
        },
      );
      if (response.statusCode == 201 || response.statusCode == 200) {
        final raw = response.data;
        final payload = (raw is Map && raw.containsKey('data'))
            ? raw['data'] as Map<String, dynamic>
            : raw as Map<String, dynamic>;
        return Right(payload);
      }
      return Left(
        ServerFailure(response.data['message'] ?? 'Failed to create group'),
      );
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> addParticipants(
    String roomId,
    List<String> participants,
  ) async {
    try {
      final response = await _dio.post(
        '/chat/group/$roomId/add',
        data: {'phoneNumbersToAdd': participants},
      );
      if (response.statusCode == 200) {
        return const Right(null);
      }
      return Left(
        ServerFailure(response.data['message'] ?? 'Failed to add participants'),
      );
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> removeParticipant(
    String roomId,
    String participantId,
  ) async {
    try {
      final response = await _dio.post(
        '/chat/group/$roomId/remove',
        data: {'phoneNumberToRemove': participantId},
      );
      if (response.statusCode == 200) {
        return const Right(null);
      }
      return Left(
        ServerFailure(
          response.data['message'] ?? 'Failed to remove participant',
        ),
      );
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, String?>> leaveGroup(String roomId) async {
    try {
      final response = await _dio.post('/chat/group/$roomId/leave');
      if (response.statusCode == 200) {
        final newAdmin = response.data['newAdmin'] as String?;
        return Right(newAdmin);
      }
      return Left(
        ServerFailure(response.data['message'] ?? 'Failed to leave group'),
      );
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> updateGroup(
    String roomId, {
    String? name,
    String? avatarUrl,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (name != null && name.trim().isNotEmpty) body['name'] = name.trim();
      if (avatarUrl != null) body['avatarUrl'] = avatarUrl;

      final response = await _dio.patch('/chat/group/$roomId', data: body);
      if (response.statusCode == 200) return const Right(null);
      return Left(
        ServerFailure(response.data['message'] ?? 'Failed to update group'),
      );
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  // ── Block User API Endpoints ──────────────────────────────────────────────

  @override
  Future<Either<Failure, void>> blockUser(String targetUserId) async {
    try {
      final response = await _dio.post('/chat/block/$targetUserId');
      if (response.statusCode == 200) {
        return const Right(null);
      }
      return Left(
        ServerFailure(response.data['message'] ?? 'Failed to block user'),
      );
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> unblockUser(String targetUserId) async {
    try {
      final response = await _dio.delete('/chat/block/$targetUserId');
      if (response.statusCode == 200) {
        return const Right(null);
      }
      return Left(
        ServerFailure(response.data['message'] ?? 'Failed to unblock user'),
      );
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<String>>> getBlockList() async {
    try {
      final response = await _dio.get('/chat/block-list');
      if (response.statusCode == 200) {
        final data = response.data;
        // Assume data is an array of IDs or contains an array
        List<dynamic> list;
        if (data is List) {
          list = data;
        } else if (data['data'] is List) {
          list = data['data'];
        } else {
          list = [];
        }
        return Right(list.map((e) => e.toString()).toList());
      }
      return Left(
        ServerFailure(response.data['message'] ?? 'Failed to get block list'),
      );
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  // ── Private Chat API Endpoints ──────────────────────────────────────────────

  @override
  Future<Either<Failure, String>> createPrivateChatRoom(
    String targetUserId,
  ) async {
    try {
      final response = await _dio.post(
        '/chat/private/resolve',
        data: {'userId': targetUserId},
      );
      final data = response.data['data'] ?? response.data;
      final roomId = data['roomId'] ?? data['_id'] ?? data['id'];
      if (roomId == null) {
        return Left(ServerFailure('Backend returned no roomId'));
      }
      return Right(roomId.toString());
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  /// The server takes at most this many ids per request (a 400 above it).
  static const _syncStatusesBatch = 500;

  @override
  Future<Either<Failure, Map<String, String>>> syncMessageStatuses(
    List<String> clientMessageIds,
  ) async {
    if (clientMessageIds.isEmpty) return const Right({});
    try {
      debugPrint(
        '[ChatRemoteDataSource] syncStatuses → sending ${clientMessageIds.length} ids',
      );
      final statuses = <String, String>{};
      for (
        var start = 0;
        start < clientMessageIds.length;
        start += _syncStatusesBatch
      ) {
        final response = await _dio.post(
          '/chat/messages/sync-statuses',
          data: {
            'clientMessageIds': clientMessageIds
                .skip(start)
                .take(_syncStatusesBatch)
                .toList(),
          },
        );
        statuses.addAll(_parseStatuses(response.data));
      }
      return Right(statuses);
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  /// One sync-statuses response: a list, or a map with it under `data` or
  /// `statuses`. Anything else yields no statuses.
  static Map<String, String> _parseStatuses(dynamic rawData) {
    final List<dynamic> rawList;
    if (rawData is List) {
      rawList = rawData;
    } else if (rawData is Map) {
      final inner = rawData['data'] ?? rawData['statuses'];
      if (inner is! List) return const {};
      rawList = inner;
    } else {
      return const {};
    }
    return {
      for (final item in rawList)
        if (item is Map &&
            item['clientMessageId'] != null &&
            item['status'] != null)
          item['clientMessageId'].toString(): item['status'].toString(),
    };
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> uploadFile(File file) async {
    final fileName = file.path.split(Platform.pathSeparator).last;
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(file.path, filename: fileName),
    });
    try {
      final response = await _dio.post(
        '/chat/upload',
        data: formData,
        options: Options(
          headers: {'Content-Type': 'multipart/form-data'},
          sendTimeout: const Duration(minutes: 10),
          receiveTimeout: const Duration(minutes: 5),
        ),
      );
      final raw = response.data;
      final payload = (raw is Map && raw.containsKey('data'))
          ? raw['data'] as Map<String, dynamic>
          : raw as Map<String, dynamic>;
      return Right(payload);
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<ChatSession>>> fetchRooms() async {
    try {
      final currentUserPhone = await _authLocalDataSource.getUserPhone() ?? '';
      final response = await _dio.get('/chat/rooms');

      final raw = response.data;
      final List<dynamic> roomsJson = (raw is List)
          ? raw
          : (raw['data'] ?? raw['rooms'] ?? []);
      debugPrint('[ChatRemoteDataSource] Fetched ${roomsJson.length} room(s)');

      final List<ChatSession> chatSessions = [];

      for (final json in roomsJson) {
        try {
          chatSessions.add(
            ChatSession.fromJson(
              json as Map<String, dynamic>,
              currentUserPhone,
            ),
          );
        } catch (parseError) {
          debugPrint(
            '[ChatRemoteDataSource] Skipped malformed room: $parseError',
          );
        }
      }
      return Right(chatSessions);
    } on DioException catch (e) {
      debugPrint('[ChatRemoteDataSource] fetchRooms failed: $e');
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      debugPrint('[ChatRemoteDataSource] fetchRooms failed: $e');
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<Message>>> fetchRoomMessages(
    String roomId,
  ) async {
    try {
      final response = await _dio.get('/chat/rooms/$roomId/messages');
      if (response.statusCode == 200) {
        final data = response.data;
        List<dynamic> messagesJson = [];
        if (data is List) {
          messagesJson = data;
        } else if (data['data'] is List) {
          messagesJson = data['data'];
        } else {
          messagesJson = [];
        }
        final messages = messagesJson
            .map((e) => Message.fromNetworkMap(e as Map<String, dynamic>))
            .toList();
        return Right(messages);
      }
      return Left(
        ServerFailure(response.data['message'] ?? 'Failed to fetch messages'),
      );
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }
}
