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
/// Ajustes sobre a origem (contar no README do repositório público):
///  - distribuidora que já estava no app e ficou sem tarifa vigente continua,
///    com a última tarifa publicada; o app avisa que a validade passou;
///  - bandeira posta à mão fica até os dados abertos trazerem o mês;
///  - tarifa que a ANEEL corrigiu e a origem ainda traz antiga leva a marca
///    `recalculada` (ver [_recalculadas]); o app avisa;
///  - tarifa que a ANEEL corrigiu e cujo valor novo está na tabela oficial da
///    distribuidora usa esse valor (ver [_corrigidas]);
///  - nome trocado quando a origem não informa a sigla (ver [_nomes]).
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

/// CNPJ -> nome, onde a origem traz "Não Informado" (cadastro da ANEEL).
const _nomes = {'89435598000155': 'CRERAL'};

/// Linha da origem: início, TE e TUSD em R\$/kWh.
typedef _Linha = (String, double, double);

/// CNPJ -> linha antiga que a ANEEL já corrigiu, sem valor novo conferido.
/// A marca some sozinha quando a origem trouxer outra linha. Atos no parecer do
/// Advogado de 25/12/2026.
const _recalculadas = <String, _Linha>{
  '57384943000182': ('2026-07-30', 0.36083, 0.75429), // CERIS
  '02341470000144': ('2026-01-25', 0.34469, 0.44478), // Âmbar Roraima
};

/// CNPJ -> tarifa nova, lida na tabela da própria distribuidora. Só vale
/// enquanto a origem trouxer a linha [antiga]; outra linha na origem ganha.
const _corrigidas = <String,
    ({_Linha antiga, _Linha nova, String fim, String ato, String fonte})>{
  // Neoenergia PE, tabela do grupo B conferida em 25/12/2026.
  '10835932000108': (
    antiga: ('2026-04-29', 0.26365, 0.53521),
    nova: ('2026-11-11', 0.30765, 0.53613),
    fim: '2027-04-28',
    ato: 'Despacho 4.226, de 05/11/2026',
    fonte: 'https://www.neoenergia.com/documents/d/pernambuco/02-neoenergia-pernambuco_tarifas-de-energia-eletrica_nov2026_dsp_n-4-226_grupo-b-pdf?download=true',
  ),
};

bool _ehLinha(_Linha? x, Map<String, dynamic> l, double te, double tusd) =>
    x != null &&
    l['DatInicioVigencia'] == x.$1 &&
    (te - x.$2).abs() < 1e-7 &&
    (tusd - x.$3).abs() < 1e-7;

String _hoje() => DateTime.now().toIso8601String().substring(0, 10);

Future<List<Map<String, dynamic>>> _baixarTarifas() =>
    _buscar(_recursoTarifas, filtros: {
      'DscBaseTarifaria': 'Tarifa de Aplicação',
      'DscSubGrupo': 'B1',
      'DscModalidadeTarifaria': 'Convencional',
      'DscClasse': 'Residencial',
    });

/// Uma linha por distribuidora: a de vigência mais recente; empate resolve
/// preferindo DscDetalhe "Não se aplica" (linha geral).
Iterable<Map<String, dynamic>> _umaPorDistribuidora(
    Iterable<Map<String, dynamic>> vigentes) {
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
  return porSigla.values;
}

