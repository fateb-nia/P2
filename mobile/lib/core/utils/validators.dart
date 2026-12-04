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

  /// Validação matemática de ISBN-10 e ISBN-13
  static String? validarIsbn(String? valor) {
    if (valor == null || valor.trim().isEmpty) return null; // Opcional
    final limpo = valor.replaceAll(RegExp(r'[^0-9Xx]'), '').toUpperCase();

    if (limpo.length == 13) {
      if (!limpo.startsWith('978') && !limpo.startsWith('979')) {
        return 'ISBN-13 deve iniciar com 978 ou 979';
      }
      int soma = 0;
      for (int i = 0; i < 12; i++) {
        final digito = int.tryParse(limpo[i]);
        if (digito == null) return 'ISBN inválido';
        soma += digito * (i % 2 == 0 ? 1 : 3);
      }
      final resto = soma % 10;
      final verificador = resto == 0 ? 0 : 10 - resto;
      if (verificador.toString() != limpo[12]) {
        return 'Dígito verificador do ISBN-13 inválido';
      }
      return null;
    }

    if (limpo.length == 10) {
      int soma = 0;
      for (int i = 0; i < 9; i++) {
        final digito = int.tryParse(limpo[i]);
        if (digito == null) return 'ISBN-10 inválido';
        soma += digito * (10 - i);
      }
      final ultimo = limpo[9] == 'X' ? 10 : int.tryParse(limpo[9]);
      if (ultimo == null) return 'ISBN-10 inválido';
      soma += ultimo;
      if (soma % 11 != 0) {
        return 'Dígito verificador do ISBN-10 inválido';
      }
      return null;
    }

    return 'ISBN deve ter 10 ou 13 dígitos';
  }
}