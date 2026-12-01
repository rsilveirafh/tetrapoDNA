# Coleta por marcador no GenBank (artigo conjunto; ver notas/artigo-marcadores.md).
#
# Consulta: nomes do painel (nome + sinônimos, [Organism]) AND FILTRO de marcador
# -> esummary dos IDs -> marcador pelo título (classifica_titulo). Mitogenoma
# parcial: o título não diz os genes, então vale a anotação (efetch ft).
# Validado em 2026-11-30 numa amostra de 52 espécies contra a anotação completa
# (scripts/teste_consulta_marcadores.R): 100% do 12S, 16S e COI; cytb 1997/1999.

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

