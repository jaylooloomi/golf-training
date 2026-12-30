part of 'main.dart';

const badMetadata =
    '標註損壞，已隔離，原片保留|Invalid labels isolated|注釈を隔離しました|잘못된 주석 분리됨';
const writeError =
    '寫入失敗，請重試|Write failed. Retry.|書込失敗、再試行してください|저장 실패. 다시 시도하세요';
const readError =
    '無法讀取標註，已保留原檔，請重試。|Cannot read annotations. Original retained. Retry.|注釈を読み取れません。元のファイルを保持しました。再試行してください。|주석을 읽을 수 없습니다. 원본은 유지됩니다. 다시 시도하세요.';
const deleteWarning =
    '將刪除這部影片和它的標註，無法復原。|This video and its annotations will be deleted. This cannot be undone.|この動画と注釈を削除します。元に戻せません。|이 동영상과 주석을 삭제합니다. 되돌릴 수 없습니다.';
const deleteError =
    '刪除失敗，影片與標註都還在|Deletion failed. The video and annotations are still here.|削除に失敗しました。動画と注釈は残っています。|삭제에 실패했습니다. 동영상과 주석이 남아 있습니다.';

const originalSaved =
    '原片已保存，可從歷史紀錄重試。|Original saved. Retry from History.|元の動画は保存済みです。履歴から再試行できます。|원본이 저장되었습니다. 기록에서 다시 시도하세요.';

// Only complete copies should appear in History. The partial file reserves
// the same numeric ID as its final movie, even across concurrent imports.
Future<File> reserveClip(Directory dir, DateTime now) async {
  final taken = <String>{};
  await for (final entry in dir.list(followLinks: false)) {
    taken.add(entry.path.split(Platform.pathSeparator).last.split('.').first);
  }
  for (var id = now.millisecondsSinceEpoch; ; id++) {
    if (taken.contains('$id')) continue;
    final movie = File('${dir.path}/$id.mp4.importing');
    try {
      await movie.create(exclusive: true);
      // A concurrent writer may have published this ID since dir.list().
      if (await File('${dir.path}/$id.mp4').exists()) {
        await movie.delete();
        continue;
      }
      return movie;
    } on PathExistsException {
      continue;
    }
  }
}

File metadata(File file) => File('${file.path}.json');

// Only a completed copy receives the extension watched by history.
File publishClip(File staged) {
  if (!staged.path.endsWith('.mp4.importing'))
    throw ArgumentError.value(staged.path);
  final path = staged.path.substring(
    0,
    staged.path.length - '.importing'.length,
  );
  if (staged.lengthSync() == 0 ||
      FileSystemEntity.typeSync(path, followLinks: false) !=
          FileSystemEntityType.notFound) {
    throw FileSystemException('Cannot publish import', path);
  }
  return staged.renameSync(path);
}

// Serialize each clip's read-modify-write cycle, including replay updates.
final _writes = <String, Future<void>>{};
Future<T> _withWriter<T>(File file, Future<T> Function() write) async {
  final key = file.absolute.uri.normalizePath().toString();
  final previous = _writes[key];
  final done = Completer<void>();
  _writes[key] = done.future;
  try {
    if (previous != null) await previous;
    return await write();
  } finally {
    if (identical(_writes[key], done.future)) _writes.remove(key);
    done.complete();
  }
}

Future<void> persist(File file, Meta data, {bool requireMovie = false}) =>
    _withWriter(file, () => _replaceMetadata(file, data, requireMovie));

Future<File> _claimTemporary(File side) async {
  // A collision may be an interrupted write or a live writer. Never reuse it.
  for (var i = 0; ; i++) {
    final candidate = File('${side.path}.tmp${i == 0 ? '' : '.$i'}');
    try {
      return await candidate.create(exclusive: true);
    } on PathExistsException {
      if (await FileSystemEntity.type(candidate.path, followLinks: false) !=
          FileSystemEntityType.file)
        rethrow;
    }
  }
}

Future<void> _replaceMetadata(File file, Meta data, bool requireMovie) async {
  final side = metadata(file);
  final tmp = await _claimTemporary(side);
  try {
    await tmp.writeAsString(jsonEncode(data), flush: true);
    if (requireMovie && !file.existsSync())
      throw FileSystemException('Clip no longer exists', file.path);
    tmp.renameSync(side.path);
  } catch (_) {
    try {
      tmp.deleteSync();
    } on FileSystemException {
      // Preserve the original error. A later write will skip this path.
    }
    rethrow;
  }
}

