part of 'main.dart';

const badMetadata =
    '標註損壞，已隔離，原片保留|Invalid labels isolated|注釈を隔離しました|잘못된 주석 분리됨';
const writeError =
    '寫入失敗，請重試|Write failed. Retry.|書込失敗、再試行してください|저장 실패. 다시 시도하세요';
File metadata(File file) => File('${file.path}.json');
Future<void> persist(File file, Meta data, {bool requireMovie = false}) async {
  final side = metadata(file);
  final tmp = File('${side.path}.tmp');
  await tmp.writeAsString(jsonEncode(data), flush: true);
  // The sheet may have been dismissed and the clip deleted during the write.
  if (requireMovie && !file.existsSync()) {
    await tmp.delete();
    throw FileSystemException('Clip no longer exists', file.path);
  }
  tmp.renameSync(side.path);
}

Future<Meta?> readMeta(File file) async {
  try {
    return jsonDecode(await metadata(file).readAsString()) as Meta;
  } catch (_) {
    return null;
  }
}

Meta measurement(Meta? previous, Meta analysis, {required bool history}) {
  if (!history) return analysis;
  if (previous == null)
    return {...analysis, 'device': 'unknown', 'source': 'old'};
  return {...previous, 'replay': analysis};
}

Future<Meta> saveLabels(
  File file,
  Meta current,
  Map<String, String> values,
) async {
  final updated = <String, dynamic>{
    ...current,
    for (final v in values.entries) v.key: num.tryParse(v.value),
  };
  await persist(file, updated, requireMovie: true);
  return updated;
}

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

Future<Meta?> loadMeasurement(File file, VoidCallback onInvalid) async {
  if (!await metadata(file).exists()) return null;
  final data = await readMeta(file);
  if (data != null &&
      data['id'] is int &&
      data['id'] >= 0 &&
      data['id'] <= 8640000000000000 &&
      file.uri.pathSegments.last == '${data['id']}.mp4' &&
      data['club'] is String &&
      data['hits'] is int &&
      data['hits'] >= 0 &&
      data['device'] is String &&
      data['dxPct'] is List &&
      (data['dxPct'] as List).every(
        (x) => x == null || x is num && x.isFinite,
      ) &&
      data['launchUs'] is List &&
      (data['launchUs'] as List).every((x) => x is int && x >= 0) &&
      [
        'ms',
        'fps',
        'glare',
      ].every((key) => data[key] is num && data[key].isFinite))
    return data;
  await metadata(file).rename(
    '${metadata(file).path}.invalid-${DateTime.now().microsecondsSinceEpoch}',
  );
  onInvalid();
  return null;
}
