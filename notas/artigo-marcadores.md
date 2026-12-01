# Artigo conjunto: cobertura por marcador e por origem

Escrito em 2026-11-30 na sessão-guia do vault. Vale para este repositório e para o
`../traqueophyDNA` (mesma tarefa, marcadores de planta). Plano do artigo e literatura nova no vault:
`~/dev/memoria-pessoal/projetos/estudos/artigo-tetrapodna-traqueophydna/escopos-2026-11-30.md`.

## O que mudou no escopo

Decidido em 2026-11-30: **um artigo só, fauna e flora**, sobre as espécies das listas oficiais de
ameaça de 2026 que os métodos de DNA não conseguem enxergar. O escopo de 2026-11-01 ("eDNA fica
fora") vale para o **painel**; o **artigo** passa a medir a cobertura em três camadas:

1. qualquer sequência (o que o painel já faz);
2. sequência nos marcadores que o eDNA usa;
3. sequência de espécime coletado no Brasil.

O painel não muda por enquanto: a coleta nova é uma análise do artigo, em `scripts/`, com saída
própria em `data/` (ex.: `data/marcadores.csv`).

## Marcadores

| | Animais (tetrapoDNA) | Plantas (traqueophyDNA) |
|---|---|---|
| Marcadores | 12S, 16S, COI, cytb | rbcL, matK, ITS2 (e ITS completo), trnL |
| Genoma inteiro que conta para todos | mitogenoma completo | plastoma completo (rbcL, matK, trnL); ITS não |

## Como coletar (proposta, testar antes)

Uma passada pelo GenBank, só para as espécies "com DNA" (tetrápodes ~4,2 mil; plantas ~18,3 mil):

1. `esearch` com os mesmos nomes de hoje (nome + sinônimos) **AND** um filtro de marcadores
   (campo `[Gene]` e variantes no `[Title]`, mais os genomas mitocondriais/plastidiais completos),
   pedindo os IDs, não só a contagem. Teto de IDs por espécie (ex.: 500) e anotar quem passou do teto.
2. `esummary` dos IDs em lotes de 200: do resumo saem o **título** (para classificar o marcador),
   o **país** (`SubType`/`SubName`, qualificador `country`/`geo_loc_name`) e a **data de criação**.
3. Classificar o marcador pelo título, localmente.

Uma passada só dá três análises: marcador (camada 2), origem no GenBank (camada 3) e data do
primeiro depósito (tempo entre a descrição e o primeiro DNA, figura do artigo).

**BOLD:** nada de API em lote (limite de 15 consultas por minuto, ver `../traqueophyDNA/notas/pendencias.md`).
Usar o **Data Package** público do BOLD, filtrado localmente: traz marcador (`marker_code`) e país
por registro.

**Antes de rodar tudo:** conferir a consulta de marcador numa amostra de ~50 espécies, baixando os
registros completos e comparando com o que a consulta achou (o filtro por título perde registro?).
Alternativa para animais: o MIDORI2 (referência por marcador que os laboratórios de eDNA usam),
cruzando nomes e sinônimos. Comparar com a passada própria numa amostra e escolher.

## Saídas esperadas

Por espécie: `n_12S`, `n_16S`, `n_COI`, `n_cytb` (plantas: `n_rbcL`, `n_matK`, `n_ITS2`, `n_trnL`),
quantas dessas são de amostra do Brasil (GenBank e BOLD), e a data do primeiro depósito.

## Referência mais próxima

Luypaert et al. 2026 (*Nat Commun*, conferir status) já fizeram isso para 731 mamíferos do Brasil,
10 primers. Ler os métodos deles antes de escolher a consulta: dá para comparar os números dos
mamíferos como validação externa.

### Métodos de Luypaert et al. (lidos em 2026-11-30, no código)

Fonte: repositório `ThomasLuypaert/brazil-mammal-edna-priorities` (GitHub; Zenodo 10.5281/zenodo.23365811,
v1.0.0 de 2026-10-14, arquivos restritos). Status do artigo continua **[conferir]**: o Zenodo diz
"Published in Nature Communications, 2026", o README diz "in review" e o site não tem DOI do artigo.

- **Lista:** SBMz 2024-1 (Abreu et al. 2024), só continentais (tiram cetáceos marinhos e pinípedes;
  botos e peixe-boi ficam): 731 espécies. Sinônimos: MDD v2.0 + GBIF + curadoria manual.
- **Base:** MIDORI2 "total", RAW, GenBank 264 (**14/12/2024**), 12S, 16S, COI e cytb. Sem BOLD.
- **Critério:** PCR in silico com CRABS v1.0.7 para 10 pares de primers (Ushio/MiMammal-U, Riaz/12S-V5,
  Taberlet/Mamm01; Kitano, Sarri, Taberlet-Guiget/Mamm02, Taylor no 16S; Kocher/COI_minimam e
  Leray/mlCOIintF no COI; Steuber no cytb), mais resgate por alinhamento global (≥95% de identidade e
  ≥95% de cobertura do amplicon). Deduplicam por espécie e removem "cf."/"aff.". A espécie "tem
  referência" para o primer com ≥1 sequência do **amplicon**, e não de qualquer trecho do gene. Também
  separam as sequências **ambíguas** (compartilhadas com outra espécie da lista).
- **Origem:** não filtram por país. Só sortearam 10% dos acessos (rentrez) para classificar a fonte
  (espécime com ou sem voucher, ambiental ou sem informação).
- **Números** (calculados dos arquivos do site): 576/731 (78,8%) com algum dos 4 loci; 12S 49,5%,
  16S 43,9%, COI 60,3%, cytb 57,9%; 22 das 88 ameaçadas no SALVE sem nenhum.
- **Dados por espécie:** `docs/data/sequences/*.json` do repositório traz acesso × espécie × primer.
  A tabela derivada está em `validacao/marcadores/luypaert_acessos.csv` (CC BY 4.0, citar).

Diferença para nós: eles medem "tem a região do primer"; a nossa camada 2 mede "tem sequência do
marcador". Nos mamíferos o nosso número deve dar **igual ou maior** que o deles.

## Teste da consulta (2026-11-30)

`scripts/teste_consulta_marcadores.R`; saídas em `validacao/marcadores/`. Amostra de 52 espécies "com
DNA" (13 por grupo, por faixa de registros: 1–20, 21–200, 201–3000; semente 20261130), 9.526
registros. Gabarito: todos os registros de cada espécie com a anotação completa (feature table).

1. **A 1ª versão do filtro perdia ~40% do 12S e do 16S** (anfíbios e répteis sobretudo): títulos
   "small/large subunit ribosomal RNA gene, partial sequence; mitochondrial", sem "12S/16S" e sem
   `[Gene]`. Os 7 acessos de Luypaert que não achamos eram desse tipo. Corrigido com
   `"small subunit ribosomal RNA"[Title]` e `"large subunit ribosomal RNA"[Title]`.
2. **"mitochondrion, partial genome"** (12 registros na amostra): o título não diz os genes. Na
   passada, baixar a anotação (efetch `rettype=ft`) só desses.
3. **Com as correções:** 12S 592/592, 16S 752/752, COI 1.155/1.155, cytb 1.997/1.999 (faltam 2
   "cytochrome b-like", provável pseudogene). Nenhum falso positivo; título e anotação concordam em
   todos os registros. Presença por espécie: 100% nos quatro.
4. **País:** o país do esummary bate 300/300 com o registro completo (sorteio). Só ~41% dos registros
   têm país, então "do Brasil" é **piso**, não estimativa.
5. **Luypaert (mamíferos da amostra, até 14/12/2024):** nenhuma espécie em que eles têm o locus e nós
   não. Achamos o locus em espécies que eles não têm (sobretudo cytb: 6), como esperado pelo
   critério do amplicon. Três espécies nossas não estão na lista deles: *Eumops dabbenei*,
   *Alouatta nigerrima* (lista diferente) e *Stenella longirostris* (marinha).
6. **Teto de 500 IDs:** na amostra só *Glossophaga soricina* passou (667). As espécies com mais de
   3 mil registros ficaram fora do gabarito.

### Custo da passada completa (contagem de 2026-11-30)

`scripts/conta_marcadores.R` → `validacao/marcadores/contagem.csv`: o filtro corrigido em todas as
4.162 espécies "com DNA".

- **122.806 registros de marcador ao todo**, ~4,2 mil lotes de esummary (200 por lote). Com a chave
  NCBI dá umas 20 min de esearch + esummary. **O teto de 500 IDs não é necessário:** só 20 espécies
  passam dele (14 mamíferos, quase todos morcegos) e o maior tem 1.546 (*Carollia perspicillata*).
  Proposta: ler todos os IDs, sem teto.
- **171 espécies "com DNA" sem nenhum registro dos 4 marcadores no GenBank** (113 aves, 36 répteis,
  13 mamíferos, 9 anfíbios). Primeiro resultado da camada 2. Falta cruzar com o BOLD (COI) antes de
  usar.

## Passada completa (2026-12-01)

Rodar nesta ordem (as duas dentro de `systemd-inhibit` se for longe da mesa: em 2026-11-30 a
máquina suspendeu no meio e o NCBI passou a dar timeout):

1. `scripts/marcadores.R` (GenBank; ~70 min com a chave NCBI; retoma pelo cache em
   `data/cache/marcadores/`, fora do git). Funções em `R/marcadores.R`, as mesmas do teste.
2. `scripts/marcadores_bold.R` (BOLD; segundos). Lê o Data Package em Parquet de fora do repositório:
   `/home/ricardo/dados/bold/BOLD_Public.27-Nov-2026.parquet` (2,3 GB, snapshot semanal, CC BY-SA 4.0;
   o download exige login no BOLD). Filtra com DuckDB.

Saídas: `data/marcadores.csv` (por espécie), `data/marcadores_registros.csv.gz` (GenBank, por
registro) e `data/marcadores_bold_registros.csv.gz` (BOLD, por sequência).

- **GenBank:** 122.806 registros (igual à contagem), 508 mitogenomas parciais resolvidos pela
  anotação. 173 espécies "com DNA" sem nenhum dos 4 marcadores.
- **BOLD:** 45.142 sequências de 12S, 16S, COI e cytb de 2.690 espécies da lista; 8.556 só no BOLD
  (as outras têm o mesmo acesso no GenBank e contam uma vez só). Todo registro do BOLD coletado no
  Brasil que também está no GenBank já traz o país lá: o BOLD não acrescenta país a nenhum.
- **Nomes no BOLD:** o nome aceito de uma espécie da lista fica só com ela, mesmo que seja sinônimo
  de outra. Sinônimos de mais de uma espécie ficam de fora (4: *Hyla jureia*, *Scinax jureia*,
  *Dasyprocta nigra*, *D. nigricans*). No GenBank a consulta é a do painel, sem essa regra.

### As três camadas (4.880 espécies da lista)

| | Espécies | 1. qualquer DNA | 2. algum dos 4 marcadores | 3. marcador de amostra do Brasil |
|---|---|---|---|---|
| Todas | 4.880 | 85,3% | 82,2% | 49,7% |
| Ameaçadas (Portaria MMA 1.704/2026, CR/EN/VU) | 513 | 75,6% | 70,4% | 39,8% |
| Não ameaçadas | 4.367 | 86,4% | 83,5% | 50,8% |

Por grupo, ameaçadas (camadas 1 / 2 / 3): anfíbios 65,5 / 65,5 / 55,2% (58 spp.); aves 77,7 / 70,4 /
27,5% (233); mamíferos 90,1 / 85,1 / 67,3% (101); répteis 64,5 / 60,3 / 33,1% (121).

Leituras e ressalvas:
- A camada 2 quase não muda a camada 1 (−3 pontos); quem cai são sobretudo as **aves** (−4,6 pontos
  no geral; −7,3 nas ameaçadas). A camada 3 é onde a lacuna aparece: metade das espécies não tem
  nenhum dos 4 marcadores de amostra coletada no Brasil; nas aves ameaçadas, 72,5% não têm.
- "Do Brasil" é **piso**: só ~41% dos registros do GenBank informam país (teste da amostra).
- A camada 3 aqui só olha os 4 marcadores. Uma espécie pode ter DNA de outro gene coletado no Brasil.
- `primeiro_marcador` é a data do primeiro depósito **de um dos 4 marcadores**, não do primeiro DNA
  de qualquer tipo. Para "tempo entre a descrição e o primeiro DNA" falta uma passada própria.
- As ameaçadas estão aqui no nível da lista do painel (inclui subespécies "(ssp.)", que contam pela
  espécie). Conferir antes de publicar.
