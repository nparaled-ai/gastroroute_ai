import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastroroute_ai/core/storage/auth_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('sin llave no hay entrada con huella', () async {
    expect(await AuthStorage.getDeviceToken(), isNull);
  });

  test('cerrar sesión borra la sesión pero conserva la llave del móvil', () async {
    await AuthStorage.saveToken('jwt');
    await AuthStorage.saveRole('rider');
    await AuthStorage.saveDeviceToken('llave-del-movil');

    await AuthStorage.clear();

    expect(await AuthStorage.getToken(), isNull);
    expect(await AuthStorage.getRole(), isNull);
    expect(await AuthStorage.getDeviceToken(), 'llave-del-movil');
  });

  test('apagar la entrada con huella borra la llave', () async {
    await AuthStorage.saveDeviceToken('llave-del-movil');
    await AuthStorage.deleteDeviceToken();
    expect(await AuthStorage.getDeviceToken(), isNull);
  });
}
