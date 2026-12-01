# Teste da consulta por marcador (artigo conjunto; ver notas/artigo-marcadores.md).
#
# Pergunta: a consulta proposta para a passada completa (nomes AND filtro de
# marcador -> esummary -> classificação local pelo título) perde registros?
#
# Gabarito: para uma amostra de ~50 espécies "com DNA", baixa TODOS os registros
# do nuccore (mesmo termo de nomes + sinônimos do painel) e a tabela de
# anotações (feature table) de cada um. Um registro "tem" o marcador se o gene
# ou o produto anotado for 12S, 16S, COI ou cytb (ou se o título disser).
#
# Validação externa (mamíferos): Luypaert et al. 2026, que usam MIDORI2
# (GenBank 264, 14/12/2024) + PCR in silico com 10 primers. As sequências por
# primer vêm do site deles (docs/data/sequences/*.json do repositório
# ThomasLuypaert/brazil-mammal-edna-priorities, CC BY 4.0). Para regerar a
# tabela derivada, clonar o repositório e apontar LUYPAERT_DIR para ele.
#
# Uso: Rscript scripts/teste_consulta_marcadores.R
# Saídas em validacao/marcadores/ (o cache das respostas fica em cache/, fora do git).

source("R/utils.R")
set.seed(20261130)

DIR <- "validacao/marcadores"
CACHE <- file.path(DIR, "cache")
dir.create(CACHE, recursive = TRUE, showWarnings = FALSE)
TETO_GABARITO <- 3000 # espécies com mais registros ficam fora do gabarito
TETO_IDS <- 500       # teto proposto para a passada completa
DATA_LUYPAERT <- as.Date("2024-12-14") # GenBank 264, base do MIDORI2 usado por eles

# NCBI ---------------------------------------------------------------------------

EUTILS <- "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/"
.ultimo <- new.env(); .ultimo$t <- 0

ncbi_post <- function(rota, ...) {
  espera <- 1 / 8 - (as.numeric(Sys.time()) - .ultimo$t)
  if (espera > 0) Sys.sleep(espera)
  corpo <- list(..., tool = projeto_slug(), api_key = Sys.getenv("NCBI_API_KEY"))
  if (nzchar(Sys.getenv("NCBI_EMAIL"))) corpo$email <- Sys.getenv("NCBI_EMAIL")
  resp <- req_base(paste0(EUTILS, rota)) |> req_body_form(!!!corpo) |> req_perform()
  .ultimo$t <- as.numeric(Sys.time())
  resp
}

# Todos os UIDs de um termo (paginado)
ncbi_ids <- function(termo) {
  ids <- character(); inicio <- 0; total <- Inf
  while (inicio < total) {
    j <- ncbi_post("esearch.fcgi", db = "nuccore", term = termo, retmode = "json",
                   retmax = 5000, retstart = inicio) |> resp_body_json()
    total <- as.integer(j$esearchresult$count)
    ids <- c(ids, unlist(j$esearchresult$idlist))
    inicio <- inicio + 5000
  }
  unique(ids)
}

lotes <- function(x, n = 200) split(x, ceiling(seq_along(x) / n))

campo_sub <- function(tipo, valor, alvo) {
  t <- strsplit(tipo, "|", fixed = TRUE)[[1]]
  v <- strsplit(valor, "|", fixed = TRUE)[[1]]
  k <- match(alvo, t)
  k <- k[!is.na(k)]
  if (length(k) && k[1] <= length(v)) v[k[1]] else NA_character_
}

ncbi_resumo <- function(ids) {
  map_dfr(lotes(ids), function(l) {
    j <- ncbi_post("esummary.fcgi", db = "nuccore", id = paste(l, collapse = ","),
                   retmode = "json") |> resp_body_json()
    r <- j$result
    map_dfr(r$uids, function(u) {
      x <- r[[u]]
      tibble(uid = u, acesso = x$caption %||% NA, titulo = x$title %||% NA,
             slen = as.integer(x$slen %||% NA), criado = x$createdate %||% NA,
             genoma = x$genome %||% NA, biomol = x$biomol %||% NA,
             organismo = x$organism %||% NA,
             pais_resumo = campo_sub(x$subtype %||% "", x$subname %||% "",
                                     c("country", "geo_loc_name")))
    })
  })
}

