// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:async';
import 'dart:html' as html;
import 'package:indexed_db/indexed_db.dart' as idb;
import 'dart:typed_data';

abstract class LocalAudioStorage {
  Future<void> write(String name, Uint8List bytes);
  Future<Uint8List?> read(String name);
  Future<void> delete(String name);
}

LocalAudioStorage createLocalAudioStorage() => IndexedDbAudioStorage();

class IndexedDbAudioStorage implements LocalAudioStorage {
  static const _databaseName = 'equalizer_pro_audio_library';
  static const _storeName = 'audio';

  Future<idb.Database> _open() async {
    final factory = html.window.indexedDB;
    if (factory == null) {
      throw UnsupportedError('IndexedDB is unavailable in this browser context.');
    }
    final request = factory.open(
      _databaseName,
      version: 1,
      onUpgradeNeeded: (event) {
        final database = (event.target as idb.OpenDBRequest).result as idb.Database;
        database.createObjectStore(_storeName);
      },
    );
    return _request<idb.Database>(request);
  }

  Future<T> _request<T>(idb.Request request) {
    final completer = Completer<T>();
    request.onSuccess.listen((_) {
      if (!completer.isCompleted) completer.complete(request.result as T);
    });
    request.onError.listen((_) {
      if (!completer.isCompleted) {
        completer.completeError(request.error ?? StateError('IndexedDB request failed.'));
      }
    });
    return completer.future;
  }

  Future<void> _transactionDone(idb.Transaction transaction) {
    final completer = Completer<void>();
    transaction.onComplete.listen((_) {
      if (!completer.isCompleted) completer.complete();
    });
    transaction.onAbort.listen((_) {
      if (!completer.isCompleted) {
        completer.completeError(transaction.error ?? StateError('IndexedDB transaction aborted.'));
      }
    });
    transaction.onError.listen((_) {
      if (!completer.isCompleted) {
        completer.completeError(transaction.error ?? StateError('IndexedDB transaction failed.'));
      }
    });
    return completer.future;
  }

  @override
  Future<void> write(String name, Uint8List bytes) async {
    final database = await _open();
    try {
      final transaction = database.transaction(_storeName, 'readwrite');
      final done = _transactionDone(transaction);
      await _request<Object?>(transaction.objectStore(_storeName).put(bytes, name));
      await done;
    } finally {
      database.close();
    }
  }

  @override
  Future<Uint8List?> read(String name) async {
    final database = await _open();
    try {
      final transaction = database.transaction(_storeName, 'readonly');
      final done = _transactionDone(transaction);
      final value = await _request<Object?>(transaction.objectStore(_storeName).getObject(name));
      await done;
      if (value is ByteBuffer) return Uint8List.view(value);
      if (value is List) {
        return Uint8List.fromList(value.cast<int>());
      }
      if (value is Uint8List) return value;
      return null;
    } finally {
      database.close();
    }
  }

  @override
  Future<void> delete(String name) async {
    final database = await _open();
    try {
      final transaction = database.transaction(_storeName, 'readwrite');
      final done = _transactionDone(transaction);
      await _request<Object?>(transaction.objectStore(_storeName).delete(name));
      await done;
    } finally {
      database.close();
    }
  }
}
