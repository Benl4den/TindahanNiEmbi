import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/services/settings_service.dart';
import 'package:tindahan_ni_embi/services/store_photo_service.dart';

class _LostDataPicker extends ImagePicker {
  _LostDataPicker(this.response);
  LostDataResponse response;
  int calls = 0;

  @override
  Future<LostDataResponse> retrieveLostData() async {
    calls++;
    return response;
  }
}

class _SavedPhotos extends LocalStorePhotoService {
  final savedSources = <String>[];
  final deletedPaths = <String>[];

  @override
  Future<String> savePickedFile(XFile photo) async {
    savedSources.add(photo.path);
    return '/app/store_images/store_recovered.jpg';
  }

  @override
  Future<void> delete(String photoPath) async {
    deletedPaths.add(photoPath);
  }
}

void main() {
  sqfliteFfiInit();

  test(
    'pending Android store photo is restored without changing profile data',
    () async {
      final app = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      addTearDown(app.close);
      final settings = SettingsService(await app.database);
      await settings.saveStoreProfile(
        const StoreProfile(
          storeName: 'Embi Store',
          ownerName: 'Maria',
          contactNumber: '09170000000',
          address: 'Purok 1',
          storePhotoPath: '/app/store_images/store_old.jpg',
        ),
      );
      await settings.setStorePhotoPickPending(true);
      final picker = _LostDataPicker(
        LostDataResponse(
          file: XFile('/temporary/camera.jpg'),
          type: RetrieveType.image,
        ),
      );
      final photos = _SavedPhotos();
      final recovery = StorePhotoRecoveryService(
        picker: picker,
        photos: photos,
      );

      expect(await recovery.recoverPending(settings), isTrue);
      final restored = await settings.storeProfile;
      expect(restored.storePhotoPath, '/app/store_images/store_recovered.jpg');
      expect(restored.storeName, 'Embi Store');
      expect(restored.ownerName, 'Maria');
      expect(restored.contactNumber, '09170000000');
      expect(restored.address, 'Purok 1');
      expect(await settings.storePhotoPickPending, isFalse);
      expect(photos.savedSources, ['/temporary/camera.jpg']);
      expect(photos.deletedPaths, ['/app/store_images/store_old.jpg']);
      expect(await recovery.recoverPending(settings), isFalse);
      expect(picker.calls, 1);
    },
  );

  test('cancelled or failed lost pick leaves the saved photo alone', () async {
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final settings = SettingsService(await app.database);
    await settings.saveStoreProfile(
      const StoreProfile(
        storeName: 'Embi Store',
        storePhotoPath: '/app/store_images/store_old.jpg',
      ),
    );
    await settings.setStorePhotoPickPending(true);
    final picker = _LostDataPicker(LostDataResponse.empty());
    final photos = _SavedPhotos();
    final recovery = StorePhotoRecoveryService(picker: picker, photos: photos);

    expect(await recovery.recoverPending(settings), isFalse);
    expect(await settings.storePhotoPickPending, isFalse);
    expect(
      (await settings.storeProfile).storePhotoPath,
      '/app/store_images/store_old.jpg',
    );
    expect(photos.savedSources, isEmpty);
    expect(photos.deletedPaths, isEmpty);
  });
}
