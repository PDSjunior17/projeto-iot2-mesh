// Aplicativo do moderador: o mesmo aplicativo, mais a chave que assina os comandos
// (apagar posts e comentários, bloquear usuários). Instala-se ao lado do normal.
// Compilar: ADMIN=1 flutter build apk -t lib/main_admin.dart
import 'app.dart';

Future<void> main() => iniciarApp(admin: true);
