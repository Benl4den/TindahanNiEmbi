import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'settings_service.dart';

abstract interface class StorePhotoService {
  Future<String?> capture();
  Future<String?> chooseFromGallery();
  Future<void> delete(String photoPath);
}

class LocalStorePhotoService implements StorePhotoService {
  LocalStorePhotoService({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<String?> capture() => _pick(ImageSource.camera);

  @override
  Future<String?> chooseFromGallery() => _pick(ImageSource.gallery);

  Future<String?> _pick(ImageSource source) async {
    final photo = await _picker.pickImage(
      source: source,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 75,
      requestFullMetadata: false,
    );
    if (photo == null) return null;
    return savePickedFile(photo);
  }

  Future<String> savePickedFile(XFile photo) async {
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory(path.join(documents.path, 'store_images'));
    await directory.create(recursive: true);
    final extension = path.extension(photo.path).toLowerCase();
    final destination = path.join(
      directory.path,
      'store_${DateTime.now().microsecondsSinceEpoch}${extension.isEmpty ? '.jpg' : extension}',
    );
    await File(photo.path).copy(destination);
    return destination;
  }

  @override
  Future<void> delete(String photoPath) async {
    final documents = await getApplicationDocumentsDirectory();
    final directory = path.join(documents.path, 'store_images');
    // Never delete an arbitrary file if a setting was imported or corrupted.
    if (!path.isWithin(directory, photoPath) ||
        !path.basename(photoPath).startsWith('store_')) {
      return;
    }
    final file = File(photoPath);
    if (await file.exists()) await file.delete();
  }
}

/// Completes a store-photo pick if Android restarted the app while the picker
/// was open. The pending marker prevents consuming a lost product photo.
class StorePhotoRecoveryService {
  StorePhotoRecoveryService({
    ImagePicker? picker,
    LocalStorePhotoService? photos,
  }) : _picker = picker ?? ImagePicker(),
       _photos = photos ?? LocalStorePhotoService();

  final ImagePicker _picker;
  final LocalStorePhotoService _photos;

  Future<bool> recoverPending(SettingsService settings) async {
    if (!await settings.storePhotoPickPending) return false;
    final response = await _picker.retrieveLostData();
    final photo =
        response.file ??
        (response.files?.isNotEmpty == true ? response.files!.first : null);
    if (response.isEmpty ||
        response.exception != null ||
        response.type != RetrieveType.image ||
        photo == null) {
      await settings.setStorePhotoPickPending(false);
      return false;
    }

    final savedPath = await _photos.savePickedFile(photo);
    final current = await settings.storeProfile;
    try {
      await settings.saveStoreProfile(
        StoreProfile(
          storeName: current.storeName,
          ownerName: current.ownerName,
          contactNumber: current.contactNumber,
          address: current.address,
          storePhotoPath: savedPath,
        ),
      );
    } catch (_) {
      await _photos.delete(savedPath);
      rethrow;
    }
    await settings.setStorePhotoPickPending(false);
    if (current.storePhotoPath.isNotEmpty &&
        current.storePhotoPath != savedPath) {
      try {
        await _photos.delete(current.storePhotoPath);
      } catch (_) {
        // The recovered profile is saved even if old-photo cleanup fails.
      }
    }
    return true;
  }
}
