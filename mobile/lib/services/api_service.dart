import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/constants/api_constants.dart';

class ApiService {
  static Future<Map<String, dynamic>> verificarConexao() async{
    final uri = Uri.parse(ApiConstants.baseUrl);
    final response = await http.get(uri).timeout(const Duration(seconds: 5));

    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    } else {
      throw Exception('Erro HTTP: ${response.statusCode}');
    }
  }
}