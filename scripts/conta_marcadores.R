# Custo da passada completa por marcador: só a contagem (esearch) do filtro de
# marcador para cada espécie "com DNA". Diz quantos registros o esummary terá de
# ler e quantas espécies passam do teto de IDs. Ver notas/artigo-marcadores.md.
#
# Uso: Rscript scripts/conta_marcadores.R  -> validacao/marcadores/contagem.csv

source("R/utils.R")
source("R/genbank.R")
src <- readLines("scripts/teste_consulta_marcadores.R")
eval(parse(text = src[grep("^FILTRO <-", src):grep("^\\), collapse", src)])) # mesmo FILTRO do teste

cob <- ler_csv("data/cobertura.csv") |> filter(situacao == "com DNA")
alvo <- cob |> select(grupo, especie, n_genbank) |>
  left_join(ler_csv("data/genbank.csv") |> select(especie, termo), by = "especie")
msg("Contando ", nrow(alvo), " espécies")
alvo$n_marcador <- NA_integer_
for (i in seq_len(nrow(alvo))) {
  alvo$n_marcador[i] <- ncbi_conta(paste0(alvo$termo[i], " AND (", FILTRO, ")"))
  if (i %% 500 == 0) msg("  ", i, "/", nrow(alvo))
}
gravar_csv(select(alvo, -termo), "validacao/marcadores/contagem.csv")
msg("Falhas: ", sum(is.na(alvo$n_marcador)))
