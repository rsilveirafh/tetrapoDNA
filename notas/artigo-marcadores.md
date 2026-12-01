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
