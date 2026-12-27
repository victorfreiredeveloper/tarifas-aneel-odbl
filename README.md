# Tarifas e bandeiras — base derivada dos dados abertos da ANEEL

Base de dados **derivada** dos dados abertos da ANEEL (Agência Nacional de
Energia Elétrica), tratada para uso no aplicativo **Conta de Luz: Simulador
kWh**, e publicada aqui em cumprimento à licença **ODbL 1.0** (Open Data
Commons Open Database License), a mesma dos dados originais.

Este é um projeto independente e não oficial: não é produzido, aprovado nem
afiliado à ANEEL, ao Governo Federal ou a qualquer distribuidora de energia.

## Arquivos

- `tarifas.json` — tarifa residencial (subgrupo B1, modalidade Convencional,
  classe Residencial, posto "Não se aplica", só a subclasse "Residencial", sem
  tarifa social nem desconto social) de cada distribuidora, uma linha por agente
  (a vigência mais recente). É a tarifa vigente na data de `geradoEm`, salvo as
  linhas em que `fimVigencia` é anterior a essa data e as linhas com
  `recalculada` = `true`, em que a ANEEL corrigiu a tarifa e a origem ainda
  trazia a anterior. A linha da Neoenergia PE usa a tabela da própria
  distribuidora e traz o campo `fonte` (veja "Ajustes feitos à mão"). Valores `teKwh`, `tusdKwh` e `tarifaKwh` (= TE + TUSD) em
  **R$/kWh, sem impostos** (a ANEEL publica em R$/MWh; dividimos por 1000).
- `bandeiras.json` — acionamentos mensais das bandeiras tarifárias (últimos
  24 meses, mais o mês incluído à mão) e adicionais vigentes por bandeira, em R$/kWh.
- `ferramenta/build_dados_aneel.dart` — script (Dart puro) que gera os dois
  arquivos a partir da API CKAN de dados abertos da ANEEL, sem ofuscação. Ele
  parte também da versão anterior dos arquivos, para manter o que a origem
  deixou de trazer.

O campo `geradoEm` dos arquivos é a **data em que esta base tratada foi
montada** a partir da API da ANEEL, não a data de vigência das tarifas: a
vigência de cada tarifa está nos campos `inicioVigencia`/`fimVigencia` de cada
linha.

Observação: para a distribuidora **CEA** (Amapá) a API da ANEEL retorna o
campo de resolução homologatória vazio (`resolucao` fica `null`/`""` na base).
O valor da tarifa vem da própria API e é mantido como publicado; apenas a
referência da resolução não está disponível na origem.

## Ajustes feitos à mão

- Bandeira de janeiro de 2027 (verde): incluída a partir da notícia da ANEEL de 23/12/2026, porque o arquivo de dados abertos ainda não trazia esse mês. https://www.gov.br/aneel/pt-br/assuntos/noticias/2026/ano-novo-comeca-com-bandeira-tarifaria-verde-em-janeiro
- CNPJ 89.435.598/0001-55: a origem traz a sigla "Não Informado". Aqui aparece como "CRERAL", conforme o cadastro de agentes da ANEEL. https://dadosabertos.aneel.gov.br/dataset/agentes-do-setor-eletrico
- CEPRAG, COOPERNORTE e COOPERSUL: esta base traz a tarifa ANTIGA, com validade até 21/12/2026 (campo `fimVigencia`). A ANEEL já homologou tarifas novas, que valem desde 22/12/2026, mas os valores ainda não estavam no arquivo de dados abertos usado aqui. Atos novos, todos de 18/12/2026:
  - CEPRAG: Despacho 4.887. https://www.in.gov.br/web/dou/-/despacho-n-4.887-de-18-de-dezembro-de-2026-751165106
  - COOPERNORTE: Despacho 4.889. https://www.in.gov.br/web/dou/-/despacho-n-4.889-de-18-de-dezembro-de-2026-751721331
  - COOPERSUL: Despacho 4.893. https://www.in.gov.br/web/dou/-/despacho-n-4.893-de-18-de-dezembro-de-2026-751156903
