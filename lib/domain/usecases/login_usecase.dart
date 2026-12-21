import '../entities/shop_entities.dart';
import '../errors/pos_failure.dart';
import '../repositories/auth_repository.dart';

class LoginUseCase {
  const LoginUseCase(this._authRepository);

  final AuthRepository _authRepository;

  Future<UserSession> execute({
    required String email,
    required String password,
  }) async {
    if (email.trim().isEmpty || password.isEmpty) {
      throw const PosException('အီးမေးလ်နှင့် စကားဝှက် ထည့်သွင်းပါ။');
    }
    return _authRepository.login(email: email, password: password);
  }
}

class RestoreSessionUseCase {
  const RestoreSessionUseCase(this._authRepository);

  final AuthRepository _authRepository;

  Future<UserSession> execute() => _authRepository.restoreSession();
}
