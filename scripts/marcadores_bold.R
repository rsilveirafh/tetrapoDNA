# BOLD na contagem por marcador (artigo conjunto; ver notas/artigo-marcadores.md).
#
# Fonte: Data Package público do BOLD em Parquet (CC BY-SA 4.0), filtrado
# localmente com DuckDB; nada de API (limite de 15 consultas/min). O arquivo fica
# fora do repositório (2,3 GB): BOLD_PARQUET ou o padrão abaixo.
#
# Casamento: espécie do BOLD (campo `species`) = nome da lista ou sinônimo, na
# mesma classe (como em R/bold.R). Marcadores: COI-5P e COI-3P -> COI, CYTB ->
# cytb, 12S, 16S. Uma sequência do BOLD com acesso INSDC que já está no GenBank
# (data/marcadores_registros.csv.gz) conta uma vez só; nesse caso o país do BOLD
# completa o do GenBank quando ele não tem país.
#
# Uso (depois de scripts/marcadores.R): Rscript scripts/marcadores_bold.R
# Saídas: colunas do BOLD e totais em data/marcadores.csv;
#         data/marcadores_bold_registros.csv.gz (uma linha por sequência do BOLD).

source("R/utils.R")

PARQUET <- Sys.getenv("BOLD_PARQUET", "/home/ricardo/dados/bold/BOLD_Public.27-Nov-2026.parquet")
stopifnot(file.exists(PARQUET))
PACOTE <- sub("\\.parquet$", "", basename(PARQUET))
MARC <- c("12S", "16S", "COI", "cytb")

esp <- ler_csv("data/especies.csv") |> select(classe, especie, sinonimos)
nomes <- esp |>
  mutate(nome = map2(especie, sinonimos, \(e, s) unique(c(e, if (!is.na(s)) strsplit(s, ";")[[1]])))) |>
  select(classe, especie, nome) |>
  unnest(nome)
# Nome aceito de uma espécie da lista fica só com ela (sai da lista de sinônimos
# das outras). Sinônimo de mais de uma espécie: fica de fora (não dá para atribuir).
nomes <- nomes |> distinct(classe, especie, nome) |>
  filter(nome == especie | !nome %in% esp$especie)
ambiguos <- nomes |> count(classe, nome) |> filter(n > 1)
if (nrow(ambiguos)) msg("Sinônimos ambíguos ignorados: ", paste(ambiguos$nome, collapse = ", "))
nomes <- anti_join(nomes, ambiguos, by = c("classe", "nome"))

con <- DBI::dbConnect(duckdb::duckdb(shared_home = FALSE))
on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
duckdb::duckdb_register(con, "nomes", nomes)
msg("BOLD: lendo ", basename(PARQUET))
bold <- DBI::dbGetQuery(con, sprintf("
  SELECT n.especie, b.processid, NULLIF(b.insdc_acs, '') AS acesso, b.species AS nome_bold,
         b.marker_code, b.\"country/ocean\" AS pais, b.sequence_upload_date AS enviado
  FROM read_parquet('%s') b
  JOIN nomes n ON b.class = n.classe AND b.species = n.nome
  WHERE b.nuc_basecount > 0
    AND b.marker_code IN ('COI-5P', 'COI-3P', 'CYTB', '12S', '16S')", PARQUET)) |>
  as_tibble() |>
  mutate(marcador = recode(marker_code, `COI-5P` = "COI", `COI-3P` = "COI", CYTB = "cytb"),
         brasil = coalesce(pais == "Brazil", FALSE),
         enviado = as.Date(enviado))
msg("BOLD: ", nrow(bold), " sequências de ", n_distinct(bold$especie), " espécies")

gb <- read_csv("data/marcadores_registros.csv.gz", show_col_types = FALSE,
               col_types = cols(criado = col_date(), .default = col_guess()))
bold <- bold |> mutate(no_genbank = !is.na(acesso) & acesso %in% gb$acesso)
gravar_csv(bold |> select(especie, processid, acesso, nome_bold, marcador, pais, brasil, enviado, no_genbank),
           "data/marcadores_bold_registros.csv.gz")

# País do BOLD para registros do GenBank sem país
br_bold <- bold |> filter(no_genbank, brasil) |> distinct(acesso) |> mutate(br_bold = TRUE)
gb <- gb |> left_join(br_bold, by = "acesso") |>
  mutate(brasil_tot = brasil | coalesce(br_bold, FALSE))

so_bold <- filter(bold, !no_genbank)
conta <- function(d, prefixo, br_col) {
  map(MARC, function(m) {
    d |> group_by(especie) |>
      summarise(!!paste0(prefixo, m) := sum(.data[[m]]),
                !!paste0(prefixo, "br_", m) := sum(.data[[m]] & .data[[br_col]]), .groups = "drop")
  }) |> reduce(full_join, by = "especie")
}
gb_tot <- conta(gb, "gb_", "brasil_tot")
sb <- so_bold |> mutate(v = TRUE) |>
  pivot_wider(id_cols = c(especie, processid, acesso, marker_code, brasil),
              names_from = marcador, values_from = v, values_fill = FALSE)
for (m in MARC) if (!m %in% names(sb)) sb[[m]] <- FALSE
sb_tot <- conta(sb, "sb_", "brasil")

out <- ler_csv("data/marcadores.csv") |>
  select(-starts_with(c("n_bold", "n_so_bold", "n_tot_")), -any_of("bold_pacote")) |>
  left_join(bold |> group_by(especie) |>
              summarise(n_bold = n(), n_so_bold = sum(!no_genbank), .groups = "drop"),
            by = "especie") |>
  left_join(gb_tot, by = "especie") |>
  left_join(sb_tot, by = "especie") |>
  mutate(across(c(n_bold, n_so_bold, starts_with("gb_"), starts_with("sb_")), \(x) coalesce(x, 0L)))
for (m in MARC) {
  out[[paste0("n_tot_", m)]] <- out[[paste0("gb_", m)]] + out[[paste0("sb_", m)]]
  out[[paste0("n_tot_br_", m)]] <- out[[paste0("gb_br_", m)]] + out[[paste0("sb_br_", m)]]
}
out <- out |> select(-starts_with("gb_"), -starts_with("sb_")) |> mutate(bold_pacote = PACOTE)
gravar_csv(out, "data/marcadores.csv")

msg("Pronto. Sequências só no BOLD: ", nrow(so_bold), "; acessos do GenBank que ganharam país pelo BOLD: ",
    sum(gb$brasil_tot & !gb$brasil))
print(out |>
        mutate(algum = if_any(c(n_tot_12S, n_tot_16S, n_tot_COI, n_tot_cytb), \(x) x > 0),
               algum_br = if_any(starts_with("n_tot_br_"), \(x) x > 0)) |>
        group_by(grupo) |>
        summarise(especies = n(),
                  across(starts_with("n_tot_") & !starts_with("n_tot_br_"), \(x) sum(x > 0)),
                  algum = sum(algum), algum_br = sum(algum_br)))
