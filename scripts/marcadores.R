# Passada completa por marcador no GenBank (artigo conjunto; ver notas/artigo-marcadores.md).
#
# Para cada espécie "com DNA": IDs de nomes AND filtro de marcador (sem teto),
# esummary (título, país, data de criação), marcador pelo título; nos
# mitogenomas parciais, pela anotação (efetch ft).
#
# Saídas:
#   data/marcadores.csv               uma linha por espécie
#   data/marcadores_registros.csv.gz  uma linha por registro (acesso x espécie)
#
# Retoma de onde parou: cada espécie fica em data/cache/marcadores/ (fora do git).
# Uso: Rscript scripts/marcadores.R

source("R/utils.R")
source("R/marcadores.R")

PARCIAL <- "data/cache/marcadores"
dir.create(PARCIAL, recursive = TRUE, showWarnings = FALSE)
MARC <- c("12S", "16S", "COI", "cytb")

alvo <- ler_csv("data/cobertura.csv") |>
  filter(situacao == "com DNA") |>
  select(grupo, especie) |>
  left_join(ler_csv("data/genbank.csv") |> select(especie, termo), by = "especie")
stopifnot(!anyNA(alvo$termo))
if (nzchar(Sys.getenv("N_TESTE"))) alvo <- slice_sample(alvo, n = as.integer(Sys.getenv("N_TESTE")))
arq_sp <- function(sp) file.path(PARCIAL, paste0(str_replace_all(sp, " ", "_"), ".rds"))

# 1. IDs e resumos, espécie a espécie ---------------------------------------------

falta <- alvo |> filter(!file.exists(arq_sp(especie)))
msg("Marcadores: ", nrow(alvo) - nrow(falta), " espécies já feitas, ", nrow(falta), " a fazer")
inicio <- Sys.time()
falhas <- character()
for (i in seq_len(nrow(falta))) {
  sp <- falta$especie[i]
  r <- tryCatch({
    ids <- ncbi_ids(paste0(falta$termo[i], " AND (", FILTRO, ")"))
    res <- if (length(ids)) ncbi_resumo(ids) else tibble()
    if (nrow(res)) {
      res |>
        select(uid, acesso, titulo, slen, criado, genoma, pais = pais_resumo) |>
        bind_cols(classifica_titulo(res$titulo)) |>
        mutate(especie = sp, .before = 1)
    } else tibble(especie = character())
  }, error = function(e) {
    msg("  falha em ", sp, ": ", conditionMessage(e))
    NULL
  })
  if (is.null(r)) { falhas <- c(falhas, sp); next }
  saveRDS(r, arq_sp(sp))
  if (i %% 100 == 0 || i == nrow(falta)) {
    passado <- as.numeric(difftime(Sys.time(), inicio, units = "mins"))
    fim <- Sys.time() + passado / i * (nrow(falta) - i) * 60
    msg("  ", i, "/", nrow(falta), " (", round(100 * i / nrow(falta)), "%), fim previsto ",
        format(fim, "%H:%M", tz = "America/Sao_Paulo"))
  }
}
if (length(falhas)) {
  stop(length(falhas), " espécies falharam; rode de novo para retomar: ",
       paste(head(falhas, 10), collapse = ", "))
}

# 2. Juntar e resolver os mitogenomas parciais -------------------------------------

reg <- map_dfr(alvo$especie, \(sp) readRDS(arq_sp(sp)))
msg("Registros: ", nrow(reg), " (", n_distinct(reg$acesso), " acessos)")

parciais <- unique(reg$uid[reg$mito_parcial])
if (length(parciais)) {
  arq_ft <- file.path(PARCIAL, "_mitogenomas_parciais_ft.rds")
  anot <- if (file.exists(arq_ft) && setequal(attr(readRDS(arq_ft), "uids"), parciais)) {
    readRDS(arq_ft)
  } else {
    msg("Anotação de ", length(parciais), " mitogenomas parciais")
    a <- ncbi_anotacoes(parciais); attr(a, "uids") <- parciais; saveRDS(a, arq_ft); a
  }
  gab <- classifica_anotacao(anot, distinct(reg, acesso, genoma))
  reg <- left_join(reg, rename_with(gab, \(x) paste0("ft_", x), -acesso), by = "acesso")
  for (m in MARC) {
    reg[[m]] <- reg[[m]] | (reg$mito_parcial & coalesce(reg[[paste0("ft_", m)]], FALSE))
  }
  reg <- select(reg, -starts_with("ft_"))
}

reg <- reg |>
  mutate(criado = as.Date(criado, "%Y/%m/%d"),
         brasil = str_detect(coalesce(pais, ""), "^Brazil"),
         algum = if_any(all_of(MARC))) |>
  filter(algum)

# 3. Saídas ------------------------------------------------------------------------

gravar_csv(reg |> select(especie, acesso, criado, pais, brasil, all_of(MARC), mitogenoma, slen) |>
             arrange(especie, acesso),
           "data/marcadores_registros.csv.gz")

por_sp <- reg |>
  group_by(especie) |>
  summarise(
    n_marcador = n(),
    across(all_of(MARC), sum, .names = "n_{.col}"),
    n_com_pais = sum(!is.na(pais)),
    n_br = sum(brasil),
    across(all_of(MARC), \(x) sum(x & brasil), .names = "n_br_{.col}"),
    n_mitogenoma = sum(mitogenoma & !mito_parcial),
    primeiro_marcador = min(criado, na.rm = TRUE),
    primeiro_br = if (any(brasil)) min(criado[brasil], na.rm = TRUE) else as.Date(NA),
    .groups = "drop"
  )
out <- alvo |> select(grupo, especie) |>
  left_join(por_sp, by = "especie") |>
  mutate(across(starts_with("n_"), \(x) coalesce(x, 0L)), consultado_em = hoje())
gravar_csv(out, "data/marcadores.csv")

msg("Pronto: ", nrow(out), " espécies; sem nenhum dos 4 marcadores: ", sum(out$n_marcador == 0))
print(out |> group_by(grupo) |>
        summarise(especies = n(), across(c(n_marcador, n_12S, n_16S, n_COI, n_cytb), \(x) sum(x > 0)),
                  com_br = sum(n_br > 0)))
