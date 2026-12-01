# Custo da passada completa por marcador: só a contagem (esearch) do filtro de
# marcador para cada espécie "com DNA". Diz quantos registros o esummary terá de
# ler e quantas espécies passam do teto de IDs. Ver notas/artigo-marcadores.md.
#
# Uso: Rscript scripts/conta_marcadores.R  -> validacao/marcadores/contagem.csv

source("R/utils.R")
source("R/genbank.R")
source("R/marcadores.R") # FILTRO validado

cob <- ler_csv("data/cobertura.csv") |> filter(situacao == "com DNA")
alvo <- cob |> select(grupo, especie, n_genbank) |>
  left_join(ler_csv("data/genbank.csv") |> select(especie, termo), by = "especie")
destino <- "validacao/marcadores/contagem.csv"
# retoma: reaproveita as contagens já feitas
feito <- ler_csv(destino)
alvo <- alvo |> left_join(if (is.null(feito)) tibble(especie = character(), n_marcador = integer())
                          else select(feito, especie, n_marcador), by = "especie")
falta <- which(is.na(alvo$n_marcador))
msg("Contando ", length(falta), " de ", nrow(alvo), " espécies")
for (k in seq_along(falta)) {
  i <- falta[k]
  alvo$n_marcador[i] <- ncbi_conta(paste0(alvo$termo[i], " AND (", FILTRO, ")"))
  if (k %% 500 == 0) {
    gravar_csv(select(alvo, -termo), destino)
    msg("  ", k, "/", length(falta))
  }
}
gravar_csv(select(alvo, -termo), destino)
msg("Falhas: ", sum(is.na(alvo$n_marcador)))
