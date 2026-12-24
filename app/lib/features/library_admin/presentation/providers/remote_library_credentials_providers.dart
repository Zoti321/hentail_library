import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/shared/presentation/providers/required_provider.dart';
import 'package:eromi/features/library_admin/domain/remote_library_credentials_port.dart';

final Provider<RemoteLibraryCredentialsPort>
remoteLibraryCredentialsPortProvider = requiredProvider(
  'remoteLibraryCredentialsPortProvider',
);