/// [linhas] da ANEEL -> base do app. [anterior] é a base que o app já tem.
Map<String, dynamic> montarTarifas(List<Map<String, dynamic>> linhas,
    {required String hoje, Map<String, dynamic>? anterior}) {
  // Tarifa comum já iniciada: só a subclasse "Residencial" (fora ficam baixa
  // renda, tarifa social e desconto social) e sem posto horário.
  final comuns = linhas.where((l) {
    final posto = l['NomPostoTarifario'] as String? ?? '';
    return (l['DatInicioVigencia'] as String? ?? '').compareTo(hoje) <= 0 &&
        l['DscSubClasse'] == 'Residencial' &&
        (posto == 'Não se aplica' || posto.isEmpty);
  }).toList();
  final vigentes = _umaPorDistribuidora(comuns.where(
      (l) => (l['DatFimVigencia'] as String? ?? '').compareTo(hoje) >= 0));
  // As que já estavam no app e ficaram sem tarifa vigente: a última publicada.
  final cobertas = {for (final l in vigentes) l['NumCNPJDistribuidora']};
  final faltam = {
    for (final d in anterior?['distribuidoras'] as List? ?? const [])
      if (!cobertas.contains(d['cnpj'])) d['cnpj'],
  };
  final vencidas = _umaPorDistribuidora(
      comuns.where((l) => faltam.contains(l['NumCNPJDistribuidora'])));
  final sumiram =
      faltam.difference({for (final l in vencidas) l['NumCNPJDistribuidora']});
  if (sumiram.isNotEmpty) {
    throw StateError('Sem nenhuma tarifa na origem, CNPJ: $sumiram');
  }
  final daTabela = <String>[];
  final distribuidoras = [...vigentes, ...vencidas].map((l) {
    final cnpj = l['NumCNPJDistribuidora'];
    final sigla = _nomes[cnpj] ?? (l['SigAgente'] as String).trim();
    var te = _reaisPorKwh(l['VlrTE'] as String? ?? '');
    var tusd = _reaisPorKwh(l['VlrTUSD'] as String? ?? '');
    var inicio = l['DatInicioVigencia'], fim = l['DatFimVigencia'];
    var ato = l['DscREH'];
    String? fonte;
    final recalculada = _ehLinha(_recalculadas[cnpj], l, te, tusd);
    final correcao = _corrigidas[cnpj];
    if (correcao != null && _ehLinha(correcao.antiga, l, te, tusd)) {
      (inicio, te, tusd) = correcao.nova;
      fim = correcao.fim;
      ato = correcao.ato;
      fonte = correcao.fonte;
      daTabela.add('$sigla ($ato)');
    }
    return {
      'sigla': sigla,
      'cnpj': cnpj,
      'teKwh': te,
      'tusdKwh': tusd,
      'tarifaKwh': double.parse((te + tusd).toStringAsFixed(5)),
      'inicioVigencia': inicio,
      'fimVigencia': fim,
      'resolucao': ato,
      'fonte': ?fonte,
      if (recalculada) 'recalculada': true,
    };
  }).toList()
    ..sort((a, b) => (a['sigla'] as String).compareTo(b['sigla'] as String));
  return {
    'fonte': _fonteTarifas,
    'licenca': 'ODbL 1.0 (base derivada de dados da ANEEL)',
    'geradoEm': hoje,
    'criterio': 'Tarifa de Aplicação, subgrupo B1, modalidade Convencional, '
        'classe Residencial, sem tarifa social, '
        'vigente em ${hoje.split('-').reversed.join('/')}'
        '${vencidas.isEmpty ? '' : ', salvo as linhas em que fimVigencia é '
            'anterior a essa data'}'
        '${distribuidoras.any((d) => d['recalculada'] == true) ? '. Linhas '
            'com recalculada = true: a ANEEL corrigiu a tarifa e os dados '
            'abertos ainda traziam a anterior' : ''}'
        '${daTabela.isEmpty ? '' : '. Valor da tabela da própria '
            'distribuidora, porque os dados abertos ainda traziam o '
            'anterior: ${daTabela.join('; ')}'}. '
        'Valores em R\$/kWh, SEM impostos (ICMS, PIS/Cofins) e taxas.',
    'distribuidoras': distribuidoras,
  };
}

Map<String, dynamic> montarBandeiras(
    List<Map<String, dynamic>> acionamentos,
    List<Map<String, dynamic>> adicionais,
    {required String hoje, Map<String, dynamic>? anterior}) {
  acionamentos.sort((a, b) =>
      (a['DatCompetencia'] as String).compareTo(b['DatCompetencia'] as String));
  final ultimos = acionamentos.length <= 24
      ? acionamentos
      : acionamentos.sublist(acionamentos.length - 24);
  final ultimoMes =
      (ultimos.last['DatCompetencia'] as String).substring(0, 7);
  // Adicionais em vigor: a resolução de vigência mais recente já iniciada.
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
        },
      // Mês posto à mão a partir da notícia da ANEEL, ainda fora da origem.
      for (final a in anterior?['acionamentos'] as List? ?? const [])
        if ((a['mes'] as String).compareTo(ultimoMes) > 0) a,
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
  Map<String, dynamic>? anterior(String nome) {
    final f = File('$raiz\\app\\assets\\dados_aneel\\$nome');
    if (!f.existsSync()) return null;
    return jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
  }

  final hoje = _hoje();
  final tarifas = montarTarifas(await _baixarTarifas(),
      hoje: hoje, anterior: anterior('tarifas.json'));
  final bandeiras = montarBandeiras(
      await _buscar(_recursoAcionamento), await _buscar(_recursoAdicional),
      hoje: hoje, anterior: anterior('bandeiras.json'));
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
  for (final d in tarifas['distribuidoras'] as List) {
    if ((d['fimVigencia'] as String).compareTo(hoje) < 0) {
      stdout.writeln('Fora da validade, mantida: ${d['sigla']} '
          '(até ${d['fimVigencia']})');
    }
  }
  stdout.writeln('OK: $n distribuidoras; bandeira do mês: '
      '${(bandeiras['acionamentos'] as List).last}');
}
