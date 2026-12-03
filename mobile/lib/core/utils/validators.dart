class Validators {
  /// Valida formato completo de e-mail: usuario@dominio.extensao
  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Informe o e-mail';
    }
    final emailLimpo = value.trim();
    final regex = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    if (!regex.hasMatch(emailLimpo)) {
      return 'E-mail inválido (ex: nome@dominio.com.br)';
    }
    return null;
  }

  /// Valida CPF (opcional por padrão, ou obrigatório se obrigatorio = true)
  static String? cpf(String? value, {bool obrigatorio = false}) {
    if (value == null || value.trim().isEmpty) {
      return obrigatorio ? 'Informe o CPF' : null;
    }
    final digitos = value.replaceAll(RegExp(r'\D'), '');
    if (digitos.length != 11) {
      return 'CPF deve ter 11 dígitos';
    }
    if (RegExp(r'^(\d)\1{10}$').hasMatch(digitos)) {
      return 'CPF inválido';
    }

    for (int t = 9; t < 11; t++) {
      int soma = 0;
      for (int i = 0; i < t; i++) {
        soma += int.parse(digitos[i]) * ((t + 1) - i);
      }
      int resto = (soma * 10) % 11;
      if (resto == 10) resto = 0;
      if (resto != int.parse(digitos[t])) {
        return 'CPF inválido';
      }
    }
    return null;
  }

  /// Valida CNPJ (opcional, mas se preenchido precisa ter 14 dígitos válidos)
  static String? cnpjOpcional(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final digitos = value.replaceAll(RegExp(r'\D'), '');
    if (digitos.length != 14) {
      return 'CNPJ deve ter 14 dígitos';
    }
    if (RegExp(r'^(\d)\1{13}$').hasMatch(digitos)) {
      return 'CNPJ inválido';
    }
    return null;
  }

  /// Valida RA / Matrícula
  static String? ra(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Informe o RA / Matrícula';
    }
    if (value.trim().length < 3) {
      return 'RA deve ter no mínimo 3 caracteres';
    }
    return null;
  }

  /// Valida Senha (mínimo 6 caracteres)
  static String? senha(String? value, {bool obrigatoria = true}) {
    if (value == null || value.trim().isEmpty) {
      return obrigatoria ? 'Informe a senha' : null;
    }
    if (value.trim().length < 6) {
      return 'A senha deve ter no mínimo 6 caracteres';
    }
    return null;
  }
}