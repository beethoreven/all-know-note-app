import 'dart:io';

/// Deletes [file]. Nothing happens when it isn't there (any more): temporary files also go by
/// themselves, when Android clears the cache folder or another clean-up was first.
Future<void> deleteIfThere(File file) async {
  try {
    await file.delete();
  } on FileSystemException {
    // Not there.
  }
}

/// Gives [from], which is whole, the place of [to]. The folder is made (again) first: Android may have
/// emptied the cache since. Between two storages nothing can be moved; then it is copied, under a temporary
/// name until the copy is whole.
Future<void> moveFile(File from, File to) async {
  await to.parent.create(recursive: true);
  try {
    await from.rename(to.path);
  } on FileSystemException {
    final part = File('${to.path}.${from.path.hashCode}.part');
    try {
      await from.copy(part.path);
      await part.rename(to.path);
    } catch (_) {
      await deleteIfThere(part);
      rethrow;
    }
    await deleteIfThere(from);
  }
}

/// Whether [error] is a file that couldn't be written because the phone is full (or the app's share of
/// it is used up).
bool isNoRoom(Object error) => error is FileSystemException && const {28, 122}.contains(error.osError?.errorCode);