# Feature table: uma linha por qualificador
ncbi_anotacoes <- function(ids) {
  map_dfr(lotes(ids), function(l) {
    txt <- ncbi_post("efetch.fcgi", db = "nuccore", id = paste(l, collapse = ","),
                     rettype = "ft", retmode = "text") |> resp_body_string()
    linhas <- strsplit(txt, "\n", fixed = TRUE)[[1]]
    acesso <- ifelse(startsWith(linhas, ">Feature"),
                     sub("\\.\\d+$", "", map_chr(strsplit(linhas, "|", fixed = TRUE), \(p) p[2] %||% NA)),
                     NA)
    chave <- str_match(linhas, "^[<>]?\\d+\\t[<>]?\\d+\\t(\\S+)")[, 2]
    chave[startsWith(linhas, ">Feature")] <- ""
    tibble(linha = linhas, acesso = acesso, chave = chave) |>
      fill(acesso, chave) |>
      mutate(q = str_match(linha, "^\\t\\t\\t([^\\t]+)\\t?(.*)$")) |>
      transmute(acesso, chave, qual = q[, 2], valor = q[, 3]) |>
      filter(!is.na(qual))
  })
}

com_cache <- function(nome, f) {
  arq <- file.path(CACHE, paste0(nome, ".rds"))
  if (file.exists(arq)) return(readRDS(arq))
  x <- f(); saveRDS(x, arq); x
}

# Marcadores ---------------------------------------------------------------------

# Filtro proposto para a passada completa (vai no esearch)
FILTRO <- paste(c(
  '"12S"[Title]', "rrnS[Gene]", '"12S rRNA"[Gene]', "rrn12[Gene]",
  '"16S"[Title]', "rrnL[Gene]", '"16S rRNA"[Gene]', "rrn16[Gene]",
  # 1ª rodada: ~40% dos 12S/16S de anfíbios e répteis vêm só com estes títulos
  '"small subunit ribosomal RNA"[Title]', '"large subunit ribosomal RNA"[Title]',
  "COI[Gene]", "COX1[Gene]", "CO1[Gene]", "COXI[Gene]",
  '"cytochrome oxidase subunit 1"[Title]', '"cytochrome oxidase subunit I"[Title]',
  '"cytochrome c oxidase subunit 1"[Title]', '"cytochrome c oxidase subunit I"[Title]',
  "CYTB[Gene]", "cob[Gene]", '"cytochrome b"[Title]',
  "(mitochondrion[Filter] AND genome[Title])"
), collapse = " OR ")

RE <- list(
  `12S` = "\\b12S\\b|\\brrnS\\b|\\brrn12\\b|\\bs-rRNA\\b|\\bRNR1\\b",
  `16S` = "\\b16S\\b|\\brrnL\\b|\\brrn16\\b|\\bl-rRNA\\b|\\bRNR2\\b",
  COI = "cytochrome c? ?oxidase (subunit )?(1|I)\\b|\\bCOX ?1\\b|\\bCOI\\b|\\bCO1\\b|\\bCOXI\\b",
  cytb = "cytochrome b\\b(?![- ]?\\d|-c1)|\\bcytb\\b|\\bcyt b\\b|\\bcob\\b|\\bCYB\\b"
)
RE_MITOGENOMA <- "mitochondri(on|al)( DNA)?,? (complete|partial)? ?genome|mitogenome"

classifica_titulo <- function(titulo) {
  mito <- str_detect(titulo, regex(RE_MITOGENOMA, ignore_case = TRUE))
  completo <- mito & str_detect(titulo, regex("complete", ignore_case = TRUE))
  out <- map(RE, \(r) str_detect(titulo, regex(r, ignore_case = TRUE)) | completo)
  # rRNA genérico ("small/large subunit ribosomal RNA") só vale se for mitocondrial
  mt <- str_detect(titulo, regex("mitochondri", ignore_case = TRUE))
  out$`12S` <- out$`12S` | (mt & str_detect(titulo, regex("small subunit ribosomal RNA", ignore_case = TRUE)))
  out$`16S` <- out$`16S` | (mt & str_detect(titulo, regex("large subunit ribosomal RNA", ignore_case = TRUE)))
  as_tibble(out) |> mutate(mitogenoma = mito, mito_parcial = mito & !completo)
}

