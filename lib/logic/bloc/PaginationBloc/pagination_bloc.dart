import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import '../../../core/service/api_service.dart';
import '../../../core/model/character.dart';
import '../../../core/cache/cache_manager.dart';

part 'pagination_event.dart';
part 'pagination_state.dart';

class PaginationBloc extends Bloc<PaginationEvent, PaginationState> {
  final ApiService _apiService;
  final _cacheManager = AppCacheManager();
  int _currentPage = 1;
  bool _hasMore = true;
  bool _isLoading = false;
  List<Character> _characters = [];
  bool _isOnline = true;

  PaginationBloc(this._apiService) : super(PaginationInitial()) {
    on<LoadInitialPage>(_onLoadInitialPage);
    on<LoadNextPage>(_onLoadNextPage);
    on<RefreshCharacters>(_onRefreshCharacters);
    on<UpdateConnectivityStatus>(_onUpdateConnectivityStatus);
  }

  Future<void> _onLoadInitialPage(LoadInitialPage event, Emitter<PaginationState> emit) async {
    if (_isLoading) return;
    _isLoading = true;

    try {
      emit(PaginationLoading([]));
      final cachedCharacters = await _cacheManager.getCachedCharacters(1);
      if (cachedCharacters != null && cachedCharacters.isNotEmpty) {
        _characters = cachedCharacters;
        _currentPage = 2;
        _hasMore = cachedCharacters.isNotEmpty;
        emit(PaginationLoaded(List.from(_characters), _hasMore));
      }

      final freshCharacters = await _apiService.getCharacters(1);
      
      await _cacheManager.cacheCharacters(1, freshCharacters);
      _characters = freshCharacters;
      _currentPage = 2;
      _hasMore = freshCharacters.isNotEmpty;
      emit(PaginationLoaded(List.from(_characters), _hasMore));
    } catch (e) {
      print('Ошибка загрузки начальной страницы: $e');

      if (_characters.isNotEmpty) {
        emit(PaginationLoaded(List.from(_characters), _hasMore));
      } else {
        emit(PaginationError(e.toString()));
      }

    } finally {
      _isLoading = false;
    }
  }

  Future<void> _onLoadNextPage(LoadNextPage event, Emitter<PaginationState> emit) async {
    if (_isLoading || !_hasMore) return;
    _isLoading = true;

    try {
      emit(PaginationLoading(List.from(_characters)));
      final cachedCharacters = await _cacheManager.getCachedCharacters(_currentPage);

      if (cachedCharacters != null && cachedCharacters.isNotEmpty) {
        _characters.addAll(cachedCharacters);
        emit(PaginationLoaded(List.from(_characters), _hasMore));
      }
      
      final newCharacters = await _apiService.getCharacters(_currentPage);
      await _cacheManager.cacheCharacters(_currentPage, newCharacters);
      if (newCharacters.isNotEmpty) {
        _characters.addAll(newCharacters);
        _currentPage++;
        _hasMore = newCharacters.length >= 20;
        emit(PaginationLoaded(List.from(_characters), _hasMore));
      } else {
        _hasMore = false;
        emit(PaginationLoaded(List.from(_characters), false));
      }
    } catch (e) {
      debugPrint('Ошибка загрузки следующей страницы: $e');
      if (_characters.isNotEmpty) {
        emit(PaginationLoaded(List.from(_characters), _hasMore));
      } else {
        emit(PaginationError(e.toString()));
      }
    } finally {
      _isLoading = false;
    }
  }

  Future<void> _onRefreshCharacters(RefreshCharacters event, Emitter<PaginationState> emit) async {
    _currentPage = 1;
    _hasMore = true;
    _characters.clear();

    await _cacheManager.clearCache();
    add(LoadInitialPage());
  }

  Future<void> _onUpdateConnectivityStatus(
    UpdateConnectivityStatus event,
    Emitter<PaginationState> emit,
  ) async {
    _isOnline = event.isOnline;
    if (_isOnline && state is PaginationLoaded) {
      await _updateCachedData(_currentPage - 1, emit); // Передаем emit
    }
  }

  Future<void> _updateCachedData(int page, Emitter<PaginationState> emit) async {
    try {
      final freshCharacters = await _apiService.getCharacters(page);
      await _cacheManager.cacheCharacters(page, freshCharacters); // Используем cacheCharacters
      if (!isClosed && page == 1) {
        _characters = freshCharacters;
        emit(PaginationLoaded(List.from(_characters), _hasMore));
      }
    } catch (e) {
      debugPrint('Ошибка обновления кэшированных данных: $e');
    }
  }
}