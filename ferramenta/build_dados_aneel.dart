/// Gera os arquivos de dados da ANEEL usados pelo app.
///
/// Baixa, pela API de dados abertos da ANEEL (CKAN), as tarifas homologadas
/// das distribuidoras e as bandeiras tarifárias, filtra a tarifa residencial
/// comum (subgrupo B1, modalidade Convencional, sem tarifa social) vigente
/// hoje e escreve dois JSON pequenos:
///
///   dados-publicos/tarifas.json    e    dados-publicos/bandeiras.json
///
/// com cópia em app/assets/dados_aneel/. Esses arquivos são BASE DERIVADA de
/// dados da ANEEL sob a licença ODbL 1.0: eles ficam publicados sem
/// ofuscação em repositório público (ver dados-publicos/README.md) e não
/// podem ser misturados com dados nossos (a lista de aparelhos fica em
/// arquivo separado).
///
/// Uso: dart run tool/build_dados_aneel.dart
library;

import 'dart:convert';
import 'dart:io';

const _base = 'https://dadosabertos.aneel.gov.br/api/3/action/datastore_search';

/// Recursos (tabelas) no portal de dados abertos da ANEEL.
const _recursoTarifas = 'fcf2906c-7c32-4b9b-a637-054e7a5234f4';
const _recursoAcionamento = '0591b8f6-fe54-437b-b72b-1aa2efd46e42';
const _recursoAdicional = '5879ca80-b3bd-45b1-a135-d9b77c1d5b36';

const _fonteTarifas =
    'https://dadosabertos.aneel.gov.br/dataset/tarifas-distribuidoras-energia-eletrica';
const _fonteBandeiras =
    'https://dadosabertos.aneel.gov.br/dataset/bandeiras-tarifarias';

Future<List<Map<String, dynamic>>> _buscar(String recurso,
    {Map<String, String>? filtros, int limitePorPagina = 5000}) async {
  final client = HttpClient();
  final todos = <Map<String, dynamic>>[];
  try {
    var offset = 0;
    while (true) {
      final query = {
        'resource_id': recurso,
        'limit': '$limitePorPagina',
        'offset': '$offset',
        if (filtros != null) 'filters': jsonEncode(filtros),
      };
      final uri = Uri.parse(_base).replace(queryParameters: query);
      final req = await client.getUrl(uri);
      final res = await req.close();
      if (res.statusCode != 200) {
        throw HttpException('HTTP ${res.statusCode} em $uri');
      }
      final corpo = jsonDecode(await res.transform(utf8.decoder).join());
      final registros = (corpo['result']['records'] as List)
          .cast<Map<String, dynamic>>();
      todos.addAll(registros);
      if (registros.length < limitePorPagina) break;
      offset += limitePorPagina;
    }
  } finally {
    client.close();
  }
  return todos;
}

/// Converte "123,45" (R$/MWh) em R$/kWh. Vazio ou ",00" viram 0.
double _reaisPorKwh(String valorMwh) {
  final texto = valorMwh.trim().replaceAll('.', '').replaceAll(',', '.');
  final v = double.tryParse(texto.startsWith('.') ? '0$texto' : texto) ?? 0;
  return v / 1000;
}

String _hoje() => DateTime.now().toIso8601String().substring(0, 10);