# Gabarito: anotação (gene, produto, nota) de cada registro
classifica_anotacao <- function(anot, resumo) {
  mt <- resumo |> transmute(acesso, mt = genoma %in% "mitochondrion")
  anot |>
    filter(chave != "source", qual %in% c("gene", "product", "note", "standard_name", "gene_synonym")) |>
    left_join(mt, by = "acesso") |>
    mutate(
      `12S` = str_detect(valor, regex(RE$`12S`, ignore_case = TRUE)) |
        (mt & str_detect(valor, regex("small subunit ribosomal RNA|^rns$", ignore_case = TRUE))),
      `16S` = str_detect(valor, regex(RE$`16S`, ignore_case = TRUE)) |
        (mt & str_detect(valor, regex("large subunit ribosomal RNA|^rnl$", ignore_case = TRUE))),
      COI = str_detect(valor, regex(RE$COI, ignore_case = TRUE)) |
        (qual == "gene" & str_detect(valor, regex("^(MT-CO1|cox1|coxI)$", ignore_case = TRUE))),
      cytb = str_detect(valor, regex(RE$cytb, ignore_case = TRUE)) |
        (qual == "gene" & str_detect(valor, regex("^(MT-CYB|cytb|cob|CYB)$", ignore_case = TRUE)))
    ) |>
    group_by(acesso) |>
    summarise(across(c(`12S`, `16S`, COI, cytb), any), .groups = "drop")
}

# Amostra ------------------------------------------------------------------------

cob <- ler_csv("data/cobertura.csv")
termos <- ler_csv("data/genbank.csv") |> select(especie, termo)

amostra_arq <- file.path(DIR, "amostra.csv")
if (file.exists(amostra_arq)) {
  amostra <- ler_csv(amostra_arq)
} else {
  amostra <- cob |>
    filter(situacao == "com DNA", n_genbank > 0, n_genbank <= TETO_GABARITO) |>
    mutate(faixa = cut(n_genbank, c(0, 20, 200, TETO_GABARITO),
                       labels = c("1-20", "21-200", "201-3000"))) |>
    group_by(grupo, faixa) |>
    group_modify(\(d, k) slice_sample(d, n = if (k$faixa == "21-200") 5 else 4)) |>
    ungroup() |>
    left_join(termos, by = "especie") |>
    select(grupo, ordem, especie, categoria_ameaca, n_genbank, faixa, termo)
  gravar_csv(amostra, amostra_arq)
}
msg("Amostra: ", nrow(amostra), " espécies, ", sum(amostra$n_genbank), " registros no painel")

# Coleta -------------------------------------------------------------------------

registros <- map_dfr(seq_len(nrow(amostra)), function(i) {
  sp <- amostra$especie[i]; termo <- amostra$termo[i]
  slug <- str_replace_all(sp, " ", "_")
  msg(i, "/", nrow(amostra), " ", sp)
  ids_todos <- com_cache(paste0(slug, "_ids"), \() ncbi_ids(termo))
  ids_filtro <- com_cache(paste0(slug, "_ids_filtro"), \() ncbi_ids(paste0(termo, " AND (", FILTRO, ")")))
  resumo <- com_cache(paste0(slug, "_resumo"), \() ncbi_resumo(ids_todos))
  pequenos <- resumo$uid[resumo$slen <= 100000]
  anot <- com_cache(paste0(slug, "_ft"), \() if (length(pequenos)) ncbi_anotacoes(pequenos) else tibble())
  gab <- if (nrow(anot)) classifica_anotacao(anot, resumo) else tibble(acesso = character())
  resumo |>
    mutate(especie = sp, na_consulta = uid %in% ids_filtro, anotado = uid %in% pequenos) |>
    bind_cols(rename_with(classifica_titulo(resumo$titulo), \(x) paste0("tit_", x))) |>
    left_join(rename_with(gab, \(x) paste0("gab_", x), -acesso), by = "acesso")
})