- CERIS: a ANEEL retificou o Despacho nº 2.814 no Diário Oficial de 24/09/2026, mas o arquivo de dados abertos de 24/12/2026 ainda trazia o valor anterior. A linha segue com ele, e o app mostra um aviso. https://www.in.gov.br/web/dou/-/retificacao-733721385
- Neoenergia PE: a ANEEL recalculou a tarifa (Despacho nº 4.226, de 05/11/2026), mas o arquivo de dados abertos de 24/12/2026 ainda trazia o valor anterior (0,79886). Aqui usamos o valor da tabela publicada pela própria distribuidora, que cita esse despacho: TUSD 0,53613 + TE 0,30765 = 0,84378 R$/kWh, sem impostos, de 11/11/2026 a 28/04/2027. Só esta linha tem o campo `fonte`, com o endereço da tabela. Quando os dados abertos trouxerem outra linha, volta a valer a deles. https://www.neoenergia.com/documents/d/pernambuco/02-neoenergia-pernambuco_tarifas-de-energia-eletrica_nov2026_dsp_n-4-226_grupo-b-pdf?download=true
- Âmbar Roraima: a ANEEL homologou um recálculo (Resolução Homologatória nº 3.607, de 01/09/2026), mas o arquivo de dados abertos de 24/12/2026 ainda trazia o valor anterior (0,78947). A linha segue com ele, e o app mostra um aviso. O quadro da distribuidora de novembro de 2026 traz 0,673040 R$/kWh, sem impostos, mas não informa a data final nem separa TE e TUSD. https://www.ambarenergia-rr.com.br/uploads/2026/11/7907261f-9898-47ff-88fa-d998e299d260.pdf
- Campo `resolucao`: vem como na origem e não foi conferido linha por linha. Em algumas linhas, a origem escreve "Resolução Homologatória" e a data de publicação, mas o ato é um despacho, com data anterior. Exemplo: CRERAL, na origem "Resolução Homologatória 2.845, de 30/07/2026"; no Diário Oficial, Despacho nº 2.845, de 29/07/2026. https://www.in.gov.br/web/dou/-/despacho-n-2.845-de-29-de-julho-de-2026-722143630

Estes arquivos são os usados na versão 1.0.5 do aplicativo.

## Fontes originais

- Tarifas: https://dadosabertos.aneel.gov.br/dataset/tarifas-distribuidoras-energia-eletrica
- Bandeiras: https://dadosabertos.aneel.gov.br/dataset/bandeiras-tarifarias
- Só a tarifa da Neoenergia PE: tabela do grupo B publicada pela distribuidora, com base no Despacho ANEEL nº 4.226, de 05/11/2026. https://www.neoenergia.com/documents/d/pernambuco/02-neoenergia-pernambuco_tarifas-de-energia-eletrica_nov2026_dsp_n-4-226_grupo-b-pdf?download=true

## Licença

A ANEEL publica estes conjuntos sob a licença Open Data Commons Open Database
License (ODbL), conforme os metadados do portal de dados abertos, consultados
em 18/12/2026.

Esta base derivada é disponibilizada sob a mesma **Open Data Commons Open
Database License (ODbL) 1.0** — o texto integral está no arquivo
[LICENSE](LICENSE). Em resumo: você pode
usar, copiar e adaptar os dados, inclusive comercialmente, desde que atribua a
fonte e mantenha bases derivadas sob a mesma licença.

Da tabela da Neoenergia PE usamos só os números e as datas da tarifa homologada
pela ANEEL, não o documento. A distribuidora não licenciou esse documento sob a
ODbL e não participa deste projeto.

Atribuição sugerida: "Dados derivados dos dados abertos da ANEEL
(dadosabertos.aneel.gov.br), tratados pelo projeto Conta de Luz: Simulador
kWh, licença ODbL 1.0. Tarifa da Neoenergia PE: tabela da distribuidora
(Despacho ANEEL 4.226/2026)."

## Aviso

Os valores são tarifas homologadas **sem impostos** (ICMS, PIS/Cofins) e sem
taxas ou outros itens da conta. A fatura da distribuidora é o documento
oficial.