Future<Map<String, dynamic>> montarTarifas() async {
  final linhas = await _buscar(_recursoTarifas, filtros: {
    'DscBaseTarifaria': 'Tarifa de Aplicação',
    'DscSubGrupo': 'B1',
    'DscModalidadeTarifaria': 'Convencional',
    'DscClasse': 'Residencial',
  });
  final hoje = _hoje();
  // Tarifa vigente, sem tarifa social (Baixa Renda) e sem posto horário.
  final vigentes = linhas.where((l) {
    final inicio = l['DatInicioVigencia'] as String? ?? '';
    final fim = l['DatFimVigencia'] as String? ?? '';
    final subclasse = l['DscSubClasse'] as String? ?? '';
    final posto = l['NomPostoTarifario'] as String? ?? '';
    return inicio.compareTo(hoje) <= 0 &&
        fim.compareTo(hoje) >= 0 &&
        subclasse != 'Baixa Renda' &&
        (posto == 'Não se aplica' || posto.isEmpty);
  });
  // Uma linha por distribuidora: a de vigência mais recente; empate resolve
  // preferindo DscDetalhe "Não se aplica" (linha geral).
  final porSigla = <String, Map<String, dynamic>>{};
  for (final l in vigentes) {
    final sigla = (l['SigAgente'] as String).trim();
    final atual = porSigla[sigla];
    if (atual == null) {
      porSigla[sigla] = l;
      continue;
    }
    final cmp = (l['DatInicioVigencia'] as String)
        .compareTo(atual['DatInicioVigencia'] as String);
    if (cmp > 0 ||
        (cmp == 0 &&
            l['DscDetalhe'] == 'Não se aplica' &&
            atual['DscDetalhe'] != 'Não se aplica')) {
      porSigla[sigla] = l;
    }
  }
  final distribuidoras = porSigla.values.map((l) {
    final te = _reaisPorKwh(l['VlrTE'] as String? ?? '');
    final tusd = _reaisPorKwh(l['VlrTUSD'] as String? ?? '');
    return {
      'sigla': (l['SigAgente'] as String).trim(),
      'cnpj': l['NumCNPJDistribuidora'],
      'teKwh': te,
      'tusdKwh': tusd,
      'tarifaKwh': double.parse((te + tusd).toStringAsFixed(5)),
      'inicioVigencia': l['DatInicioVigencia'],
      'fimVigencia': l['DatFimVigencia'],
      'resolucao': l['DscREH'],
    };
  }).toList()
    ..sort((a, b) => (a['sigla'] as String).compareTo(b['sigla'] as String));
  return {
    'fonte': _fonteTarifas,
    'licenca': 'ODbL 1.0 (base derivada de dados da ANEEL)',
    'geradoEm': hoje,
    'criterio': 'Tarifa de Aplicação, subgrupo B1, modalidade Convencional, '
        'classe Residencial, sem tarifa social, vigente em $hoje. '
        'Valores em R\$/kWh, SEM impostos (ICMS, PIS/Cofins) e taxas.',
    'distribuidoras': distribuidoras,
  };
}

Future<Map<String, dynamic>> montarBandeiras() async {
  final acionamentos = await _buscar(_recursoAcionamento);
  final adicionais = await _buscar(_recursoAdicional);
  acionamentos.sort((a, b) =>
      (a['DatCompetencia'] as String).compareTo(b['DatCompetencia'] as String));
  final ultimos = acionamentos.length <= 24
      ? acionamentos
      : acionamentos.sublist(acionamentos.length - 24);
  // Adicionais em vigor: a resolução de vigência mais recente já iniciada.
  final hoje = _hoje();
  final vigentes = adicionais
      .where((a) => (a['DatVigencia'] as String).compareTo(hoje) <= 0)
      .toList()
    ..sort((a, b) =>
        (a['DatVigencia'] as String).compareTo(b['DatVigencia'] as String));
  final ultimaVigencia =
      vigentes.isEmpty ? '' : vigentes.last['DatVigencia'] as String;
  final porBandeira = <String, double>{'Verde': 0};
  String resolucao = '';
  for (final a in vigentes.where((a) => a['DatVigencia'] == ultimaVigencia)) {
    porBandeira[(a['NomBandeiraAcionada'] as String).trim()] =
        _reaisPorKwh(a['VlrAdicionalBandeiraRSMWh'] as String? ?? '');
    resolucao = a['DscResolucao'] as String? ?? '';
  }
  return {
    'fonte': _fonteBandeiras,
    'licenca': 'ODbL 1.0 (base derivada de dados da ANEEL)',
    'geradoEm': hoje,
    'acionamentos': [
      for (final a in ultimos)
        {
          'mes': (a['DatCompetencia'] as String).substring(0, 7),
          'bandeira': (a['NomBandeiraAcionada'] as String).trim(),
        }
    ],
    'adicionais': {
      'vigenciaDesde': ultimaVigencia,
      'resolucao': resolucao,
      'porKwh': porBandeira,
    },
  };
}

Future<void> main() async {
  final raiz = Directory.current.path.endsWith('app')
      ? Directory.current.parent.path
      : Directory.current.path;
  final tarifas = await montarTarifas();
  final bandeiras = await montarBandeiras();
  const codificador = JsonEncoder.withIndent('  ');
  for (final destino in [
    '$raiz\\dados-publicos',
    '$raiz\\app\\assets\\dados_aneel',
  ]) {
    Directory(destino).createSync(recursive: true);
    File('$destino\\tarifas.json')
        .writeAsStringSync('${codificador.convert(tarifas)}\n');
    File('$destino\\bandeiras.json')
        .writeAsStringSync('${codificador.convert(bandeiras)}\n');
  }
  final n = (tarifas['distribuidoras'] as List).length;
  stdout.writeln('OK: $n distribuidoras; bandeira do mês: '
      '${(bandeiras['acionamentos'] as List).last}');
}