Future<Meta> updateMetadata(File file, Meta current, Meta changes) =>
    _withWriter(file, () async {
      Meta? latest;
      try {
        latest = await readMeta(file);
        if (latest == null)
          throw FileSystemException('Invalid annotations', file.path);
      } on PathNotFoundException {
        if (!file.existsSync() || metadata(file).existsSync()) rethrow;
      }
      final updated = <String, dynamic>{...latest ?? current, ...changes};
      await _replaceMetadata(file, updated, true);
      return updated;
    });

Future<Meta?> readMeta(
  File file, {
  Future<String> Function(File)? reader,
}) async {
  try {
    final content = reader == null
        ? utf8.decode(await metadata(file).readAsBytes())
        : await reader(metadata(file));
    final data = jsonDecode(content);
    return data is Meta ? data : null;
  } on FormatException {
    return null;
  }
}

Meta measurement(Meta? previous, Meta analysis, {required bool history}) {
  if (!history) return analysis;
  if (previous == null)
    return {...analysis, 'device': 'unknown', 'source': 'old'};
  return {...previous, 'replay': analysis};
}

Future<Meta> saveLabels(File file, Meta current, Map<String, String> values) =>
    updateMetadata(file, current, {
      for (final v in values.entries) v.key: num.tryParse(v.value),
    });

// Unlinking the movie commits deletion. Recover the staged labels on failure
// or after process death. No await between staging and commit.
Future<void> deleteClip(File file, {void Function(File)? removeMovie}) async {
  final side = metadata(file);
  final staged = File('${side.path}.deleting');
  recoverDeletion(file);
  if (FileSystemEntity.typeSync(side.path, followLinks: false) !=
      FileSystemEntityType.notFound) {
    if (!side.existsSync())
      throw FileSystemException('Invalid sidecar', side.path);
    side.renameSync(staged.path);
  }
  try {
    if (removeMovie == null) {
      file.deleteSync();
    } else {
      removeMovie(file);
    }
  } finally {
    recoverDeletion(file);
  }
}

void recoverDeletion(File file) {
  final side = metadata(file);
  final staged = File('${side.path}.deleting');
  if (!staged.existsSync()) return;
  if (file.existsSync()) {
    if (side.existsSync())
      throw FileSystemException('Conflicting annotation', side.path);
    staged.renameSync(side.path);
  } else {
    try {
      staged.deleteSync();
    } on FileSystemException {
      /* Retry on next library open. */
    }
  }
}

Future<Meta?> loadMeasurement(
  File file,
  VoidCallback onInvalid, {
  Future<String> Function(File)? reader,
}) async {
  final side = metadata(file);
  if (File('${side.path}.deleting').existsSync())
    throw FileSystemException('Conflicting annotations', side.path);
  final Meta? data;
  try {
    data = await readMeta(file, reader: reader);
  } on PathNotFoundException {
    if (await side.exists()) rethrow;
    return null;
  }
  if (data != null && validMeasurement(file, data)) return data;
  await metadata(file).rename(
    '${metadata(file).path}.invalid-${DateTime.now().microsecondsSinceEpoch}',
  );
  onInvalid();
  return null;
}

bool validMeasurement(File file, Meta data) =>
    data['id'] is int &&
    data['id'] >= 0 &&
    data['id'] <= 8640000000000000 &&
    file.uri.pathSegments.last == '${data['id']}.mp4' &&
    data['club'] is String &&
    data['hits'] is int &&
    data['hits'] >= 0 &&
    data['device'] is String &&
    data['device'].trim().isNotEmpty &&
    data['ms'] is num &&
    data['ms'] >= 0 &&
    (data['actual'] == null ||
        data['actual'] is int &&
            data['actual'] >= 0 &&
            data['actual'] <= 100) &&
    {'carryYd': 600, 'speedMs': 120, 'launchDeg': 90}.entries.every((e) {
      final n = data[e.key];
      return n == null || n is num && n.isFinite && n >= 0 && n <= e.value;
    }) &&
    data['dxPct'] is List &&
    (data['dxPct'] as List).every((x) => x == null || x is num && x.isFinite) &&
    data['launchUs'] is List &&
    (data['launchUs'] as List).every((x) => x is int && x >= 0) &&
    [
      'ms',
      'fps',
      'glare',
    ].every((key) => data[key] is num && data[key].isFinite);
