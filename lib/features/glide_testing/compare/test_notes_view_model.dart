import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../common/database/repository/glide_test_repository.dart';

class TestNotesViewModel extends ChangeNotifier {
  TestNotesViewModel(this._repository, this._glideTestId);

  final GlideTestRepository _repository;
  final int _glideTestId;
  Timer? _saveTimer;
  Future<bool>? _pendingSave;
  String _text = '';
  String _savedText = '';
  String? _originalText;
  bool _isEditing = false;
  bool _isDisposed = false;
  bool _hasSaveError = false;

  String get text => _text;
  bool get isEditing => _isEditing;
  bool get isSaving => _pendingSave != null;
  bool get hasUnsavedChanges => _text != _savedText;
  bool get hasSaveError => _hasSaveError;
  bool get canUndo => _originalText != null && _text != _originalText;

  void updateSavedNotes(String? notes) {
    // Database notifications must never replace an active draft or its undo copy.
    if (_isEditing || hasUnsavedChanges || isSaving) return;
    _text = _savedText = notes ?? '';
  }

  void beginEditing() {
    if (_isEditing) return;
    _originalText = _text;
    _isEditing = true;
    notifyListeners();
  }

  void changeText(String text) {
    _text = text;
    _hasSaveError = false;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), save);
    notifyListeners();
  }

  Future<bool> save() {
    _saveTimer?.cancel();
    if (_pendingSave != null) return _pendingSave!;
    if (!hasUnsavedChanges) return Future.value(true);
    final pending = Future<bool>.microtask(_saveChanges);
    _pendingSave = pending;
    notifyListeners();
    return pending;
  }

  Future<bool> _saveChanges() async {
    try {
      // Serialize writes and drain newer edits made while a write was in flight.
      while (hasUnsavedChanges) {
        final snapshot = _text;
        await _repository.updateNotes(_glideTestId, snapshot);
        _savedText = snapshot;
      }
      _hasSaveError = false;
      return true;
    } catch (_) {
      _hasSaveError = true;
      return false;
    } finally {
      _pendingSave = null;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<bool> finishEditing() async {
    if (!await save()) return false;
    _isEditing = false;
    if (!_isDisposed) notifyListeners();
    return true;
  }

  Future<bool> undo() {
    if (!canUndo) return Future.value(true);
    _text = _originalText!;
    _hasSaveError = false;
    notifyListeners();
    return save();
  }

  void discardUnsavedChanges() {
    _saveTimer?.cancel();
    _text = _savedText;
    _isEditing = false;
    _hasSaveError = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _isDisposed = true;
    super.dispose();
  }
}