# País: o esummary traz o país (SubType/SubName). A feature table não traz o
# bloco "source", então a conferência é num sorteio de 300 registros completos.
pais_gb <- com_cache("pais_gb300", function() {
  u <- sample(registros$uid[registros$slen <= 100000], 300)
  map_dfr(lotes(u, 100), function(l) {
    txt <- ncbi_post("efetch.fcgi", db = "nuccore", id = paste(l, collapse = ","),
                     rettype = "gb", retmode = "text") |> resp_body_string()
    recs <- strsplit(txt, "\n//\n", fixed = TRUE)[[1]]
    recs <- recs[str_detect(recs, "ACCESSION")]
    tibble(acesso = str_match(recs, "\nACCESSION\\s+(\\S+)")[, 2],
           pais_ft = str_match(recs, '/(?:country|geo_loc_name)="([^"]*)"')[, 2])
  })
})
registros <- left_join(registros, pais_gb, by = "acesso") |>
  mutate(pais_conferido = acesso %in% pais_gb$acesso)

# Gabarito final = anotação OU título (registro sem anotação de gene, ex. só
# "source", ainda conta se o título nomeia o marcador).
MARC <- c("12S", "16S", "COI", "cytb")
for (m in MARC) {
  g <- registros[[paste0("gab_", m)]]
  registros[[paste0("ver_", m)]] <- (!is.na(g) & g) | registros[[paste0("tit_", m)]]
  # o método proposto: estar na consulta E o título classificar; no mitogenoma
  # parcial o título não diz os genes, então vale a anotação (efetch ft só deles)
  registros[[paste0("met_", m)]] <- registros$na_consulta &
    (registros[[paste0("tit_", m)]] | (registros$tit_mito_parcial & (!is.na(g) & g)))
}
registros <- registros |>
  mutate(brasil_resumo = str_detect(coalesce(pais_resumo, ""), "^Brazil"),
         brasil_ft = str_detect(coalesce(pais_ft, ""), "^Brazil"))
gravar_csv(registros, file.path(DIR, "registros.csv"))

# Resultados ---------------------------------------------------------------------

longo <- registros |>
  select(especie, uid, acesso, titulo, na_consulta, starts_with("ver_"), starts_with("met_")) |>
  pivot_longer(c(starts_with("ver_"), starts_with("met_")),
               names_to = c(".value", "marcador"), names_sep = "_")

por_registro <- longo |>
  group_by(marcador) |>
  summarise(verdadeiros = sum(ver), achados = sum(ver & met),
            perdidos_consulta = sum(ver & !na_consulta),
            perdidos_titulo = sum(ver & na_consulta & !met),
            falsos = sum(met & !ver),
            sensibilidade = achados / verdadeiros, .groups = "drop")

por_especie <- longo |>
  group_by(especie, marcador) |>
  summarise(n_ver = sum(ver), n_met = sum(met), .groups = "drop") |>
  left_join(select(amostra, especie, grupo, faixa), by = "especie")

presenca <- por_especie |>
  group_by(marcador) |>
  summarise(com_ver = sum(n_ver > 0), com_met = sum(n_met > 0),
            perdidas = sum(n_ver > 0 & n_met == 0), falsas = sum(n_met > 0 & n_ver == 0),
            .groups = "drop")

perdidos <- longo |> filter(ver & !met) |>
  left_join(select(registros, uid, slen, genoma, organismo), by = "uid") |>
  distinct(especie, acesso, marcador, na_consulta, slen, genoma, organismo, titulo)
gravar_csv(perdidos, file.path(DIR, "perdidos.csv"))
falsos <- longo |> filter(met & !ver) |> distinct(especie, acesso, marcador, titulo)
gravar_csv(falsos, file.path(DIR, "falsos.csv"))

so_consulta <- registros |>
  filter(na_consulta, !if_any(all_of(paste0("ver_", MARC)))) |>
  select(especie, acesso, slen, titulo)
gravar_csv(so_consulta, file.path(DIR, "consulta_sem_marcador.csv"))

pais <- registros |>
  filter(pais_conferido) |>
  summarise(conferidos = n(),
            com_pais_resumo = sum(!is.na(pais_resumo)),
            com_pais_completo = sum(!is.na(pais_ft)),
            brasil_resumo = sum(brasil_resumo), brasil_completo = sum(brasil_ft),
            discordam = sum(brasil_resumo != brasil_ft))
