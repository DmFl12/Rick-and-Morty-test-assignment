// ignore_for_file: unrelated_type_equality_checks

import 'package:dio/dio.dart';
import 'package:rick_test/config/constrains/api_constrains.dart';
import 'package:rick_test/core/model/character.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:internet_connection_checker/internet_connection_checker.dart';
import 'package:rick_test/core/cache/cache_manager.dart';
import 'package:flutter/foundation.dart';

class ApiService {
  
  final Dio _dio;
  final _internetChecker = InternetConnectionChecker.createInstance();
  final _cacheManager = AppCacheManager();
  DateTime? _lastConnectivityCheck;
  bool? _lastConnectivityResult;
  
  ApiService() : _dio = Dio(BaseOptions(
    baseUrl: ApiConstants.baseUrl,
    connectTimeout: const Duration(seconds: 5),
    receiveTimeout: const Duration(seconds: 3),
  )) {
    _dio.interceptors.add(LogInterceptor(
      requestBody: true,
      responseBody: true,
      error: true,
      logPrint: (object) => debugPrint(object.toString()),
    ));
  }

  Future<List<Character>> getCharacters(int page) async {
    List<Character>? cachedData;
    
    try {
      cachedData = await _cacheManager.getCachedCharacters(page);
      final hasConnection = await _getConnectionStatus();
      
      if (!hasConnection) {
        return _handleOfflineMode(cachedData, page);
      }

      return await _fetchCharactersFromApi(page, cachedData);
    } catch (e) {
      return _handleError(e, cachedData);
    }
  }

  Future<bool> _getConnectionStatus() async {
    // Проверяем подключение не чаще чем раз в 5 секунд
    if (_lastConnectivityCheck != null && 
        DateTime.now().difference(_lastConnectivityCheck!) < const Duration(seconds: 5)) {
      return _lastConnectivityResult ?? false;
    }

    try {
      final connectivity = await Connectivity().checkConnectivity();
      if (connectivity == ConnectivityResult.none) {
        _updateConnectivityStatus(false);
        return false;
      }

      final hasConnection = await _internetChecker.hasConnection;
      _updateConnectivityStatus(hasConnection);
      return hasConnection;
    } catch (e) {
      _updateConnectivityStatus(false);
      return false;
    }
  }

  void _updateConnectivityStatus(bool status) {
    _lastConnectivityCheck = DateTime.now();
    _lastConnectivityResult = status;
  }

  List<Character> _handleOfflineMode(List<Character>? cachedData, int page) {
    if (cachedData != null) {
      debugPrint('Используем кэш для страницы $page');
      return cachedData;
    }
    throw Exception('Нет подключения к интернету и отсутствуют кэшированные данные');
  }

  Future<List<Character>> _fetchCharactersFromApi(
    int page,
    List<Character>? cachedData,
  ) async {
    try {
      final response = await _dio.get(
        ApiConstants.charactersEndpoint,
        queryParameters: {'page': page},
      );

      if (response.statusCode == 200 && response.data['results'] != null) {
        final characters = (response.data['results'] as List)
            .map((json) => Character.fromJson(json))
            .toList();

        // Кэшируем данные асинхронно
        _cacheManager.cacheCharacters(page, characters).catchError(
          (e) => debugPrint('Ошибка кэширования: $e'),
        );

        return characters;
      }
      
      throw Exception('Некорректный ответ от сервера');
    } on DioException catch (e) {
      if (cachedData != null) {
        debugPrint('Ошибка сети, возвращаем кэш для страницы $page');
        return cachedData;
      }
      throw _handleDioError(e);
    }
  }

  List<Character> _handleError(dynamic error, List<Character>? cachedData) {
    if (cachedData != null) {
      debugPrint('Произошла ошибка, возвращаем кэш: $error');
      return cachedData;
    }
    throw error;
  }

  Exception _handleDioError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
        return Exception('Превышено время ожидания соединения');
      case DioExceptionType.sendTimeout:
        return Exception('Превышено время отправки запроса');
      case DioExceptionType.receiveTimeout:
        return Exception('Превышено время получения ответа');
      case DioExceptionType.badResponse:
        return Exception('Ошибка сервера: ${e.response?.statusCode}');
      case DioExceptionType.connectionError:
        return Exception('Ошибка подключения к серверу');
      default:
        return Exception('Ошибка сети: ${e.message}');
    }
  }

  // Future<List<Character>> getAllCharacters() async {
  //   List<Character> allCharacters = [];
  //   int page = 1;
  //   bool hasMore = true;

  //   while (hasMore) {
  //     try {
  //       final response = await _dio.get('$baseUrl/character?page=$page');
  //       if (response.statusCode == 200) {
  //         List<dynamic> results = response.data['results'];
  //         allCharacters.addAll(results.map((json) => Character.fromJson(json)));
  //         hasMore = response.data['info']['next'] != null;
  //         page++;
  //       } else {
  //         throw Exception('Failed to load characters');
  //       }
  //     } catch (e) {
  //       throw Exception('Error: $e');
  //     }
  //   }
  //   return allCharacters;
  // }

  Future<Character> getCharacterById(int id) async {
    try {
      final response = await _dio.get('/character/$id');
      if (response.statusCode == 200) {
        return Character.fromJson(response.data);
      } else {
        throw Exception('Failed to load character');
      }
    } catch (e) {
      throw Exception('Error: $e');
    }
  }
}