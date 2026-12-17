# Tarifas e bandeiras — base derivada dos dados abertos da ANEEL

Base de dados **derivada** dos dados abertos da ANEEL (Agência Nacional de
Energia Elétrica), tratada para uso no aplicativo **Calculadora de Conta de
Luz**, e publicada aqui em cumprimento à licença **ODbL 1.0** (Open Data
Commons Open Database License), a mesma dos dados originais.

Este é um projeto independente e não oficial: não é produzido, aprovado nem
afiliado à ANEEL, ao Governo Federal ou a qualquer distribuidora de energia.

## Arquivos

- `tarifas.json` — tarifa residencial (subgrupo B1, modalidade Convencional,
  classe Residencial, posto "Não se aplica", excluindo subclasse Baixa Renda)
  vigente de cada distribuidora, uma linha por agente (a vigência mais
  recente). Valores `teKwh`, `tusdKwh` e `tarifaKwh` (= TE + TUSD) em
  **R$/kWh, sem impostos** (a ANEEL publica em R$/MWh; dividimos por 1000).
- `bandeiras.json` — acionamentos mensais das bandeiras tarifárias (últimos
  24 meses) e adicionais vigentes por bandeira, em R$/kWh.
- `ferramenta/build_dados_aneel.dart` — script (Dart puro) que gera os dois
  arquivos a partir da API CKAN de dados abertos da ANEEL, sem ofuscação.

## Fontes originais

- Tarifas: https://dadosabertos.aneel.gov.br/dataset/tarifas-distribuidoras-energia-eletrica
- Bandeiras: https://dadosabertos.aneel.gov.br/dataset/bandeiras-tarifarias

## Licença

Esta base derivada é disponibilizada sob a **Open Data Commons Open Database
License (ODbL) 1.0**. Veja o arquivo [LICENSE](LICENSE). Em resumo: você pode
usar, copiar e adaptar os dados, inclusive comercialmente, desde que atribua a
fonte e mantenha bases derivadas sob a mesma licença.

Atribuição sugerida: "Dados derivados dos dados abertos da ANEEL
(dadosabertos.aneel.gov.br), tratados pelo projeto Calculadora de Conta de
Luz, licença ODbL 1.0."

## Aviso

Os valores são tarifas homologadas **sem impostos** (ICMS, PIS/Cofins) e sem
taxas ou outros itens da conta. A fatura da distribuidora é o documento
oficial.