pais_marc <- longo |> filter(met) |>
  left_join(select(registros, uid, brasil_resumo, pais_resumo), by = "uid") |>
  group_by(marcador) |>
  summarise(registros = n(), com_pais = sum(!is.na(pais_resumo)), brasil = sum(brasil_resumo))

teto <- registros |> group_by(especie) |>
  summarise(n_total = n(), n_consulta = sum(na_consulta)) |>
  mutate(passa_teto = n_consulta > TETO_IDS)

# Luypaert et al. 2026 (mamíferos) ---------------------------------------------

luy_arq <- file.path(DIR, "luypaert_acessos.csv")
if (!file.exists(luy_arq) && nzchar(Sys.getenv("LUYPAERT_DIR"))) {
  base <- file.path(Sys.getenv("LUYPAERT_DIR"), "docs", "data")
  sp <- jsonlite::fromJSON(file.path(base, "species.json"))$species |>
    as_tibble() |> select(id, binomial = b)
  luy <- map_dfr(list.files(file.path(base, "sequences"), "\\.json$", full.names = TRUE), function(f) {
    j <- jsonlite::fromJSON(f, simplifyVector = FALSE)
    tibble(primer = j$primer, acesso = map_chr(j$rows, 1), id = map_int(j$rows, 2),
           ambigua = map_int(j$rows, 4))
  }) |>
    left_join(sp, by = "id") |>
    mutate(locus = sub("_.*", "", primer), locus = recode(locus, Cytb = "cytb")) |>
    select(binomial, locus, primer, acesso, ambigua)
  gravar_csv(luy, luy_arq)
}
luy_comp <- NULL
if (file.exists(luy_arq)) {
  luy <- ler_csv(luy_arq)
  mam <- amostra |> filter(grupo == "mamiferos") |> pull(especie)
  # nossa contagem até a data do GenBank 264, para comparar o mesmo momento
  nosso <- longo |>
    filter(especie %in% mam) |>
    left_join(select(registros, uid, criado), by = "uid") |>
    filter(as.Date(criado, "%Y/%m/%d") <= DATA_LUYPAERT) |>
    group_by(especie, marcador) |>
    summarise(n_ver = sum(ver), n_met = sum(met),
              acessos_met = list(acesso[met]), .groups = "drop")
  luy_comp <- luy |>
    filter(binomial %in% mam) |>
    group_by(especie = binomial, marcador = locus) |>
    summarise(n_luy = n_distinct(acesso), acessos_luy = list(unique(acesso)), .groups = "drop") |>
    right_join(nosso, by = c("especie", "marcador")) |>
    mutate(n_luy = coalesce(n_luy, 0L),
           luy_fora_do_nosso = map2_int(acessos_luy, acessos_met, \(a, b) length(setdiff(a, b)))) |>
    select(especie, marcador, n_luy, n_met, n_ver, luy_fora_do_nosso)
  gravar_csv(luy_comp, file.path(DIR, "comparacao_luypaert.csv"))
  msg("Mamíferos da amostra fora da lista de Luypaert: ",
      paste(setdiff(mam, luy$binomial), collapse = ", "))
}

# Relatório ----------------------------------------------------------------------

cat("\n== Registro a registro (gabarito = anotação ou título) ==\n"); print(por_registro)
cat("\n== Espécie tem o marcador? ==\n"); print(presenca)
cat("\n== Perdidos por motivo e grupo ==\n")
print(perdidos |> left_join(select(amostra, especie, grupo), by = "especie") |>
        count(marcador, grupo, na_consulta))
cat("\n== Registros na consulta sem nenhum dos 4 marcadores: ", nrow(so_consulta), "\n")
cat("\n== País ==\n"); print(pais); print(pais_marc)
cat("\n== Teto de ", TETO_IDS, " IDs ==\n"); print(filter(teto, passa_teto))
if (!is.null(luy_comp)) {
  cat("\n== Luypaert (presença por locus, mamíferos, até 14/12/2024) ==\n")
  print(luy_comp |> group_by(marcador) |>
          summarise(ambos = sum(n_luy > 0 & n_met > 0), so_luy = sum(n_luy > 0 & n_met == 0),
                    so_nosso = sum(n_luy == 0 & n_met > 0), nenhum = sum(n_luy == 0 & n_met == 0),
                    acessos_luy_que_nao_achamos = sum(luy_fora_do_nosso)))
}
